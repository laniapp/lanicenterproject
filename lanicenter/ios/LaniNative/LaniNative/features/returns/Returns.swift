import Foundation
import SwiftUI

/// Buyer return request from `CartService.requestReturn` and `OrderDetailScreen._return`.
///
/// GET  /api/storefront/orders/{id}
/// POST /api/storefront/orders/{id}/return   {"reason": string}
///
/// The Dart buyer app has no refund endpoint. Payment gateway `/return` URLs are not refunds.
enum LaniReturns {
  struct Order: Equatable {
    var id: String
    var status: String
    var serverCanReturn: Bool
    var returnReason: String

    var returned: Bool { status.uppercased() == "RETURNED" }

    /// Dart: `canReturn == true` or status `DELIVERED`, and not already returned.
    var mayRequest: Bool {
      (serverCanReturn || status.uppercased() == "DELIVERED") && !returned
    }
  }

  struct Receipt: Equatable {
    var id: String
    var status: String
  }

  struct CallError: Error {
    let message: String
  }

  static func load(id: String) async throws -> Order {
    let clean = id.trimmingCharacters(in: .whitespacesAndNewlines)
    if clean.isEmpty { throw CallError(message: copy("err_order_not_found")) }
    let (data, code) = try await call(method: "GET", id: clean, action: "", body: nil)
    if !(200 ... 299).contains(code) { throw failure(status: code, data: data) }
    guard let body = jsonObject(data) else { throw CallError(message: copy("err_generic")) }
    let order = body["order"] as? [String: Any] ?? body
    let status = text(order["status"])
    let parsedId = text(order["id"])
    if status.isEmpty && parsedId.isEmpty {
      throw CallError(message: copy("err_generic"))
    }
    return Order(
      id: parsedId.isEmpty ? clean : parsedId,
      status: status,
      serverCanReturn: isTrue(order["canReturn"]),
      returnReason: text(order["returnReason"])
    )
  }

  static func request(id: String, reason: String) async throws -> Receipt {
    let clean = id.trimmingCharacters(in: .whitespacesAndNewlines)
    let why = reason.trimmingCharacters(in: .whitespacesAndNewlines)
    if clean.isEmpty { throw CallError(message: copy("err_order_not_found")) }
    if why.utf16.count < 3 { throw CallError(message: copy("err_return_reason")) }
    let payload = try JSONSerialization.data(withJSONObject: ["reason": why])
    let (data, code) = try await call(method: "POST", id: clean, action: "return", body: payload)
    if !(200 ... 299).contains(code) { throw failure(status: code, data: data) }
    guard let body = jsonObject(data) else { throw CallError(message: copy("err_generic")) }
    let status = text(body["status"])
    return Receipt(id: text(body["id"]).isEmpty ? clean : text(body["id"]), status: status.isEmpty ? "RETURNED" : status)
  }

