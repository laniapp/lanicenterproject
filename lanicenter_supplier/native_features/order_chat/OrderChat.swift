import Foundation
import SwiftUI
import UIKit

// Supplier order thread. Same routes as lanicenter_supplier SellerApi.
// GET  /api/orders/{orderId}/messages
// POST /api/orders/{orderId}/messages   {"body": "<text>"}
// GET  /api/live?access_token=          SSE; refresh when the event is chat
// README missing

enum OrderChatPhase {
  case loading
  case ready
  case failed
}

struct OrderChatFailure: Error {
  var status: Int
  var key: String
  var serverMessage: String
}

struct OrderChatMessage: Identifiable {
  var id: String
  var senderType: String
  var senderId: String
  var body: String
  var createdAt: Date?

  var isStaff: Bool { senderType == "SELLER_STAFF" }
  var pending: Bool { id.hasPrefix("pending-") }

  static func parse(_ json: [String: Any]) -> OrderChatMessage {
    OrderChatMessage(
      id: OrderChatJSON.string(json["id"]),
      senderType: OrderChatJSON.string(json["senderType"]),
      senderId: OrderChatJSON.string(json["senderId"]),
      body: OrderChatJSON.string(json["body"]),
      createdAt: OrderChatJSON.date(json["createdAt"])
    )
  }

  static func list(from json: Any) throws -> [OrderChatMessage] {
    guard let map = json as? [String: Any] else {
      throw OrderChatFailure(status: 200, key: "err_generic", serverMessage: "")
    }
    if let raw = map["messages"], !(raw is [Any]), !(raw is NSNull) {
      throw OrderChatFailure(status: 200, key: "err_generic", serverMessage: "")
    }
    let rows = map["messages"] as? [Any] ?? []
    return rows.compactMap { item in
      guard let row = item as? [String: Any] else { return nil }
      return OrderChatMessage.parse(row)
    }
  }
}

enum OrderChatLiveEnd {
  case stop
  case opened
  case failed
}

enum OrderChatLive {
  static func shouldReload(eventName: String, json: [String: Any], orderId: String) -> Bool {
    guard kind(eventName: eventName, json: json) == "chat" else { return false }
    let target = orderIdOf(json)
    let wanted = orderId.trimmingCharacters(in: .whitespacesAndNewlines)
    return !target.isEmpty && target == wanted
  }

  static func kind(eventName: String, json: [String: Any]) -> String {
    let name = eventName.trimmingCharacters(in: .whitespacesAndNewlines)
    if !name.isEmpty && name != "message" { return name }
    let inner = OrderChatJSON.string(json["type"]).trimmingCharacters(in: .whitespacesAndNewlines)
    return inner.isEmpty ? name : inner
  }

  static func orderIdOf(_ json: [String: Any]) -> String {
    if let payload = json["payload"] as? [String: Any] {
      let nested = OrderChatJSON.string(payload["orderId"]).trimmingCharacters(in: .whitespacesAndNewlines)
      if !nested.isEmpty { return nested }
      let alt = OrderChatJSON.string(payload["id"]).trimmingCharacters(in: .whitespacesAndNewlines)
      if !alt.isEmpty { return alt }
    }
    return OrderChatJSON.string(json["orderId"]).trimmingCharacters(in: .whitespacesAndNewlines)
  }
}

struct OrderChatSSE {
  var eventName = "message"
  private var buffer = ""
  private var hasData = false

  mutating func feed(_ rawLine: String) -> (name: String, body: String)? {
    var line = rawLine
    if line.hasSuffix("\r") { line.removeLast() }
    if line.hasPrefix(":") { return nil }
    if line.hasPrefix("event:") {
      eventName = String(line.dropFirst(6)).trimmingCharacters(in: .whitespaces)
      return nil
    }
    if line.hasPrefix("data:") {
      let chunk = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
      if hasData { buffer.append("\n") }
      buffer.append(chunk)
      hasData = true
      return nil
    }
    guard line.isEmpty, hasData else { return nil }
    let name = eventName
    let body = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
    eventName = "message"
    buffer = ""
    hasData = false
    return (name, body)
  }
}

enum OrderChatJSON {
  static func string(_ value: Any?) -> String {
    switch value {
    case let text as String:
      return text
    case let number as NSNumber:
      return number.stringValue
    default:
      return ""
    }
  }

