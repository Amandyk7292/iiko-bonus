import ActivityKit
import Flutter
import UIKit
import WebKit
import DeviceCheck

@available(iOS 16.2, *)
struct BulkaOrderActivityAttributes: ActivityAttributes {
  struct ContentState: Codable, Hashable {
    let status: String
    let orderStatus: String
    let deliveryStatus: String
    let etaTimestamp: Double?
    let progress: Double
    let courierName: String
    let updatedAtTimestamp: Double
  }

  let orderId: String
  let orderNumber: Int
  let branch: String
  let fulfillmentType: String
}

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var orderStatusChannel: FlutterMethodChannel?
  private var adminSessionChannel: FlutterMethodChannel?
  private var referralDeviceChannel: FlutterMethodChannel?
  private var walkingRewardsChannel: FlutterMethodChannel?
  private let walkingRewardsBridge = WalkingRewardsBridge()
  private let walkingBackground = WalkingBackgroundRefresh()
  private var activityTokenTasks: [String: Task<Void, Never>] = [:]

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    walkingBackground.register()
    GeneratedPluginRegistrant.register(with: self)
    if let controller = window?.rootViewController as? FlutterViewController {
      if !UIAccessibility.isReduceMotionEnabled, let window = window {
        // The system storyboard already displays the closed wrapper.
        // Keep just one cover as Flutter starts underneath it.
        controller.splashScreenView = nil
        let cover = BulkaOpeningView(frame: window.bounds)
        cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        window.addSubview(cover)
        let channel = FlutterMethodChannel(name: "com.bulka.bonus/launch", binaryMessenger: controller.binaryMessenger)
        channel.setMethodCallHandler { [weak cover] call, result in
          guard let cover = cover else { result(false); return }
          switch call.method {
          case "active": result(true)
          case "release": cover.releaseWhenReady { result(nil) }
          default: result(FlutterMethodNotImplemented)
          }
        }
        cover.openWhenActive()
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak cover] in
          cover?.removeFromSuperview()
          channel.setMethodCallHandler(nil)
        }
      }
      walkingBackground.attach(to: controller)
      let walkingChannel = FlutterMethodChannel(name: "com.bulka.bonus/walking_rewards", binaryMessenger: controller.binaryMessenger)
      walkingChannel.setMethodCallHandler { [weak self] call, result in
        self?.walkingRewardsBridge.handle(call, result: result)
      }
      walkingRewardsChannel = walkingChannel
      let deviceChannel = FlutterMethodChannel(
        name: "com.bulka.bonus/referral_device",
        binaryMessenger: controller.binaryMessenger
      )
      deviceChannel.setMethodCallHandler { call, result in
        guard call.method == "proof" else { return result(FlutterMethodNotImplemented) }
        guard DCDevice.current.isSupported else {
          return result(FlutterError(code: "DEVICE_CHECK_UNAVAILABLE", message: "Device check unavailable", details: nil))
        }
        DCDevice.current.generateToken { data, _ in
          DispatchQueue.main.async {
            guard let data else {
              return result(FlutterError(code: "DEVICE_CHECK_UNAVAILABLE", message: "Device check unavailable", details: nil))
            }
            result(data.base64EncodedString())
          }
        }
      }
      referralDeviceChannel = deviceChannel
      let sessionChannel = FlutterMethodChannel(
        name: "com.bulka.bonus/admin_session",
        binaryMessenger: controller.binaryMessenger
      )
      sessionChannel.setMethodCallHandler { [weak self] call, result in
        guard let self else { return result(nil) }
        switch call.method {
        case "installCookie":
          self.installAdminCookie(call.arguments as? [String: Any] ?? [:], result: result)
        case "readCookie":
          self.readAdminCookie(result: result)
        case "clearCookie":
          self.clearAdminCookie(result: result)
        default: result(FlutterMethodNotImplemented)
        }
      }
      adminSessionChannel = sessionChannel
      let channel = FlutterMethodChannel(
        name: "com.bulka.bonus/order_status",
        binaryMessenger: controller.binaryMessenger
      )
      channel.setMethodCallHandler { [weak self] call, result in
        guard let self else { return result(nil) }
        let payload = call.arguments as? [String: Any] ?? [:]
        switch call.method {
        case "updateOrderStatus":
          self.updateOrderActivity(payload, result: result)
        case "clearOrderStatus":
          self.endOrderActivity(payload)
          result(nil)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
      orderStatusChannel = channel
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func updateOrderActivity(_ payload: [String: Any], result: @escaping FlutterResult) {
    guard #available(iOS 16.2, *), ActivityAuthorizationInfo().areActivitiesEnabled else {
      result(false)
      return
    }
    guard
      let orderId = payload["orderId"] as? String,
      let orderNumber = payload["orderNumber"] as? Int
    else { result(false); return }

    guard payload["paymentStatus"] as? String == "paid" else {
      var dismissal = payload
      dismissal["dismissImmediately"] = true
      endOrderActivity(dismissal)
      result(false)
      return
    }
    let content = activityContent(payload)
    if let activity = Activity<BulkaOrderActivityAttributes>.activities.first(
      where: { $0.attributes.orderId == orderId }
    ) {
      observePushToken(activity)
      Task {
        await activity.update(content)
        await MainActor.run { result(true) }
      }
      return
    }

    let attributes = BulkaOrderActivityAttributes(
      orderId: orderId,
      orderNumber: orderNumber,
      branch: payload["branch"] as? String ?? "",
      fulfillmentType: payload["fulfillmentType"] as? String ?? "pickup"
    )
    do {
      let activity = try Activity.request(
        attributes: attributes,
        content: content,
        pushType: .token
      )
      observePushToken(activity)
      result(true)
    } catch {
      NSLog("Bulka Live Activity start failed: %@", error.localizedDescription)
      result(false)
    }
  }

  private func endOrderActivity(_ payload: [String: Any]) {
    guard #available(iOS 16.2, *) else { return }
    let orderId = payload["orderId"] as? String
    let activities = Activity<BulkaOrderActivityAttributes>.activities.filter {
      orderId == nil || $0.attributes.orderId == orderId
    }
    let content = activityContent(payload)
    for activity in activities {
      activityTokenTasks.removeValue(forKey: activity.id)?.cancel()
      Task {
        await activity.end(content, dismissalPolicy: payload["dismissImmediately"] as? Bool == true ? .immediate : .after(Date().addingTimeInterval(300)))
      }
    }
  }

  @available(iOS 16.2, *)
  private func activityContent(_ payload: [String: Any]) -> ActivityContent<BulkaOrderActivityAttributes.ContentState> {
    let etaTimestamp = (payload["etaMillis"] as? NSNumber).map { $0.doubleValue / 1000 }
    let state = BulkaOrderActivityAttributes.ContentState(
      status: payload["status"] as? String ?? "",
      orderStatus: payload["orderStatus"] as? String ?? "new",
      deliveryStatus: payload["deliveryStatus"] as? String ?? "unassigned",
      etaTimestamp: etaTimestamp,
      progress: min(1, max(0, (payload["progress"] as? NSNumber)?.doubleValue ?? 0)),
      courierName: payload["courierName"] as? String ?? "",
      updatedAtTimestamp: Date().timeIntervalSince1970
    )
    return ActivityContent(
      state: state,
      staleDate: Date().addingTimeInterval(15 * 60)
    )
  }

  @available(iOS 16.2, *)
  private func observePushToken(_ activity: Activity<BulkaOrderActivityAttributes>) {
    guard activityTokenTasks[activity.id] == nil else { return }
    activityTokenTasks[activity.id] = Task { @MainActor [weak self] in
      var previousToken: Data?
      if let token = activity.pushToken {
        self?.publishActivityToken(token, activity: activity)
        previousToken = token
      }
      for await tokenData in activity.pushTokenUpdates {
        guard !Task.isCancelled else { break }
        if tokenData == previousToken { continue }
        self?.publishActivityToken(tokenData, activity: activity)
        previousToken = tokenData
      }
    }
  }

  private func installAdminCookie(_ payload: [String: Any], result: @escaping FlutterResult) {
    guard payload["url"] as? String == "https://bulka.com.kz/admin",
          let url = URL(string: "https://bulka.com.kz/admin"),
          let header = payload["cookie"] as? String,
          header.utf8.count <= 8192,
          !header.contains("\r"), !header.contains("\n"),
          header.lowercased().contains("samesite=strict")
    else { result(false); return }
    let cookies = HTTPCookie.cookies(withResponseHeaderFields: ["Set-Cookie": header], for: url)
    guard cookies.count == 1, let cookie = cookies.first,
          cookie.name == "bulka_admin", !cookie.value.isEmpty,
          cookie.domain == "bulka.com.kz", cookie.path == "/admin",
          cookie.isSecure, cookie.isHTTPOnly
    else { result(false); return }
    // Preserve all server-issued cookie attributes, including HttpOnly and expiry.
    // Never inject session tokens through document.cookie or a navigation URL.
    WKWebsiteDataStore.default().httpCookieStore.setCookie(cookie) {
      DispatchQueue.main.async { result(true) }
    }
  }

  // Accessible only to trusted Dart code, never to JavaScript in the portal.
  private func readAdminCookie(result: @escaping FlutterResult) {
    WKWebsiteDataStore.default().httpCookieStore.getAllCookies { cookies in
      let cookie = cookies.first {
        $0.name == "bulka_admin" && $0.domain == "bulka.com.kz" &&
        $0.path == "/admin" && $0.isSecure && $0.isHTTPOnly &&
        !$0.value.isEmpty && ($0.expiresDate == nil || $0.expiresDate! > Date())
      }
      DispatchQueue.main.async { result(cookie.map { "bulka_admin=\($0.value)" }) }
    }
  }

  private func clearAdminCookie(result: @escaping FlutterResult) {
    let store = WKWebsiteDataStore.default().httpCookieStore
    store.getAllCookies { cookies in
      let group = DispatchGroup()
      for cookie in cookies where cookie.name == "bulka_admin" &&
        cookie.domain == "bulka.com.kz" && cookie.path == "/admin" {
        group.enter()
        store.delete(cookie) { group.leave() }
      }
      group.notify(queue: .main) { result(nil) }
    }
  }

  @available(iOS 16.2, *)
  private func publishActivityToken(_ data: Data, activity: Activity<BulkaOrderActivityAttributes>) {
    orderStatusChannel?.invokeMethod("liveActivityToken", arguments: [
      "pushToken": data.map { String(format: "%02x", $0) }.joined(),
      "activityId": activity.id,
      "orderId": activity.attributes.orderId,
      "environment": activityPushEnvironment(),
    ])
  }

  private func activityPushEnvironment() -> String {
    // Profile builds can be development-signed without DEBUG. The embedded
    // provisioning profile, not the optimization mode, selects the APNs host.
    // App Store packages have no embedded profile and use production.
    guard
      let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
      let data = try? Data(contentsOf: url),
      let start = data.range(of: Data("<plist".utf8)),
      let end = data.range(of: Data("</plist>".utf8)),
      start.lowerBound < end.upperBound,
      let profile = try? PropertyListSerialization.propertyList(
        from: data.subdata(in: start.lowerBound..<end.upperBound), options: [], format: nil
      ) as? [String: Any],
      let entitlements = profile["Entitlements"] as? [String: Any]
    else { return "production" }
    return entitlements["aps-environment"] as? String == "development" ? "sandbox" : "production"
  }
}


