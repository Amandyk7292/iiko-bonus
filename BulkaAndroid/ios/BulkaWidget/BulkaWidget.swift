import SwiftUI
import WidgetKit
import ActivityKit
import UIKit

private let appGroupId = "group.com.bulka.bonus"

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

private struct BulkaWidgetEntry: TimelineEntry {
    let date: Date
    let isSignedIn: Bool
    let balance: Double
    let tier: String
    let orderNumber: Int?
    let orderStatus: String?
    let orderEta: Date?
}

private struct BulkaWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> BulkaWidgetEntry {
        BulkaWidgetEntry(
            date: Date(),
            isSignedIn: true,
            balance: 1_400,
            tier: localized("Платина", "Платина"),
            orderNumber: 124,
            orderStatus: "preparing",
            orderEta: Calendar.current.date(byAdding: .minute, value: 18, to: Date())
        )
    }

    func getSnapshot(
        in context: Context,
        completion: @escaping (BulkaWidgetEntry) -> Void
    ) {
        completion(readEntry())
    }

    func getTimeline(
        in context: Context,
        completion: @escaping (Timeline<BulkaWidgetEntry>) -> Void
    ) {
        let entry = readEntry()
        completion(Timeline(entries: [entry], policy: .never))
    }

    private func readEntry() -> BulkaWidgetEntry {
        let data = UserDefaults(suiteName: appGroupId)
        let orderId = data?.string(forKey: "widget_order_id")
        let number = data?.object(forKey: "widget_order_number") as? NSNumber
        return BulkaWidgetEntry(
            date: Date(),
            isSignedIn: data?.bool(forKey: "widget_is_signed_in") ?? false,
            balance: data?.double(forKey: "widget_balance") ?? 0,
            tier: data?.string(forKey: "widget_tier") ?? "",
            orderNumber: orderId == nil ? nil : number?.intValue,
            orderStatus: preferredStatus(data),
            orderEta: parseDate(data?.string(forKey: "widget_order_eta"))
        )
    }

    private func preferredStatus(_ data: UserDefaults?) -> String? {
        let delivery = data?.string(forKey: "widget_delivery_status")
        if let delivery, !delivery.isEmpty, delivery != "unassigned" {
            return delivery
        }
        return data?.string(forKey: "widget_order_status")
    }

    private func parseDate(_ value: String?) -> Date? {
        guard let value else { return nil }
        let precise = ISO8601DateFormatter()
        precise.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return precise.date(from: value) ?? ISO8601DateFormatter().date(from: value)
    }
}

