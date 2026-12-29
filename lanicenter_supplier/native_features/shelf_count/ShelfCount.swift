import Foundation

// Port of shelf count: count_screen.dart, stock_movement.dart, CounterNotifier.recordCount.

enum CounterRole: String, Equatable {
    case owner
    case counter
    case shelf
    case driver
    case books

    var canCount: Bool { self == .owner || self == .shelf }
}

struct CounterProduct: Equatable {
    var id: String
    var nameCkb: String
    var nameEn: String
    var nameAr: String
    var priceIqd: Int
    var stock: Int

    func nameFor(_ lang: String) -> String {
        if lang == "en" {
            let english = nameEn.trimmingCharacters(in: .whitespacesAndNewlines)
            if !english.isEmpty { return english }
        }
        if lang == "ar" {
            let arabic = nameAr.trimmingCharacters(in: .whitespacesAndNewlines)
            if !arabic.isEmpty { return arabic }
        }
        let sorani = nameCkb.trimmingCharacters(in: .whitespacesAndNewlines)
        if !sorani.isEmpty { return sorani }
        let english = nameEn.trimmingCharacters(in: .whitespacesAndNewlines)
        if !english.isEmpty { return english }
        return nameAr.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func toJson() -> [String: Any] {
        [
            "id": id,
            "nameCkb": nameCkb,
            "nameEn": nameEn,
            "nameAr": nameAr,
            "priceIqd": priceIqd,
            "stock": stock,
        ]
    }

    static func fromJson(_ json: [String: Any]) -> CounterProduct {
        CounterProduct(
            id: ShelfJson.string(json["id"]),
            nameCkb: ShelfJson.string(json["nameCkb"]),
            nameEn: ShelfJson.string(json["nameEn"]),
            nameAr: ShelfJson.string(json["nameAr"]),
            priceIqd: ShelfJson.roundInt(json["priceIqd"]),
            stock: ShelfJson.roundInt(json["stock"])
        )
    }
}

struct StockMovement: Equatable {
    var id: String
    var productId: String
    var name: String
    var previous: Int
    var counted: Int
    var at: Date
    var reason: String = "Counter Check"
    var status: String = "queued"

    var difference: Int { counted - previous }

    func toJson() -> [String: Any] {
        [
            "id": id,
            "productId": productId,
            "name": name,
            "previous": previous,
            "counted": counted,
            "difference": difference,
            "reason": reason,
            "at": ShelfJson.iso(at),
            "status": status,
        ]
    }

    static func fromJson(_ json: [String: Any]) -> StockMovement {
        StockMovement(
            id: ShelfJson.string(json["id"]),
            productId: ShelfJson.string(json["productId"]),
            name: ShelfJson.string(json["name"]),
            previous: ShelfJson.roundInt(json["previous"]),
            counted: ShelfJson.roundInt(json["counted"]),
            at: ShelfJson.date(json["at"]),
            reason: ShelfJson.missing(json["reason"]) ? "Counter Check" : ShelfJson.string(json["reason"]),
            status: ShelfJson.missing(json["status"]) ? "queued" : ShelfJson.string(json["status"])
        )
    }
}

struct ShelfCountState: Equatable {
    var ready = false
    var loadingCatalog = false
    var busy = false
    var error = ""
    var notice = ""
    var query = ""
    var products: [CounterProduct] = []
    var role: CounterRole = .counter

    var visible: [CounterProduct] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(with: ShelfJson.fold)
        if q.isEmpty { return Array(products.prefix(12)) }
        return Array(products.filter { product in
            let blob = "\(product.nameCkb) \(product.nameEn) \(product.nameAr)"
                .lowercased(with: ShelfJson.fold)
            return blob.contains(q)
        }.prefix(30))
    }
}

enum ShelfPhase: Equatable {
    case loading
    case locked
    case failed
    case empty
    case list

    static let skeletonRows = 6
}

struct CountPad: Equatable {
    static let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "c", "0"]
    static let maxDigits = 6
    static let reason = "Counter Check"

    var digits = ""
    var saving = false

    mutating func tap(_ key: String) {
        if key == "c" {
            digits = ""
        } else if digits.count < CountPad.maxDigits {
            digits += key
        }
    }

    var counted: Int? { Int(digits) }

    var ready: Bool { counted != nil && !saving }

    var display: String { digits.isEmpty ? "0" : digits }

    mutating func beginConfirm() -> Int? {
        guard let counted, !saving else { return nil }
        saving = true
        return counted
    }
}

