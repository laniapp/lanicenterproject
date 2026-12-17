import Foundation
import Security

enum LaniCopy {
  static func text(_ key: String, _ lang: String) -> String {
    let pack = table[lang] ?? table["ckb"] ?? [:]
    if let value = pack[key] { return value }
    return table["en"]?[key] ?? key
  }

  private static let table: [String: [String: String]] = [
    "en": [
      "nav_dashboard": "Dashboard",
      "welcome": "Welcome",
      "today_sales": "Today",
      "orders_count": "Orders",
      "status_PENDING": "Pending",
      "stat_revenue": "Total Revenue",
      "stat_products": "Registered Products",
      "stat_orders": "Total Dispatches",
      "stat_customers": "Total Customers",
      "counter_title": "Lani Counter",
      "counter_search": "Search products",
      "counter_empty": "Add a product to this sale.",
      "counter_search_empty": "No product matches that search.",
      "counter_out": "Out of stock",
      "counter_load_failed": "The product list did not load.",
      "retry": "Retry",
      "counter_pay": "Pay",
      "counter_method_cash": "Cash",
      "counter_method_card": "Card",
      "counter_method_debt": "Debt",
      "counter_customer": "Customer",
      "counter_customer_needed": "Choose the customer who owes this.",
      "counter_confirm_pay": "Confirm payment",
      "counter_queued": "This sale is waiting to send.",
      "err_generic": "Something went wrong. Try again.",
      "err_network": "Network problem. Please try again.",
      "err_timeout": "The server took too long. Please try again.",
      "err_unauthorized": "Please sign in again.",
      "counter_open": "Open the day",
      "counter_open_body": "Count the cash in the drawer and name who is selling.",
      "counter_cash": "Cash in the drawer",
      "counter_person": "Person on the counter",
      "counter_person_needed": "Write the name of the person on the counter.",
      "counter_note": "Note",
      "counter_not_role": "This screen is for the person on the counter.",
    ],
    "ckb": [
      "nav_dashboard": "سەرەکی",
      "welcome": "بەخێربێیت",
      "today_sales": "ئەمڕۆ",
      "orders_count": "داواکارییەکان",
      "status_PENDING": "لە چاوەڕوانیدا",
      "stat_revenue": "کۆی داھات",
      "stat_products": "بەرھەمە تۆمارکراوەکان",
      "stat_orders": "کۆی داواکارییەکان",
      "stat_customers": "کۆی کڕیارەکان",
      "counter_title": "Lani Counter",
      "counter_search": "گەڕان لە کاڵاکان",
      "counter_empty": "کاڵایەک بۆ ئەم فرۆشتنە زیاد بکە.",
      "counter_search_empty": "ھیچ کاڵایەک بەم گەڕانە نەدۆزرایەوە.",
      "counter_out": "تەواو بووە",
      "counter_load_failed": "لیستی کاڵاکان نەھات.",
      "retry": "ھەوڵ بدەرەوە",
      "counter_pay": "پارەدان",
      "counter_method_cash": "نەقد",
      "counter_method_card": "کارت",
      "counter_method_debt": "قەرز",
      "counter_customer": "کڕیار",
      "counter_customer_needed": "کڕیاری قەرزەکە ھەڵبژێرە.",
      "counter_confirm_pay": "پارەدانەکە پشتڕاست بکەرەوە",
      "counter_queued": "ئەم فرۆشتنە چاوەڕێی ناردنە.",
      "err_generic": "ھەڵەیەک ڕوویدا. دووبارە ھەوڵ بدە.",
      "err_network": "کێشەی تۆڕ. دووبارە ھەوڵبدە.",
      "err_timeout": "سێرڤەر زۆر دواکەوت. دووبارە ھەوڵبدە.",
      "err_unauthorized": "تکایە دووبارە بچۆ ژوورەوە.",
      "counter_open": "ڕۆژەکە بکەرەوە",
      "counter_open_body": "پارەی ناو قاسە بژمێرە و ناوی کەسی فرۆشتن بنووسە.",
      "counter_cash": "پارەی ناو قاسە",
      "counter_person": "ناوی کەسی فرۆشتن",
      "counter_person_needed": "ناوی کەسی فرۆشتن بنووسە.",
      "counter_note": "تێبینی",
      "counter_not_role": "تەنھا کەسی Lani Counter دەتوانێت ئەم پەڕەیە ببینێت.",
    ],
    "bad": [
      "nav_dashboard": "داشبۆرد",
      "welcome": "بەخێر بێیت",
      "today_sales": "ئەڤرۆ",
      "orders_count": "داخوازی",
      "status_PENDING": "ژ چاوەڕوانیدا",
      "stat_revenue": "کۆی داھات",
      "stat_products": "بەرھەمە تۆمارکریێن",
      "stat_orders": "کۆی داخوازی",
      "stat_customers": "کۆی کڕیارێن",
      "counter_title": "کاشێر",
      "counter_search": "گەڕیان د کاڵایان",
      "counter_empty": "کاڵایەکێ زێدە بکە بو ڤێ فرۆتنێ.",
      "counter_search_empty": "چ کاڵا ب ڤێ گەڕیانێ نەھاتنە دیتن.",
      "counter_out": "بەردەست نینە",
      "counter_load_failed": "لیستا کاڵایان نەھات.",
      "retry": "ھەوڵ بدەرەوە",
      "counter_pay": "پارەدان",
      "counter_method_cash": "کاش",
      "counter_method_card": "کارت",
      "counter_method_debt": "قەرز",
      "counter_customer": "کڕیار",
      "counter_customer_needed": "کڕیارێ قەرزدار ھەلبژێرە.",
      "counter_confirm_pay": "پارەدانێ پشتڕاست بکە",
      "counter_queued": "ئەڤ فرۆتنە چاڤەڕێیا ھنارتنێ یە.",
      "err_generic": "ھەڵەیەک ڕوویدا. ژنوو ھەوڵ بدە.",
      "err_network": "کێشەی تۆڕ. ژنوو ھەول بدە.",
      "err_timeout": "سێرڤەر گەلەک درەنگ کەت. ژنوو ھەول بدە.",
      "err_unauthorized": "ھیڤی دکەم ژنوو بچە ژوورێ.",
      "counter_open": "ڕۆژێ بکەڤە",
      "counter_open_body": "پارێ د قاسێ دا بژمێرە و ناڤێ کەسێ فرۆتنێ بنڤیسە.",
      "counter_cash": "پارێ د قاسێ دا",
      "counter_person": "ناڤێ کەسێ کاشێر",
      "counter_person_needed": "ناڤێ کەسێ کاشێر بنڤیسە.",
      "counter_note": "تێبینی",
      "counter_not_role": "ئەڤ شاشە بو کەسێ کاشێرە.",
    ],
    "ar": [
      "nav_dashboard": "لوحة التحكم",
      "welcome": "مرحباً",
      "today_sales": "اليوم",
      "orders_count": "الطلبات",
      "status_PENDING": "قيد الانتظار",
      "stat_revenue": "إجمالي الإيرادات",
      "stat_products": "المنتجات المسجلة",
      "stat_orders": "إجمالي الشحنات",
      "stat_customers": "إجمالي العملاء",
      "counter_title": "الكاشير",
      "counter_search": "ابحث عن المنتجات",
      "counter_empty": "أضف منتجاً لهذا البيع.",
      "counter_search_empty": "لا يوجد منتج يطابق البحث.",
      "counter_out": "نفد من المخزون",
      "counter_load_failed": "تعذر تحميل قائمة المنتجات.",
      "retry": "إعادة المحاولة",
      "counter_pay": "ادفع",
      "counter_method_cash": "نقد",
      "counter_method_card": "بطاقة",
      "counter_method_debt": "دين",
      "counter_customer": "الزبون",
      "counter_customer_needed": "اختر الزبون الذي عليه هذا الدين.",
      "counter_confirm_pay": "تأكيد الدفع",
      "counter_queued": "هذا البيع بانتظار الإرسال.",
      "err_generic": "حدث خطأ. حاول مرة أخرى.",
      "err_network": "مشكلة في الشبكة. حاول مرة أخرى.",
      "err_timeout": "استغرق الخادم وقتاً طويلاً. حاول مرة أخرى.",
      "err_unauthorized": "يرجى تسجيل الدخول مرة أخرى.",
      "counter_open": "افتح اليوم",
      "counter_open_body": "عد النقد في الصندوق واكتب اسم البائع.",
      "counter_cash": "النقد في الصندوق",
      "counter_person": "اسم البائع",
      "counter_person_needed": "اكتب اسم الشخص على الكاشير.",
      "counter_note": "ملاحظة",
      "counter_not_role": "هذه الشاشة للشخص على الكاشير.",
    ],
  ]
}