private final class BulkaOpeningView: UIView {
  private let gold = UIImageView(image: UIImage(named: "wrap_gold"))
  private let logo = UIImageView(image: UIImage(named: "wrap_logo"))
  private let upper = UIImageView(image: UIImage(named: "wrap_top"))
  private let lower = UIImageView(image: UIImage(named: "wrap_bottom"))
  private var opened = false
  private var pending: (() -> Void)?

  override init(frame: CGRect) {
    super.init(frame: frame)
    backgroundColor = UIColor(red: 1, green: 0.76, blue: 0.22, alpha: 1)
    for layer in [gold, logo, upper, lower] { addSubview(layer) }
    lower.transform = CGAffineTransform(rotationAngle: .pi)
    logo.contentMode = .scaleAspectFit
  }
  required init?(coder: NSCoder) { fatalError("Programmatic view") }

  override func layoutSubviews() {
    super.layoutSubviews()
    let w = bounds.width, h = bounds.height
    let width = min(340, w * 0.595)
    gold.frame = bounds
    logo.frame = CGRect(x: (w-width)/2, y: (h-width*0.48)*0.435, width: width, height: width*0.48)
    upper.bounds = CGRect(x: 0, y: 0, width: w, height: h*0.54)
    lower.bounds = upper.bounds
    upper.center = CGPoint(x: w/2, y: h*0.27)
    lower.center = CGPoint(x: w/2, y: h*0.73)
  }

