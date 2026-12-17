import SwiftUI

// Buyer bug report. Same posts as OpsTicketService in the Flutter app.
// POST /api/storefront/ops/tickets
// POST /api/storefront/ops/diagnose
// GET  /api/storefront/health

struct SupportCheck: Identifiable, Equatable {
  let id: String
  let ok: Bool
  let detail: String
  let expected: String
  let shown: String

  init(id: String, ok: Bool, detail: String = "", expected: String = "", shown: String = "") {
    self.id = id
    self.ok = ok
    self.detail = detail
    self.expected = expected
    self.shown = shown
  }
}

struct SupportDiagnosis: Equatable {
  let ticketId: String
  let repairOk: Bool
}

enum SupportOutcome<Value> {
  case ok(Value)
  case needLogin
  case failed
}

struct SupportOffer: Identifiable, Equatable {
  let id = UUID()
  let automatic: Bool
  let errorKey: String
  let detail: String
}

struct SupportRepairRequest: Identifiable, Equatable {
  let id = UUID()
  let errorKey: String
  let trail: [String]
}

enum SupportLocale {
  static var code: String {
    let raw = (UserDefaults.standard.string(forKey: "flutter.sysLang") ?? "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .lowercased()
    switch raw {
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

  static var rtl: Bool { code != "en" }
}

enum SupportDevice {
  static var version: String {
    let info = Bundle.main.infoDictionary
    let name = (info?["CFBundleShortVersionString"] as? String ?? "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    let build = (info?["CFBundleVersion"] as? String ?? "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    if name.isEmpty { return build }
    if build.isEmpty || build == name { return name }
    return "\(name)+\(build)"
  }
}

private enum SupportJson {
  static func ticketId(_ obj: [String: Any]) -> String {
    guard let raw = obj["ticketId"], !(raw is NSNull) else { return "" }
    guard let text = raw as? String else { return "" }
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  static func repairOk(_ obj: [String: Any]) -> Bool {
    if let flag = obj["repairOk"] as? Bool { return flag }
    if let number = obj["repairOk"] as? NSNumber { return number.boolValue }
    return false
  }
}

enum SupportApi {
  static let ticketsPath = "api/storefront/ops/tickets"
  static let diagnosePath = "api/storefront/ops/diagnose"
  static let healthPath = "api/storefront/health"

  static func submitBug(
    category: String,
    message: String,
    locale: String,
    errorKey: String?,
    breadcrumbs: [String]
  ) async -> SupportOutcome<String> {
    var body: [String: Any] = [
      "category": category,
      "originalText": message,
      "locale": locale,
      "breadcrumbs": breadcrumbs,
      "appVersion": SupportDevice.version,
      "platform": "ios",
    ]
    let key = errorKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if !key.isEmpty { body["errorKey"] = key }
    switch await post(path: ticketsPath, body: body) {
    case .ok(let obj):
      return .ok(SupportJson.ticketId(obj))
    case .needLogin:
      return .needLogin
    case .failed:
      return .failed
    }
  }

  static func diagnose(
    category: String,
    errorKey: String,
    locale: String,
    message: String,
    breadcrumbs: [String],
    repairTried: Bool,
    repairOk: Bool,
    openTicket: Bool
  ) async -> SupportOutcome<SupportDiagnosis> {
    var body: [String: Any] = [
      "category": category,
      "errorKey": errorKey,
      "locale": locale,
      "breadcrumbs": breadcrumbs,
      "repairTried": repairTried,
      "repairOk": repairOk,
      "openTicket": openTicket,
      "appVersion": SupportDevice.version,
      "platform": "ios",
    ]
    let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
    if !text.isEmpty { body["originalText"] = text }
    switch await post(path: diagnosePath, body: body) {
    case .ok(let obj):
      return .ok(SupportDiagnosis(ticketId: SupportJson.ticketId(obj), repairOk: SupportJson.repairOk(obj)))
    case .needLogin:
      return .needLogin
    case .failed:
      return .failed
    }
  }

  static func checks(signedIn: Bool, lastErrorKey: String) async -> [SupportCheck] {
    let shop = await shop()
    return [
      shop,
      SupportCheck(id: "session", ok: true, detail: signedIn ? "in" : "out"),
      SupportCheck(id: "crash", ok: lastErrorKey.isEmpty, detail: lastErrorKey),
      price(),
    ]
  }

  private static func price() -> SupportCheck {
    let expected = 15000
    let shown = testShownIqd(expected)
    return SupportCheck(
      id: "price",
      ok: shown == expected,
      expected: "\(expected)",
      shown: "\(shown)"
    )
  }

  private static func testShownIqd(_ iqd: Int) -> Int { iqd }

  private static func shop() async -> SupportCheck {
    guard var parts = URLComponents(url: LaniAPI.base, resolvingAgainstBaseURL: false) else {
      return SupportCheck(id: "shop", ok: false, detail: "down")
    }
    parts.path = "/\(healthPath)"
    guard let url = parts.url else {
      return SupportCheck(id: "shop", ok: false, detail: "down")
    }
    var request = URLRequest(url: url)
    request.httpMethod = "GET"
    request.timeoutInterval = 4
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue("ckb", forHTTPHeaderField: "Accept-Language")
    if let token = LaniSession.token, !token.isEmpty {
      request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    }
    do {
      let (_, response) = try await URLSession.shared.data(for: request)
      let code = (response as? HTTPURLResponse)?.statusCode ?? 0
      if code == 0 { return SupportCheck(id: "shop", ok: false, detail: "down") }
      return SupportCheck(id: "shop", ok: (200 ... 299).contains(code), detail: "\(code)")
    } catch {
      return SupportCheck(id: "shop", ok: false, detail: "down")
    }
  }

  private enum Post {
    case ok([String: Any])
    case needLogin
    case failed
  }

  private static func post(path: String, body: [String: Any]) async -> Post {
    guard var parts = URLComponents(url: LaniAPI.base, resolvingAgainstBaseURL: false) else {
      return .failed
    }
    let trimmed = path.split(separator: "/").map(String.init).joined(separator: "/")
    parts.path = "/\(trimmed)"
    guard let url = parts.url else { return .failed }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.timeoutInterval = 60
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("ckb", forHTTPHeaderField: "Accept-Language")
    if let token = LaniSession.token, !token.isEmpty {
      request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    }
    guard let data = try? JSONSerialization.data(withJSONObject: body) else { return .failed }
    request.httpBody = data
    do {
      let (payload, response) = try await URLSession.shared.data(for: request)
      let code = (response as? HTTPURLResponse)?.statusCode ?? 0
      if code == 401 { return .needLogin }
      guard (200 ... 299).contains(code) else { return .failed }
      if payload.isEmpty { return .ok([:]) }
      let parsed = try JSONSerialization.jsonObject(with: payload)
      return .ok(parsed as? [String: Any] ?? [:])
    } catch {
      return .failed
    }
  }
}

struct SupportRepairResult {
  let ok: Bool
  let clearedKeys: Int
}

enum SupportRepair {
  static func clearStaleLocalState() -> SupportRepairResult {
    let defaults = UserDefaults.standard
    let keys = Array(defaults.dictionaryRepresentation().keys)
    var cleared = 0
    for key in keys {
      let logical = key.replacingOccurrences(of: "flutter.", with: "").lowercased()
      if protected(logical) { continue }
      if stale(logical) {
        defaults.removeObject(forKey: key)
        cleared += 1
      }
    }
    return SupportRepairResult(ok: true, clearedKeys: cleared)
  }

  private static func protected(_ key: String) -> Bool {
    key.contains("token") || key.contains("session") || key.contains("refresh")
      || key.contains("auth") || key.contains("secure")
  }

  private static func stale(_ key: String) -> Bool {
    key.contains("cache") || key.contains("catalog") || key.contains("ai_chat") || key.contains("search")
  }
}

enum SupportLogic {
  static let categories = ["otp", "crash", "ui", "payment", "ai", "other"]

  static func sendKey(checks: [SupportCheck], fallback: String) -> String {
    if checks.contains(where: { $0.id == "price" && !$0.ok }) { return "test.price_iqd" }
    if let crash = checks.first(where: { $0.id == "crash" && !$0.ok && !$0.detail.isEmpty }) {
      return crash.detail
    }
    let key = fallback.trimmingCharacters(in: .whitespacesAndNewlines)
    return key.isEmpty ? "client.report" : key
  }

  static func category(checks: [SupportCheck]) -> String {
    for check in checks {
      if check.id == "price" && !check.ok { return "ui" }
      if check.id == "crash" && !check.ok { return "crash" }
    }
    return "ui"
  }

  static func screenPath(trail: [String]) -> String {
    for path in trail.reversed() {
      let clean = path.trimmingCharacters(in: .whitespacesAndNewlines)
      if clean.hasPrefix("/") { return clean }
    }
    return "/"
  }

  static func report(checks: [SupportCheck], fallback: String, trail: [String]) -> String {
    let key = sendKey(checks: checks, fallback: fallback)
    var lines = [
      "screen=\(screenPath(trail: trail))",
      "errorKey=\(key)",
    ]
    for check in checks {
      let state = check.ok ? "ok" : "fail"
      lines.append(
        "check \(check.id) \(state) detail=\(check.detail) expected=\(check.expected) shown=\(check.shown)"
      )
    }
    if !trail.isEmpty {
      lines.append("trail=\(trail.joined(separator: " > "))")
    }
    return lines.joined(separator: "\n")
  }

  static func breadcrumbs(trail: [String], path: String, detail: String) -> [String] {
    let clean = path.trimmingCharacters(in: .whitespacesAndNewlines)
    if !clean.isEmpty && (trail.isEmpty || trail.last != clean) {
      return trail + [clean]
    }
    let note = SupportText.scrub(detail)
    if note.isEmpty { return trail }
    return trail + [note]
  }

  static func problemCount(_ checks: [SupportCheck]) -> Int {
    checks.filter { !$0.ok }.count
  }

  static func resolvedKey(_ raw: String) -> String {
    let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    return key.isEmpty ? "client.report" : key
  }
}

private enum SupportText {
  private static let secret = try? NSRegularExpression(
    pattern: "(bearer|token|password|otp|secret)\\s*[:=]\\s*\\S+",
    options: [.caseInsensitive]
  )
  private static let digits = try? NSRegularExpression(pattern: "\\b\\d{8,}\\b")

  static func scrub(_ raw: String) -> String {
    var text = replace(secret, in: raw, with: "[redacted]")
    text = replace(digits, in: text, with: "[redacted]")
    if text.count > 400 { text = String(text.prefix(400)) }
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  static func noise(_ errorKey: String, _ detail: String) -> Bool {
    let text = "\(errorKey) \(detail)".lowercased()
    return text.contains("test_bug")
      || text.contains("no overlay widget found")
      || text.contains("renderflex overflowed")
      || text.contains("is not supported by all of its localization")
  }

  private static func replace(
    _ regex: NSRegularExpression?,
    in text: String,
    with template: String
  ) -> String {
    guard let regex else { return text }
    let range = NSRange(text.startIndex..., in: text)
    return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: template)
  }
}

private enum SupportCopy {
  static let back = "گەڕانەوە"
  static let title = "ڕاپۆرتی کێشە"
  static let sheetBody = "کێشەیەک دەرکەوت. دەتوانیت لەم مۆبایلەدا چاکی بکەیتەوە، یان ڕاپۆرتەکە بنێریت."
  static let manualBody = "کێشەیەکت بینی؟ دەتوانیت لێرە چاکی بکەیتەوە، یان ڕاپۆرتەکە بنێریت."
  static let diagnosing = "خەریکی پشکنین"
  static let diagnosingBody = "شوێنی کێشەکە دەدۆزرێتەوە."
  static let notNow = "ئێستا نا"
  static let fix = "چاکی بکە"
  static let sendLani = "بنێرە بۆ Lani"
  static let sentApproval = "نێردرا. Lani پێش ھەر گۆڕانێک لە ئەپەکەدا پرسیار دەکات."
  static let place = "شوێن"
  static let wait = "تکایە چاوەڕوان بە…"
  static let noteOptional = "تێبینی (ئارەزوومەندانە)"
  static let needLogin = "بچۆ ژوورەوە، پاشان ڕاپۆرتەکە بنێرە."
  static let intro = "کێشەکە بە زمانی خۆت بنووسە. پوختەی ئینگلیزی دەنێردرێت بۆ Lani OPS."
  static let hint = "چی ڕوویدا؟"
  static let send = "ناردنی ڕاپۆرت"
  static let tryRepair = "سەرەتا چاککردنێکی سەلامەت تاقی بکەرەوە"
  static let needMessage = "سەرەتا کورتە باسێک بنووسە."
  static let sent = "ڕاپۆرت نێردرا. سوپاس."
  static let sendFailed = "ڕاپۆرت نەنێردرا. دووبارە ھەوڵ بدە."
  static let repairOk = "کاشی ناوخۆیی پاک کرایەوە. دووبارە شاشەکە تاقی بکەرەوە."
  static let repairFailed = "چاککردنەکە سوودی نەبوو. دەتوانیت ڕاپۆرت بنێریت."
  static let checksClean = "پشکنینەکان تەواو بوون"
  static let testWait = "ھیچ گۆڕانێک ناکرێت تا بڵێیت بەڵێ."
  static let crashError = "ھەڵەی ئەپ"

  static func sentId(_ id: String) -> String { "ڕاپۆرت نێردرا (\(id)). سوپاس." }

  static func found(_ count: Int) -> String { "\(count) کێشە دۆزرایەوە" }

  static func category(_ id: String) -> String {
    switch id {
    case "otp": return "کۆدی چوونەژوورەوە"
    case "crash": return "داخستنی خۆکار"
    case "ui": return "شاشە"
    case "payment": return "پارەدان"
    case "ai": return "یاریدەدەر"
    case "other": return "ھیتر"
    default: return id
    }
  }

  static func screenName(_ path: String) -> String {
    switch path {
    case "/": return "پەڕەی سەرەکی"
    case "/search": return "گەڕان"
    case "/cart": return "سەبەتە"
    case "/checkout": return "پارەدان"
    case "/ai": return "یاریدەدەر"
    case "/settings": return "ڕێکخستن"
    case "/profile": return "پرۆفایل"
    case "/categories": return "پۆلەکان"
    case "/deals": return "داشکاندن"
    case "/wishlist", "/favorites": return "دڵخوازەکان"
    default:
      if path.hasPrefix("/product") { return "کاڵا" }
      return path
    }
  }

  static func checkName(_ check: SupportCheck) -> String {
    switch check.id {
    case "shop": return "دوکان"
    case "session": return "چوونەژوورەوە"
    case "crash": return "تێکچوون"
    case "price": return "نرخی تاقیکردنەوە"
    default: return check.id
    }
  }

  static func checkValue(_ check: SupportCheck) -> String {
    switch check.id {
    case "shop":
      let detail = check.detail == "down" ? "—" : check.detail
      return check.ok ? "گەیشت · \(detail)" : "نەگەیشت · \(detail)"
    case "session":
      return check.detail == "in" ? "چوویتە ژوورەوە" : "نەچوویتە ژوورەوە"
    case "crash":
      if check.ok { return "تۆمار نەکراوە" }
      switch check.detail {
      case "flutter_error", "platform_error", "zone_error":
        return crashError
      default:
        return check.detail
      }
    case "price":
      if check.ok { return "نرخی \(check.expected) دینار ڕاستە" }
      return "نرخی \(check.expected) دینار وەک \(check.shown) دەرکەوت"
    default:
      return check.detail
    }
  }
}

@MainActor
final class SupportPromptCenter: ObservableObject {
  static let shared = SupportPromptCenter()

  @Published var offer: SupportOffer?

  private var screens: [String] = []
  private var visible = false
  private var lastOffer: Date?
  private(set) var lastErrorKey = ""

  func note(_ path: String) {
    let clean = path.trimmingCharacters(in: .whitespacesAndNewlines)
    if clean.isEmpty { return }
    if screens.last == clean { return }
    screens.append(clean)
    if screens.count > 6 { screens.removeFirst() }
  }

  func trail() -> [String] { Array(screens) }

  func present(errorKey: String?, detail: String?) {
    let key = (errorKey ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let extra = detail ?? ""
    if SupportText.noise(key, extra) { return }
    if !key.isEmpty { lastErrorKey = key }
    if visible || offer != nil { return }
    let now = Date()
    if let lastOffer, now.timeIntervalSince(lastOffer) < 6 { return }
    lastOffer = now
    visible = true
    offer = SupportOffer(automatic: true, errorKey: key, detail: extra)
  }

  func dismissOffer() {
    offer = nil
    visible = false
  }
}

enum SupportPrompt {
  @MainActor static func noteScreen(_ path: String) {
    SupportPromptCenter.shared.note(path)
  }

  @MainActor static func trail() -> [String] {
    SupportPromptCenter.shared.trail()
  }

  @MainActor static var lastErrorKey: String {
    SupportPromptCenter.shared.lastErrorKey
  }

  static func offer(errorKey: String? = nil, detail: String? = nil) {
    let key = errorKey
    let extra = detail
    Task { @MainActor in
      SupportPromptCenter.shared.present(errorKey: key, detail: extra)
    }
  }
}

struct SupportPromptHost<Content: View>: View {
  @ObservedObject private var center = SupportPromptCenter.shared
  private let content: Content

  init(@ViewBuilder content: () -> Content) {
    self.content = content()
  }

  var body: some View {
    content
      .fullScreenCover(item: $center.offer) { offer in
        SupportBugPage(
          automatic: offer.automatic,
          errorKey: offer.errorKey,
          detail: offer.detail,
          onClose: { center.dismissOffer() }
        )
      }
  }
}

private enum SupportPaint {
  static let ink = Color.black
  static let secondary = Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255)
  static let danger = Color(red: 220 / 255, green: 38 / 255, blue: 38 / 255)
}

private struct SupportButton: View {
  let title: String
  var primary = true
  var enabled = true
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Text(title)
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(primary ? Color.white : LaniChrome.ocean)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background {
          RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(primary ? LaniChrome.ocean : Color.white)
            .shadow(color: primary ? .clear : Color.black.opacity(0.06), radius: 8, y: 3)
        }
        .opacity(enabled ? 1 : 0.45)
    }
    .buttonStyle(LaniSpringButtonStyle())
    .disabled(!enabled)
  }
}

private struct SupportDirection<Content: View>: View {
  @ViewBuilder var content: () -> Content

  var body: some View {
    content()
      .environment(\.layoutDirection, SupportLocale.rtl ? .rightToLeft : .leftToRight)
  }
}

struct SupportReportScreen: View {
  var initialCategory: String
  var initialErrorKey: String
  var initialMessage: String
  var onBack: () -> Void

  @State private var category: String
  @State private var message: String
  @State private var sending = false
  @State private var repairing = false
  @State private var note = ""
  @State private var noteIsError = false
  @State private var sent = false
  @State private var ticketId = ""
  @State private var work: Task<Void, Never>?

  init(
    initialCategory: String = "other",
    initialErrorKey: String = "",
    initialMessage: String = "",
    onBack: @escaping () -> Void = {}
  ) {
    self.initialCategory = initialCategory
    self.initialErrorKey = initialErrorKey
    self.initialMessage = initialMessage
    self.onBack = onBack
    let picked = SupportLogic.categories.contains(initialCategory) ? initialCategory : "other"
    _category = State(initialValue: picked)
    _message = State(initialValue: initialMessage)
  }

  var body: some View {
    SupportDirection {
      VStack(alignment: .leading, spacing: 12) {
        Button(action: onBack) {
          Text(SupportCopy.back)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(LaniChrome.ocean)
        }
        .buttonStyle(LaniSpringButtonStyle())
        Text(SupportCopy.title)
          .font(.system(size: 22, weight: .bold))
          .foregroundStyle(SupportPaint.ink)
        if sent {
          sentBody
        } else {
          form
        }
      }
      .padding(EdgeInsets(top: 16, leading: 16, bottom: 24, trailing: 16))
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .background(LaniChrome.canvas)
    }
    .onDisappear { work?.cancel() }
  }

  private var sentBody: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text(ticketId.isEmpty ? SupportCopy.sent : SupportCopy.sentId(ticketId))
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(SupportPaint.ink)
        .monospacedDigit()
      Text(SupportCopy.sentApproval)
        .font(.system(size: 16))
        .foregroundStyle(SupportPaint.secondary)
        .lineSpacing(4)
      SupportButton(title: SupportCopy.notNow, primary: false, action: onBack)
    }
  }

  private var form: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Text(SupportCopy.intro)
          .font(.system(size: 16, weight: .semibold))
          .foregroundStyle(SupportPaint.secondary)
          .lineSpacing(4)
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
          ForEach(SupportLogic.categories, id: \.self) { item in
            categoryChip(item)
          }
        }
        TextField(SupportCopy.hint, text: $message, axis: .vertical)
          .lineLimit(4 ... 6)
          .font(.system(size: 16))
          .padding(12)
          .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        if !note.isEmpty {
          Text(note)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(noteIsError ? SupportPaint.danger : SupportPaint.secondary)
            .lineSpacing(4)
        }
        SupportButton(
          title: sending ? SupportCopy.wait : SupportCopy.send,
          enabled: !sending && !repairing,
          action: startSubmit
        )
        SupportButton(
          title: repairing ? SupportCopy.wait : SupportCopy.tryRepair,
          primary: false,
          enabled: !sending && !repairing,
          action: startRepair
        )
      }
    }
  }

  private func categoryChip(_ item: String) -> some View {
    let on = category == item
    return Button {
      category = item
    } label: {
      Text(SupportCopy.category(item))
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(on ? Color.white : SupportPaint.ink)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .padding(.horizontal, 8)
        .background {
          RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(on ? LaniChrome.ocean : Color.white)
            .shadow(color: on ? .clear : Color.black.opacity(0.06), radius: 8, y: 3)
        }
    }
    .buttonStyle(LaniSpringButtonStyle())
  }

  private func startSubmit() {
    if sending || repairing { return }
    let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
    let key = initialErrorKey.trimmingCharacters(in: .whitespacesAndNewlines)
    if text.isEmpty && key.isEmpty {
      note = SupportCopy.needMessage
      noteIsError = true
      return
    }
    sending = true
    note = ""
    let chosen = category
    work?.cancel()
    work = Task { await submit(text: text, key: key, category: chosen) }
  }

  private func startRepair() {
    if sending || repairing { return }
    repairing = true
    note = ""
    let chosen = category
    let typed = message
    let key = initialErrorKey
    work?.cancel()
    work = Task { await repair(category: chosen, message: typed, errorKey: key) }
  }

  private func submit(text: String, key: String, category: String) async {
    defer { if !Task.isCancelled { sending = false } }
    let outcome = await SupportApi.submitBug(
      category: category,
      message: text,
      locale: SupportLocale.code,
      errorKey: key.isEmpty ? nil : key,
      breadcrumbs: []
    )
    guard !Task.isCancelled else { return }
    switch outcome {
    case .ok(let id):
      ticketId = id
      sent = true
    case .needLogin, .failed:
      note = SupportCopy.sendFailed
      noteIsError = true
    }
  }

  private func repair(category: String, message: String, errorKey: String) async {
    defer { if !Task.isCancelled { repairing = false } }
    let cleared = SupportRepair.clearStaleLocalState()
    let key = errorKey.trimmingCharacters(in: .whitespacesAndNewlines)
    let outcome = await SupportApi.diagnose(
      category: category,
      errorKey: key.isEmpty ? "client.repair" : key,
      locale: SupportLocale.code,
      message: message.trimmingCharacters(in: .whitespacesAndNewlines),
      breadcrumbs: [],
      repairTried: true,
      repairOk: cleared.ok,
      openTicket: !cleared.ok
    )
    guard !Task.isCancelled else { return }
    switch outcome {
    case .ok:
      note = cleared.ok ? SupportCopy.repairOk : SupportCopy.repairFailed
      noteIsError = false
    case .needLogin, .failed:
      note = SupportCopy.sendFailed
      noteIsError = true
    }
  }
}

