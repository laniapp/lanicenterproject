import Foundation
import SQLite3

struct PosCategory: Identifiable, Equatable {
  let id: String
  let name: String
  let order: Int
}

struct PosProduct: Identifiable, Equatable {
  let id: String
  let name: String
  let barcode: String
  let categoryId: String
  let categoryName: String
  let retail: Double
  let wholesale: Double
  let wholesaler: Double
  let stock: Int
  var imagePaths: [String] = []
  var unitsPerPack: Int = 1

  var displayName: String {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    if !trimmed.isEmpty { return trimmed }
    let code = barcode.trimmingCharacters(in: .whitespacesAndNewlines)
    if !code.isEmpty { return code }
    return "Unnamed"
  }

  func unitPrice(for mode: PosPriceMode) -> Double? {
    let value: Double
    switch mode {
    case .retail:
      value = retail
    case .wholesale:
      value = wholesale
    case .wholesaler:
      value = wholesaler
    }
    return value > 0 ? value : nil
  }
}

enum PosPriceMode: String, CaseIterable, Identifiable {
  case retail
  case wholesale
  case wholesaler

  var id: String { rawValue }

  var label: String {
    switch self {
    case .retail:
      return "Retail"
    case .wholesale:
      return "Wholesale"
    case .wholesaler:
      return "Wholesaler"
    }
  }
}

struct PosStaff {
  let id: String
  let username: String
  let name: String
  let role: String
  let password: String
}

struct PosCustomer: Identifiable, Equatable {
  let id: String
  let name: String
}

struct PosSyncSnapshot {
  var opened: Bool
  var pending: Int
  var lastError: String

  static let closed = PosSyncSnapshot(opened: false, pending: 0, lastError: "")
}

struct PosCatalog {
  var categories: [PosCategory]
  var products: [PosProduct]
  var users: [PosStaff] = []
  var customers: [PosCustomer] = []
  var sync: PosSyncSnapshot = .closed
  var opened: Bool

  static let closed = PosCatalog(categories: [], products: [], opened: false)
}

enum PosMoney {
  private static let formatter: NumberFormatter = {
    let formatter = NumberFormatter()
    formatter.numberStyle = .decimal
    formatter.maximumFractionDigits = 0
    formatter.minimumFractionDigits = 0
    formatter.usesGroupingSeparator = true
    formatter.groupingSeparator = ","
    return formatter
  }()

  static func roundTotal(_ value: Double) -> Double {
    (value / 250.0).rounded(.toNearestOrAwayFromZero) * 250.0
  }

  static func text(_ value: Double) -> String {
    let whole = value.rounded(.toNearestOrAwayFromZero)
    return formatter.string(from: NSNumber(value: whole)) ?? String(Int(whole))
  }
}

/// Read-only open of the cashier SQLite file. No migrations and no writes.
enum PosShopDatabase {
  static func load() -> PosCatalog {
    guard let path = existingPath() else { return .closed }
    var handle: OpaquePointer?
    let opened = path.withCString { pointer in
      sqlite3_open_v2(pointer, &handle, SQLITE_OPEN_READONLY, nil)
    }
    guard opened == SQLITE_OK, let db = handle else {
      sqlite3_close(handle)
      return .closed
    }
    defer { sqlite3_close(db) }
    sqlite3_busy_timeout(db, 200)
    sqlite3_exec(db, "PRAGMA query_only = ON", nil, nil, nil)
    guard tableExists(db, "products"), columns(db, "products").contains("id"), columns(db, "products").contains("name") else {
      return .closed
    }
    let categories = tableExists(db, "categories") ? readCategories(db) : []
    let products = readProducts(db)
    let users = tableExists(db, "users") ? readUsers(db) : []
    let customers = tableExists(db, "customers") ? readCustomers(db) : []
    let sync = tableExists(db, "sync_outbox") ? readSync(db) : .closed
    return PosCatalog(
      categories: categories,
      products: products,
      users: users,
      customers: customers,
      sync: sync,
      opened: true
    )
  }