  func openWhenActive() {
    if UIApplication.shared.applicationState == .active {
      DispatchQueue.main.async { [weak self] in self?.open() }
    } else {
      NotificationCenter.default.addObserver(self, selector: #selector(open),
        name: UIApplication.didBecomeActiveNotification, object: nil)
    }
  }

  @objc private func open() {
    NotificationCenter.default.removeObserver(self, name: UIApplication.didBecomeActiveNotification, object: nil)
    guard superview != nil else { return }
    layoutIfNeeded()
    let dy = bounds.height * 0.42
    UIView.animate(withDuration: 1.35, delay: 0, options: [.curveEaseInOut], animations: {
      self.upper.transform = CGAffineTransform(translationX: 0, y: -dy)
      self.lower.transform = CGAffineTransform(translationX: 0, y: dy).rotated(by: .pi)
    }, completion: { _ in
      self.opened = true
      if self.pending == nil {
        let pulse = CABasicAnimation(keyPath: "transform.scale")
        pulse.fromValue = 1
        pulse.toValue = 1.045
        pulse.duration = 0.55
        pulse.autoreverses = true
        pulse.repeatCount = .infinity
        self.logo.layer.add(pulse, forKey: "loading")
      }
      self.pending?()
      self.pending = nil
    })
  }

  func releaseWhenReady(_ completion: @escaping () -> Void) {
    let finish = { [weak self] in
      self?.removeFromSuperview()
      completion()
    }
    if opened { finish() } else { pending = finish }
  }
}
