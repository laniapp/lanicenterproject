import SwiftUI

struct LaniLoyaltyAccount: Equatable {
  var points: Int
  var tier: String
}

struct LaniLoyaltyPreview: Equatable {
  var points: Int
}

struct LaniLoyaltyScreen: View {
  @State private var phase: LoyaltyPhase = .loading
  @State private var account = LaniLoyaltyAccount(points: 0, tier: "BRONZE")
  @State private var preview = LaniLoyaltyPreview(points: 0)
  @State private var loadedOnce = false

  var body: some View {
    ScrollView {
      switch phase {
      case .loading:
        LaniSkeleton()
      case .signedOut(let message):
        signedOut(message)
          .frame(minHeight: 360)
      case .failed(let message):
        LaniRetry(message: message) { await load() }
          .frame(minHeight: 360)
      case .ready:
        ready
          .padding(16)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(LaniChrome.canvas)
    .navigationTitle(LoyaltyCopy.title)
    .navigationBarTitleDisplayMode(.inline)
    .environment(\.layoutDirection, LaniLocale.rtl ? .rightToLeft : .leftToRight)
    .refreshable { await load() }
    .task { await load() }
    .onAppear {
      guard loadedOnce else {
        loadedOnce = true
        return
      }
      Task { await load() }
    }
  }

  private var ready: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(LoyaltyCopy.tier(account.tier))
        .font(.system(size: 22, weight: .heavy))
        .foregroundStyle(Color.primary)
        .frame(maxWidth: .infinity, alignment: .leading)
      Text(LoyaltyCopy.points(account.points))
        .font(.system(size: 16).monospacedDigit())
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
      if account.points <= 0 {
        howToEarn
          .padding(.top, 16)
      }
      previewCard
        .padding(.top, 16)
      Text(LoyaltyCopy.hint)
        .font(.system(size: 16))
        .foregroundStyle(.secondary)
        .lineSpacing(6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 12)
    }
  }

  private var howToEarn: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(LoyaltyCopy.howTitle)
        .font(.system(size: 15, weight: .heavy))
        .foregroundStyle(Color.primary)
        .frame(maxWidth: .infinity, alignment: .leading)
      Text(LoyaltyCopy.howBody)
        .font(.system(size: 13.5))
        .foregroundStyle(.secondary)
        .lineSpacing(6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(14)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
  }

  private var previewCard: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(LoyaltyCopy.earnTitle)
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(Color.primary)
        .frame(maxWidth: .infinity, alignment: .leading)
      Text(LoyaltyCopy.earnPoints(preview.points))
        .font(.system(size: 14).monospacedDigit())
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
  }

  private func signedOut(_ message: String) -> some View {
    VStack(spacing: 12) {
      Text(message)
        .font(.system(size: 16, weight: .medium))
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
      NavigationLink {
        LaniLoginScreen()
      } label: {
        Text(LoyaltyCopy.signIn)
          .font(.system(size: 16, weight: .semibold))
          .foregroundStyle(Color.white)
          .padding(.horizontal, 18)
          .padding(.vertical, 12)
          .background(LaniChrome.ocean, in: Capsule())
      }
      .buttonStyle(LaniSpringButtonStyle())
    }
    .padding(24)
    .frame(maxWidth: .infinity)
  }

  private func load() async {
    guard LaniSession.signedIn else {
      phase = .signedOut(LoyaltyCopy.auth)
      return
    }
    switch phase {
    case .ready:
      break
    default:
      phase = .loading
    }
    let total = await LoyaltyJSON.cartSubtotal()
    do {
      async let loyaltyBody = LaniAPI.data(path: LoyaltyAPI.account)
      async let previewBody = LaniAPI.data(
        path: LoyaltyAPI.earnPreview,
        query: [URLQueryItem(name: "cartTotal", value: LoyaltyJSON.cartQuery(total))]
      )
      let (loyalty, earn) = try await (loyaltyBody, previewBody)
      account = LoyaltyJSON.account(from: loyalty)
      preview = LoyaltyJSON.preview(from: earn)
      phase = .ready
    } catch LaniAPIError.unauthorized {
      phase = .signedOut(LoyaltyCopy.unauthorized)
    } catch {
      phase = .failed(LoyaltyCopy.failure(error))
    }
  }
}

private enum LoyaltyPhase {
  case loading
  case signedOut(String)
  case failed(String)
  case ready
}

private enum LoyaltyAPI {
  static let account = "api/storefront/loyalty"
  static let earnPreview = "api/storefront/loyalty/earn-preview"
  static let cart = "api/storefront/cart"
}

