import SQLite3
import SwiftUI

struct PosOfficePage: View {
  @ObservedObject var model: PosTillModel
  @State private var lines: [String] = []
  @State private var name = ""
  @State private var extra = ""
  @State private var amount = ""
  @State private var note = ""
  @State private var csv = ""
  @State private var message = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      if !message.isEmpty {
        Text(message)
          .font(.body)
          .foregroundStyle(PosInk.ink)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(12)
          .background(Color.white)
          .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
      }
      officeFields
      officeActions
      ScrollView {
        VStack(alignment: .leading, spacing: 8) {
          ForEach(lines, id: \.self) { line in
            Text(line)
              .font(.body.monospacedDigit())
              .foregroundStyle(PosInk.ink)
              .frame(maxWidth: .infinity, alignment: .leading)
              .padding(12)
              .background(Color.white)
              .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
          }
        }
      }
    }
    .onAppear(perform: reload)
  }

  private var canSave: Bool {
    switch model.desk {
    case .products: return !name.trimmingCharacters(in: .whitespaces).isEmpty
    case .categories: return !name.trimmingCharacters(in: .whitespaces).isEmpty
    case .expenditures: return (Double(amount.filter(\.isNumber)) ?? 0) > 0
    case .bank: return !name.trimmingCharacters(in: .whitespaces).isEmpty
    case .users: return !name.trimmingCharacters(in: .whitespaces).isEmpty && !extra.isEmpty
    default: return false
    }
  }

  @ViewBuilder
  private var officeFields: some View {
    if model.desk == .products || model.desk == .categories || model.desk == .expenditures || model.desk == .bank || model.desk == .users || model.desk == .inventory || model.desk == .devices || model.desk == .labels {
      TextField(fieldTitle, text: model.desk == .expenditures ? $amount : $name)
        .padding(12)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
      if model.desk == .products || model.desk == .expenditures || model.desk == .users || model.desk == .inventory || model.desk == .bank {
        TextField(secondTitle, text: $extra)
          .padding(12)
          .background(Color.white)
          .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
      }
      if model.desk == .products || model.desk == .bank || model.desk == .inventory {
        TextField(model.desk == .inventory ? "Qty change" : "0", text: model.desk == .inventory ? $note : $amount)
          .keyboardType(model.desk == .inventory ? .numbersAndPunctuation : .numberPad)
          .font(.body.monospacedDigit())
          .padding(12)
          .background(Color.white)
          .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
      }
      if model.desk == .expenditures {
        TextField("Expenditure id", text: $name)
          .padding(12)
          .background(Color.white)
          .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
      }
      if model.desk == .products {
        TextEditor(text: $csv)
          .frame(minHeight: 88)
          .padding(8)
          .background(Color.white)
          .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
      }
    }
  }

  private var fieldTitle: String {
    switch model.desk {
    case .expenditures: return "Amount"
    case .inventory: return "Barcode or name"
    case .devices: return "Device id"
    case .labels: return "Barcode"
    case .bank: return "Account name or id"
    default: return "Name"
    }
  }

  private var secondTitle: String {
    switch model.desk {
    case .products: return "Barcode"
    case .users: return "Password"
    case .inventory: return "damage, loss, found, or correction"
    case .bank: return "Note"
    default: return "Vendor"
    }
  }

  @ViewBuilder
  private var officeActions: some View {
    switch model.desk {
    case .products:
      PosPrimaryButton(title: model.say(.save), enabled: canSave) { run { PosOfficeStore.addProduct(name: name, barcode: extra, price: number(amount)); return "Saved." } }
      PosPrimaryButton(title: "Edit", enabled: !extra.trimmingCharacters(in: .whitespaces).isEmpty && !name.trimmingCharacters(in: .whitespaces).isEmpty) {
        run { PosOfficeStore.editProduct(barcode: extra, name: name, priceText: amount) }
      }
      PosPrimaryButton(title: "Delete", enabled: !extra.trimmingCharacters(in: .whitespaces).isEmpty) {
        run { PosOfficeStore.deleteProduct(barcode: extra) }
      }
      PosPrimaryButton(title: "Import CSV", enabled: !csv.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
        run { PosOfficeStore.importCsv(csv) }
      }
    case .inventory:
      PosPrimaryButton(title: "Post", enabled: !name.trimmingCharacters(in: .whitespaces).isEmpty && Int(note.trimmingCharacters(in: .whitespaces)) != nil) {
        run { PosOfficeStore.postAdjustment(query: name, qtyText: note, reason: extra, note: "", userId: model.session?.id) }
      }
    case .categories:
      PosPrimaryButton(title: model.say(.save), enabled: canSave) { run { PosOfficeStore.addCategory(name: name); return "Saved." } }
      PosPrimaryButton(title: "Delete", enabled: !name.trimmingCharacters(in: .whitespaces).isEmpty) {
        run { PosOfficeStore.deleteCategoryIfUnused(name: name) }
      }
      PosPrimaryButton(title: "Clear unused", enabled: true) {
        run { PosOfficeStore.deleteUnusedCategories() }
      }
    case .users:
      PosPrimaryButton(title: model.say(.save), enabled: canSave) {
        message = PosOfficeStore.addUser(username: name, password: extra)
      }
    case .devices:
      PosPrimaryButton(title: "Wipe", enabled: !name.trimmingCharacters(in: .whitespaces).isEmpty) {
        run { PosOfficeStore.deviceCommand(id: name, command: "wipe") }
      }
      PosPrimaryButton(title: "Resync", enabled: !name.trimmingCharacters(in: .whitespaces).isEmpty) {
        run { PosOfficeStore.deviceCommand(id: name, command: "resync") }
      }
      PosPrimaryButton(title: "Block", enabled: !name.trimmingCharacters(in: .whitespaces).isEmpty) {
        run { PosOfficeStore.deviceCommand(id: name, command: "block") }
      }
    case .labels:
      PosPrimaryButton(title: "Print", enabled: !name.trimmingCharacters(in: .whitespaces).isEmpty) {
        run { PosOfficeStore.printLabel(barcode: name) }
      }
    case .expenditures:
      PosPrimaryButton(title: model.say(.save), enabled: canSave) { run { PosOfficeStore.addExpenditure(amount: number(amount), vendor: extra); return "Saved." } }
      PosPrimaryButton(title: "Delete", enabled: !name.trimmingCharacters(in: .whitespaces).isEmpty) {
        run { PosOfficeStore.deleteExpenditure(id: name) }
      }
    case .bank:
      PosPrimaryButton(title: model.say(.save), enabled: canSave) { run { PosOfficeStore.addBank(name: name, balance: number(amount)); return "Saved." } }
      PosPrimaryButton(title: "Receive", enabled: !name.trimmingCharacters(in: .whitespaces).isEmpty && number(amount) > 0) {
        run { PosOfficeStore.bankTransfer(accountId: name, amount: number(amount), type: "receive", note: extra) }
      }
      PosPrimaryButton(title: "Send", enabled: !name.trimmingCharacters(in: .whitespaces).isEmpty && number(amount) > 0) {
        run { PosOfficeStore.bankTransfer(accountId: name, amount: number(amount), type: "send", note: extra) }
      }
    default:
      EmptyView()
    }
  }

  private func number(_ text: String) -> Double {
    Double(text.filter { $0.isNumber || $0 == "." }) ?? 0
  }

  private func run(_ work: () -> String) {
    message = work()
    reload()
  }

  private func reload() {
    switch model.desk {
    case .dashboard: lines = PosOfficeStore.dashboard()
    case .products: lines = PosOfficeStore.products()
    case .inventory: lines = PosOfficeStore.inventory()
    case .categories: lines = PosOfficeStore.categories()
    case .accountant: lines = PosOfficeStore.accountant()
    case .users: lines = PosOfficeStore.users()
    case .devices: lines = PosOfficeStore.devices()
    case .server: lines = PosOfficeStore.server()
    case .labels: lines = PosOfficeStore.labels()
    case .expenditures: lines = PosOfficeStore.expenditures()
    case .bank: lines = PosOfficeStore.bank()
    default: lines = []
    }
  }
}