func counterRoleOf(_ user: [String: Any]?) -> CounterRole {
    guard let user else { return .counter }
    let role = ShelfJson.string(user["role"])
    let fullAccess = ShelfJson.bool(user["fullAccess"]) || role == "SUPER_ADMIN"
    let canAdmin = role == "SUPER_ADMIN" || role == "ADMIN"
    if canAdmin || fullAccess { return .owner }
    let lowered = role.lowercased(with: ShelfJson.fold)
    if lowered.contains("account") { return .books }
    if lowered.contains("driver") { return .driver }
    if lowered.contains("stock") || lowered.contains("shelf") { return .shelf }
    return .counter
}

func shelfSellerId(_ user: [String: Any]?) -> String {
    let seller = ShelfJson.optionalString(user?["sellerId"])
    let id = ShelfJson.optionalString(user?["id"])
    let picked = (seller ?? id ?? "local").trimmingCharacters(in: .whitespacesAndNewlines)
    return picked.isEmpty ? "local" : picked
}

func shelfPhase(_ state: ShelfCountState) -> ShelfPhase {
    if !state.ready || (state.loadingCatalog && state.products.isEmpty) { return .loading }
    if state.role != .owner && state.role != .shelf { return .locked }
    if !state.error.isEmpty && state.products.isEmpty { return .failed }
    if state.visible.isEmpty { return .empty }
    return .list
}

final class ShelfCount {
    static let route = "/counter/shelf"
    static let productsPath = "/api/products"
    static let productsQuery: [String: String] = [
        "lite": "1",
        "page": "1",
        "pageSize": "500",
        "sort": "name:asc",
    ]
    static let storagePrefix = "flutter.lani_counter_v1_"

    let sellerId: String
    let baseURL: String
    private(set) var state: ShelfCountState
    var onChange: (() -> Void)?

    init(user: [String: Any]?, baseURL: String = "https://api.lanicenter.com") {
        sellerId = shelfSellerId(user)
        var trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        self.baseURL = trimmed.isEmpty ? "https://api.lanicenter.com" : trimmed
        var initial = ShelfCountState()
        initial.role = counterRoleOf(user)
        state = initial
    }

    var phase: ShelfPhase { shelfPhase(state) }

    var showsSavedNotice: Bool { phase == .list && state.notice == "counted" }

    func text(_ key: String, lang: String) -> String {
        ShelfCopy.tr(key, lang: lang)
    }

    func shelfLine(stock: Int, lang: String) -> String {
        "\(text("counter_on_shelf", lang: lang)) \(stock)"
    }

    func boot() {
        state.products = ShelfDisk.catalog(sellerId)
        state.ready = true
        publish()
    }

    func start(token: String, lang: String) async {
        boot()
        await refreshCatalog(token: token, lang: lang)
    }

    func setQuery(_ value: String) {
        state.query = value
        publish()
    }

    func setBusy(_ value: Bool) {
        state.busy = value
        publish()
    }

    func refreshCatalog(token: String, lang: String) async {
        state.loadingCatalog = true
        state.error = ""
        publish()
        do {
            let json = try await ShelfHttp.get(
                baseURL: baseURL,
                path: ShelfCount.productsPath,
                query: ShelfCount.productsQuery,
                token: token,
                lang: lang
            )
            let products = ShelfJson.products(json)
            state.loadingCatalog = false
            state.products = products
            ShelfDisk.writeCatalog(sellerId, products)
        } catch let error as ShelfHttpError {
            state.loadingCatalog = false
            state.error = state.products.isEmpty ? error.message : ""
        } catch {
            state.loadingCatalog = false
            state.error = state.products.isEmpty ? ShelfCopy.fallback("err_generic") : ""
        }
        publish()
    }