enum LaniMoney {
  static func iqd(_ amount: Double) -> String {
    let digits = grouped(Int(amount.rounded()))
    return "\(digits) IQD"
  }

  static func phrase(_ iqd: Int, lang: String) -> String {
    let n = abs(iqd)
    let sign = iqd < 0 ? "\u{2212}" : ""
    if n >= 1_000_000 {
      return join(sign, trim(Double(n) / 1_000_000, places: 2), lang: lang, million: true)
    }
    if n >= 100_000 {
      return join(sign, trim(Double(n) / 1_000, places: 1), lang: lang, million: false)
    }
    return join(sign, grouped(n), lang: lang, million: nil)
  }

  private static func join(_ sign: String, _ digits: String, lang: String, million: Bool?) -> String {
    let number = "\u{2066}\(sign)\(digits)\u{2069}"
    if lang == "en" {
      if million == nil { return "\(number) IQD" }
      return "\(number)\(million == true ? "M" : "K") IQD"
    }
    let unit: String
    if million == nil {
      unit = dinar(lang)
    } else {
      unit = "\(scale(lang, million: million == true)) \(dinar(lang))"
    }
    return "\(number) \u{2067}\(unit)\u{2069}"
  }

  private static func scale(_ lang: String, million: Bool) -> String {
    if lang == "ar" { return million ? "مليون" : "الف" }
    return million ? "ملیۆن" : "ھەزار"
  }