  private static func existingPath() -> String? {
    let files = FileManager.default
    guard let support = files.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
      return nil
    }
    let legacy = support
      .deletingLastPathComponent()
      .appendingPathComponent("sana_center", isDirectory: true)
      .appendingPathComponent("databace", isDirectory: true)
      .appendingPathComponent("sana_center.db")
    if files.fileExists(atPath: legacy.path) { return legacy.path }
    let current = support
      .appendingPathComponent("lanicenter_pos", isDirectory: true)
      .appendingPathComponent("databace", isDirectory: true)
      .appendingPathComponent("lanicenter_pos.db")
    if files.fileExists(atPath: current.path) { return current.path }
    return nil
  }

  private static func tableExists(_ db: OpaquePointer, _ name: String) -> Bool {
    let sql: String
    switch name {
    case "products":
      sql = "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'products' LIMIT 1"
    case "categories":
      sql = "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'categories' LIMIT 1"
    case "users":
      sql = "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'users' LIMIT 1"
    case "customers":
      sql = "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'customers' LIMIT 1"
    case "sync_outbox":
      sql = "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'sync_outbox' LIMIT 1"
    default:
      return false
    }
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return false }
    defer { sqlite3_finalize(stmt) }
    return sqlite3_step(stmt) == SQLITE_ROW
  }

  private static func columns(_ db: OpaquePointer, _ table: String) -> Set<String> {
    let sql: String
    switch table {
    case "products":
      sql = "PRAGMA table_info(products)"
    case "categories":
      sql = "PRAGMA table_info(categories)"
    case "users":
      sql = "PRAGMA table_info(users)"
    case "customers":
      sql = "PRAGMA table_info(customers)"
    case "sync_outbox":
      sql = "PRAGMA table_info(sync_outbox)"
    default:
      return []
    }
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
    defer { sqlite3_finalize(stmt) }
    var names = Set<String>()
    while sqlite3_step(stmt) == SQLITE_ROW {
      names.insert(text(stmt, 1))
    }
    return names
  }

  private static func readCategories(_ db: OpaquePointer) -> [PosCategory] {
    let cols = columns(db, "categories")
    guard cols.contains("id"), cols.contains("name") else { return [] }
    let sql = "SELECT \(selectList(cols, ["id", "name", "orderIndex"])) FROM categories"
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
    defer { sqlite3_finalize(stmt) }
    var rows: [PosCategory] = []
    while sqlite3_step(stmt) == SQLITE_ROW {
      let id = text(stmt, 0).trimmingCharacters(in: .whitespacesAndNewlines)
      let name = text(stmt, 1).trimmingCharacters(in: .whitespacesAndNewlines)
      if id.isEmpty || name.isEmpty { continue }
      let order = sqlite3_column_type(stmt, 2) == SQLITE_NULL ? 0 : Int(sqlite3_column_int64(stmt, 2))
      rows.append(PosCategory(id: id, name: name, order: order))
    }
    return rows.sorted { lhs, rhs in
      if lhs.order != rhs.order { return lhs.order < rhs.order }
      return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
    }
  }

  private static func readProducts(_ db: OpaquePointer) -> [PosProduct] {
    let cols = columns(db, "products")
    guard cols.contains("id"), cols.contains("name") else { return [] }
    let fields = ["id", "name", "barcode", "categoryId", "categoryName", "price", "wholesalePrice", "wholesalerPrice", "stock", "imagesJson", "imagePath", "unitsPerPack"]
    let sql = "SELECT \(selectList(cols, fields)) FROM products"
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
    defer { sqlite3_finalize(stmt) }
    var rows: [PosProduct] = []
    while sqlite3_step(stmt) == SQLITE_ROW {
      let id = text(stmt, 0).trimmingCharacters(in: .whitespacesAndNewlines)
      if id.isEmpty { continue }
      rows.append(
        PosProduct(
          id: id,
          name: text(stmt, 1),
          barcode: text(stmt, 2),
          categoryId: text(stmt, 3),
          categoryName: text(stmt, 4),
          retail: number(stmt, 5),
          wholesale: number(stmt, 6),
          wholesaler: number(stmt, 7),
          stock: sqlite3_column_type(stmt, 8) == SQLITE_NULL ? 0 : Int(sqlite3_column_int64(stmt, 8)),
          imagePaths: imagePaths(json: text(stmt, 9), single: text(stmt, 10)),
          unitsPerPack: max(1, sqlite3_column_type(stmt, 11) == SQLITE_NULL ? 1 : Int(sqlite3_column_int64(stmt, 11)))
        )
      )
    }
    return rows.sorted {
      $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
    }
  }

  private static func imagePaths(json: String, single: String) -> [String] {
    let parts = json.split(separator: "|").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    if !parts.isEmpty { return parts }
    let one = single.trimmingCharacters(in: .whitespacesAndNewlines)
    return one.isEmpty ? [] : [one]
  }

  private static func readUsers(_ db: OpaquePointer) -> [PosStaff] {
    let cols = columns(db, "users")
    guard cols.contains("id"), cols.contains("username"), cols.contains("password") else { return [] }
    let sql = "SELECT \(selectList(cols, ["id", "username", "password", "name", "role", "isHidden"])) FROM users"
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
    defer { sqlite3_finalize(stmt) }
    var rows: [PosStaff] = []
    while sqlite3_step(stmt) == SQLITE_ROW {
      let hidden = sqlite3_column_type(stmt, 5) == SQLITE_NULL ? 0 : Int(sqlite3_column_int64(stmt, 5))
      if hidden == 1 { continue }
      let id = text(stmt, 0).trimmingCharacters(in: .whitespacesAndNewlines)
      let username = text(stmt, 1).trimmingCharacters(in: .whitespacesAndNewlines)
      if id.isEmpty || username.isEmpty { continue }
      rows.append(PosStaff(id: id, username: username, name: text(stmt, 3), role: text(stmt, 4), password: text(stmt, 2)))
    }
    return rows
  }

  private static func readCustomers(_ db: OpaquePointer) -> [PosCustomer] {
    let cols = columns(db, "customers")
    guard cols.contains("id"), cols.contains("name") else { return [] }
    let sql = "SELECT \(selectList(cols, ["id", "name"])) FROM customers"
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
    defer { sqlite3_finalize(stmt) }
    var rows: [PosCustomer] = []
    while sqlite3_step(stmt) == SQLITE_ROW {
      let id = text(stmt, 0).trimmingCharacters(in: .whitespacesAndNewlines)
      let name = text(stmt, 1).trimmingCharacters(in: .whitespacesAndNewlines)
      if id.isEmpty || name.isEmpty { continue }
      rows.append(PosCustomer(id: id, name: name))
    }
    return rows.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
  }

  private static func readSync(_ db: OpaquePointer) -> PosSyncSnapshot {
    let cols = columns(db, "sync_outbox")
    guard cols.contains("synced") else { return .closed }
    var pending = 0
    var countStmt: OpaquePointer?
    if sqlite3_prepare_v2(db, "SELECT COUNT(*) FROM sync_outbox WHERE synced = 0", -1, &countStmt, nil) == SQLITE_OK, let countStmt {
      if sqlite3_step(countStmt) == SQLITE_ROW {
        pending = Int(sqlite3_column_int64(countStmt, 0))
      }
      sqlite3_finalize(countStmt)
    }
    var lastError = ""
    if cols.contains("last_error") {
      let order = cols.contains("created_at") ? " ORDER BY created_at DESC" : ""
      let sql = "SELECT last_error FROM sync_outbox WHERE last_error IS NOT NULL AND last_error != ''\(order) LIMIT 1"
      var errStmt: OpaquePointer?
      if sqlite3_prepare_v2(db, sql, -1, &errStmt, nil) == SQLITE_OK, let errStmt {
        if sqlite3_step(errStmt) == SQLITE_ROW {
          lastError = text(errStmt, 0)
        }
        sqlite3_finalize(errStmt)
      }
    }
    return PosSyncSnapshot(opened: true, pending: pending, lastError: lastError)
  }

  private static func selectList(_ cols: Set<String>, _ fields: [String]) -> String {
    fields.map { field in
      cols.contains(field) ? field : "NULL AS \(field)"
    }.joined(separator: ", ")
  }

  private static func text(_ stmt: OpaquePointer, _ index: Int32) -> String {
    if sqlite3_column_type(stmt, index) == SQLITE_NULL { return "" }
    guard let raw = sqlite3_column_text(stmt, index) else { return "" }
    return String(cString: raw)
  }

  private static func number(_ stmt: OpaquePointer, _ index: Int32) -> Double {
    if sqlite3_column_type(stmt, index) == SQLITE_NULL { return 0 }
    return sqlite3_column_double(stmt, index)
  }
}