private struct BulkaWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: BulkaWidgetEntry

    private var destination: URL? {
        URL(string: entry.orderNumber == nil ? "bulka://bonus" : "bulka://orders")
    }

    var body: some View {
        Group {
            if entry.isSignedIn {
                signedInContent
            } else {
                signedOutContent
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .modifier(BulkaWidgetBackground())
        .widgetURL(destination)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(.isButton)
    }

    private var signedInContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Text(localized("Баланс", "Баланс").uppercased())
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(BulkaWidgetPalette.muted)
                .padding(.top, 8)
            Text(formattedBalance(entry.balance))
                .font(.system(size: family == .systemSmall ? 26 : 29, weight: .bold, design: .rounded))
                .minimumScaleFactor(0.72)
                .lineLimit(1)
                .foregroundColor(BulkaWidgetPalette.text)
            if let number = entry.orderNumber {
                if family == .systemMedium {
                    orderCard(number)
                        .padding(.top, 8)
                } else {
                    Text(statusText(entry.orderStatus))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(BulkaWidgetPalette.gold)
                        .lineLimit(1)
                        .padding(.top, 7)
                }
            } else {
                Text(localized("Нет активных заказов", "Белсенді тапсырыс жоқ"))
                    .font(.system(size: 12))
                    .foregroundColor(BulkaWidgetPalette.muted)
                    .lineLimit(1)
                    .padding(.top, 7)
            }
        }
    }

    private var signedOutContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            Spacer(minLength: 4)
            Text(localized("Ваша карта Bulka", "Сіздің Bulka картаңыз"))
                .font(.system(size: 19, weight: .bold, design: .rounded))
                .foregroundColor(BulkaWidgetPalette.text)
            Text(localized(
                "Нажмите, чтобы войти и увидеть баланс",
                "Баланс көру үшін жүйеге кіріңіз"
            ))
            .font(.system(size: 13))
            .foregroundColor(BulkaWidgetPalette.muted)
            .lineLimit(2)
            Spacer(minLength: 0)
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Bulka")
                .font(.system(size: 22, weight: .bold, design: .serif))
                .foregroundColor(BulkaWidgetPalette.text)
            Spacer(minLength: 8)
            Text(entry.tier.isEmpty ? localized("Лояльность", "Адалдық") : entry.tier)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(BulkaWidgetPalette.gold)
                .lineLimit(1)
                .textCase(.uppercase)
        }
    }

    private func orderCard(_ number: Int) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(localized("Заказ №\(number)", "№\(number) тапсырыс"))
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(BulkaWidgetPalette.text)
                Text(orderStatusLine)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(BulkaWidgetPalette.gold)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(BulkaWidgetPalette.gold)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color.white.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color.white.opacity(0.14), lineWidth: 1)
        )
    }

    private var orderStatusLine: String {
        let status = statusText(entry.orderStatus)
        guard let eta = entry.orderEta else { return status }
        let formatter = DateFormatter()
        formatter.locale = widgetLocale
        formatter.dateFormat = "HH:mm"
        return localized(
            "\(status) · к \(formatter.string(from: eta))",
            "\(status) · \(formatter.string(from: eta))-ге"
        )
    }

    private var accessibilityText: String {
        guard entry.isSignedIn else {
            return localized(
                "Bulka. Войдите, чтобы увидеть баланс.",
                "Bulka. Балансты көру үшін жүйеге кіріңіз."
            )
        }
        let balance = formattedBalance(entry.balance)
        guard let number = entry.orderNumber else {
            return localized(
                "Баланс Bulka: \(balance). Нажмите, чтобы открыть.",
                "Bulka балансы: \(balance). Ашу үшін басыңыз."
            )
        }
        return localized(
            "Баланс Bulka: \(balance). Заказ №\(number): \(statusText(entry.orderStatus)). Нажмите, чтобы открыть.",
            "Bulka балансы: \(balance). №\(number) тапсырыс: \(statusText(entry.orderStatus)). Ашу үшін басыңыз."
        )
    }
}

