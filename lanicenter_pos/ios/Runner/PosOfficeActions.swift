import Foundation
import SQLite3

extension PosOfficeStore {
  static func editProduct(barcode: String, name: String, priceText: String) -> String {
    let code = barcode.trimmingCharacters(in: .whitespacesAndNewlines)
    let nextName = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !code.isEmpty, !nextName.isEmpty else { return "Name and barcode are required." }
    guard let db = dbWrite() else { return "The shop database was not read." }
    defer { sqlite3_close(db) }
    guard PosShopDatabase.tableExists(db, "products") else { return "The product table was not read." }
    let found = PosShopDatabase.queryRows(db, "SELECT id, price FROM products WHERE lower(trim(barcode)) = lower(trim(?)) LIMIT 1", [code])
    guard let id = found.first?["id"] as? String, !id.isEmpty else { return "That barcode was not found." }
    let typed = Double(priceText.filter { $0.isNumber || $0 == "." })
    let price = typed ?? amount(found.first?["price"])
    guard PosShopDatabase.execute(db, "UPDATE products SET name = ?, price = ? WHERE id = ?", [nextName, price, id]) else {
      return "That did not save."
    }
    guard let saved = PosShopDatabase.queryRows(db, "SELECT barcode, name, categoryName, summary, size, stock, currentWac, price, wholesalePrice, wholesalerPrice, imagePath, imagesJson, lowStockThreshold, unitsPerPack, trackLots, reorderPoint, reorderQty FROM products WHERE id = ?", [id]).first else {
      return "That did not save."
    }
    PosShopDatabase.enqueue(db, "products", id, clean(saved))
    return "Saved."
  }

  static func deleteProduct(barcode: String) -> String {
    let code = barcode.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !code.isEmpty else { return "Barcode is required." }
    guard let db = dbWrite() else { return "The shop database was not read." }
    defer { sqlite3_close(db) }
    let found = PosShopDatabase.queryRows(db, "SELECT id FROM products WHERE lower(trim(barcode)) = lower(trim(?)) LIMIT 1", [code])
    guard let id = found.first?["id"] as? String, !id.isEmpty else { return "That barcode was not found." }
    guard PosShopDatabase.execute(db, "DELETE FROM products WHERE id = ?", [id]) else { return "That did not save." }
    if PosShopDatabase.tableExists(db, "stock_balances") {
      _ = PosShopDatabase.execute(db, "DELETE FROM stock_balances WHERE productId = ?", [id])
      PosShopDatabase.enqueue(db, "stock_balances", "\(id)|loc_main_store", ["id": "\(id)|loc_main_store"], operation: "delete")
    }
    PosShopDatabase.enqueue(db, "products", id, ["id": id], operation: "delete")
    return "Deleted."
  }

