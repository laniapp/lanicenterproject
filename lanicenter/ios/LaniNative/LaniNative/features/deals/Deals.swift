import SwiftUI
import UIKit

private enum LaniDealsPhase {
  case loading
  case ready
  case empty
  case failed
}

private enum LaniRailPhase {
  case loading
  case ready
  case failed
  case hidden
}

private enum LaniDealsCallError: Error {
  case unauthorized
  case stock
  case failed
  case offline
}

private struct LaniDealVariant: Identifiable, Hashable {
  let id: String
  let label: String
  let availableStock: Int
  let isAvailable: Bool

  func sellable(tracksInventory: Bool) -> Bool {
    if !isAvailable { return false }
    if !tracksInventory { return true }
    return availableStock > 0
  }
}

private struct LaniDeal: Identifiable, Hashable {
  let id: String
  let nameEn: String
  let nameCkb: String
  let nameAr: String
  let imageURL: URL?
  let price: Double
  let compareAt: Double?
  let discountPercent: Int
  let sellerId: String
  let sponsored: Bool
  let isAvailable: Bool
  let inStock: Bool
  let tracksInventory: Bool
  let variants: [LaniDealVariant]

  func title(lang: String) -> String {
    let value: String
    switch lang {
    case "ar":
      value = nameAr.isEmpty ? (nameCkb.isEmpty ? nameEn : nameCkb) : nameAr
    case "en", "kmr":
      value = nameEn.isEmpty ? (nameCkb.isEmpty ? nameAr : nameCkb) : nameEn
    default:
      value = nameCkb.isEmpty ? (nameAr.isEmpty ? nameEn : nameAr) : nameCkb
    }
    return value.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  func canSell() -> Bool {
    if !isAvailable || !inStock { return false }
    if variants.isEmpty { return true }
    return variants.contains { $0.sellable(tracksInventory: tracksInventory) }
  }
}

private struct LaniDealsCopy {
  let title: String
  let subtitle: String
  let empty: String
  let endsIn: String
  let days: String
  let hours: String
  let minutes: String
  let seconds: String
  let viewAll: String
  let shopNow: String
  let flash: String
  let seeMore: String
  let search: String
  let cart: String
  let retry: String
  let added: String
  let generic: String
  let notFound: String
  let add: String
  let outOfStock: String
  let badgeNew: String
  let back: String
  let confirm: String
  let quantity: String
  let signIn: String

  func message(_ error: Error) -> String {
    switch error {
    case LaniDealsCallError.unauthorized:
      return signIn
    case LaniDealsCallError.stock:
      return outOfStock
    default:
      return generic
    }
  }