enum PosOfficeStore {
  static func dashboard() -> [String] {
    guard let db = dbRead() else { return ["The shop database was not read."] }
    defer { sqlite3_close(db) }
    let products = PosShopDatabase.queryInt(db, "SELECT COUNT(*) FROM products", []) ?? 0
    let low = PosShopDatabase.queryInt(db, "SELECT COUNT(*) FROM products WHERE stock > 0 AND stock <= COALESCE(lowStockThreshold, 5)", []) ?? 0
    let sales = PosShopDatabase.queryDouble(db, "SELECT COALESCE(SUM(totalAmount - discount), 0) FROM sale_invoices", []) ?? 0
    let count = PosShopDatabase.queryInt(db, "SELECT COUNT(*) FROM sale_invoices", []) ?? 0
    return [
      "Products \(products)",
      "Low stock \(low)",
      "Sales \(count)",
      "\(PosMoney.text(sales)) IQD",
    ]
  }

  static func products() -> [String] {
    guard let db = dbRead() else { return [] }
    defer { sqlite3_close(db) }
    return PosShopDatabase.queryRows(db, "SELECT id, barcode, name, price, stock FROM products ORDER BY name LIMIT 200", []).map { row in
      let name = (row["name"] as? String) ?? ""
      let code = (row["barcode"] as? String) ?? ""
      let price = (row["price"] as? Double) ?? Double(row["price"] as? Int ?? 0)
      let stock = (row["stock"] as? Int) ?? 0
      return "\((row["id"] as? String) ?? "")  \(code)  \(name)  \(PosMoney.text(price)) IQD  stock \(stock)"
    }
  }