  static func importCsv(_ text: String) -> String {
    let table = parseCsv(text)
    guard table.count >= 2 else { return "Error: CSV file is empty or has no data rows." }
    let headers = table[0].map { normalizeHeader($0) }
    for required in ["name", "categoryname", "price", "wholesaleprice", "wholesalerprice"] where !headers.contains(required) {
      return "Error: Missing required column header '\(required)'."
    }
    guard let db = dbWrite() else { return "The shop database was not read." }
    defer { sqlite3_close(db) }
    guard PosShopDatabase.tableExists(db, "products"), PosShopDatabase.tableExists(db, "categories") else {
      return "The product table was not read."
    }
    let categoryNames = Set(PosShopDatabase.queryRows(db, "SELECT name FROM categories", []).compactMap { ($0["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
    var existing = Set(PosShopDatabase.queryRows(db, "SELECT barcode FROM products", []).compactMap { ($0["barcode"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }.filter { !$0.isEmpty })
    var failed: [String] = []
    var ready: [[String: Any]] = []
    func cell(_ row: [String], _ header: String) -> String {
      guard let index = headers.firstIndex(of: header), index < row.count else { return "" }
      return row[index].trimmingCharacters(in: .whitespacesAndNewlines)
    }
    for (offset, row) in table.dropFirst().enumerated() {
      let rowNum = offset + 2
      let name = cell(row, "name")
      var barcode = cell(row, "barcode")
      let category = cell(row, "categoryname")
      if name.isEmpty || category.isEmpty {
        failed.append("Row \(rowNum): Missing required values (name/categoryname).")
        continue
      }
      if barcode.isEmpty {
        guard let code = nextBarcode(db, existing: &existing) else {
          failed.append("Row \(rowNum): The barcode counter was not read.")
          continue
        }
        barcode = code
      }
      let key = barcode.lowercased()
      if existing.contains(key) {
        failed.append("Row \(rowNum) (Barcode: \(barcode)): Barcode already exists.")
        continue
      }
      if !categoryNames.contains(category.lowercased()) {
        failed.append("Row \(rowNum) (Barcode: \(barcode)): Invalid categoryName \"\(category)\"")
        continue
      }
      guard let price = parseDouble(cell(row, "price")),
            let wholesale = parseDouble(cell(row, "wholesaleprice")),
            let wholesaler = parseDouble(cell(row, "wholesalerprice")) else {
        failed.append("Row \(rowNum) (Barcode: \(barcode)): Invalid price value(s).")
        continue
      }
      let stock = Int(cell(row, "stock")) ?? 0
      let wac = parseDouble(cell(row, "currentwac")) ?? 0
      let id = "\(Int(Date().timeIntervalSince1970 * 1000))\(offset + 1)"
      ready.append([
        "id": id, "name": name, "barcode": barcode, "categoryName": category,
        "size": cell(row, "size"), "summary": cell(row, "summary"), "stock": stock, "currentWac": wac,
        "price": price, "wholesalePrice": wholesale > 0 ? wholesale / 12 : 0, "wholesalerPrice": wholesaler > 0 ? wholesaler / 12 : 0,
      ])
      existing.insert(key)
    }
    if ready.isEmpty {
      return "Error: No products imported. \(failed.first ?? "Please check your CSV data.")"
    }
    guard sqlite3_exec(db, "BEGIN IMMEDIATE", nil, nil, nil) == SQLITE_OK else { return "That did not save." }
    var saved = true
    for item in ready {
      let id = item["id"] as? String ?? ""
      saved = saved && PosShopDatabase.execute(db, """
        INSERT INTO products (id, barcode, name, categoryName, summary, size, stock, currentWac, price, wholesalePrice, wholesalerPrice)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """, [
          id, item["barcode"] as Any, item["name"] as Any, item["categoryName"] as Any, item["summary"] as Any,
          item["size"] as Any, item["stock"] as Any, item["currentWac"] as Any, item["price"] as Any,
          item["wholesalePrice"] as Any, item["wholesalerPrice"] as Any,
        ])
      let stock = item["stock"] as? Int ?? 0
      if saved && stock > 0 && PosShopDatabase.tableExists(db, "stock_balances") {
        saved = saved && PosShopDatabase.execute(db, "INSERT OR REPLACE INTO stock_balances (productId, locationId, qty, updatedAt) VALUES (?, 'loc_main_store', ?, ?)", [id, stock, PosShopDatabase.isoLocal()])
      }
    }
    guard saved, sqlite3_exec(db, "COMMIT", nil, nil, nil) == SQLITE_OK else {
      sqlite3_exec(db, "ROLLBACK", nil, nil, nil)
      return "That did not save."
    }
    for item in ready {
      let id = item["id"] as? String ?? ""
      PosShopDatabase.enqueue(db, "products", id, clean(item))
      let stock = item["stock"] as? Int ?? 0
      if stock > 0 {
        PosShopDatabase.enqueue(db, "stock_balances", "\(id)|loc_main_store", [
          "id": "\(id)|loc_main_store", "productId": id, "locationId": "loc_main_store", "qty": stock,
        ])
      }
    }
    var message = "Success: Imported \(ready.count) products."
    if !failed.isEmpty { message += "\nSkipped \(failed.count) row(s)." }
    return message
  }

  static func postAdjustment(query: String, qtyText: String, reason: String, note: String, userId: String?) -> String {
    let qty = Int(qtyText.trimmingCharacters(in: .whitespacesAndNewlines))
    guard let qty, qty != 0 else { return "Enter a quantity change." }
    let allowed = ["damage", "loss", "found", "correction"]
    let reasonName = allowed.contains(reason.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
      ? reason.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
      : "correction"
    guard let db = dbWrite() else { return "The shop database was not read." }
    defer { sqlite3_close(db) }
    guard PosShopDatabase.tableExists(db, "products"),
          PosShopDatabase.tableExists(db, "stock_adjustments"),
          PosShopDatabase.tableExists(db, "stock_adjustment_lines"),
          PosShopDatabase.tableExists(db, "stock_movements"),
          PosShopDatabase.tableExists(db, "stock_balances"),
          PosShopDatabase.tableExists(db, "locations") else {
      return "The stock tables were not read."
    }
    let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !needle.isEmpty else { return "Barcode or name is required." }
    var product = PosShopDatabase.queryRows(db, "SELECT id, currentWac FROM products WHERE lower(trim(barcode)) = lower(trim(?)) LIMIT 1", [needle]).first
    if product == nil {
      product = PosShopDatabase.queryRows(db, "SELECT id, currentWac FROM products WHERE lower(name) LIKE '%' || lower(?) || '%' ORDER BY name LIMIT 1", [needle]).first
    }
    guard let productId = product?["id"] as? String, !productId.isEmpty else { return "That product was not found." }
    let wac = amount(product?["currentWac"])
    let location = PosShopDatabase.queryRows(db, "SELECT id FROM locations WHERE isDefaultSale = 1 AND isActive = 1 ORDER BY sortOrder ASC LIMIT 1", []).first?["id"] as? String ?? "loc_main_store"
    let id = PosShopDatabase.isoLocal()
    let now = PosShopDatabase.isoLocal()
    let user: Any = userId ?? NSNull()
    let toQuarantine = reasonName == "damage" && qty < 0
    var quarantine: String?
    if toQuarantine {
      quarantine = PosShopDatabase.queryRows(db, "SELECT id FROM locations WHERE type = 'quarantine' AND isActive = 1 ORDER BY sortOrder ASC LIMIT 1", []).first?["id"] as? String
      if quarantine == nil && !PosShopDatabase.queryRows(db, "SELECT id FROM locations WHERE id = 'loc_quarantine' LIMIT 1", []).isEmpty {
        quarantine = "loc_quarantine"
      }
      guard let quarantine else { return "The quarantine location was not read." }
      let available = PosShopDatabase.queryInt(db, "SELECT qty FROM stock_balances WHERE productId = ? AND locationId = ?", [productId, location]) ?? 0
      if abs(qty) > available { return "Not enough stock at source." }
      _ = quarantine
    }
    guard sqlite3_exec(db, "BEGIN IMMEDIATE", nil, nil, nil) == SQLITE_OK else { return "That did not save." }
    var ok = PosShopDatabase.execute(db, """
      INSERT INTO stock_adjustments (id, locationId, reason, status, userId, note, photoPath, createdAt, postedAt)
      VALUES (?, ?, ?, 'posted', ?, ?, NULL, ?, ?)
      """, [id, location, reasonName, user, note, now, now])
    ok = ok && PosShopDatabase.execute(db, "INSERT INTO stock_adjustment_lines (adjustmentId, productId, qtyChange) VALUES (?, ?, ?)", [id, productId, qty])
    if toQuarantine, let quarantine {
      ok = ok && moveStock(db, productId: productId, locationId: location, qtyChange: -abs(qty), type: "quarantineOut", refType: "transfer", toLocationId: quarantine, refId: id, user: user, note: note, wac: wac, created: now, salt: 0)
      ok = ok && moveStock(db, productId: productId, locationId: quarantine, qtyChange: abs(qty), type: "quarantineIn", refType: "transfer", toLocationId: location, refId: id, user: user, note: note, wac: wac, created: now, salt: 1)
    } else {
      ok = ok && moveStock(db, productId: productId, locationId: location, qtyChange: qty, type: "adjustment", refType: "adjustment", toLocationId: nil, refId: id, user: user, note: "\(reasonName): \(note)", wac: wac, created: now, salt: 0)
    }
    guard ok, sqlite3_exec(db, "COMMIT", nil, nil, nil) == SQLITE_OK else {
      sqlite3_exec(db, "ROLLBACK", nil, nil, nil)
      return "That did not save."
    }
    let lineData = try? JSONSerialization.data(withJSONObject: [["adjustmentId": id, "productId": productId, "qtyChange": qty]])
    let line = lineData.flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
    PosShopDatabase.enqueue(db, "stock_adjustments", id, [
      "locationId": location, "reason": reasonName, "status": "posted", "userId": user, "note": note,
      "photoPath": NSNull(), "createdAt": now, "postedAt": now, "linesJson": line,
    ])
    return "Saved."
  }

  static func deleteCategoryIfUnused(name: String) -> String {
    let needle = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !needle.isEmpty else { return "Name is required." }
    guard let db = dbWrite() else { return "The shop database was not read." }
    defer { sqlite3_close(db) }
    let found = PosShopDatabase.queryRows(db, "SELECT id, name FROM categories WHERE id = ? OR lower(name) = lower(?) LIMIT 1", [needle, needle])
    guard let id = found.first?["id"] as? String, !id.isEmpty else { return "That category was not found." }
    let categoryName = (found.first?["name"] as? String) ?? ""
    if categoryUsed(db, id: id, name: categoryName) {
      return "Cannot delete category because it is used by a product"
    }
    guard PosShopDatabase.execute(db, "DELETE FROM categories WHERE id = ?", [id]) else { return "That did not save." }
    PosShopDatabase.enqueue(db, "categories", id, ["id": id], operation: "delete")
    reindexCategories(db)
    return "Deleted."
  }

  static func deleteUnusedCategories() -> String {
    guard let db = dbWrite() else { return "The shop database was not read." }
    defer { sqlite3_close(db) }
    guard PosShopDatabase.tableExists(db, "categories") else { return "The category table was not read." }
    let categories = PosShopDatabase.queryRows(db, "SELECT id, name FROM categories", [])
    var used = Set<String>()
    if PosShopDatabase.tableExists(db, "products") {
      for row in PosShopDatabase.queryRows(db, "SELECT DISTINCT categoryName FROM products WHERE categoryName IS NOT NULL AND trim(categoryName) != ''", []) {
        let value = ((row["categoryName"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !value.isEmpty { used.insert(value) }
      }
    }
    var deleted = 0
    for row in categories {
      let id = ((row["id"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      let name = ((row["name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      if id.isEmpty { continue }
      if used.contains(id.lowercased()) || (!name.isEmpty && used.contains(name.lowercased())) { continue }
      if PosShopDatabase.execute(db, "DELETE FROM categories WHERE id = ?", [id]) {
        PosShopDatabase.enqueue(db, "categories", id, ["id": id], operation: "delete")
        deleted += 1
      }
    }
    return deleted == 0 ? "No unused categories found." : "Unused categories cleared."
  }

  static func accountantLines(_ db: OpaquePointer) -> [String] {
    var lines: [String] = ["Overview"]
    if PosShopDatabase.tableExists(db, "sale_invoices") {
      let month = monthPrefix()
      let monthRows = PosShopDatabase.queryRows(db, "SELECT paymentMethod, totalAmount, discount FROM sale_invoices WHERE date LIKE ?", ["\(month)%"])
      var cash = 0.0
      for row in monthRows where ((row["paymentMethod"] as? String) ?? "").lowercased() == "cash" {
        cash += amount(row["totalAmount"]) - amount(row["discount"])
      }
      lines.append("Overview cash \(PosMoney.text(cash)) IQD")
      lines.append("Overview sales \(monthRows.count)")
    } else {
      lines.append("Sales were not read.")
    }
    if PosShopDatabase.tableExists(db, "debt_transactions") {
      let paid = PosShopDatabase.queryDouble(db, "SELECT COALESCE(SUM(amountIqd),0) FROM debt_transactions WHERE type = 'TransactionType.payment' AND date LIKE ?", ["\(monthPrefix())%"]) ?? 0
      lines.append("Overview payments \(PosMoney.text(paid)) IQD")
    }
    if PosShopDatabase.tableExists(db, "customers") {
      let debt = PosShopDatabase.queryDouble(db, "SELECT COALESCE(SUM(CASE WHEN totalDebt > 0 THEN totalDebt ELSE 0 END),0) FROM customers", []) ?? 0
      lines.append("Overview debt \(PosMoney.text(debt)) IQD")
    }
    if PosShopDatabase.tableExists(db, "bank_accounts") {
      let bank = PosShopDatabase.queryDouble(db, "SELECT COALESCE(SUM(balance),0) FROM bank_accounts", []) ?? 0
      lines.append("Overview bank \(PosMoney.text(bank)) IQD")
    }
    if PosShopDatabase.tableExists(db, "expenditures") {
      let spend = PosShopDatabase.queryDouble(db, "SELECT COALESCE(SUM(amount),0) FROM expenditures WHERE COALESCE(isDeleted,0) = 0 AND date LIKE ?", ["\(monthPrefix())%"]) ?? 0
      lines.append("Overview spend \(PosMoney.text(spend)) IQD")
    }

    lines.append("Day report")
    if PosShopDatabase.tableExists(db, "sale_invoices") {
      let rows = PosShopDatabase.queryRows(db, "SELECT paymentMethod, totalAmount, discount, customerName, id FROM sale_invoices WHERE date LIKE ? ORDER BY date DESC", ["\(dayPrefix())%"])
      var cash = 0.0
      var debt = 0.0
      var discount = 0.0
      for row in rows {
        let net = amount(row["totalAmount"]) - amount(row["discount"])
        discount += amount(row["discount"])
        let method = ((row["paymentMethod"] as? String) ?? "").lowercased()
        if method.contains("debt") || method.contains("credit") { debt += net } else { cash += net }
      }
      lines.append("Day count \(rows.count)")
      lines.append("Day cash \(PosMoney.text(cash)) IQD")
      lines.append("Day debt \(PosMoney.text(debt)) IQD")
      lines.append("Day discount \(PosMoney.text(discount)) IQD")
      lines.append("Day total \(PosMoney.text(cash + debt)) IQD")
    } else {
      lines.append("The day report was not read.")
    }

    lines.append("Invoices")
    if PosShopDatabase.tableExists(db, "sale_invoices") {
      let rows = PosShopDatabase.queryRows(db, "SELECT id, customerName, paymentMethod, totalAmount, discount, date FROM sale_invoices ORDER BY date DESC LIMIT 40", [])
      if rows.isEmpty { lines.append("No sales invoices.") }
      lines.append(contentsOf: rows.map { row in
        let net = amount(row["totalAmount"]) - amount(row["discount"])
        return "Sale  \((row["id"] as? String) ?? "")  \((row["customerName"] as? String) ?? "")  \(PosMoney.text(net)) IQD"
      })
    }
    if PosShopDatabase.tableExists(db, "return_invoices") {
      let rows = PosShopDatabase.queryRows(db, "SELECT id, originalSaleInvoiceId, date FROM return_invoices ORDER BY date DESC LIMIT 40", [])
      lines.append(contentsOf: rows.map { row in
        "Return  \((row["id"] as? String) ?? "")  \((row["originalSaleInvoiceId"] as? String) ?? "")  \((row["date"] as? String) ?? "")"
      })
    }

    lines.append("Sales")
    if PosShopDatabase.tableExists(db, "sale_invoices") {
      let rows = PosShopDatabase.queryRows(db, "SELECT id, customerName, totalAmount, discount, date FROM sale_invoices ORDER BY date DESC LIMIT 40", [])
      lines.append(contentsOf: rows.map { row in
        let net = amount(row["totalAmount"]) - amount(row["discount"])
        return "\((row["date"] as? String) ?? "")  \((row["customerName"] as? String) ?? "")  \(PosMoney.text(net)) IQD"
      })
    }

    lines.append("Products")
    if PosShopDatabase.tableExists(db, "sale_invoice_items") {
      let sold = PosShopDatabase.queryRows(db, "SELECT productId, productName, SUM(quantity) AS units, SUM(quantity * salePrice) AS revenue FROM sale_invoice_items GROUP BY productId, productName ORDER BY units DESC LIMIT 40", [])
      var returned: [String: Int] = [:]
      if PosShopDatabase.tableExists(db, "return_invoice_items") {
        for row in PosShopDatabase.queryRows(db, "SELECT productId, SUM(quantity) AS units FROM return_invoice_items GROUP BY productId", []) {
          if let id = row["productId"] as? String { returned[id] = row["units"] as? Int ?? 0 }
        }
      }
      if sold.isEmpty { lines.append("No product sales.") }
      lines.append(contentsOf: sold.map { row in
        let id = (row["productId"] as? String) ?? ""
        let units = (row["units"] as? Int) ?? 0
        let net = units - (returned[id] ?? 0)
        return "\((row["productName"] as? String) ?? "")  \(net)  \(PosMoney.text(amount(row["revenue"]))) IQD"
      })
    } else {
      lines.append("Product sales were not read.")
    }

    lines.append("Debt")
    if PosShopDatabase.tableExists(db, "customers") {
      let rows = PosShopDatabase.queryRows(db, "SELECT name, totalDebt FROM customers WHERE totalDebt > 0 ORDER BY totalDebt DESC LIMIT 40", [])
      if rows.isEmpty { lines.append("No open debt.") }
      lines.append(contentsOf: rows.map { row in
        "\((row["name"] as? String) ?? "")  \(PosMoney.text(amount(row["totalDebt"]))) IQD"
      })
    }
    if PosShopDatabase.tableExists(db, "debt_transactions") {
      let rows = PosShopDatabase.queryRows(db, "SELECT type, amountIqd, description, date FROM debt_transactions ORDER BY date DESC LIMIT 30", [])
      lines.append(contentsOf: rows.map { row in
        "\((row["type"] as? String) ?? "")  \(PosMoney.text(amount(row["amountIqd"]))) IQD  \((row["description"] as? String) ?? "")"
      })
    }

    lines.append("Finance")
    if PosShopDatabase.tableExists(db, "sale_invoices") {
      let cash = PosShopDatabase.queryDouble(db, "SELECT COALESCE(SUM(totalAmount - discount),0) FROM sale_invoices WHERE paymentMethod = 'cash'", []) ?? 0
      let payments = PosShopDatabase.tableExists(db, "debt_transactions")
        ? (PosShopDatabase.queryDouble(db, "SELECT COALESCE(SUM(amountIqd),0) FROM debt_transactions WHERE type = 'TransactionType.payment'", []) ?? 0)
        : 0
      let debts = PosShopDatabase.tableExists(db, "debt_transactions")
        ? (PosShopDatabase.queryDouble(db, "SELECT COALESCE(SUM(amountIqd),0) FROM debt_transactions WHERE type = 'TransactionType.debt'", []) ?? 0)
        : 0
      let sales = cash + payments - debts
      let totalDebt = PosShopDatabase.tableExists(db, "customers")
        ? (PosShopDatabase.queryDouble(db, "SELECT COALESCE(SUM(totalDebt),0) FROM customers", []) ?? 0)
        : 0
      let received = PosShopDatabase.tableExists(db, "bank_transactions")
        ? (PosShopDatabase.queryDouble(db, "SELECT COALESCE(SUM(amount),0) FROM bank_transactions WHERE type = 'receive'", []) ?? 0)
        : nil
      let sent = PosShopDatabase.tableExists(db, "bank_transactions")
        ? (PosShopDatabase.queryDouble(db, "SELECT COALESCE(SUM(amount),0) FROM bank_transactions WHERE type = 'send'", []) ?? 0)
        : nil
      let spend = PosShopDatabase.tableExists(db, "expenditures")
        ? (PosShopDatabase.queryDouble(db, "SELECT COALESCE(SUM(amount),0) FROM expenditures WHERE COALESCE(isDeleted,0) = 0", []) ?? 0)
        : 0
      let bank = PosShopDatabase.tableExists(db, "bank_accounts")
        ? (PosShopDatabase.queryDouble(db, "SELECT COALESCE(SUM(balance),0) FROM bank_accounts", []) ?? 0)
        : 0
      lines.append("Finance sales \(PosMoney.text(sales)) IQD")
      lines.append("Finance debt \(PosMoney.text(totalDebt)) IQD")
      if let received { lines.append("Finance received \(PosMoney.text(received)) IQD") } else { lines.append("Bank transfers were not read.") }
      if let sent { lines.append("Finance sent \(PosMoney.text(sent)) IQD") }
      lines.append("Finance spend \(PosMoney.text(spend)) IQD")
      lines.append("Finance bank \(PosMoney.text(bank + sales - spend)) IQD")
    } else {
      lines.append("Finance was not read.")
    }
    return lines
  }

  static func deviceCommand(id: String, command: String) -> String {
    let token = UserDefaults.standard.string(forKey: "flutter.cloudAccessToken") ?? ""
    if token.isEmpty { return "No cloud token. Supplier login stores one." }
    let device = id.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !device.isEmpty, let encoded = device.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else {
      return "Enter a device id."
    }
    switch command {
    case "wipe":
      return postJSON(url: "https://api.lanicenter.com/api/pos/devices/\(encoded)/commands", token: token, body: ["command": "wipe_data", "payload": ["removeAppHint": true]])
    case "resync":
      return postJSON(url: "https://api.lanicenter.com/api/pos/devices/\(encoded)/commands", token: token, body: ["command": "force_full_resync"])
    case "block":
      return postJSON(url: "https://api.lanicenter.com/api/pos/devices/\(encoded)/update", token: token, body: ["status": "blocked"])
    default:
      return "That did not save."
    }
  }

  static func printLabel(barcode: String) -> String {
    let code = barcode.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !code.isEmpty else { return "Add products to print" }
    guard let db = dbRead() else { return "The shop database was not read." }
    defer { sqlite3_close(db) }
    let row = PosShopDatabase.queryRows(db, "SELECT name, barcode, price FROM products WHERE lower(trim(barcode)) = lower(trim(?)) LIMIT 1", [code]).first
    guard let row else { return "That barcode was not found." }
    let name = (row["name"] as? String) ?? ""
    let found = (row["barcode"] as? String) ?? code
    return PosLabelPrint.printOne(name: name, barcode: found, price: PosMoney.text(amount(row["price"])))
  }

  static func deleteExpenditure(id: String) -> String {
    let key = id.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !key.isEmpty else { return "Expenditure id is required." }
    guard let db = dbWrite() else { return "The shop database was not read." }
    defer { sqlite3_close(db) }
    guard PosShopDatabase.tableExists(db, "expenditures") else { return "The expenditure table was not read." }
    let found = PosShopDatabase.queryInt(db, "SELECT COUNT(*) FROM expenditures WHERE id = ?", [key]) ?? 0
    guard found > 0 else { return "That expenditure was not found." }
    guard PosShopDatabase.execute(db, "UPDATE expenditures SET isDeleted = 1 WHERE id = ?", [key]) else { return "That did not save." }
    PosShopDatabase.enqueue(db, "expenditures", key, ["id": key], operation: "delete")
    return "Deleted."
  }

  static func bankTransfer(accountId: String, amount value: Double, type: String, note: String) -> String {
    guard value > 0 else { return "Transaction amount must be greater than zero." }
    guard type == "receive" || type == "send" else { return "Transaction type must be either receive or send." }
    let key = accountId.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !key.isEmpty else { return "Account is required." }
    guard let db = dbWrite() else { return "The shop database was not read." }
    defer { sqlite3_close(db) }
    guard PosShopDatabase.tableExists(db, "bank_accounts"), PosShopDatabase.tableExists(db, "bank_transactions") else {
      return "The bank transaction table was not read."
    }
    let account = PosShopDatabase.queryRows(db, "SELECT id, name, balance FROM bank_accounts WHERE id = ? OR lower(name) = lower(?) LIMIT 1", [key, key]).first
    guard let id = account?["id"] as? String, !id.isEmpty else { return "Bank account not found for transaction." }
    let current = amount(account?["balance"])
    let next = type == "receive" ? current + value : current - value
    let txId = UUID().uuidString.lowercased()
    let when = PosShopDatabase.isoLocal()
    let noteValue: Any = note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? NSNull() : note
    guard sqlite3_exec(db, "BEGIN IMMEDIATE", nil, nil, nil) == SQLITE_OK else { return "That did not save." }
    let inserted = PosShopDatabase.execute(db, "INSERT INTO bank_transactions (id, accountId, date, amount, type, note) VALUES (?, ?, ?, ?, ?, ?)", [txId, id, when, value, type, noteValue])
    let updated = PosShopDatabase.execute(db, "UPDATE bank_accounts SET balance = ? WHERE id = ?", [next, id])
    guard inserted, updated, sqlite3_exec(db, "COMMIT", nil, nil, nil) == SQLITE_OK else {
      sqlite3_exec(db, "ROLLBACK", nil, nil, nil)
      return "That did not save."
    }
    let accountName = (account?["name"] as? String) ?? ""
    PosShopDatabase.enqueue(db, "bank_accounts", id, ["name": accountName, "balance": next])
    PosShopDatabase.enqueue(db, "bank_transactions", txId, ["accountId": id, "date": when, "amount": value, "type": type, "note": noteValue])
    return "Saved."
  }

  private static func moveStock(_ db: OpaquePointer, productId: String, locationId: String, qtyChange: Int, type: String, refType: String, toLocationId: String?, refId: String, user: Any, note: String, wac: Double, created: String, salt: Int) -> Bool {
    let moveId = "\(Int(Date().timeIntervalSince1970 * 1_000_000) + salt)_\(productId)"
    let toValue: Any = toLocationId ?? NSNull()
    guard PosShopDatabase.execute(db, """
      INSERT INTO stock_movements (id, productId, locationId, toLocationId, lotId, qty, type, refType, refId, userId, note, createdAt, unitCost)
      VALUES (?, ?, ?, ?, NULL, ?, ?, ?, ?, ?, ?, ?, ?)
      """, [moveId, productId, locationId, toValue, qtyChange, type, refType, refId, user, note, created, wac]) else { return false }
    let current = PosShopDatabase.queryInt(db, "SELECT qty FROM stock_balances WHERE productId = ? AND locationId = ?", [productId, locationId]) ?? 0
    var next = current + qtyChange
    if next < 0 { next = 0 }
    guard PosShopDatabase.execute(db, "INSERT OR REPLACE INTO stock_balances (productId, locationId, qty, updatedAt) VALUES (?, ?, ?, ?)", [productId, locationId, next, created]) else { return false }
    let sellable = PosShopDatabase.queryInt(db, """
      SELECT COALESCE(SUM(b.qty), 0) FROM stock_balances b
      INNER JOIN locations l ON l.id = b.locationId
      WHERE b.productId = ? AND l.isSellable = 1 AND l.isActive = 1
      """, [productId]) ?? 0
    return PosShopDatabase.execute(db, "UPDATE products SET stock = ?, currentWac = ? WHERE id = ?", [sellable, wac, productId])
  }

  private static func categoryUsed(_ db: OpaquePointer, id: String, name: String) -> Bool {
    guard PosShopDatabase.tableExists(db, "products") else { return false }
    let count = PosShopDatabase.queryInt(db, "SELECT COUNT(*) FROM products WHERE lower(trim(categoryName)) = lower(?) OR lower(trim(categoryName)) = lower(?)", [id, name]) ?? 0
    return count > 0
  }

  private static func reindexCategories(_ db: OpaquePointer) {
    let rows = PosShopDatabase.queryRows(db, "SELECT id, orderIndex FROM categories ORDER BY orderIndex, name", [])
    for (index, row) in rows.enumerated() {
      guard let id = row["id"] as? String else { continue }
      let current = row["orderIndex"] as? Int ?? -1
      if current != index {
        _ = PosShopDatabase.execute(db, "UPDATE categories SET orderIndex = ? WHERE id = ?", [index, id])
      }
    }
  }

  private static func nextBarcode(_ db: OpaquePointer, existing: inout Set<String>) -> String? {
    guard PosShopDatabase.tableExists(db, "counters") else { return nil }
    for _ in 0..<20 {
      let rows = PosShopDatabase.queryRows(db, "SELECT value FROM counters WHERE key = 'internal_barcode'", [])
      let current = rows.first?["value"] as? Int ?? 0
      let next = current + 1
      let wrote = rows.isEmpty
        ? PosShopDatabase.execute(db, "INSERT INTO counters (key, value) VALUES ('internal_barcode', ?)", [next])
        : PosShopDatabase.execute(db, "UPDATE counters SET value = ? WHERE key = 'internal_barcode'", [next])
      if !wrote { return nil }
      PosShopDatabase.enqueue(db, "counters", "internal_barcode", ["key": "internal_barcode", "value": next])
      let code = "NB-\(String(format: "%06d", next))"
      if !existing.contains(code.lowercased()) { return code }
    }
    return nil
  }

  private static func postJSON(url: String, token: String, body: [String: Any]) -> String {
    guard let endpoint = URL(string: url), let data = try? JSONSerialization.data(withJSONObject: body) else { return "That did not save." }
    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    request.setValue("LaniCenter-POS", forHTTPHeaderField: "X-Client")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = data
    let semaphore = DispatchSemaphore(value: 0)
    var result = "That did not save."
    URLSession.shared.dataTask(with: request) { _, response, _ in
      let code = (response as? HTTPURLResponse)?.statusCode ?? 0
      result = (200..<300).contains(code) ? "Sent." : "HTTP \(code)"
      semaphore.signal()
    }.resume()
    _ = semaphore.wait(timeout: .now() + 8)
    return result
  }

  private static func parseCsv(_ text: String) -> [[String]] {
    var rows: [[String]] = []
    var row: [String] = []
    var cell = ""
    var quoted = false
    let chars = Array(text)
    var index = 0
    while index < chars.count {
      let ch = chars[index]
      if quoted {
        if ch == "\"" {
          if index + 1 < chars.count && chars[index + 1] == "\"" {
            cell.append("\"")
            index += 1
          } else {
            quoted = false
          }
        } else {
          cell.append(ch)
        }
      } else if ch == "\"" {
        quoted = true
      } else if ch == "," {
        row.append(cell)
        cell = ""
      } else if ch == "\n" || ch == "\r" {
        if ch == "\r", index + 1 < chars.count, chars[index + 1] == "\n" { index += 1 }
        row.append(cell)
        if row.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) { rows.append(row) }
        row = []
        cell = ""
      } else {
        cell.append(ch)
      }
      index += 1
    }
    row.append(cell)
    if row.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) { rows.append(row) }
    return rows
  }

  private static func normalizeHeader(_ value: String) -> String {
    value.lowercased().trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "_", with: "").replacingOccurrences(of: " ", with: "")
  }

  private static func parseDouble(_ value: String) -> Double? {
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: "")
    if trimmed.isEmpty { return nil }
    return Double(trimmed)
  }

  private static func amount(_ value: Any?) -> Double {
    if let number = value as? Double { return number }
    if let number = value as? Int { return Double(number) }
    return 0
  }

  private static func clean(_ row: [String: Any]) -> [String: Any] {
    var payload: [String: Any] = [:]
    for (key, value) in row where key != "id" && !(value is NSNull) {
      payload[key] = value
    }
    return payload
  }

  private static func dayPrefix() -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone.current
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter.string(from: Date())
  }

  private static func monthPrefix() -> String {
    let parts = Calendar.current.dateComponents([.year, .month], from: Date())
    return String(format: "%04d-%02d", parts.year ?? 0, parts.month ?? 0)
  }
}
