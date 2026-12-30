import Foundation
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

// Sales chart, top products, and low stock for Lani Supplier.
// GET /api/reports/sales
// GET /api/reports/top-products
// GET /api/products/low-stock

enum SupplierCharts {
  static let host = "https://api.lanicenter.com"
  static let salesPath = "/api/reports/sales"
  static let topProductsPath = "/api/reports/top-products"
  static let lowStockPath = "/api/products/low-stock"
  static let dashboardSalesDays = 14
  static let dashboardTopDays = 30
  static let dashboardTopShown = 5
  static let reportDays = [7, 30, 90]
  static let reportTopShown = 10
  static let lowStockThreshold = 5
  static let lowStockLimit = 8
}

enum SupplierChartCopy {
  static func text(_ key: String, _ lang: String) -> String {
    let code = table[lang] == nil ? "ckb" : lang
    if let value = table[code]?[key] { return value }
    if let value = table["ckb"]?[key] { return value }
    return table["en"]?[key] ?? key
  }

  static func days(_ count: Int, _ lang: String) -> String {
    text("days_n", lang).replacingOccurrences(of: "{n}", with: "\(count)")
  }

  private static let table: [String: [String: String]] = [
    "en": [
      "sales_activity": "Sales activity",
      "sales_activity_hint": "Last 14 days",
      "top_products": "Top products",
      "low_stock": "Low stock",
      "low_stock_empty": "No low-stock products",
      "orders_count": "Orders",
      "empty": "Nothing here yet",
      "retry": "Retry",
      "stock": "Stock",
      "revenue": "Revenue (IQD)",
      "aov": "Avg order",
      "days_n": "{n} days",
      "reports": "Reports",
      "err_generic": "Something went wrong. Try again.",
      "err_network": "Network problem. Please try again.",
      "err_timeout": "The server took too long. Please try again.",
      "err_unauthorized": "Please sign in again.",
    ],
    "ckb": [
      "sales_activity": "چالاکی فرۆشتن",
      "sales_activity_hint": "دوایین 14 ڕۆژ",
      "top_products": "پڕفرۆشترین بەرھەمەکان",
      "low_stock": "کەمی کۆگا",
      "low_stock_empty": "ھیچ بەرھەمێک لە کۆگادا کەم نییە",
      "orders_count": "داواکارییەکان",
      "empty": "ھیچ شتێک نییە",
      "retry": "ھەوڵ بدەرەوە",
      "stock": "کۆگا",
      "revenue": "داھات (دینار)",
      "aov": "ناوەندی داواکاری",
      "days_n": "{n} ڕۆژ",
      "reports": "ڕاپۆرتەکان",
      "err_generic": "ھەڵەیەک ڕوویدا. دووبارە ھەوڵ بدە.",
      "err_network": "کێشەی تۆڕ. دووبارە ھەوڵبدە.",
      "err_timeout": "سێرڤەر زۆر دواکەوت. دووبارە ھەوڵبدە.",
      "err_unauthorized": "تکایە دووبارە بچۆ ژوورەوە.",
    ],
    "bad": [
      "sales_activity": "چالاکی فرۆشتن",
      "sales_activity_hint": "دوایین ١٤ ڕۆژ",
      "top_products": "پڕفرۆشترین بەرھەم",
      "low_stock": "کەمی کۆگا",
      "low_stock_empty": "ھیچ بەرھەمێک ژ کۆگادا کەم نییە",
      "orders_count": "داخوازی",
      "empty": "ھیچ شتێک نییە",
      "retry": "ھەوڵ بدەرەوە",
      "stock": "کۆگا",
      "revenue": "داھات (دینار)",
      "aov": "ناوەندی داخوازی",
      "days_n": "{n} ڕۆژ",
      "reports": "ڕاپۆرتێن",
      "err_generic": "ھەڵەیەک ڕوویدا. ژنوو ھەوڵ بدە.",
      "err_network": "کێشەی تۆڕ. ژنوو ھەول بدە.",
      "err_timeout": "سێرڤەر گەلەک درەنگ کەت. ژنوو ھەول بدە.",
      "err_unauthorized": "ھیڤی دکەم ژنوو بچە ژوورێ.",
    ],
    "ar": [
      "sales_activity": "نشاط المبيعات",
      "sales_activity_hint": "آخر 14 يوماً",
      "top_products": "أفضل المنتجات",
      "low_stock": "مخزون منخفض",
      "low_stock_empty": "لا منتجات منخفضة المخزون",
      "orders_count": "الطلبات",
      "empty": "لا يوجد شيء بعد",
      "retry": "إعادة المحاولة",
      "stock": "المخزون",
      "revenue": "الإيرادات (د.ع)",
      "aov": "متوسط الطلب",
      "days_n": "{n} أيام",
      "reports": "التقارير",
      "err_generic": "حدث خطأ. حاول مرة أخرى.",
      "err_network": "مشكلة في الشبكة. حاول مرة أخرى.",
      "err_timeout": "استغرق الخادم وقتاً طويلاً. حاول مرة أخرى.",
      "err_unauthorized": "يرجى تسجيل الدخول مرة أخرى.",
    ],
  ]
}

enum SupplierIqd {
  static func format(_ amount: Double) -> String {
    let rounded = amount.isFinite ? amount.rounded() : 0
    let bounded = min(max(rounded, -9_007_199_254_740_991), 9_007_199_254_740_991)
    let digits = grouped(Int(bounded))
    return "\u{2066}\(digits) IQD\u{2069}"
  }

  static func compact(_ value: Double) -> String {
    guard value.isFinite else { return "0" }
    let magnitude = abs(value)
    if magnitude >= 1_000_000 {
      let scaled = value / 1_000_000
      let digits = abs(scaled) >= 10 ? fixed(scaled, 0) : fixed(scaled, 1)
      return "\(digits)M"
    }
    if magnitude >= 1_000 {
      let scaled = value / 1_000
      let digits = abs(scaled) >= 10 ? fixed(scaled, 0) : fixed(scaled, 1)
      return "\(digits)K"
    }
    return "\(Int(value.rounded()))"
  }

  private static func fixed(_ value: Double, _ places: Int) -> String {
    String(format: "%.\(places)f", locale: Locale(identifier: "en_US_POSIX"), value)
  }