  private static func dinar(_ lang: String) -> String {
    lang == "ar" ? "دينار" : "دینار"
  }

  private static func trim(_ value: Double, places: Int) -> String {
    let fixed = String(format: "%.\(places)f", locale: Locale(identifier: "en_US"), value)
    var end = fixed.endIndex
    while end > fixed.startIndex && fixed[fixed.index(before: end)] == "0" {
      end = fixed.index(before: end)
    }
    if end > fixed.startIndex && fixed[fixed.index(before: end)] == "." {
      end = fixed.index(before: end)
    }
    return String(fixed[..<end])
  }

  private static func grouped(_ value: Int) -> String {
    let formatter = NumberFormatter()
    formatter.locale = Locale(identifier: "en_US")
    formatter.numberStyle = .decimal
    formatter.maximumFractionDigits = 0
    return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
  }
}

struct LaniApiError: Error {
  let key: String
}

enum LaniSession {
  static func token() -> String? {
    let plain = read(synchronizable: nil)
    if let plain, !plain.isEmpty { return plain }
    let synced = read(synchronizable: true)
    if let synced, !synced.isEmpty { return synced }
    return nil
  }

  private static func read(synchronizable: Bool?) -> String? {
    var query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrAccount as String: "lani_supplier_access",
      kSecAttrService as String: "flutter_secure_storage_service",
      kSecReturnData as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]
    if let synchronizable {
      query[kSecAttrSynchronizable as String] = synchronizable
    }
    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    guard status == errSecSuccess, let data = item as? Data else { return nil }
    let value = String(data: data, encoding: .utf8)?
      .trimmingCharacters(in: .whitespacesAndNewlines)
    if value?.isEmpty != false { return nil }
    return value
  }
}

enum LaniApi {
  static func me(token: String, lang: String) async throws -> LaniStaff {
    let json = try await get("/api/auth/me", query: [:], token: token, lang: lang)
    guard let root = json as? [String: Any], let user = root["user"] as? [String: Any] else {
      throw LaniApiError(key: "err_generic")
    }
    let seller = laniString(user["sellerId"]).trimmingCharacters(in: .whitespacesAndNewlines)
    let id = laniString(user["id"]).trimmingCharacters(in: .whitespacesAndNewlines)
    let sellerId = seller.isEmpty ? (id.isEmpty ? "local" : id) : seller
    let role = laniString(user["role"])
    let fullAccess = user["fullAccess"] as? Bool == true || role == "SUPER_ADMIN"
    return LaniStaff(
      name: laniString(user["name"]).trimmingCharacters(in: .whitespacesAndNewlines),
      sellerId: sellerId,
      canSell: canSell(role: role, fullAccess: fullAccess)
    )
  }

