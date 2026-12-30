import SwiftUI
import UIKit

// Supplier driver screen from driver_screen.dart.
// Orders stay in the counter outbox. There is no HTTP route.

enum DriverRole: String {
  case owner
  case counter
  case shelf
  case driver
  case books
}

struct DriverStaff {
  var signedIn: Bool
  var role: String
  var fullAccess: Bool
}

struct DriverLine: Equatable {
  var productId: String
  var name: String
  var unitIqd: Int
  var qty: Int
  var stock: Int
  var note: String

  func json() -> [String: Any] {
    [
      "productId": productId,
      "name": name,
      "unitIqd": unitIqd,
      "qty": qty,
      "stock": stock,
      "note": note,
    ]
  }
}

struct DriverOrder: Identifiable, Equatable {
  var id: String
  var customerName: String
  var phone: String
  var address: String
  var paid: Bool
  var lines: [DriverLine]
  var status: String

  var reservesStock: Bool { status != "handed" }

  func json() -> [String: Any] {
    [
      "id": id,
      "customerName": customerName,
      "phone": phone,
      "address": address,
      "paid": paid,
      "status": status,
      "lines": lines.map { $0.json() },
    ]
  }
}

enum DriverCopy {
  static func normalize(_ raw: String?) -> String {
    switch (raw ?? "").lowercased().trimmingCharacters(in: .whitespacesAndNewlines) {
    case "en":
      return "en"
    case "ar":
      return "ar"
    case "bad", "badini", "bahdini":
      return "bad"
    default:
      return "ckb"
    }
  }

  static func rtl(_ lang: String) -> Bool {
    let code = normalize(lang)
    return code == "ckb" || code == "bad" || code == "ar"
  }

  static func text(_ key: String, _ lang: String) -> String {
    let code = normalize(lang)
    if let value = table[code]?[key] { return value }
    if code == "bad", let value = table["ckb"]?[key] { return value }
    return key
  }

  private static let table: [String: [String: String]] = [
    "en": [
      "counter_driver": "Driver",
      "counter_driver_only": "This screen is for the driver.",
      "counter_driver_empty": "Nothing is ready for delivery.",
      "counter_paid": "Paid",
      "counter_pay_on_delivery": "Pay on delivery",
      "counter_handed": "Handed over",
    ],
    "ckb": [
      "counter_driver": "شۆفێر",
      "counter_driver_only": "ئەم پەڕەیە بۆ شۆفێرە.",
      "counter_driver_empty": "ھیچ شتێک ئامادە نییە بۆ گەیاندن.",
      "counter_paid": "پارە دراوە",
      "counter_pay_on_delivery": "پارە لە کاتی گەیاندن",
      "counter_handed": "گەیەندرا",
    ],
    "bad": [
      "counter_driver": "شۆفێر",
      "counter_driver_only": "ئەڤ شاشە بو شۆفێری یە.",
      "counter_driver_empty": "چ شت ئامادە نینە بو گەھاندنێ.",
      "counter_paid": "پارە ھاتیە دان",
      "counter_pay_on_delivery": "پارە ل دەمێ گەھاندنێ",
      "counter_handed": "گەھاندرا",
    ],
    "ar": [
      "counter_driver": "السائق",
      "counter_driver_only": "هذه الشاشة للسائق.",
      "counter_driver_empty": "لا شيء جاهز للتسليم.",
      "counter_paid": "مدفوع",
      "counter_pay_on_delivery": "الدفع عند التسليم",
      "counter_handed": "تم التسليم",
    ],
  ]
}

enum DriverApi {
  static let outboxPrefix = "flutter.lani_counter_v1_"

  static func sellerId(sellerId: String?, userId: String?) -> String {
    let raw = (sellerId ?? userId ?? "local").trimmingCharacters(in: .whitespacesAndNewlines)
    return raw.isEmpty ? "local" : raw
  }

  static func counterRole(_ staff: DriverStaff?) -> DriverRole {
    guard let staff, staff.signedIn else { return .counter }
    let role = staff.role
    let canAdmin = role == "SUPER_ADMIN" || role == "ADMIN"
    let fullAccess = staff.fullAccess || role == "SUPER_ADMIN"
    if canAdmin || fullAccess { return .owner }
    let lowered = role.lowercased()
    if lowered.contains("account") { return .books }
    if lowered.contains("driver") { return .driver }
    if lowered.contains("stock") || lowered.contains("shelf") { return .shelf }
    return .counter
  }

