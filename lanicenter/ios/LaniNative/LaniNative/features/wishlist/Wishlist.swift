import Foundation
import SwiftUI

/// Buyer wishlist. Routes match `CartService` / `WishlistShelfNotifier` in the Dart app.
/// GET  /api/storefront/wishlist
/// POST /api/storefront/wishlist/toggle   {"productId"}
/// GET  /api/storefront/products/:id
/// PUT  /api/storefront/cart              {"productId","quantity","variantId"?}
/// `/favorites` is the same screen. There is no separate favorites route.

enum LaniWishlistCopy {
  static let title = "دڵخوازەکان"
  static let empty = "ھیچ بەرھەمێک لە دڵخوازەکان نییە.\nپەنجە بنێ بە ئایکۆنی دڵ لەسەر ھەر بەرھەمێک بۆ پاشەکەوتکردنی لێرە."
  static let partial = "نەتوانرا ھەندێک لە بەرھەمەکانی دڵخوازەکان باربکرێن"
  static let shop = "ئێستا کڕین بکە"
  static let retry = "دووبارە ھەوڵبدەرەوە"
  static let added = "خرایە سەبەتەی کڕین"
  static let add = "بیخە سەبەتەی کڕین"
  static let heartAdd = "زیادکردن بۆ دڵخوازەکان"
  static let remove = "سڕینەوە لە دڵخوازەکان"
  static let sheetTitle = "مۆدێل و بڕ دیاری بکە"
  static let sheetHint = "بۆ ھەر مۆدێلێک بڕێک دابنێ، پاشان ھەمووی بخە سەبەتەی کڕین."
  static let pickQty = "بۆ ئەو مۆدێلانەی دەتەوێت بڕەکە دیاری بکە"
  static let back = "گەڕانەوە"

  static func message(_ key: String) -> String {
    switch key {
    case "err_network":
      return "کێشەی ھێڵی ئینتەرنێت ھەیە. تکایە دووبارە ھەوڵبدەرەوە."
    case "err_timeout":
      return "وەڵامەکە زۆر دواکەوت. دووبارە ھەوڵبدەرەوە."
    case "err_unauthorized":
      return "تکایە دووبارە بچۆ ژوورەوە."
    case "err_product_not_found", "err_product_not_found_org":
      return "بەرھەم نەدۆزرایەوە."
    case "err_out_of_stock":
      return "ھەندێک لە بەرھەمەکان لە کۆگا نەماون."
    case "err_insufficient_stock":
      return "بڕی پێویست لەم بەرھەمە لە کۆگا بەردەست نییە."
    default:
      return "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
    }
  }

  static func addCount(_ count: Int) -> String {
    if count <= 1 { return "1 دانە بخە سەبەتەی کڕین" }
    return "\(count) دانە بخە سەبەتەی کڕین"
  }
}

struct LaniWishFailure: Error {
  let key: String
}

enum LaniWishLoad {
  case ready([LaniWishProduct], failed: Int)
  case failed(String)
}

struct LaniWishVariant: Identifiable, Hashable {
  let id: String
  let title: String
  let available: Bool
  let stock: Int
}

struct LaniWishProduct: Identifiable, Hashable {
  let id: String
  let title: String
  let price: Double
  let imageURL: URL?
  let trackInventory: Bool
  let variants: [LaniWishVariant]
  let raw: String

  func defaultVariantId() -> String? {
    if let variant = variants.first(where: { $0.available && (!trackInventory || $0.stock > 0) }), !variant.id.isEmpty {
      return variant.id
    }
    if let variant = variants.first(where: { $0.available && !$0.id.isEmpty }) {
      return variant.id
    }
    if let variant = variants.first, !variant.id.isEmpty {
      return variant.id
    }
    return nil
  }