  static func dashboard(token: String, lang: String) async throws -> LaniStats {
    let json = try await get("/api/dashboard", query: [:], token: token, lang: lang)
    guard let root = json as? [String: Any] else { throw LaniApiError(key: "err_generic") }
    let stats = root["stats"] as? [String: Any] ?? [:]
    return LaniStats(
      products: laniInt(stats["productCount"]),
      orders: laniInt(stats["orderCount"]),
      customers: laniInt(stats["customerCount"] ?? stats["userCount"]),
      revenue: laniDouble(stats["totalRevenueIqd"] ?? stats["totalRevenue"])
    )
  }

  static func today(token: String, lang: String) async throws -> LaniToday {
    let json = try await get("/api/reports/today", query: [:], token: token, lang: lang)
    guard let root = json as? [String: Any] else { throw LaniApiError(key: "err_generic") }
    return LaniToday(
      orders: laniInt(root["orders"] ?? root["totalOrders"]),
      revenue: laniDouble(root["revenueIqd"] ?? root["codAmountIqd"]),
      pending: laniInt(root["pending"])
    )
  }

  static func products(token: String, lang: String) async throws -> [LaniProduct] {
    let json = try await get(
      "/api/products",
      query: ["lite": "1", "page": "1", "pageSize": "500", "sort": "name:asc"],
      token: token,
      lang: lang
    )
    let rows: [Any]
    if let list = json as? [Any] {
      rows = list
    } else if let map = json as? [String: Any], let items = map["items"] as? [Any] {
      rows = items
    } else {
      rows = []
    }
    var products: [LaniProduct] = []
    for row in rows {
      guard let json = row as? [String: Any] else { continue }
      let sku = laniString(json["sku"]).trimmingCharacters(in: .whitespacesAndNewlines)
      let idRaw = laniString(json["id"]).trimmingCharacters(in: .whitespacesAndNewlines)
      let id = sku.isEmpty ? idRaw : sku
      if id.isEmpty { continue }
      products.append(
        LaniProduct(
          id: id,
          nameCkb: laniString(json["nameCkb"]),
          nameEn: laniString(json["nameEn"]),
          nameAr: laniString(json["nameAr"]),
          priceIqd: unitPrice(json),
          stock: stock(json)
        )
      )
    }
    return products
  }

