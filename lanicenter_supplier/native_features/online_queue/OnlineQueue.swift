import Foundation

// Lani Counter online queue.
// Same orders, status machine, and local store as the supplier Dart counter.
// CounterSync.flush waits 2 seconds, then drops queued sales and shelf counts.
// That call does not use an HTTP endpoint.

struct SaleLine: Equatable {
  var productId: String
  var name: String
  var unitIqd: Int
  var qty: Int
  var stock: Int
  var note: String = ""

  var outOfStock: Bool { stock <= 0 }
  var lineIqd: Int { unitIqd * qty }

  func copy(qty: Int? = nil, stock: Int? = nil, note: String? = nil) -> SaleLine {
    SaleLine(
      productId: productId,
      name: name,
      unitIqd: unitIqd,
      qty: qty ?? self.qty,
      stock: stock ?? self.stock,
      note: note ?? self.note
    )
  }

  func toJson() -> [String: Any] {
    [
      "productId": productId,
      "name": name,
      "unitIqd": unitIqd,
      "qty": qty,
      "stock": stock,
      "note": note,
    ]
  }

  static func fromJson(_ json: [String: Any]) -> SaleLine {
    SaleLine(
      productId: jsonString(json["productId"]),
      name: jsonString(json["name"]),
      unitIqd: jsonInt(json["unitIqd"]),
      qty: jsonInt(json["qty"]),
      stock: jsonInt(json["stock"]),
      note: jsonString(json["note"])
    )
  }
}

struct OnlineOrder: Equatable {
  var id: String
  var customerName: String
  var phone: String
  var address: String
  var paid: Bool
  var lines: [SaleLine]
  var status: String = "new"

  var reservesStock: Bool { status != "handed" }

  func copy(status: String? = nil) -> OnlineOrder {
    OnlineOrder(
      id: id,
      customerName: customerName,
      phone: phone,
      address: address,
      paid: paid,
      lines: lines,
      status: status ?? self.status
    )
  }

  func toJson() -> [String: Any] {
    [
      "id": id,
      "customerName": customerName,
      "phone": phone,
      "address": address,
      "paid": paid,
      "status": status,
      "lines": lines.map { $0.toJson() },
    ]
  }

  static func fromJson(_ json: [String: Any]) -> OnlineOrder {
    let lines: [SaleLine]
    if let raw = json["lines"] as? [Any] {
      lines = raw.compactMap { item in
        guard let row = item as? [String: Any] else { return nil }
        return SaleLine.fromJson(row)
      }
    } else {
      lines = []
    }
    let status: String
    if json["status"] == nil || json["status"] is NSNull {
      status = "new"
    } else {
      status = jsonString(json["status"])
    }
    return OnlineOrder(
      id: jsonString(json["id"]),
      customerName: jsonString(json["customerName"]),
      phone: jsonString(json["phone"]),
      address: jsonString(json["address"]),
      paid: jsonBool(json["paid"]),
      lines: lines,
      status: status
    )
  }

  static func demo() -> [OnlineOrder] {
    [
      OnlineOrder(
        id: "1042",
        customerName: "لانە",
        phone: "+9647501112233",
        address: "سلێمانی، سەروە",
        paid: true,
        lines: [
          SaleLine(productId: "fav-tea", name: "چا", unitIqd: 100000, qty: 12, stock: 12, note: ""),
        ],
        status: "new"
      ),
      OnlineOrder(
        id: "1043",
        customerName: "ئارام",
        phone: "+9647704445566",
        address: "ھەولێر، ئیتاڵی شاری ١",
        paid: false,
        lines: [
          SaleLine(productId: "fav-bread", name: "نان", unitIqd: 1500, qty: 2, stock: 40, note: ""),
        ],
        status: "packing"
      ),
      OnlineOrder(
        id: "1048",
        customerName: "شنیا",
        phone: "+9647509998877",
        address: "دھۆک، نۆھەدرا",
        paid: false,
        lines: [
          SaleLine(productId: "fav-oil", name: "ڕۆن", unitIqd: 2500000, qty: 1, stock: 0, note: ""),
        ],
        status: "ready"
      ),
    ]
  }
}

