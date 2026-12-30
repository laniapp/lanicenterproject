import Foundation

/// Seller order status change.
/// Dart `SellerApi.updateOrderStatus` / `ApiConstants.orderStatus`:
/// PATCH /api/orders/{id}/status
/// Body always includes `status`. `note` and `trackingCode` are sent only when non-empty.
enum OrderStatus {
  static let method = "PATCH"
  static let productionBase = "https://api.lanicenter.com"
  static let sellerStatuses = [
    "PENDING",
    "AWAITING_PAYMENT",
    "PROCESSING",
    "DISPATCHED",
    "DELIVERED",
    "RETURNED",
    "FAILED",
  ]

  struct Draft: Equatable {
    let status: String
    let note: String
    let trackingCode: String
  }

  enum Tone {
    case success
    case warning
    case danger
    case muted

    /// LaniOcean semantic color, ARGB.
    var foregroundARGB: UInt32 {
      switch self {
      case .success: return 0xFF059669
      case .warning: return 0xFFD97706
      case .danger: return 0xFFDC2626
      case .muted: return 0x993C3C43
      }
    }

    /// Background is the tone RGB at this alpha. Muted replaces alpha, it does not stack.
    var backgroundAlpha: Double {
      switch self {
      case .success, .warning, .danger: return 0.10
      case .muted: return 0.12
      }
    }
  }

  struct Failure: Error {
    let key: String
    let statusCode: Int?
    let serverMessage: String?
    let retryAfterSeconds: Int?
    let retryable: Bool

    init(
      key: String,
      statusCode: Int? = nil,
      serverMessage: String? = nil,
      retryAfterSeconds: Int? = nil,
      retryable: Bool = false
    ) {
      self.key = key
      self.statusCode = statusCode
      self.serverMessage = serverMessage
      self.retryAfterSeconds = retryAfterSeconds
      self.retryable = retryable
    }
  }

  /// List-row status painted before the save returns. Removed when the save fails.
  final class Overrides {
    private let lock = NSLock()
    private var values: [String: String] = [:]

    func displayed(orderId: String, serverStatus: String) -> String {
      lock.lock()
      defer { lock.unlock() }
      return values[orderId] ?? serverStatus
    }

    func paint(orderId: String, status: String) {
      lock.lock()
      defer { lock.unlock() }
      values[orderId] = status
    }

    func rollback(orderId: String) {
      lock.lock()
      defer { lock.unlock() }
      values.removeValue(forKey: orderId)
    }
  }

  static func path(orderId: String) -> String {
    "/api/orders/\(orderId)/status"
  }

  /// The status sheet stays closed until the signed-in staff phone is verified.
  static func phoneAllowsChange(_ phoneVerified: Bool) -> Bool {
    phoneVerified
  }

  static func showsTrackingField(selected: String) -> Bool {
    selected == "DISPATCHED"
  }

  /// Nil when the seller confirmed a sheet that changes nothing.
  /// Tracking is taken from the field only for DISPATCHED. Other statuses keep the current code.
  static func draft(
    currentStatus: String,
    currentTracking: String,
    selected: String,
    note: String,
    trackingField: String
  ) -> Draft? {
    let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
    let tracking = selected == "DISPATCHED"
      ? trackingField.trimmingCharacters(in: .whitespacesAndNewlines)
      : currentTracking
    if selected == currentStatus && tracking == currentTracking && trimmedNote.isEmpty {
      return nil
    }
    return Draft(status: selected, note: trimmedNote, trackingCode: tracking)
  }

  static func body(status: String, note: String = "", trackingCode: String = "") -> [String: String] {
    var payload = ["status": status]
    if !note.isEmpty { payload["note"] = note }
    if !trackingCode.isEmpty { payload["trackingCode"] = trackingCode }
    return payload
  }

  static func tone(status: String) -> Tone {
    switch status.uppercased() {
    case "DELIVERED", "COMPLETED", "PAID":
      return .success
    case "PENDING", "PROCESSING", "CONFIRMED", "AWAITING_PAYMENT", "DISPATCHED", "SHIPPED", "OUT_FOR_DELIVERY":
      return .warning
    case "FAILED", "RETURNED", "CANCELLED", "CANCELED":
      return .danger
    default:
      return .muted
    }
  }

  static func text(_ key: String, lang: String = "en") -> String {
    labels[language(lang)]?[key] ?? key
  }