  static func forLanguage(_ lang: String) -> LaniDealsCopy {
    switch lang {
    case "en", "kmr":
      return LaniDealsCopy(
        title: "Deals",
        subtitle: "Unbeatable offers, limited time only!",
        empty: "No deals right now",
        endsIn: "Deal ends in",
        days: "Days",
        hours: "Hours",
        minutes: "Minutes",
        seconds: "Seconds",
        viewAll: "View all deals",
        shopNow: "Shop now",
        flash: "Discounts & limited offers",
        seeMore: "See more",
        search: "Search",
        cart: "Cart",
        retry: "Retry",
        added: "Added to cart",
        generic: "Something went wrong. Try again.",
        notFound: "Product not found.",
        add: "Add to Cart",
        outOfStock: "Out of stock",
        badgeNew: "New",
        back: "Back",
        confirm: "Confirm",
        quantity: "Quantity",
        signIn: "Sign in"
      )
    case "ar":
      return LaniDealsCopy(
        title: "العروض",
        subtitle: "عروض لا تُقاوم، لفترة محدودة!",
        empty: "لا توجد عروض متوفرة حالياً",
        endsIn: "ينتهي العرض خلال",
        days: "أيام",
        hours: "ساعات",
        minutes: "دقائق",
        seconds: "ثوانٍ",
        viewAll: "عرض كل العروض",
        shopNow: "تسوق الآن",
        flash: "خصومات وعروض محدودة",
        seeMore: "عرض المزيد",
        search: "بحث",
        cart: "السلة",
        retry: "إعادة المحاولة",
        added: "تمت الإضافة إلى السلة",
        generic: "حدث خطأ غير متوقع. يرجى المحاولة مجدداً.",
        notFound: "المنتج غير موجود.",
        add: "أضف إلى السلة",
        outOfStock: "غير متوفر",
        badgeNew: "جديد",
        back: "رجوع",
        confirm: "تأكيد",
        quantity: "الكمية",
        signIn: "تسجيل الدخول"
      )
    case "bad":
      return LaniDealsCopy(
        title: "داشکاندن",
        subtitle: "ئۆفەرە بەنرخێن، بو ماوەیەکی سنووردار!",
        empty: "ژ نوکەدا ھیچ داشکاندندنێک بەردەست نینە",
        endsIn: "ئۆفەرێ کۆتایی دێت ژ",
        days: "ڕۆژ",
        hours: "کاتژمێر",
        minutes: "خولەک",
        seconds: "چرکە",
        viewAll: "ھەمی داشکاندندن",
        shopNow: "نوکە کڕین بکە",
        flash: "داشکاندن و ئۆفەرێن کاتی",
        seeMore: "بینینی زیاتر",
        search: "گەڕیان",
        cart: "سەبەت",
        retry: "ژنوو ھەول بدەڤە",
        added: "زێدەکر بو سەبەت",
        generic: "ھەڵەیەک ڕوویدا. ژنوو ھەول بدەڤە.",
        notFound: "بەرھەم نەدۆزرایەوە.",
        add: "زێدەکرن بو سەبەت",
        outOfStock: "بەردەست نینە",
        badgeNew: "نوێ",
        back: "زڤڕین",
        confirm: "پشتڕاستکرن",
        quantity: "بڕ",
        signIn: "چوونە ژوورێ"
      )
    case "hac":
      return LaniDealsCopy(
        title: "داشکاندنەکان",
        subtitle: "ئۆفەرە بەنرخەکان، بۆ ماوەیەکی سنووردار!",
        empty: "لە ئێستادا ھیچ داشکاندنێک بەردەست نییە",
        endsIn: "ئۆفەرەکە کۆتایی دێت لە",
        days: "ڕۆژ",
        hours: "کاتژمێر",
        minutes: "خولەک",
        seconds: "چرکە",
        viewAll: "ھەموو داشکاندنەکان",
        shopNow: "ئێستا کڕین بکە",
        flash: "داشکان و ئۆفەرە کاتییەکان",
        seeMore: "بینینی زیاتر",
        search: "گەڕان",
        cart: "سەبەتە",
        retry: "دووبارە ھەوڵبدەرەوە",
        added: "زیادکرا بۆ سەبەتە",
        generic: "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.",
        notFound: "بەرھەم نەدۆزرایەوە.",
        add: "زیادکردن بۆ سەبەتە",
        outOfStock: "بەردەست نییە",
        badgeNew: "نوێ",
        back: "گەڕانەوە",
        confirm: "پشتڕاستکردنەوە",
        quantity: "بڕ",
        signIn: "چوونەژوورەوە"
      )
    default:
      return LaniDealsCopy(
        title: "داشکاندنەکان",
        subtitle: "ئۆفەرە بەنرخەکان، بۆ ماوەیەکی سنووردار!",
        empty: "لە ئێستادا ھیچ داشکاندنێک بەردەست نییە",
        endsIn: "ئۆفەرەکە کۆتایی دێت لە",
        days: "ڕۆژ",
        hours: "کاتژمێر",
        minutes: "خولەک",
        seconds: "چرکە",
        viewAll: "ھەموو داشکاندنەکان",
        shopNow: "ئێستا کڕین بکە",
        flash: "داشکان و ئۆفەرە کاتییەکان",
        seeMore: "بینینی زیاتر",
        search: "گەڕان",
        cart: "سەبەتەی کڕین",
        retry: "دووبارە ھەوڵبدەرەوە",
        added: "خرایە سەبەتەی کڕین",
        generic: "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.",
        notFound: "بەرھەم نەدۆزرایەوە.",
        add: "بیخە سەبەتەی کڕین",
        outOfStock: "لەبەردەستدا نەماوە",
        badgeNew: "نوێ",
        back: "گەڕانەوە",
        confirm: "پشتڕاستکردنەوە",
        quantity: "بڕ",
        signIn: "چوونەژوورەوە"
      )
    }
  }
}

private enum LaniDealsLang {
  static var code: String {
    let stored = UserDefaults.standard.string(forKey: "flutter.sysLang")?.lowercased() ?? ""
    switch stored {
    case "en", "kmr", "ar", "ckb", "bad", "hac":
      return stored
    default:
      return "ckb"
    }
  }
}

private enum LaniDealsMoney {
  private static let digits: NumberFormatter = {
    let formatter = NumberFormatter()
    formatter.locale = Locale(identifier: "en_US")
    formatter.numberStyle = .decimal
    formatter.maximumFractionDigits = 0
    return formatter
  }()

  static func format(_ value: Double, tight: Bool, lang: String) -> String {
    let rounded = Int(value.rounded())
    let magnitude = abs(rounded)
    let label = iqdLabel(lang)
    if tight && magnitude >= 100_000 {
      return compact(magnitude, lang: lang, label: label)
    }
    let text = digits.string(from: NSNumber(value: rounded)) ?? "0"
    return "\(text) \(label)"
  }

  private static func iqdLabel(_ lang: String) -> String {
    switch lang {
    case "en", "kmr":
      return "IQD"
    case "ar":
      return "دينار"
    default:
      return "دینار"
    }
  }

  private static func compact(_ magnitude: Int, lang: String, label: String) -> String {
    if magnitude >= 1_000_000 {
      return scaled(trim(Double(magnitude) / 1_000_000, 2), million: true, lang: lang, label: label)
    }
    return scaled(trim(Double(magnitude) / 1_000, 1), million: false, lang: lang, label: label)
  }

  private static func scaled(_ text: String, million: Bool, lang: String, label: String) -> String {
    switch lang {
    case "ar":
      return "\u{2066}\(text)\u{2069} \(million ? "مليون" : "الف") دينار"
    case "kmr":
      return "\u{2066}\(text)\u{2069} \(million ? "milyon" : "hezar") dînar"
    case "en":
      return "\(text)\(million ? "M" : "K") \(label)"
    default:
      return "\u{2066}\(text)\u{2069} \(million ? "ملیۆن" : "ھەزار") دینار"
    }
  }