enum CounterRole: String, Equatable {
  case owner, counter, shelf, driver, books
}

enum OnlineQueueBody: Equatable {
  case loading
  case locked
  case failed
  case empty(syncEnabled: Bool)
  case rows(syncEnabled: Bool)

  var actionEnabled: Bool {
    switch self {
    case .failed:
      return true
    case .empty(let enabled), .rows(let enabled):
      return enabled
    default:
      return false
    }
  }
}

struct OnlineQueueCard: Equatable {
  var orderId: String
  var title: String
  var statusKey: String?
  var statusLabel: String
  var lines: [String]
  var actionKey: String?
  var actionLabel: String?
}

enum OnlineQueueError: Error {
  case unreadable
  case unwritable
}

enum OnlineQueueText {
  static let title = "counter_online"
  static let empty = "counter_online_empty"
  static let sync = "counter_sync"
  static let syncFailed = "counter_sync_failed"
  static let notRole = "counter_not_role"
  static let retry = "retry"
  static let statusNew = "counter_status_new"
  static let statusPacking = "counter_status_packing"
  static let statusReady = "counter_status_ready"
  static let statusOut = "counter_status_out"

  static func text(_ key: String, _ lang: String) -> String {
    if let value = table[lang]?[key] { return value }
    if let value = table["en"]?[key] { return value }
    return key
  }

  private static let table: [String: [String: String]] = [
    "en": [
      title: "Online orders",
      empty: "No online order is waiting.",
      statusNew: "New",
      statusPacking: "Packing",
      statusReady: "Ready",
      statusOut: "Out with the driver",
      sync: "Send waiting sales",
      syncFailed: "The waiting sales did not send.",
      notRole: "This screen is for the person on the counter.",
      retry: "Retry",
    ],
    "ckb": [
      title: "داواکاریی ئەپ",
      empty: "ھیچ داواکارییەکی ئەپ چاوەڕێ نییە.",
      statusNew: "نوێ",
      statusPacking: "ئامادەکردن",
      statusReady: "ئامادەیە",
      statusOut: "لەگەڵ شۆفێردایە",
      sync: "فرۆشتنی چاوەڕوان بنێرە",
      syncFailed: "فرۆشتنی چاوەڕوان نەنێردرا.",
      notRole: "تەنھا کەسی Lani Counter دەتوانێت ئەم پەڕەیە ببینێت.",
      retry: "ھەوڵ بدەرەوە",
    ],
    "bad": [
      title: "داخوازییا ئۆنلاین",
      empty: "چ داخوازییا ئۆنلاین چاڤەڕێ نینە.",
      statusNew: "نوێ",
      statusPacking: "ئامادەکرن",
      statusReady: "ئامادەیە",
      statusOut: "ل گەل شۆفێری",
      sync: "فرۆتنا چاڤەڕێ بنێرە",
      syncFailed: "فرۆتنا چاڤەڕێ نەھاتە ھنارتن.",
      notRole: "ئەڤ شاشە بو کەسێ کاشێرە.",
      retry: "ھەوڵ بدەرەوە",
    ],
    "ar": [
      title: "طلبات أونلاين",
      empty: "لا يوجد طلب أونلاين بالانتظار.",
      statusNew: "جديد",
      statusPacking: "تجهيز",
      statusReady: "جاهز",
      statusOut: "مع السائق",
      sync: "أرسل المبيعات المنتظرة",
      syncFailed: "لم تُرسل المبيعات المنتظرة.",
      notRole: "هذه الشاشة للشخص على الكاشير.",
      retry: "إعادة المحاولة",
    ],
  ]
}

enum OnlineQueue {
  static let flushEmpty = "empty"
  static let skeletonRows = 4
  static let nextStatus = ["new": "packing", "packing": "ready"]

  static func storageKey(_ sellerId: String) -> String {
    "flutter.lani_counter_v1_\(sellerId)"
  }