    func recordCount(product: CounterProduct, counted: Int, lang: String) {
        if state.busy || counted < 0 { return }
        let movement = StockMovement(
            id: ShelfJson.nowId(),
            productId: product.id,
            name: product.nameFor(lang),
            previous: product.stock,
            counted: counted,
            at: Date()
        )
        var products = state.products
        if let index = products.firstIndex(where: { $0.id == product.id }) {
            products[index] = CounterProduct(
                id: product.id,
                nameCkb: product.nameCkb,
                nameEn: product.nameEn,
                nameAr: product.nameAr,
                priceIqd: product.priceIqd,
                stock: counted
            )
        }
        state.products = products
        state.notice = "counted"
        ShelfDisk.addMovement(sellerId, movement, catalog: products)
        publish()
    }

    func confirm(pad: inout CountPad, product: CounterProduct, lang: String) -> Bool {
        guard let counted = pad.beginConfirm() else { return false }
        recordCount(product: product, counted: counted, lang: lang)
        return true
    }

    func pendingMovements() -> [StockMovement] {
        ShelfDisk.movements(sellerId).filter { $0.status == "queued" }
    }

    func removeSyncedMovements(_ ids: [String]) {
        ShelfDisk.removeMovements(sellerId, ids: ids)
    }

    private func publish() { onChange?() }
}

enum ShelfCopy {
    static func tr(_ key: String, lang: String) -> String {
        let code = shelfLang(lang)
        return table[code]?[key] ?? table["en"]?[key] ?? key
    }

    static func fallback(_ key: String) -> String {
        errors[key] ?? key
    }

    private static func shelfLang(_ raw: String) -> String {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(with: ShelfJson.fold) {
        case "en":
            return "en"
        case "ar":
            return "ar"
        case "bad", "badini", "bahdini":
            return "bad"
        default:
            return "ckb"
        }
    }

    static let errors = [
        "err_network": "Network problem. Please try again.",
        "err_timeout": "The server took too long. Please try again.",
        "err_unauthorized": "Please sign in again.",
        "err_forbidden": "You do not have permission for this action.",
        "err_not_found": "This could not be found. Try again later.",
        "err_generic": "Something went wrong. Try again.",
        "err_payload_too_large": "Image is too large for upload. Try a smaller photo or fewer images.",
    ]

    private static let table: [String: [String: String]] = [
        "en": [
            "counter_shelf": "Shelf count",
            "counter_shelf_only": "This screen is for the shelf or the owner.",
            "counter_search": "Search products",
            "counter_search_empty": "No product matches that search.",
            "counter_on_shelf": "On the shelf",
            "counter_count_saved": "The count is saved and waiting to send.",
            "counter_count_confirm": "Save count",
            "counter_load_failed": "The product list did not load.",
            "retry": "Retry",
        ],
        "ckb": [
            "counter_shelf": "ژماردنی ڕەفە",
            "counter_shelf_only": "ئەم پەڕەیە بۆ کەسی ڕەفە یان خاوەنە.",
            "counter_search": "گەڕان لە کاڵاکان",
            "counter_search_empty": "ھیچ کاڵایەک بەم گەڕانە نەدۆزرایەوە.",
            "counter_on_shelf": "لەسەر ڕەفە",
            "counter_count_saved": "ژماردنەکە تۆمار کرا و چاوەڕێی ناردنە.",
            "counter_count_confirm": "ژماردنەکە تۆمار بکە",
            "counter_load_failed": "لیستی کاڵاکان نەھات.",
            "retry": "ھەوڵ بدەرەوە",
        ],
        "bad": [
            "counter_shelf": "ژمێرینا ڕەفێ",
            "counter_shelf_only": "ئەڤ شاشە بو ڕەفێ یان خاوەنی یە.",
            "counter_search": "گەڕیان د کاڵایان",
            "counter_search_empty": "چ کاڵا ب ڤێ گەڕیانێ نەھاتنە دیتن.",
            "counter_on_shelf": "ل سەر ڕەفێ",
            "counter_count_saved": "ژمێرین ھاتە تۆمارکرن و چاڤەڕێیا ھنارتنێ یە.",
            "counter_count_confirm": "ژمێرینێ تۆمار بکە",
            "counter_load_failed": "لیستا کاڵایان نەھات.",
            "retry": "ھەوڵ بدەرەوە",
        ],
        "ar": [
            "counter_shelf": "عد الرف",
            "counter_shelf_only": "هذه الشاشة للرف أو للمالك.",
            "counter_search": "ابحث عن المنتجات",
            "counter_search_empty": "لا يوجد منتج يطابق البحث.",
            "counter_on_shelf": "على الرف",
            "counter_count_saved": "تم حفظ العد وهو بانتظار الإرسال.",
            "counter_count_confirm": "حفظ العد",
            "counter_load_failed": "تعذر تحميل قائمة المنتجات.",
            "retry": "إعادة المحاولة",
        ],
    ]
}