  static func date(_ value: Any?) -> Date? {
    let raw = string(value).trimmingCharacters(in: .whitespacesAndNewlines)
    if raw.isEmpty { return nil }
    let fractional = ISO8601DateFormatter()
    fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let parsed = fractional.date(from: raw) { return parsed }
    let plain = ISO8601DateFormatter()
    plain.formatOptions = [.withInternetDateTime]
    return plain.date(from: raw)
  }
}

enum OrderChatCopy {
  static let missing = "README missing"

  static func normalize(_ raw: String) -> String {
    switch raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) {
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

  static func isRtl(_ lang: String) -> Bool { normalize(lang) != "en" }

  static func text(_ key: String, _ lang: String) -> String {
    value(key, lang) ?? missing
  }

  static func value(_ key: String, _ lang: String) -> String? {
    let code = normalize(lang)
    if let found = table[code]?[key] { return found }
    if code == "bad", let found = table["ckb"]?[key] { return found }
    if code != "en", let found = table["en"]?[key] { return found }
    return nil
  }

  static func softMin(_ key: String, fallback: String, _ lang: String) -> String {
    if let found = value(key, lang) { return found }
    if let found = value(fallback, lang) { return found }
    return missing
  }

  static func explain(_ failure: OrderChatFailure, _ lang: String) -> String {
    let server = failure.serverMessage.trimmingCharacters(in: .whitespacesAndNewlines)
    let key = failure.key.trimmingCharacters(in: .whitespacesAndNewlines)
    if failure.status == 413 || server.lowercased().contains("too large") {
      return text("err_payload_too_large", lang)
    }
    if !key.isEmpty {
      if let localized = value(key, lang) { return localized }
      if normalize(lang) != "en" { return text("err_generic", lang) }
      if !server.isEmpty { return server }
    }
    switch failure.status {
    case 401:
      return text("err_unauthorized", lang)
    case 403:
      return text("err_forbidden", lang)
    case 404:
      return text("err_not_found", lang)
    case 502, 503, 504, 520, 522, 523, 530:
      return text("err_network", lang)
    default:
      break
    }
    if !server.isEmpty {
      if looksTechnical(server) { return text("err_generic", lang) }
      if normalize(lang) != "en" && isAsciiSentence(server) { return text("err_generic", lang) }
      return server
    }
    return text("err_generic", lang)
  }

  private static func looksTechnical(_ message: String) -> Bool {
    let lower = message.lowercased()
    if lower.contains("dioexception") || lower.contains("socketexception")
      || lower.contains("httpexception") || lower.contains("xmlhttprequest")
      || lower.contains("<html")
    {
      return true
    }
    return message.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "not found"
  }

  private static func isAsciiSentence(_ message: String) -> Bool {
    message.range(of: "^[A-Za-z0-9 ,.\\-_/]+$", options: .regularExpression) != nil
  }

  private static let table: [String: [String: String]] = [
    "en": [
      "chat": "Chat",
      "chat_empty": "No messages yet. Say hello to the buyer.",
      "empty": "Nothing here yet",
      "customer": "Customer",
      "type_message": "Type a message",
      "retry": "Retry",
      "send": "Send",
      "no_access": "You do not have access to this section.",
      "err_generic": "Something went wrong. Try again.",
      "err_network": "Network problem. Please try again.",
      "err_timeout": "The server took too long. Please try again.",
      "err_unauthorized": "Please sign in again.",
      "err_forbidden": "You do not have permission for this action.",
      "err_not_found": "This could not be found. Try again later.",
      "err_validation": "Please check the form and try again.",
      "err_order_not_found_org": "Order not found for your organization.",
      "err_payload_too_large": "Image is too large for upload. Try a smaller photo or fewer images.",
      "err_device_banned": "This device is blocked.",
    ],
    "ckb": [
      "chat": "گفتوگۆ",
      "chat_empty": "ھێشتا نامە نییە. سڵاو بە کڕیار بڵێ.",
      "empty": "ھیچ شتێک نییە",
      "customer": "کڕیار",
      "type_message": "نامە بنووسە",
      "retry": "ھەوڵ بدەرەوە",
      "send": "ناردن",
      "no_access": "دەستت بەم بەشە ناگات.",
      "err_generic": "ھەڵەیەک ڕوویدا. دووبارە ھەوڵ بدە.",
      "err_network": "کێشەی تۆڕ. دووبارە ھەوڵبدە.",
      "err_timeout": "سێرڤەر زۆر دواکەوت. دووبارە ھەوڵبدە.",
      "err_unauthorized": "تکایە دووبارە بچۆ ژوورەوە.",
      "err_forbidden": "دەسەڵاتت بۆ ئەم کردارە نییە.",
      "err_not_found": "نەدۆزرایەوە. دواتر ھەوڵ بدە.",
      "err_validation": "فۆرمەکە بپشکنە و دووبارە ھەوڵ بدە.",
      "err_order_not_found_org": "داواکاری بۆ ڕێکخراوەکەت نەدۆزرایەوە.",
      "err_payload_too_large": "وێنەکە زۆر گەورەیە. وێنەیەکی بچووکتر یان ژمارەیەکی کەمتر ھەڵبژێرە.",
      "err_device_banned": "ئەم ئامێرە قەدەغە کراوە.",
    ],
    "bad": [
      "chat": "گفتوگۆ",
      "chat_empty": "ھێشتا نامە نییە. سلاڤ بە کڕیار بڵێ.",
      "empty": "ھیچ شتێک نییە",
      "customer": "کڕیار",
      "type_message": "نامە بنووسە",
      "retry": "ھەوڵ بدەرەوە",
      "send": "ھنارتن",
      "no_access": "دەستت بەم بەشە ناگات.",
      "err_generic": "ھەڵەیەک ڕوویدا. ژنوو ھەوڵ بدە.",
      "err_network": "کێشەی تۆڕ. ژنوو ھەول بدە.",
      "err_timeout": "سێرڤەر گەلەک درەنگ کەت. ژنوو ھەول بدە.",
      "err_unauthorized": "ھیڤی دکەم ژنوو بچە ژوورێ.",
      "err_forbidden": "دەسەڵاتت بو ئەڤ کردارە نییە.",
      "err_not_found": "نەھاتە دیتن. پاشێ ھەوڵ بدە.",
      "err_validation": "فۆرمێ بپشکنە و ژنوو ھەوڵ بدە.",
      "err_order_not_found_org": "داخوازی بو ڕێکخراوا تە نەھاتە دیتن.",
      "err_payload_too_large": "وێنێ زۆر گەورەیە. وێنەیەکی بچووکتر یان ژمارەیەکی کەمتر ھەلبژێرە.",
      "err_device_banned": "ئەڤ ئامێرە ھاتییە قەدەغەکرن.",
    ],
    "ar": [
      "chat": "محادثة",
      "chat_empty": "لا رسائل بعد. قل مرحباً للمشتري.",
      "empty": "لا يوجد شيء بعد",
      "customer": "العميل",
      "type_message": "اكتب رسالة",
      "retry": "إعادة المحاولة",
      "send": "إرسال",
      "no_access": "ليس لديك صلاحية لهذا القسم.",
      "err_generic": "حدث خطأ. حاول مرة أخرى.",
      "err_network": "مشكلة في الشبكة. حاول مرة أخرى.",
      "err_timeout": "استغرق الخادم وقتاً طويلاً. حاول مرة أخرى.",
      "err_unauthorized": "يرجى تسجيل الدخول مرة أخرى.",
      "err_forbidden": "ليس لديك صلاحية لهذا الإجراء.",
      "err_not_found": "تعذر العثور على هذا. حاول لاحقاً.",
      "err_validation": "تحقق من النموذج وحاول مرة أخرى.",
      "err_order_not_found_org": "الطلب غير موجود لمؤسستك.",
      "err_payload_too_large": "الصورة كبيرة جداً للرفع. جرّب صورة أصغر أو عدداً أقل.",
      "err_device_banned": "هذا الجهاز محظور.",
    ],
  ]
}

enum OrderChatPalette {
  static let emerald = Color(red: 15 / 255, green: 118 / 255, blue: 110 / 255)
  static let ink = Color.black
  static let muted = Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255).opacity(0.60)
  static let line = Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255).opacity(0.29)
  static let shimmer = Color(red: 216 / 255, green: 216 / 255, blue: 222 / 255)
  static let shadow = Color(red: 15 / 255, green: 23 / 255, blue: 42 / 255).opacity(10 / 255)
}

