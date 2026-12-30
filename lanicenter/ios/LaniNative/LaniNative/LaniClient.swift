import Foundation

enum LaniAPIError: Error {
  case unauthorized
  case notFound
  case failed
}

enum LaniSession {
  private static let key = "lani.buyer.access"
  static var token: String? {
    get {
      let value = UserDefaults.standard.string(forKey: key) ?? ""
      return value.isEmpty ? nil : value
    }
    set {
      if let newValue, !newValue.isEmpty {
        UserDefaults.standard.set(newValue, forKey: key)
      } else {
        UserDefaults.standard.removeObject(forKey: key)
      }
    }
  }
  static var signedIn: Bool { token != nil }
}

enum LaniAPI {
  static let base = URL(string: "http://127.0.0.1:3010")!

  static func data(path: String, query: [URLQueryItem] = []) async throws -> Any {
    try await send(path: path, method: "GET", query: query, body: nil, auth: LaniSession.signedIn)
  }

  static func send(
    path: String,
    method: String,
    query: [URLQueryItem] = [],
    body: [String: Any]?,
    auth: Bool
  ) async throws -> Any {
    guard var parts = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
      throw LaniAPIError.failed
    }
    parts.path = "/" + path.split(separator: "/").map(String.init).joined(separator: "/")
    if !query.isEmpty { parts.queryItems = query }
    guard let url = parts.url else { throw LaniAPIError.failed }
    var request = URLRequest(url: url)
    request.httpMethod = method
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.timeoutInterval = 20
    if auth, let token = LaniSession.token {
      request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    }
    if let body {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = try JSONSerialization.data(withJSONObject: body)
    }
    let (data, response) = try await URLSession.shared.data(for: request)
    let code = (response as? HTTPURLResponse)?.statusCode ?? 0
    if code == 401 || code == 403 { throw LaniAPIError.unauthorized }
    if code == 404 { throw LaniAPIError.notFound }
    guard (200 ... 299).contains(code) else { throw LaniAPIError.failed }
    if data.isEmpty { return [String: Any]() }
    return try JSONSerialization.jsonObject(with: data)
  }
}

struct LaniPriceTier: Hashable {
  let minQty: Int
  let unitPrice: Double
}

struct LaniProduct: Identifiable, Hashable {
  let id: String
  let title: String
  let price: Double
  let wholesalePrice: Double?
  let tiers: [LaniPriceTier]
  let stock: Int
  let imageURL: URL?
  let summary: String
}

struct LaniSupplier: Identifiable, Hashable {
  let id: String
  let name: String
  let productCount: Int
  let imageURL: URL?
}

struct LaniCategory: Identifiable, Hashable {
  let id: String
  let title: String
}

struct LaniCartLine: Identifiable, Hashable {
  let id: String
  let productId: String
  let variantId: String
  let title: String
  let quantity: Int
  let price: Double
}

struct LaniOrder: Identifiable, Hashable {
  let id: String
  let status: String
  let total: Double
  let steps: [String]
}

struct LaniPayLink {
  let orderId: String
  let url: URL?
  let appLink: URL?
}

enum LaniJSON {
  static func products(from body: Any) -> [LaniProduct] {
    let rows = array(body, keys: ["items", "products"])
    return rows.compactMap(parseProduct)
  }

  static func product(from body: Any) -> LaniProduct? {
    if let obj = body as? [String: Any] {
      if let nested = obj["product"] as? [String: Any] { return parseProduct(nested) }
      return parseProduct(obj)
    }
    return nil
  }

  static func suppliers(from body: Any) -> [LaniSupplier] {
    guard let obj = body as? [String: Any] else { return [] }
    let rows = obj["suppliers"] as? [Any] ?? []
    return rows.compactMap { row in
      guard let obj = row as? [String: Any] else { return nil }
      let id = text(obj["id"])
      if id.isEmpty { return nil }
      let name = first(obj, ["nameCkb", "name", "nameAr", "nameEn"])
      return LaniSupplier(
        id: id,
        name: name.isEmpty ? "Lani" : name,
        productCount: Int(number(obj["productCount"])),
        imageURL: media(obj)
      )
    }
  }