private enum ShelfJson {
    static let fold = Locale(identifier: "en_US_POSIX")

    static func missing(_ value: Any?) -> Bool {
        value == nil || value is NSNull
    }

    static func bool(_ value: Any?) -> Bool {
        guard let value, isBool(value) else { return false }
        return (value as? NSNumber)?.boolValue == true
    }

    static func string(_ value: Any?) -> String {
        guard let value, !(value is NSNull) else { return "" }
        if let text = value as? String { return text }
        if isBool(value) { return (value as? NSNumber)?.boolValue == true ? "true" : "false" }
        if let number = value as? NSNumber { return number.stringValue }
        return ""
    }

    static func optionalString(_ value: Any?) -> String? {
        if missing(value) { return nil }
        return string(value)
    }

    static func double(_ value: Any?) -> Double {
        guard let value, !(value is NSNull), !isBool(value) else { return 0 }
        if let number = value as? NSNumber { return number.doubleValue }
        if let text = value as? String {
            return Double(text.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        }
        return 0
    }

    static func truncInt(_ value: Any?) -> Int {
        guard let value, !(value is NSNull), !isBool(value) else { return 0 }
        if let number = value as? NSNumber { return clamp(number.doubleValue.rounded(.towardZero)) }
        if let text = value as? String { return Int(text) ?? 0 }
        return 0
    }

    static func roundInt(_ value: Any?) -> Int {
        guard let value, !(value is NSNull), !isBool(value) else { return 0 }
        if let number = value as? NSNumber { return clamp(number.doubleValue.rounded()) }
        if let text = value as? String { return Int(text) ?? 0 }
        return 0
    }

    static func roundPrice(_ value: Double) -> Int {
        let rounded = clamp(value.rounded())
        return rounded < 0 ? 0 : rounded
    }

    static func present(_ row: [String: Any], _ keys: String...) -> Any? {
        for key in keys {
            if let value = row[key], !(value is NSNull) { return value }
        }
        return nil
    }

    static func products(_ json: Any) -> [CounterProduct] {
        let rows: [Any]
        if let list = json as? [Any] {
            rows = list
        } else if let map = json as? [String: Any], let items = map["items"] as? [Any] {
            rows = items
        } else {
            rows = []
        }
        return rows.compactMap { row in
            guard let map = row as? [String: Any] else { return nil }
            return product(map)
        }
    }

    static func nowId() -> String {
        let micros = (Date().timeIntervalSince1970 * 1_000_000).rounded()
        return String(clamp64(micros))
    }

    static func iso(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let parts = calendar.dateComponents(
            [.year, .month, .day, .hour, .minute, .second, .nanosecond],
            from: date
        )
        let micro = (parts.nanosecond ?? 0) / 1000
        return String(
            format: "%04d-%02d-%02dT%02d:%02d:%02d.%06d",
            parts.year ?? 0,
            parts.month ?? 1,
            parts.day ?? 1,
            parts.hour ?? 0,
            parts.minute ?? 0,
            parts.second ?? 0,
            micro
        )
    }

    static func date(_ value: Any?) -> Date {
        let text = string(value)
        if text.isEmpty || text == "null" { return Date() }
        return parseDate(text) ?? Date()
    }

    private static func product(_ json: [String: Any]) -> CounterProduct? {
        let sku = string(json["sku"]).trimmingCharacters(in: .whitespacesAndNewlines)
        let idRaw = string(json["id"]).trimmingCharacters(in: .whitespacesAndNewlines)
        let id = sku.isEmpty ? idRaw : sku
        if id.isEmpty { return nil }
        var tiers = tiersFrom(json["priceTiers"])
        if tiers.isEmpty {
            let retail = double(present(json, "retailPriceUsd", "retailPrice"))
            let wholesale = double(present(json, "wholesalePriceUsd", "wholesalePrice"))
            let divider = double(present(json, "dividerPriceUsd", "dividerPrice"))
            if retail > 0 { tiers.append(Tier(moq: 1, price: retail)) }
            if wholesale > 0 {
                var moq = truncInt(json["wholesaleMoq"])
                if moq < 1 { moq = 1 }
                tiers.append(Tier(moq: moq, price: wholesale))
            }
            if divider > 0 {
                var moq = truncInt(json["dividerMoq"])
                if moq < 1 { moq = 1 }
                tiers.append(Tier(moq: moq, price: divider))
            }
        }
        let price = tiers.isEmpty ? 0 : roundPrice(tiers[0].price)
        let stockRaw = stock(json)
        return CounterProduct(
            id: id,
            nameCkb: string(json["nameCkb"]),
            nameEn: string(json["nameEn"]),
            nameAr: string(json["nameAr"]),
            priceIqd: price,
            stock: stockRaw < 0 ? 0 : stockRaw
        )
    }

    private struct Tier {
        var moq: Int
        var price: Double
    }

    private static func tiersFrom(_ raw: Any?) -> [Tier] {
        guard let rows = raw as? [Any] else { return [] }
        var out: [Tier] = []
        var seen = Set<Int>()
        for item in rows {
            guard let row = item as? [String: Any] else { continue }
            let price = double(present(row, "price", "unitPrice"))
            if price <= 0 { continue }
            var moq = truncInt(present(row, "moq", "minQty", "qty"))
            if moq < 1 { moq = 1 }
            if seen.contains(moq) { continue }
            seen.insert(moq)
            out.append(Tier(moq: moq, price: price))
            if out.count >= 5 { break }
        }
        out.sort { $0.moq < $1.moq }
        return out
    }

    private static func stock(_ json: [String: Any]) -> Int {
        if let variants = json["variants"] as? [Any], !variants.isEmpty {
            var sum = 0
            for item in variants {
                guard let row = item as? [String: Any] else { continue }
                let count = truncInt(row["stock"])
                sum += count < 0 ? 0 : count
            }
            return sum
        }
        let suly = truncInt(present(json, "stockSuly", "stock"))
        let erbil = truncInt(json["stockErbil"])
        let combined = suly + erbil
        return combined > 0 ? combined : suly
    }

    private static func isBool(_ value: Any) -> Bool {
        guard let number = value as? NSNumber else { return false }
        return CFGetTypeID(number) == CFBooleanGetTypeID()
    }

    private static func clamp(_ value: Double) -> Int {
        if value.isNaN || value.isInfinite { return 0 }
        if value >= Double(Int.max) { return Int.max }
        if value <= Double(Int.min) { return Int.min }
        return Int(value)
    }

    private static func clamp64(_ value: Double) -> Int64 {
        if value.isNaN || value.isInfinite { return 0 }
        if value >= Double(Int64.max) { return Int64.max }
        if value <= Double(Int64.min) { return Int64.min }
        return Int64(value)
    }

    private static func parseDate(_ text: String) -> Date? {
        let pattern = #"^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2}):(\d{2})(?:\.(\d{1,9}))?(Z|[+-]\d{2}:?\d{2})?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range) else { return nil }
        func group(_ index: Int) -> String? {
            let hit = match.range(at: index)
            guard hit.location != NSNotFound, let span = Range(hit, in: text) else { return nil }
            return String(text[span])
        }
        guard
            let year = Int(group(1) ?? ""),
            let month = Int(group(2) ?? ""),
            let day = Int(group(3) ?? ""),
            let hour = Int(group(4) ?? ""),
            let minute = Int(group(5) ?? ""),
            let second = Int(group(6) ?? "")
        else { return nil }
        var nano = 0
        if let fraction = group(7) {
            let padded = (fraction + "000000000").prefix(9)
            nano = Int(padded) ?? 0
        }
        var calendar = Calendar(identifier: .gregorian)
        if let zone = group(8) {
            if zone == "Z" {
                calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
            } else if let parsed = TimeZone(isoOffset: zone) {
                calendar.timeZone = parsed
            } else {
                calendar.timeZone = .current
            }
        } else {
            calendar.timeZone = .current
        }
        var parts = DateComponents()
        parts.year = year
        parts.month = month
        parts.day = day
        parts.hour = hour
        parts.minute = minute
        parts.second = second
        parts.nanosecond = nano
        return calendar.date(from: parts)
    }
}

private extension TimeZone {
    init?(isoOffset: String) {
        var raw = isoOffset
        if raw.count == 5, let split = raw.index(raw.startIndex, offsetBy: 3, limitedBy: raw.endIndex) {
            raw.insert(":", at: split)
        }
        guard let sign = raw.first, sign == "+" || sign == "-" else { return nil }
        let bits = raw.dropFirst().split(separator: ":")
        guard bits.count == 2, let hours = Int(bits[0]), let minutes = Int(bits[1]) else { return nil }
        let seconds = (sign == "-" ? -1 : 1) * (hours * 3600 + minutes * 60)
        self.init(secondsFromGMT: seconds)
    }
}

private enum ShelfDisk {
    static func load(_ sellerId: String) -> [String: Any] {
        let key = ShelfCount.storagePrefix + sellerId
        guard
            let raw = UserDefaults.standard.string(forKey: key),
            let data = raw.data(using: .utf8),
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return [:] }
        return object
    }

