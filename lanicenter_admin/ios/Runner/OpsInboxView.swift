import Security
import SwiftUI
import UIKit

private let opsRose = Color(red: 225.0 / 255.0, green: 29.0 / 255.0, blue: 72.0 / 255.0)
private let opsCanvas = Color(red: 242.0 / 255.0, green: 242.0 / 255.0, blue: 247.0 / 255.0)
private let opsInk = Color(red: 28.0 / 255.0, green: 25.0 / 255.0, blue: 23.0 / 255.0)
private let opsMuted = Color(red: 87.0 / 255.0, green: 83.0 / 255.0, blue: 78.0 / 255.0)
private let opsRoseUI = UIColor(red: 225.0 / 255.0, green: 29.0 / 255.0, blue: 72.0 / 255.0, alpha: 1)
private let opsPageSize = 40

private enum OpsLang: String {
  case en, ckb, bad, ar

  var rtl: Bool { self != .en }

  static func current() -> OpsLang {
    let raw = UserDefaults.standard.string(forKey: "flutter.adminSysLang")?
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .lowercased() ?? "ckb"
    switch raw {
    case "en": return .en
    case "ar": return .ar
    case "bad", "badini", "bahdini": return .bad
    default: return .ckb
    }
  }
}

private struct OpsCopy {
  let lang: OpsLang
  private let table: [String: String]

  static func current() -> OpsCopy {
    let lang = OpsLang.current()
    return OpsCopy(lang: lang, table: tables[lang] ?? tables[.ckb] ?? [:])
  }

  func t(_ key: String) -> String { table[key] ?? key }

  func statusLabel(_ raw: String) -> String {
    switch raw {
    case "OPEN": return t("svc_status_open")
    case "TRIAGED": return t("svc_status_triaged")
    case "RESOLVED": return t("svc_status_resolved")
    case "CLOSED": return t("svc_status_closed")
    case "": return t("all")
    default: return raw
    }
  }

  func sourceLabel(_ raw: String) -> String {
    switch raw {
    case "BUYER": return t("svc_source_buyer")
    case "SUPPLIER": return t("svc_source_supplier")
    case "SYSTEM": return t("svc_source_system")
    case "OPERATOR": return t("svc_source_operator")
    case "": return t("all")
    default: return raw
    }
  }