  static func resolveSellerId(sellerId: String?, userId: String?) -> String {
    let chosen = sellerId ?? userId ?? "local"
    let trimmed = chosen.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? "local" : trimmed
  }

  static func counterRoleOf(signedIn: Bool, role: String, fullAccess: Bool) -> CounterRole {
    if !signedIn { return .counter }
    if fullAccess || role == "SUPER_ADMIN" || role == "ADMIN" { return .owner }
    let lowered = role.lowercased(with: Locale(identifier: "en_US_POSIX"))
    if lowered.contains("account") { return .books }
    if lowered.contains("driver") { return .driver }
    if lowered.contains("stock") || lowered.contains("shelf") { return .shelf }
    return .counter
  }

  static func counterCanSell(_ role: CounterRole) -> Bool {
    role == .owner || role == .counter
  }

  static func visible(_ orders: [OnlineOrder]) -> [OnlineOrder] {
    orders.filter { $0.status != "handed" }
  }

  static func reservedQty(_ orders: [OnlineOrder], productId: String) -> Int {
    var qty = 0
    for order in orders {
      if !order.reservesStock { continue }
      for line in order.lines where line.productId == productId {
        qty += line.qty
      }
    }
    return qty
  }

  static func statusKey(_ status: String) -> String? {
    switch status {
    case "new": return OnlineQueueText.statusNew
    case "packing": return OnlineQueueText.statusPacking
    case "ready": return OnlineQueueText.statusReady
    case "out": return OnlineQueueText.statusOut
    default: return nil
    }
  }

  static func actionKey(_ status: String) -> String? {
    switch status {
    case "new": return OnlineQueueText.statusPacking
    case "packing": return OnlineQueueText.statusReady
    default: return nil
    }
  }

  static func boot(sellerId: String, defaults: UserDefaults = .standard) throws -> [OnlineOrder] {
    var root = try loadRoot(sellerId: sellerId, defaults: defaults)
    if jsonBool(root["onlineSeeded"]) {
      return parseOrders(root["onlineOrders"])
    }
    let seeded = OnlineOrder.demo()
    root["onlineOrders"] = seeded.map { $0.toJson() }
    root["onlineSeeded"] = true
    try saveRoot(sellerId: sellerId, root, defaults: defaults)
    return seeded
  }

  static func advanceOnline(
    sellerId: String,
    orderId: String,
    defaults: UserDefaults = .standard
  ) throws -> [OnlineOrder] {
    try update(sellerId: sellerId, defaults: defaults) { order in
      guard order.id == orderId, let status = nextStatus[order.status] else { return order }
      return order.copy(status: status)
    }
  }

  static func handOver(
    sellerId: String,
    orderId: String,
    defaults: UserDefaults = .standard
  ) throws -> [OnlineOrder] {
    try update(sellerId: sellerId, defaults: defaults) { order in
      order.id == orderId ? order.copy(status: "handed") : order
    }
  }

  static func markOut(
    sellerId: String,
    orderId: String,
    defaults: UserDefaults = .standard
  ) throws -> [OnlineOrder] {
    try update(sellerId: sellerId, defaults: defaults) { order in
      if order.id == orderId && order.status == "ready" {
        return order.copy(status: "out")
      }
      return order
    }
  }

  static func flush(sellerId: String, defaults: UserDefaults = .standard) async throws -> String? {
    let saleIds = try pendingIds(sellerId: sellerId, key: "sales", defaults: defaults)
    let movementIds = try pendingIds(sellerId: sellerId, key: "movements", defaults: defaults)
    if saleIds.isEmpty && movementIds.isEmpty { return flushEmpty }
    try await Task.sleep(nanoseconds: 2_000_000_000)
    if !saleIds.isEmpty {
      try remove(sellerId: sellerId, key: "sales", ids: Set(saleIds), defaults: defaults)
    }
    if !movementIds.isEmpty {
      try remove(sellerId: sellerId, key: "movements", ids: Set(movementIds), defaults: defaults)
    }
    return nil
  }