  private static func grouped(_ value: Int) -> String {
    let formatter = NumberFormatter()
    formatter.locale = Locale(identifier: "en_US")
    formatter.numberStyle = .decimal
    formatter.maximumFractionDigits = 0
    formatter.usesGroupingSeparator = true
    return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
  }
}

struct SupplierChartsError: Error {
  let key: String
}

enum SupplierChartLoad<Value> {
  case loading
  case failed(String)
  case ready(Value)
}

struct SalesPoint: Identifiable {
  let index: Int
  let label: String
  let orders: Int
  let revenueIqd: Double?
  let revenue: Double?
  let ordersPlot: Double?
  let y: Double?

  var id: Int { index }

  func plot(_ strictRevenue: Bool) -> Double {
    if strictRevenue { return revenueIqd ?? 0 }
    if let revenueIqd { return revenueIqd }
    if let revenue { return revenue }
    if let ordersPlot { return ordersPlot }
    if let y { return y }
    return 0
  }
}

struct SalesReport {
  let revenueIqd: Double
  let totalOrders: Int
  let aovIqd: Double
  let series: [SalesPoint]

  func totalIqd(strictRevenue: Bool) -> Double {
    if revenueIqd > 0 { return revenueIqd }
    return series.reduce(0) { $0 + $1.plot(strictRevenue) }
  }

  func orderCount() -> Int {
    if totalOrders > 0 { return totalOrders }
    return series.reduce(0) { $0 + $1.orders }
  }

  func trend(strictRevenue: Bool) -> (percent: Double, up: Bool)? {
    let values = series.map { $0.plot(strictRevenue) }
    guard values.count >= 4 else { return nil }
    let mid = values.count / 2
    let first = values[..<mid].reduce(0, +)
    let second = values[mid...].reduce(0, +)
    if first > 0 {
      let percent = ((second - first) / first) * 100
      return (percent, percent >= 0)
    }
    if second > 0 { return (100, true) }
    return nil
  }
}

struct TopProduct: Identifiable {
  let id: String
  let name: String
  let sku: String
  let qty: Int
  let revenueIqd: Double
}

struct LowStockProduct: Identifiable {
  let id: String
  let nameEn: String
  let nameCkb: String
  let nameAr: String
  let stock: Int

  func name(_ lang: String) -> String {
    let picked: String
    switch lang {
    case "en":
      picked = firstFilled(nameEn, nameCkb, nameAr)
    case "ar":
      picked = firstFilled(nameAr, nameEn, nameCkb)
    default:
      picked = firstFilled(nameCkb, nameEn, nameAr)
    }
    return picked
  }
}

struct SupplierChartsClient: Sendable {
  var token: String
  var lang: String

  func salesReport(from: Date, to: Date, groupBy: String = "day") async throws -> SalesReport {
    let json = try await get(
      SupplierCharts.salesPath,
      query: [
        "from": SupplierChartClock.isoUtc(from),
        "to": SupplierChartClock.isoUtc(to),
        "groupBy": groupBy,
      ]
    )
    guard let root = json as? [String: Any] else {
      throw SupplierChartsError(key: "err_generic")
    }
    let revenue = chartNum(present(root, "revenueIqd"))
    let orders = chartInt(present(root, "totalOrders"))
    let aov = present(root, "aovIqd").map(chartNum) ?? (orders > 0 ? revenue / Double(orders) : 0)
    let raw = (root["series"] as? [Any]) ?? (root["points"] as? [Any]) ?? (root["items"] as? [Any]) ?? []
    var series: [SalesPoint] = []
    for (index, row) in raw.enumerated() {
      guard let map = row as? [String: Any] else { continue }
      let orderRaw = present(map, "orders")
      series.append(
        SalesPoint(
          index: index,
          label: SupplierChartClock.shortDay(labelRaw(map), lang: lang),
          orders: chartInt(orderRaw),
          revenueIqd: present(map, "revenueIqd").map(chartNum),
          revenue: present(map, "revenue").map(chartNum),
          ordersPlot: orderRaw.map(chartNum),
          y: present(map, "y").map(chartNum)
        )
      )
    }
    return SalesReport(revenueIqd: revenue, totalOrders: orders, aovIqd: aov, series: series)
  }

  func topProductsReport(from: Date, to: Date) async throws -> [TopProduct] {
    let json = try await get(
      SupplierCharts.topProductsPath,
      query: [
        "from": SupplierChartClock.isoUtc(from),
        "to": SupplierChartClock.isoUtc(to),
      ]
    )
    return chartRows(json).enumerated().map { index, map in
      let productId = chartString(present(map, "productId"))
      let sku = chartString(present(map, "sku"))
      let name = chartString(present(map, "name"))
      let base = productId.isEmpty ? (sku.isEmpty ? name : sku) : productId
      let revenue = present(map, "revenueIqd").map(chartNum) ?? chartNum(present(map, "revenue"))
      return TopProduct(
        id: "\(base)#\(index)",
        name: name,
        sku: sku,
        qty: chartInt(present(map, "qty")),
        revenueIqd: revenue
      )
    }
  }

  func listLowStock(threshold: Int = 5, limit: Int = 8) async throws -> [LowStockProduct] {
    let json = try await get(
      SupplierCharts.lowStockPath,
      query: [
        "threshold": "\(threshold)",
        "limit": "\(limit)",
      ]
    )
    return chartRows(json).enumerated().map { index, map in
      let sku = chartString(present(map, "sku"))
      let rawId = chartString(present(map, "id"))
      let publicId = sku.isEmpty ? rawId : sku
      return LowStockProduct(
        id: "\(publicId)#\(index)",
        nameEn: chartString(present(map, "nameEn")),
        nameCkb: chartString(present(map, "nameCkb")),
        nameAr: chartString(present(map, "nameAr")),
        stock: stockCount(map)
      )
    }
  }