private struct BulkaWidgetBackground: ViewModifier {
    private var gradient: some View {
        LinearGradient(
            colors: [Color(red: 0.29, green: 0.14, blue: 0.08), Color(red: 0.12, green: 0.06, blue: 0.04)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOSApplicationExtension 17.0, *) {
            content.containerBackground(for: .widget) { gradient }
        } else {
            content.background(gradient)
        }
    }
}

private enum BulkaWidgetPalette {
    static let text = Color(red: 1.00, green: 0.98, blue: 0.94)
    static let muted = Color(red: 0.84, green: 0.76, blue: 0.71)
    static let gold = Color(red: 0.96, green: 0.80, blue: 0.38)
}

private var widgetLocale: Locale {
    let language = UserDefaults(suiteName: appGroupId)?.string(forKey: "widget_language")
        ?? Locale.current.languageCode
    return Locale(identifier: language == "kk" ? "kk" : "ru")
}

private func localized(_ russian: String, _ kazakh: String) -> String {
    return widgetLocale.languageCode == "kk" ? kazakh : russian
}

private func formattedBalance(_ value: Double) -> String {
    let formatter = NumberFormatter()
    formatter.locale = widgetLocale
    formatter.numberStyle = .decimal
    formatter.minimumFractionDigits = 0
    formatter.maximumFractionDigits = value.rounded() == value ? 0 : 2
    return "\(formatter.string(from: NSNumber(value: value)) ?? "0") ₸"
}

private func statusText(_ raw: String?) -> String {
    switch raw?.lowercased() {
    case "created", "new", "payment_pending":
        return localized("Заказ получен", "Тапсырыс қабылданды")
    case "paid", "accepted", "confirmed", "queued":
        return localized("Заказ подтверждён", "Тапсырыс расталды")
    case "preparing", "cooking":
        return localized("Готовим", "Дайындалып жатыр")
    case "ready", "ready_for_pickup":
        return localized("Можно забирать", "Алып кетуге дайын")
    case "delivery_ready":
        return localized("Заказ готов", "Тапсырыс дайын")
    case "courier_collecting":
        return localized("Курьер забирает заказ", "Курьер тапсырысты алып жатыр")
    case "handed_over", "picked_up":
        return localized("Заказ передан", "Тапсырыс берілді")
    case "on_the_way", "in_transit", "en_route":
        return localized("Курьер в пути", "Курьер жолда")
    case "completed":
        return localized("Заказ завершён", "Тапсырыс аяқталды")
    case "delivered":
        return localized("Доставлен", "Жеткізілді")
    case "cancelled", "canceled":
        return localized("Отменён", "Бас тартылды")
    default:
        return localized("Заказ активен", "Тапсырыс белсенді")
    }
}

struct BulkaHomeWidget: Widget {
    let kind = "BulkaHomeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: BulkaWidgetProvider()) { entry in
            BulkaWidgetView(entry: entry)
        }
        .configurationDisplayName(localized("Bulka: баланс и заказ", "Bulka: баланс және тапсырыс"))
        .description(localized("Баланс бонусов и статус заказа всегда рядом.", "Бонус балансы мен тапсырыс күйі әрдайым көрінеді."))
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct BulkaOrderLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BulkaOrderActivityAttributes.self) { context in
            Group {
                if context.attributes.fulfillmentType == "delivery" {
                    DeliveryActivityCard(context: context)
                } else {
                    BulkaLiveOrderView(context: context)
                }
            }
                .activityBackgroundTint(context.attributes.fulfillmentType == "delivery"
                    ? deliveryGold : Color(red: 0.18, green: 0.09, blue: 0.05))
                .activitySystemActionForegroundColor(context.attributes.fulfillmentType == "delivery"
                    ? deliveryInk : BulkaWidgetPalette.gold)
                .widgetURL(orderDestination(context.attributes))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    BulkaWordmark(width: 58)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    liveEta(context.state.etaTimestamp.map(Date.init(timeIntervalSince1970:)), compact: true, status: liveOrderStatus(context.state))
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(localized(
                        "Заказ №\(context.attributes.orderNumber)",
                        "№\(context.attributes.orderNumber) тапсырыс"
                    ))
                    .font(.system(size: 14, weight: .bold))
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Label { Text(activityHeadline(context)) } icon: { liveDeliveryIcon(liveOrderStatus(context.state)) }
                                .font(.system(size: 13, weight: .semibold))
                            Spacer()
                            if !context.state.courierName.isEmpty {
                                Text(context.state.courierName)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        if context.attributes.fulfillmentType == "delivery" {
                            DeliveryRoute(progress: context.state.progress, ink: BulkaWidgetPalette.gold)
                        } else {
                            ProgressView(value: context.state.progress)
                                .tint(BulkaWidgetPalette.gold)
                        }
                    }
                }
            } compactLeading: {
                if context.attributes.fulfillmentType == "delivery" {
                    Image("DeliveryCourier").resizable().scaledToFit().frame(width: 23, height: 23)
                } else {
                    liveDeliveryIcon(liveOrderStatus(context.state))
                        .foregroundStyle(BulkaWidgetPalette.gold)
                }
            } compactTrailing: {
                liveEta(context.state.etaTimestamp.map(Date.init(timeIntervalSince1970:)), compact: true, status: liveOrderStatus(context.state))
            } minimal: {
                if context.attributes.fulfillmentType == "delivery" {
                    Image("DeliveryCourier").resizable().scaledToFit().frame(width: 23, height: 23)
                } else {
                    liveDeliveryIcon(liveOrderStatus(context.state))
                        .foregroundStyle(BulkaWidgetPalette.gold)
                }
            }
            .widgetURL(orderDestination(context.attributes))
            .keylineTint(BulkaWidgetPalette.gold)
        }
    }
}

private struct BulkaWordmark: View {
    let width: CGFloat
    var tint: Color = .white
    // Bounds of the official transparent wordmark in the bundled 1000x350
    // source. Cropping in the view preserves the original brand asset.
    private static let wordmark: UIImage? = {
        guard let source = UIImage(named: "BulkaLogo")?.cgImage,
              let cropped = source.cropping(to: CGRect(x: 305, y: 73, width: 391, height: 212))
        else { return nil }
        return UIImage(cgImage: cropped)
    }()

    var body: some View {
        Group {
            if let image = Self.wordmark {
                Image(uiImage: image)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(tint)
            }
        }
        .frame(width: width, height: width * 212 / 391)
        .accessibilityLabel("Bulka")
    }
}