enum OrderChatAPI {
  static let productionOrigin = "https://api.lanicenter.com"

  static func messagesPath(_ orderId: String) -> String {
    let allowed = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/?#"))
    let encoded = orderId.addingPercentEncoding(withAllowedCharacters: allowed) ?? orderId
    return "/api/orders/\(encoded)/messages"
  }

  static func list(
    base: String,
    orderId: String,
    token: String,
    lang: String,
    deviceId: String
  ) async throws -> [OrderChatMessage] {
    let json = try await request(
      method: "GET",
      base: base,
      path: messagesPath(orderId),
      body: nil,
      token: token,
      lang: lang,
      deviceId: deviceId,
      accept: "application/json"
    )
    return try OrderChatMessage.list(from: json)
  }

  static func post(
    base: String,
    orderId: String,
    body: String,
    token: String,
    lang: String,
    deviceId: String
  ) async throws -> OrderChatMessage {
    let json = try await request(
      method: "POST",
      base: base,
      path: messagesPath(orderId),
      body: ["body": body],
      token: token,
      lang: lang,
      deviceId: deviceId,
      accept: "application/json"
    )
    guard let map = json as? [String: Any] else {
      throw OrderChatFailure(status: 200, key: "err_generic", serverMessage: "")
    }
    if let nested = map["message"] as? [String: Any] {
      return OrderChatMessage.parse(nested)
    }
    return OrderChatMessage.parse(map)
  }