  private func get(_ path: String, query: [String: String]) async throws -> Any {
    let bearer = token.trimmingCharacters(in: .whitespacesAndNewlines)
    if bearer.isEmpty { throw SupplierChartsError(key: "err_unauthorized") }
    guard var components = URLComponents(string: "\(SupplierCharts.host)\(path)") else {
      throw SupplierChartsError(key: "err_generic")
    }
    components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
    guard let url = components.url else { throw SupplierChartsError(key: "err_generic") }
    var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
    request.httpShouldHandleCookies = false
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue(lang.isEmpty ? "ckb" : lang, forHTTPHeaderField: "Accept-Language")
    request.setValue("lanicenter-supplier-flutter", forHTTPHeaderField: "X-Client")
    request.setValue("LaniSupplier/1.0.47+52 (ios)", forHTTPHeaderField: "User-Agent")
    request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await URLSession.shared.data(for: request)
    } catch let error as URLError {
      if error.code == .cancelled { throw CancellationError() }
      if error.code == .timedOut { throw SupplierChartsError(key: "err_timeout") }
      throw SupplierChartsError(key: "err_network")
    } catch is CancellationError {
      throw CancellationError()
    } catch {
      throw SupplierChartsError(key: "err_network")
    }
    guard let http = response as? HTTPURLResponse else {
      throw SupplierChartsError(key: "err_network")
    }
    if http.statusCode == 401 || http.statusCode == 403 {
      throw SupplierChartsError(key: "err_unauthorized")
    }
    if [502, 503, 504, 520, 522, 523, 530].contains(http.statusCode) {
      throw SupplierChartsError(key: "err_network")
    }
    guard (200..<300).contains(http.statusCode), !data.isEmpty else {
      throw SupplierChartsError(key: "err_generic")
    }
    guard let json = try? JSONSerialization.jsonObject(with: data) else {
      throw SupplierChartsError(key: "err_generic")
    }
    return json
  }
}

enum SupplierChartClock {
  static func window(days: Int, now: Date = Date()) -> (from: Date, to: Date) {
    (from: now.addingTimeInterval(-Double(days) * 86_400), to: now)
  }

  static func isoUtc(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'"
    return formatter.string(from: date)
  }

  static func shortDay(_ raw: String, lang: String) -> String {
    let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if text.isEmpty { return "" }
    if let date = day(text) {
      let formatter = DateFormatter()
      formatter.locale = Locale(identifier: lang == "en" ? "en" : (lang == "ar" ? "ar" : "ckb"))
      formatter.setLocalizedDateFormatFromTemplate("EEE")
      return formatter.string(from: date)
    }
    if text.count >= 10, text.contains("-") {
      let chars = Array(text)
      return "\(String(chars[5...6]))/\(String(chars[8...9]))"
    }
    return text.count > 6 ? String(text.prefix(6)) : text
  }

  private static func day(_ text: String) -> Date? {
    guard text.count >= 10 else { return nil }
    let head = String(text.prefix(10))
    guard head.count == 10, head.dropFirst(4).first == "-", head.dropFirst(7).first == "-" else {
      return nil
    }
    let formatter = DateFormatter()
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = .current
    formatter.isLenient = false
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter.date(from: head)
  }
}

enum SupplierChartColor {
  static let canvas = Color(red: 242 / 255, green: 242 / 255, blue: 247 / 255)
  static let surface = Color.white
  static let emerald = Color(red: 15 / 255, green: 118 / 255, blue: 110 / 255)
  static let emeraldSoft = Color(red: 240 / 255, green: 253 / 255, blue: 250 / 255)
  static let success = Color(red: 5 / 255, green: 150 / 255, blue: 105 / 255)
  static let warning = Color(red: 217 / 255, green: 119 / 255, blue: 6 / 255)
  static let warningSoft = Color(red: 255 / 255, green: 247 / 255, blue: 237 / 255)
  static let danger = Color(red: 220 / 255, green: 38 / 255, blue: 38 / 255)
  static let ink = Color.black
  static let ink2 = Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255)
  static let muted = Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255).opacity(0.6)
  static let shimmer = Color(red: 216 / 255, green: 216 / 255, blue: 222 / 255)
  static let grid = Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255).opacity(0.16)
  static let baseline = Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255).opacity(0.28)
}

struct SupplierChartPressStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .opacity(configuration.isPressed ? 0.72 : 1)
      .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
  }
}

struct SupplierDashboardCharts: View {
  var token: String
  var lang: String
  var onOpenProducts: () -> Void = {}

  @StateObject private var model = SupplierDashboardChartsModel()

  var body: some View {
    ScrollView {
      VStack(spacing: 8) {
        loadBody(model.sales, lang: lang, skeleton: 160, retry: { await model.retrySales() }) { report in
          SupplierSalesCard(
            report: report,
            lang: lang,
            strictRevenue: false,
            title: SupplierChartCopy.text("sales_activity", lang),
            hint: SupplierChartCopy.text("sales_activity_hint", lang),
            badge: nil,
            plotHeight: 140,
            showsDates: true,
            fullTooltip: false,
            minimumPoints: 1,
            showsTrend: true,
            showsStats: false
          )
        }
        loadBody(model.top, lang: lang, skeleton: 52, retry: { await model.retryTop() }) { items in
          SupplierTopProductsCard(
            items: items,
            lang: lang,
            limit: SupplierCharts.dashboardTopShown,
            showsRank: false,
            showsSku: false,
            onOpen: {
              supplierChartHaptic()
              onOpenProducts()
            }
          )
        }
        loadBody(model.low, lang: lang, skeleton: 52, retry: { await model.retryLow() }) { items in
          SupplierLowStockCard(items: items, lang: lang) {
            supplierChartHaptic()
            onOpenProducts()
          }
        }
      }
      .padding(16)
    }
    .background(SupplierChartColor.canvas)
    .refreshable { await model.load(token: token, lang: lang) }
    .task(id: "\(token)|\(lang)") { await model.load(token: token, lang: lang) }
  }
}

struct SupplierReportCharts: View {
  var token: String
  var lang: String