  func object() -> [String: Any] {
    if let data = raw.data(using: .utf8),
       let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
      return obj
    }
    var fallback: [String: Any] = [
      "id": id,
      "nameCkb": title,
      "price": price,
      "trackInventory": trackInventory,
      "variants": variants.map { variant -> [String: Any] in
        [
          "id": variant.id,
          "titleCkb": variant.title,
          "isAvailable": variant.available,
          "stock": variant.stock,
          "stockReserved": 0,
        ]
      },
    ]
    if let imageURL {
      fallback["image"] = imageURL.absoluteString
    }
    return fallback
  }

  static func parse(_ obj: [String: Any]) -> LaniWishProduct? {
    let id = wishText(obj["id"])
    if id.isEmpty { return nil }
    guard JSONSerialization.isValidJSONObject(obj),
          let data = try? JSONSerialization.data(withJSONObject: obj),
          let raw = String(data: data, encoding: .utf8) else {
      return nil
    }
    let title = wishFirst(obj, ["nameCkb", "name", "nameAr", "nameEn", "title"])
    return LaniWishProduct(
      id: id,
      title: title.isEmpty ? id : title,
      price: wishNumber(obj["price"]),
      imageURL: wishImage(obj),
      trackInventory: wishFlag(obj, "trackInventory", default: true),
      variants: wishVariants(obj),
      raw: raw
    )
  }

  static func list(from body: Any) -> [LaniWishProduct] {
    guard let obj = body as? [String: Any] else { return [] }
    let rows = obj["items"] as? [Any] ?? []
    var seen = Set<String>()
    var out: [LaniWishProduct] = []
    for row in rows {
      guard let item = row as? [String: Any] else { continue }
      let product = (item["product"] as? [String: Any]) ?? item
      guard let parsed = parse(product), seen.insert(parsed.id).inserted else { continue }
      out.append(parsed)
    }
    return out
  }

  static func shelf(from data: Data) -> [LaniWishProduct] {
    guard let rows = try? JSONSerialization.jsonObject(with: data) as? [Any] else { return [] }
    var seen = Set<String>()
    var out: [LaniWishProduct] = []
    for row in rows {
      guard let obj = row as? [String: Any],
            let parsed = parse(obj),
            seen.insert(parsed.id).inserted else { continue }
      out.append(parsed)
    }
    return out
  }
}

enum LaniWishlistHTTP {
  static func wishlist() async throws -> [LaniWishProduct] {
    LaniWishProduct.list(from: try await call(segments: ["wishlist"], method: "GET", json: nil))
  }

  static func toggle(_ productId: String) async throws -> Bool {
    let body = try await call(
      segments: ["wishlist", "toggle"],
      method: "POST",
      json: ["productId": productId]
    )
    guard let obj = body as? [String: Any] else { return false }
    return wishBool(obj["wished"], default: false)
  }

  static func product(_ id: String) async throws -> LaniWishProduct {
    let body = try await call(segments: ["products", id], method: "GET", json: nil)
    if let obj = body as? [String: Any],
       let nested = obj["product"] as? [String: Any],
       let parsed = LaniWishProduct.parse(nested) {
      return parsed
    }
    if let obj = body as? [String: Any], let parsed = LaniWishProduct.parse(obj) {
      return parsed
    }
    throw LaniWishFailure(key: "err_product_not_found")
  }

  static func call(segments: [String], method: String, json: [String: Any]?) async throws -> Any {
    var url = LaniAPI.base
    for piece in ["api", "storefront"] + segments {
      let clean = piece.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
      if clean.isEmpty { continue }
      url.appendPathComponent(clean)
    }
    var request = URLRequest(url: url)
    request.httpMethod = method
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.timeoutInterval = 20
    if let token = LaniSession.token, !token.isEmpty {
      request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    }
    if let json {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      guard JSONSerialization.isValidJSONObject(json) else {
        throw LaniWishFailure(key: "err_generic")
      }
      request.httpBody = try JSONSerialization.data(withJSONObject: json)
    }
    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await URLSession.shared.data(for: request)
    } catch let error as URLError {
      throw LaniWishFailure(key: error.code == .timedOut ? "err_timeout" : "err_network")
    } catch {
      throw LaniWishFailure(key: "err_network")
    }
    let code = (response as? HTTPURLResponse)?.statusCode ?? 0
    if !(200 ... 299).contains(code) {
      throw LaniWishFailure(key: wishErrorKey(data: data, code: code))
    }
    if data.isEmpty { return [String: Any]() }
    guard let parsed = try? JSONSerialization.jsonObject(with: data) else {
      throw LaniWishFailure(key: "err_generic")
    }
    return parsed
  }
}