private enum LoyaltyCopy {
  static let title = "خەڵاتی Lani"
  static let auth = "بچۆ ژوورەوە بۆ خەڵات"
  static let signIn = "چوونەژوورەوە"
  static let earnTitle = "خاڵ لەسەر ئەم سەبەتە"
  static let hint = "خاڵ لە دوای تەواوبوونی داواکاری. ئاستەکان ڕێژەی باشتر دەکەنەوە."
  static let howTitle = "چۆن خاڵ بەدەست بھێنیت"
  static let howBody = "دوای تەواوبوونی داواکاری خاڵ وەردەگریت. ئاستی بەرزتر ڕێژەی باشتر دەدات. خاڵەکان دوای سەرکەوتنی پارەدان دەردەکەون."
  static let unauthorized = "تکایە دووبارە بچۆ ژوورەوە."
  static let generic = "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
  static let network = "کێشەی ھێڵی ئینتەرنێت ھەیە. تکایە دووبارە ھەوڵبدەرەوە."
  static let timeout = "وەڵامەکە زۆر دواکەوت. دووبارە ھەوڵبدەرەوە."

  static func points(_ value: Int) -> String { "\(value) خاڵ" }
  static func earnPoints(_ value: Int) -> String { "نزیکەی \(value) خاڵ" }

  static func tier(_ raw: String) -> String {
    let label: String
    switch raw.lowercased() {
    case "bronze":
      label = "برۆنز"
    case "silver":
      label = "زیو"
    case "gold":
      label = "زێڕ"
    case "platinum":
      label = "پلاتین"
    default:
      label = raw.isEmpty ? "BRONZE" : raw
    }
    return "ئاست: \(label)"
  }

  static func failure(_ error: Error) -> String {
    guard let url = error as? URLError else { return generic }
    switch url.code {
    case .timedOut:
      return timeout
    case .notConnectedToInternet, .networkConnectionLost, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed, .dataNotAllowed:
      return network
    default:
      return generic
    }
  }
}

private enum LoyaltyJSON {
  static func cartSubtotal() async -> Double {
    do {
      let body = try await LaniAPI.data(path: LoyaltyAPI.cart)
      return subtotal(from: body)
    } catch {
      return 0
    }
  }

  static func account(from body: Any) -> LaniLoyaltyAccount {
    let root = body as? [String: Any] ?? [:]
    let row = root["loyalty"] as? [String: Any] ?? root
    let points: Int
    if let raw = present(row["points"]) {
      points = intValue(raw)
    } else {
      points = intValue(present(row["balance"]))
    }
    let tier = text(row["tier"])
    return LaniLoyaltyAccount(points: points, tier: tier.isEmpty ? "BRONZE" : tier)
  }

  static func preview(from body: Any) -> LaniLoyaltyPreview {
    let obj = body as? [String: Any] ?? [:]
    return LaniLoyaltyPreview(points: intValue(present(obj["pointsPreview"])))
  }

  static func cartQuery(_ value: Double) -> String {
    guard value.isFinite, value > 0 else { return "0" }
    let rounded = value.rounded()
    if abs(value - rounded) < 0.000_001, rounded <= Double(Int.max), rounded >= Double(Int.min) {
      return String(Int(rounded))
    }
    return String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), value)
  }

  private static func subtotal(from body: Any) -> Double {
    guard let obj = body as? [String: Any] else { return 0 }
    if let raw = present(obj["subtotal"]) {
      return max(doubleValue(raw), 0)
    }
    guard let items = obj["items"] as? [Any] else { return 0 }
    var sum = 0.0
    for row in items {
      guard let line = row as? [String: Any] else { continue }
      if let raw = present(line["lineTotal"]) {
        sum += doubleValue(raw)
      } else {
        let unit = doubleValue(present(line["unitPrice"]) ?? present(line["price"]))
        let qty = doubleValue(present(line["quantity"]))
        sum += unit * qty
      }
    }
    return max(sum, 0)
  }

  private static func present(_ value: Any?) -> Any? {
    if value == nil || value is NSNull { return nil }
    return value
  }

  private static func text(_ value: Any?) -> String {
    switch present(value) {
    case let s as String:
      return s.trimmingCharacters(in: .whitespacesAndNewlines)
    case let n as NSNumber:
      return n.stringValue
    default:
      return ""
    }
  }

  private static func doubleValue(_ value: Any?) -> Double {
    switch present(value) {
    case let n as NSNumber:
      return n.doubleValue
    case let s as String:
      return Double(s.replacingOccurrences(of: ",", with: "")) ?? 0
    default:
      return 0
    }
  }

  private static func intValue(_ value: Any?) -> Int {
    let number = doubleValue(value)
    guard number.isFinite else { return 0 }
    if number >= Double(Int.max) { return Int.max }
    if number <= Double(Int.min) { return Int.min }
    return Int(number.rounded(.towardZero))
  }
}
