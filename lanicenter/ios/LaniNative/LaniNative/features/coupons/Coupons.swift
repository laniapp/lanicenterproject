import Foundation
import SwiftUI
import UIKit

/// Buyer coupon preview. Dart posts `{ code }` and, after a quote, sends
/// `couponCode` on checkout. There is no buyer voucher list.
enum LaniCouponEndpoints {
  static let preview = "/api/storefront/coupons/preview"
  static let checkout = "/api/storefront/checkout"
  static let checkoutField = "couponCode"
}

enum LaniCouponCopy {
  static func of(_ key: String) -> String {
    lines[key] ?? lines["err_generic"] ?? key
  }

  private static let lines = [
    "coupon_applied": "کوپۆن جێبەجێ کرا",
    "coupon_apply": "جێبەجێکردن",
    "coupon_clear": "لابردن",
    "coupon_code": "کۆدی کۆپۆن",
    "coupon_hint": "بۆ نموونە: WELCOME10",
    "coupon_empty": "کۆدەکە بنووسە و جێبەجێی بکە.",
    "you_save": "داشکاندن",
    "retry": "دووبارە ھەوڵبدەرەوە",
    "err_cart_empty": "سەبەتەکەت بەتاڵە",
    "err_coupon_exhausted": "سنووری بەکارھێنانی ئەم کۆپۆنە تەواو بووە",
    "err_coupon_expired": "ئەم کۆپۆنە بەسەرچووە",
    "err_coupon_invalid": "کۆپۆن دروست نییە یان ناچالاکە",
    "err_coupon_min_order": "کۆی داواکاری کەمترە لە کەمترین بڕی پێویست بۆ ئەم کۆپۆنە",
    "err_coupon_not_started": "ئەم کۆپۆنە ھێشتا چالاک نەکراوە",
    "err_coupon_single_seller": "کۆپۆن تەنھا بۆ سەبەتەی یەک فرۆشیار کار دەکات",
    "err_generic": "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.",
    "err_network": "کێشەی ھێڵی ئینتەرنێت ھەیە. تکایە دووبارە ھەوڵبدەرەوە.",
    "err_storefront_org": "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.",
    "err_timeout": "وەڵامەکە زۆر دواکەوت. دووبارە ھەوڵبدەرەوە.",
    "err_unauthorized": "تکایە دووبارە بچۆ ژوورەوە.",
  ]
}

enum LaniCouponCode {
  /// Same fold the server uses before lookup: trim, drop spaces, uppercase.
  static func normalize(_ raw: String) -> String {
    raw.trimmingCharacters(in: .whitespacesAndNewlines)
      .uppercased()
      .replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
  }
}

struct LaniCouponQuote: Equatable {
  let couponId: String
  let code: String
  let type: String
  let value: Double
  let discountIqd: Int
  let subtotalIqd: Int
  let totalIqd: Int

  init?(json: [String: Any]) {
    let couponId = LaniCouponJSON.text(json["couponId"])
    let code = LaniCouponJSON.text(json["code"])
    guard !couponId.isEmpty, !code.isEmpty else { return nil }
    guard
      let discountIqd = LaniCouponJSON.int(json["discountIqd"]),
      let subtotalIqd = LaniCouponJSON.int(json["subtotalIqd"]),
      let totalIqd = LaniCouponJSON.int(json["totalIqd"])
    else { return nil }
    let rawType = LaniCouponJSON.text(json["type"]).uppercased()
    self.couponId = couponId
    self.code = code
    self.type = rawType == "PERCENT" ? "PERCENT" : "FIXED_IQD"
    self.value = LaniCouponJSON.double(json["value"])
    self.discountIqd = discountIqd
    self.subtotalIqd = subtotalIqd
    self.totalIqd = totalIqd
  }
}

enum LaniCouponMoney {
  static func digits(_ value: Int) -> String {
    let formatter = NumberFormatter()
    formatter.locale = Locale(identifier: "en_US")
    formatter.numberStyle = .decimal
    formatter.maximumFractionDigits = 0
    return formatter.string(from: NSNumber(value: value)) ?? "0"
  }

  static func iqd(_ value: Int) -> String {
    "\(digits(value)) IQD"
  }
}

enum LaniCouponCheckout {
  /// Dart adds `couponCode` only after preview stored a quote.
  @MainActor
  static func field(for model: LaniCouponModel) -> [String: String] {
    guard let code = model.checkoutCode else { return [:] }
    return [LaniCouponEndpoints.checkoutField: code]
  }
}