  /// Dart `statusLabel`. SHIPPED displays as DISPATCHED. CANCELED displays as CANCELLED.
  static func label(
    status: String,
    lang: String = "en",
    translate: ((String) -> String)? = nil
  ) -> String {
    let upper = status.uppercased()
    let alias: String
    switch upper {
    case "SHIPPED": alias = "DISPATCHED"
    case "CANCELED": alias = "CANCELLED"
    default: alias = upper
    }
    let primary = "status_\(alias)"
    let secondary = "status_\(alias.lowercased())"
    let lookup = translate ?? { key in text(key, lang: lang) }
    let first = lookup(primary)
    if first != primary { return first }
    let second = lookup(secondary)
    if second != secondary { return second }
    return status
  }

  static func update(
    orderId: String,
    status: String,
    note: String = "",
    trackingCode: String = "",
    token: String,
    lang: String = "ckb",
    baseURL: String = productionBase,
    deviceId: String = ""
  ) async throws {
    let url = try requestURL(baseURL: baseURL, orderId: orderId)
    let payload = body(status: status, note: note, trackingCode: trackingCode)
    let data = try JSONSerialization.data(withJSONObject: payload)
    var attempt = 0
    while true {
      do {
        try await send(url: url, body: data, token: token, lang: lang, deviceId: deviceId)
        return
      } catch let failure as Failure {
        let limit = failure.statusCode == 429 ? 2 : 3
        if !failure.retryable || attempt >= limit { throw failure }
        let wait = waitMilliseconds(
          statusCode: failure.statusCode,
          attempt: attempt,
          retryAfterSeconds: failure.retryAfterSeconds
        )
        attempt += 1
        try await Task.sleep(nanoseconds: UInt64(wait) * 1_000_000)
      } catch is CancellationError {
        throw CancellationError()
      } catch let error as URLError {
        if error.code == .cancelled { throw error }
        let key = error.code == .timedOut ? "err_timeout" : "err_network"
        if attempt >= 3 { throw Failure(key: key, retryable: true) }
        let wait = 450 * (attempt + 1)
        attempt += 1
        try await Task.sleep(nanoseconds: UInt64(wait) * 1_000_000)
      } catch {
        if attempt >= 3 { throw Failure(key: "err_network", retryable: true) }
        let wait = 450 * (attempt + 1)
        attempt += 1
        try await Task.sleep(nanoseconds: UInt64(wait) * 1_000_000)
      }
    }
  }

  /// Paints the new status, then PATCHes. Rolls the paint back when the request fails.
  static func save(
    orderId: String,
    draft: Draft,
    token: String,
    lang: String = "ckb",
    baseURL: String = productionBase,
    deviceId: String = "",
    paint: () -> Void,
    rollback: () -> Void
  ) async throws {
    paint()
    do {
      try await update(
        orderId: orderId,
        status: draft.status,
        note: draft.note,
        trackingCode: draft.trackingCode,
        token: token,
        lang: lang,
        baseURL: baseURL,
        deviceId: deviceId
      )
    } catch {
      rollback()
      throw error
    }
  }

