import AVFoundation
import Foundation
import PhotosUI
import SwiftUI
import UIKit

// Buyer support thread + Lani assistant.
// Paths match support_chat_service.dart, support_cable_client.dart, and ai_assistant_service.dart.

enum ChatCopy {
  static let back = "گەڕانەوە"
  static let help = "یارمەتی"
  static let loadFail = "نەتوانرا نامەکان بھێنرێن"
  static let sendFail = "نەتوانرا بنێردرێت، دووبارە ھەوڵ بدە"
  static let connectionLost = "پەیوەندی پچڕا، دووبارە ھەوڵ دەدەین…"
  static let headerFallback = "پشتگیری Lani"
  static let liveChat = "پشتگیری ڕاستەوخۆ"
  static let unavailable = "پشتگیری ڕاستەوخۆ کاتییەک بەردەست نییە. WhatsApp بەکاربھێنە یان دواتر ھەوڵ بدە."
  static let hint = "نامەکەت بنووسە…"
  static let openFailed = "نەتوانرا پشتگیری بکرێتەوە"
  static let replyEta = "زۆرجار لە چەند خولەکدا وەڵام دەدەینەوە"
  static let welcomeBody = "پرسیار بکە دەربارەی داواکاری، گەیاندن، یان ھەژمارەکەت."
  static let reach = "ڕێگەیەک بۆ تیمەکە دابنێ تا پەیوەندیت پێوە بکات"
  static let emailNotify = "ئاگاداری بە ئیمەیڵ وەربگرە"
  static let agentOnline = "بریکار ئۆنلاینە، وەڵام خێرا"
  static let typing = "{name} دەنووسێت…"
  static let csatBody = "پشتگیرییەکە چۆن بوو؟"
  static let csatSubmit = "ناردنی ھەڵسەنگاندن"
  static let csatThanks = "سوپاس بۆ بۆچوونەکەت"
  static let csatTitle = "ھەڵسەنگاندنی گفتوگۆ"
  static let resolved = "گفتوگۆ کۆتایی ھات"
  static let offlineStatus = "دەرەوەی کاتژمێری کار"
  static let offlineBody = "پشتگیری ئێستا دەرەوەی کاتژمێری کارە. نامە بنێرە؛ کاتێک بگەڕێینەوە وەڵامت دەدەینەوە."
  static let idCopied = "ناسنامەی پشتگیری کۆپی کرا"
  static let copyId = "کۆپیکردنی ناسنامەی پشتگیری"
  static let copyText = "کۆپی"
  static let retry = "دووبارە ھەوڵبدەرەوە"
  static let send = "ناردن"
  static let cart = "سەبەتە"
  static let orders = "داواکارییەکانم"
  static let plus = "Market Plus"
  static let openProduct = "کردنەوەی بەرھەم"
  static let openSearch = "کردنەوەی گەڕان"
  static let wishlist = "دڵخوازەکان"
  static let human = "قسە لەگەڵ مرۆڤ"
  static let chipCod = "پارەدان لە کاتی گەیاندن چۆن کار دەکات؟"
  static let chipFind = "مۆبایلێک لە ژێر 300,000 دینار"
  static let chipOrders = "داواکارییەکانم لە کوێن؟"
  static let newChat = "گفتوگۆی نوێ"
  static let history = "مێژووی گفتوگۆ"
  static let clear = "سڕینەوەی گفتوگۆ"
  static let emptyReply = "نەمتوانی وەڵام بنووسم. دووبارە ھەوڵبدەرەوە یان گەڕان بکەرەوە."
  static let askHint = "ھەر پرسیارێک دەربارەی کڕین…"
  static let loginRequired = "بۆ یاریدەدەری زیرەک بچۆ ژوورەوە"
  static let quota = "سنووری ڕۆژانەی AI تەواو بوو. سبەینێ ھەوڵبدەرەوە یان Market Plus وەربگرە."
  static let quotaPlus = "سنووری خۆڕایی AI تەواو بوو. Market Plus وەربگرە بۆ گفتوگۆی زیاتر."
  static let showProducts = "پیشاندانی {count} بەرھەم"
  static let thinking = "بیرکردنەوە…"
  static let title = "Lani"
  static let aiUnavailable = "یاریدەدەری زیرەک ئێستا بەردەست نییە. گەڕان یان پشتگیری مرۆیی تاقی بکەرەوە."
  static let welcome = "سڵاو، من Laniم. پێم بڵێ لە فرۆشگا چی دەتەوێت."
  static let voiceHint = "دەست بھێڵە یان پەنجە بنێ بۆ تۆمارکردنی نامەی دەنگی"
  static let listening = "گوێت لێدەگرم…"
  static let voiceToText = "نامەی دەنگی دەگۆڕدرێت بۆ نووسین…"
  static let voiceSend = "وەک نووسین بنێرە"
  static let voiceEmpty = "ھیچ قسەیەک نەبیسترا. دووبارە ھەوڵبدەرەوە."
  static let voiceUnavailable = "تۆماری دەنگ لەم ئامێرەدا بەردەست نییە."
  static let live = "قسەی ڕاستەوخۆ"
  static let liveListen = "گوێت لێدەگرم"
  static let liveSpeak = "قسە دەکەم"
  static let liveEnd = "کۆتایی"
  static let liveInterrupt = "پەنجە بنێ بۆ بڕینەوە"
  static let buy = "ئێستا بکڕە"
  static let checkout = "تەواوکردنی کڕین"
  static let cancel = "ھەڵوەشاندنەوە"
  static let report = "ڕاپۆرتی کێشە"
  static let search = "گەڕان"
  static let iqd = "دینار"
  static let missed = "نەمبیست، دووبارە بڵێ گیان."
  static let hello = "سڵاو، چۆنیت؟"
  static let piece = "دانە"
  static let errGeneric = "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
  static let errNetwork = "کێشەی ھێڵی ئینتەرنێت ھەیە. تکایە دووبارە ھەوڵبدەرەوە."
  static let errTimeout = "وەڵامەکە زۆر دواکەوت. دووبارە ھەوڵبدەرەوە."
  static let errUnauthorized = "تکایە دووبارە بچۆ ژوورەوە."
  static let stPending = "چاوەڕوانکراو"
  static let stAwaiting = "چاوەڕوانی پارەدان"
  static let stConfirmed = "پشتڕاستکراوە"
  static let stShipped = "نێردراوە"
  static let stDelivered = "گەیشتووە"
  static let stReturned = "داوای گەڕاندنەوە کراوە"
  static let stCancelled = "ھەڵوەشاوەتەوە"
  static let stUnknown = "نوێکردنەوەی دۆخ"
}

enum ChatInk {
  static let ocean = Color(red: 37 / 255, green: 99 / 255, blue: 235 / 255)
  static let canvas = Color(red: 242 / 255, green: 242 / 255, blue: 247 / 255)
  static let ink = Color(red: 28 / 255, green: 28 / 255, blue: 30 / 255)
  static let secondary = Color(red: 107 / 255, green: 114 / 255, blue: 128 / 255)
  static let warningSoft = Color(red: 1, green: 247 / 255, blue: 237 / 255)
  static let warningDeep = Color(red: 194 / 255, green: 65 / 255, blue: 12 / 255)
  static let warningInk = Color(red: 154 / 255, green: 52 / 255, blue: 18 / 255)
  static let online = Color(red: 34 / 255, green: 197 / 255, blue: 94 / 255)
}

enum ChatLocale {
  static var code: String {
    let raw = (UserDefaults.standard.string(forKey: "sysLang") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    switch raw {
    case "en", "ar", "ckb", "bad": return raw
    case "kmr", "hac": return "ckb"
    default: return "ckb"
    }
  }

  static var rtl: Bool {
    Locale.current.language.languageCode?.identifier != "en"
  }

  static var kurdishItems: Bool {
    let value = code
    return value == "ckb" || value == "bad" || value == "hac"
  }
}

enum LaniChatPaths {
  static let session = "/api/support/chat/session"
  static let messages = "/api/support/chat/messages"
  static let typing = "/api/support/chat/typing"
  static let identify = "/api/support/chat/identify"
  static let draft = "/api/support/live-draft"
  static let aiChat = "/api/storefront/ai-chat"
  static let aiSpeech = "/api/storefront/ai-speech"
  static let aiTranscribe = "/api/storefront/ai-transcribe"
  static let me = "/api/storefront/auth/me"
  static let cart = "/api/storefront/cart"
  static let telemetry = "/api/storefront/telemetry"
  static let help = "https://support.lanicenter.com/help"
  static let site = "https://lanicenter.com"
  static let cableFallback = "wss://support.lanicenter.com/cable"
  static func csat(_ id: Int) -> String { "/api/support/chat/messages/\(id)/csat" }
}

enum LaniChatDestination: Equatable {
  case search(query: String, productIds: [String])
  case product(String)
  case cart
  case checkout
  case orders
  case wishlist
  case plus
  case reportBug(errorKey: String?)
}

enum LaniChatBridge {
  static var navigate: (LaniChatDestination) -> Void = { _ in }
}

struct ChatFailure: Error {
  let code: Int
  let json: [String: Any]?
  let transport: Bool
}

enum J {
  static func str(_ any: Any?) -> String {
    switch any {
    case let value as String:
      return value == "null" ? "" : value
    case let value as NSNumber:
      return value.stringValue
    default:
      return ""
    }
  }

  static func int(_ any: Any?) -> Int? {
    switch any {
    case let value as Int:
      return value
    case let value as NSNumber:
      if any is Bool { return nil }
      return value.intValue
    case let value as String:
      return Int(value.trimmingCharacters(in: .whitespacesAndNewlines))
    default:
      return nil
    }
  }

  static func double(_ any: Any?) -> Double {
    switch any {
    case let value as NSNumber:
      return value.doubleValue
    case let value as String:
      return Double(value) ?? 0
    default:
      return 0
    }
  }

  static func doubleOpt(_ any: Any?) -> Double? {
    if any == nil || any is NSNull { return nil }
    switch any {
    case let value as NSNumber:
      return value.doubleValue
    case let value as String:
      return Double(value)
    default:
      return nil
    }
  }

  static func bool(_ any: Any?) -> Bool {
    switch any {
    case let value as Bool:
      return value
    case let value as NSNumber:
      return value.boolValue
    default:
      return false
    }
  }

  static func obj(_ any: Any?) -> [String: Any]? {
    any as? [String: Any]
  }

