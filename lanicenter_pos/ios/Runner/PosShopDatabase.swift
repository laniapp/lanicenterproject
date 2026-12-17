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
  var phone: String = ""
  var address: String = ""
  var totalDebt: Double = 0
}

struct PosDelivery: Identifiable, Equatable {
  let id: String
  let customerName: String
  let status: String
  let total: Double
}

struct PosSaleReport {
  var count: Int
  var cash: Double
  var credit: Double
}

struct PosBarcodeRow: Identifiable, Equatable {
  let id: String
  let name: String
  let barcode: String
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
struct PosSaleLineInput {
  var productId: String
  var name: String
  var quantity: Int
  var unitPrice: Double
  var variant: String
}

struct PosSaleInput {
  var method: String
  var customerId: String?
  var customerName: String
  var userId: String
  var lines: [PosSaleLineInput]
  var subtotal: Double
  var discount: Double
  var amountPaid: Double
  var changeDue: Double
  var debtAmount: Double
  var allowOversell: Bool
}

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
    case "deliveries":
      sql = "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'deliveries' LIMIT 1"
    case "sale_invoices":
      sql = "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'sale_invoices' LIMIT 1"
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
    let sql = "SELECT \(selectList(cols, ["id", "name", "phone", "address", "totalDebt"])) FROM customers"
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
    defer { sqlite3_finalize(stmt) }
    var rows: [PosCustomer] = []
    while sqlite3_step(stmt) == SQLITE_ROW {
      let id = text(stmt, 0).trimmingCharacters(in: .whitespacesAndNewlines)
      let name = text(stmt, 1).trimmingCharacters(in: .whitespacesAndNewlines)
      if id.isEmpty || name.isEmpty { continue }
      rows.append(PosCustomer(id: id, name: name, phone: text(stmt, 2), address: text(stmt, 3), totalDebt: number(stmt, 4)))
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

  /// Same local write as SaleInvoiceProvider.addSaleInvoice, then the outbox rows it queues.
  static func saveSale(_ input: PosSaleInput) -> String? {
    guard !input.lines.isEmpty, let path = existingPath() else { return nil }
    for line in input.lines where line.productId.isEmpty || line.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || line.quantity <= 0 {
      return nil
    }
    var handle: OpaquePointer?
    let opened = path.withCString { sqlite3_open_v2($0, &handle, SQLITE_OPEN_READWRITE, nil) }
    guard opened == SQLITE_OK, let db = handle else {
      sqlite3_close(handle)
      return nil
    }
    defer { sqlite3_close(db) }
    sqlite3_busy_timeout(db, 2000)
    sqlite3_exec(db, "PRAGMA foreign_keys = ON", nil, nil, nil)
    guard tableExists(db, "sale_invoices"),
          tableExists(db, "sale_invoice_items"),
          tableExists(db, "products"),
          tableExists(db, "counters"),
          tableExists(db, "sync_outbox"),
          tableExists(db, "stock_movements"),
          tableExists(db, "stock_balances"),
          tableExists(db, "locations") else { return nil }
    if input.method == "debt" {
      guard tableExists(db, "customers"), tableExists(db, "debt_transactions"), input.customerId != nil else { return nil }
    }
    let locationId = saleLocation(db)
    if !input.allowOversell {
      var need: [String: Int] = [:]
      for line in input.lines { need[line.productId, default: 0] += line.quantity }
      for (productId, qty) in need {
        let available = availableQty(db, productId)
        if qty > available { return nil }
      }
    }
    guard sqlite3_exec(db, "BEGIN IMMEDIATE", nil, nil, nil) == SQLITE_OK else { return nil }
    itemPayloads = []
    let invoiceId = UUID().uuidString.lowercased()
    let nowLocal = isoLocal()
    var movements: [[String: Any]] = []
    var balances: [[String: Any]] = []
    let saved: Bool = {
      let counterRows = queryRows(db, "SELECT value FROM counters WHERE key = ?", ["sale_invoice_id"])
      let current = counterRows.first.flatMap { $0["value"] as? Int } ?? 0
      let next = current + 1
      let counterSQL = counterRows.isEmpty
        ? "INSERT INTO counters (key, value) VALUES (?, ?)"
        : "UPDATE counters SET value = ? WHERE key = ?"
      let counterOK = counterRows.isEmpty
        ? execute(db, counterSQL, ["sale_invoice_id", next])
        : execute(db, counterSQL, [next, "sale_invoice_id"])
      guard counterOK else { return false }
      guard execute(db, """
        INSERT INTO sale_invoices (
          id, customerId, customerName, paymentMethod, totalAmount, totalAmountUsd,
          discount, discountUsd, amountPaid, amountPaidUsd, changeDue, changeDueUsd,
          date, userId, status, accountantNotes
        ) VALUES (?, ?, ?, ?, ?, 0, ?, 0, ?, 0, ?, 0, ?, ?, 'normal', '')
        """, [
          invoiceId, input.customerId as Any, input.customerName, input.method,
          input.subtotal, input.discount, input.amountPaid, input.changeDue, nowLocal, input.userId,
        ]) else { return false }
      for (index, line) in input.lines.enumerated() {
        let itemId = UUID().uuidString.lowercased()
        let wac = productWac(db, line.productId)
        let image = line.variant.isEmpty ? nil : line.variant
        guard execute(db, """
          INSERT INTO sale_invoice_items (
            invoiceId, remoteId, productId, productName, quantity, purchasePrice, salePrice,
            note, wacAtSale, selectedImagePath, purchasePriceUsd, purchasePriceIqd,
            salePriceUsd, salePriceIqd
          ) VALUES (?, ?, ?, ?, ?, 0, ?, NULL, ?, ?, 0, 0, 0, ?)
          """, [
            invoiceId, itemId, line.productId, line.name, line.quantity, line.unitPrice,
            wac, image as Any, line.unitPrice,
          ]) else { return false }
        let moveId = "\(Int(Date().timeIntervalSince1970 * 1_000_000) + index)_\(line.productId)"
        let created = isoLocal()
        guard execute(db, """
          INSERT INTO stock_movements (
            id, productId, locationId, toLocationId, lotId, qty, type, refType, refId, userId, note, createdAt, unitCost
          ) VALUES (?, ?, ?, NULL, NULL, ?, 'sale', 'sale', ?, ?, NULL, ?, ?)
          """, [moveId, line.productId, locationId, -line.quantity, invoiceId, input.userId, created, wac]) else { return false }
        let currentQty = queryInt(db, "SELECT qty FROM stock_balances WHERE productId = ? AND locationId = ?", [line.productId, locationId]) ?? 0
        var nextQty = currentQty - line.quantity
        if nextQty < 0 { nextQty = 0 }
        guard execute(db, """
          INSERT OR REPLACE INTO stock_balances (productId, locationId, qty, updatedAt) VALUES (?, ?, ?, ?)
          """, [line.productId, locationId, nextQty, created]) else { return false }
        let sellable = sellableQty(db, line.productId)
        _ = execute(db, "UPDATE products SET stock = ?, currentWac = ? WHERE id = ?", [sellable, wac, line.productId])
        movements.append([
          "id": moveId, "productId": line.productId, "locationId": locationId,
          "qty": -line.quantity, "type": "sale", "refType": "sale", "refId": invoiceId,
          "userId": input.userId, "createdAt": created, "unitCost": wac,
        ])
        balances.append([
          "id": "\(line.productId)|\(locationId)", "productId": line.productId,
          "locationId": locationId, "qty": nextQty, "updatedAt": created,
        ])
        itemPayloads.append((itemId, line, wac, image))
      }
      return true
    }()
    if !saved || sqlite3_exec(db, "COMMIT", nil, nil, nil) != SQLITE_OK {
      sqlite3_exec(db, "ROLLBACK", nil, nil, nil)
      return nil
    }
    var counterValue = queryInt(db, "SELECT value FROM counters WHERE key = ?", ["sale_invoice_id"]) ?? 0
    enqueue(db, "counters", "sale_invoice_id", ["key": "sale_invoice_id", "value": counterValue])
    enqueue(db, "sale_invoices", invoiceId, [
      "customerId": input.customerId as Any, "customerName": input.customerName,
      "paymentMethod": input.method, "totalAmount": input.subtotal, "totalAmountUsd": 0,
      "discount": input.discount, "discountUsd": 0, "amountPaid": input.amountPaid,
      "amountPaidUsd": 0, "changeDue": input.changeDue, "changeDueUsd": 0,
      "date": nowLocal, "userId": input.userId, "status": "normal", "accountantNotes": "",
    ])
    for (itemId, line, wac, image) in itemPayloads {
      enqueue(db, "sale_invoice_items", itemId, [
        "invoiceId": invoiceId, "productId": line.productId, "productName": line.name,
        "quantity": line.quantity, "purchasePrice": 0, "salePrice": line.unitPrice,
        "wacAtSale": wac, "selectedImagePath": image as Any, "purchasePriceUsd": 0,
        "purchasePriceIqd": 0, "salePriceUsd": 0, "salePriceIqd": line.unitPrice,
      ])
    }
    for row in movements {
      if let id = row["id"] as? String { enqueue(db, "stock_movements", id, row) }
    }
    for row in balances {
      if let id = row["id"] as? String { enqueue(db, "stock_balances", id, row) }
    }
    if input.method == "debt", let customerId = input.customerId, input.debtAmount > 0 {
      recordDebt(db, customerId: customerId, invoiceId: invoiceId, amountIqd: input.debtAmount)
    }
    return invoiceId
  }

  private static var itemPayloads: [(String, PosSaleLineInput, Double, String?)] = []

  private static func recordDebt(_ db: OpaquePointer, customerId: String, invoiceId: String, amountIqd: Double) {
    let rate = exchangeRate()
    let amountUsd = rate > 0 ? amountIqd / rate : amountIqd
    let debtId = isoLocal()
    let when = isoLocal()
    guard sqlite3_exec(db, "BEGIN IMMEDIATE", nil, nil, nil) == SQLITE_OK else { return }
    let inserted = execute(db, """
      INSERT INTO debt_transactions (
        id, customerId, description, amountIqd, amountUsd, exchangeRate, type, date
      ) VALUES (?, ?, ?, ?, ?, ?, 'TransactionType.debt', ?)
      """, [debtId, customerId, "Sale #\(invoiceId)", amountIqd, amountUsd, rate, when])
    let rows = queryRows(db, "SELECT totalDebt FROM customers WHERE id = ?", [customerId])
    let current = (rows.first?["totalDebt"] as? Double) ?? 0
    var nextDebt = current + amountIqd
    if nextDebt < 0 { nextDebt = 0 }
    let updated = execute(db, "UPDATE customers SET totalDebt = ? WHERE id = ?", [nextDebt, customerId])
    guard inserted, updated, sqlite3_exec(db, "COMMIT", nil, nil, nil) == SQLITE_OK else {
      sqlite3_exec(db, "ROLLBACK", nil, nil, nil)
      return
    }
    enqueue(db, "debt_transactions", debtId, [
      "customerId": customerId, "description": "Sale #\(invoiceId)", "amountIqd": amountIqd,
      "amountUsd": amountUsd, "exchangeRate": rate, "type": "TransactionType.debt", "date": when,
    ])
    let customer = queryRows(db, "SELECT id, name, phone, address, totalDebt FROM customers WHERE id = ?", [customerId]).first
    enqueue(db, "customers", customerId, [
      "name": customer?["name"] as Any, "phone": customer?["phone"] as Any,
      "address": customer?["address"] as Any, "totalDebt": nextDebt,
    ])
  }

  private static func saleLocation(_ db: OpaquePointer) -> String {
    if let id = queryText(db, "SELECT id FROM locations WHERE isDefaultSale = 1 AND isActive = 1 ORDER BY sortOrder ASC LIMIT 1", []) {
      return id
    }
    return "loc_main_store"
  }

  private static func availableQty(_ db: OpaquePointer, _ productId: String) -> Int {
    let sellable = sellableQty(db, productId)
    let reserved = tableExists(db, "stock_reservations")
      ? (queryInt(db, "SELECT COALESCE(SUM(qty), 0) FROM stock_reservations WHERE productId = ? AND status = 'active'", [productId]) ?? 0)
      : 0
    return max(0, sellable - reserved)
  }

  private static func sellableQty(_ db: OpaquePointer, _ productId: String) -> Int {
    queryInt(db, """
      SELECT COALESCE(SUM(b.qty), 0) FROM stock_balances b
      INNER JOIN locations l ON l.id = b.locationId
      WHERE b.productId = ? AND l.isSellable = 1 AND l.isActive = 1
      """, [productId]) ?? 0
  }

  private static func productWac(_ db: OpaquePointer, _ productId: String) -> Double {
    queryDouble(db, "SELECT currentWac FROM products WHERE id = ?", [productId]) ?? 0
  }

  private static func exchangeRate() -> Double {
    let defaults = UserDefaults.standard
    if let value = defaults.object(forKey: "flutter.usdToIqd") as? Double, value > 0 { return value }
    if let value = defaults.object(forKey: "flutter.usdToIqd") as? String, let number = Double(value), number > 0 {
      return number
    }
    return 1500
  }

  private static func enqueue(_ db: OpaquePointer, _ entityType: String, _ entityId: String, _ fields: [String: Any]) {
    var payload = fields
    payload["id"] = entityId
    payload["updatedAt"] = isoUtc()
    payload["rowVersion"] = 1
    let cleaned = payload.mapValues { value -> Any in
      if value is NSNull { return NSNull() }
      return value
    }
    guard let json = jsonText(cleaned) else { return }
    let outboxId = UUID().uuidString.lowercased()
    _ = execute(db, """
      INSERT INTO sync_outbox (
        id, entity_type, entity_id, operation, payload_json, row_version, device_id, created_at, synced
      ) VALUES (?, ?, ?, 'upsert', ?, 1, NULL, ?, 0)
      """, [outboxId, entityType, entityId, json, isoUtc()])
  }

  private static func jsonText(_ object: [String: Any]) -> String? {
    guard JSONSerialization.isValidJSONObject(object),
          let data = try? JSONSerialization.data(withJSONObject: object) else { return nil }
    return String(data: data, encoding: .utf8)
  }

  private static func isoLocal(_ date: Date = Date()) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone.current
    formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSS"
    return formatter.string(from: date)
  }