  static func statusLabel(_ status: String) -> String {
    switch status.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
    case "PENDING":
      return copy("order_status_pending")
    case "AWAITING_PAYMENT":
      return copy("order_status_awaiting")
    case "PROCESSING", "CONFIRMED", "PAID":
      return copy("order_status_confirmed")
    case "SHIPPED", "DISPATCHED", "OUT_FOR_DELIVERY":
      return copy("order_status_shipped")
    case "DELIVERED":
      return copy("order_status_delivered")
    case "RETURNED":
      return copy("order_status_returned")
    case "CANCELLED", "CANCELED", "FAILED":
      return copy("order_status_cancelled")
    default:
      return copy("order_status_unknown")
    }
  }

  static func orderTitle(_ id: String) -> String {
    let raw = id.trimmingCharacters(in: .whitespacesAndNewlines)
    let head = raw.count > 8 ? String(raw.prefix(8)) : raw
    return "داواکاری \u{2066}\(head.uppercased())\u{2069}"
  }

  static func copy(_ key: String) -> String {
    switch key {
    case "err_generic":
      return "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
    case "err_network":
      return "کێشەی ھێڵی ئینتەرنێت ھەیە. تکایە دووبارە ھەوڵبدەرەوە."
    case "err_timeout":
      return "وەڵامەکە زۆر دواکەوت. دووبارە ھەوڵبدەرەوە."
    case "err_unauthorized":
      return "تکایە دووبارە بچۆ ژوورەوە."
    case "err_order_return_blocked":
      return "گەڕاندنەوە تەنھا بۆ ئەو داواکارییانەیە کە گەیشتوون"
    case "err_return_reason":
      return "تکایە ھۆکارێکی کورت بنووسە"
    case "err_order_not_found":
      return "داواکارییەکە نەھاتەوە"
    case "order_status_awaiting":
      return "چاوەڕوانی پارەدان"
    case "order_status_cancelled":
      return "ھەڵوەشاوەتەوە"
    case "order_status_confirmed":
      return "پشتڕاستکراوە"
    case "order_status_delivered":
      return "گەیشتووە"
    case "order_status_pending":
      return "چاوەڕوانکراو"
    case "order_status_returned":
      return "داوای گەڕاندنەوە کراوە"
    case "order_status_shipped":
      return "نێردراوە"
    case "order_status_unknown":
      return "نوێکردنەوەی دۆخ"
    case "return_order":
      return "داوای گەڕاندنەوە"
    case "return_order_confirm":
      return "دەتەوێت داوای گەڕاندنەوە بۆ ئەم داواکارییە گەیشتووە بکەیت؟"
    case "return_order_done":
      return "داوای گەڕاندنەوە نێردرا، فرۆشگا بەم زووانە پەیوەندیت پێوە دەکات"
    case "return_reason":
      return "ھۆکاری گەڕاندنەوە چییە؟"
    default:
      return "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
    }
  }

  private static func call(method: String, id: String, action: String, body: Data?) async throws -> (Data, Int) {
    guard var parts = URLComponents(url: LaniAPI.base, resolvingAgainstBaseURL: false) else {
      throw URLError(.badURL)
    }
    let suffix = action.isEmpty ? "" : "/\(action)"
    parts.percentEncodedPath = "/api/storefront/orders/\(encodePath(id))\(suffix)"
    guard let url = parts.url else { throw URLError(.badURL) }
    var request = URLRequest(url: url)
    request.httpMethod = method
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.timeoutInterval = 20
    if let token = LaniSession.token {
      request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    }
    if let body {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = body
    }
    do {
      let (data, response) = try await URLSession.shared.data(for: request)
      let code = (response as? HTTPURLResponse)?.statusCode ?? 0
      return (data, code)
    } catch let error as URLError {
      if error.code == .timedOut { throw CallError(message: copy("err_timeout")) }
      throw CallError(message: copy("err_network"))
    } catch {
      throw CallError(message: copy("err_generic"))
    }
  }

  private static func failure(status: Int, data: Data) -> CallError {
    let key = text(jsonObject(data)?["errorKey"])
    if key == "err_return_reason" || key == "err_order_return_blocked" || key == "err_unauthorized" || key == "err_order_not_found" || key == "err_generic" || key == "err_network" || key == "err_timeout" {
      return CallError(message: copy(key))
    }
    if status == 401 || status == 403 { return CallError(message: copy("err_unauthorized")) }
    if status == 404 { return CallError(message: copy("err_order_not_found")) }
    if [502, 503, 504, 520, 522, 523, 530].contains(status) {
      return CallError(message: copy("err_network"))
    }
    return CallError(message: copy("err_generic"))
  }

  private static func jsonObject(_ data: Data) -> [String: Any]? {
    if data.isEmpty { return nil }
    return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
  }

  private static func encodePath(_ id: String) -> String {
    var allowed = CharacterSet.urlPathAllowed
    allowed.remove(charactersIn: "/")
    return id.addingPercentEncoding(withAllowedCharacters: allowed) ?? id
  }

  private static func text(_ value: Any?) -> String {
    switch value {
    case let s as String:
      let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
      return trimmed == "null" ? "" : trimmed
    case let n as NSNumber:
      return n.stringValue
    default:
      return ""
    }
  }

  private static func isTrue(_ value: Any?) -> Bool {
    if let flag = value as? Bool { return flag }
    if let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() {
      return number.boolValue
    }
    return false
  }
}