    static func save(_ sellerId: String, _ object: [String: Any]) {
        guard
            JSONSerialization.isValidJSONObject(object),
            let data = try? JSONSerialization.data(withJSONObject: object),
            let raw = String(data: data, encoding: .utf8)
        else { return }
        UserDefaults.standard.set(raw, forKey: ShelfCount.storagePrefix + sellerId)
    }

    static func catalog(_ sellerId: String) -> [CounterProduct] {
        guard let raw = load(sellerId)["catalog"] as? [Any] else { return [] }
        return raw.compactMap { item in
            guard let map = item as? [String: Any] else { return nil }
            return CounterProduct.fromJson(map)
        }
    }

    static func writeCatalog(_ sellerId: String, _ products: [CounterProduct]) {
        var root = load(sellerId)
        root["catalog"] = products.map { $0.toJson() }
        save(sellerId, root)
    }

    static func movements(_ sellerId: String) -> [StockMovement] {
        rawMovements(load(sellerId)).map(StockMovement.fromJson)
    }

    static func addMovement(_ sellerId: String, _ movement: StockMovement, catalog products: [CounterProduct]) {
        var root = load(sellerId)
        var rows = rawMovements(root).filter { ShelfJson.string($0["id"]) != movement.id }
        rows.append(movement.toJson())
        root["movements"] = rows
        root["catalog"] = products.map { $0.toJson() }
        save(sellerId, root)
    }