  static func addProduct(name: String, barcode: String, price: Double) {
    guard let db = dbWrite() else { return }
    defer { sqlite3_close(db) }
    let id = PosShopDatabase.isoLocal()
    let code = barcode.isEmpty ? id : barcode
    if PosShopDatabase.execute(db, "INSERT INTO products (id, barcode, name, price, stock, currentWac, wholesalePrice, wholesalerPrice) VALUES (?, ?, ?, ?, 0, 0, 0, 0)", [id, code, name, price]) {
      PosShopDatabase.enqueue(db, "products", id, ["barcode": code, "name": name, "price": price, "stock": 0])
    }
  }

  static func inventory() -> [String] {
    guard let db = dbRead() else { return [] }
    defer { sqlite3_close(db) }
    let sku = PosShopDatabase.queryInt(db, "SELECT COUNT(*) FROM products", []) ?? 0
    let sellable = PosShopDatabase.queryInt(db, "SELECT COALESCE(SUM(b.qty),0) FROM stock_balances b INNER JOIN locations l ON l.id = b.locationId WHERE l.isSellable = 1", []) ?? 0
    let value = PosShopDatabase.queryDouble(db, "SELECT COALESCE(SUM(b.qty * p.currentWac),0) FROM stock_balances b INNER JOIN products p ON p.id = b.productId INNER JOIN locations l ON l.id = b.locationId WHERE l.isSellable = 1", []) ?? 0
    var lines = ["SKUs \(sku)", "Sellable \(sellable)", "\(PosMoney.text(value)) IQD"]
    let rows = PosShopDatabase.queryRows(db, "SELECT p.name AS name, b.qty AS qty FROM stock_balances b INNER JOIN products p ON p.id = b.productId WHERE b.qty != 0 ORDER BY p.name LIMIT 100", [])
    lines.append(contentsOf: rows.map { "\(($0["name"] as? String) ?? "")  \(($0["qty"] as? Int) ?? 0)" })
    return lines
  }

  static func categories() -> [String] {
    guard let db = dbRead() else { return [] }
    defer { sqlite3_close(db) }
    return PosShopDatabase.queryRows(db, "SELECT id, name FROM categories ORDER BY orderIndex, name", []).map { row in
      "\((row["id"] as? String) ?? "")  \((row["name"] as? String) ?? "")"
    }
  }

