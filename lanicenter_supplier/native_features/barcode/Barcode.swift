import Foundation

/// Seller barcode lookup. A scan does not call a barcode route.
/// It trims the code and searches the catalog the way
/// `listProductsPage` does after `_scanToSearch`:
/// `GET /api/products?lite=1&page=1&pageSize=20&search=<code>&sort=name:asc`
enum Barcode {
  static let productsPath = "/api/products"
  static let productionOrigin = "https://api.lanicenter.com"
  static let appVersion = "1.0.47+52"

  struct Failure: Error, Equatable {
    var key: String
    var status: Int?
  }

  struct Product: Equatable {
    var id: String
    var sku: String
    var barcode: String
    var nameEn: String
    var nameCkb: String
    var nameAr: String
    var brand: String
    var image: String
    var retailPrice: Double
    var wholesalePrice: Double
    var stock: Int
    var isAvailable: Bool
    var variantSkus: [String]
  }

  struct Page: Equatable {
    var items: [Product]
    var total: Int
    var page: Int
    var pageSize: Int
    var totalPages: Int
  }

  /// Empty or whitespace-only codes return an empty page and do not call the API.
  static func lookup(
    code: String,
    token: String,
    lang: String = "ckb",
    baseURL: String = productionOrigin,
    page: Int = 1,
    pageSize: Int = 20,
    availability: String = "ALL",
    sort: String = "name:asc",
    lite: Bool = true,
    deviceId: String = "",
    hardwareId: String = ""
  ) async throws -> Page {
    let search = code.trimmingCharacters(in: .whitespacesAndNewlines)
    if search.isEmpty {
      return Page(items: [], total: 0, page: 1, pageSize: pageSize, totalPages: 1)
    }
    let origin = try originString(baseURL)
    let language = lang.trimmingCharacters(in: .whitespacesAndNewlines)
    let query = queryItems(
      lite: lite,
      page: page,
      pageSize: pageSize,
      search: search,
      availability: availability,
      sort: sort
    )
    var attempt = 0
    while true {
      let outcome = await request(
        origin: origin,
        query: query,
        token: token.trimmingCharacters(in: .whitespacesAndNewlines),
        lang: language.isEmpty ? "ckb" : language,
        deviceId: deviceId.trimmingCharacters(in: .whitespacesAndNewlines),
        hardwareId: hardwareId.trimmingCharacters(in: .whitespacesAndNewlines)
      )
      if let page = outcome.page { return page }
      let cap = outcome.status == 429 ? 2 : 3
      if outcome.transient && attempt < cap {
        let wait = retryWaitMs(outcome: outcome, attempt: attempt)
        try await Task.sleep(nanoseconds: UInt64(wait) * 1_000_000)
        attempt += 1
        continue
      }
      throw Failure(key: outcome.key ?? "err_generic", status: outcome.status)
    }
  }

  private struct Outcome {
    var page: Page?
    var status: Int?
    var key: String?
    var transient: Bool
    var retryAfter: String?
  }