  static func categories(from body: Any) -> [LaniCategory] {
    let rows: [Any]
    if let list = body as? [Any] {
      rows = list
    } else if let obj = body as? [String: Any] {
      rows = obj["items"] as? [Any] ?? obj["categories"] as? [Any] ?? []
    } else {
      rows = []
    }
    var out: [LaniCategory] = []
    func walk(_ row: Any) {
      guard let obj = row as? [String: Any] else { return }
      let kids = obj["children"] as? [Any] ?? []
      if !kids.isEmpty {
        kids.forEach(walk)
        return
      }
      let slug = text(obj["slug"]).lowercased()
      let en = text(obj["nameEn"]).lowercased()
      if slug == "general" || en == "general" { return }
      let id = text(obj["id"])
      if id.isEmpty || out.contains(where: { $0.id == id }) { return }
      let title = first(obj, ["nameCkb", "name", "nameAr", "nameEn"])
      if title.isEmpty { return }
      out.append(LaniCategory(id: id, title: title))
    }
    rows.forEach(walk)
    return out
  }

  static func cart(from body: Any) -> [LaniCartLine] {
    let rows = array(body, keys: ["items"])
    return rows.compactMap { row in
      guard let obj = row as? [String: Any] else { return nil }
      let product = obj["product"] as? [String: Any] ?? obj
      let id = text(obj["id"]).isEmpty ? text(product["id"]) : text(obj["id"])
      let productId = text(obj["productId"]).isEmpty ? text(product["id"]) : text(obj["productId"])
      if id.isEmpty || productId.isEmpty { return nil }
      let title = first(product, ["nameCkb", "name", "title", "nameEn"])
      let qty = Int(number(obj["quantity"] ?? obj["qty"]))
      let price = number(obj["price"] ?? obj["lineTotal"] ?? product["price"])
      return LaniCartLine(
        id: id,
        productId: productId,
        variantId: text(obj["variantId"]),
        title: title,
        quantity: max(qty, 0),
        price: price
      )
    }
  }

  static func profileName(from body: Any) -> String? {
    guard let obj = body as? [String: Any] else { return nil }
    let user = obj["user"] as? [String: Any] ?? obj["buyer"] as? [String: Any] ?? obj
    let name = first(user, ["name", "fullName", "displayName"])
    return name.isEmpty ? nil : name
  }

  static func iqd(_ value: Double) -> String {
    let formatter = NumberFormatter()
    formatter.numberStyle = .decimal
    formatter.maximumFractionDigits = 0
    let digits = formatter.string(from: NSNumber(value: value)) ?? "0"
    return "\(digits) دینار"
  }

  private static func parseProduct(_ row: Any) -> LaniProduct? {
    guard let obj = row as? [String: Any] else { return nil }
    let id = text(obj["id"])
    if id.isEmpty { return nil }
    var tiers: [LaniPriceTier] = []
    if let raw = obj["priceTiers"] as? [Any] {
      for row in raw {
        guard let tier = row as? [String: Any] else { continue }
        let qty = Int(number(tier["minQty"] ?? tier["moq"]))
        let unit = number(tier["unitPrice"] ?? tier["price"])
        if unit > 0 { tiers.append(LaniPriceTier(minQty: max(qty, 1), unitPrice: unit)) }
      }
    }
    let wholesale = number(obj["wholesalePrice"])
    let stock = Int(number(obj["stockTotal"] ?? obj["stock"]))
    return LaniProduct(
      id: id,
      title: first(obj, ["nameCkb", "name", "nameAr", "nameEn", "title"]),
      price: number(obj["price"]),
      wholesalePrice: wholesale > 0 ? wholesale : nil,
      tiers: tiers,
      stock: max(stock, 0),
      imageURL: media(obj),
      summary: first(obj, ["summaryCkb", "summary", "summaryAr", "description"])
    )
  }

  private static func array(_ body: Any, keys: [String]) -> [Any] {
    if let list = body as? [Any] { return list }
    guard let obj = body as? [String: Any] else { return [] }
    for key in keys {
      if let list = obj[key] as? [Any] { return list }
    }
    return []
  }

  private static func text(_ value: Any?) -> String {
    switch value {
    case let s as String:
      return s.trimmingCharacters(in: .whitespacesAndNewlines)
    case let n as NSNumber:
      return n.stringValue
    default:
      return ""
    }
  }

  private static func number(_ value: Any?) -> Double {
    switch value {
    case let n as NSNumber:
      return n.doubleValue
    case let s as String:
      return Double(s.filter { $0.isNumber || $0 == "." }) ?? 0
    default:
      return 0
    }
  }

  private static func first(_ obj: [String: Any], _ keys: [String]) -> String {
    for key in keys {
      let value = text(obj[key])
      if !value.isEmpty { return value }
    }
    return ""
  }

  private static func media(_ obj: [String: Any]) -> URL? {
    let raw = first(obj, ["image", "logo", "thumbnail", "coverImage"])
    if raw.isEmpty { return nil }
    if let absolute = URL(string: raw), absolute.scheme != nil { return absolute }
    return URL(string: raw, relativeTo: LaniAPI.base)?.absoluteURL
  }
}