  private static let tables: [OpsLang: [String: String]] = [
    .en: [
      "all": "All",
      "search": "Search",
      "status": "Status",
      "back": "Back",
      "phone": "Phone",
      "retry": "Retry",
      "prev_page": "Previous",
      "next_page": "Next",
      "ops_inbox": "OPS inbox",
      "ops_inbox_empty": "Buyer and seller reports show up here.",
      "ops_inbox_empty_filtered": "No reports match this filter.",
      "ops_inbox_show_all": "Show every report",
      "services_search_hint": "Phone, error key, or event kind",
      "svc_status_open": "Open",
      "svc_status_triaged": "In review",
      "svc_status_resolved": "Resolved",
      "svc_status_closed": "Closed",
      "svc_source_buyer": "Buyer",
      "svc_source_supplier": "Seller",
      "svc_source_system": "System",
      "svc_source_operator": "Operator",
      "svc_field_source": "Source",
      "svc_field_error": "Error key",
      "svc_field_platform": "Platform",
      "svc_field_version": "App version",
      "svc_field_device": "Device",
      "svc_field_resolved": "Resolved",
      "svc_field_report": "Their report",
      "svc_field_steps": "Steps",
      "svc_field_before": "What happened before",
      "buyer_field_id": "Buyer ID",
      "seller_id": "Supplier ID",
      "people_staff": "Staff",
      "inbox_not_loaded": "The ticket list is not loaded.",
      "list_failed": "The ticket list did not load.",
      "status_failed": "The status did not change.",
    ],
    .ckb: [
      "all": "ھەموو",
      "search": "گەڕان",
      "status": "دۆخ",
      "back": "گەڕانەوە",
      "phone": "تەلەفۆن",
      "retry": "ھەوڵبدەرەوە",
      "prev_page": "پێشوو",
      "next_page": "دواتر",
      "ops_inbox": "سندوقی OPS",
      "ops_inbox_empty": "ڕاپۆرتی کڕیار و فرۆشیار لێرە دەردەکەوێت.",
      "ops_inbox_empty_filtered": "بەم فلتەرە ھیچ ڕاپۆرتێک نییە.",
      "ops_inbox_show_all": "ھەموو ڕاپۆرتەکان ببینە",
      "services_search_hint": "ژمارەی مۆبایل، کلیلی ھەڵە، یان جۆری ڕووداو",
      "svc_status_open": "کراوە",
      "svc_status_triaged": "لە پشکنیندایە",
      "svc_status_resolved": "چارەسەر کراوە",
      "svc_status_closed": "داخراوە",
      "svc_source_buyer": "کڕیار",
      "svc_source_supplier": "فرۆشیار",
      "svc_source_system": "سیستەم",
      "svc_source_operator": "کارمەند",
      "svc_field_source": "سەرچاوە",
      "svc_field_error": "کلیلی ھەڵە",
      "svc_field_platform": "پلاتفۆرم",
      "svc_field_version": "وەشانی ئەپ",
      "svc_field_device": "ئامێر",
      "svc_field_resolved": "کاتی چارەسەر",
      "svc_field_report": "ڕاپۆرتی خۆی",
      "svc_field_steps": "ھەنگاوەکان",
      "svc_field_before": "پێش ئەوە",
      "buyer_field_id": "ناسنامەی کڕیار",
      "seller_id": "ناسنامەی فرۆشیار",
      "people_staff": "ستاف",
      "inbox_not_loaded": "لیستی ڕاپۆرتەکان بار نەکرا.",
      "list_failed": "لیستی ڕاپۆرتەکان بار نەبوو.",
      "status_failed": "دۆخەکە نەگۆڕا.",
    ],
    .bad: [
      "all": "ھەمی",
      "search": "گەڕیان",
      "status": "دۆخ",
      "back": "زڤڕین",
      "phone": "تەلەفۆن",
      "retry": "ھەول بدەڤە",
      "prev_page": "بەرێ",
      "next_page": "پاشێ",
      "ops_inbox": "سندووقا OPS",
      "ops_inbox_empty": "ڕاپۆرتێت کڕیار و فرۆشیاری ل ڤێرێ دەرکەڤن.",
      "ops_inbox_empty_filtered": "چ ڕاپۆرت دگەل ڤی فلتەری ناگونجن.",
      "ops_inbox_show_all": "ھەمی ڕاپۆرتان نیشان بدە",
      "services_search_hint": "ژمارە، کلیلا ھەڵەیێ، یان جۆرێ ڕووداوی",
      "svc_status_open": "ڤەکری",
      "svc_status_triaged": "پشکنین",
      "svc_status_resolved": "چارەسەرکری",
      "svc_status_closed": "گرتی",
      "svc_source_buyer": "کڕیار",
      "svc_source_supplier": "فرۆشیار",
      "svc_source_system": "سیستەم",
      "svc_source_operator": "کارمەند",
      "svc_field_source": "ژێدەر",
      "svc_field_error": "کلیلێ خەلەتیێ",
      "svc_field_platform": "پلاتفۆرم",
      "svc_field_version": "وەشانێ ئەپی",
      "svc_field_device": "ئامێر",
      "svc_field_resolved": "دەمێ چارەسەری",
      "svc_field_report": "ڕاپۆرتا خۆ",
      "svc_field_steps": "ھەنگاڤ",
      "svc_field_before": "بەری ڤێ چ بوو",
      "buyer_field_id": "ناسناما کڕیار",
      "seller_id": "ناسناما دابینکەر",
      "people_staff": "ستاف",
      "inbox_not_loaded": "لیستا ڕاپۆرتان بار نەبوو.",
      "list_failed": "لیستا ڕاپۆرتان بار نەبوو.",
      "status_failed": "دۆخ نەگوهۆری.",
    ],
    .ar: [
      "all": "الكل",
      "search": "بحث",
      "status": "الحالة",
      "back": "رجوع",
      "phone": "الهاتف",
      "retry": "إعادة المحاولة",
      "prev_page": "السابق",
      "next_page": "التالي",
      "ops_inbox": "صندوق OPS",
      "ops_inbox_empty": "تقارير المشتري والبائع تظهر هنا.",
      "ops_inbox_empty_filtered": "لا يوجد تقرير يطابق هذا التصفية.",
      "ops_inbox_show_all": "عرض كل التقارير",
      "services_search_hint": "هاتف أو مفتاح خطأ أو نوع الحدث",
      "svc_status_open": "مفتوح",
      "svc_status_triaged": "قيد المراجعة",
      "svc_status_resolved": "تم الحل",
      "svc_status_closed": "مغلق",
      "svc_source_buyer": "المشتري",
      "svc_source_supplier": "البائع",
      "svc_source_system": "النظام",
      "svc_source_operator": "الموظف",
      "svc_field_source": "المصدر",
      "svc_field_error": "مفتاح الخطأ",
      "svc_field_platform": "المنصة",
      "svc_field_version": "إصدار التطبيق",
      "svc_field_device": "الجهاز",
      "svc_field_resolved": "وقت الحل",
      "svc_field_report": "تقريره",
      "svc_field_steps": "الخطوات",
      "svc_field_before": "ما حدث قبلها",
      "buyer_field_id": "معرّف المشتري",
      "seller_id": "معرّف المورّد",
      "people_staff": "الموظفون",
      "inbox_not_loaded": "قائمة التقارير لم تُحمّل.",
      "list_failed": "تعذر تحميل قائمة التقارير.",
      "status_failed": "لم تتغير الحالة.",
    ],
  ]
}