  static func watch(
    base: String,
    token: String,
    lang: String,
    deviceId: String,
    onEvent: @escaping @MainActor (String, [String: Any]) -> Void
  ) async -> OrderChatLiveEnd {
    let origin: String
    do {
      origin = try resolvedOrigin(base)
    } catch {
      return .failed
    }
    guard var components = URLComponents(string: origin + "/api/live") else { return .failed }
    components.queryItems = [URLQueryItem(name: "access_token", value: token)]
    guard let url = components.url else { return .failed }
    var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 3600)
    request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
    request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
    applyHeaders(&request, lang: lang, token: token, deviceId: deviceId, jsonBody: false)
    let configuration = URLSessionConfiguration.ephemeral
    configuration.timeoutIntervalForRequest = 3600
    configuration.timeoutIntervalForResource = 86_400
    configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
    let session = URLSession(configuration: configuration)
    return await withTaskCancellationHandler {
      defer { session.finishTasksAndInvalidate() }
      do {
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else { return .failed }
        if http.statusCode == 401 || http.statusCode == 403 { return .stop }
        guard http.statusCode == 200 else { return .failed }
        var parser = OrderChatSSE()
        for try await line in bytes.lines {
          if Task.isCancelled { return .stop }
          guard let event = parser.feed(line) else { continue }
          guard let data = event.body.data(using: .utf8),
                let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
          else { continue }
          await onEvent(event.name, json)
        }
        return .opened
      } catch is CancellationError {
        return .stop
      } catch let error as URLError where error.code == .cancelled {
        return .stop
      } catch {
        return .failed
      }
    } onCancel: {
      session.invalidateAndCancel()
    }
  }

  private static func request(
    method: String,
    base: String,
    path: String,
    body: [String: Any]?,
    token: String,
    lang: String,
    deviceId: String,
    accept: String
  ) async throws -> Any {
    let origin = try resolvedOrigin(base)
    guard let url = URL(string: origin + path) else {
      throw OrderChatFailure(status: 0, key: "err_generic", serverMessage: "")
    }
    var urlRequest = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
    urlRequest.httpMethod = method
    urlRequest.setValue(accept, forHTTPHeaderField: "Accept")
    applyHeaders(&urlRequest, lang: lang, token: token, deviceId: deviceId, jsonBody: body != nil)
    if let body {
      urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
      urlRequest.httpBody = try JSONSerialization.data(withJSONObject: body)
    }
    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await URLSession.shared.data(for: urlRequest)
    } catch is CancellationError {
      throw CancellationError()
    } catch let error as URLError where error.code == .cancelled {
      throw CancellationError()
    } catch let error as URLError where error.code == .timedOut {
      throw OrderChatFailure(status: 0, key: "err_timeout", serverMessage: "")
    } catch {
      throw OrderChatFailure(status: 0, key: "err_network", serverMessage: "")
    }
    guard let http = response as? HTTPURLResponse else {
      throw OrderChatFailure(status: 0, key: "err_network", serverMessage: "")
    }
    if !(200..<300).contains(http.statusCode) {
      throw decodedFailure(status: http.statusCode, data: data)
    }
    if data.isEmpty { return [String: Any]() }
    guard let json = try? JSONSerialization.jsonObject(with: data) else {
      throw OrderChatFailure(status: http.statusCode, key: "err_generic", serverMessage: "")
    }
    return json
  }

  private static func applyHeaders(
    _ request: inout URLRequest,
    lang: String,
    token: String,
    deviceId: String,
    jsonBody: Bool
  ) {
    request.setValue(OrderChatCopy.normalize(lang), forHTTPHeaderField: "Accept-Language")
    request.setValue("lanicenter-supplier-flutter", forHTTPHeaderField: "X-Client")
    request.setValue("LaniSupplier/1.0.47+52 (ios)", forHTTPHeaderField: "User-Agent")
    let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
    if !trimmed.isEmpty {
      request.setValue("Bearer \(trimmed)", forHTTPHeaderField: "Authorization")
    }
    let device = deviceId.trimmingCharacters(in: .whitespacesAndNewlines)
    if !device.isEmpty {
      request.setValue(device, forHTTPHeaderField: "X-Device-Id")
    }
    if !jsonBody {
      request.setValue(nil, forHTTPHeaderField: "Content-Type")
    }
  }

  private static func resolvedOrigin(_ raw: String) throws -> String {
    var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if value.isEmpty { value = productionOrigin }
    while value.hasSuffix("/") { value.removeLast() }
    guard let url = URL(string: value),
          let scheme = url.scheme?.lowercased(),
          scheme == "https" || scheme == "http",
          let host = url.host,
          !host.isEmpty
    else {
      throw OrderChatFailure(status: 0, key: "err_generic", serverMessage: "")
    }
    return value
  }

  private static func decodedFailure(status: Int, data: Data) -> OrderChatFailure {
    var key = ""
    var server = ""
    if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
      key = OrderChatJSON.string(json["errorKey"]).trimmingCharacters(in: .whitespacesAndNewlines)
      let error = OrderChatJSON.string(json["error"]).trimmingCharacters(in: .whitespacesAndNewlines)
      let message = OrderChatJSON.string(json["message"]).trimmingCharacters(in: .whitespacesAndNewlines)
      server = error.isEmpty ? message : error
    } else if let text = String(data: data, encoding: .utf8)?
      .trimmingCharacters(in: .whitespacesAndNewlines),
      !text.isEmpty,
      !text.contains("<")
    {
      server = text
    }
    return OrderChatFailure(status: status, key: key, serverMessage: server)
  }
}