  static func present(_ any: Any?) -> Bool {
    if any == nil || any is NSNull { return false }
    return true
  }
}

func chatTrim(_ value: String?) -> String {
  (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
}

func chatRtl(_ value: String) -> Bool {
  value.unicodeScalars.contains { scalar in
    (0x0600 ... 0x06FF).contains(Int(scalar.value))
      || (0x0750 ... 0x077F).contains(Int(scalar.value))
      || (0x08A0 ... 0x08FF).contains(Int(scalar.value))
      || (0xFB50 ... 0xFDFF).contains(Int(scalar.value))
      || (0xFE70 ... 0xFEFF).contains(Int(scalar.value))
  }
}

func chatMoney(_ value: Double) -> String {
  let fmt = NumberFormatter()
  fmt.locale = Locale(identifier: "en_US_POSIX")
  fmt.numberStyle = .decimal
  fmt.maximumFractionDigits = value.rounded() == value ? 0 : 2
  let digits = fmt.string(from: NSNumber(value: value)) ?? String(Int(value))
  return "\(digits) \(ChatCopy.iqd)"
}

func chatOrderStatus(_ status: String) -> String {
  switch status.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
  case "PENDING": return ChatCopy.stPending
  case "AWAITING_PAYMENT": return ChatCopy.stAwaiting
  case "PROCESSING", "CONFIRMED", "PAID": return ChatCopy.stConfirmed
  case "SHIPPED", "DISPATCHED", "OUT_FOR_DELIVERY": return ChatCopy.stShipped
  case "DELIVERED": return ChatCopy.stDelivered
  case "RETURNED": return ChatCopy.stReturned
  case "CANCELLED", "CANCELED", "FAILED": return ChatCopy.stCancelled
  case "": return ChatCopy.stUnknown
  default: return ChatCopy.stUnknown
  }
}

func chatMedia(_ path: String?) -> URL? {
  let raw = chatTrim(path)
  if raw.isEmpty { return nil }
  if raw.hasPrefix("//") { return URL(string: "https:\(raw)") }
  if raw.hasPrefix("http://") || raw.hasPrefix("https://") { return URL(string: raw) }
  let base = LaniAPI.base
  let origin = base.scheme.flatMap { scheme in base.host.map { host in
    var text = "\(scheme)://\(host)"
    if let port = base.port { text += ":\(port)" }
    return text
  } } ?? base.absoluteString
  if raw.hasPrefix("/") { return URL(string: origin + raw) }
  return URL(string: origin + "/" + raw)
}

func chatItems(_ raw: String) -> String {
  var text = raw.replacingOccurrences(of: "LC-[0-9A-Fa-f]+", with: "", options: .regularExpression)
  text = text.replacingOccurrences(of: "\\s*[—–-]\\s*", with: " ", options: .regularExpression)
  if ChatLocale.kurdishItems {
    text = text.replacingOccurrences(
      of: "(\\d+)\\s*x\\b",
      with: "$1 \(ChatCopy.piece)",
      options: [.regularExpression, .caseInsensitive]
    )
  }
  return text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
    .trimmingCharacters(in: .whitespacesAndNewlines)
}

func chatHear(_ raw: String) -> String {
  let text = chatTrim(raw)
  if text.isEmpty || text.count > 28 { return text }
  let hello = text.range(of: "سلام|سلا|صلات|صلاه|سڵاو", options: .regularExpression) != nil
  let how = text.range(of: "جوني|جونی|چوني|چۆن", options: .regularExpression) != nil
    && text.contains("باش")
  if !hello && !how { return text }
  return ChatCopy.hello
}

func chatApiMessage(_ error: Error) -> String {
  if let url = error as? URLError, url.code == .timedOut { return ChatCopy.errTimeout }
  guard let fail = error as? ChatFailure else {
    return ChatCopy.errNetwork
  }
  if fail.transport { return ChatCopy.errNetwork }
  let key = chatTrim(J.str(fail.json?["errorKey"]).isEmpty ? J.str(fail.json?["error_key"]) : J.str(fail.json?["errorKey"]))
  switch key {
  case "err_generic": return ChatCopy.errGeneric
  case "err_network": return ChatCopy.errNetwork
  case "err_timeout": return ChatCopy.errTimeout
  case "err_unauthorized": return ChatCopy.errUnauthorized
  case "err_ai_unavailable": return ChatCopy.aiUnavailable
  case "err_ai_quota": return ChatCopy.quota
  case "err_ai_plus_required": return ChatCopy.quotaPlus
  default: break
  }
  if [502, 503, 504, 520, 522, 523, 530].contains(fail.code) { return ChatCopy.errNetwork }
  if fail.code == 401 || fail.code == 403 { return ChatCopy.errUnauthorized }
  let server = J.str(fail.json?["error"])
  if server.unicodeScalars.contains(where: { $0.value > 127 }) { return server }
  return ChatCopy.errGeneric
}

func chatDate(_ any: Any?) -> Date {
  if let n = J.int(any) {
    let ms = n > 20_000_000_000 ? n : n * 1000
    return Date(timeIntervalSince1970: Double(ms) / 1000)
  }
  let raw = J.str(any)
  if raw.isEmpty { return Date() }
  let iso = ISO8601DateFormatter()
  iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
  if let date = iso.date(from: raw) { return date }
  iso.formatOptions = [.withInternetDateTime]
  if let date = iso.date(from: raw) { return date }
  return Date()
}

func chatCableURL(from raw: String?) -> URL {
  let trimmed = chatTrim(raw)
  if !trimmed.isEmpty, let url = URL(string: trimmed), url.host != nil { return url }
  if let fromPlist = Bundle.main.object(forInfoDictionaryKey: "SUPPORT_CHAT_BASE") as? String {
    let value = chatTrim(fromPlist)
    if let parsed = URL(string: value), let host = parsed.host, !host.isEmpty {
      let scheme = parsed.scheme == "http" ? "ws" : "wss"
      var parts = URLComponents()
      parts.scheme = scheme
      parts.host = host
      if let port = parsed.port { parts.port = port }
      parts.path = "/cable"
      if let url = parts.url { return url }
    }
  }
  return URL(string: LaniChatPaths.cableFallback) ?? LaniAPI.base
}

func chatWhatsAppDigits() -> String {
  let raw = (Bundle.main.object(forInfoDictionaryKey: "SUPPORT_WHATSAPP") as? String) ?? "9647711095000"
  return raw.filter(\.isNumber)
}

enum LaniChatApi {
  static func openSession(
    buyerId: String?,
    name: String?,
    phone: String?,
    email: String?,
    orderId: String?,
    source: String?
  ) async throws -> SupportSession {
    var body: [String: Any] = [:]
    if let buyerId, !chatTrim(buyerId).isEmpty { body["buyerId"] = buyerId }
    if let name, !chatTrim(name).isEmpty { body["name"] = name }
    if let phone, !chatTrim(phone).isEmpty { body["phone"] = phone }
    if let email, !chatTrim(email).isEmpty { body["email"] = email }
    if let orderId, !chatTrim(orderId).isEmpty { body["orderId"] = orderId }
    if let source, !chatTrim(source).isEmpty { body["source"] = source }
    let json = try await json(
      path: LaniChatPaths.session,
      method: "POST",
      body: body,
      auth: false,
      support: nil,
      timeout: 50
    )
    let token = J.str(json["authToken"])
    if token.isEmpty {
      throw ChatFailure(code: 0, json: json, transport: true)
    }
    return SupportSession(json: json, token: token)
  }

  static func listMessages(_ token: String) async throws -> [SupportMessage] {
    let payload = try await anyJSON(
      path: LaniChatPaths.messages,
      method: "GET",
      body: nil,
      auth: false,
      support: token,
      timeout: 50
    )
    return SupportMessage.list(payload)
  }

  static func send(_ token: String, content: String) async throws -> SupportMessage? {
    let json = try await json(
      path: LaniChatPaths.messages,
      method: "POST",
      body: ["content": content],
      auth: false,
      support: token,
      timeout: 50
    )
    return SupportMessage(json: json)
  }

  static func sendFile(_ token: String, data: Data, fileName: String, content: String?) async throws -> SupportMessage? {
    let payload = try await multipart(
      path: LaniChatPaths.messages,
      token: token,
      file: data,
      fileName: fileName,
      content: content,
      timeout: 50
    )
    guard let json = payload as? [String: Any] else { return nil }
    return SupportMessage(json: json)
  }

  static func submitCsat(token: String, messageId: Int, rating: Int, feedback: String?) async throws {
    var body: [String: Any] = ["rating": rating]
    let note = chatTrim(feedback)
    if !note.isEmpty { body["feedback"] = note }
    _ = try await json(
      path: LaniChatPaths.csat(messageId),
      method: "PATCH",
      body: body,
      auth: false,
      support: token,
      timeout: 50
    )
  }

  static func setTyping(_ token: String, _ typing: Bool) async {
    do {
      _ = try await json(
        path: LaniChatPaths.typing,
        method: "POST",
        body: ["typing": typing],
        auth: false,
        support: token,
        timeout: 20
      )
    } catch {}
  }

  static func identify(
    token: String,
    buyerId: String?,
    name: String?,
    phone: String?,
    email: String?,
    orderId: String?,
    source: String?
  ) async {
    var body: [String: Any] = [:]
    if let buyerId { body["buyerId"] = buyerId }
    if let name { body["name"] = name }
    if let phone { body["phone"] = phone }
    if let email { body["email"] = email }
    if let orderId { body["orderId"] = orderId }
    if let source { body["source"] = source }
    do {
      _ = try await json(
        path: LaniChatPaths.identify,
        method: "PATCH",
        body: body,
        auth: false,
        support: token,
        timeout: 20
      )
    } catch {}
  }

  static func postDraft(_ body: [String: Any], deleting: Bool) async {
    do {
      _ = try await json(
        path: LaniChatPaths.draft,
        method: deleting ? "DELETE" : "POST",
        body: body,
        auth: false,
        support: nil,
        timeout: 20
      )
    } catch {}
  }

  static func profile() async -> (id: String, name: String, phone: String, email: String)? {
    guard LaniSession.signedIn else { return nil }
    do {
      let json = try await json(path: LaniChatPaths.me, method: "GET", body: nil, auth: true, support: nil, timeout: 20)
      let buyer = J.obj(json["buyer"]) ?? json
      let id = J.str(buyer["id"])
      if id.isEmpty { return nil }
      return (id, J.str(buyer["name"]), J.str(buyer["phone"]), J.str(buyer["email"]))
    } catch {
      return nil
    }
  }

  static func cartReady() async -> Bool {
    do {
      _ = try await json(path: LaniChatPaths.cart, method: "GET", body: nil, auth: true, support: nil, timeout: 20)
      return true
    } catch {
      return false
    }
  }

  static func chat(
    message: String,
    locale: String,
    history: [[String: String]],
    focus: [String],
    variantId: String?,
    orderId: String?,
    command: [String: Any]?,
    imageBase64: String?,
    spoken: Bool
  ) async throws -> AiReply {
    var body: [String: Any] = [
      "message": chatTrim(message),
      "locale": locale,
      "history": history,
    ]
    if !focus.isEmpty { body["focusProductIds"] = focus }
    if let variantId, !variantId.isEmpty { body["variantId"] = variantId }
    if let orderId, !orderId.isEmpty { body["orderId"] = orderId }
    if let command { body["command"] = command }
    if let imageBase64, !imageBase64.isEmpty { body["imageBase64"] = imageBase64 }
    if spoken { body["spoken"] = true }
    let json = try await json(
      path: LaniChatPaths.aiChat,
      method: "POST",
      body: body,
      auth: true,
      support: nil,
      timeout: spoken ? 65 : 55
    )
    return AiReply(json: json)
  }

  static func speak(_ text: String) async throws -> Data {
    let data = try await bytes(
      path: LaniChatPaths.aiSpeech,
      method: "POST",
      query: [],
      body: ["text": chatTrim(text)],
      timeout: 45
    )
    if data.count < 32 { throw ChatFailure(code: 0, json: nil, transport: true) }
    return data
  }

  static func speakPcm(_ text: String) async throws -> Data {
    let data = try await bytes(
      path: LaniChatPaths.aiSpeech,
      method: "POST",
      query: [URLQueryItem(name: "stream", value: "1")],
      body: ["text": chatTrim(text)],
      timeout: 40
    )
    if data.isEmpty { throw ChatFailure(code: 0, json: nil, transport: true) }
    return data
  }

  static func transcribe(_ wav: Data) async throws -> String {
    let json = try await json(
      path: LaniChatPaths.aiTranscribe,
      method: "POST",
      body: ["wavBase64": wav.base64EncodedString()],
      auth: true,
      support: nil,
      timeout: 50
    )
    return chatTrim(J.str(json["text"]))
  }

  static func logAi(modelUsed: Bool, products: Int, tookMs: Int, remaining: Int?, plus: Bool) async {
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    let meta: [String: Any] = [
      "modelUsed": modelUsed,
      "nProducts": products,
      "tookMs": tookMs,
      "remaining": remaining ?? NSNull(),
      "plusActive": plus,
    ]
    let body: [String: Any] = [
      "kind": "event",
      "name": "ai_chat",
      "meta": meta,
      "platform": "ios",
      "appVersion": version,
    ]
    _ = try? await json(path: LaniChatPaths.telemetry, method: "POST", body: body, auth: true, support: nil, timeout: 4)
  }

  private static func json(
    path: String,
    method: String,
    body: [String: Any]?,
    auth: Bool,
    support: String?,
    timeout: TimeInterval
  ) async throws -> [String: Any] {
    let payload = try await anyJSON(path: path, method: method, body: body, auth: auth, support: support, timeout: timeout)
    return J.obj(payload) ?? [:]
  }

  private static func anyJSON(
    path: String,
    method: String,
    body: [String: Any]?,
    auth: Bool,
    support: String?,
    timeout: TimeInterval
  ) async throws -> Any? {
    let data = try JSONSerialization.data(withJSONObject: body ?? [:])
    let sendBody = body == nil && method == "GET" ? nil : data
    let type = sendBody == nil ? nil : "application/json"
    let (code, payload, _) = try await perform(
      path: path,
      method: method,
      query: [],
      body: method == "GET" ? nil : sendBody,
      contentType: method == "GET" ? nil : type,
      auth: auth,
      support: support,
      timeout: timeout
    )
    if !(200 ... 299).contains(code) {
      throw ChatFailure(code: code, json: payload as? [String: Any], transport: false)
    }
    return payload
  }

  private static func bytes(
    path: String,
    method: String,
    query: [URLQueryItem],
    body: [String: Any],
    timeout: TimeInterval
  ) async throws -> Data {
    let data = try JSONSerialization.data(withJSONObject: body)
    let (code, payload, raw) = try await perform(
      path: path,
      method: method,
      query: query,
      body: data,
      contentType: "application/json",
      auth: true,
      support: nil,
      timeout: timeout
    )
    if !(200 ... 299).contains(code) {
      throw ChatFailure(code: code, json: payload as? [String: Any], transport: false)
    }
    return raw
  }