private func liveOrderStatus(_ state: BulkaOrderActivityAttributes.ContentState) -> String {
    if ["completed", "cancelled"].contains(state.orderStatus) { return state.orderStatus }
    if ["picked_up", "in_transit", "en_route"].contains(state.deliveryStatus) { return "en_route" }
    if state.deliveryStatus == "delivered" { return state.deliveryStatus }
    return state.orderStatus
}

@ViewBuilder
private func liveDeliveryIcon(_ status: String) -> some View {
    if status == "picked_up" || status == "en_route" {
        Path { path in
            for (x, y, end) in [(2, 10, 9), (1, 14, 7), (3, 18, 5)] {
                path.move(to: CGPoint(x: x, y: y))
                path.addLine(to: CGPoint(x: end, y: y))
            }
            path.move(to: CGPoint(x: 8, y: 7))
            path.addLine(to: CGPoint(x: 21, y: 7))
            path.addLine(to: CGPoint(x: 20, y: 20))
            path.addLine(to: CGPoint(x: 8, y: 20))
            path.move(to: CGPoint(x: 12, y: 10))
            path.addLine(to: CGPoint(x: 12, y: 6))
            path.addCurve(to: CGPoint(x: 18, y: 6), control1: CGPoint(x: 12, y: 2), control2: CGPoint(x: 18, y: 2))
            path.addLine(to: CGPoint(x: 18, y: 10))
        }
        .stroke(style: StrokeStyle(lineWidth: 1.65, lineCap: .round, lineJoin: .round))
        .frame(width: 24, height: 24)
        .scaleEffect(0.75)
        .frame(width: 18, height: 18)
    } else {
        Image(systemName: liveStatusIcon(status))
    }
}

private func liveStatusIcon(_ status: String) -> String {
    switch status {
    case "accepted", "confirmed": return "checkmark.seal.fill"
    case "preparing", "cooking": return "flame.fill"
    case "ready", "ready_for_pickup": return "shippingbox.fill"
    case "delivered", "completed": return "checkmark.circle.fill"
    case "cancelled", "canceled": return "xmark.circle.fill"
    default: return "bag.fill"
    }
}

private let deliveryInk = Color(red: 0.32, green: 0.15, blue: 0.055)
private let deliveryGold = Color(red: 1, green: 0.79, blue: 0.23)

private func orderDestination(_ attributes: BulkaOrderActivityAttributes) -> URL? {
    var url = URLComponents(string: "bulka://orders")
    if attributes.fulfillmentType == "delivery" {
        url?.queryItems = [
            URLQueryItem(name: "id", value: attributes.orderId),
            URLQueryItem(name: "track", value: "1")
        ]
    }
    return url?.url
}

private func activityHeadline(_ context: ActivityViewContext<BulkaOrderActivityAttributes>) -> String {
    let status = liveOrderStatus(context.state)
    if context.attributes.fulfillmentType == "delivery" && status == "ready" {
        return localized("Заказ готов", "Тапсырыс дайын")
    }
    return statusText(status)
}

private struct DeliveryRoute: View {
    let progress: Double
    let ink: Color

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "bag")
            GeometryReader { bounds in
                let fraction = CGFloat(min(max(progress, 0), 1))
                let width = bounds.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(ink.opacity(0.16)).frame(height: 4)
                    Capsule().fill(ink).frame(width: width * fraction, height: 4)
                    Image("DeliveryCourier").resizable().scaledToFit()
                        .frame(width: 36, height: 36)
                        .offset(x: max(0, width - 36) * fraction, y: -2)
                }
                .frame(width: width, height: bounds.size.height, alignment: .leading)
                .animation(.easeInOut(duration: 0.45), value: progress)
            }
            Image(systemName: "house")
        }
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(ink)
        .frame(height: 36)
        .accessibilityHidden(true)
    }
}

private struct DeliveryActivityCard: View {
    let context: ActivityViewContext<BulkaOrderActivityAttributes>
    private var arrival: Date? {
        guard !["cancelled", "completed", "delivered"].contains(liveOrderStatus(context.state)),
              let timestamp = context.state.etaTimestamp else { return nil }
        let eta = Date(timeIntervalSince1970: timestamp)
        return eta > Date() ? eta : nil
    }