@MainActor
final class OrderChatModel: ObservableObject {
  @Published var server: [OrderChatMessage] = []
  @Published var pending: [OrderChatMessage] = []
  @Published var phase: OrderChatPhase = .loading
  @Published var failure: OrderChatFailure?
  @Published var draft = ""
  @Published var sending = false
  @Published var sendFailure: OrderChatFailure?
  @Published var paneWidth: CGFloat = 320
  @Published var lang = "ckb"

  private var orderId = ""
  private var token = ""
  private var deviceId = ""
  private var baseURL = OrderChatAPI.productionOrigin
  private var generation = 0
  private var ticket = 0

  init(lang: String = "ckb") {
    self.lang = OrderChatCopy.normalize(lang)
  }

  var thread: [OrderChatMessage] {
    if pending.isEmpty { return server }
    let ids = Set(server.map(\.id))
    return server + pending.filter { !ids.contains($0.id) }
  }

  var canSend: Bool {
    !sending && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  func start(orderId: String, token: String, lang: String, deviceId: String, baseURL: String) async {
    ticket += 1
    let mine = ticket
    pending = []
    sending = false
    sendFailure = nil
    draft = ""
    server = []
    phase = .loading
    failure = nil
    self.orderId = orderId.trimmingCharacters(in: .whitespacesAndNewlines)
    self.token = token
    self.lang = OrderChatCopy.normalize(lang)
    self.deviceId = deviceId
    self.baseURL = baseURL
    async let live: Void = watch(ticket: mine)
    await reload(silent: false, ticket: mine)
    await live
  }

  func reload(silent: Bool, ticket mine: Int) async {
    guard ticket == mine else { return }
    generation += 1
    let gen = generation
    let keep = silent || !server.isEmpty || !pending.isEmpty
    if !keep {
      phase = .loading
      failure = nil
    }
    do {
      let rows = try await OrderChatAPI.list(
        base: baseURL,
        orderId: orderId,
        token: token,
        lang: lang,
        deviceId: deviceId
      )
      guard ticket == mine, gen == generation, !Task.isCancelled else { return }
      server = rows
      phase = .ready
      failure = nil
    } catch is CancellationError {
      return
    } catch let error as OrderChatFailure {
      guard ticket == mine, gen == generation, !Task.isCancelled else { return }
      apply(error, keep: keep)
    } catch {
      guard ticket == mine, gen == generation, !Task.isCancelled else { return }
      apply(OrderChatFailure(status: 0, key: "err_generic", serverMessage: ""), keep: keep)
    }
  }

  func send() async {
    let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty, !sending else { return }
    UIImpactFeedbackGenerator(style: .light).impactOccurred()
    let stamp = Int(Date().timeIntervalSince1970 * 1_000_000)
    let optimistic = OrderChatMessage(
      id: "pending-\(stamp)",
      senderType: "SELLER_STAFF",
      senderId: "",
      body: text,
      createdAt: Date()
    )
    pending.append(optimistic)
    sending = true
    draft = ""
    sendFailure = nil
    let mine = ticket
    do {
      _ = try await OrderChatAPI.post(
        base: baseURL,
        orderId: orderId,
        body: text,
        token: token,
        lang: lang,
        deviceId: deviceId
      )
      guard !Task.isCancelled else { return }
      pending.removeAll { $0.id == optimistic.id }
      sending = false
      await reload(silent: true, ticket: mine)
    } catch is CancellationError {
      return
    } catch let error as OrderChatFailure {
      pending.removeAll { $0.id == optimistic.id }
      if !Task.isCancelled {
        sendFailure = error
        sending = false
      }
    } catch {
      pending.removeAll { $0.id == optimistic.id }
      if !Task.isCancelled {
        sendFailure = OrderChatFailure(status: 0, key: "err_generic", serverMessage: "")
        sending = false
      }
    }
  }

  func retry() async {
    await reload(silent: false, ticket: ticket)
  }

  private func apply(_ error: OrderChatFailure, keep: Bool) {
    if keep && phase == .ready {
      sendFailure = error
      return
    }
    phase = .failed
    failure = error
  }

  private func watch(ticket mine: Int) async {
    var attempt = 0
    while ticket == mine && !Task.isCancelled {
      let outcome = await OrderChatAPI.watch(
        base: baseURL,
        token: token,
        lang: lang,
        deviceId: deviceId
      ) { [weak self] name, json in
        guard let self, self.ticket == mine else { return }
        guard OrderChatLive.shouldReload(eventName: name, json: json, orderId: self.orderId) else { return }
        Task { await self.reload(silent: true, ticket: mine) }
      }
      if outcome == .stop || Task.isCancelled || ticket != mine { return }
      if outcome == .opened { attempt = 0 }
      attempt = min(attempt + 1, 6)
      let seconds = min(60, max(3, 3 * (1 << min(attempt - 1, 5))))
      do {
        try await Task.sleep(nanoseconds: UInt64(seconds) * 1_000_000_000)
      } catch {
        return
      }
    }
  }
}

private struct OrderChatWidthKey: PreferenceKey {
  static var defaultValue: CGFloat = 0
  static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
    let next = nextValue()
    if next > 0 { value = next }
  }
}