  private static func trim(_ value: Double, _ places: Int) -> String {
    let text = String(format: "%.\(places)f", locale: Locale(identifier: "en_US_POSIX"), value)
    var out = text
    while out.contains(".") && (out.hasSuffix("0") || out.hasSuffix(".")) {
      out.removeLast()
    }
    return out
  }
}

private func laniDealClock(at now: Date) -> (days: Int, hours: Int, minutes: Int, seconds: Int) {
  let calendar = Calendar.current
  let start = calendar.startOfDay(for: now)
  let end = calendar.date(byAdding: .day, value: 1, to: start) ?? now.addingTimeInterval(86_400)
  let seconds = max(0, Int(end.timeIntervalSince(now)))
  return (
    min(99, seconds / 86_400),
    (seconds / 3_600) % 24,
    (seconds / 60) % 60,
    seconds % 60
  )
}

private func laniTwo(_ value: Int) -> String {
  String(format: "%02d", min(99, max(0, value)))
}

private enum LaniDealsAPI {
  private static let maxQty = 9999

  static func loadDeals(lang: String) async throws -> [LaniDeal] {
    let body = try await get("api/storefront/deals")
    guard let obj = body as? [String: Any] else { return [] }
    let rows = obj["products"] as? [Any] ?? []
    return rows.compactMap { parseDeal($0, lang: lang) }
  }

  static func loadProduct(_ id: String, lang: String) async throws -> LaniDeal {
    let encoded = pathEncode(id)
    let body = try await get("api/storefront/products/\(encoded)")
    let row: Any
    if let obj = body as? [String: Any], let nested = obj["product"] as? [String: Any] {
      row = nested
    } else {
      row = body
    }
    guard let deal = parseDeal(row, lang: lang) else { throw LaniDealsCallError.failed }
    return deal
  }

  static func cartCount() async -> Int {
    guard LaniSession.signedIn else { return 0 }
    do {
      let body = try await get("api/storefront/cart")
      return itemCount(body, fallback: 0)
    } catch {
      return 0
    }
  }

  static func add(
    product: LaniDeal,
    variantId: String?,
    quantity: Int,
    lang: String
  ) async throws -> Int {
    guard LaniSession.signedIn else { throw LaniDealsCallError.unauthorized }
    let cart = try await get("api/storefront/cart")
    let vid = variantId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let existing = lineQuantity(cart, productId: product.id, variantId: vid)
    let variant = product.variants.first { $0.id == vid }
    let cap: Int
    if !product.tracksInventory {
      cap = maxQty
    } else if let variant {
      cap = variant.availableStock
    } else {
      cap = maxQty
    }
    if cap <= existing || cap <= 0 { throw LaniDealsCallError.stock }
    let next = min(maxQty, min(cap, existing + max(1, quantity)))
    var payload: [String: Any] = ["productId": product.id, "quantity": next]
    if !vid.isEmpty { payload["variantId"] = vid }
    let saved = try await send("PUT", "api/storefront/cart", payload)
    await recordAdd(product: product, lang: lang)
    return itemCount(saved, fallback: existing + (next - existing))
  }

  static func click(_ productId: String) async {
    let id = productId.trimmingCharacters(in: .whitespacesAndNewlines)
    if id.isEmpty { return }
    _ = try? await send("POST", "api/storefront/insights", ["productId": id, "type": "click"])
  }

  private static func recordAdd(product: LaniDeal, lang: String) async {
    var props: [String: Any] = [
      "session_id": sessionId(),
      "product_id": product.id,
      "locale": lang,
      "platform": "ios",
    ]
    if !product.sellerId.isEmpty { props["seller_id"] = product.sellerId }
    let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    if !version.isEmpty { props["app_version"] = version }
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let event: [String: Any] = [
      "name": "add_to_cart",
      "props": props,
      "ts": formatter.string(from: Date()),
    ]
    _ = try? await send("POST", "api/storefront/events", ["events": [event]])
    var telemetry: [String: Any] = [
      "kind": "event",
      "name": "add_to_cart",
      "meta": props,
      "platform": "ios",
    ]
    if !version.isEmpty { telemetry["appVersion"] = version }
    _ = try? await send("POST", "api/storefront/telemetry", telemetry)
  }

  private static func sessionId() -> String {
    let key = "funnel_session_id"
    if let existing = UserDefaults.standard.string(forKey: key), !existing.isEmpty {
      return existing
    }
    let created = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
    UserDefaults.standard.set(created, forKey: key)
    return created
  }

  private static func get(_ path: String) async throws -> Any {
    try await send("GET", path, nil)
  }

  private static func send(_ method: String, _ path: String, _ body: [String: Any]?) async throws -> Any {
    do {
      if method == "GET" {
        return try await LaniAPI.data(path: path)
      }
      return try await LaniAPI.send(path: path, method: method, body: body, auth: LaniSession.signedIn)
    } catch let error as LaniAPIError {
      if case .unauthorized = error { throw LaniDealsCallError.unauthorized }
      throw LaniDealsCallError.failed
    } catch is URLError {
      throw LaniDealsCallError.offline
    } catch let error as LaniDealsCallError {
      throw error
    } catch {
      throw LaniDealsCallError.failed
    }
  }

  private static func lineQuantity(_ body: Any, productId: String, variantId: String) -> Int {
    LaniJSON.cart(from: body).reduce(0) { total, line in
      guard line.productId == productId else { return total }
      if variantId.isEmpty {
        return line.variantId.isEmpty ? total + max(line.quantity, 0) : total
      }
      return line.variantId == variantId ? total + max(line.quantity, 0) : total
    }
  }