  static func canOpen(_ role: DriverRole) -> Bool {
    role == .driver || role == .owner
  }

  static func visibleOrders(_ orders: [DriverOrder]) -> [DriverOrder] {
    orders.filter { $0.status == "ready" || $0.status == "out" }
  }

  static func load(sellerId: String) -> [DriverOrder] {
    let id = storageId(sellerId)
    switch read(id) {
    case .corrupt:
      return []
    case .missing, .notObject:
      let demo = demoOrders()
      write(id, freshSnapshot(demo))
      return demo
    case .object(var root):
      if isTrue(root["onlineSeeded"]) {
        return parseOrders(root["onlineOrders"])
      }
      let demo = demoOrders()
      root["onlineOrders"] = demo.map { $0.json() }
      root["onlineSeeded"] = true
      write(id, root)
      return demo
    }
  }

  static func orders(sellerId: String) -> [DriverOrder] {
    let id = storageId(sellerId)
    guard case .object(let root) = read(id), isTrue(root["onlineSeeded"]) else { return [] }
    return parseOrders(root["onlineOrders"])
  }

  static func handOver(sellerId: String, orderId: String) {
    let id = storageId(sellerId)
    guard case .object(var root) = read(id) else { return }
    guard var rows = root["onlineOrders"] as? [Any] else { return }
    var changed = false
    for index in rows.indices {
      guard var order = rows[index] as? [String: Any] else { continue }
      if jsonString(order["id"]) == orderId {
        order["status"] = "handed"
        rows[index] = order
        changed = true
      }
    }
    if !changed { return }
    root["onlineOrders"] = rows
    write(id, root)
  }

  static func dial(_ phone: String) {
    guard let url = URL(string: "tel:\(phone)") else { return }
    UIApplication.shared.open(url)
  }

  static func demoOrders() -> [DriverOrder] {
    [
      DriverOrder(
        id: "1042",
        customerName: "لانە",
        phone: "+9647501112233",
        address: "سلێمانی، سەروە",
        paid: true,
        lines: [
          DriverLine(productId: "fav-tea", name: "چا", unitIqd: 100000, qty: 12, stock: 12, note: ""),
        ],
        status: "new"
      ),
      DriverOrder(
        id: "1043",
        customerName: "ئارام",
        phone: "+9647704445566",
        address: "ھەولێر، ئیتاڵی شاری ١",
        paid: false,
        lines: [
          DriverLine(productId: "fav-bread", name: "نان", unitIqd: 1500, qty: 2, stock: 40, note: ""),
        ],
        status: "packing"
      ),
      DriverOrder(
        id: "1048",
        customerName: "شنیا",
        phone: "+9647509998877",
        address: "دھۆک، نۆھەدرا",
        paid: false,
        lines: [
          DriverLine(productId: "fav-oil", name: "ڕۆن", unitIqd: 2500000, qty: 1, stock: 0, note: ""),
        ],
        status: "ready"
      ),
    ]
  }

  private static func storageId(_ sellerId: String) -> String {
    let trimmed = sellerId.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? "local" : trimmed
  }

  private static func key(_ sellerId: String) -> String {
    outboxPrefix + sellerId
  }

  private enum Root {
    case missing
    case corrupt
    case notObject
    case object([String: Any])
  }

  private static func read(_ sellerId: String) -> Root {
    guard let raw = UserDefaults.standard.string(forKey: key(sellerId)), !raw.isEmpty else {
      return .missing
    }
    guard let data = raw.data(using: .utf8) else { return .corrupt }
    do {
      let parsed = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
      guard let map = parsed as? [String: Any] else { return .notObject }
      return .object(deepMap(map))
    } catch {
      return .corrupt
    }
  }

  private static func write(_ sellerId: String, _ object: [String: Any]) {
    guard JSONSerialization.isValidJSONObject(object),
      let data = try? JSONSerialization.data(withJSONObject: object),
      let raw = String(data: data, encoding: .utf8)
    else { return }
    UserDefaults.standard.set(raw, forKey: key(sellerId))
  }

  private static func freshSnapshot(_ orders: [DriverOrder]) -> [String: Any] {
    [
      "day": NSNull(),
      "sales": [Any](),
      "held": [Any](),
      "catalog": [Any](),
      "movements": [Any](),
      "onlineOrders": orders.map { $0.json() },
      "onlineSeeded": true,
      "lastClosed": NSNull(),
    ]
  }