  private static func multipart(
    path: String,
    token: String,
    file: Data,
    fileName: String,
    content: String?,
    timeout: TimeInterval
  ) async throws -> Any? {
    let boundary = "LaniBoundary\(UUID().uuidString.replacingOccurrences(of: "-", with: ""))"
    var body = Data()
    let note = chatTrim(content)
    if !note.isEmpty {
      body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"content\"\r\n\r\n\(note)\r\n".utf8))
    }
    let safeName = fileName.replacingOccurrences(of: "\"", with: "")
    body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(safeName)\"\r\nContent-Type: application/octet-stream\r\n\r\n".utf8))
    body.append(file)
    body.append(Data("\r\n--\(boundary)--\r\n".utf8))
    let (code, payload, _) = try await perform(
      path: path,
      method: "POST",
      query: [],
      body: body,
      contentType: "multipart/form-data; boundary=\(boundary)",
      auth: false,
      support: token,
      timeout: timeout
    )
    if !(200 ... 299).contains(code) {
      throw ChatFailure(code: code, json: payload as? [String: Any], transport: false)
    }
    return payload
  }

  private static func perform(
    path: String,
    method: String,
    query: [URLQueryItem],
    body: Data?,
    contentType: String?,
    auth: Bool,
    support: String?,
    timeout: TimeInterval
  ) async throws -> (Int, Any?, Data) {
    guard var parts = URLComponents(url: LaniAPI.base, resolvingAgainstBaseURL: false) else {
      throw ChatFailure(code: 0, json: nil, transport: true)
    }
    let extra = path.split(separator: "/").map(String.init).filter { !$0.isEmpty }.joined(separator: "/")
    parts.path = "/" + extra
    if !query.isEmpty { parts.queryItems = query }
    guard let url = parts.url else { throw ChatFailure(code: 0, json: nil, transport: true) }
    var request = URLRequest(url: url)
    request.httpMethod = method
    request.timeoutInterval = timeout
    request.cachePolicy = .reloadIgnoringLocalCacheData
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue("lanicenter-flutter", forHTTPHeaderField: "X-Client")
    if path.hasPrefix("/api/storefront") {
      request.setValue("ckb", forHTTPHeaderField: "Accept-Language")
    }
    if auth, let token = LaniSession.token, !token.isEmpty {
      request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    }
    if let support, !support.isEmpty {
      request.setValue(support, forHTTPHeaderField: "X-Support-Token")
    }
    if let contentType { request.setValue(contentType, forHTTPHeaderField: "Content-Type") }
    request.httpBody = body
    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await URLSession.shared.data(for: request)
    } catch {
      throw ChatFailure(code: 0, json: nil, transport: true)
    }
    let code = (response as? HTTPURLResponse)?.statusCode ?? 0
    let parsed: Any? = data.isEmpty ? nil : (try? JSONSerialization.jsonObject(with: data))
    return (code, parsed, data)
  }
}

struct SupportSession {
  let authToken: String
  let pubsubToken: String?
  let contactId: Int?
  let welcomeTitle: String
  let welcomeTagline: String
  let outOfOffice: String
  let csatEnabled: Bool
  let workingHoursEnabled: Bool
  let cableURL: URL

  init(json: [String: Any], token: String) {
    authToken = token
    let pub = chatTrim(J.str(json["pubsubToken"]))
    pubsubToken = pub.isEmpty ? nil : pub
    contactId = J.int(json["contactId"])
    let title = J.str(json["welcomeTitle"])
    welcomeTitle = title.isEmpty ? "Lani Support" : title
    welcomeTagline = J.str(json["welcomeTagline"])
    outOfOffice = J.str(json["outOfOfficeMessage"])
    csatEnabled = J.bool(json["csatEnabled"])
    workingHoursEnabled = J.bool(json["workingHoursEnabled"])
    cableURL = chatCableURL(from: J.str(json["cableUrl"]))
  }
}

struct SupportAttachment: Identifiable, Hashable {
  let id = UUID()
  let dataURL: String
  let thumbURL: String?
  let fileType: String
  let ext: String?
  var isImage: Bool {
    if fileType == "image" { return true }
    guard let ext else { return false }
    return ["jpg", "jpeg", "png", "gif", "webp", "heic"].contains(ext.lowercased())
  }
}

struct SupportMessage: Identifiable, Hashable {
  let id: Int
  let content: String
  let isFromBuyer: Bool
  let createdAt: Date
  let senderName: String?
  let contentType: String
  let attachments: [SupportAttachment]
  let conversationStatus: String?
  var isCsat: Bool { contentType == "input_csat" }
  var hasVisual: Bool { !chatTrim(content).isEmpty || !attachments.isEmpty || isCsat }
  var rowKey: String { "\(id)-\(createdAt.timeIntervalSince1970)-\(content.hashValue)" }

  init(json: [String: Any]) {
    self = SupportMessage.parse(json)
  }

  private init(parsed: SupportMessage) { self = parsed }

  private static func parse(_ json: [String: Any]) -> SupportMessage {
    let type = json["message_type"]
    let fromBuyer: Bool
    if let text = type as? String {
      fromBuyer = text == "incoming" || text == "0"
    } else if type is Bool {
      fromBuyer = false
    } else if let number = type as? NSNumber {
      fromBuyer = number.intValue == 0
    } else {
      fromBuyer = false
    }
    var name: String?
    if let sender = J.obj(json["sender"]) {
      let picked = chatTrim(J.str(sender["name"]).isEmpty ? J.str(sender["available_name"]) : J.str(sender["name"]))
      name = picked.isEmpty ? nil : picked
    }
    var files: [SupportAttachment] = []
    if let rows = json["attachments"] as? [Any] {
      for row in rows {
        guard let item = row as? [String: Any] else { continue }
        let url = chatTrim(J.str(item["data_url"]).isEmpty ? J.str(item["file_url"]) : J.str(item["data_url"]))
        if url.isEmpty { continue }
        let thumb = chatTrim(J.str(item["thumb_url"]))
        let ext = chatTrim(J.str(item["extension"]))
        files.append(SupportAttachment(
          dataURL: url,
          thumbURL: thumb.isEmpty ? nil : thumb,
          fileType: chatTrim(J.str(item["file_type"])).isEmpty ? "file" : J.str(item["file_type"]),
          ext: ext.isEmpty ? nil : ext
        ))
      }
    }
    let conversation = J.obj(json["conversation"])
    let status = chatTrim(J.str(conversation?["status"]).isEmpty ? J.str(json["conversation_status"]) : J.str(conversation?["status"]))
    let contentType = chatTrim(J.str(json["content_type"]))
    return SupportMessage(
      id: J.int(json["id"]) ?? 0,
      content: J.str(json["content"]),
      isFromBuyer: fromBuyer,
      createdAt: chatDate(json["created_at"]),
      senderName: name,
      contentType: contentType.isEmpty ? "text" : contentType,
      attachments: files,
      conversationStatus: status.isEmpty ? nil : status
    )
  }

  private init(
    id: Int,
    content: String,
    isFromBuyer: Bool,
    createdAt: Date,
    senderName: String?,
    contentType: String,
    attachments: [SupportAttachment],
    conversationStatus: String?
  ) {
    self.id = id
    self.content = content
    self.isFromBuyer = isFromBuyer
    self.createdAt = createdAt
    self.senderName = senderName
    self.contentType = contentType
    self.attachments = attachments
    self.conversationStatus = conversationStatus
  }

  static func list(_ payload: Any?) -> [SupportMessage] {
    let rows: [Any]
    if let obj = payload as? [String: Any], let list = obj["payload"] as? [Any] {
      rows = list
    } else if let list = payload as? [Any] {
      rows = list
    } else {
      rows = []
    }
    return rows.compactMap { row in
      guard let obj = row as? [String: Any] else { return nil }
      let message = SupportMessage.parse(obj)
      return message.hasVisual ? message : nil
    }.sorted { $0.createdAt < $1.createdAt }
  }
}

struct AiLine: Hashable {
  let id: String
  let name: String
  let qty: Int
  let price: Double

  init(json: [String: Any]) {
    var map = json
    if J.str(map["name"]).isEmpty, !J.str(map["label"]).isEmpty { map["name"] = J.str(map["label"]) }
    if J.str(map["name"]).isEmpty, !J.str(map["status"]).isEmpty { map["name"] = J.str(map["status"]) }
    id = J.str(map["id"])
    name = J.str(map["name"])
    qty = J.int(map["qty"]) ?? 0
    price = J.double(map["price"])
  }

  var stored: [String: Any] { ["id": id, "name": name, "qty": qty, "price": price] }
}

struct AiCard: Identifiable, Hashable {
  let uid = UUID()
  var id: UUID { uid }
  let type: String
  let productId: String
  let name: String
  let price: Double
  let image: String?
  let total: Double
  let count: Int
  let day: String
  let status: String
  let items: String
  let lines: [AiLine]
  let variants: [AiLine]
  let rows: [AiCard]
  let steps: [AiLine]
  let isDefault: Bool
  let average: Double?
  let summary: String
  let plan: String
  let orderId: String
  let label: String

  init?(json: [String: Any]) {
    let type = J.str(json["type"])
    guard ["product", "cart", "order", "compare", "reviews", "address", "track", "plan"].contains(type) else {
      return nil
    }
    self.type = type
    productId = J.str(json["id"])
    name = J.str(json["name"])
    price = J.double(json["price"])
    let image = chatTrim(J.str(json["image"]))
    self.image = image.isEmpty ? nil : image
    total = J.double(json["total"])
    count = J.int(json["count"]) ?? 0
    day = J.str(json["day"])
    status = J.str(json["status"])
    let items = J.str(json["items"])
    self.items = items.isEmpty ? J.str(json["summary"]) : items
    lines = AiCard.lines(json["lines"])
    variants = AiCard.lines(json["variants"])
    if let raw = json["rows"] as? [Any] {
      rows = raw.compactMap { item in
        guard let obj = item as? [String: Any] else { return nil }
        return AiCard(json: obj)
      }
    } else {
      rows = []
    }
    steps = AiCard.lines(json["steps"])
    isDefault = J.bool(json["isDefault"])
    average = J.doubleOpt(json["average"])
    summary = J.str(json["summary"])
    plan = J.str(json["plan"])
    orderId = J.str(json["orderId"])
    label = J.str(json["label"])
  }

  private static func lines(_ raw: Any?) -> [AiLine] {
    guard let list = raw as? [Any] else { return [] }
    return list.compactMap { item in
      guard let obj = item as? [String: Any] else { return nil }
      return AiLine(json: obj)
    }
  }

  var stored: [String: Any] {
    [
      "type": type,
      "id": productId,
      "name": name,
      "price": price,
      "image": image ?? "",
      "total": total,
      "count": count,
      "day": day,
      "status": status,
      "items": items,
      "lines": lines.map(\.stored),
      "variants": variants.map(\.stored),
      "rows": rows.map(\.stored),
      "steps": steps.map(\.stored),
      "isDefault": isDefault,
      "average": average ?? NSNull(),
      "summary": summary,
      "plan": plan,
      "orderId": orderId,
      "label": label,
    ]
  }
}

struct AiAction: Hashable {
  let type: String
  let query: String?
  let productId: String?

  init(json: [String: Any]) {
    type = J.str(json["type"])
    let query = chatTrim(J.str(json["query"]))
    let product = chatTrim(J.str(json["productId"]))
    self.query = query.isEmpty ? nil : query
    productId = product.isEmpty ? nil : product
  }

  var stored: [String: Any] {
    var map: [String: Any] = ["type": type]
    if let query { map["query"] = query }
    if let productId { map["productId"] = productId }
    return map
  }
}

struct AiReply {
  let reply: String
  let searchQuery: String?
  let productIds: [String]
  let suggestions: [String]
  let actions: [AiAction]
  let cards: [AiCard]
  let openCheckout: Bool
  let openPlus: Bool
  let tookMs: Int
  let modelUsed: Bool
  let remaining: Int?
  let limit: Int?
  let plusActive: Bool