  private static func get(
    _ path: String,
    query: [String: String],
    token: String,
    lang: String
  ) async throws -> Any {
    guard var components = URLComponents(string: "https://api.lanicenter.com\(path)") else {
      throw LaniApiError(key: "err_generic")
    }
    if !query.isEmpty {
      components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
    }
    guard let url = components.url else { throw LaniApiError(key: "err_generic") }
    var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue(lang, forHTTPHeaderField: "Accept-Language")
    request.setValue("lanicenter-supplier-flutter", forHTTPHeaderField: "X-Client")
    request.setValue("LaniSupplier/1.0.47+52 (ios)", forHTTPHeaderField: "User-Agent")
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await URLSession.shared.data(for: request)
    } catch let error as URLError {
      if error.code == .timedOut { throw LaniApiError(key: "err_timeout") }
      throw LaniApiError(key: "err_network")
    } catch {
      throw LaniApiError(key: "err_network")
    }
    guard let http = response as? HTTPURLResponse else { throw LaniApiError(key: "err_network") }
    if http.statusCode == 401 || http.statusCode == 403 {
      throw LaniApiError(key: "err_unauthorized")
    }
    if [502, 503, 504, 520, 522, 523, 530].contains(http.statusCode) {
      throw LaniApiError(key: "err_network")
    }
    guard (200..<300).contains(http.statusCode) else { throw LaniApiError(key: "err_generic") }
    guard let json = try? JSONSerialization.jsonObject(with: data) else {
      throw LaniApiError(key: "err_generic")
    }
    return json
  }

  private static func canSell(role: String, fullAccess: Bool) -> Bool {
    if fullAccess || role == "SUPER_ADMIN" || role == "ADMIN" { return true }
    let lowered = role.lowercased()
    if lowered.contains("account") || lowered.contains("driver") { return false }
    if lowered.contains("stock") || lowered.contains("shelf") { return false }
    return true
  }

  private static func unitPrice(_ json: [String: Any]) -> Int {
    let parsed = tierPrices(json["priceTiers"])
    let price: Double
    if let first = parsed.first {
      price = first
    } else {
      let retail = laniDouble(json["retailPriceUsd"] ?? json["retailPrice"])
      let wholesale = laniDouble(json["wholesalePriceUsd"] ?? json["wholesalePrice"])
      let divider = laniDouble(json["dividerPriceUsd"] ?? json["dividerPrice"])
      if retail > 0 {
        price = retail
      } else if wholesale > 0 {
        price = wholesale
      } else {
        price = divider
      }
    }
    let rounded = Int(price.rounded())
    return rounded < 0 ? 0 : rounded
  }

  private static func tierPrices(_ raw: Any?) -> [Double] {
    guard let rows = raw as? [Any] else { return [] }
    var tiers: [(Int, Double)] = []
    var seen = Set<Int>()
    for item in rows {
      guard let row = item as? [String: Any] else { continue }
      let price = laniDouble(row["price"] ?? row["unitPrice"])
      if price <= 0 { continue }
      let moqRaw = laniInt(row["moq"] ?? row["minQty"] ?? row["qty"])
      let moq = moqRaw < 1 ? 1 : moqRaw
      if seen.contains(moq) { continue }
      seen.insert(moq)
      tiers.append((moq, price))
      if tiers.count >= 5 { break }
    }
    tiers.sort { $0.0 < $1.0 }
    return tiers.map(\.1)
  }

  private static func stock(_ json: [String: Any]) -> Int {
    if let variants = json["variants"] as? [Any], !variants.isEmpty {
      var sum = 0
      for item in variants {
        guard let row = item as? [String: Any] else { continue }
        let count = laniInt(row["stock"])
        if count > 0 { sum += count }
      }
      return sum
    }
    let suly = laniInt(json["stockSuly"] ?? json["stock"])
    let erbil = laniInt(json["stockErbil"])
    let combined = suly + erbil
    let total = combined > 0 ? combined : suly
    return total < 0 ? 0 : total
  }
}

func laniInt(_ value: Any?) -> Int {
  if let number = value as? NSNumber { return number.intValue }
  if let text = value as? String {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    return Int(trimmed) ?? Int(Double(trimmed) ?? 0)
  }
  return 0
}

func laniDouble(_ value: Any?) -> Double {
  if let number = value as? NSNumber { return number.doubleValue }
  if let text = value as? String { return Double(text) ?? 0 }
  return 0
}

func laniString(_ value: Any?) -> String {
  if let text = value as? String { return text }
  if let number = value as? NSNumber { return number.stringValue }
  return ""
}

struct LaniStaff {
  var name: String
  var sellerId: String
  var canSell: Bool
}

struct LaniStats {
  var products: Int
  var orders: Int
  var customers: Int
  var revenue: Double
}

struct LaniToday {
  var orders: Int
  var revenue: Double
  var pending: Int
}

struct LaniProduct: Identifiable, Equatable {
  var id: String
  var nameCkb: String
  var nameEn: String
  var nameAr: String
  var priceIqd: Int
  var stock: Int

  func name(lang: String) -> String {
    let primary: String
    let second: String
    let third: String
    switch lang {
    case "en":
      primary = nameEn
      second = nameCkb
      third = nameAr
    case "ar":
      primary = nameAr
      second = nameEn
      third = nameCkb
    default:
      primary = nameCkb
      second = nameEn
      third = nameAr
    }
    for value in [primary, second, third] {
      let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
      if !trimmed.isEmpty { return trimmed }
    }
    return ""
  }
}

struct LaniTicketLine: Identifiable, Equatable {
  var productId: String
  var name: String
  var unitIqd: Int
  var qty: Int
  var stock: Int
  var note: String

  var id: String { productId }
  var lineIqd: Int { unitIqd * qty }
  var outOfStock: Bool { stock <= 0 }
}

enum LaniOutbox {
  static func load(_ sellerId: String) -> [String: Any] {
    let key = "flutter.lani_counter_v1_\(sellerId)"
    guard let raw = UserDefaults.standard.string(forKey: key),
      let data = raw.data(using: .utf8),
      let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { return [:] }
    return object
  }