  private static func update(
    sellerId: String,
    defaults: UserDefaults,
    _ change: (OnlineOrder) -> OnlineOrder
  ) throws -> [OnlineOrder] {
    let updated = try boot(sellerId: sellerId, defaults: defaults).map(change)
    try writeOrders(sellerId: sellerId, orders: updated, defaults: defaults)
    return updated
  }

  private static func writeOrders(
    sellerId: String,
    orders: [OnlineOrder],
    defaults: UserDefaults
  ) throws {
    var root = try loadRoot(sellerId: sellerId, defaults: defaults)
    root["onlineOrders"] = orders.map { $0.toJson() }
    root["onlineSeeded"] = true
    try saveRoot(sellerId: sellerId, root, defaults: defaults)
  }

  private static func pendingIds(
    sellerId: String,
    key: String,
    defaults: UserDefaults
  ) throws -> [String] {
    let root = try loadRoot(sellerId: sellerId, defaults: defaults)
    guard let list = root[key] as? [Any] else { return [] }
    var ids: [String] = []
    for item in list {
      guard let row = item as? [String: Any] else { continue }
      let status = row["status"] == nil || row["status"] is NSNull
        ? "queued"
        : jsonString(row["status"])
      if status == "queued" {
        ids.append(jsonString(row["id"]))
      }
    }
    return ids
  }

  private static func remove(
    sellerId: String,
    key: String,
    ids: Set<String>,
    defaults: UserDefaults
  ) throws {
    if ids.isEmpty { return }
    var root = try loadRoot(sellerId: sellerId, defaults: defaults)
    root[key] = filtered(root[key], dropping: ids)
    try saveRoot(sellerId: sellerId, root, defaults: defaults)
  }

  private static func filtered(_ raw: Any?, dropping ids: Set<String>) -> [[String: Any]] {
    guard let list = raw as? [Any] else { return [] }
    return list.compactMap { item in
      guard let row = item as? [String: Any] else { return nil }
      if ids.contains(jsonString(row["id"])) { return nil }
      return row
    }
  }

  private static func parseOrders(_ raw: Any?) -> [OnlineOrder] {
    guard let list = raw as? [Any] else { return [] }
    return list.compactMap { item in
      guard let row = item as? [String: Any] else { return nil }
      return OnlineOrder.fromJson(row)
    }
  }

  private static func loadRoot(sellerId: String, defaults: UserDefaults) throws -> [String: Any] {
    guard let raw = defaults.string(forKey: storageKey(sellerId)), !raw.isEmpty else { return [:] }
    guard let data = raw.data(using: .utf8) else { throw OnlineQueueError.unreadable }
    let object: Any
    do {
      object = try JSONSerialization.jsonObject(with: data)
    } catch {
      throw OnlineQueueError.unreadable
    }
    guard let root = object as? [String: Any] else { return [:] }
    return root
  }

  private static func saveRoot(sellerId: String, _ root: [String: Any], defaults: UserDefaults) throws {
    if !JSONSerialization.isValidJSONObject(root) { throw OnlineQueueError.unwritable }
    let data: Data
    do {
      data = try JSONSerialization.data(withJSONObject: root)
    } catch {
      throw OnlineQueueError.unwritable
    }
    guard let raw = String(data: data, encoding: .utf8) else { throw OnlineQueueError.unwritable }
    defaults.set(raw, forKey: storageKey(sellerId))
  }
}

final class OnlineQueueModel {
  var ready = false
  var syncing = false
  var syncError = false
  var canSell = true
  private(set) var sellerId = "local"
  private(set) var orders: [OnlineOrder] = []
  private var alive = true

  var visible: [OnlineOrder] { OnlineQueue.visible(orders) }

  var body: OnlineQueueBody {
    if !ready { return .loading }
    if !canSell { return .locked }
    if syncError { return .failed }
    if visible.isEmpty { return .empty(syncEnabled: !syncing) }
    return .rows(syncEnabled: !syncing)
  }

