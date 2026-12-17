import BackgroundTasks
import CoreMotion
import CryptoKit
import DeviceCheck
import Flutter
import Security
import UIKit

final class WalkingBackgroundRefresh {
  private struct RunningRefresh {
    let id: Int
    let task: BGAppRefreshTask
    var sentToDart = false
  }

  private let identifier = "com.bulka.bonus.walking-refresh"
  private let enabledKey = "bulka.walking.background-enabled"
  private let scheduler = BGTaskScheduler.shared
  private var registered = false
  private weak var controller: FlutterViewController?
  private var channel: FlutterMethodChannel?
  private var dartReady = false
  private var running: RunningRefresh?
  private var nextID = 0
  private var checkingSchedule = false
  private var scheduleRevision = 0

  private var enabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }

  func register() {
    registered = scheduler.register(forTaskWithIdentifier: identifier, using: .main) {
      [weak self] task in
      guard let self, let refresh = task as? BGAppRefreshTask else {
        task.setTaskCompleted(success: false)
        return
      }
      self.run(refresh)
    }
  }

  func attach(to controller: FlutterViewController) {
    self.controller = controller
    let channel = FlutterMethodChannel(
      name: "com.bulka.bonus/walking_background",
      binaryMessenger: controller.binaryMessenger
    )
    self.channel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return result(FlutterMethodNotImplemented) }
      switch call.method {
      case "ready":
        self.dartReady = true
        result(nil)
        self.dispatchToDart()
      case "setEnabled":
        guard let enabled = call.arguments as? Bool else {
          return result(FlutterError(code: "INVALID_ARGUMENT", message: nil, details: nil))
        }
        self.setEnabled(enabled)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func setEnabled(_ value: Bool) {
    if value != enabled {
      UserDefaults.standard.set(value, forKey: enabledKey)
      scheduleRevision += 1
    }
    if value {
      ensureScheduled()
    } else {
      scheduler.cancel(taskRequestWithIdentifier: identifier)
      if let running { finish(running.id, success: false, cancelDart: true) }
    }
  }

  private func ensureScheduled() {
    guard registered, !checkingSchedule else { return }
    checkingSchedule = true
    let revision = scheduleRevision
    scheduler.getPendingTaskRequests { [weak self] requests in
      DispatchQueue.main.async {
        guard let self else { return }
        self.checkingSchedule = false
        guard self.enabled else { return }
        guard self.scheduleRevision == revision else {
          self.ensureScheduled()
          return
        }
        if !requests.contains(where: { $0.identifier == self.identifier }) {
          self.scheduleNext()
        }
      }
    }
  }

  private func scheduleNext() {
    let request = BGAppRefreshTaskRequest(identifier: identifier)
    request.earliestBeginDate = Date(timeIntervalSinceNow: 30 * 60)
    do {
      try scheduler.submit(request)
    } catch {
      NSLog("Bulka walking refresh scheduling failed (%d)", (error as NSError).code)
    }
  }

  private func run(_ task: BGAppRefreshTask) {
    guard enabled, running == nil else {
      task.setTaskCompleted(success: false)
      return
    }
    nextID += 1
    let id = nextID
    running = RunningRefresh(id: id, task: task)
    task.expirationHandler = { [weak self] in
      DispatchQueue.main.async {
        self?.finish(id, success: false, cancelDart: true)
      }
    }
    scheduleRevision += 1
    scheduleNext()
    // On a cold wake the storyboard controller may not have loaded its
    // view yet. Flutter starts this engine in viewDidLoad.
    controller?.loadViewIfNeeded()
    dispatchToDart()
  }

  private func dispatchToDart() {
    guard dartReady, let channel, var refresh = running, !refresh.sentToDart else { return }
    refresh.sentToDart = true
    running = refresh
    let id = refresh.id
    channel.invokeMethod("sync", arguments: id) { [weak self] result in
      DispatchQueue.main.async {
        guard let self, self.running?.id == id else { return }
        let outcome = result as? String
        self.finish(id, success: outcome == "completed" || outcome == "inactive")
        if outcome == "inactive" { self.setEnabled(false) }
      }
    }
  }

  private func finish(_ id: Int, success: Bool, cancelDart: Bool = false) {
    guard let refresh = running, refresh.id == id else { return }
    running = nil
    refresh.task.expirationHandler = nil
    if cancelDart && refresh.sentToDart {
      channel?.invokeMethod("expire", arguments: id)
    }
    refresh.task.setTaskCompleted(success: success)
  }
}