private struct OpsTicket: Identifiable, Equatable {
  let id: String
  let source: String
  let category: String
  var status: String
  let title: String
  let summary: String
  let steps: String
  let originalText: String
  let originalLocale: String
  let buyerId: String
  let sellerId: String
  let staffId: String
  let phoneMask: String
  let appVersion: String
  let platform: String
  let deviceInfo: String
  let errorKey: String
  let breadcrumbs: [String]
  var resolvedAt: String
  let createdAt: String

  func replacing(status: String, resolvedAt: String) -> OpsTicket {
    var copy = self
    copy.status = status
    copy.resolvedAt = resolvedAt
    return copy
  }
}

private struct OpsFact {
  let label: String
  let value: String
  let numeric: Bool
}

private enum OpsPhase {
  case loading
  case ready
  case notLoaded
  case failed
}

private enum OpsLoad {
  case ready([OpsTicket], Int)
  case notLoaded
  case failed
}

private enum OpsPatch {
  case updated(String, String)
  case notLoaded
  case failed
}

private enum OpsWhen {
  static func display(_ raw: String) -> String {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty { return "" }
    let parser = ISO8601DateFormatter()
    parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let date = parser.date(from: trimmed) ?? {
      parser.formatOptions = [.withInternetDateTime]
      return parser.date(from: trimmed)
    }()
    guard let date else { return trimmed }
    return formatter.string(from: date)
  }

  private static let formatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateStyle = .medium
    formatter.timeStyle = .short
    return formatter
  }()
}

enum OpsSession {
  private static var memory: String?

  static func remember(_ token: String) {
    let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    memory = trimmed
    let base: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrAccount as String: "lani_admin_access",
    ]
    let data = Data(trimmed.utf8)
    if SecItemCopyMatching(base as CFDictionary, nil) == errSecSuccess {
      SecItemUpdate(base as CFDictionary, [kSecValueData as String: data] as CFDictionary)
    } else {
      var add = base
      add[kSecValueData as String] = data
      SecItemAdd(add as CFDictionary, nil)
    }
  }

  static func clear() {
    memory = nil
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrAccount as String: "lani_admin_access",
    ]
    SecItemDelete(query as CFDictionary)
    UserDefaults.standard.removeObject(forKey: "flutter.lani_admin_access")
  }

  static func bearer() -> String? {
    if let memory {
      let trimmed = memory.trimmingCharacters(in: .whitespacesAndNewlines)
      if !trimmed.isEmpty { return trimmed }
    }
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrAccount as String: "lani_admin_access",
      kSecReturnData as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]
    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    if status == errSecSuccess, let data = item as? Data {
      let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      if !text.isEmpty { return text }
    }
    let legacy = UserDefaults.standard.string(forKey: "flutter.lani_admin_access")?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return legacy.isEmpty ? nil : legacy
  }
}

private enum OpsInboxApi {
  private static let root = URL(string: "https://api.lanicenter.com/api/platform/ops-tickets")!

  static func load(page: Int, query: String, status: String, source: String, lang: String) async -> OpsLoad {
    var parts = URLComponents(url: root, resolvingAgainstBaseURL: false)
    var items = [
      URLQueryItem(name: "page", value: String(page)),
      URLQueryItem(name: "pageSize", value: String(opsPageSize)),
    ]
    if !query.isEmpty { items.append(URLQueryItem(name: "q", value: query)) }
    if !status.isEmpty { items.append(URLQueryItem(name: "status", value: status)) }
    if !source.isEmpty { items.append(URLQueryItem(name: "source", value: source)) }
    parts?.queryItems = items
    guard let url = parts?.url else { return .failed }
    var request = URLRequest(url: url)
    request.timeoutInterval = 45
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue(lang, forHTTPHeaderField: "Accept-Language")
    if let bearer = OpsSession.bearer() {
      request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
    }
    do {
      let (data, response) = try await URLSession.shared.data(for: request)
      let code = (response as? HTTPURLResponse)?.statusCode ?? 0
      if code == 401 || code == 403 { return .notLoaded }
      guard code == 200, let parsed = parseList(data) else { return .failed }
      return .ready(parsed.0, parsed.1)
    } catch {
      return .failed
    }
  }

  static func patch(id: String, status: String, lang: String) async -> OpsPatch {
    let url = root.appendingPathComponent(id)
    var request = URLRequest(url: url)
    request.httpMethod = "PATCH"
    request.timeoutInterval = 45
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue(lang, forHTTPHeaderField: "Accept-Language")
    if let bearer = OpsSession.bearer() {
      request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
    }
    request.httpBody = try? JSONSerialization.data(withJSONObject: ["status": status])
    do {
      let (data, response) = try await URLSession.shared.data(for: request)
      let code = (response as? HTTPURLResponse)?.statusCode ?? 0
      if code == 401 || code == 403 { return .notLoaded }
      guard (200...299).contains(code),
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let ticket = object["ticket"] as? [String: Any]
      else { return .failed }
      let next = jsonString(ticket["status"])
      if next.isEmpty { return .failed }
      return .updated(next, jsonString(ticket["resolvedAt"]))
    } catch {
      return .failed
    }
  }