  init(json: [String: Any]) {
    reply = chatTrim(J.str(json["reply"]))
    let query = chatTrim(J.str(json["searchQuery"]))
    searchQuery = query.isEmpty ? nil : query
    productIds = (json["productIds"] as? [Any] ?? []).map { J.str($0) }.filter { !$0.isEmpty }
    suggestions = (json["suggestions"] as? [Any] ?? []).map { chatTrim(J.str($0)) }.filter { !$0.isEmpty }
    actions = (json["actions"] as? [Any] ?? []).compactMap { item in
      guard let obj = item as? [String: Any] else { return nil }
      return AiAction(json: obj)
    }
    cards = (json["cards"] as? [Any] ?? []).compactMap { item in
      guard let obj = item as? [String: Any] else { return nil }
      return AiCard(json: obj)
    }
    openCheckout = J.bool(json["openCheckout"])
    openPlus = J.bool(json["openPlus"])
    tookMs = J.int(json["tookMs"]) ?? 0
    modelUsed = J.bool(json["modelUsed"])
    remaining = J.present(json["remaining"]) ? J.int(json["remaining"]) : nil
    limit = J.present(json["limit"]) ? J.int(json["limit"]) : nil
    plusActive = J.bool(json["plusActive"])
  }
}

struct AiBubble: Identifiable {
  let id = UUID()
  var role: String
  var text: String
  var productIds: [String]
  var suggestions: [String]
  var actions: [AiAction]
  var cards: [AiCard]
  var searchQuery: String?

  static func welcome() -> AiBubble {
    AiBubble(
      role: "assistant",
      text: ChatCopy.welcome,
      productIds: [],
      suggestions: [ChatCopy.chipFind, ChatCopy.chipCod, ChatCopy.chipOrders],
      actions: [],
      cards: [],
      searchQuery: nil
    )
  }

  init(stored: [String: Any]) {
    role = J.str(stored["role"]).isEmpty ? "assistant" : J.str(stored["role"])
    text = J.str(stored["text"])
    productIds = (stored["productIds"] as? [Any] ?? []).map { J.str($0) }.filter { !$0.isEmpty }
    suggestions = (stored["suggestions"] as? [Any] ?? []).map { chatTrim(J.str($0)) }.filter { !$0.isEmpty }
    actions = (stored["actions"] as? [Any] ?? []).compactMap { item in
      guard let obj = item as? [String: Any] else { return nil }
      return AiAction(json: obj)
    }
    cards = (stored["cards"] as? [Any] ?? []).compactMap { item in
      guard let obj = item as? [String: Any] else { return nil }
      return AiCard(json: obj)
    }
    let query = chatTrim(J.str(stored["searchQuery"]))
    searchQuery = query.isEmpty ? nil : query
  }

  init(
    role: String,
    text: String,
    productIds: [String],
    suggestions: [String],
    actions: [AiAction],
    cards: [AiCard],
    searchQuery: String?
  ) {
    self.role = role
    self.text = text
    self.productIds = productIds
    self.suggestions = suggestions
    self.actions = actions
    self.cards = cards
    self.searchQuery = searchQuery
  }

  var stored: [String: Any] {
    [
      "role": role,
      "text": text,
      "productIds": productIds,
      "suggestions": suggestions,
      "searchQuery": searchQuery ?? "",
      "actions": actions.map(\.stored),
      "cards": cards.map(\.stored),
    ]
  }
}

enum AiHistory {
  static let threadsKey = "ai_assistant_threads_v2"
  static let activeKey = "ai_assistant_active_v2"
  static let legacyKey = "ai_assistant_thread_v1"
  static let maxTurns = 40

  static func activeId() -> String {
    importLegacy()
    var all = decode(UserDefaults.standard.string(forKey: threadsKey))
    var id = UserDefaults.standard.string(forKey: activeKey)
    if id == nil || all[id ?? ""] == nil {
      let fresh = String(Int(Date().timeIntervalSince1970 * 1000))
      id = fresh
      all[fresh] = ["title": "", "updatedAt": isoNow(), "turns": [Any]()]
      write(all)
      UserDefaults.standard.set(fresh, forKey: activeKey)
      return fresh
    }
    return id ?? ""
  }

  static func list() -> [(id: String, title: String, updatedAt: String)] {
    importLegacy()
    let all = decode(UserDefaults.standard.string(forKey: threadsKey))
    return all.map { key, value in
      (id: key, title: J.str(value["title"]), updatedAt: J.str(value["updatedAt"]))
    }.sorted { $0.updatedAt > $1.updatedAt }
  }

  static func create() -> String {
    var all = decode(UserDefaults.standard.string(forKey: threadsKey))
    let id = String(Int(Date().timeIntervalSince1970 * 1000))
    all[id] = ["title": "", "updatedAt": isoNow(), "turns": [Any]()]
    write(all)
    UserDefaults.standard.set(id, forKey: activeKey)
    return id
  }

  static func activate(_ id: String) {
    UserDefaults.standard.set(id, forKey: activeKey)
  }

  static func delete(_ id: String) {
    var all = decode(UserDefaults.standard.string(forKey: threadsKey))
    all.removeValue(forKey: id)
    write(all)
    if UserDefaults.standard.string(forKey: activeKey) == id {
      UserDefaults.standard.removeObject(forKey: activeKey)
    }
  }

  static func load() -> [AiBubble] {
    importLegacy()
    let id = activeId()
    let all = decode(UserDefaults.standard.string(forKey: threadsKey))
    let turns = all[id]?["turns"] as? [Any] ?? []
    return turns.compactMap { item in
      guard let obj = item as? [String: Any] else { return nil }
      return AiBubble(stored: obj)
    }
  }

  static func save(_ bubbles: [AiBubble]) {
    let id = activeId()
    var all = decode(UserDefaults.standard.string(forKey: threadsKey))
    let trimmed = bubbles.count > maxTurns ? Array(bubbles.suffix(maxTurns)) : bubbles
    let title = trimmed.first { $0.role == "user" && !chatTrim($0.text).isEmpty }?.text ?? ""
    all[id] = [
      "title": chatTrim(title),
      "updatedAt": isoNow(),
      "turns": trimmed.map(\.stored),
    ]
    write(all)
  }

  private static func isoNow() -> String {
    let fmt = ISO8601DateFormatter()
    fmt.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return fmt.string(from: Date())
  }

  private static func decode(_ raw: String?) -> [String: [String: Any]] {
    guard let raw, !raw.isEmpty, let data = raw.data(using: .utf8),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
    var out: [String: [String: Any]] = [:]
    for (key, value) in obj {
      out[key] = value as? [String: Any] ?? [:]
    }
    return out
  }

  private static func write(_ all: [String: [String: Any]]) {
    guard JSONSerialization.isValidJSONObject(all),
          let data = try? JSONSerialization.data(withJSONObject: all),
          let text = String(data: data, encoding: .utf8) else { return }
    UserDefaults.standard.set(text, forKey: threadsKey)
  }

  private static func importLegacy() {
    let legacy = UserDefaults.standard.string(forKey: legacyKey)
    guard let legacy, !legacy.isEmpty else { return }
    if !(UserDefaults.standard.string(forKey: threadsKey) ?? "").isEmpty {
      UserDefaults.standard.removeObject(forKey: legacyKey)
      return
    }
    let turns = (try? JSONSerialization.jsonObject(with: Data(legacy.utf8))) ?? []
    let all: [String: [String: Any]] = [
      "legacy": ["title": "", "updatedAt": isoNow(), "turns": turns],
    ]
    write(all)
    UserDefaults.standard.set("legacy", forKey: activeKey)
    UserDefaults.standard.removeObject(forKey: legacyKey)
  }
}

final class SupportCable {
  let url: URL
  let identifier: String
  var onMessage: (([String: Any]) -> Void)?
  var onTyping: ((Bool, String?) -> Void)?
  var onStatus: ((String) -> Void)?
  var onConnection: ((Bool) -> Void)?

  private let queue = DispatchQueue(label: "lani.support.cable")
  private var task: URLSessionWebSocketTask?
  private var presenceItem: DispatchWorkItem?
  private var reconnectItem: DispatchWorkItem?
  private var disposed = false
  private var connected = false
  private var attempt = 0
  private var epoch = 0

  init(url: URL, pubsub: String) {
    self.url = url
    identifier = "{\"channel\":\"RoomChannel\",\"pubsub_token\":\"\(SupportCable.escape(pubsub))\"}"
  }

  func connect() {
    queue.async { self.connectOnQueue() }
  }

  func dispose() {
    queue.sync {
      disposed = true
      reconnectItem?.cancel()
      presenceItem?.cancel()
      epoch += 1
      closeOnQueue(notify: true)
    }
  }

  private func connectOnQueue() {
    if disposed { return }
    reconnectItem?.cancel()
    epoch += 1
    let epoch = self.epoch
    closeOnQueue(notify: false)
    let task = URLSession.shared.webSocketTask(with: url)
    self.task = task
    task.resume()
    receive(task, epoch)
  }

  private func receive(_ task: URLSessionWebSocketTask, _ epoch: Int) {
    task.receive { [weak self] result in
      self?.queue.async {
        guard let self, self.epoch == epoch, !self.disposed else { return }
        switch result {
        case .failure:
          self.fail(epoch)
        case .success(let message):
          switch message {
          case .string(let text):
            self.onText(text)
          case .data(let data):
            if let text = String(data: data, encoding: .utf8) { self.onText(text) }
          @unknown default:
            break
          }
          self.receive(task, epoch)
        }
      }
    }
  }

  private func onText(_ raw: String) {
    guard let data = raw.data(using: .utf8),
          let packet = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
    let type = J.str(packet["type"])
    if type == "welcome" {
      send(["command": "subscribe", "identifier": identifier])
      return
    }
    if type == "ping" || type == "disconnect" { return }
    if type == "reject_subscription" {
      fail(epoch)
      return
    }
    if type == "confirm_subscription" {
      attempt = 0
      if !connected {
        connected = true
        onConnection?(true)
      }
      startPresence()
      return
    }
    guard let message = J.obj(packet["message"]) else { return }
    let event = J.str(message["event"])
    let payload = message.keys.contains("data") ? message["data"] : message
    dispatch(event, payload)
  }

  private func dispatch(_ event: String, _ data: Any?) {
    switch event {
    case "message.created", "message_created", "message.updated", "message_updated":
      if let obj = J.obj(data) { onMessage?(obj) }
    case "conversation.typing_on", "conversation_typing_on":
      typing(data, true)
    case "conversation.typing_off", "conversation_typing_off":
      typing(data, false)
    case "conversation.status_changed", "conversation_status_changed":
      if let obj = J.obj(data) {
        let status = chatTrim(J.str(obj["status"]))
        if !status.isEmpty { onStatus?(status) }
      }
    default:
      break
    }
  }

  private func typing(_ data: Any?, _ on: Bool) {
    guard let obj = J.obj(data) else {
      onTyping?(on, nil)
      return
    }
    var name: String?
    var agent = true
    if let user = J.obj(obj["user"]) {
      let picked = chatTrim(J.str(user["available_name"]).isEmpty ? J.str(user["name"]) : J.str(user["available_name"]))
      name = picked.isEmpty ? nil : picked
      if J.str(user["type"]).lowercased() == "contact" { agent = false }
    }
    if !agent { return }
    onTyping?(on, name)
  }

  private func startPresence() {
    presenceItem?.cancel()
    ping()
    schedulePresence()
  }

  private func schedulePresence() {
    let item = DispatchWorkItem { [weak self] in
      self?.queue.async {
        guard let self, !self.disposed, self.connected else { return }
        self.ping()
        self.schedulePresence()
      }
    }
    presenceItem = item
    queue.asyncAfter(deadline: .now() + 30, execute: item)
  }

  private func ping() {
    send([
      "command": "message",
      "identifier": identifier,
      "data": "{\"action\":\"update_presence\"}",
    ])
  }

  private func send(_ payload: [String: Any]) {
    guard let task, let data = try? JSONSerialization.data(withJSONObject: payload),
          let text = String(data: data, encoding: .utf8) else { return }
    task.send(.string(text)) { _ in }
  }

  private func fail(_ epoch: Int) {
    if self.epoch != epoch || disposed { return }
    let was = connected
    closeOnQueue(notify: false)
    if was { onConnection?(false) }
    let shift = min(max(attempt, 0), 5)
    let delay = min(max(800 * (1 << shift), 800), 20_000)
    attempt += 1
    reconnectItem?.cancel()
    let item = DispatchWorkItem { [weak self] in
      self?.queue.async {
        guard let self, self.epoch == epoch, !self.disposed else { return }
        self.connectOnQueue()
      }
    }
    reconnectItem = item
    queue.asyncAfter(deadline: .now() + .milliseconds(delay), execute: item)
  }

  private func closeOnQueue(notify: Bool) {
    presenceItem?.cancel()
    presenceItem = nil
    task?.cancel()
    task = nil
    if connected {
      connected = false
      if notify { onConnection?(false) }
    }
  }