  @StateObject private var model = SupplierReportChartsModel()

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text(SupplierChartCopy.text("reports", lang))
          .font(.system(size: 28, weight: .bold))
          .foregroundStyle(SupplierChartColor.ink)
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 8) {
            ForEach(SupplierCharts.reportDays, id: \.self) { days in
              let selected = model.range == days
              Button {
                Task { await model.setRange(days) }
              } label: {
                Text(SupplierChartCopy.days(days, lang))
                  .font(.system(size: 14, weight: .semibold))
                  .monospacedDigit()
                  .foregroundStyle(selected ? Color.white : SupplierChartColor.emerald)
                  .padding(.horizontal, 14)
                  .padding(.vertical, 8)
                  .frame(minHeight: 36)
                  .background(selected ? SupplierChartColor.emerald : Color.white)
                  .clipShape(Capsule())
                  .shadow(color: Color.black.opacity(selected ? 0 : 0.05), radius: 8, y: 2)
              }
              .buttonStyle(SupplierChartPressStyle())
              .accessibilityAddTraits(selected ? .isSelected : [])
            }
          }
        }
        .frame(height: 48)
        loadBody(model.sales, lang: lang, skeleton: 200, retry: { await model.retrySales() }) { report in
          SupplierSalesCard(
            report: report,
            lang: lang,
            strictRevenue: true,
            title: SupplierChartCopy.text("revenue", lang),
            hint: nil,
            badge: SupplierChartCopy.days(model.range, lang),
            plotHeight: 200,
            showsDates: false,
            fullTooltip: true,
            minimumPoints: 2,
            showsTrend: false,
            showsStats: true
          )
        }
        loadBody(model.top, lang: lang, skeleton: 52, retry: { await model.retryTop() }) { items in
          SupplierTopProductsCard(
            items: items,
            lang: lang,
            limit: SupplierCharts.reportTopShown,
            showsRank: true,
            showsSku: true,
            onOpen: nil
          )
        }
      }
      .padding(16)
    }
    .background(SupplierChartColor.canvas)
    .refreshable { await model.load(token: token, lang: lang) }
    .task(id: "\(token)|\(lang)") { await model.load(token: token, lang: lang) }
  }
}

@MainActor
final class SupplierDashboardChartsModel: ObservableObject {
  @Published private(set) var sales: SupplierChartLoad<SalesReport> = .loading
  @Published private(set) var top: SupplierChartLoad<[TopProduct]> = .loading
  @Published private(set) var low: SupplierChartLoad<[LowStockProduct]> = .loading

  private var token = ""
  private var lang = "ckb"
  private var ticket = 0

  func load(token: String, lang: String) async {
    store(token: token, lang: lang)
    let current = bump()
    sales = keep(sales)
    top = keep(top)
    low = keep(low)
    await fetch(current: current)
  }

  func retrySales() async {
    sales = .loading
    await fetchSales(current: bump())
  }

  func retryTop() async {
    top = .loading
    await fetchTop(current: bump())
  }

  func retryLow() async {
    low = .loading
    await fetchLow(current: bump())
  }

  private func fetch(current: Int) async {
    let client = makeClient()
    let salesWindow = SupplierChartClock.window(days: SupplierCharts.dashboardSalesDays)
    let topWindow = SupplierChartClock.window(days: SupplierCharts.dashboardTopDays)
    async let salesTask = client.salesReport(from: salesWindow.from, to: salesWindow.to, groupBy: "day")
    async let topTask = client.topProductsReport(from: topWindow.from, to: topWindow.to)
    async let lowTask = client.listLowStock(
      threshold: SupplierCharts.lowStockThreshold,
      limit: SupplierCharts.lowStockLimit
    )
    var cancelled = false
    do {
      let value = try await salesTask
      guard current == ticket else { return }
      sales = .ready(value)
    } catch is CancellationError {
      cancelled = true
    } catch {
      guard current == ticket else { return }
      sales = .failed(chartErrorKey(error))
    }
    if cancelled { return }
    do {
      let value = try await topTask
      guard current == ticket else { return }
      top = .ready(value)
    } catch is CancellationError {
      return
    } catch {
      guard current == ticket else { return }
      top = .failed(chartErrorKey(error))
    }
    do {
      let value = try await lowTask
      guard current == ticket else { return }
      low = .ready(value)
    } catch is CancellationError {
      return
    } catch {
      guard current == ticket else { return }
      low = .failed(chartErrorKey(error))
    }
  }

  private func fetchSales(current: Int) async {
    let window = SupplierChartClock.window(days: SupplierCharts.dashboardSalesDays)
    do {
      let value = try await makeClient().salesReport(from: window.from, to: window.to, groupBy: "day")
      guard current == ticket else { return }
      sales = .ready(value)
    } catch is CancellationError {
      return
    } catch {
      guard current == ticket else { return }
      sales = .failed(chartErrorKey(error))
    }
  }

  private func fetchTop(current: Int) async {
    let window = SupplierChartClock.window(days: SupplierCharts.dashboardTopDays)
    do {
      let value = try await makeClient().topProductsReport(from: window.from, to: window.to)
      guard current == ticket else { return }
      top = .ready(value)
    } catch is CancellationError {
      return
    } catch {
      guard current == ticket else { return }
      top = .failed(chartErrorKey(error))
    }
  }

  private func fetchLow(current: Int) async {
    do {
      let value = try await makeClient().listLowStock(
        threshold: SupplierCharts.lowStockThreshold,
        limit: SupplierCharts.lowStockLimit
      )
      guard current == ticket else { return }
      low = .ready(value)
    } catch is CancellationError {
      return
    } catch {
      guard current == ticket else { return }
      low = .failed(chartErrorKey(error))
    }
  }

  private func store(token: String, lang: String) {
    self.token = token.trimmingCharacters(in: .whitespacesAndNewlines)
    let trimmed = lang.trimmingCharacters(in: .whitespacesAndNewlines)
    self.lang = trimmed.isEmpty ? "ckb" : trimmed
  }

  private func makeClient() -> SupplierChartsClient {
    SupplierChartsClient(token: token, lang: lang)
  }

  private func bump() -> Int {
    ticket += 1
    return ticket
  }
}

@MainActor
final class SupplierReportChartsModel: ObservableObject {
  @Published private(set) var range = 30
  @Published private(set) var sales: SupplierChartLoad<SalesReport> = .loading
  @Published private(set) var top: SupplierChartLoad<[TopProduct]> = .loading

  private var token = ""
  private var lang = "ckb"
  private var ticket = 0

  func load(token: String, lang: String) async {
    store(token: token, lang: lang)
    let current = bump()
    sales = keep(sales)
    top = keep(top)
    await fetch(current: current)
  }

  func setRange(_ days: Int) async {
    guard SupplierCharts.reportDays.contains(days), days != range else { return }
    range = days
    sales = .loading
    top = .loading
    await fetch(current: bump())
  }

  func retrySales() async {
    sales = .loading
    await fetchSales(current: bump())
  }

  func retryTop() async {
    top = .loading
    await fetchTop(current: bump())
  }