  private static func parseList(_ data: Data) -> ([OpsTicket], Int)? {
    guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let rawItems = object["items"] as? [Any]
    else { return nil }
    let tickets = rawItems.compactMap { row -> OpsTicket? in
      guard let map = row as? [String: Any] else { return nil }
      return ticket(from: map)
    }
    let total = (object["total"] as? NSNumber)?.intValue ?? tickets.count
    return (tickets, total)
  }

  private static func ticket(from map: [String: Any]) -> OpsTicket? {
    let id = jsonString(map["id"])
    if id.isEmpty { return nil }
    return OpsTicket(
      id: id,
      source: jsonString(map["source"]),
      category: jsonString(map["category"]),
      status: jsonString(map["status"]),
      title: jsonString(map["title"]),
      summary: jsonString(map["summary"]),
      steps: jsonString(map["steps"]),
      originalText: jsonString(map["originalText"]),
      originalLocale: jsonString(map["originalLocale"]),
      buyerId: jsonString(map["buyerId"]),
      sellerId: jsonString(map["sellerId"]),
      staffId: jsonString(map["staffId"]),
      phoneMask: jsonString(map["phoneMask"]),
      appVersion: jsonString(map["appVersion"]),
      platform: jsonString(map["platform"]),
      deviceInfo: jsonString(map["deviceInfo"]),
      errorKey: jsonString(map["errorKey"]),
      breadcrumbs: crumbLines(map["breadcrumbs"]),
      resolvedAt: jsonString(map["resolvedAt"]),
      createdAt: jsonString(map["createdAt"])
    )
  }
}

private func jsonString(_ value: Any?) -> String {
  switch value {
  case let text as String:
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
  case let number as NSNumber:
    return number.stringValue
  default:
    return ""
  }
}

private func crumbLines(_ raw: Any?) -> [String] {
  if let list = raw as? [Any] {
    return list.compactMap { item in
      let text = crumbText(item)
      return text.isEmpty ? nil : text
    }.prefix(8).map { $0 }
  }
  let text = crumbText(raw)
  return text.isEmpty ? [] : [text]
}

private func crumbText(_ item: Any?) -> String {
  guard let item, !(item is NSNull) else { return "" }
  if let map = item as? [String: Any] {
    for key in ["message", "msg", "text", "raw", "route", "screen", "path"] {
      let text = jsonString(map[key])
      if !text.isEmpty { return text }
    }
    return ""
  }
  return jsonString(item)
}

private func ticketFacts(_ ticket: OpsTicket, copy: OpsCopy) -> [OpsFact] {
  var facts: [OpsFact] = []
  func add(_ label: String, _ value: String, numeric: Bool = false) {
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty || trimmed == "null" { return }
    facts.append(OpsFact(label: label, value: trimmed, numeric: numeric))
  }
  add(copy.t("svc_field_error"), ticket.errorKey)
  add(copy.t("phone"), ticket.phoneMask, numeric: true)
  add(copy.t("svc_field_platform"), ticket.platform)
  add(copy.t("svc_field_version"), ticket.appVersion, numeric: true)
  add(copy.t("svc_field_device"), ticket.deviceInfo)
  add(copy.t("buyer_field_id"), ticket.buyerId, numeric: true)
  add(copy.t("seller_id"), ticket.sellerId, numeric: true)
  add(copy.t("people_staff"), ticket.staffId, numeric: true)
  if !ticket.resolvedAt.isEmpty {
    add(copy.t("svc_field_resolved"), OpsWhen.display(ticket.resolvedAt), numeric: true)
  }
  return facts
}

@MainActor
private final class OpsInboxModel: ObservableObject {
  let copy = OpsCopy.current()
  @Published var query = ""
  @Published var appliedQuery = ""
  @Published var status = "OPEN"
  @Published var source = ""
  @Published var page = 1
  @Published var total = 0
  @Published var tickets: [OpsTicket] = []
  @Published var phase: OpsPhase = .loading
  @Published var selected: OpsTicket?
  @Published var busy = false
  @Published var actionNote = ""

  private var generation = 0

  var filtered: Bool {
    !status.isEmpty || !source.isEmpty || !appliedQuery.isEmpty
  }

  init() {
    reload()
  }

  func applySearch() {
    appliedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
    page = 1
    reload()
  }

  func chooseStatus(_ value: String) {
    guard status != value else { return }
    status = value
    page = 1
    reload()
  }

  func chooseSource(_ value: String) {
    guard source != value else { return }
    source = value
    page = 1
    reload()
  }

  func showAll() {
    status = ""
    source = ""
    appliedQuery = ""
    query = ""
    page = 1
    reload()
  }

  func previousPage() {
    guard page > 1 else { return }
    page -= 1
    reload()
  }

  func nextPage() {
    guard page * opsPageSize < total else { return }
    page += 1
    reload()
  }

  func close() {
    selected = nil
    actionNote = ""
  }