  private static func escape(_ value: String) -> String {
    var out = ""
    for scalar in value.unicodeScalars {
      switch scalar {
      case "\\": out += "\\\\"
      case "\"": out += "\\\""
      case "\n": out += "\\n"
      case "\r": out += "\\r"
      default: out.unicodeScalars.append(scalar)
      }
    }
    return out
  }
}

final class ChatMic {
  private var recorder: AVAudioRecorder?
  private var file: URL?
  private(set) var heard = false
  private var quiet = Date()

  func start() -> Bool {
    guard Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") != nil else { return false }
    _ = stop()
    let session = AVAudioSession.sharedInstance()
    do {
      try session.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetoothHFP])
      try session.setActive(true)
      let url = FileManager.default.temporaryDirectory.appendingPathComponent("lani-mic-\(Int(Date().timeIntervalSince1970)).wav")
      let settings: [String: Any] = [
        AVFormatIDKey: Int(kAudioFormatLinearPCM),
        AVSampleRateKey: 16_000,
        AVNumberOfChannelsKey: 1,
        AVLinearPCMBitDepthKey: 16,
        AVLinearPCMIsFloatKey: false,
        AVLinearPCMIsBigEndianKey: false,
      ]
      let rec = try AVAudioRecorder(url: url, settings: settings)
      rec.isMeteringEnabled = true
      guard rec.record() else { return false }
      recorder = rec
      file = url
      heard = false
      quiet = Date()
      return true
    } catch {
      return false
    }
  }

  func sample() {
    guard let recorder else { return }
    recorder.updateMeters()
    if recorder.averagePower(forChannel: 0) > -32 {
      heard = true
      quiet = Date()
    }
  }

  var quietFor: TimeInterval { Date().timeIntervalSince(quiet) }

  func stop() -> Data? {
    recorder?.stop()
    recorder = nil
    guard let file else { return nil }
    self.file = nil
    return try? Data(contentsOf: file)
  }
}

final class ChatSpeaker {
  private var player: AVAudioPlayer?

  func play(_ data: Data) async {
    stop()
    let session = AVAudioSession.sharedInstance()
    try? session.setCategory(.playback, mode: .spokenAudio)
    try? session.setActive(true)
    guard let player = try? AVAudioPlayer(data: data) else { return }
    self.player = player
    player.prepareToPlay()
    player.play()
    while player.isPlaying {
      try? await Task.sleep(nanoseconds: 200_000_000)
      if Task.isCancelled {
        player.stop()
        return
      }
    }
  }

  func stop() {
    player?.stop()
    player = nil
  }
}

@MainActor
final class SupportChatModel: ObservableObject {
  @Published var messages: [SupportMessage] = []
  @Published var loading = true
  @Published var error: String?
  @Published var note = ""
  @Published var sending = false
  @Published var linkHealthy = true
  @Published var cableLive = false
  @Published var agentIsTyping = false
  @Published var typingName: String?
  @Published var conversationStatus: String?
  @Published var csatOffer: Int?
  @Published var csatRating = 0
  @Published var previewURL: URL?
  let orderId: String?
  let source: String

  private(set) var session: SupportSession?
  private var buyerId: String?
  private var buyerName: String?
  private var buyerPhone: String?
  private var buyerEmail: String?
  private var cable: SupportCable?
  private var pollTask: Task<Void, Never>?
  private var recoverTask: Task<Void, Never>?
  private var draftTask: Task<Void, Never>?
  private var typingTask: Task<Void, Never>?
  private var noteTask: Task<Void, Never>?
  private var closed = false
  private var failStreak = 0
  private var lastDraft = ""
  private var csatDone = false
  private var csatSeen: Int?

  init(orderId: String?, source: String?) {
    self.orderId = orderId
    let picked = chatTrim(source)
    self.source = picked.isEmpty ? "lanicenter_app" : picked
  }

  var headerTitle: String {
    let raw = chatTrim(session?.welcomeTitle)
    let lower = raw.lowercased()
    if raw.isEmpty || lower == "lani center support" || lower == "chatwoot" { return ChatCopy.headerFallback }
    return raw
  }

  var subtitle: String {
    if !linkHealthy { return ChatCopy.connectionLost }
    if conversationStatus == "resolved" { return ChatCopy.resolved }
    if !chatTrim(session?.outOfOffice).isEmpty { return ChatCopy.offlineStatus }
    if cableLive { return ChatCopy.agentOnline }
    return ChatCopy.replyEta
  }

  var online: Bool {
    linkHealthy && conversationStatus != "resolved" && chatTrim(session?.outOfOffice).isEmpty
  }

  var emptyBody: String {
    chatTrim(session?.outOfOffice).isEmpty ? ChatCopy.welcomeBody : ChatCopy.offlineBody
  }

  var canType: Bool {
    session != nil && linkHealthy && conversationStatus != "resolved" && !sending
  }

  var typingLabel: String {
    let name = chatTrim(typingName).isEmpty ? ChatCopy.headerFallback : chatTrim(typingName)
    return ChatCopy.typing.replacingOccurrences(of: "{name}", with: name)
  }

  func run() async {
    closed = false
    await boot()
  }

  func shutdown() {
    closed = true
    pollTask?.cancel()
    recoverTask?.cancel()
    draftTask?.cancel()
    typingTask?.cancel()
    cable?.dispose()
    cable = nil
    guard let token = session?.authToken else { return }
    let body = deleteBody()
    Task {
      await LaniChatApi.setTyping(token, false)
      await LaniChatApi.postDraft(body, deleting: true)
    }
  }

  func boot() async {
    recoverTask?.cancel()
    pollTask?.cancel()
    cable?.dispose()
    cable = nil
    loading = true
    error = nil
    linkHealthy = true
    cableLive = false
    agentIsTyping = false
    failStreak = 0
    session = nil
    messages = []
    csatOffer = nil
    csatDone = false
    csatSeen = nil
    conversationStatus = nil
    if let profile = await LaniChatApi.profile() {
      buyerId = profile.id
      buyerName = profile.name
      buyerPhone = profile.phone
      buyerEmail = profile.email
    }
    if closed { loading = false; return }
    var opened: SupportSession?
    var last: Error?
    for attempt in 0 ..< 3 {
      if closed { loading = false; return }
      do {
        opened = try await LaniChatApi.openSession(
          buyerId: buyerId,
          name: buyerName,
          phone: buyerPhone,
          email: buyerEmail,
          orderId: orderId,
          source: source
        )
        last = nil
        break
      } catch {
        last = error
        if attempt < 2 {
          try? await Task.sleep(nanoseconds: UInt64(400 * (attempt + 1)) * 1_000_000)
        }
      }
    }
    guard let opened else {
      _ = last
      error = ChatCopy.unavailable
      loading = false
      scheduleRecover()
      return
    }
    session = opened
    await refresh(silent: false)
    connect(opened)
    startPoll(fallbackOnly: false)
    loading = false
  }

  func onCompose(_ text: String) {
    guard let token = session?.authToken, !closed else { return }
    Task { await LaniChatApi.setTyping(token, !chatTrim(text).isEmpty) }
    draftTask?.cancel()
    draftTask = Task { [weak self] in
      try? await Task.sleep(nanoseconds: 50_000_000)
      if Task.isCancelled { return }
      await self?.pushDraft(text)
    }
  }

  func send(_ text: String) async {
    let clean = chatTrim(text)
    guard !clean.isEmpty, let token = session?.authToken, !sending else { return }
    sending = true
    lastDraft = ""
    await LaniChatApi.postDraft(deleteBody(), deleting: true)
    await LaniChatApi.setTyping(token, false)
    do {
      if let message = try await LaniChatApi.send(token, content: clean) {
        upsert(message)
      }
      await refresh(silent: true)
    } catch {
      flash(ChatCopy.sendFail)
    }
    sending = false
  }

  func sendFile(_ data: Data, name: String, caption: String) async {
    guard let token = session?.authToken, !sending, linkHealthy else { return }
    if data.count > 12 * 1024 * 1024 {
      flash(ChatCopy.sendFail)
      return
    }
    sending = true
    let note = chatTrim(caption)
    do {
      if let message = try await LaniChatApi.sendFile(token, data: data, fileName: name, content: note.isEmpty ? nil : note) {
        upsert(message)
      }
      lastDraft = ""
      await LaniChatApi.postDraft(deleteBody(), deleting: true)
      await refresh(silent: true)
    } catch {
      flash(ChatCopy.sendFail)
    }
    sending = false
  }

  func submitCsat() async {
    guard let token = session?.authToken, let id = csatOffer, csatRating >= 1 else { return }
    do {
      try await LaniChatApi.submitCsat(token: token, messageId: id, rating: csatRating, feedback: nil)
      csatDone = true
      csatOffer = nil
      flash(ChatCopy.csatThanks)
    } catch {
      flash(ChatCopy.sendFail)
    }
  }

  func copyId() {
    let id = session?.contactId.map(String.init) ?? ""
    if chatTrim(id).isEmpty {
      flash(ChatCopy.sendFail)
      return
    }
    UIPasteboard.general.string = id
    UISelectionFeedbackGenerator().selectionChanged()
    flash(ChatCopy.idCopied)
  }

  func openHelp() {
    let digits = chatWhatsAppDigits()
    let urls = [
      URL(string: LaniChatPaths.help),
      digits.isEmpty ? nil : URL(string: "https://wa.me/\(digits)"),
      URL(string: LaniChatPaths.site),
    ].compactMap { $0 }
    open(urls, index: 0)
  }

  func display(_ raw: String) -> String {
    let text = chatTrim(raw)
    if text.isEmpty { return text }
    let lower = text.lowercased()
    if lower.contains("welcome to lani") { return ChatCopy.welcomeBody }
    if lower.contains("give the team a way to reach you") { return ChatCopy.reach }
    if lower.contains("get notified by email") { return ChatCopy.emailNotify }
    if lower.contains("we usually reply") { return ChatCopy.replyEta }
    return text
  }

  private func open(_ urls: [URL], index: Int) {
    guard index < urls.count else {
      flash(ChatCopy.openFailed)
      return
    }
    UIApplication.shared.open(urls[index], options: [:]) { [weak self] ok in
      if ok { return }
      Task { @MainActor in self?.open(urls, index: index + 1) }
    }
  }

  private func connect(_ session: SupportSession) {
    let token = chatTrim(session.pubsubToken)
    if token.isEmpty {
      startPoll(fallbackOnly: false)
      return
    }
    let cable = SupportCable(url: session.cableURL, pubsub: token)
    cable.onConnection = { [weak self] ok in
      Task { @MainActor in
        guard let self else { return }
        self.cableLive = ok
        if ok { self.linkHealthy = true }
        self.startPoll(fallbackOnly: ok)
      }
    }
    cable.onMessage = { [weak self] json in
      Task { @MainActor in
        guard let self else { return }
        let message = SupportMessage(json: json)
        if !message.hasVisual { return }
        self.upsert(message)
        if message.isCsat, self.session?.csatEnabled == true, !self.csatDone {
          self.offerCsat(message.id)
        }
      }
    }
    cable.onTyping = { [weak self] on, name in
      Task { @MainActor in self?.setTyping(on, name) }
    }
    cable.onStatus = { [weak self] status in
      Task { @MainActor in self?.setStatus(status) }
    }
    self.cable = cable
    cable.connect()
  }

  private func setTyping(_ on: Bool, _ name: String?) {
    typingTask?.cancel()
    agentIsTyping = on
    typingName = name
    if on {
      typingTask = Task { [weak self] in
        try? await Task.sleep(nanoseconds: 8_000_000_000)
        if Task.isCancelled { return }
        self?.agentIsTyping = false
      }
    }
  }

  private func setStatus(_ status: String) {
    conversationStatus = status
    if status == "resolved", session?.csatEnabled == true, !csatDone,
       let csat = messages.last(where: { $0.isCsat }) {
      offerCsat(csat.id)
    }
  }

  private func offerCsat(_ id: Int) {
    if csatDone || csatSeen == id || id == 0 { return }
    csatSeen = id
    csatRating = 0
    csatOffer = id
  }

  private func startPoll(fallbackOnly: Bool) {
    pollTask?.cancel()
    let seconds: UInt64 = fallbackOnly && cableLive ? 5 : 3
    pollTask = Task { [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(nanoseconds: seconds * 1_000_000_000)
        if Task.isCancelled { return }
        await self?.refresh(silent: true)
      }
    }
  }

  private func scheduleRecover() {
    recoverTask?.cancel()
    recoverTask = Task { [weak self] in
      try? await Task.sleep(nanoseconds: 3_000_000_000)
      guard let self, !Task.isCancelled, !self.closed, self.session == nil else { return }
      await self.boot()
    }
  }