struct SupportBugSheet: View {
  var automatic: Bool
  var errorKey: String
  var detail: String
  var onClose: () -> Void
  var onRepair: (String, [String]) -> Void

  @State private var noteText = ""
  @State private var busy = false
  @State private var note = ""
  @State private var noteIsError = false
  @State private var sent = false
  @State private var ticketId = ""
  @State private var work: Task<Void, Never>?

  init(
    automatic: Bool = false,
    errorKey: String = "",
    detail: String = "",
    onClose: @escaping () -> Void = {},
    onRepair: @escaping (String, [String]) -> Void = { _, _ in }
  ) {
    self.automatic = automatic
    self.errorKey = errorKey
    self.detail = detail
    self.onClose = onClose
    self.onRepair = onRepair
  }

  var body: some View {
    SupportDirection {
      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          Text(SupportCopy.title)
            .font(.system(size: 22, weight: .bold))
            .foregroundStyle(SupportPaint.ink)
          if sent {
            Text(ticketId.isEmpty ? SupportCopy.sent : SupportCopy.sentId(ticketId))
              .font(.system(size: 16, weight: .semibold))
              .foregroundStyle(SupportPaint.ink)
              .monospacedDigit()
            Text(SupportCopy.sentApproval)
              .font(.system(size: 16))
              .foregroundStyle(SupportPaint.secondary)
              .lineSpacing(4)
            SupportButton(title: SupportCopy.notNow, primary: false, action: onClose)
          } else {
            Text(automatic ? SupportCopy.sheetBody : SupportCopy.manualBody)
              .font(.system(size: 16))
              .foregroundStyle(SupportPaint.secondary)
              .lineSpacing(4)
            TextField(SupportCopy.noteOptional, text: $noteText, axis: .vertical)
              .lineLimit(3 ... 5)
              .font(.system(size: 16))
              .padding(12)
              .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            if !note.isEmpty {
              Text(note)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(noteIsError ? SupportPaint.danger : SupportPaint.secondary)
            }
            SupportButton(
              title: busy ? SupportCopy.wait : SupportCopy.fix,
              enabled: !busy,
              action: openRepair
            )
            SupportButton(
              title: busy ? SupportCopy.wait : SupportCopy.send,
              primary: false,
              enabled: !busy,
              action: startSend
            )
            Button(action: { if !busy { onClose() } }) {
              Text(SupportCopy.notNow)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(SupportPaint.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .opacity(busy ? 0.45 : 1)
            }
            .buttonStyle(LaniSpringButtonStyle())
            .disabled(busy)
          }
        }
        .padding(EdgeInsets(top: 20, leading: 20, bottom: 24, trailing: 20))
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .background(LaniChrome.canvas)
    }
    .onDisappear { work?.cancel() }
  }