  func setTicketStatus(id: String, status next: String) {
    guard !busy else { return }
    let current = (selected?.id == id ? selected : nil) ?? tickets.first { $0.id == id }
    guard let current, current.status != next else { return }
    busy = true
    actionNote = ""
    let lang = copy.lang.rawValue
    Task {
      let result = await OpsInboxApi.patch(id: id, status: next, lang: lang)
      busy = false
      switch result {
      case .updated(let status, let resolvedAt):
        applyLocal(id: id, status: status, resolvedAt: resolvedAt)
      case .notLoaded:
        tickets = []
        total = 0
        selected = nil
        phase = .notLoaded
      case .failed:
        actionNote = copy.t("status_failed")
      }
    }
  }

  func reload() {
    generation += 1
    let token = generation
    phase = .loading
    tickets = []
    total = 0
    actionNote = ""
    let requestPage = page
    let requestQuery = appliedQuery
    let requestStatus = status
    let requestSource = source
    let lang = copy.lang.rawValue
    Task {
      let result = await OpsInboxApi.load(
        page: requestPage,
        query: requestQuery,
        status: requestStatus,
        source: requestSource,
        lang: lang
      )
      guard token == generation else { return }
      switch result {
      case .ready(let rows, let count):
        tickets = rows
        total = count
        phase = .ready
        if let selected, let fresh = rows.first(where: { $0.id == selected.id }) {
          self.selected = fresh
        }
      case .notLoaded:
        tickets = []
        total = 0
        selected = nil
        phase = .notLoaded
      case .failed:
        tickets = []
        total = 0
        phase = .failed
      }
    }
  }

  private func applyLocal(id: String, status: String, resolvedAt: String) {
    tickets = tickets.map { ticket in
      ticket.id == id ? ticket.replacing(status: status, resolvedAt: resolvedAt) : ticket
    }
    if selected?.id == id {
      selected = selected?.replacing(status: status, resolvedAt: resolvedAt)
    }
  }
}