private enum LaniWishBucket {
  case guest
  case member

  var key: String {
    switch self {
    case .guest: return "lani_guest_wish_v1"
    case .member: return "lani_member_wish_v1"
    }
  }
}

private enum LaniWishDisk {
  static let shelfKey = "lani_wish_shelf_v1"
  static let guestCartKey = "lani_guest_cart_v2"
  static let maxQty = 9999

  static func ids(_ bucket: LaniWishBucket) -> Set<String> {
    let defaults = UserDefaults.standard
    if let list = defaults.stringArray(forKey: bucket.key) {
      return Set(list.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty })
    }
    guard let raw = defaults.string(forKey: bucket.key),
          let data = raw.data(using: .utf8),
          let list = try? JSONSerialization.jsonObject(with: data) as? [Any] else {
      return []
    }
    return Set(list.compactMap { value in
      let text = wishText(value)
      return text.isEmpty ? nil : text
    })
  }

  static func write(_ bucket: LaniWishBucket, _ ids: Set<String>) {
    UserDefaults.standard.set(Array(ids), forKey: bucket.key)
  }

  static func shelf() -> [LaniWishProduct] {
    guard let raw = UserDefaults.standard.string(forKey: shelfKey),
          let data = raw.data(using: .utf8) else {
      return []
    }
    return LaniWishProduct.shelf(from: data)
  }

  static func writeShelf(_ items: [LaniWishProduct]) {
    let rows = items.map { $0.object() }
    guard JSONSerialization.isValidJSONObject(rows),
          let data = try? JSONSerialization.data(withJSONObject: rows),
          let raw = String(data: data, encoding: .utf8) else {
      return
    }
    UserDefaults.standard.set(raw, forKey: shelfKey)
  }

  static func addGuestCart(product: LaniWishProduct, variantId: String, quantity: Int) {
    guard quantity > 0 else { return }
    var rows: [[String: Any]] = []
    if let raw = UserDefaults.standard.string(forKey: guestCartKey),
       let data = raw.data(using: .utf8),
       let parsed = try? JSONSerialization.jsonObject(with: data) as? [Any] {
      rows = parsed.compactMap { $0 as? [String: Any] }
    }
    var found = false
    for index in rows.indices {
      let productMap = rows[index]["product"] as? [String: Any] ?? [:]
      let pid = wishText(productMap["id"])
      let vid = wishText(rows[index]["variantId"])
      if pid == product.id && vid == variantId {
        let next = min(max(0, wishInt(rows[index]["quantity"])) + quantity, maxQty)
        rows[index]["quantity"] = next
        found = true
        break
      }
    }
    if !found {
      var row: [String: Any] = [
        "product": product.object(),
        "quantity": min(quantity, maxQty),
      ]
      if !variantId.isEmpty {
        row["variantId"] = variantId
      }
      rows.append(row)
    }
    guard JSONSerialization.isValidJSONObject(rows),
          let data = try? JSONSerialization.data(withJSONObject: rows),
          let raw = String(data: data, encoding: .utf8) else {
      return
    }
    UserDefaults.standard.set(raw, forKey: guestCartKey)
  }
}

@MainActor
final class LaniWishlistStore: ObservableObject {
  static let shared = LaniWishlistStore()

  @Published private(set) var ids: Set<String> = []
  private var generation = 0

  func contains(_ productId: String) -> Bool {
    ids.contains(productId)
  }

  func peekMemberShelf() -> [LaniWishProduct] {
    guard LaniSession.signedIn else { return [] }
    let local = LaniWishDisk.ids(.member)
    if local.isEmpty { return [] }
    ids = local
    return LaniWishDisk.shelf().filter { local.contains($0.id) }
  }

