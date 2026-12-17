import Foundation

enum LaniApiBase {
  static var root: URL {
    let plist = Bundle.main.object(forInfoDictionaryKey: "LANI_API_BASE") as? String
    let raw = (plist ?? "http://127.0.0.1:3010").trimmingCharacters(in: .whitespacesAndNewlines)
    return URL(string: raw) ?? URL(string: "http://127.0.0.1:3010")!
  }
}
struct LaniFeedProduct: Identifiable, Hashable { let id: String; let title: String; let price: Double; let imageURL: URL? }
struct LaniFeedSupplier: Identifiable, Hashable { let id: String; let name: String; let productCount: Int; let imageURL: URL? }
enum LaniHomeLoad { case loading, ready, failed }
@MainActor
final class LaniHomeModel: ObservableObject {
  @Published var products: [LaniFeedProduct] = []
  @Published var suppliers: [LaniFeedSupplier] = []
  @Published var phase: LaniHomeLoad = .loading
  @Published var query = ""
  @Published var sellerId: String?
  @Published var vertical = "shop"
  private var searchTask: Task<Void, Never>?
  func boot() async { phase = .loading; await reload(showFailure: true) }
  func setQuery(_ text: String) {
    query = text
    searchTask?.cancel()
    searchTask = Task { [weak self] in
      try? await Task.sleep(nanoseconds: 280_000_000)
      if Task.isCancelled { return }
      await self?.reload(showFailure: false)
    }
  }
  func selectSupplier(_ id: String) async { sellerId = sellerId == id ? nil : id; await reload(showFailure: true) }
  func reload(showFailure: Bool) async {
    let base = LaniApiBase.root
    do {
      async let page = LaniStorefrontClient.products(base: base, query: query.trimmingCharacters(in: .whitespacesAndNewlines), sellerId: sellerId)
      async let shops = LaniStorefrontClient.suppliers(base: base)
      products = try await page
      suppliers = try await shops
      phase = .ready
    } catch { if showFailure || products.isEmpty { phase = .failed } }
  }
}
enum LaniStorefrontClient {
  static func products(base: URL, query: String, sellerId: String?) async throws -> [LaniFeedProduct] {
    var items = [URLQueryItem(name: "page", value: "1"), URLQueryItem(name: "pageSize", value: "24")]
    if !query.isEmpty { items.append(URLQueryItem(name: "q", value: query)) }
    if let sellerId, !sellerId.isEmpty { items.append(URLQueryItem(name: "sellerId", value: sellerId)) }
    let json = try await get(base: base, path: "api/storefront/products", query: items)
    return (json["items"] as? [Any] ?? []).compactMap { row -> LaniFeedProduct? in
      guard let obj = row as? [String: Any] else { return nil }
      let id = str(obj["id"]); if id.isEmpty { return nil }
      return LaniFeedProduct(id: id, title: first(obj, ["nameCkb","name","nameAr","nameEn","title"]), price: num(obj["price"]), imageURL: media(obj, base))
    }
  }
  static func suppliers(base: URL) async throws -> [LaniFeedSupplier] {
    let json = try await get(base: base, path: "api/storefront/discovery", query: [])
    return (json["suppliers"] as? [Any] ?? []).compactMap { row -> LaniFeedSupplier? in
      guard let obj = row as? [String: Any] else { return nil }
      let id = str(obj["id"]); if id.isEmpty { return nil }
      let name = first(obj, ["nameCkb","name","nameAr","nameEn"])
      return LaniFeedSupplier(id: id, name: name.isEmpty ? "Lani" : name, productCount: Int(num(obj["productCount"])), imageURL: media(obj, base))
    }
  }
  private static func get(base: URL, path: String, query: [URLQueryItem]) async throws -> [String: Any] {
    guard var parts = URLComponents(url: base, resolvingAgainstBaseURL: false) else { throw URLError(.badURL) }
    parts.path = "/" + path.split(separator: "/").map(String.init).joined(separator: "/")
    if !query.isEmpty { parts.queryItems = query }
    guard let url = parts.url else { throw URLError(.badURL) }
    var request = URLRequest(url: url)
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    let (data, response) = try await URLSession.shared.data(for: request)
    guard (200...299).contains((response as? HTTPURLResponse)?.statusCode ?? 0) else { throw URLError(.badServerResponse) }
    return (try JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
  }
  private static func str(_ v: Any?) -> String { (v as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ((v as? NSNumber)?.stringValue ?? "") }
  private static func num(_ v: Any?) -> Double { (v as? NSNumber)?.doubleValue ?? Double(v as? String ?? "") ?? 0 }
  private static func first(_ obj: [String: Any], _ keys: [String]) -> String { for k in keys { let s = str(obj[k]); if !s.isEmpty { return s } }; return "" }
  private static func media(_ obj: [String: Any], _ base: URL) -> URL? {
    let raw = first(obj, ["image","logo","thumbnail","coverImage"]); if raw.isEmpty { return nil }
    if let abs = URL(string: raw), abs.scheme != nil { return abs }
    return URL(string: raw, relativeTo: base)?.absoluteURL
  }
}