struct OpsInboxView: View {
  @StateObject private var model = OpsInboxModel()
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    let spring: Animation? = reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.78)
    ZStack {
      opsCanvas.ignoresSafeArea()
      VStack(alignment: .leading, spacing: 0) {
        Text(model.copy.t("ops_inbox"))
          .font(.system(size: 28, weight: .bold))
          .foregroundStyle(opsInk)
          .padding(.horizontal, 20)
          .padding(.top, 12)
          .padding(.bottom, 12)
        ScrollView {
          VStack(alignment: .leading, spacing: 16) {
            searchRow
            filters
            listBody
          }
          .padding(.horizontal, 20)
          .padding(.bottom, 28)
        }
        .refreshable { model.reload() }
      }
      if let ticket = model.selected {
        inspectorScrim(ticket)
          .transition(.opacity.combined(with: .move(edge: model.copy.lang.rtl ? .leading : .trailing)))
      }
    }
    .environment(\.layoutDirection, model.copy.lang.rtl ? .rightToLeft : .leftToRight)
    .environment(\.colorScheme, .light)
    .animation(spring, value: model.selected?.id)
    .animation(spring, value: model.tickets.map(\.id))
  }

  private var searchRow: some View {
    HStack(spacing: 8) {
      OpsGlassSearch(
        text: $model.query,
        hint: model.copy.t("services_search_hint"),
        rtl: model.copy.lang.rtl,
        onSubmit: submitSearch
      )
      .frame(height: 48)
      Button(action: submitSearch) {
        Text(model.copy.t("search"))
          .font(.system(size: 15, weight: .semibold))
          .foregroundStyle(Color.white)
          .padding(.horizontal, 14)
          .frame(height: 48)
      }
      .buttonStyle(OpsPressStyle())
      .background(opsRose)
      .clipShape(Capsule())
    }
  }

  private var filters: some View {
    VStack(alignment: .leading, spacing: 12) {
      filterBlock(
        title: model.copy.t("status"),
        values: ["", "OPEN", "TRIAGED", "RESOLVED", "CLOSED"],
        selected: model.status,
        label: model.copy.statusLabel,
        choose: model.chooseStatus
      )
      filterBlock(
        title: model.copy.t("svc_field_source"),
        values: ["", "BUYER", "SUPPLIER", "SYSTEM", "OPERATOR"],
        selected: model.source,
        label: model.copy.sourceLabel,
        choose: model.chooseSource
      )
    }
  }

  private func filterBlock(
    title: String,
    values: [String],
    selected: String,
    label: @escaping (String) -> String,
    choose: @escaping (String) -> Void
  ) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title)
        .font(.system(size: 12, weight: .bold))
        .foregroundStyle(opsMuted)
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 108), spacing: 8)], spacing: 8) {
        ForEach(values, id: \.self) { value in
          OpsChip(label: label(value), selected: selected == value) {
            choose(value)
          }
        }
      }
    }
  }

  @ViewBuilder
  private var listBody: some View {
    switch model.phase {
    case .loading:
      ProgressView()
        .tint(opsRose)
        .frame(maxWidth: .infinity)
        .padding(.top, 28)
    case .notLoaded:
      Text(model.copy.t("inbox_not_loaded"))
        .font(.system(size: 16))
        .foregroundStyle(opsInk)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 12)
    case .failed:
      VStack(alignment: .leading, spacing: 12) {
        Text(model.copy.t("list_failed"))
          .font(.system(size: 16))
          .foregroundStyle(opsInk)
        OpsTextButton(label: model.copy.t("retry"), filled: true) {
          model.reload()
        }
      }
      .padding(.top, 12)
    case .ready:
      if model.tickets.isEmpty {
        VStack(alignment: .leading, spacing: 12) {
          Text(model.copy.t(model.filtered ? "ops_inbox_empty_filtered" : "ops_inbox_empty"))
            .font(.system(size: 16))
            .foregroundStyle(opsInk)
            .fixedSize(horizontal: false, vertical: true)
          if model.filtered {
            OpsTextButton(label: model.copy.t("ops_inbox_show_all"), filled: false) {
              model.showAll()
            }
          }
        }
        .padding(.top, 12)
      } else {
        LazyVStack(spacing: 10) {
          ForEach(model.tickets) { ticket in
            ticketCard(ticket)
          }
        }
        pager
      }
    }
  }

  private var pager: some View {
    HStack {
      Text("\(model.total)")
        .font(.system(size: 15, weight: .semibold))
        .monospacedDigit()
        .foregroundStyle(opsInk)
      Spacer()
      OpsTextButton(label: model.copy.t("prev_page"), filled: false, enabled: model.page > 1) {
        model.previousPage()
      }
      OpsTextButton(
        label: model.copy.t("next_page"),
        filled: false,
        enabled: model.page * opsPageSize < model.total
      ) {
        model.nextPage()
      }
    }
    .padding(.top, 4)
  }

  private func ticketCard(_ ticket: OpsTicket) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Button {
        model.selected = ticket
      } label: {
        VStack(alignment: .leading, spacing: 6) {
          HStack(alignment: .firstTextBaseline) {
            Text(ticket.title)
              .font(.system(size: 15, weight: .heavy))
              .foregroundStyle(opsInk)
              .multilineTextAlignment(.leading)
              .frame(maxWidth: .infinity, alignment: .leading)
            Text(model.copy.statusLabel(ticket.status))
              .font(.system(size: 14, weight: .bold))
              .foregroundStyle(opsRose)
          }
          metaLine(ticket)
          if !ticket.summary.isEmpty {
            Text(ticket.summary)
              .font(.system(size: 15))
              .foregroundStyle(opsInk)
              .multilineTextAlignment(.leading)
              .frame(maxWidth: .infinity, alignment: .leading)
          }
          if !ticket.steps.isEmpty {
            Text(ticket.steps)
              .font(.system(size: 13))
              .foregroundStyle(opsMuted)
              .multilineTextAlignment(.leading)
              .frame(maxWidth: .infinity, alignment: .leading)
          }
        }
      }
      .buttonStyle(OpsPressStyle())
      statusActions(id: ticket.id, current: ticket.status)
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(model.selected?.id == ticket.id ? Color(red: 1, green: 0.95, blue: 0.96) : Color.white)
    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    .shadow(color: Color.black.opacity(0.06), radius: 10, y: 3)
  }

  private func metaLine(_ ticket: OpsTicket) -> some View {
    let when = OpsWhen.display(ticket.createdAt)
    return Text("\(model.copy.sourceLabel(ticket.source)) · \(ticket.category) · \(when)")
      .font(.system(size: 12, weight: .semibold))
      .foregroundStyle(opsMuted)
      .monospacedDigit()
      .multilineTextAlignment(.leading)
      .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func statusActions(id: String, current: String) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 108), spacing: 8)], spacing: 8) {
        OpsTextButton(
          label: model.copy.statusLabel("TRIAGED"),
          filled: false,
          enabled: !model.busy && current != "TRIAGED"
        ) {
          model.setTicketStatus(id: id, status: "TRIAGED")
        }
        OpsTextButton(
          label: model.copy.statusLabel("RESOLVED"),
          filled: true,
          enabled: !model.busy && current != "RESOLVED"
        ) {
          model.setTicketStatus(id: id, status: "RESOLVED")
        }
        OpsTextButton(
          label: model.copy.statusLabel("CLOSED"),
          filled: false,
          enabled: !model.busy && current != "CLOSED"
        ) {
          model.setTicketStatus(id: id, status: "CLOSED")
        }
      }
      if model.selected?.id == id, !model.actionNote.isEmpty {
        Text(model.actionNote)
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(opsRose)
      }
    }
  }

  private func inspectorScrim(_ ticket: OpsTicket) -> some View {
    ZStack {
      Color.black.opacity(0.12)
        .ignoresSafeArea()
        .onTapGesture { model.close() }
      GeometryReader { geo in
        let width = min(440, max(280, geo.size.width - 24))
        HStack(spacing: 0) {
          Spacer(minLength: 0)
          inspector(ticket)
            .frame(width: width)
        }
      }
    }
  }

  private func inspector(_ ticket: OpsTicket) -> some View {
    let facts = ticketFacts(ticket, copy: model.copy)
    let original = ticket.originalText.trimmingCharacters(in: .whitespacesAndNewlines)
    let summary = ticket.summary.trimmingCharacters(in: .whitespacesAndNewlines)
    let showReport = !original.isEmpty && original != summary
    let reportTitle = ticket.originalLocale.isEmpty
      ? model.copy.t("svc_field_report")
      : "\(model.copy.t("svc_field_report")) · \(ticket.originalLocale)"
    return VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .top, spacing: 8) {
        Text(ticket.title)
          .font(.system(size: 18, weight: .heavy))
          .foregroundStyle(opsInk)
          .frame(maxWidth: .infinity, alignment: .leading)
        Button {
          model.close()
        } label: {
          OpsCloseMark()
            .frame(width: 18, height: 18)
            .padding(12)
        }
        .buttonStyle(OpsPressStyle())
        .accessibilityLabel(model.copy.t("back"))
      }
      .padding(.leading, 20)
      .padding(.trailing, 8)
      .padding(.top, 12)
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          Text(model.copy.statusLabel(ticket.status))
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(opsRose)
          metaLine(ticket)
          if !summary.isEmpty {
            Text(summary)
              .font(.system(size: 15))
              .foregroundStyle(opsInk)
              .frame(maxWidth: .infinity, alignment: .leading)
          }
          if showReport {
            factBlock(title: reportTitle, body: original, muted: false)
          }
          if !ticket.steps.isEmpty {
            factBlock(title: model.copy.t("svc_field_steps"), body: ticket.steps, muted: true)
          }
          ForEach(Array(facts.enumerated()), id: \.offset) { _, fact in
            VStack(alignment: .leading, spacing: 2) {
              Text(fact.label)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(opsMuted)
              Text(fact.value)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(opsInk)
                .monospacedDigit()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
          }
          if !ticket.breadcrumbs.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
              Text(model.copy.t("svc_field_before"))
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(opsMuted)
              ForEach(Array(ticket.breadcrumbs.enumerated()), id: \.offset) { _, line in
                Text(line)
                  .font(.system(size: 13))
                  .foregroundStyle(opsMuted)
                  .frame(maxWidth: .infinity, alignment: .leading)
              }
            }
          }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
      }
      statusActions(id: ticket.id, current: ticket.status)
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
    }
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Color.white)
    .shadow(color: Color.black.opacity(0.08), radius: 16, x: CGFloat(model.copy.lang.rtl ? 6 : -6), y: 0)
  }

  private func factBlock(title: String, body: String, muted: Bool) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(title)
        .font(.system(size: 12, weight: .bold))
        .foregroundStyle(opsMuted)
      Text(body)
        .font(.system(size: muted ? 14 : 15))
        .foregroundStyle(muted ? opsMuted : opsInk)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private func submitSearch() {
    UIImpactFeedbackGenerator(style: .light).impactOccurred()
    model.applySearch()
  }
}