  private func fetch(current: Int) async {
    let client = makeClient()
    let window = SupplierChartClock.window(days: range)
    async let salesTask = client.salesReport(from: window.from, to: window.to, groupBy: "day")
    async let topTask = client.topProductsReport(from: window.from, to: window.to)
    do {
      let value = try await salesTask
      guard current == ticket else { return }
      sales = .ready(value)
    } catch is CancellationError {
      return
    } catch {
      guard current == ticket else { return }
      sales = .failed(chartErrorKey(error))
    }
    do {
      let value = try await topTask
      guard current == ticket else { return }
      top = .ready(value)
    } catch is CancellationError {
      return
    } catch {
      guard current == ticket else { return }
      top = .failed(chartErrorKey(error))
    }
  }

  private func fetchSales(current: Int) async {
    let window = SupplierChartClock.window(days: range)
    do {
      let value = try await makeClient().salesReport(from: window.from, to: window.to, groupBy: "day")
      guard current == ticket else { return }
      sales = .ready(value)
    } catch is CancellationError {
      return
    } catch {
      guard current == ticket else { return }
      sales = .failed(chartErrorKey(error))
    }
  }

  private func fetchTop(current: Int) async {
    let window = SupplierChartClock.window(days: range)
    do {
      let value = try await makeClient().topProductsReport(from: window.from, to: window.to)
      guard current == ticket else { return }
      top = .ready(value)
    } catch is CancellationError {
      return
    } catch {
      guard current == ticket else { return }
      top = .failed(chartErrorKey(error))
    }
  }

  private func store(token: String, lang: String) {
    self.token = token.trimmingCharacters(in: .whitespacesAndNewlines)
    let trimmed = lang.trimmingCharacters(in: .whitespacesAndNewlines)
    self.lang = trimmed.isEmpty ? "ckb" : trimmed
  }

  private func makeClient() -> SupplierChartsClient {
    SupplierChartsClient(token: token, lang: lang)
  }

  private func bump() -> Int {
    ticket += 1
    return ticket
  }
}