    static func removeMovements(_ sellerId: String, ids: [String]) {
        let done = Set(ids)
        if done.isEmpty { return }
        var root = load(sellerId)
        root["movements"] = rawMovements(root).filter { !done.contains(ShelfJson.string($0["id"])) }
        save(sellerId, root)
    }

    private static func rawMovements(_ root: [String: Any]) -> [[String: Any]] {
        guard let raw = root["movements"] as? [Any] else { return [] }
        return raw.compactMap { $0 as? [String: Any] }
    }
}

private struct ShelfHttpError: Error {
    var message: String
}

private enum ShelfHttp {
    static func get(
        baseURL: String,
        path: String,
        query: [String: String],
        token: String,
        lang: String
    ) async throws -> Any {
        var attempt = 0
        while true {
            let fetch = await once(baseURL: baseURL, path: path, query: query, token: token, lang: lang)
            switch fetch {
            case .json(let json):
                return json
            case .failed(let status, let data, let retryAfter, let timedOut, let network):
                let max = status == 429 ? 2 : 3
                let transient = timedOut || network || status == 408 || status == 429 || (status ?? 0) >= 500
                if transient && attempt < max {
                    let nanos = waitNanos(status: status, attempt: attempt, retryAfter: retryAfter)
                    attempt += 1
                    do {
                        try await Task.sleep(nanoseconds: nanos)
                    } catch {
                        throw ShelfHttpError(message: message(status: nil, data: nil, timedOut: false, network: false))
                    }
                    continue
                }
                throw ShelfHttpError(message: message(status: status, data: data, timedOut: timedOut, network: network))
            }
        }
    }

    private enum Fetch {
        case json(Any)
        case failed(status: Int?, data: Data, retryAfter: String?, timedOut: Bool, network: Bool)
    }

