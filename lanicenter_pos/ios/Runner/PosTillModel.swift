import Combine
import Foundation

enum PosLoginError {
  case empty, closed, bad, hashed
}

struct PosSessionUser {
  let id: String
  let username: String
  let name: String
  let role: String
}

struct PosReceipt: Equatable {
  var method: String
  var customerName: String
  var received: Double
  var change: Double
  var lines: [TicketLine]
  var subtotal: Double
  var discount: Double
  var total: Double
}

struct TicketLine: Identifiable, Equatable {
  let productId: String
  var name: String
  var variant: String
  var unitPrice: Double
  var quantity: Int
  var unitsPerPack: Int
  var soldAsPack: Bool

  var id: String { "\(productId)|\(variant)|\(soldAsPack)" }
  var lineTotal: Double { unitPrice * Double(quantity) }
}

final class PosTillModel: ObservableObject {
  @Published var catalog: PosCatalog
  @Published var saveError: String?
  @Published var desk: PosDesk = .till
  @Published var supplierMode = false
  @Published var challengeId = ""
  @Published var authCode = ""
  @Published var language: PosLanguage = .en
  @Published var username = ""
  @Published var password = ""
  @Published var loginError: PosLoginError?
  @Published var session: PosSessionUser?
  @Published var query = ""
  @Published var categoryId: String?
  @Published var mode: PosPriceMode = .retail
  @Published var lines: [TicketLine] = []
  @Published var missingName: String?
  @Published var pendingRemoveId: String?
  @Published var confirmClear = false
  @Published var showingTender = false
  @Published var showTenderChoice = false
  @Published var showCredit = false
  @Published var showDiscount = false
  @Published var customerId: String?
  @Published var pendingProduct: PosProduct?
  @Published var variantPick = ""
  @Published var sellPack = false
  @Published var discountText = ""
  @Published var discountIsPercent = true
  @Published var receivedText = ""
  @Published var tenderNote: String?
  @Published var receipt: PosReceipt?

  static let quickCash: [Double] = [250, 500, 1_000, 5_000, 10_000, 25_000, 50_000]

  init() {
    catalog = PosShopDatabase.load()
  }

  func say(_ phrase: PosPhrase) -> String {
    PosCopy.text(phrase, language)
  }

  var phase: String {
    if session == nil { return "login" }
    if receipt != nil { return "receipt" }
    if showCredit { return "credit" }
    if showingTender { return "cash" }
    if showTenderChoice { return "choice" }
    if showDiscount { return "discount" }
    if pendingProduct != nil { return "variant" }
    return "till"
  }

  var tabs: [PosCategory] {
    var result: [PosCategory] = []
    var seen = Set<String>()
    for category in catalog.categories {
      let name = category.name.trimmingCharacters(in: .whitespacesAndNewlines)
      if name.isEmpty { continue }
      if seen.insert(category.id).inserted {
        result.append(PosCategory(id: category.id, name: name, order: category.order))
      }
    }
    for product in catalog.products {
      let raw = product.categoryName.trimmingCharacters(in: .whitespacesAndNewlines)
      if raw.isEmpty { continue }
      let known = result.contains { tab in
        tab.id == raw || tab.name.caseInsensitiveCompare(raw) == .orderedSame
      }
      if !known, seen.insert("name:\(raw)").inserted {
        result.append(PosCategory(id: raw, name: raw, order: Int.max))
      }
    }
    return result
  }

  var filtered: [PosProduct] {
    let tabs = self.tabs
    let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    return catalog.products.filter { product in
      if !matches(product, tabs: tabs) { return false }
      if needle.isEmpty { return true }
      return product.name.lowercased().contains(needle) || product.barcode.lowercased().contains(needle)
    }
  }

  var subtotal: Double {
    lines.reduce(0) { $0 + $1.lineTotal }
  }

  var discountAmount: Double {
    let raw = Double(discountText.filter { $0.isNumber || $0 == "." }) ?? 0
    if discountIsPercent {
      return min(subtotal, subtotal * min(raw, 100) / 100)
    }
    return min(subtotal, max(0, raw))
  }

  var total: Double {
    PosMoney.roundTotal(max(0, subtotal - discountAmount))
  }

  var received: Double {
    Double(receivedText.filter(\.isNumber)) ?? 0
  }

  var change: Double {
    max(0, received - total)
  }

  var canFinish: Bool {
    !lines.isEmpty && received + 0.001 >= total
  }