    var body: some View {
        let now = Date()
        let eta = arrival
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                BulkaWordmark(width: 42, tint: deliveryInk)
                Text("Bulka Bakery").bold()
                Spacer()
                Text("№\(context.attributes.orderNumber)")
            }
            .font(.system(size: 12, weight: .medium))
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(activityHeadline(context))
                        .font(.system(size: 17, weight: .bold))
                        .lineLimit(2)
                    if let eta {
                        HStack(spacing: 4) {
                            Text(localized("Прибытие к", "Келу уақыты"))
                            Text(eta, style: .time).bold()
                        }
                        .font(.system(size: 13))
                    }
                }
                Spacer(minLength: 4)
                if let eta, eta > now, eta.timeIntervalSince(now) < 10800 {
                    Text(timerInterval: now...eta, countsDown: true)
                        .font(.system(size: 23, weight: .heavy, design: .rounded))
                        .monospacedDigit().multilineTextAlignment(.trailing)
                        .frame(width: 100)
                }
            }
            .minimumScaleFactor(0.8)
            DeliveryRoute(progress: context.state.progress, ink: deliveryInk)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .foregroundStyle(deliveryInk)
        .background(LinearGradient(colors: [Color(red: 1, green: 0.88, blue: 0.51), deliveryGold],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
        .environment(\.locale, widgetLocale)
    }
}

private struct BulkaLiveOrderView: View {
    let context: ActivityViewContext<BulkaOrderActivityAttributes>

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                BulkaWordmark(width: 64)
                Spacer(minLength: 12)
                Text(localized(
                    "Заказ №\(context.attributes.orderNumber)",
                    "№\(context.attributes.orderNumber) тапсырыс"
                ))
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(BulkaWidgetPalette.gold)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
            HStack(alignment: .center, spacing: 12) {
                liveDeliveryIcon(liveOrderStatus(context.state))
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(BulkaWidgetPalette.gold)
                    .frame(width: 36, height: 36)
                    .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.08)))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(statusText(liveOrderStatus(context.state)))
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(BulkaWidgetPalette.text)
                        .fixedSize(horizontal: false, vertical: true)
                    if !context.attributes.branch.isEmpty {
                        Text(context.attributes.branch)
                            .font(.system(size: 12))
                            .foregroundStyle(BulkaWidgetPalette.muted)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            if ["new", "accepted", "preparing", "picked_up", "en_route"].contains(liveOrderStatus(context.state)) {
                HStack(spacing: 6) {
                    Image(systemName: "clock")
                    liveEta(context.state.etaTimestamp.map(Date.init(timeIntervalSince1970:)), compact: false, status: liveOrderStatus(context.state))
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(BulkaWidgetPalette.gold)
            }
            ProgressView(value: context.state.progress)
                .tint(BulkaWidgetPalette.gold)
                .background(Color.white.opacity(0.14))
                .clipShape(Capsule())
        }
        .padding(14)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(localized(
            "Заказ №\(context.attributes.orderNumber). \(statusText(liveOrderStatus(context.state)))",
            "№\(context.attributes.orderNumber) тапсырыс. \(statusText(liveOrderStatus(context.state)))"
        ))
    }
}

@ViewBuilder
private func liveEta(_ eta: Date?, compact: Bool, status: String) -> some View {
    if ["ready", "completed", "delivered", "cancelled"].contains(status) {
        Text(status == "ready" ? localized("Готов", "Дайын") : localized("Завершён", "Аяқталды"))
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(BulkaWidgetPalette.gold)
    } else if let eta, eta > Date() {
        Text(timerInterval: Date()...eta, countsDown: true)
            .monospacedDigit()
            .font(.system(size: compact ? 12 : 14, weight: .semibold, design: .rounded))
            .foregroundStyle(BulkaWidgetPalette.gold)
    } else {
        Text(compact ? localized("Уточняем", "Нақтылауда") : localized("Уточняем время готовности", "Дайын болу уақытын нақтылауда"))
            .font(.system(size: compact ? 12 : 13, weight: .medium, design: .rounded))
            .foregroundStyle(BulkaWidgetPalette.gold)
    }
}

@main
struct BulkaWidgetBundle: WidgetBundle {
    var body: some Widget {
        BulkaHomeWidget()
        BulkaOrderLiveActivity()
    }
}