    private static func once(
        baseURL: String,
        path: String,
        query: [String: String],
        token: String,
        lang: String
    ) async -> Fetch {
        guard var components = URLComponents(string: baseURL + path) else {
            return .failed(status: nil, data: Data(), retryAfter: nil, timedOut: false, network: true)
        }
        if !query.isEmpty {
            components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        guard let url = components.url else {
            return .failed(status: nil, data: Data(), retryAfter: nil, timedOut: false, network: true)
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
        request.httpMethod = "GET"
        let language = lang.trimmingCharacters(in: .whitespacesAndNewlines)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(language.isEmpty ? "ckb" : language, forHTTPHeaderField: "Accept-Language")
        request.setValue("lanicenter-supplier-flutter", forHTTPHeaderField: "X-Client")
        request.setValue("LaniSupplier/1.0.47+52 (ios)", forHTTPHeaderField: "User-Agent")
        if !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return .failed(status: nil, data: data, retryAfter: nil, timedOut: false, network: true)
            }
            if (200..<300).contains(http.statusCode) {
                guard !data.isEmpty, let json = try? JSONSerialization.jsonObject(with: data) else {
                    return .failed(status: http.statusCode, data: data, retryAfter: nil, timedOut: false, network: false)
                }
                return .json(json)
            }
            let retry = http.value(forHTTPHeaderField: "Retry-After")
            return .failed(status: http.statusCode, data: data, retryAfter: retry, timedOut: false, network: false)
        } catch let error as URLError {
            let timedOut = error.code == .timedOut
            return .failed(status: nil, data: Data(), retryAfter: nil, timedOut: timedOut, network: !timedOut)
        } catch {
            return .failed(status: nil, data: Data(), retryAfter: nil, timedOut: false, network: true)
        }
    }

    private static func waitNanos(status: Int?, attempt: Int, retryAfter: String?) -> UInt64 {
        if status == 429 {
            if let seconds = Int(retryAfter ?? ""), seconds > 0 {
                let ms = min(8000, max(800, seconds * 1000))
                return UInt64(ms) * 1_000_000
            }
            return UInt64(1200 * (attempt + 1)) * 1_000_000
        }
        return UInt64(450 * (attempt + 1)) * 1_000_000
    }

    private static func message(status: Int?, data: Data?, timedOut: Bool, network: Bool) -> String {
        var key = ""
        var serverMsg = ""
        if let data, !data.isEmpty {
            if let json = try? JSONSerialization.jsonObject(with: data) {
                if let map = json as? [String: Any] {
                    key = ShelfJson.string(map["errorKey"])
                    let err = ShelfJson.string(map["error"])
                    let msg = ShelfJson.string(map["message"])
                    serverMsg = !err.isEmpty ? err : msg
                } else if let text = json as? String {
                    serverMsg = text.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            } else if let text = String(data: data, encoding: .utf8) {
                serverMsg = text.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        if status == 413 || serverMsg.lowercased().contains("too large") {
            return ShelfCopy.fallback("err_payload_too_large")
        }
        if !key.isEmpty {
            let localized = ShelfCopy.fallback(key)
            if localized != key { return localized }
            if !serverMsg.isEmpty { return serverMsg }
        }
        if status == 401 { return ShelfCopy.fallback("err_unauthorized") }
        if status == 403 {
            if !serverMsg.isEmpty { return serverMsg }
            return ShelfCopy.fallback("err_forbidden")
        }
        if status == 404 { return ShelfCopy.fallback("err_not_found") }
        if let status, [502, 503, 504, 520, 522, 523, 530].contains(status) {
            return ShelfCopy.fallback("err_network")
        }
        if timedOut { return ShelfCopy.fallback("err_timeout") }
        if network { return ShelfCopy.fallback("err_network") }
        if !serverMsg.isEmpty {
            if looksTechnical(serverMsg) { return ShelfCopy.fallback("err_generic") }
            return serverMsg
        }
        return ShelfCopy.fallback("err_generic")
    }

    private static func looksTechnical(_ message: String) -> Bool {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.caseInsensitiveCompare("Not Found") == .orderedSame { return true }
        let pattern = "DioException|SocketException|HttpException|XMLHttpRequest|<html"
        return message.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }
}