  static func save(_ sellerId: String, _ object: [String: Any]) {
    guard JSONSerialization.isValidJSONObject(object),
      let data = try? JSONSerialization.data(withJSONObject: object),
      let raw = String(data: data, encoding: .utf8)
    else { return }
    UserDefaults.standard.set(raw, forKey: "flutter.lani_counter_v1_\(sellerId)")
  }

  static func openDayId(_ sellerId: String) -> String? {
    let root = load(sellerId)
    guard let day = root["day"] as? [String: Any] else { return nil }
    if let closed = day["closedAt"] as? String, !closed.isEmpty { return nil }
    let id = laniString(day["id"]).trimmingCharacters(in: .whitespacesAndNewlines)
    return id.isEmpty ? nil : id
  }

  static func pendingCount(_ sellerId: String) -> Int {
    let sales = load(sellerId)["sales"] as? [Any] ?? []
    var count = 0
    for item in sales {
      guard let sale = item as? [String: Any] else { continue }
      let status = laniString(sale["status"])
      if status.isEmpty || status == "queued" { count += 1 }
    }
    return count
  }

  static func openDay(sellerId: String, cashIqd: Int, person: String, note: String) {
    var root = load(sellerId)
    let id = String(Int(Date().timeIntervalSince1970 * 1_000_000))
    root["day"] = [
      "id": id,
      "openedAt": isoNow(),
      "cashOpenIqd": cashIqd,
      "personName": person,
      "note": note,
    ]
    save(sellerId, root)
  }

  static func enqueue(
    sellerId: String,
    dayId: String,
    lines: [LaniTicketLine],
    method: String,
    customerName: String
  ) {
    var root = load(sellerId)
    var sales = root["sales"] as? [[String: Any]] ?? []
    if root["sales"] != nil && sales.isEmpty, let raw = root["sales"] as? [Any] {
      sales = raw.compactMap { $0 as? [String: Any] }
    }
    let total = lines.reduce(0) { $0 + $1.lineIqd }
    let id = String(Int(Date().timeIntervalSince1970 * 1_000_000))
    let sale: [String: Any] = [
      "id": id,
      "dayId": dayId,
      "lines": lines.map { line in
        [
          "productId": line.productId,
          "name": line.name,
          "unitIqd": line.unitIqd,
          "qty": line.qty,
          "stock": line.stock,
          "note": line.note,
        ]
      },
      "totalIqd": total,
      "at": isoNow(),
      "status": "queued",
      "method": method,
      "customerName": customerName,
      "note": "",
    ]
    sales.append(sale)
    root["sales"] = sales
    save(sellerId, root)
  }

  private static func isoNow() -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.string(from: Date())
  }
}

@MainActor
final class LaniSupplierModel: ObservableObject {
  @Published var lang: String
  @Published var showCounter = false
  @Published var loadingHub = true
  @Published var hubError: String?
  @Published var name = ""
  @Published var sellerId = "local"
  @Published var canSell = true
  @Published var stats: LaniStats?
  @Published var today: LaniToday?
  @Published var todayError: String?
  @Published var loadingCatalog = false
  @Published var catalogError: String?
  @Published var products: [LaniProduct] = []
  @Published var query = ""
  @Published var lines: [LaniTicketLine] = []
  @Published var dayId: String?
  @Published var pending = 0
  @Published var queuedNotice = false
  @Published var payOpen = false
  @Published var payMethod = "cash"
  @Published var customerName = ""
  @Published var busy = false
  @Published var openCash = ""
  @Published var openPerson = ""
  @Published var openNote = ""
  @Published var openError = ""

  var rtl: Bool { lang == "ckb" || lang == "ar" || lang == "bad" }

  var totalIqd: Int { lines.reduce(0) { $0 + $1.lineIqd } }

  var payBlocked: Bool { lines.isEmpty || lines.contains(where: \.outOfStock) }