  private static func itemCount(_ body: Any, fallback: Int) -> Int {
    guard let obj = body as? [String: Any], obj["items"] != nil else { return fallback }
    return LaniJSON.cart(from: body).reduce(0) { $0 + max($1.quantity, 0) }
  }

  private static func parseDeal(_ row: Any, lang: String) -> LaniDeal? {
    guard let obj = row as? [String: Any] else { return nil }
    let id = text(obj["id"])
    if id.isEmpty { return nil }
    let price = amount(obj["price"]) ?? 0
    let compareRaw = amount(obj["compareAtPrice"]) ?? amount(obj["listPrice"])
    let compare = (compareRaw != nil && compareRaw! > price) ? compareRaw : nil
    let discount: Int
    if let raw = amount(obj["discountPercent"]) {
      discount = Int(raw.rounded())
    } else if let compare, compare > price, price > 0 {
      discount = Int((((compare - price) / compare) * 100).rounded())
    } else {
      discount = 0
    }
    let mode = text(obj["fulfillmentMode"]).uppercased()
    let tracks = mode == "DROPSHIP" ? false : (jsonBool(obj["trackInventory"]) ?? true)
    let available = jsonBool(obj["isAvailable"]) ?? true
    let stockTotal = max(0, Int((amount(obj["stockTotal"]) ?? amount(obj["stock"]) ?? 0).rounded()))
    let inStock: Bool
    if !available {
      inStock = false
    } else if !tracks {
      inStock = jsonBool(obj["inStock"]) ?? true
    } else if let flag = jsonBool(obj["inStock"]) {
      inStock = flag
    } else {
      inStock = stockTotal > 0
    }
    var variants: [LaniDealVariant] = []
    if let raw = obj["variants"] as? [Any] {
      variants = raw.compactMap { parseVariant($0, lang: lang) }
    }
    var image = media(firstText(obj, ["image", "thumbnail", "thumb", "coverImage", "primaryImage", "mainImage"]))
    if image == nil, let raw = obj["variants"] as? [Any] {
      for variant in raw {
        guard let row = variant as? [String: Any] else { continue }
        image = media(text(row["imageUrl"]))
        if image != nil { break }
      }
    }
    return LaniDeal(
      id: id,
      nameEn: text(obj["nameEn"]),
      nameCkb: text(obj["nameCkb"]),
      nameAr: text(obj["nameAr"]),
      imageURL: image,
      price: price,
      compareAt: compare,
      discountPercent: max(0, discount),
      sellerId: text(obj["sellerId"]),
      sponsored: jsonBool(obj["sponsored"]) ?? false,
      isAvailable: available,
      inStock: inStock,
      tracksInventory: tracks,
      variants: variants
    )
  }

  private static func parseVariant(_ row: Any, lang: String) -> LaniDealVariant? {
    guard let obj = row as? [String: Any] else { return nil }
    let id = text(obj["id"])
    if id.isEmpty { return nil }
    let attrs = obj["attributes"] as? [String: Any]
    let parts = [
      attr(obj, attrs, ["Model", "model"]),
      attr(obj, attrs, ["color", "Color"]),
      attr(obj, attrs, ["size", "Size"]),
      text(obj["customText"]),
    ].filter { !$0.isEmpty }
    let titleKeys: [String]
    switch lang {
    case "ar":
      titleKeys = ["titleAr", "titleEn", "titleCkb"]
    case "en", "kmr":
      titleKeys = ["titleEn", "titleCkb", "titleAr"]
    default:
      titleKeys = ["titleCkb", "titleEn", "titleAr"]
    }
    let title = firstText(obj, titleKeys)
    let label: String
    if !parts.isEmpty {
      label = parts.joined(separator: " · ")
    } else if !title.isEmpty {
      label = title
    } else {
      let sku = text(obj["sku"])
      label = sku.isEmpty ? id : sku
    }
    let stock = max(0, Int((amount(obj["stock"]) ?? 0).rounded()))
    let reserved = max(0, Int((amount(obj["stockReserved"]) ?? 0).rounded()))
    let availableStock = min(stock, max(0, stock - reserved))
    return LaniDealVariant(
      id: id,
      label: label,
      availableStock: availableStock,
      isAvailable: jsonBool(obj["isAvailable"]) ?? true
    )
  }

  private static func attr(_ obj: [String: Any], _ attrs: [String: Any]?, _ keys: [String]) -> String {
    for key in keys {
      let top = text(obj[key])
      if !top.isEmpty { return top }
      let nested = text(attrs?[key])
      if !nested.isEmpty { return nested }
    }
    return ""
  }

  private static func pathEncode(_ id: String) -> String {
    var allowed = CharacterSet.urlPathAllowed
    allowed.remove(charactersIn: "/")
    return id.trimmingCharacters(in: .whitespacesAndNewlines).addingPercentEncoding(withAllowedCharacters: allowed) ?? id
  }

  private static func text(_ value: Any?) -> String {
    switch value {
    case let string as String:
      let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
      return trimmed == "null" ? "" : trimmed
    case let number as NSNumber:
      if CFGetTypeID(number) == CFBooleanGetTypeID() { return "" }
      return number.stringValue
    default:
      return ""
    }
  }

  private static func firstText(_ obj: [String: Any], _ keys: [String]) -> String {
    for key in keys {
      let value = text(obj[key])
      if !value.isEmpty { return value }
    }
    return ""
  }

