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

struct PosCatalog {
  var categories: [PosCategory]
  var products: [PosProduct]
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
    return PosCatalog(categories: categories, products: products, opened: true)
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
    let fields = ["id", "name", "barcode", "categoryId", "categoryName", "price", "wholesalePrice", "wholesalerPrice", "stock"]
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
          stock: sqlite3_column_type(stmt, 8) == SQLITE_NULL ? 0 : Int(sqlite3_column_int64(stmt, 8))
        )
      )
    }
    return rows.sorted {
      $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
    }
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