  private static func parseOrders(_ raw: Any?) -> [DriverOrder] {
    guard let rows = raw as? [Any] else { return [] }
    return rows.compactMap(parseOrder)
  }

  private static func parseOrder(_ raw: Any) -> DriverOrder? {
    guard let map = raw as? [String: Any] else { return nil }
    let lines = (map["lines"] as? [Any] ?? []).compactMap(parseLine)
    let status: String
    if map["status"] == nil || map["status"] is NSNull {
      status = "new"
    } else {
      status = jsonString(map["status"])
    }
    return DriverOrder(
      id: jsonString(map["id"]),
      customerName: jsonString(map["customerName"]),
      phone: jsonString(map["phone"]),
      address: jsonString(map["address"]),
      paid: jsonBool(map["paid"]),
      lines: lines,
      status: status
    )
  }

  private static func parseLine(_ raw: Any) -> DriverLine? {
    guard let map = raw as? [String: Any] else { return nil }
    return DriverLine(
      productId: jsonString(map["productId"]),
      name: jsonString(map["name"]),
      unitIqd: jsonInt(map["unitIqd"]),
      qty: jsonInt(map["qty"]),
      stock: jsonInt(map["stock"]),
      note: jsonString(map["note"])
    )
  }

  private static func deepMap(_ map: [String: Any]) -> [String: Any] {
    var copy: [String: Any] = [:]
    for (key, value) in map {
      copy[key] = deepAny(value)
    }
    return copy
  }

  private static func deepAny(_ value: Any) -> Any {
    if value is NSNull { return NSNull() }
    if let map = value as? [String: Any] { return deepMap(map) }
    if let list = value as? [Any] { return list.map { deepAny($0) } }
    return value
  }

  private static func isTrue(_ value: Any?) -> Bool {
    jsonBool(value)
  }

  private static func jsonBool(_ value: Any?) -> Bool {
    guard let number = value as? NSNumber else { return false }
    guard CFGetTypeID(number) == CFBooleanGetTypeID() else { return false }
    return number.boolValue
  }

  private static func jsonString(_ value: Any?) -> String {
    if value == nil || value is NSNull { return "" }
    if let text = value as? String { return text }
    if let number = value as? NSNumber {
      if CFGetTypeID(number) == CFBooleanGetTypeID() {
        return number.boolValue ? "true" : "false"
      }
      let rounded = number.doubleValue.rounded()
      if rounded == number.doubleValue, rounded <= Double(Int.max), rounded >= Double(Int.min) {
        return String(Int(rounded))
      }
      return number.stringValue
    }
    return ""
  }

  private static func jsonInt(_ value: Any?) -> Int {
    if let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() {
      return Int(number.doubleValue.rounded())
    }
    if let text = value as? String {
      return Int(text.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
    }
    return 0
  }
}

@MainActor
final class DriverModel: ObservableObject {
  @Published private(set) var ready = false
  @Published private(set) var orders: [DriverOrder] = []

  let sellerId: String
  let role: DriverRole
  let lang: String

  init(sellerId: String?, userId: String?, staff: DriverStaff?, lang: String) {
    self.sellerId = DriverApi.sellerId(sellerId: sellerId, userId: userId)
    self.role = DriverApi.counterRole(staff)
    self.lang = DriverCopy.normalize(lang)
  }

  func load() {
    orders = DriverApi.visibleOrders(DriverApi.load(sellerId: sellerId))
    ready = true
  }

  func handOver(_ orderId: String) {
    DriverApi.handOver(sellerId: sellerId, orderId: orderId)
    orders = DriverApi.visibleOrders(DriverApi.orders(sellerId: sellerId))
  }

  func t(_ key: String) -> String {
    DriverCopy.text(key, lang)
  }
}

struct DriverScreen: View {
  let sellerId: String?
  let userId: String?
  let staff: DriverStaff?
  let lang: String
  let onBack: () -> Void

  @StateObject private var model: DriverModel

  init(
    sellerId: String?,
    userId: String?,
    staff: DriverStaff?,
    lang: String,
    onBack: @escaping () -> Void
  ) {
    self.sellerId = sellerId
    self.userId = userId
    self.staff = staff
    self.lang = lang
    self.onBack = onBack
    _model = StateObject(
      wrappedValue: DriverModel(sellerId: sellerId, userId: userId, staff: staff, lang: lang)
    )
  }