struct SupplierSalesCard: View {
  var report: SalesReport
  var lang: String
  var strictRevenue: Bool
  var title: String
  var hint: String?
  var badge: String?
  var plotHeight: CGFloat
  var showsDates: Bool
  var fullTooltip: Bool
  var minimumPoints: Int
  var showsTrend: Bool
  var showsStats: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .top, spacing: 8) {
        VStack(alignment: .leading, spacing: 2) {
          Text(title)
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(SupplierChartColor.ink)
            .lineLimit(2)
          if let hint {
            Text(hint)
              .font(.system(size: 12.5))
              .foregroundStyle(SupplierChartColor.muted)
              .lineLimit(2)
          }
        }
        Spacer(minLength: 8)
        if let badge {
          Text(badge)
            .font(.system(size: 12, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(SupplierChartColor.emerald)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(SupplierChartColor.emeraldSoft)
            .clipShape(Capsule())
        }
        if showsTrend, let trend = report.trend(strictRevenue: strictRevenue) {
          trendPill(trend)
        }
      }
      if showsStats {
        HStack(alignment: .top, spacing: 8) {
          stat(SupplierChartCopy.text("revenue", lang), SupplierIqd.format(report.totalIqd(strictRevenue: true)))
          stat(SupplierChartCopy.text("orders_count", lang), "\(report.orderCount())")
          stat(SupplierChartCopy.text("aov", lang), SupplierIqd.format(report.aovIqd))
        }
      } else {
        Text(SupplierIqd.format(report.totalIqd(strictRevenue: strictRevenue)))
          .font(.system(size: 22, weight: .heavy))
          .kerning(-0.6)
          .monospacedDigit()
          .foregroundStyle(SupplierChartColor.ink)
          .lineLimit(1)
          .minimumScaleFactor(0.6)
        Text("\(SupplierChartCopy.text("orders_count", lang)): \(report.orderCount())")
          .font(.system(size: 13, weight: .medium))
          .monospacedDigit()
          .foregroundStyle(SupplierChartColor.ink2)
      }
      let values = report.series.map { $0.plot(strictRevenue) }
      if values.count < minimumPoints {
        Text(SupplierChartCopy.text("empty", lang))
          .font(.system(size: 15))
          .foregroundStyle(SupplierChartColor.muted)
          .frame(maxWidth: .infinity, minHeight: minimumPoints > 1 ? 80 : 28, alignment: .leading)
      } else {
        SupplierLinePlot(
          values: values,
          labels: report.series.map(\.label),
          height: plotHeight,
          showsDates: showsDates,
          tooltip: { index in
            let value = values[index]
            if fullTooltip { return SupplierIqd.format(value) }
            let day = index < report.series.count ? report.series[index].label : ""
            let compact = SupplierIqd.compact(value)
            return day.isEmpty ? compact : "\(day)\n\(compact)"
          },
          accessibilityText: SupplierIqd.format(report.totalIqd(strictRevenue: strictRevenue))
        )
      }
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(SupplierChartColor.surface)
    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    .shadow(color: Color.black.opacity(0.05), radius: 8, y: 2)
  }

  private func stat(_ label: String, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(label)
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(SupplierChartColor.muted)
        .lineLimit(2)
      Text(value)
        .font(.system(size: 15, weight: .bold))
        .monospacedDigit()
        .foregroundStyle(SupplierChartColor.ink)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func trendPill(_ trend: (percent: Double, up: Bool)) -> some View {
    let shown = Int(trend.percent.rounded())
    let text = trend.up && shown >= 0 ? "+\(shown)%" : "\(shown)%"
    return Text("\u{2066}\(text)\u{2069}")
      .font(.system(size: 12, weight: .bold))
      .monospacedDigit()
      .foregroundStyle(trend.up ? SupplierChartColor.success : SupplierChartColor.danger)
      .padding(.horizontal, 10)
      .padding(.vertical, 5)
      .background((trend.up ? SupplierChartColor.success : SupplierChartColor.danger).opacity(0.12))
      .clipShape(Capsule())
  }
}

struct SupplierTopProductsCard: View {
  var items: [TopProduct]
  var lang: String
  var limit: Int
  var showsRank: Bool
  var showsSku: Bool
  var onOpen: (() -> Void)?

  var body: some View {
    let shown = Array(items.prefix(limit))
    VStack(alignment: .leading, spacing: 8) {
      Text(SupplierChartCopy.text("top_products", lang))
        .font(.system(size: 17, weight: .bold))
        .foregroundStyle(SupplierChartColor.ink)
      if shown.isEmpty {
        Text(SupplierChartCopy.text("empty", lang))
          .font(.system(size: 15))
          .foregroundStyle(SupplierChartColor.muted)
      } else {
        ForEach(Array(shown.enumerated()), id: \.element.id) { index, item in
          row(index: index, item: item, last: index == shown.count - 1)
        }
      }
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(SupplierChartColor.surface)
    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    .shadow(color: Color.black.opacity(0.05), radius: 8, y: 2)
  }

  @ViewBuilder
  private func row(index: Int, item: TopProduct, last: Bool) -> some View {
    let body = VStack(spacing: 0) {
      HStack(alignment: .center, spacing: 12) {
        if showsRank {
          Text("\(index + 1)")
            .font(.system(size: 12, weight: .heavy))
            .monospacedDigit()
            .foregroundStyle(SupplierChartColor.emerald)
            .frame(width: 32, height: 32)
            .background(SupplierChartColor.emeraldSoft)
            .clipShape(Circle())
        }
        VStack(alignment: .leading, spacing: 2) {
          Text(item.name)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(SupplierChartColor.ink)
            .lineLimit(2)
          Text(subtitle(item))
            .font(.system(size: 13, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(SupplierChartColor.muted)
            .lineLimit(1)
        }
        Spacer(minLength: 8)
        Text(SupplierIqd.format(item.revenueIqd))
          .font(.system(size: 15, weight: .bold))
          .monospacedDigit()
          .foregroundStyle(SupplierChartColor.ink)
          .lineLimit(1)
          .minimumScaleFactor(0.6)
      }
      .frame(minHeight: 48)
      if !last {
        Rectangle()
          .fill(SupplierChartColor.ink2.opacity(0.12))
          .frame(height: 1)
          .padding(.top, 8)
      }
    }
    if let onOpen {
      Button(action: onOpen) { body }
        .buttonStyle(SupplierChartPressStyle())
    } else {
      body
    }
  }

  private func subtitle(_ item: TopProduct) -> String {
    let orders = "\(SupplierChartCopy.text("orders_count", lang)): \(item.qty)"
    guard showsSku else { return orders }
    let sku = item.sku.isEmpty ? "-" : item.sku
    return "SKU \(sku) · \(orders)"
  }
}

struct SupplierLowStockCard: View {
  var items: [LowStockProduct]
  var lang: String
  var onOpen: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(SupplierChartCopy.text("low_stock", lang))
        .font(.system(size: 17, weight: .bold))
        .foregroundStyle(SupplierChartColor.ink)
      if items.isEmpty {
        Text(SupplierChartCopy.text("low_stock_empty", lang))
          .font(.system(size: 15))
          .foregroundStyle(SupplierChartColor.muted)
      } else {
        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
          Button(action: onOpen) {
            VStack(spacing: 0) {
              HStack(alignment: .center, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                  .font(.system(size: 18))
                  .foregroundStyle(SupplierChartColor.warning)
                  .frame(width: 22, height: 22)
                  .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                  Text(item.name(lang))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(SupplierChartColor.ink)
                    .lineLimit(2)
                  Text("\(SupplierChartCopy.text("stock", lang)): \(item.stock)")
                    .font(.system(size: 13, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(SupplierChartColor.muted)
                    .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text("\(item.stock)")
                  .font(.system(size: 13, weight: .bold))
                  .monospacedDigit()
                  .foregroundStyle(SupplierChartColor.warning)
                  .padding(.horizontal, 8)
                  .padding(.vertical, 4)
                  .background(SupplierChartColor.warningSoft)
                  .clipShape(Capsule())
              }
              .frame(minHeight: 48)
              if index < items.count - 1 {
                Rectangle()
                  .fill(SupplierChartColor.ink2.opacity(0.12))
                  .frame(height: 1)
                  .padding(.top, 8)
              }
            }
          }
          .buttonStyle(SupplierChartPressStyle())
        }
      }
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(SupplierChartColor.surface)
    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    .shadow(color: Color.black.opacity(0.05), radius: 8, y: 2)
  }
}

struct SupplierLinePlot: View {
  var values: [Double]
  var labels: [String]
  var height: CGFloat
  var showsDates: Bool
  var tooltip: (Int) -> String
  var accessibilityText: String

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var progress: CGFloat = 0
  @State private var selected: Int?

  private var plotHeight: CGFloat { showsDates ? max(height - 26, 48) : height }
  private var maxY: Double {
    let peak = values.max() ?? 0
    return peak <= 0 ? 1 : peak * 1.15
  }
  private var ticks: [Double] {
    let step = maxY / 3
    return [step, step * 2].filter { $0 > 0 && $0 < maxY * 0.98 }
  }
  private var signature: String {
    values.map { String(format: "%.4f", locale: Locale(identifier: "en_US_POSIX"), $0) }.joined(separator: ",")
  }

  var body: some View {
    HStack(alignment: .top, spacing: 4) {
      yAxis.frame(width: 36, height: plotHeight)
      VStack(spacing: 0) {
        plot.frame(height: plotHeight)
        if showsDates {
          dates.frame(height: 26)
        }
      }
    }
    .environment(\.layoutDirection, .leftToRight)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(accessibilityText)
    .task(id: signature) {
      selected = nil
      if reduceMotion {
        progress = 1
      } else {
        progress = 0
        withAnimation(.easeOut(duration: 0.22)) { progress = 1 }
      }
    }
  }

  private var yAxis: some View {
    GeometryReader { geo in
      ForEach(Array(ticks.enumerated()), id: \.offset) { _, tick in
        Text(SupplierIqd.compact(tick))
          .font(.system(size: 9.5, weight: .medium))
          .monospacedDigit()
          .foregroundStyle(SupplierChartColor.muted)
          .lineLimit(1)
          .minimumScaleFactor(0.7)
          .position(x: 16, y: yPos(tick, height: geo.size.height))
      }
    }
  }

  private var dates: some View {
    GeometryReader { geo in
      let shown = SupplierChartMath.labelIndexes(count: values.count).filter { index in
        index < labels.count && !labels[index].isEmpty
      }
      ForEach(shown, id: \.self) { index in
        Text(labels[index])
          .font(.system(size: 10.5, weight: .medium))
          .foregroundStyle(SupplierChartColor.muted)
          .lineLimit(1)
          .position(
            x: SupplierChartMath.clampedCenter(
              SupplierChartMath.x(index: index, count: values.count, width: geo.size.width),
              width: geo.size.width
            ),
            y: 16
          )
      }
    }
  }

  private var plot: some View {
    GeometryReader { geo in
      let points = SupplierChartMath.points(values: values, size: geo.size, maxY: maxY)
      ZStack {
        Canvas { context, size in
          SupplierChartDraw.stroke(
            &context,
            size: size,
            points: points,
            maxY: maxY,
            progress: progress,
            selected: selected
          )
        }
        if let selected, points.indices.contains(selected) {
          Text(tooltip(selected))
            .font(.system(size: 12, weight: .semibold))
            .monospacedDigit()
            .multilineTextAlignment(.center)
            .foregroundStyle(Color.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(SupplierChartColor.ink)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .position(
              x: SupplierChartMath.clampedCenter(points[selected].x, width: geo.size.width, inset: 46),
              y: max(points[selected].y - 28, 18)
            )
        }
      }
      .contentShape(Rectangle())
      .simultaneousGesture(
        DragGesture(minimumDistance: 0)
          .onChanged { value in
            selected = SupplierChartMath.index(
              at: value.location.x,
              count: values.count,
              width: geo.size.width
            )
          }
          .onEnded { _ in selected = nil }
      )
    }
  }

  private func yPos(_ value: Double, height: CGFloat) -> CGFloat {
    guard maxY > 0 else { return height }
    let top: CGFloat = 4
    let usable = max(height - 8, 1)
    return top + usable * (1 - CGFloat(value / maxY))
  }
}

enum SupplierChartMath {
  static func labelIndexes(count: Int) -> [Int] {
    guard count > 0 else { return [] }
    let last = count - 1
    var indexes: Set<Int> = [0, last]
    let steps: Int
    if count <= 7 {
      steps = 1
    } else {
      let raw = Int((Double(count) / 5.0).rounded(.up))
      steps = min(4, max(1, raw))
    }
    var index = 0
    while index < count {
      indexes.insert(index)
      index += max(steps, 1)
    }
    return indexes.sorted()
  }

  static func points(values: [Double], size: CGSize, maxY: Double) -> [CGPoint] {
    guard !values.isEmpty, size.width > 0, size.height > 0, maxY > 0 else { return [] }
    let inset: CGFloat = 6
    let top: CGFloat = 4
    let usableWidth = max(size.width - inset * 2, 1)
    let usableHeight = max(size.height - top * 2, 1)
    let last = max(values.count - 1, 1)
    return values.enumerated().map { index, value in
      let safe = value.isFinite ? max(value, 0) : 0
      let x = values.count <= 1 ? inset : inset + CGFloat(index) / CGFloat(last) * usableWidth
      let y = top + usableHeight * (1 - CGFloat(min(safe / maxY, 1)))
      return CGPoint(x: x, y: y)
    }
  }

  static func x(index: Int, count: Int, width: CGFloat) -> CGFloat {
    guard count > 1, width > 0 else { return 6 }
    let inset: CGFloat = 6
    let usable = max(width - inset * 2, 1)
    return inset + CGFloat(index) / CGFloat(count - 1) * usable
  }

  static func index(at x: CGFloat, count: Int, width: CGFloat) -> Int {
    guard count > 1, width > 0 else { return 0 }
    let inset: CGFloat = 6
    let usable = max(width - inset * 2, 1)
    let ratio = min(max((x - inset) / usable, 0), 1)
    return min(max(Int((ratio * CGFloat(count - 1)).rounded()), 0), count - 1)
  }

  static func clampedCenter(_ x: CGFloat, width: CGFloat, inset: CGFloat = 18) -> CGFloat {
    guard width > inset * 2 else { return width / 2 }
    return min(max(x, inset), width - inset)
  }
}

enum SupplierChartDraw {
  static func stroke(
    _ context: inout GraphicsContext,
    size: CGSize,
    points: [CGPoint],
    maxY: Double,
    progress: CGFloat,
    selected: Int?
  ) {
    guard size.width > 0, size.height > 0, maxY > 0 else { return }
    let top: CGFloat = 4
    let usable = max(size.height - 8, 1)
    for tick in [maxY / 3, maxY * 2 / 3] where tick > 0 && tick < maxY * 0.98 {
      let y = top + usable * (1 - CGFloat(tick / maxY))
      var grid = Path()
      grid.move(to: CGPoint(x: 0, y: y))
      grid.addLine(to: CGPoint(x: size.width, y: y))
      context.stroke(
        grid,
        with: .color(SupplierChartColor.grid),
        style: StrokeStyle(lineWidth: 1, dash: [4, 6])
      )
    }
    var baseline = Path()
    let baseY = top + usable
    baseline.move(to: CGPoint(x: 0, y: baseY))
    baseline.addLine(to: CGPoint(x: size.width, y: baseY))
    context.stroke(baseline, with: .color(SupplierChartColor.baseline), lineWidth: 1)

    let line = curve(points)
    var series = context
    let reveal = min(max(progress, 0), 1)
    series.clip(to: Path(CGRect(x: 0, y: 0, width: size.width * reveal, height: size.height)))
    if points.count >= 2 {
      var fill = line
      fill.addLine(to: CGPoint(x: points[points.count - 1].x, y: baseY))
      fill.addLine(to: CGPoint(x: points[0].x, y: baseY))
      fill.closeSubpath()
      series.fill(
        fill,
        with: .linearGradient(
          Gradient(colors: [
            SupplierChartColor.emerald.opacity(0.22),
            SupplierChartColor.emerald.opacity(0),
          ]),
          startPoint: CGPoint(x: size.width / 2, y: 0),
          endPoint: CGPoint(x: size.width / 2, y: size.height)
        )
      )
      series.stroke(
        line,
        with: .color(SupplierChartColor.emerald),
        style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
      )
    }
    for (index, point) in points.enumerated() where showsDot(index: index, count: points.count) {
      dot(series: &series, point: point, radius: 3.5, ring: 2)
    }
    if let selected, points.indices.contains(selected) {
      var guide = Path()
      guide.move(to: CGPoint(x: points[selected].x, y: 0))
      guide.addLine(to: CGPoint(x: points[selected].x, y: size.height))
      context.stroke(
        guide,
        with: .color(SupplierChartColor.emerald.opacity(0.35)),
        style: StrokeStyle(lineWidth: 1.5, dash: [3, 4])
      )
      dot(series: &context, point: points[selected], radius: 5, ring: 2.5)
    }
  }

  private static func showsDot(index: Int, count: Int) -> Bool {
    index == 0 || index == count - 1 || count <= 3
  }

  private static func dot(series: inout GraphicsContext, point: CGPoint, radius: CGFloat, ring: CGFloat) {
    let outer = CGRect(
      x: point.x - radius - ring,
      y: point.y - radius - ring,
      width: (radius + ring) * 2,
      height: (radius + ring) * 2
    )
    let inner = CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)
    series.fill(Path(ellipseIn: outer), with: .color(SupplierChartColor.surface))
    series.fill(Path(ellipseIn: inner), with: .color(SupplierChartColor.emerald))
  }

  private static func curve(_ points: [CGPoint]) -> Path {
    var path = Path()
    guard let first = points.first else { return path }
    path.move(to: first)
    guard points.count > 1 else { return path }
    if points.count <= 2 {
      for point in points.dropFirst() { path.addLine(to: point) }
      return path
    }
    for index in 0..<(points.count - 1) {
      let p0 = points[max(0, index - 1)]
      let p1 = points[index]
      let p2 = points[index + 1]
      let p3 = points[min(points.count - 1, index + 2)]
      let raw1 = CGPoint(x: p1.x + (p2.x - p0.x) * 0.32, y: p1.y + (p2.y - p0.y) * 0.32)
      let raw2 = CGPoint(x: p2.x - (p3.x - p1.x) * 0.32, y: p2.y - (p3.y - p1.y) * 0.32)
      path.addCurve(to: p2, control1: clamp(raw1, p1, p2), control2: clamp(raw2, p1, p2))
    }
    return path
  }

  private static func clamp(_ point: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGPoint {
    CGPoint(
      x: min(max(point.x, min(a.x, b.x)), max(a.x, b.x)),
      y: min(max(point.y, min(a.y, b.y)), max(a.y, b.y))
    )
  }
}

struct SupplierChartSkeleton: View {
  var height: CGFloat

  var body: some View {
    RoundedRectangle(cornerRadius: 16, style: .continuous)
      .fill(SupplierChartColor.shimmer)
      .frame(height: height)
  }
}

struct SupplierChartMessage: View {
  var text: String
  var retry: String
  var action: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(text)
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(SupplierChartColor.ink)
        .fixedSize(horizontal: false, vertical: true)
      Button(action: action) {
        Text(retry)
          .font(.system(size: 15, weight: .bold))
          .foregroundStyle(SupplierChartColor.emerald)
      }
      .buttonStyle(SupplierChartPressStyle())
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(SupplierChartColor.surface)
    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    .shadow(color: Color.black.opacity(0.05), radius: 8, y: 2)
  }
}

@ViewBuilder
private func loadBody<Value, Content: View>(
  _ load: SupplierChartLoad<Value>,
  lang: String,
  skeleton: CGFloat,
  retry: @escaping () async -> Void,
  @ViewBuilder content: (Value) -> Content
) -> some View {
  switch load {
  case .loading:
    SupplierChartSkeleton(height: skeleton)
  case .failed(let key):
    SupplierChartMessage(
      text: SupplierChartCopy.text(key, lang),
      retry: SupplierChartCopy.text("retry", lang),
      action: { Task { await retry() } }
    )
  case .ready(let value):
    content(value)
  }
}

private func keep<T>(_ load: SupplierChartLoad<T>) -> SupplierChartLoad<T> {
  if case .ready = load { return load }
  return .loading
}

private func chartErrorKey(_ error: Error) -> String {
  if let error = error as? SupplierChartsError { return error.key }
  return "err_generic"
}

private func present(_ map: [String: Any], _ key: String) -> Any? {
  guard let value = map[key], !(value is NSNull) else { return nil }
  return value
}

private func chartNum(_ value: Any?) -> Double {
  let number: Double
  switch value {
  case let amount as NSNumber:
    number = amount.doubleValue
  case let text as String:
    number = Double(text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: "")) ?? 0
  default:
    number = 0
  }
  return number.isFinite ? number : 0
}

private func chartInt(_ value: Any?) -> Int {
  let number = chartNum(value)
  let bounded = min(max(number, -9_007_199_254_740_991), 9_007_199_254_740_991)
  return Int(bounded)
}

private func chartString(_ value: Any?) -> String {
  switch value {
  case let text as String:
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
  case let number as NSNumber:
    return number.stringValue
  default:
    return ""
  }
}

private func chartRows(_ json: Any) -> [[String: Any]] {
  let list: [Any]
  if let array = json as? [Any] {
    list = array
  } else if let map = json as? [String: Any], let items = map["items"] as? [Any] {
    list = items
  } else {
    list = []
  }
  return list.compactMap { $0 as? [String: Any] }
}

private func labelRaw(_ map: [String: Any]) -> String {
  for key in ["date", "day", "label", "x", "period"] {
    if let value = present(map, key) {
      let text = chartString(value)
      if !text.isEmpty { return text }
    }
  }
  return ""
}

private func stockCount(_ map: [String: Any]) -> Int {
  if let variants = map["variants"] as? [Any], !variants.isEmpty {
    var sum = 0
    for row in variants {
      guard let variant = row as? [String: Any] else { continue }
      let count = chartInt(present(variant, "stock"))
      if count > 0 { sum += count }
    }
    return sum
  }
  let suly = present(map, "stockSuly").map(chartInt) ?? chartInt(present(map, "stock"))
  let erbil = chartInt(present(map, "stockErbil"))
  let combined = suly + erbil
  let total = combined > 0 ? combined : suly
  return total > 0 ? total : 0
}

private func firstFilled(_ primary: String, _ second: String, _ third: String) -> String {
  for value in [primary, second, third] {
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    if !trimmed.isEmpty { return trimmed }
  }
  return ""
}

private func supplierChartHaptic() {
  #if canImport(UIKit)
  UIImpactFeedbackGenerator(style: .light).impactOccurred()
  #endif
}