private struct OpsChip: View {
  let label: String
  let selected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Text(label)
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(selected ? Color.white : opsInk)
        .lineLimit(1)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
    }
    .buttonStyle(OpsPressStyle())
    .background(selected ? opsRose : Color.white)
    .clipShape(Capsule())
    .shadow(color: Color.black.opacity(selected ? 0 : 0.05), radius: 6, y: 2)
    .accessibilityAddTraits(selected ? .isSelected : AccessibilityTraits())
  }
}

private struct OpsTextButton: View {
  let label: String
  let filled: Bool
  var enabled: Bool = true
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Text(label)
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(filled ? Color.white : opsInk)
        .lineLimit(1)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .opacity(enabled ? 1 : 0.45)
    }
    .buttonStyle(OpsPressStyle())
    .background(filled ? opsRose : Color.white)
    .clipShape(Capsule())
    .shadow(color: Color.black.opacity(0.05), radius: 6, y: 2)
    .disabled(!enabled)
  }
}

private struct OpsPressStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed ? 0.96 : 1)
      .animation(.spring(response: 0.28, dampingFraction: 0.72), value: configuration.isPressed)
  }
}

private struct OpsCloseMark: View {
  var body: some View {
    Canvas { context, size in
      var first = Path()
      first.move(to: CGPoint(x: 2, y: 2))
      first.addLine(to: CGPoint(x: size.width - 2, y: size.height - 2))
      var second = Path()
      second.move(to: CGPoint(x: size.width - 2, y: 2))
      second.addLine(to: CGPoint(x: 2, y: size.height - 2))
      context.stroke(first, with: .color(opsRose), lineWidth: 1.8)
      context.stroke(second, with: .color(opsRose), lineWidth: 1.8)
    }
  }
}

private struct OpsGlassSearch: UIViewRepresentable {
  @Binding var text: String
  var hint: String
  var rtl: Bool
  var onSubmit: () -> Void

  func makeCoordinator() -> Coordinator {
    Coordinator(self)
  }