  private static func request(
    origin: String,
    query: [(String, String)],
    token: String,
    lang: String,
    deviceId: String,
    hardwareId: String
  ) async -> Outcome {
    guard var parts = URLComponents(string: origin + productsPath) else {
      return Outcome(page: nil, status: nil, key: "err_generic", transient: false, retryAfter: nil)
    }
    parts.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) }
    guard let url = parts.url else {
      return Outcome(page: nil, status: nil, key: "err_generic", transient: false, retryAfter: nil)
    }
    var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
    request.httpMethod = "GET"
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue(lang, forHTTPHeaderField: "Accept-Language")
    request.setValue("lanicenter-supplier-flutter", forHTTPHeaderField: "X-Client")
    request.setValue("LaniSupplier/\(appVersion) (ios)", forHTTPHeaderField: "User-Agent")
    if !token.isEmpty {
      request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    }
    if !deviceId.isEmpty {
      request.setValue(deviceId, forHTTPHeaderField: "X-Device-Id")
    }
    if !hardwareId.isEmpty {
      request.setValue(hardwareId, forHTTPHeaderField: "X-Hardware-Id")
    }
    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await session.data(for: request)
    } catch let error as URLError {
      let timeout = error.code == .timedOut
      return Outcome(
        page: nil,
        status: nil,
        key: timeout ? "err_timeout" : "err_network",
        transient: true,
        retryAfter: nil
      )
    } catch {
      return Outcome(page: nil, status: nil, key: "err_network", transient: true, retryAfter: nil)
    }
    guard let http = response as? HTTPURLResponse else {
      return Outcome(page: nil, status: nil, key: "err_network", transient: true, retryAfter: nil)
    }
    let status = http.statusCode
    let retryAfter = http.value(forHTTPHeaderField: "Retry-After")
    if (200..<300).contains(status) {
      guard let json = try? JSONSerialization.jsonObject(with: data) else {
        return Outcome(page: nil, status: status, key: "err_generic", transient: false, retryAfter: nil)
      }
      return Outcome(page: parsePage(json), status: status, key: nil, transient: false, retryAfter: nil)
    }
    let bodyKey = errorKey(data)
    let key = failureKey(status: status, errorKey: bodyKey)
    let transient = status == 408 || status == 429 || status >= 500
    return Outcome(page: nil, status: status, key: key, transient: transient, retryAfter: retryAfter)
  }

  private static func retryWaitMs(outcome: Outcome, attempt: Int) -> Int {
    if outcome.status == 429 {
      if let raw = outcome.retryAfter, let seconds = Int(raw), seconds > 0 {
        return min(max(seconds * 1000, 800), 8000)
      }
      return 1200 * (attempt + 1)
    }
    return 450 * (attempt + 1)
  }

  private static func failureKey(status: Int, errorKey: String?) -> String {
    if let errorKey, !errorKey.isEmpty { return errorKey }
    if status == 401 { return "err_unauthorized" }
    if status == 403 { return "err_forbidden" }
    if status == 404 { return "err_not_found" }
    if [502, 503, 504, 520, 522, 523, 530].contains(status) { return "err_network" }
    return "err_generic"
  }

  private static func errorKey(_ data: Data) -> String? {
    guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      return nil
    }
    let key = text(json["errorKey"]).trimmingCharacters(in: .whitespacesAndNewlines)
    return key.isEmpty ? nil : key
  }

  private static func originString(_ raw: String) throws -> String {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
      .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    guard let url = URL(string: trimmed),
      let scheme = url.scheme?.lowercased(),
      scheme == "https" || scheme == "http",
      let host = url.host,
      !host.isEmpty
    else {
      throw Failure(key: "err_generic", status: nil)
    }
    var origin = "\(scheme)://\(host)"
    if let port = url.port { origin += ":\(port)" }
    return origin
  }

  private static func queryItems(
    lite: Bool,
    page: Int,
    pageSize: Int,
    search: String,
    availability: String,
    sort: String
  ) -> [(String, String)] {
    var items: [(String, String)] = []
    if lite { items.append(("lite", "1")) }
    items.append(("page", String(page)))
    items.append(("pageSize", String(pageSize)))
    if !search.isEmpty { items.append(("search", search)) }
    let stock = availability.trimmingCharacters(in: .whitespacesAndNewlines)
    if !stock.isEmpty && stock != "ALL" { items.append(("availability", stock)) }
    let order = sort.trimmingCharacters(in: .whitespacesAndNewlines)
    if !order.isEmpty { items.append(("sort", order)) }
    return items
  }

  private static func parsePage(_ json: Any) -> Page {
    if let rows = json as? [Any] {
      let items = rows.compactMap { row -> Product? in
        guard let map = row as? [String: Any] else { return nil }
        return parseProduct(map)
      }
      return Page(items: items, total: items.count, page: 1, pageSize: items.count, totalPages: 1)
    }
    let map = json as? [String: Any] ?? [:]
    let raw = map["items"] as? [Any] ?? []
    let items = raw.compactMap { row -> Product? in
      guard let rowMap = row as? [String: Any] else { return nil }
      return parseProduct(rowMap)
    }
    let total = flexInt(map["total"])
    let page = flexInt(map["page"])
    let pageSize = flexInt(map["pageSize"])
    let reportedPages = flexInt(map["totalPages"])
    let resolvedTotal = total > 0 ? total : items.count
    let resolvedPage = page > 0 ? page : 1
    let resolvedSize = pageSize > 0 ? pageSize : items.count
    let totalPages: Int
    if reportedPages > 0 {
      totalPages = reportedPages
    } else if resolvedSize > 0 {
      let pages = Int((Double(resolvedTotal) / Double(resolvedSize)).rounded(.up))
      totalPages = min(max(pages, 1), 999999)
    } else {
      totalPages = 1
    }
    return Page(
      items: items,
      total: resolvedTotal,
      page: resolvedPage,
      pageSize: resolvedSize,
      totalPages: totalPages
    )
  }

  private static func parseProduct(_ json: [String: Any]) -> Product {
    let sku = text(json["sku"]).trimmingCharacters(in: .whitespacesAndNewlines)
    let idRaw = text(json["id"]).trimmingCharacters(in: .whitespacesAndNewlines)
    let publicId = sku.isEmpty ? idRaw : sku
    let tiers = priceTiers(json)
    let retail = tiers.first ?? flexDouble(present(json, "retailPriceUsd", "retailPrice"))
    let wholesale = tiers.count > 1
      ? tiers[1]
      : flexDouble(present(json, "wholesalePriceUsd", "wholesalePrice"))
    let variants = json["variants"] as? [Any] ?? []
    var variantSkus: [String] = []
    var variantStock = 0
    var sawVariant = false
    for item in variants {
      guard let row = item as? [String: Any] else { continue }
      sawVariant = true
      variantSkus.append(text(row["sku"]))
      let qty = flexInt(row["stock"])
      variantStock += qty < 0 ? 0 : qty
    }
    let stock: Int
    if sawVariant {
      stock = variantStock
    } else {
      let suly = flexInt(present(json, "stockSuly", "stock"))
      let erbil = flexInt(json["stockErbil"])
      let combined = suly + erbil
      stock = combined > 0 ? combined : suly
    }
    return Product(
      id: publicId,
      sku: publicId.isEmpty ? sku : publicId,
      barcode: text(json["barcode"]),
      nameEn: text(json["nameEn"]),
      nameCkb: text(json["nameCkb"]),
      nameAr: text(json["nameAr"]),
      brand: text(json["brand"]),
      image: text(json["image"]),
      retailPrice: retail,
      wholesalePrice: wholesale,
      stock: stock,
      isAvailable: !isFalse(json["isAvailable"]),
      variantSkus: variantSkus
    )
  }

  private static func priceTiers(_ json: [String: Any]) -> [Double] {
    var tiers = parseTiers(json["priceTiers"])
    if !tiers.isEmpty { return tiers.map(\.price) }
    let retail = flexDouble(present(json, "retailPriceUsd", "retailPrice"))
    let wholesale = flexDouble(present(json, "wholesalePriceUsd", "wholesalePrice"))
    let divider = flexDouble(present(json, "dividerPriceUsd", "dividerPrice"))
    if retail > 0 { tiers.append(Tier(moq: 1, price: retail)) }
    if wholesale > 0 {
      let moq = flexInt(json["wholesaleMoq"])
      tiers.append(Tier(moq: moq < 1 ? 1 : moq, price: wholesale))
    }
    if divider > 0 {
      let moq = flexInt(json["dividerMoq"])
      tiers.append(Tier(moq: moq < 1 ? 1 : moq, price: divider))
    }
    return tiers.map(\.price)
  }

  private struct Tier {
    var moq: Int
    var price: Double
  }

  private static func parseTiers(_ raw: Any?) -> [Tier] {
    guard let rows = raw as? [Any] else { return [] }
    var out: [Tier] = []
    var seen = Set<Int>()
    for item in rows {
      guard let row = item as? [String: Any] else { continue }
      let moqRaw = flexInt(present(row, "moq", "minQty", "qty"))
      let moq = moqRaw < 1 ? 1 : moqRaw
      let price = flexDouble(present(row, "price", "unitPrice"))
      if price <= 0 || seen.contains(moq) { continue }
      seen.insert(moq)
      out.append(Tier(moq: moq, price: price))
      if out.count >= 5 { break }
    }
    return out.sorted { $0.moq < $1.moq }
  }

  private static func present(_ json: [String: Any], _ keys: String...) -> Any? {
    for key in keys {
      if let value = json[key], !(value is NSNull) { return value }
    }
    return nil
  }

  private static func text(_ value: Any?) -> String {
    if value == nil || value is NSNull { return "" }
    if let string = value as? String { return string }
    if let number = value as? NSNumber {
      if CFGetTypeID(number) == CFBooleanGetTypeID() {
        return number.boolValue ? "true" : "false"
      }
      let double = number.doubleValue
      if double.rounded(.towardZero) == double, abs(double) < 9_223_372_036_854_775_807 {
        return String(Int(double))
      }
      return String(double)
    }
    return ""
  }

  private static func flexDouble(_ value: Any?) -> Double {
    if let number = value as? NSNumber {
      if CFGetTypeID(number) == CFBooleanGetTypeID() { return 0 }
      return number.doubleValue
    }
    if let string = value as? String {
      return Double(string.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
    }
    return 0
  }

  private static func flexInt(_ value: Any?) -> Int {
    if let number = value as? NSNumber {
    if CFGetTypeID(number) == CFBooleanGetTypeID() { return 0 }
    let double = number.doubleValue
    if double.isNaN || double.isInfinite || abs(double) >= 9_223_372_036_854_775_807 { return 0 }
    return Int(double.rounded(.towardZero))
    }
    if let string = value as? String {
      return Int(string.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
    }
    return 0
  }

  private static func isFalse(_ value: Any?) -> Bool {
    guard let number = value as? NSNumber else { return false }
    guard CFGetTypeID(number) == CFBooleanGetTypeID() else { return false }
    return number.boolValue == false
  }

  private static let session: URLSession = {
    let config = URLSessionConfiguration.ephemeral
    config.timeoutIntervalForRequest = 60
    config.timeoutIntervalForResource = 75
    config.requestCachePolicy = .reloadIgnoringLocalCacheData
    config.httpShouldSetCookies = false
    return URLSession(configuration: config)
  }()
}