  func close() {
    alive = false
  }

  func boot(sellerId: String?, userId: String?, role: String, fullAccess: Bool, signedIn: Bool) throws {
    self.sellerId = OnlineQueue.resolveSellerId(sellerId: sellerId, userId: userId)
    canSell = OnlineQueue.counterCanSell(
      OnlineQueue.counterRoleOf(signedIn: signedIn, role: role, fullAccess: fullAccess)
    )
    orders = try OnlineQueue.boot(sellerId: self.sellerId)
    ready = true
  }

  func reservedQty(_ productId: String) -> Int {
    OnlineQueue.reservedQty(orders, productId: productId)
  }

  func advance(_ orderId: String) throws {
    orders = try OnlineQueue.advanceOnline(sellerId: sellerId, orderId: orderId)
  }

  func handOver(_ orderId: String) throws {
    orders = try OnlineQueue.handOver(sellerId: sellerId, orderId: orderId)
  }

  func markOut(_ orderId: String) throws {
    orders = try OnlineQueue.markOut(sellerId: sellerId, orderId: orderId)
  }

  func sync() async {
    if syncing || !alive { return }
    syncing = true
    syncError = false
    do {
      _ = try await OnlineQueue.flush(sellerId: sellerId)
      guard alive else { return }
      syncing = false
    } catch {
      guard alive else { return }
      syncing = false
      syncError = true
    }
  }

  func cards(lang: String) -> [OnlineQueueCard] {
    visible.map { order in
      let key = OnlineQueue.statusKey(order.status)
      let action = OnlineQueue.actionKey(order.status)
      return OnlineQueueCard(
        orderId: order.id,
        title: "#\(order.id)  \(order.customerName)",
        statusKey: key,
        statusLabel: key.map { OnlineQueueText.text($0, lang) } ?? order.status,
        lines: order.lines.map { "\($0.qty)  \($0.name)" },
        actionKey: action,
        actionLabel: action.map { OnlineQueueText.text($0, lang) }
      )
    }
  }

  func banner(lang: String) -> String? {
    switch body {
    case .locked:
      return OnlineQueueText.text(OnlineQueueText.notRole, lang)
    case .failed:
      return OnlineQueueText.text(OnlineQueueText.syncFailed, lang)
    case .empty:
      return OnlineQueueText.text(OnlineQueueText.empty, lang)
    default:
      return nil
    }
  }

  func actionTitle(lang: String) -> String? {
    switch body {
    case .failed:
      return OnlineQueueText.text(OnlineQueueText.retry, lang)
    case .empty, .rows:
      return OnlineQueueText.text(OnlineQueueText.sync, lang)
    default:
      return nil
    }
  }
}

private func jsonBool(_ raw: Any?) -> Bool {
  guard let number = raw as? NSNumber else { return false }
  if CFGetTypeID(number) != CFBooleanGetTypeID() { return false }
  return number.boolValue
}

private func jsonInt(_ raw: Any?) -> Int {
  guard let raw, !(raw is NSNull) else { return 0 }
  if let number = raw as? NSNumber {
    if CFGetTypeID(number) == CFBooleanGetTypeID() { return 0 }
    let value = number.doubleValue
    if value.isNaN || value.isInfinite { return 0 }
    let rounded = value.rounded()
    if rounded >= Double(Int.max) { return Int.max }
    if rounded <= Double(Int.min) { return Int.min }
    return Int(rounded)
  }
  if let text = raw as? String { return Int(text) ?? 0 }
  return 0
}

private func jsonString(_ raw: Any?) -> String {
  guard let raw, !(raw is NSNull) else { return "" }
  if let text = raw as? String { return text }
  if let number = raw as? NSNumber {
    if CFGetTypeID(number) == CFBooleanGetTypeID() {
      return number.boolValue ? "true" : "false"
    }
    let value = number.doubleValue
    if value.rounded() == value, value <= Double(Int.max), value >= Double(Int.min) {
      return String(Int(value))
    }
    return String(value)
  }
  return String(describing: raw)
}