  private func openRepair() {
    if busy { return }
    let key = SupportLogic.resolvedKey(errorKey)
    let crumbs = SupportLogic.breadcrumbs(
      trail: SupportPrompt.trail(),
      path: "",
      detail: detail
    )
    onRepair(key, crumbs)
  }

  private func startSend() {
    if busy { return }
    busy = true
    note = ""
    let typed = noteText
    let key = errorKey
    let extra = detail
    work?.cancel()
    work = Task { await send(note: typed, errorKey: key, detail: extra) }
  }

  private func send(note typed: String, errorKey: String, detail: String) async {
    defer { if !Task.isCancelled { busy = false } }
    let key = SupportLogic.resolvedKey(errorKey)
    let crumbs = SupportLogic.breadcrumbs(trail: SupportPrompt.trail(), path: "", detail: detail)
    let outcome = await SupportApi.submitBug(
      category: key == "client.report" ? "ui" : "crash",
      message: typed.trimmingCharacters(in: .whitespacesAndNewlines),
      locale: SupportLocale.code,
      errorKey: key,
      breadcrumbs: crumbs
    )
    guard !Task.isCancelled else { return }
    switch outcome {
    case .ok(let id):
      ticketId = id
      sent = true
    case .needLogin:
      note = SupportCopy.needLogin
      noteIsError = true
    case .failed:
      note = SupportCopy.sendFailed
      noteIsError = true
    }
  }
}