  static func addCategory(name: String) {
    guard let db = dbWrite() else { return }
    defer { sqlite3_close(db) }
    let id = PosShopDatabase.isoLocal()
    let order = (PosShopDatabase.queryInt(db, "SELECT COUNT(*) FROM categories", []) ?? 0)
    if PosShopDatabase.execute(db, "INSERT INTO categories (id, name, iconCodePoint, colorValue, description, orderIndex) VALUES (?, ?, 0, 0, '', ?)", [id, name, order]) {
      PosShopDatabase.enqueue(db, "categories", id, ["name": name, "orderIndex": order, "description": ""])
    }
  }

  static func accountant() -> [String] {
    guard let db = dbRead() else { return ["The shop database was not read."] }
    defer { sqlite3_close(db) }
    return accountantLines(db)
  }

  static func users() -> [String] {
    guard let db = dbRead() else { return [] }
    defer { sqlite3_close(db) }
    return PosShopDatabase.queryRows(db, "SELECT username, name, role FROM users ORDER BY username", []).map { row in
      "\((row["username"] as? String) ?? "")  \((row["name"] as? String) ?? "")  \((row["role"] as? String) ?? "")"
    }
  }

  static func addUser(username: String, password: String) -> String {
    _ = username
    _ = password
    return "The password hash is not available."
  }

  static func devices() -> [String] {
    let token = UserDefaults.standard.string(forKey: "flutter.cloudAccessToken") ?? ""
    if token.isEmpty { return ["No cloud token. Supplier login stores one."] }
    return getJSON(url: "https://api.lanicenter.com/api/pos/devices", token: token)
  }

  static func server() -> [String] {
    return [
      "Local \(probe("http://127.0.0.1:3000/health"))",
      "Public \(probe("https://api.lanicenter.com/api/pos/health"))",
    ]
  }

  static func labels() -> [String] {
    guard let db = dbRead() else { return [] }
    defer { sqlite3_close(db) }
    return PosShopDatabase.queryRows(db, "SELECT name, barcode, price FROM products ORDER BY name LIMIT 100", []).map { row in
      let name = (row["name"] as? String) ?? ""
      let code = (row["barcode"] as? String) ?? ""
      let price = (row["price"] as? Double) ?? Double(row["price"] as? Int ?? 0)
      return "\(name)\n\(code)\n\(PosMoney.text(price)) IQD"
    }
  }

  static func expenditures() -> [String] {
    guard let db = dbRead() else { return [] }
    defer { sqlite3_close(db) }
    return PosShopDatabase.queryRows(db, "SELECT id, vendor, amount, date FROM expenditures WHERE COALESCE(isDeleted,0) = 0 ORDER BY date DESC LIMIT 100", []).map { row in
      let amount = (row["amount"] as? Double) ?? Double(row["amount"] as? Int ?? 0)
      return "\((row["id"] as? String) ?? "")  \((row["vendor"] as? String) ?? "")  \(PosMoney.text(amount)) IQD"
    }
  }

  static func addExpenditure(amount: Double, vendor: String) {
    guard let db = dbWrite() else { return }
    defer { sqlite3_close(db) }
    let id = PosShopDatabase.isoLocal()
    let date = PosShopDatabase.isoLocal()
    if PosShopDatabase.execute(db, "INSERT INTO expenditures (id, date, amount, currency, vendor, note, isDeleted) VALUES (?, ?, ?, 'IQD', ?, '', 0)", [id, date, amount, vendor]) {
      PosShopDatabase.enqueue(db, "expenditures", id, ["date": date, "amount": amount, "currency": "IQD", "vendor": vendor, "isDeleted": 0])
    }
  }