  private static func isoUtc(_ date: Date = Date()) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(identifier: "UTC")
    formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'"
    return formatter.string(from: date)
  }

  static func saveCustomer(id: String?, name: String, phone: String, address: String, totalDebt: Double) -> Bool {
    guard let path = existingPath() else { return false }
    guard let db = openWrite(path) else { return false }
    defer { sqlite3_close(db) }
    guard tableExists(db, "customers") else { return false }
    let customerId = id ?? isoLocal()
    let ok: Bool
    if id == nil {
      ok = execute(db, "INSERT INTO customers (id, name, phone, address, totalDebt) VALUES (?, ?, ?, ?, ?)", [customerId, name, phone, address, totalDebt])
    } else {
      ok = execute(db, "UPDATE customers SET name = ?, phone = ?, address = ? WHERE id = ?", [name, phone, address, customerId])
    }
    if ok {
      enqueue(db, "customers", customerId, ["name": name, "phone": phone, "address": address, "totalDebt": totalDebt])
    }
    return ok
  }

  static func adjustDebt(customerId: String, amount: Double, payment: Bool) -> Bool {
    guard amount > 0, let path = existingPath(), let db = openWrite(path) else { return false }
    defer { sqlite3_close(db) }
    guard tableExists(db, "debt_transactions"), tableExists(db, "customers") else { return false }
    let rate = exchangeRate()
    let usd = rate > 0 ? amount / rate : amount
    let debtId = isoLocal()
    let when = isoLocal()
    let type = payment ? "TransactionType.payment" : "TransactionType.debt"
    let description = payment ? "Payment received" : "New debt added"
    guard sqlite3_exec(db, "BEGIN IMMEDIATE", nil, nil, nil) == SQLITE_OK else { return false }
    let inserted = execute(db, "INSERT INTO debt_transactions (id, customerId, description, amountIqd, amountUsd, exchangeRate, type, date) VALUES (?, ?, ?, ?, ?, ?, ?, ?)", [debtId, customerId, description, amount, usd, rate, type, when])
    let current = queryDouble(db, "SELECT totalDebt FROM customers WHERE id = ?", [customerId]) ?? 0
    var next = payment ? current - amount : current + amount
    if next < 0 { next = 0 }
    let updated = execute(db, "UPDATE customers SET totalDebt = ? WHERE id = ?", [next, customerId])
    guard inserted, updated, sqlite3_exec(db, "COMMIT", nil, nil, nil) == SQLITE_OK else {
      sqlite3_exec(db, "ROLLBACK", nil, nil, nil)
      return false
    }
    enqueue(db, "debt_transactions", debtId, ["customerId": customerId, "description": description, "amountIqd": amount, "amountUsd": usd, "exchangeRate": rate, "type": type, "date": when])
    let row = queryRows(db, "SELECT name, phone, address FROM customers WHERE id = ?", [customerId]).first
    enqueue(db, "customers", customerId, ["name": row?["name"] as Any, "phone": row?["phone"] as Any, "address": row?["address"] as Any, "totalDebt": next])
    return true
  }

  static func loadDeliveries() -> [PosDelivery] {
    guard let path = existingPath(), let db = openRead(path) else { return [] }
    defer { sqlite3_close(db) }
    guard tableExists(db, "deliveries") else { return [] }
    let rows = queryRows(db, "SELECT id, customerName, status, total FROM deliveries ORDER BY deliveredDate DESC", [])
    return rows.compactMap { row in
      let id = (row["id"] as? String) ?? ""
      if id.isEmpty { return nil }
      return PosDelivery(id: id, customerName: (row["customerName"] as? String) ?? "", status: (row["status"] as? String) ?? "", total: (row["total"] as? Double) ?? Double(row["total"] as? Int ?? 0))
    }
  }

  static func loadReport() -> PosSaleReport {
    guard let path = existingPath(), let db = openRead(path), tableExists(db, "sale_invoices") else {
      return PosSaleReport(count: 0, cash: 0, credit: 0)
    }
    defer { sqlite3_close(db) }
    let rows = queryRows(db, "SELECT paymentMethod, totalAmount, discount FROM sale_invoices", [])
    var cash = 0.0
    var credit = 0.0
    for row in rows {
      let method = (row["paymentMethod"] as? String) ?? ""
      let total = (row["totalAmount"] as? Double) ?? Double(row["totalAmount"] as? Int ?? 0)
      let discount = (row["discount"] as? Double) ?? Double(row["discount"] as? Int ?? 0)
      let net = max(0, total - discount)
      if method == "debt" { credit += net } else { cash += net }
    }
    return PosSaleReport(count: rows.count, cash: cash, credit: credit)
  }

  static func loadBarcodes() -> [PosBarcodeRow] {
    guard let path = existingPath(), let db = openRead(path), tableExists(db, "products") else { return [] }
    defer { sqlite3_close(db) }
    let rows = queryRows(db, "SELECT id, name, barcode FROM products ORDER BY name COLLATE NOCASE", [])
    return rows.compactMap { row in
      let id = (row["id"] as? String) ?? ""
      if id.isEmpty { return nil }
      return PosBarcodeRow(id: id, name: (row["name"] as? String) ?? "", barcode: (row["barcode"] as? String) ?? "")
    }
  }

  static func pushOutbox() -> String {
    guard let path = existingPath(), let db = openWrite(path), tableExists(db, "sync_outbox") else {
      return "closed"
    }
    defer { sqlite3_close(db) }
    let rows = queryRows(db, "SELECT id, entity_type, entity_id, operation, payload_json, row_version FROM sync_outbox WHERE synced = 0 ORDER BY created_at ASC LIMIT 200", [])
    if rows.isEmpty { return "empty" }
    let token = UserDefaults.standard.string(forKey: "flutter.cloudAccessToken") ?? ""
    if token.isEmpty { return "no-token" }
    var changes: [[String: Any]] = []
    for row in rows {
      let payloadText = (row["payload_json"] as? String) ?? "{}"
      let payload = (try? JSONSerialization.jsonObject(with: Data(payloadText.utf8))) as? [String: Any] ?? [:]
      changes.append([
        "entityType": row["entity_type"] as Any,
        "entityId": row["entity_id"] as Any,
        "operation": row["operation"] as Any,
        "payload": payload,
        "rowVersion": row["row_version"] as Any,
        "updatedAt": payload["updatedAt"] as Any,
      ])
    }
    guard let body = jsonText(["changes": changes]) else { return "error" }
    let url = URL(string: "https://api.lanicenter.com/api/pos/sync/push")!
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue("LaniCenter-POS", forHTTPHeaderField: "X-Client")
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    request.httpBody = Data(body.utf8)
    let semaphore = DispatchSemaphore(value: 0)
    var result = "error"
    URLSession.shared.dataTask(with: request) { data, response, _ in
      let code = (response as? HTTPURLResponse)?.statusCode ?? 0
      if code >= 200 && code < 300, let data, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
        let acked = Set((json["acked"] as? [String]) ?? [])
        for row in rows {
          let key = "\(row["entity_type"] ?? ""):\(row["entity_id"] ?? "")"
          if acked.contains(key), let outboxId = row["id"] as? String {
            _ = execute(db, "UPDATE sync_outbox SET synced = 1, last_error = NULL WHERE id = ?", [outboxId])
          }
        }
        result = "pushed"
      } else {
        result = "http"
      }
      semaphore.signal()
    }.resume()
    semaphore.wait()
    return result
  }

  static func supplierLogin(identifier: String, password: String, code: String?, challengeId: String?) -> [String: Any] {
    let path = (code == nil) ? "/api/auth/pos-login" : "/api/auth/2fa/verify"
    let url = URL(string: "https://api.lanicenter.com\(path)")!
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("lani-pos", forHTTPHeaderField: "X-Client")
    let payload: [String: Any]
    if let code, let challengeId {
      payload = ["challengeId": challengeId, "code": code, "method": "totp"]
    } else {
      payload = ["identifier": identifier, "password": password]
    }
    request.httpBody = try? JSONSerialization.data(withJSONObject: payload)
    let semaphore = DispatchSemaphore(value: 0)
    var body: [String: Any] = [:]
    URLSession.shared.dataTask(with: request) { data, response, _ in
      let code = (response as? HTTPURLResponse)?.statusCode ?? 0
      if let data, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
        body = json
      }
      body["_ok"] = code >= 200 && code < 300
      semaphore.signal()
    }.resume()
    semaphore.wait()
    if let token = body["accessToken"] as? String, !token.isEmpty {
      UserDefaults.standard.set(token, forKey: "flutter.cloudAccessToken")
      if let refresh = body["refreshToken"] as? String {
        UserDefaults.standard.set(refresh, forKey: "flutter.cloudRefreshToken")
      }
    }
    return body
  }

  private static func openWrite(_ path: String) -> OpaquePointer? {
    var handle: OpaquePointer?
    let opened = path.withCString { sqlite3_open_v2($0, &handle, SQLITE_OPEN_READWRITE, nil) }
    guard opened == SQLITE_OK else {
      sqlite3_close(handle)
      return nil
    }
    sqlite3_busy_timeout(handle, 2000)
    return handle
  }

  private static func openRead(_ path: String) -> OpaquePointer? {
    var handle: OpaquePointer?
    let opened = path.withCString { sqlite3_open_v2($0, &handle, SQLITE_OPEN_READONLY, nil) }
    guard opened == SQLITE_OK else {
      sqlite3_close(handle)
      return nil
    }
    return handle
  }

  private static let transientDestructor = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

  private static func execute(_ db: OpaquePointer, _ sql: String, _ args: [Any]) -> Bool {
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return false }
    defer { sqlite3_finalize(stmt) }
    for (offset, arg) in args.enumerated() {
      bind(stmt, Int32(offset + 1), arg)
    }
    return sqlite3_step(stmt) == SQLITE_DONE
  }

  private static func queryInt(_ db: OpaquePointer, _ sql: String, _ args: [Any]) -> Int? {
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return nil }
    defer { sqlite3_finalize(stmt) }
    for (offset, arg) in args.enumerated() { bind(stmt, Int32(offset + 1), arg) }
    guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }
    return Int(sqlite3_column_int64(stmt, 0))
  }

  private static func queryDouble(_ db: OpaquePointer, _ sql: String, _ args: [Any]) -> Double? {
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return nil }
    defer { sqlite3_finalize(stmt) }
    for (offset, arg) in args.enumerated() { bind(stmt, Int32(offset + 1), arg) }
    guard sqlite3_step(stmt) == SQLITE_ROW, sqlite3_column_type(stmt, 0) != SQLITE_NULL else { return nil }
    return sqlite3_column_double(stmt, 0)
  }

  private static func queryText(_ db: OpaquePointer, _ sql: String, _ args: [Any]) -> String? {
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return nil }
    defer { sqlite3_finalize(stmt) }
    for (offset, arg) in args.enumerated() { bind(stmt, Int32(offset + 1), arg) }
    guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }
    let value = text(stmt, 0)
    return value.isEmpty ? nil : value
  }

  private static func queryRows(_ db: OpaquePointer, _ sql: String, _ args: [Any]) -> [[String: Any]] {
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
    defer { sqlite3_finalize(stmt) }
    for (offset, arg) in args.enumerated() { bind(stmt, Int32(offset + 1), arg) }
    var rows: [[String: Any]] = []
    while sqlite3_step(stmt) == SQLITE_ROW {
      var row: [String: Any] = [:]
      let count = sqlite3_column_count(stmt)
      for index in 0..<count {
        guard let namePtr = sqlite3_column_name(stmt, index) else { continue }
        let name = String(cString: namePtr)
        switch sqlite3_column_type(stmt, index) {
        case SQLITE_INTEGER: row[name] = Int(sqlite3_column_int64(stmt, index))
        case SQLITE_FLOAT: row[name] = sqlite3_column_double(stmt, index)
        case SQLITE_TEXT: row[name] = text(stmt, index)
        default: row[name] = NSNull()
        }
      }
      rows.append(row)
    }
    return rows
  }

  private static func bind(_ stmt: OpaquePointer, _ index: Int32, _ value: Any) {
    if value is NSNull {
      sqlite3_bind_null(stmt, index)
      return
    }
    if let text = value as? String {
      let ns = text as NSString
      sqlite3_bind_text(stmt, index, ns.utf8String, -1, transientDestructor)
      return
    }
    if let number = value as? Int {
      sqlite3_bind_int64(stmt, index, Int64(number))
      return
    }
    if let number = value as? Double {
      sqlite3_bind_double(stmt, index, number)
      return
    }
    sqlite3_bind_null(stmt, index)
  }
}