  private static func amount(_ value: Any?) -> Double? {
    switch value {
    case nil, is NSNull:
      return nil
    case let number as NSNumber:
      if CFGetTypeID(number) == CFBooleanGetTypeID() { return nil }
      return number.doubleValue
    case let string as String:
      return Double(string)
    default:
      return nil
    }
  }

  private static func jsonBool(_ value: Any?) -> Bool? {
    switch value {
    case nil, is NSNull:
      return nil
    case let flag as Bool:
      return flag
    case let number as NSNumber:
      if CFGetTypeID(number) == CFBooleanGetTypeID() { return number.boolValue }
      return nil
    default:
      return nil
    }
  }

  private static func media(_ raw: String) -> URL? {
    if raw.isEmpty { return nil }
    if let absolute = URL(string: raw), absolute.scheme != nil { return absolute }
    let path = raw.hasPrefix("/") ? raw : "/\(raw)"
    return URL(string: path, relativeTo: LaniAPI.base)?.absoluteURL
  }
}

struct LaniDealsScreen: View {
  var onProduct: (String) -> Void = { _ in }
  var onBack: () -> Void = {}
  var onSearch: (() -> Void)? = nil
  var onCart: (() -> Void)? = nil
  var onShop: (() -> Void)? = nil

  @State private var phase: LaniDealsPhase = .loading
  @State private var deals: [LaniDeal] = []
  @State private var failure = ""
  @State private var notice: String?
  @State private var cartCount = 0
  @State private var busy: Set<String> = []
  @State private var draft: LaniDeal?
  @State private var draftVariant = ""
  @State private var draftQty = 1
  @Environment(\.layoutDirection) private var direction