  func load() async -> LaniWishLoad {
    let gen = bump()
    if !LaniSession.signedIn {
      let guest = LaniWishDisk.ids(.guest)
      if gen == generation { ids = guest }
      if guest.isEmpty { return .ready([], failed: 0) }
      var out: [LaniWishProduct] = []
      var failed = 0
      for id in guest {
        do {
          out.append(try await LaniWishlistHTTP.product(id))
        } catch is CancellationError {
          return .failed("cancelled")
        } catch {
          failed += 1
        }
      }
      let current = ids
      return .ready(out.filter { current.contains($0.id) }, failed: failed)
    }

    let guest = LaniWishDisk.ids(.guest)
    if !guest.isEmpty {
      do {
        try await syncGuest(guest)
      } catch is CancellationError {
        return .failed("cancelled")
      } catch {
      }
    }
    do {
      let items = try await LaniWishlistHTTP.wishlist()
      LaniWishDisk.writeShelf(items)
      let serverIds = Set(items.map(\.id))
      LaniWishDisk.write(.member, serverIds)
      if gen == generation { ids = serverIds }
      let current = ids
      return .ready(items.filter { current.contains($0.id) }, failed: 0)
    } catch is CancellationError {
      return .failed("cancelled")
    } catch let error as LaniWishFailure {
      let local = LaniWishDisk.ids(.member)
      if gen == generation, ids.isEmpty { ids = local }
      let cached = LaniWishDisk.shelf().filter { ids.contains($0.id) }
      if !cached.isEmpty { return .ready(cached, failed: 0) }
      return .failed(error.key)
    } catch {
      return .failed("err_generic")
    }
  }

  func toggle(productId: String) async -> Bool {
    let id = productId.trimmingCharacters(in: .whitespacesAndNewlines)
    if id.isEmpty { return false }
    let gen = bump()
    var next = ids
    let wished = !next.contains(id)
    if wished {
      next.insert(id)
    } else {
      next.remove(id)
    }
    ids = next
    if LaniSession.signedIn {
      LaniWishDisk.write(.member, next)
      do {
        let serverWished = try await LaniWishlistHTTP.toggle(id)
        guard gen == generation else { return wished }
        var corrected = ids
        if serverWished {
          corrected.insert(id)
        } else {
          corrected.remove(id)
        }
        ids = corrected
        LaniWishDisk.write(.member, corrected)
      } catch {
        return wished
      }
      return wished
    }
    LaniWishDisk.write(.guest, next)
    return wished
  }

  func add(product: LaniWishProduct, variantId: String?, quantity: Int) async throws {
    let qty = min(max(quantity, 0), LaniWishDisk.maxQty)
    if qty == 0 || product.id.isEmpty { return }
    let vid = (variantId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    if LaniSession.signedIn {
      let body = try await LaniWishlistHTTP.call(segments: ["cart"], method: "GET", json: nil)
      let existing = wishCartQuantity(body, productId: product.id, variantId: vid)
      var payload: [String: Any] = [
        "productId": product.id,
        "quantity": min(existing + qty, LaniWishDisk.maxQty),
      ]
      if !vid.isEmpty {
        payload["variantId"] = vid
      }
      _ = try await LaniWishlistHTTP.call(segments: ["cart"], method: "PUT", json: payload)
      return
    }
    LaniWishDisk.addGuestCart(product: product, variantId: vid, quantity: qty)
  }

  private func syncGuest(_ guest: Set<String>) async throws {
    let existing = try await LaniWishlistHTTP.wishlist()
    let have = Set(existing.map(\.id))
    LaniWishDisk.writeShelf(existing)
    LaniWishDisk.write(.member, have)
    for id in guest where !have.contains(id) {
      do {
        _ = try await LaniWishlistHTTP.toggle(id)
      } catch {
        continue
      }
    }
    LaniWishDisk.write(.guest, [])
  }

  private func bump() -> Int {
    generation += 1
    return generation
  }
}

private enum LaniWishPhase {
  case loading
  case ready
  case failed(String)
}

struct LaniWishlistScreen: View {
  var onShop: (() -> Void)?

  @ObservedObject private var store = LaniWishlistStore.shared
  @Environment(\.dismiss) private var dismiss
  @State private var items: [LaniWishProduct] = []
  @State private var phase: LaniWishPhase = .loading
  @State private var partial = false
  @State private var toast = ""
  @State private var busy = false
  @State private var picking: LaniWishProduct?

  private var shown: [LaniWishProduct] {
    items.filter { store.ids.contains($0.id) }
  }