@MainActor
final class LaniCouponModel: ObservableObject {
  @Published var code = ""
  @Published private(set) var quote: LaniCouponQuote?
  @Published private(set) var errorMessage: String?
  @Published private(set) var busy = false
  private var appliedRaw = ""

  var checkoutCode: String? {
    guard quote != nil else { return nil }
    let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
  }

  func edit(_ next: String) {
    code = next
    guard quote != nil else { return }
    if LaniCouponCode.normalize(next) != LaniCouponCode.normalize(appliedRaw) {
      quote = nil
      errorMessage = nil
      appliedRaw = ""
    }
  }

  func clear() {
    code = ""
    quote = nil
    errorMessage = nil
    appliedRaw = ""
  }

  func apply() async {
    let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty {
      quote = nil
      errorMessage = nil
      appliedRaw = ""
      return
    }
    if busy { return }
    busy = true
    errorMessage = nil
    UIImpactFeedbackGenerator(style: .light).impactOccurred()
    defer { busy = false }
    do {
      let next = try await LaniCouponAPI.preview(code: trimmed)
      if Task.isCancelled { return }
      quote = next
      appliedRaw = trimmed
      errorMessage = nil
    } catch is CancellationError {
      return
    } catch let failure as LaniCouponAPI.Failure {
      quote = nil
      appliedRaw = ""
      errorMessage = failure.message
    } catch {
      quote = nil
      appliedRaw = ""
      errorMessage = LaniCouponCopy.of("err_generic")
    }
  }
}

enum LaniCouponAPI {
  struct Failure: Error {
    let message: String
  }

  static func preview(code: String) async throws -> LaniCouponQuote {
    guard var parts = URLComponents(url: LaniAPI.base, resolvingAgainstBaseURL: false) else {
      throw Failure(message: LaniCouponCopy.of("err_network"))
    }
    parts.path = LaniCouponEndpoints.preview
    guard let url = parts.url else {
      throw Failure(message: LaniCouponCopy.of("err_network"))
    }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.timeoutInterval = 20
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    if let token = LaniSession.token {
      request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    }
    request.httpBody = try JSONSerialization.data(withJSONObject: ["code": code])
    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await URLSession.shared.data(for: request)
    } catch let error as URLError {
      switch error.code {
      case .timedOut:
        throw Failure(message: LaniCouponCopy.of("err_timeout"))
      case .cancelled:
        throw CancellationError()
      default:
        throw Failure(message: LaniCouponCopy.of("err_network"))
      }
    }
    guard let http = response as? HTTPURLResponse else {
      throw Failure(message: LaniCouponCopy.of("err_network"))
    }
    let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    if http.statusCode == 401 || http.statusCode == 403 {
      throw Failure(message: LaniCouponCopy.of("err_unauthorized"))
    }
    if !(200 ... 299).contains(http.statusCode) {
      throw Failure(message: message(for: json))
    }
    if LaniCouponJSON.bool(json["ok"]) == false {
      throw Failure(message: message(for: json))
    }
    guard let quote = LaniCouponQuote(json: json) else {
      throw Failure(message: LaniCouponCopy.of("err_generic"))
    }
    return quote
  }

  private static func message(for json: [String: Any]) -> String {
    let key = LaniCouponJSON.text(json["errorKey"])
    let alternate = key.isEmpty ? LaniCouponJSON.text(json["error_key"]) : key
    if !alternate.isEmpty {
      return LaniCouponCopy.of(alternate)
    }
    return LaniCouponCopy.of("err_generic")
  }
}

enum LaniCouponJSON {
  static func text(_ value: Any?) -> String {
    switch value {
    case let text as String:
      let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
      return trimmed == "null" ? "" : trimmed
    case let number as NSNumber:
      return number.stringValue
    default:
      return ""
    }
  }

  static func int(_ value: Any?) -> Int? {
    switch value {
    case let number as NSNumber:
      return number.intValue
    case let text as String:
      return Int(text.filter { $0.isNumber })
    default:
      return nil
    }
  }

  static func double(_ value: Any?) -> Double {
    switch value {
    case let number as NSNumber:
      return number.doubleValue
    case let text as String:
      return Double(text) ?? 0
    default:
      return 0
    }
  }