  private var lang: String { LaniDealsLang.code }
  private var copy: LaniDealsCopy { LaniDealsCopy.forLanguage(lang) }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        header
        switch phase {
        case .loading:
          skeleton
        case .failed:
          status(failure) {
            Task { await reload(initial: true) }
          }
        case .empty:
          VStack(spacing: 16) {
            Text(copy.empty)
              .font(.system(size: 16, weight: .medium))
              .multilineTextAlignment(.center)
              .foregroundStyle(Color.primary)
            fillButton(copy.shopNow, enabled: true) { shopTapped() }
          }
          .frame(maxWidth: .infinity)
          .padding(.top, 32)
        case .ready:
          TimelineView(.periodic(from: .now, by: 1)) { context in
            countdown(laniDealClock(at: context.date))
          }
          LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: columns),
            spacing: 12
          ) {
            ForEach(deals) { deal in
              card(deal)
            }
          }
          viewAll
        }
      }
      .padding(16)
      .padding(.bottom, 12)
    }
    .background(LaniChrome.canvas)
    .refreshable { await reload(initial: false) }
    .task { await reload(initial: true) }
    .toolbar(.hidden, for: .navigationBar)
    .sheet(isPresented: Binding(get: { draft != nil }, set: { if !$0 { draft = nil } })) {
      if let product = draft {
        LaniDealVariantSheet(
          product: product,
          copy: copy,
          lang: lang,
          variantId: draftVariant,
          quantity: draftQty,
          busy: busy.contains(product.id),
          onVariant: { draftVariant = $0; draftQty = 1 },
          onQuantity: { draftQty = $0 },
          onConfirm: { Task { await confirmDraft() } }
        )
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
      }
    }
    .overlay(alignment: .bottom) {
      if let notice {
        Text(notice)
          .font(.system(size: 14, weight: .semibold))
          .foregroundStyle(Color.primary)
          .multilineTextAlignment(.center)
          .padding(.horizontal, 16)
          .padding(.vertical, 12)
          .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
          .shadow(color: Color.black.opacity(0.06), radius: 8, y: 2)
          .padding(16)
      }
    }
    .task(id: notice) {
      guard notice != nil else { return }
      try? await Task.sleep(nanoseconds: 2_200_000_000)
      notice = nil
    }
  }

  private var columns: Int {
    2
  }

  private var header: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .center, spacing: 8) {
        Button(action: onBack) {
          Image(systemName: direction == .rightToLeft ? "chevron.right" : "chevron.left")
            .font(.system(size: 18, weight: .bold))
            .foregroundStyle(LaniChrome.ocean)
        }
        .buttonStyle(LaniSpringButtonStyle())
        VStack(alignment: .leading, spacing: 2) {
          Text(copy.title)
            .font(.system(size: 22, weight: .bold))
          Text(copy.subtitle)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.secondary)
            .lineLimit(2)
        }
        Spacer(minLength: 0)
      }
      HStack(spacing: 14) {
        Button(copy.retry) { Task { await reload(initial: false) } }
          .buttonStyle(LaniSpringButtonStyle())
          .font(.system(size: 14, weight: .semibold))
          .foregroundStyle(LaniChrome.ocean)
        Button(copy.search, action: searchTapped)
          .buttonStyle(LaniSpringButtonStyle())
          .font(.system(size: 14, weight: .semibold))
          .foregroundStyle(LaniChrome.ocean)
        Button(action: cartTapped) {
          HStack(spacing: 6) {
            Text(copy.cart)
            if cartCount > 0 {
              Text("\(cartCount)")
                .font(.system(size: 14, weight: .bold).monospacedDigit())
            }
          }
        }
        .buttonStyle(LaniSpringButtonStyle())
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(LaniChrome.ocean)
        Spacer(minLength: 0)
      }
    }
  }

  private var skeleton: some View {
    VStack(spacing: 12) {
      RoundedRectangle(cornerRadius: 20, style: .continuous)
        .fill(Color.white)
        .frame(height: 112)
      HStack(spacing: 12) {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .fill(Color.white)
          .frame(height: 220)
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .fill(Color.white)
          .frame(height: 220)
      }
    }
  }

  private func status(_ message: String, retry: @escaping () -> Void) -> some View {
    VStack(spacing: 16) {
      Text(message)
        .font(.system(size: 16, weight: .medium))
        .multilineTextAlignment(.center)
      fillButton(copy.retry, enabled: true, action: retry)
    }
    .frame(maxWidth: .infinity)
    .padding(.top, 32)
  }

  private func countdown(_ clock: (days: Int, hours: Int, minutes: Int, seconds: Int)) -> some View {
    ZStack(alignment: .trailing) {
      Text("%")
        .font(.system(size: 72, weight: .black))
        .foregroundStyle(Color.white.opacity(0.12))
      VStack(alignment: .leading, spacing: 12) {
        Text(copy.endsIn)
          .font(.system(size: 14, weight: .semibold))
          .foregroundStyle(Color.white)
        HStack(spacing: 8) {
          clockCell(laniTwo(clock.days), copy.days)
          clockCell(laniTwo(clock.hours), copy.hours)
          clockCell(laniTwo(clock.minutes), copy.minutes)
          clockCell(laniTwo(clock.seconds), copy.seconds)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(18)
    .frame(maxWidth: .infinity)
    .background(LaniChrome.ocean, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
  }

  private func clockCell(_ value: String, _ label: String) -> some View {
    VStack(spacing: 2) {
      Text(value)
        .font(.system(size: 20, weight: .heavy).monospacedDigit())
        .foregroundStyle(Color.white)
      Text(label)
        .font(.system(size: 10, weight: .medium))
        .foregroundStyle(Color.white.opacity(0.85))
        .lineLimit(1)
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 10)
    .background(Color(red: 29 / 255, green: 78 / 255, blue: 216 / 255), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
  }

  private func card(_ deal: LaniDeal) -> some View {
    let enabled = deal.canSell() && !busy.contains(deal.id)
    return VStack(alignment: .leading, spacing: 8) {
      ZStack(alignment: .topLeading) {
        photo(deal.imageURL, deal.title(lang: lang))
          .frame(height: 120)
          .frame(maxWidth: .infinity)
          .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        if deal.discountPercent > 0 {
          badge("\u{200E}-\(deal.discountPercent)%")
            .padding(8)
        } else if deal.sponsored {
          badge(copy.badgeNew)
            .padding(8)
        }
        if !deal.canSell() {
          VStack {
            Spacer()
            HStack {
              badge(copy.outOfStock, color: Color.black.opacity(0.72))
              Spacer()
            }
          }
          .padding(8)
        }
      }
      .contentShape(Rectangle())
      .onTapGesture { open(deal.id) }
      Text(deal.title(lang: lang).isEmpty ? deal.id : deal.title(lang: lang))
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(Color.primary)
        .lineLimit(2)
        .frame(height: 36, alignment: .topLeading)
        .onTapGesture { open(deal.id) }
      if let compare = deal.compareAt, deal.discountPercent > 0 {
        Text(LaniDealsMoney.format(compare, tight: true, lang: lang))
          .font(.system(size: 11, weight: .semibold).monospacedDigit())
          .foregroundStyle(.secondary)
          .strikethrough(true, color: Color.primary.opacity(0.45))
          .lineLimit(1)
      }
      HStack(spacing: 8) {
        Text(LaniDealsMoney.format(deal.price, tight: true, lang: lang))
          .font(.system(size: 14, weight: .heavy).monospacedDigit())
          .foregroundStyle(LaniChrome.ocean)
          .lineLimit(1)
          .minimumScaleFactor(0.7)
        Spacer(minLength: 0)
        Button { add(deal) } label: {
          Text("+")
            .font(.system(size: 20, weight: .bold))
            .foregroundStyle(Color.white)
            .frame(width: 38, height: 38)
            .background(LaniChrome.ocean.opacity(enabled ? 1 : 0.4), in: Circle())
        }
        .buttonStyle(LaniSpringButtonStyle())
        .disabled(!enabled)
      }
    }
    .padding(10)
    .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    .shadow(color: Color.black.opacity(0.06), radius: 8, y: 2)
  }

  private var viewAll: some View {
    Button(action: shopTapped) {
      HStack(spacing: 10) {
        Text("%")
          .font(.system(size: 16, weight: .bold))
          .foregroundStyle(LaniChrome.ocean)
          .frame(width: 36, height: 36)
          .background(LaniChrome.ocean.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        Text(copy.viewAll)
          .font(.system(size: 15, weight: .bold))
          .foregroundStyle(Color.primary)
        Spacer(minLength: 0)
        Image(systemName: direction == .rightToLeft ? "chevron.left" : "chevron.right")
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(.secondary)
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 14)
      .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
      .shadow(color: Color.black.opacity(0.06), radius: 8, y: 2)
    }
    .buttonStyle(LaniSpringButtonStyle())
  }

  private func badge(_ text: String, color: Color = LaniChrome.ocean) -> some View {
    Text(text)
      .font(.system(size: 11, weight: .bold).monospacedDigit())
      .foregroundStyle(Color.white)
      .lineLimit(1)
      .padding(.horizontal, 8)
      .padding(.vertical, 4)
      .background(color, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
  }

  private func fillButton(_ title: String, enabled: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title)
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(Color.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(LaniChrome.ocean.opacity(enabled ? 1 : 0.4), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
    .buttonStyle(LaniSpringButtonStyle())
    .disabled(!enabled)
  }

  @ViewBuilder
  private func photo(_ url: URL?, _ letter: String) -> some View {
    ZStack {
      LaniChrome.ocean.opacity(0.12)
      if let url {
        AsyncImage(url: url) { phase in
          if case .success(let image) = phase {
            image.resizable().scaledToFill()
          } else {
            Text(String(letter.prefix(1)))
              .font(.system(size: 22, weight: .bold))
              .foregroundStyle(LaniChrome.ocean)
          }
        }
      } else {
        Text(String(letter.prefix(1)))
          .font(.system(size: 22, weight: .bold))
          .foregroundStyle(LaniChrome.ocean)
      }
    }
    .clipped()
  }

  private func searchTapped() { (onSearch ?? onBack)() }
  private func cartTapped() { (onCart ?? onBack)() }
  private func shopTapped() {
    UIImpactFeedbackGenerator(style: .light).impactOccurred()
    (onShop ?? onBack)()
  }

  private func open(_ id: String) {
    let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty { return }
    Task { await LaniDealsAPI.click(trimmed) }
    onProduct(trimmed)
  }

  private func add(_ deal: LaniDeal) {
    guard deal.canSell() else {
      notice = copy.outOfStock
      return
    }
    guard !busy.contains(deal.id) else { return }
    busy.insert(deal.id)
    Task {
      defer { busy.remove(deal.id) }
      do {
        let full = try await LaniDealsAPI.loadProduct(deal.id, lang: lang)
        guard full.canSell() else {
          notice = copy.outOfStock
          return
        }
        if full.variants.count > 1 {
          let selected = full.variants.first { $0.sellable(tracksInventory: full.tracksInventory) } ?? full.variants[0]
          draft = full
          draftVariant = selected.id
          draftQty = 1
          return
        }
        if let only = full.variants.first, !only.sellable(tracksInventory: full.tracksInventory) {
          notice = copy.outOfStock
          return
        }
        try await commit(full, variantId: full.variants.first?.id, quantity: 1)
      } catch {
        notice = copy.message(error)
      }
    }
  }

  private func confirmDraft() async {
    guard let product = draft else { return }
    guard !busy.contains(product.id) else { return }
    busy.insert(product.id)
    defer { busy.remove(product.id) }
    do {
      try await commit(product, variantId: draftVariant, quantity: draftQty)
      draft = nil
    } catch {
      notice = copy.message(error)
    }
  }

  private func commit(_ product: LaniDeal, variantId: String?, quantity: Int) async throws {
    let count = try await LaniDealsAPI.add(product: product, variantId: variantId, quantity: quantity, lang: lang)
    cartCount = count
    notice = copy.added
    UIImpactFeedbackGenerator(style: .light).impactOccurred()
  }

  private func reload(initial: Bool) async {
    if initial { phase = .loading }
    do {
      let rows = try await LaniDealsAPI.loadDeals(lang: lang)
      deals = rows
      phase = rows.isEmpty ? .empty : .ready
      cartCount = await LaniDealsAPI.cartCount()
    } catch {
      failure = copy.message(error)
      if deals.isEmpty {
        phase = .failed
      } else {
        notice = failure
      }
    }
  }
}

struct LaniDealsRail: View {
  var onOpenDeals: () -> Void = {}
  var onProduct: (String) -> Void = { _ in }

  @State private var phase: LaniRailPhase = .loading
  @State private var deals: [LaniDeal] = []
  @State private var failure = ""

  private var lang: String { LaniDealsLang.code }
  private var copy: LaniDealsCopy { LaniDealsCopy.forLanguage(lang) }

  var body: some View {
    Group {
      switch phase {
      case .hidden:
        EmptyView()
      case .loading:
        HStack(spacing: 10) {
          ForEach(0 ..< 3, id: \.self) { _ in
            RoundedRectangle(cornerRadius: 16, style: .continuous)
              .fill(Color.white)
              .frame(width: 140, height: 164)
          }
        }
        .padding(.horizontal, 16)
        .frame(height: 188, alignment: .center)
      case .failed:
        Button { Task { await reload() } } label: {
          Text(failure)
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(.secondary)
            .lineLimit(2)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: Color.black.opacity(0.06), radius: 6, y: 1)
        }
        .buttonStyle(LaniSpringButtonStyle())
        .padding(.horizontal, 16)
      case .ready:
        VStack(alignment: .leading, spacing: 8) {
          HStack {
            Text(copy.flash)
              .font(.system(size: 16, weight: .bold))
              .lineLimit(1)
            Spacer(minLength: 8)
            Button(copy.seeMore, action: onOpenDeals)
              .font(.system(size: 13, weight: .heavy))
              .foregroundStyle(LaniChrome.ocean)
              .buttonStyle(LaniSpringButtonStyle())
          }
          .padding(.horizontal, 16)
          ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
              ForEach(deals) { deal in
                railCard(deal)
              }
            }
            .padding(.horizontal, 16)
          }
        }
      }
    }
    .task { await reload() }
  }

  private func railCard(_ deal: LaniDeal) -> some View {
    Button {
      let id = deal.id.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !id.isEmpty else { return }
      Task { await LaniDealsAPI.click(id) }
      onProduct(id)
    } label: {
      VStack(alignment: .leading, spacing: 8) {
        photo(deal.imageURL, deal.title(lang: lang))
          .frame(height: 72)
          .frame(maxWidth: .infinity)
          .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        Text(deal.title(lang: lang).isEmpty ? deal.id : deal.title(lang: lang))
          .font(.system(size: 12, weight: .bold))
          .foregroundStyle(Color.primary)
          .lineLimit(2)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        Text(LaniDealsMoney.format(deal.price, tight: true, lang: lang))
          .font(.system(size: 13, weight: .heavy).monospacedDigit())
          .foregroundStyle(LaniChrome.ocean)
          .lineLimit(1)
        if deal.discountPercent > 0 {
          Text("\u{200E}-\(deal.discountPercent)%")
            .font(.system(size: 12, weight: .heavy).monospacedDigit())
            .foregroundStyle(LaniChrome.ocean)
        }
      }
      .padding(12)
      .frame(width: 140, height: 188, alignment: .topLeading)
      .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
      .shadow(color: Color.black.opacity(0.06), radius: 8, y: 2)
    }
    .buttonStyle(LaniSpringButtonStyle())
  }

  @ViewBuilder
  private func photo(_ url: URL?, _ letter: String) -> some View {
    ZStack {
      LaniChrome.ocean.opacity(0.12)
      if let url {
        AsyncImage(url: url) { phase in
          if case .success(let image) = phase {
            image.resizable().scaledToFill()
          } else {
            Text(String(letter.prefix(1)))
              .font(.system(size: 18, weight: .bold))
              .foregroundStyle(LaniChrome.ocean)
          }
        }
      } else {
        Text(letter.isEmpty ? "L" : String(letter.prefix(1)))
          .font(.system(size: 18, weight: .bold))
          .foregroundStyle(LaniChrome.ocean)
      }
    }
    .clipped()
  }

  private func reload() async {
    do {
      let rows = try await LaniDealsAPI.loadDeals(lang: lang)
      let shown = Array(rows.prefix(16))
      deals = shown
      phase = shown.isEmpty ? .hidden : .ready
    } catch LaniDealsCallError.offline {
      phase = .hidden
    } catch {
      failure = copy.message(error)
      phase = .failed
    }
  }
}

private struct LaniDealVariantSheet: View {
  let product: LaniDeal
  let copy: LaniDealsCopy
  let lang: String
  let variantId: String
  let quantity: Int
  let busy: Bool
  let onVariant: (String) -> Void
  let onQuantity: (Int) -> Void
  let onConfirm: () -> Void

  private var selected: LaniDealVariant? {
    product.variants.first { $0.id == variantId }
  }

  private var cap: Int {
    guard let selected else { return 1 }
    if !product.tracksInventory { return 99 }
    return min(99, max(1, selected.availableStock))
  }

  private var canConfirm: Bool {
    guard let selected else { return false }
    return selected.sellable(tracksInventory: product.tracksInventory) && !busy
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text(copy.add)
          .font(.system(size: 18, weight: .bold))
        Text(product.title(lang: lang).isEmpty ? product.id : product.title(lang: lang))
          .font(.system(size: 14, weight: .medium))
          .foregroundStyle(.secondary)
          .lineLimit(2)
        ForEach(product.variants) { variant in
          let on = variant.id == variantId
          let sellable = variant.sellable(tracksInventory: product.tracksInventory)
          Button {
            onVariant(variant.id)
          } label: {
            Text(variant.label)
              .font(.system(size: 15, weight: on ? .bold : .medium))
              .foregroundStyle(sellable ? Color.primary : Color.secondary)
              .frame(maxWidth: .infinity, alignment: .leading)
              .padding(.horizontal, 12)
              .padding(.vertical, 12)
              .background(
                (on ? LaniChrome.ocean.opacity(0.12) : LaniChrome.canvas),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
              )
          }
          .buttonStyle(LaniSpringButtonStyle())
          .disabled(!sellable)
        }
        HStack {
          Text(copy.quantity)
            .font(.system(size: 15, weight: .semibold))
          Spacer()
          Button { onQuantity(max(1, quantity - 1)) } label: {
            Text("−").font(.system(size: 22, weight: .bold)).foregroundStyle(LaniChrome.ocean)
          }
          .buttonStyle(LaniSpringButtonStyle())
          .disabled(quantity <= 1)
          Text("\(quantity)")
            .font(.system(size: 16, weight: .bold).monospacedDigit())
            .frame(minWidth: 24)
          Button { onQuantity(min(cap, quantity + 1)) } label: {
            Text("+").font(.system(size: 22, weight: .bold)).foregroundStyle(LaniChrome.ocean)
          }
          .buttonStyle(LaniSpringButtonStyle())
          .disabled(quantity >= cap)
        }
        Button(action: onConfirm) {
          Text(copy.confirm)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(LaniChrome.ocean.opacity(canConfirm ? 1 : 0.4), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(LaniSpringButtonStyle())
        .disabled(!canConfirm)
      }
      .padding(16)
    }
    .background(Color.white)
  }
}