  var body: some View {
    Group {
      switch phase {
      case .loading:
        wishSkeleton
      case .failed(let message):
        LaniRetry(message: message) { await reload() }
      case .ready:
        if shown.isEmpty {
          emptyBody
        } else {
          ScrollView {
            VStack(alignment: .leading, spacing: 12) {
              if partial {
                Text(LaniWishlistCopy.partial)
                  .font(.system(size: 14, weight: .medium))
                  .foregroundStyle(.secondary)
              }
              if !toast.isEmpty {
                Text(toast)
                  .font(.system(size: 14, weight: .semibold))
                  .foregroundStyle(LaniChrome.ocean)
              }
              LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                spacing: 16
              ) {
                ForEach(shown) { product in
                  card(product)
                }
              }
            }
            .padding(16)
          }
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(LaniChrome.canvas)
    .navigationTitle(LaniWishlistCopy.title)
    .navigationBarTitleDisplayMode(.inline)
    .task { await start() }
    .refreshable { await reload() }
    .sheet(item: $picking) { product in
      LaniWishVariantSheet(product: product) { lines in
        Task { await add(product, lines: lines) }
      }
    }
  }

  private var emptyBody: some View {
    VStack(spacing: 16) {
      if partial {
        Text(LaniWishlistCopy.partial)
          .font(.system(size: 14, weight: .medium))
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.center)
      }
      Image(systemName: "heart")
        .font(.system(size: 28, weight: .semibold))
        .foregroundStyle(LaniChrome.ocean)
      Text(LaniWishlistCopy.empty)
        .font(.system(size: 16, weight: .medium))
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
      wishPrimary(LaniWishlistCopy.shop, enabled: true) { shop() }
        .frame(maxWidth: 240)
    }
    .padding(24)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private var wishSkeleton: some View {
    LazyVGrid(
      columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
      spacing: 10
    ) {
      RoundedRectangle(cornerRadius: 16, style: .continuous)
        .fill(Color.white.opacity(0.92))
        .frame(height: 200)
      RoundedRectangle(cornerRadius: 16, style: .continuous)
        .fill(Color.white.opacity(0.92))
        .frame(height: 200)
    }
    .padding(16)
    .redacted(reason: .placeholder)
  }

  private func card(_ product: LaniWishProduct) -> some View {
    let wished = store.ids.contains(product.id)
    return VStack(alignment: .leading, spacing: 8) {
      ZStack(alignment: .topTrailing) {
        NavigationLink {
          LaniProductScreen(id: product.id)
        } label: {
          LaniRemoteImage(url: product.imageURL, letter: product.title)
            .frame(maxWidth: .infinity)
            .frame(height: 110)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(LaniSpringButtonStyle())
        Button {
          Task { _ = await store.toggle(productId: product.id) }
        } label: {
          Image(systemName: wished ? "heart.fill" : "heart")
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(wished ? Color(red: 186 / 255, green: 26 / 255, blue: 26 / 255) : Color.primary.opacity(0.55))
            .frame(width: 32, height: 32)
            .background(Color.white, in: Circle())
        }
        .buttonStyle(LaniSpringButtonStyle())
        .padding(6)
        .accessibilityLabel(wished ? LaniWishlistCopy.remove : LaniWishlistCopy.heartAdd)
      }
      NavigationLink {
        LaniProductScreen(id: product.id)
      } label: {
        VStack(alignment: .leading, spacing: 4) {
          Text(product.title)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Color.primary)
            .lineLimit(2)
            .multilineTextAlignment(.leading)
          Text(LaniJSON.iqd(product.price))
            .font(.system(size: 14, weight: .bold).monospacedDigit())
            .foregroundStyle(LaniChrome.ocean)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .buttonStyle(LaniSpringButtonStyle())
      wishPrimary(LaniWishlistCopy.add, enabled: !busy) {
        if product.variants.count > 1 {
          picking = product
        } else {
          Task { await add(product, lines: [(product.defaultVariantId() ?? "", 1)]) }
        }
      }
    }
    .padding(10)
    .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
  }

  private func wishPrimary(_ title: String, enabled: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title)
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(Color.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(LaniChrome.ocean.opacity(enabled ? 1 : 0.4), in: Capsule())
    }
    .buttonStyle(LaniSpringButtonStyle())
    .disabled(!enabled)
  }

  private func start() async {
    if LaniSession.signedIn {
      let cached = store.peekMemberShelf()
      if !cached.isEmpty {
        items = cached
        phase = .ready
      }
    }
    await reload()
  }

  private func reload() async {
    if items.isEmpty { phase = .loading }
    switch await store.load() {
    case .ready(let products, let failed):
      items = products
      partial = failed > 0
      phase = .ready
    case .failed(let key):
      if key == "cancelled" { return }
      if items.isEmpty {
        phase = .failed(LaniWishlistCopy.message(key))
      }
    }
  }

  private func add(_ product: LaniWishProduct, lines: [(String, Int)]) async {
    if busy { return }
    let chosen = lines.filter { $0.1 > 0 }
    if chosen.isEmpty {
      toast = LaniWishlistCopy.pickQty
      return
    }
    busy = true
    defer { busy = false }
    do {
      for line in chosen {
        try await store.add(product: product, variantId: line.0, quantity: line.1)
      }
      toast = LaniWishlistCopy.added
    } catch let error as LaniWishFailure {
      toast = LaniWishlistCopy.message(error.key)
    } catch {
      toast = LaniWishlistCopy.message("err_generic")
    }
  }

  private func shop() {
    if let onShop {
      onShop()
    } else {
      dismiss()
    }
  }
}

private struct LaniWishVariantSheet: View {
  let product: LaniWishProduct
  let onAdd: ([(String, Int)]) -> Void

  @Environment(\.dismiss) private var dismiss
  @State private var qty: [String: Int] = [:]
  @State private var note = ""

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          Text(LaniWishlistCopy.sheetHint)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(.secondary)
          ForEach(product.variants) { variant in
            HStack(spacing: 12) {
              VStack(alignment: .leading, spacing: 4) {
                Text(variant.title)
                  .font(.system(size: 16, weight: .semibold))
                  .lineLimit(2)
                Text(LaniJSON.iqd(product.price))
                  .font(.system(size: 14, weight: .semibold).monospacedDigit())
                  .foregroundStyle(LaniChrome.ocean)
              }
              Spacer(minLength: 8)
              Button {
                change(variant.id, -1)
              } label: {
                Image(systemName: "minus.circle")
                  .font(.system(size: 22, weight: .semibold))
              }
              .buttonStyle(LaniSpringButtonStyle())
              .disabled(!variant.available)
              Text("\(qty[variant.id] ?? 0)")
                .font(.system(size: 16, weight: .bold).monospacedDigit())
                .frame(minWidth: 28)
              Button {
                change(variant.id, 1)
              } label: {
                Image(systemName: "plus.circle")
                  .font(.system(size: 22, weight: .semibold))
              }
              .buttonStyle(LaniSpringButtonStyle())
              .disabled(!variant.available)
            }
            .padding(12)
            .background(LaniChrome.canvas, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
          }
          if !note.isEmpty {
            Text(note)
              .font(.system(size: 14, weight: .medium))
              .foregroundStyle(.secondary)
          }
          Button {
            confirm()
          } label: {
            Text(LaniWishlistCopy.addCount(total))
              .font(.system(size: 16, weight: .semibold).monospacedDigit())
              .foregroundStyle(Color.white)
              .frame(maxWidth: .infinity)
              .padding(.vertical, 12)
              .background(LaniChrome.ocean.opacity(total > 0 ? 1 : 0.4), in: Capsule())
          }
          .buttonStyle(LaniSpringButtonStyle())
          .disabled(total == 0)
        }
        .padding(16)
      }
      .background(Color.white)
      .navigationTitle(LaniWishlistCopy.sheetTitle)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(LaniWishlistCopy.back) { dismiss() }
        }
      }
    }
  }

  private var total: Int {
    qty.values.reduce(0, +)
  }

  private func change(_ id: String, _ delta: Int) {
    let next = min(LaniWishDisk.maxQty, max(0, (qty[id] ?? 0) + delta))
    qty[id] = next
  }

  private func confirm() {
    let lines = product.variants.map { ($0.id, qty[$0.id] ?? 0) }.filter { $0.1 > 0 }
    if lines.isEmpty {
      note = LaniWishlistCopy.pickQty
      return
    }
    dismiss()
    onAdd(lines)
  }
}