  private func refresh(silent: Bool) async {
    guard let token = session?.authToken else { return }
    do {
      let list = try await LaniChatApi.listMessages(token)
      if closed { return }
      messages = list
      error = nil
      linkHealthy = true
      failStreak = 0
      if let csat = list.last(where: { $0.isCsat }), session?.csatEnabled == true, !csatDone {
        offerCsat(csat.id)
      }
    } catch {
      if closed { return }
      failStreak += 1
      let down = unavailable(error)
      if down && failStreak >= 2 && !cableLive {
        linkHealthy = false
        return
      }
      if !cableLive { linkHealthy = false }
      if !silent { self.error = ChatCopy.loadFail }
    }
  }

  private func unavailable(_ error: Error) -> Bool {
    if let fail = error as? ChatFailure, fail.code == 503 { return true }
    let text = String(describing: error).lowercased()
    return text.contains("support_unavailable") || text.contains("503") || text.contains("fetch failed") || text.contains("connection")
  }

  private func upsert(_ message: SupportMessage) {
    if message.id != 0, let index = messages.firstIndex(where: { $0.id == message.id }) {
      messages[index] = message
    } else {
      messages.append(message)
      messages.sort { $0.createdAt < $1.createdAt }
    }
    linkHealthy = true
  }

  private func pushDraft(_ text: String) async {
    if text == lastDraft || closed { return }
    lastDraft = text
    if chatTrim(text).isEmpty {
      await LaniChatApi.postDraft(deleteBody(), deleting: true)
    } else {
      await LaniChatApi.postDraft(draftBody(text), deleting: false)
    }
  }

  private var draftKey: String {
    let id = chatTrim(buyerId)
    if !id.isEmpty { return id }
    let phone = chatTrim(buyerPhone)
    if phone.count >= 8 { return phone }
    return "guest-\(session?.contactId.map(String.init) ?? "x")"
  }

  private func draftBody(_ text: String) -> [String: Any] {
    [
      "key": draftKey,
      "text": text,
      "buyerId": buyerId ?? NSNull(),
      "phone": buyerPhone ?? NSNull(),
      "displayName": buyerName ?? NSNull(),
      "contactId": session?.contactId.map(String.init) ?? NSNull(),
    ]
  }

  private func deleteBody() -> [String: Any] {
    [
      "key": draftKey,
      "buyerId": buyerId ?? NSNull(),
      "phone": buyerPhone ?? NSNull(),
      "contactId": session?.contactId.map(String.init) ?? NSNull(),
    ]
  }

  private func flash(_ text: String) {
    note = text
    noteTask?.cancel()
    noteTask = Task { [weak self] in
      try? await Task.sleep(nanoseconds: 3_000_000_000)
      if self?.note == text { self?.note = "" }
    }
  }
}

struct LaniSupportChatView: View {
  @StateObject private var model: SupportChatModel
  @State private var draft = ""
  @State private var picked: PhotosPickerItem?
  private let onBack: () -> Void

  init(orderId: String? = nil, source: String? = nil, onBack: @escaping () -> Void = {}) {
    _model = StateObject(wrappedValue: SupportChatModel(orderId: orderId, source: source))
    self.onBack = onBack
  }

  var body: some View {
    VStack(spacing: 0) {
      header
      if model.loading {
        Spacer()
        ProgressView()
        Spacer()
      } else if model.session == nil && model.error != nil {
        errorPane
      } else {
        thread
      }
    }
    .background(ChatInk.canvas)
    .environment(\.layoutDirection, ChatLocale.rtl ? .rightToLeft : .leftToRight)
    .task { await model.run() }
    .onDisappear { model.shutdown() }
    .sheet(isPresented: Binding(get: { model.csatOffer != nil }, set: { if !$0 { model.csatOffer = nil } })) {
      csatSheet
    }
    .sheet(isPresented: Binding(get: { model.previewURL != nil }, set: { if !$0 { model.previewURL = nil } })) {
      if let url = model.previewURL {
        AsyncImage(url: url) { image in image.resizable().scaledToFit() } placeholder: { ProgressView() }
          .padding(16)
      }
    }
  }

  private var header: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Button(ChatCopy.back, action: onBack).foregroundStyle(ChatInk.ocean)
        Spacer()
        Button(ChatCopy.copyId) { model.copyId() }.foregroundStyle(ChatInk.ocean)
        Button(ChatCopy.help) { model.openHelp() }.foregroundStyle(ChatInk.ocean)
      }
      Text(ChatCopy.liveChat).font(.system(size: 22, weight: .bold)).foregroundStyle(ChatInk.ink)
      HStack(spacing: 6) {
        Circle().fill(model.online ? ChatInk.online : ChatInk.warningDeep).frame(width: 7, height: 7)
        Text(model.subtitle).font(.system(size: 12)).foregroundStyle(ChatInk.secondary).lineLimit(1)
      }
      if !model.note.isEmpty {
        Text(model.note).font(.system(size: 13)).foregroundStyle(ChatInk.secondary)
      }
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.white)
  }

  private var errorPane: some View {
    VStack(spacing: 12) {
      Spacer()
      Text(model.error ?? ChatCopy.unavailable)
        .multilineTextAlignment(.center)
        .foregroundStyle(ChatInk.ink)
        .padding(.horizontal, 24)
      Button(ChatCopy.retry) { Task { await model.boot() } }
        .buttonStyle(ChatFill())
      Button(ChatCopy.help) { model.openHelp() }
        .foregroundStyle(ChatInk.ocean)
      Spacer()
    }
  }

  private var thread: some View {
    VStack(spacing: 0) {
      if !model.linkHealthy {
        HStack {
          Text(ChatCopy.connectionLost).font(.system(size: 12, weight: .semibold)).foregroundStyle(ChatInk.warningInk)
          Spacer()
          Button(ChatCopy.retry) { Task { await model.boot() } }.foregroundStyle(ChatInk.ocean)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(ChatInk.warningSoft)
      }
      ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 8) {
            if model.messages.isEmpty {
              VStack(spacing: 6) {
                Text(ChatCopy.headerFallback).font(.system(size: 16, weight: .bold))
                Text(model.emptyBody).multilineTextAlignment(.center).foregroundStyle(ChatInk.secondary)
              }
              .frame(maxWidth: .infinity)
              .padding(28)
            }
            ForEach(Array(model.messages.enumerated()), id: \.element.rowKey) { _, message in
              bubble(message)
            }
            if model.agentIsTyping {
              Text(model.typingLabel)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            Color.clear.frame(height: 1).id("end")
          }
          .padding(16)
        }
        .onChange(of: model.messages.count) { _, _ in
          withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo("end", anchor: .bottom) }
        }
      }
      composer
    }
  }

  private func bubble(_ message: SupportMessage) -> some View {
    let mine = message.isFromBuyer
    let text = model.display(message.content)
    return HStack {
      if mine { Spacer(minLength: 24) }
      VStack(alignment: mine ? .trailing : .leading, spacing: 6) {
        if !mine, let name = message.senderName, !name.isEmpty {
          Text(name).font(.system(size: 11, weight: .semibold)).foregroundStyle(ChatInk.ocean)
        }
        ForEach(message.attachments) { file in
          if file.isImage, let url = URL(string: file.dataURL) {
            AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { Color.white }
              .frame(width: 180, height: 120)
              .clipShape(RoundedRectangle(cornerRadius: 12))
              .onTapGesture { model.previewURL = url }
          } else {
            Text(file.ext ?? file.fileType).font(.system(size: 13, weight: .semibold))
          }
        }
        if message.isCsat && text.isEmpty {
          Text(ChatCopy.csatBody).foregroundStyle(mine ? Color.white : ChatInk.ink)
        } else if !text.isEmpty {
          Text(text)
            .foregroundStyle(mine ? Color.white : ChatInk.ink)
            .environment(\.layoutDirection, chatRtl(text) ? .rightToLeft : .leftToRight)
        }
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 10)
      .background(mine ? ChatInk.ocean : Color.white)
      .clipShape(RoundedRectangle(cornerRadius: 16))
      .shadow(color: .black.opacity(0.04), radius: 8, y: 2)
      if !mine { Spacer(minLength: 24) }
    }
  }

  private var composer: some View {
    HStack(spacing: 8) {
      PhotosPicker(selection: $picked, matching: .images) {
        Image(systemName: "photo").foregroundStyle(ChatInk.ocean)
      }
      .disabled(!model.canType)
      .onChange(of: picked) { _, item in
        guard let item else { return }
        picked = nil
        Task {
          guard let data = try? await item.loadTransferable(type: Data.self) else {
            return
          }
          let jpeg = chatJPEG(data, maxWidth: 1920, quality: 0.85)
          let caption = draft
          draft = ""
          await model.sendFile(jpeg, name: "photo.jpg", caption: caption)
        }
      }
      TextField(ChatCopy.hint, text: $draft, axis: .vertical)
        .lineLimit(1 ... 4)
        .disabled(!model.canType)
        .onChange(of: draft) { _, text in model.onCompose(text) }
      Button(ChatCopy.send) {
        let text = draft
        draft = ""
        Task { await model.send(text) }
      }
      .buttonStyle(ChatFill(enabled: model.canType && !chatTrim(draft).isEmpty))
      .disabled(!model.canType || chatTrim(draft).isEmpty)
    }
    .padding(12)
    .background(Color.white)
  }

  private var csatSheet: some View {
    VStack(spacing: 16) {
      Text(ChatCopy.csatTitle).font(.system(size: 18, weight: .bold))
      Text(ChatCopy.csatBody).multilineTextAlignment(.center).foregroundStyle(ChatInk.secondary)
      HStack(spacing: 8) {
        ForEach(1 ... 5, id: \.self) { star in
          Button(String(star)) { model.csatRating = star }
            .buttonStyle(ChatChip(on: star <= model.csatRating))
        }
      }
      Button(ChatCopy.csatSubmit) { Task { await model.submitCsat() } }
        .buttonStyle(ChatFill(enabled: model.csatRating >= 1))
        .disabled(model.csatRating < 1)
    }
    .padding(24)
    .presentationDetents([.medium])
  }
}

private struct ChatFill: ButtonStyle {
  var enabled = true
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 16, weight: .semibold))
      .foregroundStyle(Color.white)
      .padding(.horizontal, 16)
      .padding(.vertical, 12)
      .background(ChatInk.ocean.opacity(enabled ? (configuration.isPressed ? 0.7 : 1) : 0.4))
      .clipShape(Capsule())
      .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
  }
}

private struct ChatChip: ButtonStyle {
  var on = false
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 14, weight: .semibold))
      .foregroundStyle(on ? Color.white : ChatInk.ink)
      .padding(.horizontal, 14)
      .padding(.vertical, 8)
      .background(on ? ChatInk.ocean : Color.white)
      .clipShape(Capsule())
      .shadow(color: Color.black.opacity(0.04), radius: 8, y: 2)
      .opacity(configuration.isPressed ? 0.7 : 1)
  }
}

func chatJPEG(_ data: Data, maxWidth: CGFloat, quality: CGFloat) -> Data {
  guard let image = UIImage(data: data) else { return data }
  let scale = image.size.width > maxWidth ? maxWidth / image.size.width : 1
  let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
  let renderer = UIGraphicsImageRenderer(size: size)
  let drawn = renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
  return drawn.jpegData(compressionQuality: quality) ?? data
}

@MainActor
final class AiChatModel: ObservableObject {
  @Published var messages: [AiBubble] = []
  @Published var sending = false
  @Published var note = ""
  @Published var remaining: Int?
  @Published var limit: Int?
  @Published var plusActive = false
  @Published var recording = false
  @Published var converting = false
  @Published var voiceSeconds = 0
  @Published var live = false
  @Published var livePhase = ""
  @Published var speaking = false
  @Published var menu = false
  @Published var threads: [(id: String, title: String, updatedAt: String)] = []
  @Published var showSupport = false

  private var generation = 0
  private var sendTask: Task<Void, Never>?
  private var speakTask: Task<Void, Never>?
  private var recordTask: Task<Void, Never>?
  private var clock: Task<Void, Never>?
  private let mic = ChatMic()
  private let speaker = ChatSpeaker()
  private var stopRecord = false
  private var closed = false

  func run() async {
    closed = false
    let saved = AiHistory.load()
    if saved.isEmpty {
      messages = [AiBubble.welcome()]
      AiHistory.save(messages)
    } else {
      messages = saved
    }
  }

  func shutdown() {
    closed = true
    generation += 1
    sendTask?.cancel()
    speakTask?.cancel()
    recordTask?.cancel()
    clock?.cancel()
    speaker.stop()
    _ = mic.stop()
  }