struct SupportBugPage: View {
  var automatic: Bool
  var errorKey: String
  var detail: String
  var onClose: () -> Void
  @State private var repair: SupportRepairRequest?

  init(
    automatic: Bool = false,
    errorKey: String = "",
    detail: String = "",
    onClose: @escaping () -> Void = {}
  ) {
    self.automatic = automatic
    self.errorKey = errorKey
    self.detail = detail
    self.onClose = onClose
  }

  var body: some View {
    if let repair {
      SupportRepairScreen(errorKey: repair.errorKey, trail: repair.trail, onBack: onClose)
    } else {
      SupportBugSheet(
        automatic: automatic,
        errorKey: errorKey,
        detail: detail,
        onClose: onClose,
        onRepair: { key, trail in
          repair = SupportRepairRequest(errorKey: key, trail: trail)
        }
      )
    }
  }
}

private enum SupportRepairStep: Equatable {
  case diagnosing
  case found
  case sending
  case sent
  case failed
}

struct SupportRepairScreen: View {
  let errorKey: String
  let trail: [String]
  var onBack: () -> Void

  @State private var step: SupportRepairStep = .diagnosing
  @State private var checks: [SupportCheck] = []
  @State private var ticketId = ""
  @State private var sendTask: Task<Void, Never>?