  private static func language(_ lang: String) -> String {
    switch lang.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
    case "ckb", "ku", "sorani":
      return "ckb"
    case "bad", "hac", "kmr-arab", "badini", "ku-badini":
      return "bad"
    case "ar", "ar-iq":
      return "ar"
    default:
      return "en"
    }
  }

  private static func requestURL(baseURL: String, orderId: String) throws -> URL {
    let root = baseURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingSlash()
    guard let base = URL(string: root),
          let scheme = base.scheme?.lowercased(),
          scheme == "https" || scheme == "http",
          let host = base.host,
          !host.isEmpty,
          var components = URLComponents(url: base, resolvingAgainstBaseURL: false)
    else {
      throw Failure(key: "err_generic")
    }
    var prefix = components.percentEncodedPath
    if prefix == "/" {
      prefix = ""
    } else if prefix.hasSuffix("/") {
      prefix.removeLast()
    }
    components.percentEncodedPath = "\(prefix)/api/orders/\(pathSegment(orderId))/status"
    guard let url = components.url else { throw Failure(key: "err_generic") }
    return url
  }

  private static func pathSegment(_ value: String) -> String {
    var allowed = CharacterSet.urlPathAllowed
    allowed.remove(charactersIn: "/")
    return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
  }

  private static func send(
    url: URL,
    body: Data,
    token: String,
    lang: String,
    deviceId: String
  ) async throws {
    var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
    request.httpMethod = method
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    let languageCode = lang.trimmingCharacters(in: .whitespacesAndNewlines)
    request.setValue(languageCode.isEmpty ? "ckb" : languageCode, forHTTPHeaderField: "Accept-Language")
    request.setValue("lanicenter-supplier-flutter", forHTTPHeaderField: "X-Client")
    request.setValue("LaniSupplier/1.0.47+52 (ios)", forHTTPHeaderField: "User-Agent")
    let bearer = token.trimmingCharacters(in: .whitespacesAndNewlines)
    if !bearer.isEmpty {
      request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
    }
    let device = deviceId.trimmingCharacters(in: .whitespacesAndNewlines)
    if !device.isEmpty {
      request.setValue(device, forHTTPHeaderField: "X-Device-Id")
    }
    request.httpBody = body
    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await URLSession.shared.data(for: request)
    } catch let error as URLError {
      throw error
    } catch is CancellationError {
      throw CancellationError()
    } catch {
      throw Failure(key: "err_network", retryable: true)
    }
    guard let http = response as? HTTPURLResponse else {
      throw Failure(key: "err_network", retryable: true)
    }
    if (200..<300).contains(http.statusCode) { return }
    let retryAfter = Int(http.value(forHTTPHeaderField: "Retry-After") ?? "")
    let limited = data.count > 65_536 ? Data(data.prefix(65_536)) : data
    throw httpFailure(status: http.statusCode, data: limited, retryAfter: retryAfter)
  }

  private static func httpFailure(status: Int, data: Data, retryAfter: Int?) -> Failure {
    var keyField: String?
    var messageField: String?
    if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
      keyField = json["errorKey"] as? String
      messageField = (json["error"] as? String) ?? (json["message"] as? String)
    } else if let text = String(data: data, encoding: .utf8) {
      messageField = text
    }
    let message = cleanMessage(messageField)
    let seconds = (retryAfter ?? 0) > 0 ? retryAfter : nil
    let retryable = status == 408 || status == 429 || status >= 500
    if status == 413 || (message?.lowercased().contains("too large") == true) {
      return Failure(
        key: "err_payload_too_large",
        statusCode: status,
        serverMessage: message,
        retryAfterSeconds: seconds,
        retryable: retryable
      )
    }
    let key = keyField?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if !key.isEmpty {
      return Failure(
        key: key,
        statusCode: status,
        serverMessage: message,
        retryAfterSeconds: seconds,
        retryable: retryable
      )
    }
    let fallback: String
    switch status {
    case 401: fallback = "err_unauthorized"
    case 403: fallback = "err_forbidden"
    case 404: fallback = "err_not_found"
    case 502, 503, 504, 520, 522, 523, 530: fallback = "err_network"
    default: fallback = "err_generic"
    }
    return Failure(
      key: fallback,
      statusCode: status,
      serverMessage: message,
      retryAfterSeconds: seconds,
      retryable: retryable
    )
  }

  private static func cleanMessage(_ raw: String?) -> String? {
    guard let raw else { return nil }
    let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if text.isEmpty { return nil }
    let lower = text.lowercased()
    if lower.contains("<html") || lower.contains("dioexception") || lower.contains("socketexception") {
      return nil
    }
    if lower == "not found" { return nil }
    return text
  }

  private static func waitMilliseconds(statusCode: Int?, attempt: Int, retryAfterSeconds: Int?) -> Int {
    if statusCode == 429, let retryAfterSeconds, retryAfterSeconds > 0 {
      return min(8000, max(800, retryAfterSeconds * 1000))
    }
    if statusCode == 429 { return 1200 * (attempt + 1) }
    return 450 * (attempt + 1)
  }

  private static let labels: [String: [String: String]] = [
    "en": [
      "cancel": "Cancel",
      "inline_status": "Change status",
      "phone_verify_required": "Verify your phone in Account before this action.",
      "save": "Save",
      "status_AWAITING_PAYMENT": "Awaiting payment",
      "status_CANCELLED": "Cancelled",
      "status_DELIVERED": "Delivered",
      "status_DISPATCHED": "Dispatched",
      "status_FAILED": "Failed",
      "status_PENDING": "Pending",
      "status_PROCESSING": "Processing",
      "status_RETURNED": "Returned",
      "status_awaiting_payment": "Awaiting payment",
      "status_delivered": "Delivered",
      "status_dispatched": "Dispatched",
      "status_failed": "Failed",
      "status_note": "Note (optional)",
      "status_pending": "Pending",
      "status_processing": "Processing",
      "status_returned": "Returned",
      "tracking_code": "Tracking code",
      "update_status": "Update status",
    ],
    "ckb": [
      "cancel": "ھەڵوەشاندنەوە",
      "inline_status": "گۆڕینی دۆخ",
      "phone_verify_required": "پێش ئەم کردارە مۆبایلەکەت لە ھەژمارەکەت پشتڕاست بکەوە.",
      "save": "پاشەکەوتکردن",
      "status_AWAITING_PAYMENT": "لە چاوەڕوانی پارەدان",
      "status_CANCELLED": "ھەڵوەشێندراوەتەوە",
      "status_DELIVERED": "گەیشتووە",
      "status_DISPATCHED": "نێردراوە",
      "status_FAILED": "سەرکەوتوو نەبوو",
      "status_PENDING": "لە چاوەڕوانیدا",
      "status_PROCESSING": "لە پرۆسەدایە",
      "status_RETURNED": "گەڕێندراوەتەوە",
      "status_awaiting_payment": "چاوەڕوانی پارەدان",
      "status_delivered": "گەیەندراوە",
      "status_dispatched": "نێردراوە",
      "status_failed": "سەرنەکەوتوو",
      "status_note": "تێبینی (ئارەزوومەندانە)",
      "status_pending": "چاوەڕوان",
      "status_processing": "لە پرۆسەدایە",
      "status_returned": "گەڕێندراوەتەوە",
      "tracking_code": "کۆدی بەدواداچوون",
      "update_status": "نوێکردنەوەی دۆخ",
    ],
    "bad": [
      "cancel": "ھەڵوەشاندن",
      "inline_status": "گوھۆڕینی دۆخ",
      "phone_verify_required": "پێش ئەڤ کردارە مۆبایلا تە ژ ھەژمارا تە پشتڕاست بکەوە.",
      "save": "پاشەکەوتکرن",
      "status_AWAITING_PAYMENT": "ژ چاوەڕوانی پارەدان",
      "status_CANCELLED": "ھەڵوەشێندراوەتەوە",
      "status_DELIVERED": "گەیشتووە",
      "status_DISPATCHED": "نێردراوە",
      "status_FAILED": "سەرکەوتوو نەبوو",
      "status_PENDING": "ژ چاوەڕوانیدا",
      "status_PROCESSING": "ژ پرۆسەدایە",
      "status_RETURNED": "گەڕێندراوەتەوە",
      "status_awaiting_payment": "چاوەڕوانی پارەدان",
      "status_delivered": "گەیەندراوە",
      "status_dispatched": "نێردراوە",
      "status_failed": "سەرنەکەوتوو",
      "status_note": "تێبینی (ئارەزوومەند)",
      "status_pending": "چاوەڕوان",
      "status_processing": "ژ پرۆسەدایە",
      "status_returned": "گەڕێندراوەتەوە",
      "tracking_code": "کۆدی بەدواداچوون",
      "update_status": "نوێکرنا دۆخ",
    ],
    "ar": [
      "cancel": "إلغاء",
      "inline_status": "تغيير الحالة",
      "phone_verify_required": "تحقق من هاتفك في الحساب قبل هذا الإجراء.",
      "save": "حفظ",
      "status_AWAITING_PAYMENT": "بانتظار الدفع",
      "status_CANCELLED": "ملغى",
      "status_DELIVERED": "تم التسليم",
      "status_DISPATCHED": "تم الإرسال",
      "status_FAILED": "فشل",
      "status_PENDING": "قيد الانتظار",
      "status_PROCESSING": "قيد المعالجة",
      "status_RETURNED": "مرتجع",
      "status_awaiting_payment": "بانتظار الدفع",
      "status_delivered": "تم التسليم",
      "status_dispatched": "تم الشحن",
      "status_failed": "فشل",
      "status_note": "ملاحظة (اختياري)",
      "status_pending": "قيد الانتظار",
      "status_processing": "قيد المعالجة",
      "status_returned": "مرتجع",
      "tracking_code": "رمز التتبع",
      "update_status": "تحديث الحالة",
    ],
  ]
}

private extension String {
  func trimmingSlash() -> String {
    var value = self
    while value.hasSuffix("/") { value.removeLast() }
    return value
  }
}