  func submit(_ raw: String, spoken: Bool = false, focus: [String]? = nil, variantId: String? = nil, command: [String: Any]? = nil, imageBase64: String? = nil) {
    let text = chatTrim(raw)
    if text.isEmpty || sending { return }
    generation += 1
    let gen = generation
    sendTask?.cancel()
    sendTask = Task { await self.send(text, gen: gen, spoken: spoken, focus: focus, variantId: variantId, command: command, imageBase64: imageBase64) }
  }

  func newThread() {
    _ = AiHistory.create()
    messages = [AiBubble.welcome()]
    AiHistory.save(messages)
  }

  func clearThread() {
    messages = []
    AiHistory.save(messages)
  }

  func openHistory() {
    threads = AiHistory.list()
  }

  func activate(_ id: String) {
    AiHistory.activate(id)
    messages = AiHistory.load()
  }

  func deleteThread(_ id: String) {
    AiHistory.delete(id)
    threads = AiHistory.list()
  }

  func beginVoice() {
    if sending || recording { return }
    guard mic.start() else {
      note = ChatCopy.voiceUnavailable
      return
    }
    recording = true
    voiceSeconds = 0
    stopRecord = false
    clock?.cancel()
    clock = Task { [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(nanoseconds: 1_000_000_000)
        if Task.isCancelled { return }
        self?.voiceSeconds += 1
        self?.mic.sample()
      }
    }
  }

  func finishVoice(send: Bool) {
    guard recording || converting else { return }
    clock?.cancel()
    recording = false
    let wav = mic.stop()
    if !send || wav == nil || (wav?.count ?? 0) < 16_000 {
      converting = false
      voiceSeconds = 0
      if send { note = ChatCopy.voiceEmpty }
      return
    }
    converting = true
    Task {
      let text: String
      do { text = try await LaniChatApi.transcribe(wav ?? Data()) } catch { text = "" }
      converting = false
      voiceSeconds = 0
      if chatTrim(text).isEmpty {
        note = ChatCopy.voiceEmpty
        return
      }
      submit(chatHear(text), spoken: true)
    }
  }

  func toggleLive() {
    if live {
      live = false
      stopRecord = true
      speaker.stop()
      speakTask?.cancel()
      _ = mic.stop()
      return
    }
    if sending { return }
    live = true
    Task { await liveLoop() }
  }

  func interrupt() {
    speaker.stop()
    speakTask?.cancel()
    speaking = false
  }

  func sendPhoto(_ data: Data) {
    let jpeg = chatJPEG(data, maxWidth: 900, quality: 0.55)
    submit("photo", imageBase64: jpeg.base64EncodedString())
  }

  func runAction(_ action: AiAction) {
    switch action.type {
    case "open_search":
      LaniChatBridge.navigate(.search(query: action.query ?? "", productIds: []))
    case "open_product":
      let id = chatTrim(action.productId)
      if !id.isEmpty { LaniChatBridge.navigate(.product(id)) }
    case "open_cart":
      LaniChatBridge.navigate(.cart)
    case "open_checkout":
      LaniChatBridge.navigate(.checkout)
    case "open_orders":
      LaniChatBridge.navigate(.orders)
    case "open_support":
      showSupport = true
    case "open_report_bug":
      LaniChatBridge.navigate(.reportBug(errorKey: nil))
    case "open_wishlist":
      LaniChatBridge.navigate(.wishlist)
    case "open_plus":
      LaniChatBridge.navigate(.plus)
    default:
      break
    }
  }

  func openProducts(_ ids: [String], _ query: String?) {
    LaniChatBridge.navigate(.search(query: chatTrim(query), productIds: ids))
  }

  func actionLabel(_ action: AiAction) -> String {
    switch action.type {
    case "open_search": return ChatCopy.openSearch
    case "open_product": return ChatCopy.openProduct
    case "open_cart": return ChatCopy.cart
    case "open_orders": return ChatCopy.orders
    case "open_support": return ChatCopy.human
    case "open_report_bug": return ChatCopy.report
    case "open_wishlist": return ChatCopy.wishlist
    case "open_plus": return ChatCopy.plus
    case "open_checkout": return ChatCopy.checkout
    default: return action.type
    }
  }

  func buy(_ id: String, variantId: String?, qty: Int) {
    var command: [String: Any] = ["type": "add_to_cart", "productId": id, "qty": qty]
    if let variantId, !variantId.isEmpty { command["variantId"] = variantId }
    submit("buy it", focus: [id], variantId: variantId, command: command)
  }

  func wish(_ id: String) {
    submit("wishlist", focus: [id], command: ["type": "toggle_wishlist", "productId": id])
  }

  func pickAddress(_ id: String) {
    submit("address", command: ["type": "pick_address", "addressId": id])
  }

  func speak(_ text: String, index: Int) {
    let spoken = chatTrim(text)
    if spoken.isEmpty { return }
    speakTask?.cancel()
    speaking = true
    speakTask = Task {
      do {
        let bytes = try await LaniChatApi.speak(spoken)
        if Task.isCancelled || closed { speaking = false; return }
        await speaker.play(bytes)
      } catch {}
      if !Task.isCancelled { speaking = false }
    }
  }

  func copy(_ text: String) {
    UIPasteboard.general.string = text
  }

  func retry() {
    guard let last = messages.last(where: { $0.role == "user" }) else { return }
    if !chatTrim(last.text).isEmpty { submit(last.text) }
  }

  private func liveLoop() async {
    while live && !closed {
      livePhase = ChatCopy.liveListen
      guard mic.start() else {
        note = ChatCopy.voiceUnavailable
        live = false
        return
      }
      let started = Date()
      while live {
        try? await Task.sleep(nanoseconds: 120_000_000)
        mic.sample()
        let elapsed = Date().timeIntervalSince(started)
        if elapsed > 18 { break }
        if mic.heard && elapsed > 0.38 && mic.quietFor > 0.42 { break }
        if !mic.heard && elapsed > 8 { break }
      }
      let wav = mic.stop()
      if !live || closed { return }
      if wav == nil || (wav?.count ?? 0) < 16_000 || !mic.heard {
        note = ChatCopy.voiceEmpty
        live = false
        return
      }
      livePhase = ChatCopy.thinking
      let text: String
      do { text = try await LaniChatApi.transcribe(wav ?? Data()) } catch { text = "" }
      if chatTrim(text).isEmpty {
        note = ChatCopy.voiceEmpty
        live = false
        return
      }
      livePhase = ChatCopy.liveSpeak
      await sendAndWait(chatHear(text), spoken: true)
    }
    live = false
  }

  private func sendAndWait(_ text: String, spoken: Bool) async {
    generation += 1
    let gen = generation
    await send(text, gen: gen, spoken: spoken, focus: nil, variantId: nil, command: nil, imageBase64: nil)
  }

  private func send(
    _ text: String,
    gen: Int,
    spoken: Bool,
    focus: [String]?,
    variantId: String?,
    command: [String: Any]?,
    imageBase64: String?
  ) async {
    messages.append(AiBubble(role: "user", text: text, productIds: [], suggestions: [], actions: [], cards: [], searchQuery: nil))
    sending = true
    AiHistory.save(messages)
    let history = messages.filter { ($0.role == "user" || $0.role == "assistant") && !chatTrim($0.text).isEmpty }
      .map { ["role": $0.role, "content": $0.text] }
    let prior = history.count > 1 ? Array(history.dropLast()) : []
    let focusIds = focus ?? self.focusIds()
    do {
      let reply = try await LaniChatApi.chat(
        message: text,
        locale: ChatLocale.code,
        history: prior,
        focus: focusIds,
        variantId: variantId,
        orderId: nil,
        command: command,
        imageBase64: imageBase64,
        spoken: spoken
      )
      if gen != generation || closed { return }
      remaining = reply.remaining
      limit = reply.limit
      plusActive = reply.plusActive
      messages.append(AiBubble(
        role: "assistant",
        text: reply.reply.isEmpty ? ChatCopy.emptyReply : reply.reply,
        productIds: reply.productIds,
        suggestions: reply.suggestions,
        actions: reply.actions,
        cards: reply.cards,
        searchQuery: reply.searchQuery
      ))
      sending = false
      AiHistory.save(messages)
      if !chatTrim(reply.reply).isEmpty {
        if spoken {
          speak(reply.reply, index: messages.count - 1)
          while speaking && gen == generation { try? await Task.sleep(nanoseconds: 200_000_000) }
        } else {
          speak(reply.reply, index: messages.count - 1)
        }
      }
      if reply.openPlus { LaniChatBridge.navigate(.plus) }
      if reply.openCheckout, await LaniChatApi.cartReady(), gen == generation {
        LaniChatBridge.navigate(.checkout)
      }
      Task {
        await LaniChatApi.logAi(
          modelUsed: reply.modelUsed,
          products: reply.productIds.count,
          tookMs: reply.tookMs,
          remaining: reply.remaining,
          plus: reply.plusActive
        )
      }
    } catch {
      if gen != generation || closed { return }
      if error is CancellationError { sending = false; return }
      await fail(error, spoken: spoken, gen: gen)
    }
  }

  private func fail(_ error: Error, spoken: Bool, gen: Int) async {
    let fail = error as? ChatFailure
    let key = chatTrim(J.str(fail?.json?["errorKey"]))
    let quota = fail?.code == 429 || key == "err_ai_quota" || key == "err_ai_plus_required"
    let unavailable = fail?.code == 503 || key == "err_ai_unavailable"
    if let json = fail?.json {
      if J.present(json["remaining"]) { remaining = J.int(json["remaining"]) }
      if J.present(json["limit"]) { limit = J.int(json["limit"]) }
      if json.keys.contains("plusActive") { plusActive = J.bool(json["plusActive"]) }
    }
    let soft = chatTrim(J.str(fail?.json?["reply"]))
    let softActions = (fail?.json?["actions"] as? [Any] ?? []).compactMap { item -> AiAction? in
      guard let obj = item as? [String: Any] else { return nil }
      return AiAction(json: obj)
    }
    let softSuggestions = (fail?.json?["suggestions"] as? [Any] ?? []).map { chatTrim(J.str($0)) }.filter { !$0.isEmpty }
    let missed = spoken ? ChatCopy.missed : ""
    let text: String
    if quota {
      text = key == "err_ai_plus_required" ? ChatCopy.quotaPlus : ChatCopy.quota
    } else if !missed.isEmpty {
      text = missed
    } else if unavailable && !soft.isEmpty {
      text = soft
    } else if unavailable {
      text = ChatCopy.aiUnavailable
    } else if fail == nil {
      text = spoken ? ChatCopy.missed : ChatCopy.aiUnavailable
    } else {
      text = chatApiMessage(error)
    }
    var actions: [AiAction] = []
    if !spoken {
      actions.append(contentsOf: softActions)
      if quota && !plusActive { actions.append(AiAction(json: ["type": "open_plus"])) }
      if unavailable { actions.append(AiAction(json: ["type": "open_report_bug"])) }
      if softActions.isEmpty { actions.append(AiAction(json: ["type": "open_support"])) }
      if fail == nil {
        actions = [AiAction(json: ["type": "open_report_bug"]), AiAction(json: ["type": "open_support"])]
      }
    }
    messages.append(AiBubble(
      role: "assistant",
      text: text,
      productIds: [],
      suggestions: spoken ? [] : softSuggestions,
      actions: actions,
      cards: [],
      searchQuery: nil
    ))
    sending = false
    AiHistory.save(messages)
    if spoken && !quota && gen == generation {
      speak(ChatCopy.missed, index: messages.count - 1)
    }
  }

  private func focusIds() -> [String] {
    for bubble in messages.reversed() {
      if bubble.role != "assistant" { continue }
      var ids = bubble.cards.filter { $0.type == "product" && !$0.productId.isEmpty }.map(\.productId)
      ids.append(contentsOf: bubble.productIds)
      if !ids.isEmpty { return Array(ids.prefix(3)) }
    }
    return []
  }
}

struct LaniAiChatView: View {
  @StateObject private var model = AiChatModel()
  @State private var draft = ""
  @State private var picked: PhotosPickerItem?
  @State private var prompted = false
  private let initialPrompt: String?
  private let onBack: () -> Void

  init(initialPrompt: String? = nil, onBack: @escaping () -> Void = {}) {
    self.initialPrompt = initialPrompt
    self.onBack = onBack
  }

  var body: some View {
    Group {
      if LaniSession.signedIn {
        chat
      } else {
        VStack(spacing: 16) {
          HStack {
            Button(ChatCopy.back, action: onBack).foregroundStyle(ChatInk.ocean)
            Spacer()
          }
          Spacer()
          Text(ChatCopy.loginRequired).multilineTextAlignment(.center).padding(.horizontal, 24)
          Spacer()
        }
        .padding(16)
      }
    }
    .background(ChatInk.canvas)
    .environment(\.layoutDirection, ChatLocale.rtl ? .rightToLeft : .leftToRight)
    .fullScreenCover(isPresented: $model.showSupport) {
      LaniSupportChatView(source: "ai_assistant") { model.showSupport = false }
    }
  }