  var body: some View {
    VStack(spacing: 0) {
      bar
      content
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(DriverPalette.canvas)
    .environment(\.layoutDirection, DriverCopy.rtl(model.lang) ? .rightToLeft : .leftToRight)
    .task { model.load() }
  }

  private var bar: some View {
    HStack(spacing: 8) {
      Button {
        UISelectionFeedbackGenerator().selectionChanged()
        onBack()
      } label: {
        Image(systemName: "chevron.backward")
          .font(.system(size: 20, weight: .semibold))
          .foregroundStyle(DriverPalette.ink)
          .frame(width: 44, height: 44)
      }
      .buttonStyle(.plain)
      Text(model.t("counter_driver"))
        .font(.system(size: 17, weight: .bold))
        .foregroundStyle(DriverPalette.ink)
        .lineLimit(1)
        .frame(maxWidth: .infinity)
      Color.clear.frame(width: 44, height: 44)
    }
    .padding(.horizontal, 8)
    .padding(.top, 8)
  }

  @ViewBuilder
  private var content: some View {
    if !model.ready {
      skeleton
    } else if !DriverApi.canOpen(model.role) {
      message(model.t("counter_driver_only"))
    } else if model.orders.isEmpty {
      message(model.t("counter_driver_empty"))
    } else {
      ScrollView {
        LazyVStack(spacing: 8) {
          ForEach(Array(model.orders.enumerated()), id: \.offset) { _, order in
            DriverCard(order: order, paidLabel: paid(order), action: model.t("counter_handed")) {
              UISelectionFeedbackGenerator().selectionChanged()
              model.handOver(order.id)
            }
          }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 24)
      }
      .animation(.timingCurve(0.33, 1, 0.68, 1, duration: 0.22), value: model.orders)
    }
  }

  private var skeleton: some View {
    ScrollView {
      VStack(spacing: 8) {
        ForEach(0..<3, id: \.self) { _ in
          RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color.white)
            .frame(height: 180)
            .shadow(color: Color.black.opacity(0.039), radius: 4, x: 0, y: 2)
        }
      }
      .padding(16)
    }
  }

  private func message(_ text: String) -> some View {
    VStack {
      Spacer()
      Text(text)
        .font(.system(size: 16))
        .foregroundStyle(DriverPalette.ink)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 32)
      Spacer()
    }
  }

  private func paid(_ order: DriverOrder) -> String {
    model.t(order.paid ? "counter_paid" : "counter_pay_on_delivery")
  }
}

private struct DriverCard: View {
  let order: DriverOrder
  let paidLabel: String
  let action: String
  let onHand: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text("#\(order.id)")
        .font(.system(size: 20, weight: .heavy))
        .monospacedDigit()
        .foregroundStyle(DriverPalette.ink)
      Text(order.customerName)
        .font(.system(size: 18, weight: .bold))
        .foregroundStyle(DriverPalette.ink)
        .padding(.top, 6)
      Button {
        DriverApi.dial(order.phone)
      } label: {
        Text(order.phone)
          .font(.system(size: 18, weight: .heavy))
          .monospacedDigit()
          .foregroundStyle(DriverPalette.emerald)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      .buttonStyle(.plain)
      .padding(.top, 4)
      Text(order.address)
        .font(.system(size: 16))
        .foregroundStyle(DriverPalette.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
      Text(paidLabel)
        .font(.system(size: 16, weight: .bold))
        .foregroundStyle(DriverPalette.ink)
        .padding(.top, 4)
      Button(action: onHand) {
        Text(action)
          .lineLimit(1)
      }
      .buttonStyle(DriverHandButtonStyle())
      .padding(.top, 16)
    }
    .padding(14)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.white)
    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    .shadow(color: Color.black.opacity(0.039), radius: 4, x: 0, y: 2)
  }
}

private struct DriverHandButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 17, weight: .semibold))
      .foregroundStyle(Color.white)
      .frame(maxWidth: .infinity)
      .frame(height: 50)
      .background(configuration.isPressed ? DriverPalette.pressed : DriverPalette.emerald)
      .clipShape(Capsule())
      .animation(.timingCurve(0.33, 1, 0.68, 1, duration: 0.18), value: configuration.isPressed)
  }
}

private enum DriverPalette {
  static let canvas = Color(red: 242 / 255, green: 242 / 255, blue: 247 / 255)
  static let emerald = Color(red: 15 / 255, green: 118 / 255, blue: 110 / 255)
  static let pressed = Color(red: 17 / 255, green: 94 / 255, blue: 89 / 255)
  static let ink = Color.black
}