  static func bool(_ value: Any?) -> Bool? {
    switch value {
    case let flag as Bool:
      return flag
    case let number as NSNumber:
      return number.boolValue
    default:
      return nil
    }
  }
}

struct LaniCouponsScreen: View {
  @StateObject private var model = LaniCouponModel()

  var body: some View {
    LaniCouponForm(model: model)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
      .background(LaniChrome.canvas)
      .navigationTitle(LaniCouponCopy.of("coupon_code"))
      .navigationBarTitleDisplayMode(.inline)
  }
}

struct LaniCouponForm: View {
  @ObservedObject var model: LaniCouponModel

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text(LaniCouponCopy.of("coupon_code"))
          .font(.system(size: 16, weight: .heavy))
          .foregroundStyle(Color(red: 28 / 255, green: 28 / 255, blue: 30 / 255))
        TextField(LaniCouponCopy.of("coupon_hint"), text: Binding(
          get: { model.code },
          set: { model.edit($0) }
        ))
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled(true)
        .submitLabel(.done)
        .onSubmit {
          guard !model.busy else { return }
          Task { await model.apply() }
        }
        .padding(12)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: Color.black.opacity(0.06), radius: 8, y: 2)
        if let errorMessage = model.errorMessage {
          Text(errorMessage)
            .font(.system(size: 12))
            .foregroundStyle(Color(red: 220 / 255, green: 38 / 255, blue: 38 / 255))
            .fixedSize(horizontal: false, vertical: true)
        }
        if model.busy && model.quote == nil {
          RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(Color(red: 216 / 255, green: 216 / 255, blue: 222 / 255))
            .frame(height: 88)
        }
        if let quote = model.quote {
          quoteCard(quote)
        } else if model.errorMessage == nil && !model.busy {
          Text(LaniCouponCopy.of("coupon_empty"))
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255).opacity(0.6))
            .fixedSize(horizontal: false, vertical: true)
        }
        Button {
          Task { await model.apply() }
        } label: {
          Text(buttonTitle)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
              LaniChrome.ocean.opacity(model.busy ? 0.45 : 1),
              in: Capsule()
            )
        }
        .buttonStyle(LaniSpringButtonStyle())
        .disabled(model.busy)
      }
      .padding(16)
    }
    .scrollDismissesKeyboard(.interactively)
    .background(LaniChrome.canvas)
    .animation(.easeOut(duration: 0.22), value: model.quote?.couponId)
    .animation(.easeOut(duration: 0.22), value: model.errorMessage)
    .animation(.easeOut(duration: 0.22), value: model.busy)
  }

  private var buttonTitle: String {
    if model.busy { return "…" }
    if model.errorMessage != nil { return LaniCouponCopy.of("retry") }
    return LaniCouponCopy.of("coupon_apply")
  }

  private func quoteCard(_ quote: LaniCouponQuote) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Text(LaniCouponCopy.of("coupon_applied"))
          .font(.system(size: 15, weight: .bold))
          .foregroundStyle(Color(red: 5 / 255, green: 150 / 255, blue: 105 / 255))
          .lineLimit(2)
          .frame(maxWidth: .infinity, alignment: .leading)
        Button(LaniCouponCopy.of("coupon_clear")) {
          model.clear()
        }
        .font(.system(size: 15, weight: .bold))
        .foregroundStyle(LaniChrome.ocean.opacity(model.busy ? 0.4 : 1))
        .disabled(model.busy)
        .buttonStyle(LaniSpringButtonStyle())
      }
      Text(quote.code)
        .font(.system(size: 13, weight: .semibold, design: .monospaced))
        .lineLimit(1)
        .truncationMode(.tail)
      if quote.discountIqd > 0 {
        HStack(spacing: 8) {
          Text(LaniCouponCopy.of("you_save"))
            .frame(maxWidth: .infinity, alignment: .leading)
          Text(LaniCouponMoney.iqd(quote.discountIqd))
            .monospacedDigit()
        }
        .font(.system(size: 13, weight: .bold))
        .foregroundStyle(Color(red: 217 / 255, green: 119 / 255, blue: 6 / 255))
      }
      Text("کۆی نوێ: \(LaniCouponMoney.digits(quote.totalIqd)) IQD")
        .font(.system(size: 16, weight: .heavy))
        .monospacedDigit()
        .foregroundStyle(Color(red: 28 / 255, green: 28 / 255, blue: 30 / 255))
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    .shadow(color: Color.black.opacity(0.06), radius: 8, y: 2)
  }
}
