import Combine
import Foundation

struct TicketLine: Identifiable, Equatable {
  let productId: String
  var name: String
  var unitPrice: Double
  var quantity: Int

  var id: String { productId }
  var lineTotal: Double { unitPrice * Double(quantity) }
}

final class PosTillModel: ObservableObject {
  let catalog: PosCatalog
  @Published var query = ""
  @Published var categoryId: String?
  @Published var mode: PosPriceMode = .retail
  @Published var lines: [TicketLine] = []
  @Published var missingPrice: String?
  @Published var pendingRemoveId: String?
  @Published var confirmClear = false
  @Published var showingTender = false
  @Published var receivedText = ""
  @Published var tenderNote: String?

  static let quickCash: [Double] = [250, 500, 1_000, 5_000, 10_000, 25_000, 50_000]

  init() {
    catalog = PosShopDatabase.load()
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

  var total: Double {
    PosMoney.roundTotal(subtotal)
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

  func add(_ product: PosProduct) {
    guard let price = product.unitPrice(for: mode) else {
      missingPrice = "No price for \(product.displayName)."
      return
    }
    missingPrice = nil
    if let index = lines.firstIndex(where: { $0.productId == product.id }) {
      lines[index].quantity += 1
    } else {
      lines.append(
        TicketLine(
          productId: product.id,
          name: product.displayName,
          unitPrice: price,
          quantity: 1
        )
      )
    }
  }

  func increase(_ productId: String) {
    guard let index = lines.firstIndex(where: { $0.productId == productId }) else { return }
    lines[index].quantity += 1
  }

  func decrease(_ productId: String) {
    guard let index = lines.firstIndex(where: { $0.productId == productId }) else { return }
    if lines[index].quantity > 1 {
      lines[index].quantity -= 1
    }
  }

  func remove(_ productId: String) {
    lines.removeAll { $0.productId == productId }
    pendingRemoveId = nil
  }

  func clearTicket() {
    lines = []
    pendingRemoveId = nil
    confirmClear = false
    tenderNote = nil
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

  func openTender() {
    receivedText = String(Int(total.rounded(.toNearestOrAwayFromZero)))
    tenderNote = nil
    showingTender = true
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
    tenderNote = "Change \(PosMoney.text(change)) IQD. The sale was not written to the shop database."
  }

  private func matches(_ product: PosProduct, tabs: [PosCategory]) -> Bool {
    guard let selected = categoryId else { return true }
    guard let tab = tabs.first(where: { $0.id == selected }) else { return true }
    let raw = product.categoryName.trimmingCharacters(in: .whitespacesAndNewlines)
    if raw == tab.id || raw.caseInsensitiveCompare(tab.name) == .orderedSame { return true }
    return product.categoryId == tab.id
  }
}