private func wishText(_ value: Any?) -> String {
  switch value {
  case let text as String:
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed == "null" ? "" : trimmed
  case let number as NSNumber:
    if CFGetTypeID(number) == CFBooleanGetTypeID() {
      return ""
    }
    return number.stringValue
  default:
    return ""
  }
}

private func wishNumber(_ value: Any?) -> Double {
  switch value {
  case let number as NSNumber:
    return number.doubleValue
  case let text as String:
    return Double(text.filter { $0.isNumber || $0 == "." }) ?? 0
  default:
    return 0
  }
}

private func wishInt(_ value: Any?) -> Int {
  switch value {
  case let number as NSNumber:
    return number.intValue
  case let text as String:
    return Int(text) ?? 0
  default:
    return 0
  }
}

private func wishBool(_ value: Any?, default defaultValue: Bool) -> Bool {
  switch value {
  case let flag as Bool:
    return flag
  case let number as NSNumber:
    return number.boolValue
  case let text as String:
    if text == "true" { return true }
    if text == "false" { return false }
    return defaultValue
  default:
    return defaultValue
  }
}

private func wishFlag(_ obj: [String: Any], _ key: String, default defaultValue: Bool) -> Bool {
  guard let value = obj[key] else { return defaultValue }
  if value is NSNull { return defaultValue }
  return wishBool(value, default: defaultValue)
}