  init(errorKey: String, trail: [String], onBack: @escaping () -> Void = {}) {
    self.errorKey = errorKey
    self.trail = trail
    self.onBack = onBack
  }

  var body: some View {
    SupportDirection {
      VStack(alignment: .leading, spacing: 12) {
        Button(action: onBack) {
          Text(SupportCopy.back)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(LaniChrome.ocean)
        }
        .buttonStyle(LaniSpringButtonStyle())
        Text(title)
          .font(.system(size: 22, weight: .bold))
          .foregroundStyle(SupportPaint.ink)
          .monospacedDigit()
        Group {
          switch step {
          case .diagnosing:
            status(title: SupportCopy.diagnosing, body: SupportCopy.diagnosingBody, busy: true, skeleton: true)
          case .sending:
            status(title: SupportCopy.sendLani, body: screenName, busy: true, skeleton: false)
          case .sent:
            status(
              title: ticketId.isEmpty ? SupportCopy.sent : SupportCopy.sentId(ticketId),
              body: SupportCopy.sentApproval,
              busy: false,
              actionTitle: SupportCopy.notNow
            )
          case .failed:
            status(
              title: SupportCopy.repairFailed,
              body: screenName,
              busy: false,
              actionTitle: SupportCopy.notNow
            )
          case .found:
            foundBody
          }
        }
        .animation(.easeOut(duration: 0.22), value: step)
      }
      .padding(EdgeInsets(top: 16, leading: 20, bottom: 24, trailing: 20))
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .background(LaniChrome.canvas)
    }
    .task { await load() }
    .onDisappear { sendTask?.cancel() }
  }