  private var chat: some View {
    VStack(spacing: 0) {
      top
      if model.menu { menu }
      ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 14) {
            ForEach(Array(model.messages.enumerated()), id: \.element.id) { index, bubble in
              bubbleView(bubble, index: index)
            }
            if model.sending {
              Text(ChatCopy.thinking).foregroundStyle(ChatInk.secondary).padding(.bottom, 16)
            }
            Color.clear.frame(height: 1).id("end")
          }
          .padding(16)
        }
        .onChange(of: model.messages.count) { _, _ in
          withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo("end", anchor: .bottom) }
        }
      }
      if !model.note.isEmpty {
        Text(model.note).font(.system(size: 13)).foregroundStyle(ChatInk.secondary).padding(.horizontal, 16)
      }
      composer
    }
    .task {
      guard !prompted else { return }
      prompted = true
      await model.run()
      let ask = chatTrim(initialPrompt)
      if !ask.isEmpty && chatTrim(draft).isEmpty { draft = ask }
    }
    .onDisappear { model.shutdown() }
  }

  private var top: some View {
    HStack {
      Button(ChatCopy.back, action: onBack).foregroundStyle(ChatInk.ocean)
      Text(ChatCopy.title).font(.system(size: 20, weight: .bold)).foregroundStyle(ChatInk.ink)
      Spacer()
      if let remaining = model.remaining, let limit = model.limit {
        Text("\(remaining)/\(limit)")
          .font(.system(size: 13).monospacedDigit())
          .foregroundStyle(ChatInk.secondary)
      }
      Button(ChatCopy.report) { LaniChatBridge.navigate(.reportBug(errorKey: nil)) }
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(ChatInk.ink)
      Button(ChatCopy.title) { model.menu.toggle() }
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(ChatInk.ocean)
    }
    .padding(16)
    .background(Color.white)
  }

  private var menu: some View {
    VStack(alignment: .leading, spacing: 10) {
      Button(ChatCopy.newChat) { model.newThread(); model.menu = false }
      Button(ChatCopy.history) { model.openHistory() }
      Button(ChatCopy.clear) { model.clearThread(); model.menu = false }
      Button(ChatCopy.report) { LaniChatBridge.navigate(.reportBug(errorKey: nil)); model.menu = false }
      Button(ChatCopy.search) { LaniChatBridge.navigate(.search(query: "", productIds: [])); model.menu = false }
      if !model.threads.isEmpty {
        ForEach(model.threads, id: \.id) { row in
          HStack {
            Button(row.title.isEmpty ? row.id : row.title) {
              model.activate(row.id)
              model.menu = false
            }
            .lineLimit(1)
            Spacer()
            Button(ChatCopy.clear) { model.deleteThread(row.id) }.foregroundStyle(ChatInk.warningDeep)
          }
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(16)
    .background(Color.white)
  }

  private func bubbleView(_ bubble: AiBubble, index: Int) -> some View {
    let mine = bubble.role == "user"
    return HStack {
      if mine { Spacer(minLength: 28) }
      VStack(alignment: .leading, spacing: 8) {
        Text(bubble.text)
          .foregroundStyle(mine ? Color.white : ChatInk.ink)
          .environment(\.layoutDirection, chatRtl(bubble.text) ? .rightToLeft : .leftToRight)
        if !mine {
          HStack(spacing: 16) {
            Button(action: { model.speak(bubble.text, index: index) }) {
              Image(systemName: model.speaking ? "speaker.wave.2.fill" : "speaker.wave.2")
            }
            Button(ChatCopy.copyText) { model.copy(bubble.text) }
            Button(ChatCopy.retry) { model.retry() }
          }
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(ChatInk.secondary)
          cards(bubble)
          if bubble.cards.isEmpty && (!bubble.productIds.isEmpty || !chatTrim(bubble.searchQuery).isEmpty) {
            Button(bubble.productIds.isEmpty ? ChatCopy.openSearch : ChatCopy.showProducts.replacingOccurrences(of: "{count}", with: "\(bubble.productIds.count)")) {
              model.openProducts(bubble.productIds, bubble.searchQuery)
            }
            .buttonStyle(ChatChip())
          }
          if bubble.cards.isEmpty && !bubble.actions.isEmpty {
            ForEach(Array(bubble.actions.enumerated()), id: \.offset) { _, action in
              Button(model.actionLabel(action)) { model.runAction(action) }.buttonStyle(ChatChip())
            }
          }
          ForEach(bubble.suggestions, id: \.self) { chip in
            Button(chip) { model.submit(chip) }
              .buttonStyle(ChatChip())
              .disabled(model.sending)
          }
        }
      }
      .padding(12)
      .background(mine ? ChatInk.ocean : Color.clear)
      .clipShape(RoundedRectangle(cornerRadius: 22))
      if !mine { Spacer(minLength: 28) }
    }
  }

  @ViewBuilder
  private func cards(_ bubble: AiBubble) -> some View {
    ForEach(bubble.cards) { card in
      cardView(card)
    }
  }

  @ViewBuilder
  private func cardView(_ card: AiCard) -> some View {
    switch card.type {
    case "product":
      ProductCard(card: card, onOpen: { LaniChatBridge.navigate(.product(card.productId)) }, onWish: { model.wish(card.productId) }, onBuy: { variant, qty in
        model.buy(card.productId, variantId: variant, qty: qty)
      })
    case "compare":
      VStack(alignment: .leading, spacing: 6) {
        ForEach(card.rows) { row in
          Button(action: { LaniChatBridge.navigate(.product(row.productId)) }) {
            HStack {
              Text(row.name).lineLimit(1).foregroundStyle(ChatInk.ink)
              Spacer()
              Text(chatMoney(row.price)).foregroundStyle(ChatInk.ocean).monospacedDigit()
            }
          }
        }
      }
      .padding(10)
      .background(Color.white)
      .clipShape(RoundedRectangle(cornerRadius: 12))
    case "reviews":
      noteBlock(card.name, card.summary.isEmpty ? ChatCopy.emptyReply : card.summary)
    case "address":
      Button(card.label.isEmpty ? card.name : card.label) { model.pickAddress(card.productId) }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    case "track":
      noteBlock(chatOrderStatus(card.status), card.steps.map { chatOrderStatus($0.name) }.filter { !$0.isEmpty }.joined(separator: " · "))
    case "plan":
      noteBlock(card.plan, "")
    case "cart":
      VStack(alignment: .leading, spacing: 6) {
        ForEach(Array(card.lines.prefix(4).enumerated()), id: \.offset) { _, line in
          HStack {
            Text("\(line.qty) × \(line.name)").lineLimit(1)
            Spacer()
            Text(chatMoney(line.price * Double(line.qty))).monospacedDigit()
          }
        }
        HStack {
          Text(chatMoney(card.total)).font(.system(size: 16, weight: .bold)).monospacedDigit()
          Spacer()
          Button(ChatCopy.checkout) { LaniChatBridge.navigate(.checkout) }.buttonStyle(ChatFill())
        }
      }
      .padding(10)
      .background(Color.white)
      .clipShape(RoundedRectangle(cornerRadius: 12))
    case "order":
      Button(action: { LaniChatBridge.navigate(.orders) }) {
        VStack(alignment: .leading, spacing: 4) {
          Text(chatOrderStatus(card.status)).font(.system(size: 14, weight: .semibold)).foregroundStyle(ChatInk.ink)
          if !card.day.isEmpty { Text(card.day).font(.system(size: 12)).foregroundStyle(ChatInk.secondary) }
          let items = chatItems(card.items)
          if !items.isEmpty { Text(items).lineLimit(2).foregroundStyle(ChatInk.ink) }
          if card.total > 0 { Text(chatMoney(card.total)).monospacedDigit().foregroundStyle(ChatInk.ocean) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .padding(10)
      .background(Color.white)
      .clipShape(RoundedRectangle(cornerRadius: 12))
    default:
      EmptyView()
    }
  }

  private func noteBlock(_ title: String, _ body: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(title).font(.system(size: 15, weight: .semibold))
      if !body.isEmpty { Text(body).foregroundStyle(ChatInk.secondary) }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(10)
    .background(Color.white)
    .clipShape(RoundedRectangle(cornerRadius: 12))
  }

  private var composer: some View {
    VStack(spacing: 8) {
      if model.live {
        HStack {
          Text(model.livePhase.isEmpty ? ChatCopy.liveListen : model.livePhase).lineLimit(1)
          Spacer()
          Button(ChatCopy.liveInterrupt) { model.interrupt() }
          Button(ChatCopy.liveEnd) { model.toggleLive() }
        }
        .font(.system(size: 14, weight: .semibold))
      } else if model.recording || model.converting {
        HStack {
          Button(ChatCopy.cancel) { model.finishVoice(send: false) }.disabled(model.converting)
          Text(voiceClock(model.voiceSeconds)).monospacedDigit().font(.system(size: 14, weight: .bold))
          Text(model.converting ? ChatCopy.voiceToText : ChatCopy.listening).lineLimit(2)
          Spacer()
          Button(ChatCopy.voiceSend) { model.finishVoice(send: true) }.disabled(model.converting)
        }
        .font(.system(size: 14, weight: .semibold))
      }
      HStack(alignment: .bottom, spacing: 8) {
        PhotosPicker(selection: $picked, matching: .images) {
          Image(systemName: "photo").foregroundStyle(ChatInk.secondary)
        }
        .disabled(model.sending)
        .onChange(of: picked) { _, item in
          guard let item else { return }
          picked = nil
          Task {
            guard let data = try? await item.loadTransferable(type: Data.self) else { return }
            model.sendPhoto(data)
          }
        }
        TextField(ChatCopy.askHint, text: $draft, axis: .vertical)
          .lineLimit(1 ... 4)
          .disabled(model.sending)
        Button(ChatCopy.live) { model.toggleLive() }.disabled(model.sending || model.live)
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(ChatInk.ocean)
        Button(action: { model.beginVoice() }) {
          Image(systemName: "mic").foregroundStyle(ChatInk.ocean)
        }
        .disabled(model.sending || model.recording)
        .accessibilityLabel(ChatCopy.voiceHint)
        Button(ChatCopy.send) {
          let text = draft
          draft = ""
          model.submit(text)
        }
        .buttonStyle(ChatFill(enabled: !model.sending && !chatTrim(draft).isEmpty))
        .disabled(model.sending || chatTrim(draft).isEmpty)
      }
    }
    .padding(12)
    .background(Color.white)
  }

  private func voiceClock(_ seconds: Int) -> String {
    let m = seconds / 60
    let s = seconds % 60
    return String(format: "%d:%02d", m, s)
  }
}

private struct ProductCard: View {
  let card: AiCard
  let onOpen: () -> Void
  let onWish: () -> Void
  let onBuy: (String?, Int) -> Void
  @State private var qty = 1
  @State private var variant: String?

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 10) {
        if let url = chatMedia(card.image) {
          AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { Color.white }
            .frame(width: 64, height: 64)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .onTapGesture(perform: onOpen)
        }
        VStack(alignment: .leading, spacing: 4) {
          Text(card.name).lineLimit(2).foregroundStyle(ChatInk.ink)
          Text(chatMoney(card.price)).font(.system(size: 16, weight: .bold)).foregroundStyle(ChatInk.ocean).monospacedDigit()
        }
        Spacer()
      }
      if card.variants.count > 1 {
        ForEach(Array(card.variants.enumerated()), id: \.offset) { _, line in
          Button(line.name.isEmpty ? line.id : line.name) { variant = line.id }
            .buttonStyle(ChatChip(on: (variant ?? card.variants.first?.id) == line.id))
        }
      }
      HStack {
        Button("−") { if qty > 1 { qty -= 1 } }.disabled(qty <= 1)
        Text("\(qty)").monospacedDigit()
        Button("+") { if qty < 9 { qty += 1 } }.disabled(qty >= 9)
        Spacer()
        Button(ChatCopy.wishlist, action: onWish).font(.system(size: 13, weight: .semibold))
        Button(ChatCopy.buy) { onBuy(variant ?? card.variants.first?.id, qty) }.buttonStyle(ChatFill())
      }
    }
    .padding(10)
    .background(Color.white)
    .clipShape(RoundedRectangle(cornerRadius: 12))
    .shadow(color: .black.opacity(0.04), radius: 8, y: 2)
    .onAppear { variant = card.variants.first?.id }
  }
}