  static func bank() -> [String] {
    guard let db = dbRead() else { return [] }
    defer { sqlite3_close(db) }
    var lines = PosShopDatabase.queryRows(db, "SELECT id, name, balance FROM bank_accounts ORDER BY name", []).map { row in
      let balance = (row["balance"] as? Double) ?? Double(row["balance"] as? Int ?? 0)
      return "\((row["id"] as? String) ?? "")  \((row["name"] as? String) ?? "")  \(PosMoney.text(balance)) IQD"
    }
    guard PosShopDatabase.tableExists(db, "bank_transactions") else { return lines }
    let txs = PosShopDatabase.queryRows(db, "SELECT accountId, type, amount, note, date FROM bank_transactions ORDER BY date DESC LIMIT 40", [])
    lines.append(contentsOf: txs.map { row in
      let amount = (row["amount"] as? Double) ?? Double(row["amount"] as? Int ?? 0)
      let type = (row["type"] as? String) ?? ""
      let note = (row["note"] as? String) ?? ""
      return "\((row["accountId"] as? String) ?? "")  \(type)  \(PosMoney.text(amount)) IQD  \(note)"
    })
    return lines
  }

  static func addBank(name: String, balance: Double) {
    guard let db = dbWrite() else { return }
    defer { sqlite3_close(db) }
    let id = UUID().uuidString.lowercased()
    if PosShopDatabase.execute(db, "INSERT INTO bank_accounts (id, name, balance) VALUES (?, ?, ?)", [id, name, balance]) {
      PosShopDatabase.enqueue(db, "bank_accounts", id, ["name": name, "balance": balance])
    }
  }

  static func dbRead() -> OpaquePointer? {
    guard let path = path() else { return nil }
    return PosShopDatabase.openRead(path)
  }

  static func dbWrite() -> OpaquePointer? {
    guard let path = path() else { return nil }
    return PosShopDatabase.openWrite(path)
  }

  private static func path() -> String? {
    let files = FileManager.default
    guard let support = files.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
    let current = support.appendingPathComponent("lanicenter_pos").appendingPathComponent("databace").appendingPathComponent("lanicenter_pos.db")
    if files.fileExists(atPath: current.path) { return current.path }
    let legacy = support.deletingLastPathComponent().appendingPathComponent("sana_center").appendingPathComponent("databace").appendingPathComponent("sana_center.db")
    if files.fileExists(atPath: legacy.path) { return legacy.path }
    return nil
  }

  private static func probe(_ raw: String) -> String {
    guard let url = URL(string: raw) else { return "closed" }
    let semaphore = DispatchSemaphore(value: 0)
    var text = "closed"
    URLSession.shared.dataTask(with: url) { data, response, _ in
      let code = (response as? HTTPURLResponse)?.statusCode ?? 0
      let body = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
      text = "\(code) \(body.prefix(80))"
      semaphore.signal()
    }.resume()
    _ = semaphore.wait(timeout: .now() + 4)
    return text
  }

  private static func getJSON(url: String, token: String) -> [String] {
    guard let url = URL(string: url) else { return [] }
    var request = URLRequest(url: url)
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    request.setValue("LaniCenter-POS", forHTTPHeaderField: "X-Client")
    let semaphore = DispatchSemaphore(value: 0)
    var lines = ["No devices were returned."]
    URLSession.shared.dataTask(with: request) { data, response, _ in
      let code = (response as? HTTPURLResponse)?.statusCode ?? 0
      if code >= 200 && code < 300, let data, let json = try? JSONSerialization.jsonObject(with: data) {
        lines = flattenDevices(json)
      } else {
        lines = ["HTTP \(code)"]
      }
      semaphore.signal()
    }.resume()
    _ = semaphore.wait(timeout: .now() + 8)
    return lines
  }

  private static func flattenDevices(_ json: Any) -> [String] {
    let list: [Any]
    if let array = json as? [Any] { list = array }
    else if let map = json as? [String: Any], let data = map["data"] as? [Any] { list = data }
    else if let map = json as? [String: Any], let data = map["devices"] as? [Any] { list = data }
    else { return ["No devices were returned."] }
    if list.isEmpty { return ["No devices were returned."] }
    return list.compactMap { item in
      guard let row = item as? [String: Any] else { return nil }
      let id = (row["id"] as? String) ?? ""
      let name = (row["name"] as? String) ?? (row["label"] as? String) ?? id
      let status = (row["status"] as? String) ?? ""
      return "\(id)  \(name)  \(status)"
    }
  }
}