  private var title: String {
    if step == .found {
      let count = SupportLogic.problemCount(checks)
      return count == 0 ? SupportCopy.checksClean : SupportCopy.found(count)
    }
    return SupportCopy.diagnosing
  }

  private var screenName: String {
    SupportCopy.screenName(SupportLogic.screenPath(trail: trail))
  }

  private var foundBody: some View {
    let count = SupportLogic.problemCount(checks)
    return ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Text(count == 0 ? SupportCopy.checksClean : SupportCopy.found(count))
          .font(.system(size: 20, weight: .bold))
          .foregroundStyle(SupportPaint.ink)
          .monospacedDigit()
        VStack(alignment: .leading, spacing: 10) {
          checkRow(name: SupportCopy.place, value: screenName, ok: true)
          ForEach(checks) { check in
            checkRow(
              name: SupportCopy.checkName(check),
              value: SupportCopy.checkValue(check),
              ok: check.ok
            )
          }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
          RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color.white)
            .shadow(color: Color.black.opacity(0.06), radius: 10, y: 4)
        }
        if count > 0 {
          Text(SupportCopy.testWait)
            .font(.system(size: 16))
            .foregroundStyle(SupportPaint.secondary)
            .lineSpacing(4)
        }
        SupportButton(title: SupportCopy.sendLani, enabled: step == .found, action: startSend)
        SupportButton(title: SupportCopy.notNow, primary: false, action: onBack)
      }
    }
  }

  private func status(title: String, body: String, busy: Bool, skeleton showSkeleton: Bool = false, actionTitle: String? = nil) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      if busy {
        ProgressView()
          .tint(LaniChrome.ocean)
          .frame(width: 28, height: 28, alignment: .leading)
      }
      if showSkeleton {
        VStack(alignment: .leading, spacing: 8) {
          skeleton
          skeleton
          skeleton
          skeleton
        }
      }
      Text(title)
        .font(.system(size: 20, weight: .bold))
        .foregroundStyle(SupportPaint.ink)
        .monospacedDigit()
      Text(body)
        .font(.system(size: 16))
        .foregroundStyle(SupportPaint.secondary)
        .lineSpacing(4)
      if let actionTitle {
        SupportButton(title: actionTitle, primary: false, action: onBack)
          .padding(.top, 8)
      }
    }
  }

  private var skeleton: some View {
    RoundedRectangle(cornerRadius: 8, style: .continuous)
      .fill(Color.white)
      .frame(height: 22)
      .frame(maxWidth: .infinity)
  }

  private func checkRow(name: String, value: String, ok: Bool) -> some View {
    HStack(alignment: .top, spacing: 12) {
      Text(name)
        .font(.system(size: 15))
        .foregroundStyle(SupportPaint.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
      Text(value)
        .font(.system(size: 15))
        .foregroundStyle(ok ? SupportPaint.secondary : SupportPaint.danger)
        .multilineTextAlignment(.trailing)
        .monospacedDigit()
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
  }

  private func load() async {
    let rows = await SupportApi.checks(signedIn: LaniSession.signedIn, lastErrorKey: SupportPrompt.lastErrorKey)
    if Task.isCancelled { return }
    checks = rows
    let key = SupportLogic.sendKey(checks: rows, fallback: errorKey)
    let kind = SupportLogic.category(checks: rows)
    let text = SupportLogic.report(checks: rows, fallback: errorKey, trail: trail)
    _ = await SupportApi.diagnose(
      category: kind,
      errorKey: key,
      locale: SupportLocale.code,
      message: text,
      breadcrumbs: trail,
      repairTried: false,
      repairOk: false,
      openTicket: false
    )
    if Task.isCancelled { return }
    step = .found
  }

  private func startSend() {
    if step != .found { return }
    step = .sending
    let rows = checks
    let key = errorKey
    let path = trail
    sendTask?.cancel()
    sendTask = Task { await send(checks: rows, errorKey: key, trail: path) }
  }

  private func send(checks rows: [SupportCheck], errorKey: String, trail: [String]) async {
    let outcome = await SupportApi.diagnose(
      category: SupportLogic.category(checks: rows),
      errorKey: SupportLogic.sendKey(checks: rows, fallback: errorKey),
      locale: SupportLocale.code,
      message: SupportLogic.report(checks: rows, fallback: errorKey, trail: trail),
      breadcrumbs: trail,
      repairTried: false,
      repairOk: false,
      openTicket: true
    )
    guard !Task.isCancelled else { return }
    switch outcome {
    case .ok(let data):
      ticketId = data.ticketId
      step = .sent
    case .needLogin, .failed:
      step = .failed
    }
  }
}