/// Only Core Motion measurements are signed. Dart cannot supply a step total.
final class WalkingRewardsBridge {
  private let pedometer = CMPedometer()
  private let service = DCAppAttestService.shared
  private var busy = false
  private let keyPreference = "bulka.walking.attest-key.v1"

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    if call.method == "capabilities" {
      result(["supported": CMPedometer.isStepCountingAvailable() && service.isSupported,
              "authorized": CMPedometer.authorizationStatus() == .authorized])
      return
    }
    if call.method == "openSettings" {
      guard let url = URL(string: UIApplication.openSettingsURLString) else { return result(false) }
      UIApplication.shared.open(url)
      result(true)
      return
    }
    guard ["identity", "attest", "measure"].contains(call.method) else {
      return result(FlutterMethodNotImplemented)
    }
    guard CMPedometer.isStepCountingAvailable(), service.isSupported else {
      return result(FlutterError(code: "WALKING_UNSUPPORTED", message: nil, details: nil))
    }
    guard !busy else { return result(FlutterError(code: "WALKING_BUSY", message: nil, details: nil)) }
    busy = true
    let args = call.arguments as? [String: Any] ?? [:]
    Task {
      do {
        let value = try await run(call.method, args)
        await MainActor.run { self.busy = false; result(value) }
      } catch {
        if (error as NSError).domain == DCErrorDomain,
           (error as NSError).code == DCError.Code.invalidKey.rawValue {
          UserDefaults.standard.removeObject(forKey: keyPreference)
        }
        let denied = CMPedometer.authorizationStatus() == .denied || CMPedometer.authorizationStatus() == .restricted
        let code = (error as NSError).domain == CMErrorDomain && denied ? "WALKING_PERMISSION" : "WALKING_DEVICE_ERROR"
        await MainActor.run { self.busy = false; result(FlutterError(code: code, message: nil, details: nil)) }
      }
    }
  }

  private func run(_ method: String, _ args: [String: Any]) async throws -> Any {
    let deviceId = try stableDeviceId()
    let keyId: String
    if let saved = UserDefaults.standard.string(forKey: keyPreference) { keyId = saved }
    else {
      keyId = try await service.generateKey()
      UserDefaults.standard.set(keyId, forKey: keyPreference)
    }
    if method == "identity" { return ["deviceId": deviceId, "keyId": keyId] }
    guard args["keyId"] as? String == keyId,
          args["deviceId"] as? String == deviceId,
          let challenge = args["challenge"] as? String, !challenge.isEmpty else { throw invalid() }
    if method == "attest" {
      do {
        let hash = Data(SHA256.hash(data: Data(challenge.utf8)))
        let attestation = try await service.attestKey(keyId, clientDataHash: hash)
        return ["attestation": attestation.base64EncodedString()]
      } catch {
        // An interrupted registration can consume an Apple attestation without
        // reaching our server. Rotate only this app key; the device ID survives.
        if (error as NSError).domain == DCErrorDomain,
           (error as NSError).code == DCError.Code.invalidKey.rawValue {
          UserDefaults.standard.removeObject(forKey: keyPreference)
        }
        throw error
      }
    }
    let period = try Self.validatePeriod(args, now: Date())
    let steps = try await querySteps(from: period.start, to: period.end)
    guard steps >= 0, steps <= 150000 else { throw invalid() }
    let fields: [String: Any] = ["challenge": challenge, "date": period.date,
      "source": "ios_core_motion", "steps": steps,
      "startAt": args["startAt"]!, "endAt": args["endAt"]!]
    let payload = try JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys, .withoutEscapingSlashes])
    let assertion = try await service.generateAssertion(keyId, clientDataHash: Data(SHA256.hash(data: payload)))
    return ["payload": String(decoding: payload, as: UTF8.self), "assertion": assertion.base64EncodedString()]
  }

  static func validatePeriod(_ args: [String: Any], now: Date) throws -> (start: Date, end: Date, date: String) {
    let parser = ISO8601DateFormatter()
    parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    guard let startText = args["startAt"] as? String, let endText = args["endAt"] as? String,
          let date = args["date"] as? String, let start = parser.date(from: startText),
          let end = parser.date(from: endText) else { throw NSError(domain: "WalkingPeriod", code: 1) }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 5 * 3600)!
    let dayStart = calendar.startOfDay(for: start)
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = calendar.timeZone
    formatter.dateFormat = "yyyy-MM-dd"
    guard dayStart == start, formatter.string(from: start) == date, end > start,
          end.timeIntervalSince(start) <= 86400,
          end.timeIntervalSince(now) <= 30,
          now.timeIntervalSince(start) <= 7 * 86400 else { throw NSError(domain: "WalkingPeriod", code: 1) }
    return (start, end, date)
  }

  private func querySteps(from: Date, to: Date) async throws -> Int {
    try await withCheckedThrowingContinuation { continuation in
      pedometer.queryPedometerData(from: from, to: to) { data, error in
        if let error { continuation.resume(throwing: error) }
        else if let data { continuation.resume(returning: data.numberOfSteps.intValue) }
        else { continuation.resume(throwing: self.invalid()) }
      }
    }
  }

  private func invalid() -> NSError { NSError(domain: "WalkingProof", code: 1) }
  private func stableDeviceId() throws -> String {
    let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "com.bulka.bonus.walking-device.v1", kSecAttrAccount as String: "device"]
    var value: CFTypeRef?
    var lookup = query
    lookup[kSecReturnData as String] = true
    lookup[kSecMatchLimit as String] = kSecMatchLimitOne
    let status = SecItemCopyMatching(lookup as CFDictionary, &value)
    if status == errSecSuccess, let data = value as? Data,
       let id = String(data: data, encoding: .utf8), id.count == 64 { return id }
    guard status == errSecItemNotFound else { throw invalid() }
    var bytes = [UInt8](repeating: 0, count: 32)
    guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { throw invalid() }
    let id = bytes.map { String(format: "%02x", $0) }.joined()
    var insert = query
    insert[kSecValueData as String] = Data(id.utf8)
    insert[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    guard SecItemAdd(insert as CFDictionary, nil) == errSecSuccess else { throw invalid() }
    return id
  }
}