struct OrderChatBubbleShape: Shape {
  var tailOnRight: Bool

  func path(in rect: CGRect) -> Path {
    let wide: CGFloat = 16
    let tight: CGFloat = 4
    let topLeft = wide
    let topRight = wide
    let bottomLeft = tailOnRight ? wide : tight
    let bottomRight = tailOnRight ? tight : wide
    var path = Path()
    let minX = rect.minX
    let minY = rect.minY
    let maxX = rect.maxX
    let maxY = rect.maxY
    guard rect.width > 8, rect.height > 8 else {
      path.addRoundedRect(in: rect, cornerSize: CGSize(width: 8, height: 8))
      return path
    }
    path.move(to: CGPoint(x: minX + topLeft, y: minY))
    path.addLine(to: CGPoint(x: maxX - topRight, y: minY))
    path.addArc(
      center: CGPoint(x: maxX - topRight, y: minY + topRight),
      radius: topRight,
      startAngle: Angle.radians(-.pi / 2),
      endAngle: Angle.radians(0),
      clockwise: false
    )
    path.addLine(to: CGPoint(x: maxX, y: maxY - bottomRight))
    path.addArc(
      center: CGPoint(x: maxX - bottomRight, y: maxY - bottomRight),
      radius: bottomRight,
      startAngle: Angle.radians(0),
      endAngle: Angle.radians(.pi / 2),
      clockwise: false
    )
    path.addLine(to: CGPoint(x: minX + bottomLeft, y: maxY))
    path.addArc(
      center: CGPoint(x: minX + bottomLeft, y: maxY - bottomLeft),
      radius: bottomLeft,
      startAngle: Angle.radians(.pi / 2),
      endAngle: Angle.radians(.pi),
      clockwise: false
    )
    path.addLine(to: CGPoint(x: minX, y: minY + topLeft))
    path.addArc(
      center: CGPoint(x: minX + topLeft, y: minY + topLeft),
      radius: topLeft,
      startAngle: Angle.radians(.pi),
      endAngle: Angle.radians(.pi * 3 / 2),
      clockwise: false
    )
    path.closeSubpath()
    return path
  }
}