  var filtering: Bool {
    categoryId != nil || !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  func signIn() {
    if supplierMode {
      signInSupplier()
      return
    }
    let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
    if user.isEmpty || password.isEmpty {
      loginError = .empty
      return
    }
    guard catalog.opened else {
      loginError = .closed
      return
    }
    guard let match = catalog.users.first(where: {
      $0.username.compare(user, options: .caseInsensitive) == .orderedSame
    }) else {
      loginError = .bad
      return
    }
    if match.password.hasPrefix("$2a$") || match.password.hasPrefix("$2b$") || match.password.hasPrefix("$2y$") {
      loginError = .hashed
      return
    }
    if match.password != password {
      loginError = .bad
      return
    }
    let display = match.name.trimmingCharacters(in: .whitespacesAndNewlines)
    session = PosSessionUser(
      id: match.id,
      username: match.username,
      name: display.isEmpty ? match.username : display,
      role: match.role
    )
    password = ""
    loginError = nil
  }

  func signInSupplier() {
    let ident = username.trimmingCharacters(in: .whitespacesAndNewlines)
    if ident.isEmpty || (challengeId.isEmpty && password.isEmpty) || (!challengeId.isEmpty && authCode.isEmpty) {
      loginError = .empty
      return
    }
    let body = PosShopDatabase.supplierLogin(
      identifier: ident,
      password: password,
      code: challengeId.isEmpty ? nil : authCode,
      challengeId: challengeId.isEmpty ? nil : challengeId
    )
    if body["requires2FA"] as? Bool == true {
      challengeId = "\(body["challengeId"] ?? "")"
      loginError = nil
      return
    }
    let ok = (body["_ok"] as? Bool) == true && body["accessToken"] != nil
    if !ok {
      loginError = .bad
      return
    }
    let user = body["user"] as? [String: Any]
    let name = (user?["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
    session = PosSessionUser(
      id: (user?["id"] as? String) ?? ident,
      username: ident,
      name: (name?.isEmpty == false ? name! : ident),
      role: "admin"
    )
    password = ""
    authCode = ""
    loginError = nil
  }

  func signOut() {
    desk = .till
    session = nil
    password = ""
    loginError = nil
    clearTicket()
    receipt = nil
  }

  func add(_ product: PosProduct) {
    guard product.unitPrice(for: mode) != nil else {
      missingName = product.needsName ? "" : product.displayName
      return
    }
    missingName = nil
    if product.imagePaths.count > 1 || product.unitsPerPack > 1 {
      pendingProduct = product
      variantPick = product.imagePaths.first ?? ""
      sellPack = false
      return
    }
    commit(product, variant: product.imagePaths.first ?? "", asPack: false)
  }

  func confirmVariant() {
    guard let product = pendingProduct else { return }
    commit(product, variant: variantPick, asPack: sellPack && product.unitsPerPack > 1)
    pendingProduct = nil
  }

  func increase(_ lineId: String) {
    guard let index = lines.firstIndex(where: { $0.id == lineId }) else { return }
    let step = lines[index].soldAsPack ? max(1, lines[index].unitsPerPack) : 1
    lines[index].quantity += step
  }

  func decrease(_ lineId: String) {
    guard let index = lines.firstIndex(where: { $0.id == lineId }) else { return }
    let step = lines[index].soldAsPack ? max(1, lines[index].unitsPerPack) : 1
    if lines[index].quantity > step {
      lines[index].quantity -= step
    }
  }

  func remove(_ lineId: String) {
    lines.removeAll { $0.id == lineId }
    pendingRemoveId = nil
  }

  func clearTicket() {
    lines = []
    pendingRemoveId = nil
    confirmClear = false
    tenderNote = nil
    discountText = ""
    receipt = nil
  }

  func showAll() {
    query = ""
    categoryId = nil
  }

  func setMode(_ next: PosPriceMode) {
    mode = next
    lines = lines.map { line in
      guard let product = catalog.products.first(where: { $0.id == line.productId }),
            let price = product.unitPrice(for: next) else {
        return line
      }
      var copy = line
      copy.unitPrice = price
      return copy
    }
  }

  func openPayment() {
    guard !lines.isEmpty else { return }
    showTenderChoice = true
  }

  func openTender() {
    showTenderChoice = false
    receivedText = String(Int(total.rounded(.toNearestOrAwayFromZero)))
    tenderNote = nil
    showingTender = true
  }

  func openCredit() {
    showTenderChoice = false
    customerId = catalog.customers.first?.id
    showCredit = true
  }

  func setReceived(_ text: String) {
    receivedText = text.filter(\.isNumber)
    tenderNote = nil
  }

  func addCash(_ delta: Double) {
    let next = received + delta
    receivedText = String(Int(next.rounded(.toNearestOrAwayFromZero)))
    tenderNote = nil
  }

  func clearReceived() {
    receivedText = ""
    tenderNote = nil
  }

  func confirmTender() {
    guard canFinish else { return }
    let input = saleInput(
      method: "cash",
      customerId: nil,
      customerName: say(.cashCustomer),
      paid: received,
      change: change
    )
    guard PosShopDatabase.saveSale(input) != nil else {
      saveError = say(.notRecorded)
      return
    }
    let built = makeReceipt(method: "cash", customerName: say(.cashCustomer), received: received, change: change)
    finishSavedSale(built)
  }

  func confirmCredit() {
    guard !lines.isEmpty, let id = customerId,
          let customer = catalog.customers.first(where: { $0.id == id }) else { return }
    let input = saleInput(
      method: "debt",
      customerId: customer.id,
      customerName: customer.name,
      paid: 0,
      change: 0
    )
    guard PosShopDatabase.saveSale(input) != nil else {
      saveError = say(.notRecorded)
      return
    }
    let built = makeReceipt(method: "credit", customerName: customer.name, received: 0, change: 0)
    finishSavedSale(built)
  }

  private func saleInput(method: String, customerId: String?, customerName: String, paid: Double, change: Double) -> PosSaleInput {
    PosSaleInput(
      method: method,
      customerId: customerId,
      customerName: customerName,
      userId: session?.id ?? "unknown",
      lines: lines.map {
        PosSaleLineInput(
          productId: $0.productId,
          name: $0.name.isEmpty ? $0.productId : $0.name,
          quantity: $0.quantity,
          unitPrice: $0.unitPrice,
          variant: $0.variant
        )
      },
      subtotal: subtotal,
      discount: discountAmount,
      amountPaid: paid,
      changeDue: change,
      debtAmount: total,
      allowOversell: session?.role == "admin"
    )
  }

  private func finishSavedSale(_ built: PosReceipt) {
    lines = []
    discountText = ""
    pendingRemoveId = nil
    confirmClear = false
    tenderNote = nil
    showingTender = false
    showCredit = false
    showTenderChoice = false
    saveError = nil
    catalog = PosShopDatabase.load()
    receipt = built
  }

  func applyDiscount(_ text: String, percent: Bool) {
    discountText = text.filter { $0.isNumber || $0 == "." }
    discountIsPercent = percent
    showDiscount = false
  }

  func clearDiscount() {
    discountText = ""
    showDiscount = false
  }

  private func commit(_ product: PosProduct, variant: String, asPack: Bool) {
    guard let price = product.unitPrice(for: mode) else {
      missingName = product.displayName
      return
    }
    let qty = asPack ? max(1, product.unitsPerPack) : 1
    let key = "\(product.id)|\(variant)|\(asPack)"
    if let index = lines.firstIndex(where: { $0.id == key }) {
      lines[index].quantity += qty
    } else {
      lines.append(
        TicketLine(
          productId: product.id,
          name: product.needsName ? "" : product.displayName,
          variant: variant,
          unitPrice: price,
          quantity: qty,
          unitsPerPack: product.unitsPerPack,
          soldAsPack: asPack
        )
      )
    }
  }

  private func makeReceipt(method: String, customerName: String, received: Double, change: Double) -> PosReceipt {
    PosReceipt(
      method: method,
      customerName: customerName,
      received: received,
      change: change,
      lines: lines,
      subtotal: subtotal,
      discount: discountAmount,
      total: total
    )
  }

  private func matches(_ product: PosProduct, tabs: [PosCategory]) -> Bool {
    guard let selected = categoryId else { return true }
    guard let tab = tabs.first(where: { $0.id == selected }) else { return true }
    let raw = product.categoryName.trimmingCharacters(in: .whitespacesAndNewlines)
    if raw == tab.id || raw.caseInsensitiveCompare(tab.name) == .orderedSame { return true }
    return product.categoryId == tab.id
  }
}

extension PosProduct {
  var needsName: Bool {
    name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
      barcode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }
}