struct LaniReturnsScreen: View {
  let orderId: String

  @State private var phase: Load = .loading
  @State private var order: LaniReturns.Order?
  @State private var reason = ""
  @State private var note = ""
  @State private var busy = false
  @State private var sent = false

  var body: some View {
    Group {
      switch phase {
      case .loading:
        LaniSkeleton()
      case .failed:
        LaniRetry(message: note.isEmpty ? LaniReturns.copy("err_order_not_found") : note) {
          await load()
        }
      case .ready:
        if let order {
          content(order)
        } else {
          LaniRetry(message: LaniReturns.copy("err_generic")) { await load() }
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(LaniChrome.canvas)
    .navigationTitle(LaniReturns.copy("return_order"))
    .navigationBarTitleDisplayMode(.inline)
    .environment(\.layoutDirection, LaniLocale.rtl ? .rightToLeft : .leftToRight)
    .task(id: orderId) { await load() }
  }

  private func content(_ order: LaniReturns.Order) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Text(LaniReturns.statusLabel(order.status))
          .font(.system(size: 22, weight: .bold))
          .foregroundStyle(Color.primary)
        Text(LaniReturns.orderTitle(order.id))
          .font(.system(.body, design: .monospaced))
          .foregroundStyle(Color.primary)
        if order.returned || sent {
          Text(LaniReturns.copy("return_order_done"))
            .foregroundStyle(.secondary)
          if !order.returnReason.isEmpty {
            Text(order.returnReason)
              .foregroundStyle(Color.primary)
          }
        } else if order.mayRequest {
          Text(LaniReturns.copy("return_order_confirm"))
            .foregroundStyle(Color.primary)
          Text(LaniReturns.copy("return_reason"))
            .font(.system(size: 14, weight: .semibold))
          TextField("", text: $reason, axis: .vertical)
            .lineLimit(3 ... 6)
            .padding(12)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityLabel(LaniReturns.copy("return_reason"))
          if !note.isEmpty {
            Text(note)
              .foregroundStyle(Color.primary)
          }
          Button {
            Task { await submit() }
          } label: {
            Text(busy ? "…" : LaniReturns.copy("return_order"))
              .font(.system(size: 16, weight: .semibold))
              .foregroundStyle(.white)
              .frame(maxWidth: .infinity)
              .padding(.vertical, 14)
              .background(LaniChrome.ocean.opacity(busy ? 0.45 : 1), in: Capsule())
          }
          .buttonStyle(LaniSpringButtonStyle())
          .disabled(busy)
        } else {
          Text(LaniReturns.copy("err_order_return_blocked"))
            .foregroundStyle(Color.primary)
        }
      }
      .padding(16)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private func load() async {
    phase = .loading
    note = ""
    do {
      order = try await LaniReturns.load(id: orderId)
      sent = order?.returned == true
      phase = .ready
    } catch let error as LaniReturns.CallError {
      note = error.message
      phase = .failed
    } catch {
      note = LaniReturns.copy("err_generic")
      phase = .failed
    }
  }

  private func submit() async {
    if busy { return }
    let why = reason.trimmingCharacters(in: .whitespacesAndNewlines)
    if why.utf16.count < 3 {
      note = LaniReturns.copy("err_return_reason")
      return
    }
    busy = true
    note = ""
    defer { busy = false }
    do {
      let receipt = try await LaniReturns.request(id: orderId, reason: why)
      if var current = order {
        current.status = receipt.status
        current.serverCanReturn = false
        current.returnReason = why
        order = current
      }
      if let fresh = try? await LaniReturns.load(id: orderId) {
        order = fresh
      }
      reason = ""
      sent = true
    } catch let error as LaniReturns.CallError {
      note = error.message
    } catch {
      note = LaniReturns.copy("err_generic")
    }
  }
}