  var canConfirmPay: Bool {
    if busy || payBlocked || dayId == nil { return false }
    if payMethod == "debt" && customerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      return false
    }
    return true
  }

  var matches: [LaniProduct] {
    let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if needle.isEmpty { return [] }
    return products.filter { product in
      let blob = "\(product.nameCkb) \(product.nameEn) \(product.nameAr)".lowercased()
      return blob.contains(needle)
    }.prefix(30).map { $0 }
  }

  init() {
    let stored = UserDefaults.standard.string(forKey: "flutter.sysLang") ?? "ckb"
    switch stored {
    case "en", "ckb", "bad", "ar":
      lang = stored
    default:
      lang = "ckb"
    }
  }

  func t(_ key: String) -> String { LaniCopy.text(key, lang) }

  func loadHub() async {
    loadingHub = stats == nil
    hubError = nil
    guard let token = LaniSession.token() else {
      hubError = "err_unauthorized"
      loadingHub = false
      return
    }
    do {
      let staff = try await LaniApi.me(token: token, lang: lang)
      name = staff.name
      sellerId = staff.sellerId
      canSell = staff.canSell
      if openPerson.isEmpty { openPerson = staff.name }
      stats = try await LaniApi.dashboard(token: token, lang: lang)
      do {
        today = try await LaniApi.today(token: token, lang: lang)
        todayError = nil
      } catch let error as LaniApiError {
        today = nil
        todayError = error.key
      } catch {
        today = nil
        todayError = "err_generic"
      }
      refreshQueue()
      loadingHub = false
    } catch let error as LaniApiError {
      hubError = error.key
      loadingHub = false
    } catch {
      hubError = "err_generic"
      loadingHub = false
    }
  }

  func loadCatalog() async {
    catalogError = nil
    if products.isEmpty { loadingCatalog = true }
    guard let token = LaniSession.token() else {
      catalogError = "err_unauthorized"
      loadingCatalog = false
      return
    }
    do {
      products = try await LaniApi.products(token: token, lang: lang)
      loadingCatalog = false
    } catch let error as LaniApiError {
      if products.isEmpty { catalogError = error.key == "err_generic" ? "counter_load_failed" : error.key }
      loadingCatalog = false
    } catch {
      if products.isEmpty { catalogError = "counter_load_failed" }
      loadingCatalog = false
    }
  }

  func refreshQueue() {
    dayId = LaniOutbox.openDayId(sellerId)
    pending = LaniOutbox.pendingCount(sellerId)
  }

  func openDay() {
    let person = openPerson.trimmingCharacters(in: .whitespacesAndNewlines)
    if person.isEmpty {
      openError = "name"
      return
    }
    let cash = Int(openCash.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
    LaniOutbox.openDay(
      sellerId: sellerId,
      cashIqd: cash,
      person: person,
      note: openNote.trimmingCharacters(in: .whitespacesAndNewlines)
    )
    openError = ""
    refreshQueue()
  }

  func add(_ product: LaniProduct) {
    let available = max(product.stock, 0)
    let label = product.name(lang: lang)
    if let index = lines.firstIndex(where: { $0.productId == product.id }) {
      if lines[index].qty + 1 > available { return }
      lines[index].qty += 1
      lines[index].stock = available
      return
    }
    if available <= 0 {
      lines.append(
        LaniTicketLine(
          productId: product.id,
          name: label,
          unitIqd: product.priceIqd,
          qty: 1,
          stock: 0,
          note: ""
        )
      )
      return
    }
    lines.append(
      LaniTicketLine(
        productId: product.id,
        name: label,
        unitIqd: product.priceIqd,
        qty: 1,
        stock: available,
        note: ""
      )
    )
  }

  func setQty(_ productId: String, _ qty: Int) {
    guard let index = lines.firstIndex(where: { $0.productId == productId }) else { return }
    if qty <= 0 {
      lines.remove(at: index)
    } else if qty <= lines[index].stock {
      lines[index].qty = qty
    }
  }

  func confirmPay() {
    guard canConfirmPay, let dayId else { return }
    busy = true
    let customer = payMethod == "debt"
      ? customerName.trimmingCharacters(in: .whitespacesAndNewlines)
      : ""
    LaniOutbox.enqueue(
      sellerId: sellerId,
      dayId: dayId,
      lines: lines,
      method: payMethod,
      customerName: customer
    )
    for line in lines {
      guard let index = products.firstIndex(where: { $0.id == line.productId }) else { continue }
      let left = products[index].stock - line.qty
      products[index].stock = left < 0 ? 0 : left
    }
    lines = []
    customerName = ""
    payMethod = "cash"
    payOpen = false
    queuedNotice = true
    busy = false
    refreshQueue()
  }
}