struct OrderChatPressStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed ? 0.96 : 1)
      .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
  }
}

struct OrderChat: View {
  var orderId: String
  var token: String
  var lang: String
  var deviceId: String
  var baseURL: String

  @StateObject private var model: OrderChatModel

  init(
    orderId: String,
    token: String,
    lang: String = "ckb",
    deviceId: String = "",
    baseURL: String = OrderChatAPI.productionOrigin
  ) {
    self.orderId = orderId
    self.token = token
    self.lang = lang
    self.deviceId = deviceId
    self.baseURL = baseURL
    _model = StateObject(wrappedValue: OrderChatModel(lang: lang))
  }

  var body: some View {
    panel
      .environment(\.layoutDirection, OrderChatCopy.isRtl(model.lang) ? .rightToLeft : .leftToRight)
      .task(id: taskKey) {
        await model.start(
          orderId: orderId,
          token: token,
          lang: lang,
          deviceId: deviceId,
          baseURL: baseURL
        )
      }
  }

  private var taskKey: String {
    "\(orderId)|\(token)|\(lang)|\(deviceId)|\(baseURL)"
  }

  private var panel: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(OrderChatCopy.text("chat", model.lang))
        .font(.system(size: 16, weight: .bold))
        .foregroundStyle(OrderChatPalette.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 8)
      thread
        .padding(.top, 8)
      if let sendFailure = model.sendFailure {
        Text(OrderChatCopy.explain(sendFailure, model.lang))
          .font(.system(size: 13))
          .foregroundStyle(OrderChatPalette.muted)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.top, 8)
      }
      composer
        .padding(.top, 10)
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 12)
    .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    .shadow(color: OrderChatPalette.shadow, radius: 8, x: 0, y: 2)
    .background(
      GeometryReader { geo in
        Color.clear.preference(key: OrderChatWidthKey.self, value: geo.size.width)
      }
    )
    .onPreferenceChange(OrderChatWidthKey.self) { width in
      if width > 0, abs(width - model.paneWidth) > 0.5 {
        model.paneWidth = width
      }
    }
  }

  @ViewBuilder
  private var thread: some View {
    switch model.phase {
    case .loading:
      VStack(spacing: 10) {
        ForEach(0..<3, id: \.self) { index in
          RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(OrderChatPalette.shimmer)
            .frame(height: 48)
            .frame(maxWidth: index == 1 ? 180 : .infinity, alignment: index == 0 ? .leading : .trailing)
        }
      }
      .padding(.vertical, 4)
    case .failed:
      failureBody
    case .ready:
      if model.thread.isEmpty {
        Text(OrderChatCopy.softMin("chat_empty", fallback: "empty", model.lang))
          .font(.system(size: 15))
          .foregroundStyle(OrderChatPalette.muted)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.vertical, 12)
      } else {
        VStack(spacing: 0) {
          ForEach(model.thread) { message in
            bubble(message)
          }
        }
      }
    }
  }

  private var failureBody: some View {
    let denied = model.failure?.status == 403
    let message = denied
      ? OrderChatCopy.text("no_access", model.lang)
      : OrderChatCopy.explain(model.failure ?? OrderChatFailure(status: 0, key: "err_generic", serverMessage: ""), model.lang)
    return VStack(spacing: 12) {
      Image(systemName: denied ? "lock" : "exclamationmark.circle")
        .font(.system(size: 28))
        .foregroundStyle(OrderChatPalette.emerald)
      Text(message)
        .font(.system(size: 15))
        .foregroundStyle(OrderChatPalette.muted)
        .multilineTextAlignment(.center)
      if !denied {
        Button {
          Task { await model.retry() }
        } label: {
          Text(OrderChatCopy.text("retry", model.lang))
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 20)
            .frame(height: 44)
            .background(OrderChatPalette.emerald, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(OrderChatPressStyle())
      }
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 12)
  }

  private func bubble(_ message: OrderChatMessage) -> some View {
    let mine = message.isStaff
    let rtl = OrderChatCopy.isRtl(model.lang)
    let cap = max(model.paneWidth * 0.78, 120)
    return HStack(alignment: .top, spacing: 0) {
      if mine { Spacer(minLength: 0) }
      VStack(alignment: mine ? .trailing : .leading, spacing: 4) {
        if !mine {
          Text(OrderChatCopy.text("customer", model.lang))
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(OrderChatPalette.emerald)
        }
        Text(message.body)
          .font(.system(size: 14.5))
          .lineSpacing(5)
          .foregroundStyle(mine ? Color.white : OrderChatPalette.ink)
          .multilineTextAlignment(.leading)
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 10)
      .background(
        OrderChatBubbleShape(tailOnRight: mine != rtl)
          .fill(mine ? OrderChatPalette.emerald : Color.white)
      )
      .overlay(
        OrderChatBubbleShape(tailOnRight: mine != rtl)
          .stroke(mine ? Color.clear : OrderChatPalette.line, lineWidth: mine ? 0 : 1)
      )
      .shadow(color: OrderChatPalette.shadow, radius: 8, x: 0, y: 2)
      .frame(maxWidth: cap, alignment: mine ? .trailing : .leading)
      .opacity(message.pending ? 0.72 : 1)
      .animation(.easeOut(duration: 0.2), value: message.pending)
      if !mine { Spacer(minLength: 0) }
    }
    .padding(.vertical, 5)
  }

  private var composer: some View {
    HStack(alignment: .bottom, spacing: 8) {
      field
      Button {
        Task { await model.send() }
      } label: {
        ZStack {
          if model.sending {
            ProgressView()
              .progressViewStyle(.circular)
              .tint(Color.white)
              .frame(width: 18, height: 18)
          } else {
            Image(systemName: "paperplane.fill")
              .font(.system(size: 20))
              .foregroundStyle(Color.white)
          }
        }
        .frame(width: 48, height: 48)
        .background(
          model.canSend ? OrderChatPalette.emerald : OrderChatPalette.emerald.opacity(0.55),
          in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
      }
      .buttonStyle(OrderChatPressStyle())
      .disabled(!model.canSend)
      .accessibilityLabel(OrderChatCopy.text("send", model.lang))
    }
  }

  @ViewBuilder
  private var field: some View {
    let hint = OrderChatCopy.text("type_message", model.lang)
    Group {
      if #available(iOS 16.0, *) {
        TextField(hint, text: $model.draft, axis: .vertical)
          .lineLimit(1...4)
      } else {
        TextField(hint, text: $model.draft)
      }
    }
    .font(.system(size: 16))
    .foregroundStyle(OrderChatPalette.ink)
    .disabled(model.sending)
    .padding(.horizontal, 12)
    .padding(.vertical, 10)
    .frame(minHeight: 48)
    .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    .shadow(color: OrderChatPalette.shadow, radius: 8, x: 0, y: 2)
  }
}