  func makeUIView(context: Context) -> OpsGlassCanvas {
    let canvas = OpsGlassCanvas()
    canvas.field.delegate = context.coordinator
    canvas.field.addTarget(
      context.coordinator,
      action: #selector(Coordinator.edited(_:)),
      for: .editingChanged
    )
    canvas.apply(hint: hint, rtl: rtl)
    return canvas
  }

  func updateUIView(_ canvas: OpsGlassCanvas, context: Context) {
    context.coordinator.parent = self
    canvas.apply(hint: hint, rtl: rtl)
    if canvas.field.text != text {
      context.coordinator.suppress = true
      canvas.field.text = text
      context.coordinator.suppress = false
    }
  }

  final class Coordinator: NSObject, UITextFieldDelegate {
    var parent: OpsGlassSearch
    var suppress = false

    init(_ parent: OpsGlassSearch) {
      self.parent = parent
    }

    @objc func edited(_ field: UITextField) {
      if suppress { return }
      parent.text = field.text ?? ""
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
      parent.onSubmit()
      textField.resignFirstResponder()
      return true
    }
  }
}

private final class OpsGlassCanvas: UIView {
  let effectView = UIVisualEffectView()
  let field = UITextField()
  private let wash = UIView()
  private let icon = UIImageView()
  private var hintText = ""

  override init(frame: CGRect) {
    super.init(frame: frame)
    backgroundColor = .clear
    isOpaque = false
    effectView.clipsToBounds = true
    effectView.translatesAutoresizingMaskIntoConstraints = false
    wash.translatesAutoresizingMaskIntoConstraints = false
    wash.isUserInteractionEnabled = false
    wash.backgroundColor = UIColor(white: 1, alpha: 0.28)
    icon.translatesAutoresizingMaskIntoConstraints = false
    icon.image = UIImage(systemName: "magnifyingglass")
    icon.tintColor = opsRoseUI
    icon.contentMode = .scaleAspectFit
    icon.isAccessibilityElement = false
    field.translatesAutoresizingMaskIntoConstraints = false
    field.borderStyle = .none
    field.backgroundColor = .clear
    field.font = .systemFont(ofSize: 16, weight: .medium)
    field.textColor = UIColor(red: 28.0 / 255.0, green: 25.0 / 255.0, blue: 23.0 / 255.0, alpha: 1)
    field.tintColor = opsRoseUI
    field.returnKeyType = .search
    field.autocorrectionType = .no
    field.autocapitalizationType = .none
    field.clearButtonMode = .whileEditing
    addSubview(effectView)
    let content = effectView.contentView
    content.addSubview(wash)
    content.addSubview(icon)
    content.addSubview(field)
    NSLayoutConstraint.activate([
      effectView.leadingAnchor.constraint(equalTo: leadingAnchor),
      effectView.trailingAnchor.constraint(equalTo: trailingAnchor),
      effectView.topAnchor.constraint(equalTo: topAnchor),
      effectView.bottomAnchor.constraint(equalTo: bottomAnchor),
      wash.leadingAnchor.constraint(equalTo: content.leadingAnchor),
      wash.trailingAnchor.constraint(equalTo: content.trailingAnchor),
      wash.topAnchor.constraint(equalTo: content.topAnchor),
      wash.bottomAnchor.constraint(equalTo: content.bottomAnchor),
      icon.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
      icon.centerYAnchor.constraint(equalTo: content.centerYAnchor),
      icon.widthAnchor.constraint(equalToConstant: 18),
      icon.heightAnchor.constraint(equalToConstant: 18),
      field.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 8),
      field.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
      field.topAnchor.constraint(equalTo: content.topAnchor),
      field.bottomAnchor.constraint(equalTo: content.bottomAnchor),
    ])
    installGlass()
  }

  required init?(coder: NSCoder) {
    return nil
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    effectView.layer.cornerRadius = bounds.height / 2
    if #available(iOS 13.0, *) {
      effectView.layer.cornerCurve = .continuous
    }
  }

  func apply(hint: String, rtl: Bool) {
    let attribute: UISemanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
    semanticContentAttribute = attribute
    effectView.semanticContentAttribute = attribute
    effectView.contentView.semanticContentAttribute = attribute
    field.semanticContentAttribute = attribute
    field.textAlignment = rtl ? .right : .left
    if hintText != hint {
      hintText = hint
      field.attributedPlaceholder = NSAttributedString(
        string: hint,
        attributes: [
          .foregroundColor: UIColor(red: 87.0 / 255.0, green: 83.0 / 255.0, blue: 78.0 / 255.0, alpha: 1),
        ]
      )
      field.accessibilityLabel = hint
    }
  }

  private func installGlass() {
    if #available(iOS 26.0, *) {
      let glass = UIGlassEffect(style: .regular)
      glass.tintColor = opsRoseUI.withAlphaComponent(0.16)
      glass.isInteractive = false
      effectView.effect = glass
    } else {
      effectView.effect = UIBlurEffect(style: .systemUltraThinMaterialLight)
    }
  }
}