private func wishFirst(_ obj: [String: Any], _ keys: [String]) -> String {
  for key in keys {
    let value = wishText(obj[key])
    if !value.isEmpty { return value }
  }
  return ""
}

private func wishImage(_ obj: [String: Any]) -> URL? {
  let keys = ["image", "thumbnail", "thumb", "coverImage", "primaryImage", "mainImage", "logo"]
  for key in keys {
    if let url = wishMedia(obj[key]) { return url }
  }
  if let images = obj["images"] as? [Any] {
    for image in images {
      if let url = wishMedia(image) { return url }
    }
  }
  return nil
}

private func wishMedia(_ value: Any?) -> URL? {
  let raw: String
  if let obj = value as? [String: Any] {
    raw = wishFirst(obj, ["url", "src", "path"])
  } else {
    raw = wishText(value)
  }
  if raw.isEmpty { return nil }
  if let absolute = URL(string: raw), absolute.scheme != nil { return absolute }
  return URL(string: raw, relativeTo: LaniAPI.base)?.absoluteURL
}

private func wishVariants(_ obj: [String: Any]) -> [LaniWishVariant] {
  guard let rows = obj["variants"] as? [Any] else { return [] }
  var out: [LaniWishVariant] = []
  for row in rows {
    guard let item = row as? [String: Any] else { continue }
    let id = wishText(item["id"])
    if id.isEmpty { continue }
    let title = wishFirst(item, ["titleCkb", "title", "titleEn", "titleAr", "sku"])
    let stock = wishInt(item["stock"])
    let reserved = wishInt(item["stockReserved"])
    let available = max(0, min(stock, stock - reserved))
    out.append(
      LaniWishVariant(
        id: id,
        title: title.isEmpty ? id : title,
        available: wishFlag(item, "isAvailable", default: true),
        stock: available
      )
    )
  }
  return out
}

private func wishCartQuantity(_ body: Any, productId: String, variantId: String) -> Int {
  guard let obj = body as? [String: Any], let rows = obj["items"] as? [Any] else { return 0 }
  var qty = 0
  for row in rows {
    guard let item = row as? [String: Any] else { continue }
    let product = item["product"] as? [String: Any]
    let pid = wishText(item["productId"]).isEmpty ? wishText(product?["id"]) : wishText(item["productId"])
    let vid = wishText(item["variantId"])
    if pid == productId && vid == variantId {
      qty = wishInt(item["quantity"] ?? item["qty"])
    }
  }
  return max(qty, 0)
}

private func wishErrorKey(data: Data, code: Int) -> String {
  let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
  let raw = wishText(obj?["errorKey"])
  if !raw.isEmpty { return raw }
  if code == 401 || code == 403 { return "err_unauthorized" }
  return "err_generic"
}
