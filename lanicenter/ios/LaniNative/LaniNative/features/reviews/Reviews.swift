import SwiftUI
import UIKit

// Buyer reviews. Same routes as lanicenter/lib catalog_service and marketplace_api.
// GET  /api/storefront/products/{id}/reviews
// POST /api/storefront/products/{id}/reviews    { rating, comment }
// GET  /api/storefront/seller-reviews?sellerId=
// POST /api/storefront/seller-reviews          { sellerId, rating, comment }

private let productRowLimit = 8
private let sellerRowLimit = 5
private let commentLimit = 500

struct ProductReviewsSection: View {
  let productId: String
  var onSummary: (Double?, Int) -> Void = { _, _ in }

  var body: some View {
    ReviewSection(
      reloadKey: productId,
      titleKey: "reviews_title",
      actionKey: "write_review",
      composerTitleKey: "write_review",
      emptyKey: "reviews_empty",
      rowLimit: productRowLimit,
      summaryStar: 22,
      rowStar: 16,
      summarySize: 18,
      nameSize: 13,
      commentSize: 14,
      showPurchaseHint: true,
      load: { await ReviewApi.product(productId) },
      submit: { rating, comment in
        await ReviewApi.submitProduct(productId, rating: rating, comment: comment)
      },
      onSummary: onSummary
    )
  }
}

struct SellerReviewsSection: View {
  let sellerId: String

  var body: some View {
    ReviewSection(
      reloadKey: sellerId,
      titleKey: "seller_reviews_title",
      actionKey: "rate_seller",
      composerTitleKey: "seller_reviews_title",
      emptyKey: "seller_reviews_empty",
      rowLimit: sellerRowLimit,
      summaryStar: 20,
      rowStar: 14,
      summarySize: 16,
      nameSize: 12,
      commentSize: 13,
      showPurchaseHint: false,
      load: { await ReviewApi.seller(sellerId) },
      submit: { rating, comment in
        await ReviewApi.submitSeller(sellerId, rating: rating, comment: comment)
      },
      onSummary: { _, _ in }
    )
  }
}

private struct ReviewSection: View {
  let reloadKey: String
  let titleKey: String
  let actionKey: String
  let composerTitleKey: String
  let emptyKey: String
  let rowLimit: Int
  let summaryStar: CGFloat
  let rowStar: CGFloat
  let summarySize: CGFloat
  let nameSize: CGFloat
  let commentSize: CGFloat
  let showPurchaseHint: Bool
  let load: () async -> Result<ReviewPage, ReviewMessage>
  let submit: (Int, String) async -> Result<Void, ReviewMessage>
  let onSummary: (Double?, Int) -> Void

  @State private var phase: ReviewPhase = .loading
  @State private var page: ReviewPage?
  @State private var failure: String?
  @State private var notice: ReviewNotice?
  @State private var noticeID = UUID()
  @State private var composer = false
  @State private var signIn = false
  @State private var resumeWrite = false
  @State private var busy = false
  @State private var submitting = false
  @State private var formError: String?
  @State private var generation = 0

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .center, spacing: 8) {
        Text(ReviewCopy.line(titleKey))
          .font(.system(size: 16, weight: .heavy))
          .foregroundStyle(ReviewChrome.ink)
          .frame(maxWidth: .infinity, alignment: .leading)
        Button {
          Task { await beginWrite() }
        } label: {
          Text(ReviewCopy.line(actionKey))
            .font(.system(size: 16, weight: .bold))
            .foregroundStyle(LaniChrome.ocean.opacity(actionEnabled ? 1 : 0.4))
        }
        .disabled(!actionEnabled)
        .buttonStyle(LaniSpringButtonStyle())
      }
      .padding(.top, 18)

      if let name = page?.sellerName, !name.isEmpty {
        Text(name)
          .font(.system(size: 13))
          .foregroundStyle(ReviewChrome.muted)
      }
      if showPurchaseHint && phase != .loading && page?.canReview != true {
        Text(ReviewCopy.line("review_need_purchase"))
          .font(.system(size: 13))
          .foregroundStyle(ReviewChrome.muted)
          .fixedSize(horizontal: false, vertical: true)
      }
      if let notice {
        Text(notice.text)
          .font(.system(size: 13, weight: .medium))
          .foregroundStyle(notice.ok ? LaniChrome.ocean : ReviewChrome.danger)
          .fixedSize(horizontal: false, vertical: true)
      }

      switch phase {
      case .loading:
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .fill(Color.white)
          .frame(height: 72)
          .accessibilityLabel(ReviewCopy.line("reviews_title"))
      case .failed:
        VStack(alignment: .leading, spacing: 8) {
          Text(failure ?? ReviewCopy.line("err_generic"))
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(ReviewChrome.danger)
            .fixedSize(horizontal: false, vertical: true)
          Button(ReviewCopy.line("retry")) {
            Task { _ = await reload() }
          }
          .font(.system(size: 16, weight: .semibold))
          .foregroundStyle(LaniChrome.ocean)
          .buttonStyle(LaniSpringButtonStyle())
        }
      case .ready:
        let items = page?.items ?? []
        let count = page?.reviewCount ?? 0
        if showPurchaseHint && (count == 0 || items.isEmpty) {
          Text(ReviewCopy.line(emptyKey))
            .font(.system(size: 14))
            .foregroundStyle(ReviewChrome.muted)
            .fixedSize(horizontal: false, vertical: true)
        } else {
          ReviewSummary(avg: page?.ratingAvg, count: count, star: summaryStar, size: summarySize)
          if items.isEmpty {
            Text(ReviewCopy.line(emptyKey))
              .font(.system(size: 14))
              .foregroundStyle(ReviewChrome.muted)
              .fixedSize(horizontal: false, vertical: true)
          } else {
            VStack(alignment: .leading, spacing: 12) {
              ForEach(Array(items.prefix(rowLimit))) { row in
                ReviewLine(row: row, star: rowStar, nameSize: nameSize, commentSize: commentSize)
              }
            }
          }
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .task(id: reloadKey) { _ = await reload() }
    .sheet(isPresented: $composer) {
      ReviewComposer(
        title: ReviewCopy.line(composerTitleKey),
        busy: submitting,
        error: formError,
        onClose: { if !submitting { composer = false } },
        onSend: { rating, comment in
          Task { await send(rating: rating, comment: comment) }
        }
      )
      .presentationDetents([.medium, .large])
      .presentationDragIndicator(.visible)
      .interactiveDismissDisabled(submitting)
    }
    .sheet(isPresented: $signIn) {
      NavigationStack {
        LaniLoginScreen()
          .safeAreaInset(edge: .top) {
            Text(ReviewCopy.line("auth_review"))
              .font(.system(size: 13))
              .foregroundStyle(ReviewChrome.muted)
              .frame(maxWidth: .infinity, alignment: .leading)
              .padding(.horizontal, 16)
              .padding(.vertical, 8)
          }
      }
    }
    .onChange(of: signIn) { _, open in
      guard !open, resumeWrite else { return }
      resumeWrite = false
      guard LaniSession.signedIn else { return }
      Task { await beginWrite() }
    }
  }

  private var actionEnabled: Bool {
    phase != .loading && !busy && !submitting
  }

  private func reload() async -> ReviewPage? {
    let ticket = generation + 1
    generation = ticket
    phase = .loading
    let result = await load()
    guard ticket == generation, !Task.isCancelled else { return nil }
    switch result {
    case .success(let loaded):
      page = loaded
      failure = nil
      phase = .ready
      onSummary(loaded.ratingAvg, loaded.reviewCount)
      return loaded
    case .failure(let message):
      failure = message.text
      phase = .failed
      onSummary(nil, 0)
      return nil
    }
  }

  private func beginWrite() async {
    guard !busy, phase != .loading, !submitting else { return }
    busy = true
    defer { busy = false }
    if !LaniSession.signedIn {
      flash(ReviewCopy.line("auth_review"), ok: false)
      resumeWrite = true
      signIn = true
      return
    }
    guard let loaded = await reload() else { return }
    guard loaded.canReview else {
      flash(ReviewCopy.line("err_review_not_purchased"), ok: false)
      return
    }
    formError = nil
    composer = true
  }

  private func send(rating: Int, comment: String) async {
    guard !submitting else { return }
    if let problem = ReviewRules.problem(rating: rating, comment: comment) {
      formError = problem
      return
    }
    submitting = true
    defer { submitting = false }
    let result = await submit(rating, comment)
    guard !Task.isCancelled else { return }
    switch result {
    case .success:
      UIImpactFeedbackGenerator(style: .light).impactOccurred()
      composer = false
      flash(ReviewCopy.line("review_saved"), ok: true)
      _ = await reload()
    case .failure(let message):
      formError = message.text
    }
  }

  private func flash(_ text: String, ok: Bool) {
    let id = UUID()
    noticeID = id
    notice = ReviewNotice(text: text, ok: ok)
    Task {
      try? await Task.sleep(nanoseconds: 2_200_000_000)
      if noticeID == id { notice = nil }
    }
  }
}

private enum ReviewPhase: Equatable {
  case loading
  case ready
  case failed
}

private struct ReviewNotice: Equatable {
  let text: String
  let ok: Bool
}

private struct ReviewSummary: View {
  let avg: Double?
  let count: Int
  let star: CGFloat
  let size: CGFloat

  var body: some View {
    HStack(spacing: 4) {
      Image(systemName: "star.fill")
        .font(.system(size: star))
        .foregroundStyle(ReviewChrome.star)
      Text(ReviewCopy.average(avg))
        .font(.system(size: size, weight: .black).monospacedDigit())
        .foregroundStyle(ReviewChrome.ink)
      Text(ReviewCopy.count(count))
        .font(.system(size: 14, weight: .medium).monospacedDigit())
        .foregroundStyle(ReviewChrome.muted)
        .padding(.leading, 4)
    }
    .accessibilityElement(children: .combine)
  }
}

private struct ReviewLine: View {
  let row: BuyerReview
  let star: CGFloat
  let nameSize: CGFloat
  let commentSize: CGFloat

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 8) {
        ReviewStars(rating: row.rating, size: star)
        Text(row.buyerName)
          .font(.system(size: nameSize, weight: .bold))
          .foregroundStyle(ReviewChrome.ink)
          .lineLimit(1)
        Spacer(minLength: 0)
      }
      if !row.comment.isEmpty {
        Text(row.comment)
          .font(.system(size: commentSize))
          .foregroundStyle(ReviewChrome.ink)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
  }
}

private struct ReviewStars: View {
  let rating: Int
  var size: CGFloat = 16
  var interactive = false
  var onPick: ((Int) -> Void)?

  var body: some View {
    let clamped = min(max(rating, 0), 5)
    HStack(spacing: 4) {
      ForEach(1...5, id: \.self) { n in
        Image(systemName: n <= clamped ? "star.fill" : "star")
          .font(.system(size: size))
          .foregroundStyle(n <= clamped ? ReviewChrome.star : ReviewChrome.starEmpty)
          .scaleEffect(n <= clamped ? 1 : 0.92)
          .animation(.easeOut(duration: 0.18), value: clamped)
          .allowsHitTesting(interactive)
          .onTapGesture {
            UISelectionFeedbackGenerator().selectionChanged()
            onPick?(n)
          }
          .accessibilityLabel("\(n) / 5")
      }
    }
    .accessibilityElement(children: interactive ? .contain : .combine)
  }
}

private struct ReviewComposer: View {
  let title: String
  let busy: Bool
  let error: String?
  let onClose: () -> Void
  let onSend: (Int, String) -> Void

  @State private var rating = 0
  @State private var comment = ""

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        Text(title)
          .font(.system(size: 18, weight: .heavy))
          .foregroundStyle(ReviewChrome.ink)
          .frame(maxWidth: .infinity, alignment: .leading)
        Text(ReviewCopy.line("review_rate_hint"))
          .font(.system(size: 13))
          .foregroundStyle(ReviewChrome.muted)
          .multilineTextAlignment(.center)
          .frame(maxWidth: .infinity)
        ReviewStars(rating: rating, size: 36, interactive: !busy) { next in
          rating = next
        }
        .frame(maxWidth: .infinity)
        Text(rating > 0 ? "\(rating) / 5" : " ")
          .font(.system(size: 13, weight: .heavy).monospacedDigit())
          .foregroundStyle(ReviewChrome.muted)
          .opacity(rating > 0 ? 1 : 0)
          .animation(.easeOut(duration: 0.16), value: rating)
          .frame(maxWidth: .infinity)
        Text(ReviewCopy.line("review_comment"))
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(ReviewChrome.muted)
        TextField(ReviewCopy.line("review_comment_hint"), text: $comment, axis: .vertical)
          .lineLimit(4...6)
          .textInputAutocapitalization(.sentences)
          .font(.system(size: 16))
          .padding(12)
          .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
          .onChange(of: comment) { _, next in
            if next.count > commentLimit {
              comment = String(next.prefix(commentLimit))
            }
          }
        if let error, !error.isEmpty {
          Text(error)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(ReviewChrome.danger)
            .fixedSize(horizontal: false, vertical: true)
        }
        HStack {
          Button(ReviewCopy.line("profile_cancel"), action: onClose)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(ReviewChrome.muted)
            .disabled(busy)
          Spacer()
          Button(busy ? "…" : ReviewCopy.line("submit_review")) {
            onSend(rating, comment)
          }
          .font(.system(size: 16, weight: .semibold))
          .foregroundStyle(Color.white)
          .padding(.horizontal, 16)
          .padding(.vertical, 12)
          .background(LaniChrome.ocean.opacity(canSend ? 1 : 0.4), in: Capsule())
          .disabled(!canSend)
          .buttonStyle(LaniSpringButtonStyle())
        }
      }
      .padding(20)
    }
    .background(LaniChrome.canvas)
  }

  private var canSend: Bool {
    rating >= 1 && rating <= 5 && !busy
  }
}

private enum ReviewChrome {
  static let star = Color(red: 245 / 255, green: 165 / 255, blue: 36 / 255)
  static let starEmpty = Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255).opacity(0.55)
  static let ink = Color(red: 28 / 255, green: 28 / 255, blue: 30 / 255)
  static let muted = Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255)
  static let danger = Color(red: 180 / 255, green: 35 / 255, blue: 24 / 255)
}

struct BuyerReview: Identifiable, Equatable {
  let id: String
  let rating: Int
  let comment: String
  let buyerName: String
  let createdAt: String
  let mine: Bool
}

struct ReviewPage: Equatable {
  let sellerName: String
  let ratingAvg: Double?
  let reviewCount: Int
  let canReview: Bool
  let myReviewId: String?
  let items: [BuyerReview]
}

private struct ReviewMessage: Error {
  let text: String
}

private enum ReviewRules {
  static func problem(rating: Int, comment: String) -> String? {
    if rating < 1 || rating > 5 { return ReviewCopy.line("err_review_rating") }
    let text = String(comment.trimmingCharacters(in: .whitespacesAndNewlines).prefix(commentLimit))
    if text.count == 1 { return ReviewCopy.line("err_review_comment") }
    return nil
  }

  static func trimmed(_ comment: String) -> String {
    String(comment.trimmingCharacters(in: .whitespacesAndNewlines).prefix(commentLimit))
  }
}

private enum ReviewApi {
  static func product(_ productId: String) async -> Result<ReviewPage, ReviewMessage> {
    let id = productId.trimmingCharacters(in: .whitespacesAndNewlines)
    if id.isEmpty { return .failure(ReviewMessage(text: ReviewCopy.line("err_product_not_found"))) }
    guard let url = productURL(id) else { return .failure(ReviewMessage(text: ReviewCopy.line("err_network"))) }
    return await read(url: url, fallbackCountToItems: true, keepSeller: false)
  }

  static func seller(_ sellerId: String) async -> Result<ReviewPage, ReviewMessage> {
    let id = sellerId.trimmingCharacters(in: .whitespacesAndNewlines)
    if id.isEmpty {
      return .success(ReviewPage(sellerName: "", ratingAvg: nil, reviewCount: 0, canReview: false, myReviewId: nil, items: []))
    }
    guard let url = sellerURL(id) else { return .failure(ReviewMessage(text: ReviewCopy.line("err_network"))) }
    return await read(url: url, fallbackCountToItems: false, keepSeller: true)
  }

  static func submitProduct(_ productId: String, rating: Int, comment: String) async -> Result<Void, ReviewMessage> {
    let id = productId.trimmingCharacters(in: .whitespacesAndNewlines)
    if id.isEmpty { return .failure(ReviewMessage(text: ReviewCopy.line("err_product_not_found"))) }
    let text = ReviewRules.trimmed(comment)
    if let problem = ReviewRules.problem(rating: rating, comment: text) { return .failure(ReviewMessage(text: problem)) }
    if LaniSession.token == nil { return .failure(ReviewMessage(text: ReviewCopy.line("err_unauthorized"))) }
    guard let url = productURL(id) else { return .failure(ReviewMessage(text: ReviewCopy.line("err_network"))) }
    return await post(url: url, body: ["rating": rating, "comment": text])
  }

  static func submitSeller(_ sellerId: String, rating: Int, comment: String) async -> Result<Void, ReviewMessage> {
    let id = sellerId.trimmingCharacters(in: .whitespacesAndNewlines)
    if id.isEmpty { return .failure(ReviewMessage(text: ReviewCopy.line("err_generic"))) }
    let text = ReviewRules.trimmed(comment)
    if let problem = ReviewRules.problem(rating: rating, comment: text) { return .failure(ReviewMessage(text: problem)) }
    if LaniSession.token == nil { return .failure(ReviewMessage(text: ReviewCopy.line("err_unauthorized"))) }
    guard let url = sellerPostURL() else { return .failure(ReviewMessage(text: ReviewCopy.line("err_network"))) }
    return await post(url: url, body: ["sellerId": id, "rating": rating, "comment": text])
  }

  private static func read(url: URL, fallbackCountToItems: Bool, keepSeller: Bool) async -> Result<ReviewPage, ReviewMessage> {
    switch await send(url: url, method: "GET", body: nil) {
    case .failure(let transport):
      return .failure(ReviewMessage(text: transport.message))
    case .success(let payload):
      if !(200...299).contains(payload.code) {
        return .failure(ReviewMessage(text: ReviewCopy.explain(code: payload.code, json: payload.json)))
      }
      return .success(parse(payload.json, fallbackCountToItems: fallbackCountToItems, keepSeller: keepSeller))
    }
  }

  private static func post(url: URL, body: [String: Any]) async -> Result<Void, ReviewMessage> {
    switch await send(url: url, method: "POST", body: body) {
    case .failure(let transport):
      return .failure(ReviewMessage(text: transport.message))
    case .success(let payload):
      if (200...299).contains(payload.code) { return .success(()) }
      return .failure(ReviewMessage(text: ReviewCopy.explain(code: payload.code, json: payload.json)))
    }
  }

  private static func productURL(_ id: String) -> URL? {
    guard var parts = URLComponents(url: LaniAPI.base, resolvingAgainstBaseURL: false) else { return nil }
    var allowed = CharacterSet.urlPathAllowed
    allowed.remove(charactersIn: "/?#")
    let encoded = id.addingPercentEncoding(withAllowedCharacters: allowed) ?? id
    parts.percentEncodedPath = "/api/storefront/products/\(encoded)/reviews"
    return parts.url
  }

  private static func sellerURL(_ id: String) -> URL? {
    guard var parts = URLComponents(url: LaniAPI.base, resolvingAgainstBaseURL: false) else { return nil }
    parts.path = "/api/storefront/seller-reviews"
    parts.queryItems = [URLQueryItem(name: "sellerId", value: id)]
    return parts.url
  }

  private static func sellerPostURL() -> URL? {
    guard var parts = URLComponents(url: LaniAPI.base, resolvingAgainstBaseURL: false) else { return nil }
    parts.path = "/api/storefront/seller-reviews"
    return parts.url
  }

  private static func send(url: URL, method: String, body: [String: Any]?) async -> Result<ReviewPayload, ReviewTransport> {
    var request = URLRequest(url: url)
    request.httpMethod = method
    request.timeoutInterval = 20
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    if let token = LaniSession.token, !token.isEmpty {
      request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    }
    if let body {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      guard let data = try? JSONSerialization.data(withJSONObject: body) else {
        return .failure(.offline)
      }
      request.httpBody = data
    }
    do {
      let (data, response) = try await URLSession.shared.data(for: request)
      let code = (response as? HTTPURLResponse)?.statusCode ?? 0
      if code == 0 { return .failure(.offline) }
      let json: [String: Any]
      if data.isEmpty {
        json = [:]
      } else if let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
        json = object
      } else {
        json = [:]
      }
      return .success(ReviewPayload(code: code, json: json))
    } catch let error as URLError where error.code == .timedOut {
      return .failure(.timeout)
    } catch {
      return .failure(.offline)
    }
  }

  private static func parse(_ json: [String: Any], fallbackCountToItems: Bool, keepSeller: Bool) -> ReviewPage {
    let items = parseItems(json["items"])
    return ReviewPage(
      sellerName: keepSeller ? ReviewJSON.text(json["sellerName"]) : "",
      ratingAvg: ReviewJSON.double(json["ratingAvg"]),
      reviewCount: ReviewJSON.count(json["reviewCount"], items: items, fallbackToItems: fallbackCountToItems),
      canReview: ReviewJSON.flag(json["canReview"]),
      myReviewId: {
        let value = ReviewJSON.text(json["myReviewId"])
        return value.isEmpty ? nil : value
      }(),
      items: items
    )
  }

  private static func parseItems(_ value: Any?) -> [BuyerReview] {
    guard let rows = value as? [Any] else { return [] }
    var out: [BuyerReview] = []
    for row in rows {
      guard let object = row as? [String: Any] else { continue }
      let id = ReviewJSON.text(object["id"])
      if id.isEmpty { continue }
      out.append(
        BuyerReview(
          id: id,
          rating: ReviewJSON.int(object["rating"]),
          comment: ReviewJSON.text(object["comment"]),
          buyerName: ReviewJSON.text(object["buyerName"]),
          createdAt: ReviewJSON.text(object["createdAt"]),
          mine: ReviewJSON.flag(object["mine"])
        )
      )
    }
    return out
  }
}

private struct ReviewPayload {
  let code: Int
  let json: [String: Any]
}

private enum ReviewTransport: Error {
  case timeout
  case offline

  var message: String {
    switch self {
    case .timeout: return ReviewCopy.line("err_timeout")
    case .offline: return ReviewCopy.line("err_network")
    }
  }
}

private enum ReviewJSON {
  static func text(_ value: Any?) -> String {
    if value == nil || value is NSNull { return "" }
    if let string = value as? String {
      let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
      return trimmed == "null" ? "" : trimmed
    }
    if let number = value as? NSNumber { return number.stringValue }
    return ""
  }

  static func int(_ value: Any?) -> Int {
    if let number = value as? NSNumber { return number.intValue }
    if let string = value as? String, let number = Int(string) { return number }
    return 0
  }

  static func double(_ value: Any?) -> Double? {
    if value == nil || value is NSNull { return nil }
    if let number = value as? NSNumber { return number.doubleValue }
    if let string = value as? String { return Double(string) }
    return nil
  }

  static func flag(_ value: Any?) -> Bool {
    if value == nil || value is NSNull { return false }
    if let bool = value as? Bool { return bool }
    if let number = value as? NSNumber { return number.boolValue }
    return false
  }

  static func count(_ value: Any?, items: [BuyerReview], fallbackToItems: Bool) -> Int {
    if value == nil || value is NSNull {
      return fallbackToItems ? items.count : 0
    }
    if let number = value as? NSNumber { return number.intValue }
    if let string = value as? String, let number = Int(string) { return number }
    return fallbackToItems ? items.count : 0
  }
}

private enum ReviewCopy {
    private static let tables: [String: [String: String]] = [
    "ckb": [
      "auth_review": "بچۆ ژوورەوە بۆ نووسینی ھەڵسەنگاندن",
      "err_review_comment": "تکایە ھەڵسەنگاندنێکی کورت بنووسە",
      "err_review_not_purchased": "تەنھا ئەو کڕیارانەی ئەم بەرھەمەیان کڕیوە دەتوانن ھەڵسەنگاندن بنووسن",
      "err_review_rating": "ئاستی ھەڵسەنگاندن دەبێت لە 1 بۆ 5 بێت",
      "err_generic": "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.",
      "err_product_not_found": "بەرھەم نەدۆزرایەوە.",
      "err_unauthorized": "تکایە دووبارە بچۆ ژوورەوە.",
      "err_network": "کێشەی ھێڵی ئینتەرنێت ھەیە. تکایە دووبارە ھەوڵبدەرەوە.",
      "err_timeout": "وەڵامەکە زۆر دواکەوت. دووبارە ھەوڵبدەرەوە.",
      "rate_seller": "ھەڵسەنگاندنی فرۆشیار",
      "review_comment": "ھەڵسەنگاندنەکەت",
      "review_comment_hint": "بۆچوونەکەت بنووسە (ئارەزوومەندانە)",
      "review_need_purchase": "دوای کڕین و وەرگرتنی بەرھەمەکە دەتوانیت ھەڵسەنگاندن بنووسیت.",
      "review_saved": "ھەڵسەنگاندن پاشەکەوت کرا",
      "review_rate_hint": "ئەستێرەیەک لێبدە بۆ ھەڵسەنگاندن",
      "reviews_title": "ھەڵسەنگاندنەکان",
      "reviews_empty": "ھێشتا ھیچ ھەڵسەنگاندنێک نییە. دوای وەرگرتنی داواکارییەکەت یەکەم کەس بە ھەڵسەنگاندن بنووسیت.",
      "reviews_count": "{count} ھەڵسەنگاندن",
      "seller_reviews_empty": "ھێشتا ھیچ ھەڵسەنگاندنێک بۆ ئەم فرۆشیارە نییە.",
      "seller_reviews_title": "ھەڵسەنگاندنەکانی فرۆشیار",
      "submit_review": "ناردن",
      "write_review": "نووسینی ھەڵسەنگاندن",
      "profile_cancel": "پاشگەزبوونەوە",
      "retry": "دووبارە ھەوڵبدەرەوە",
      "sign_in": "چوونەژوورەوە",
    ],
    "bad": [
      "auth_review": "بچە ژوورێ بو نووسینی ھەڵسەنگاندن",
      "err_review_comment": "ھیڤی دکەم ھەڵسەنگاندنێکی کورت بنووسە",
      "err_review_not_purchased": "تەنھا ئەو کڕیارانەی ئەڤ بەرھەمەیان کڕیوە دشێن ھەڵسەنگاندن بنووسن",
      "err_review_rating": "ئاستی ھەڵسەنگاندن دبێ ژ 1 بو 5 بێت",
      "err_generic": "ھەڵەیەک ڕوویدا. ژنوو ھەول بدەڤە.",
      "err_product_not_found": "بەرھەم نەدۆزرایەوە.",
      "err_unauthorized": "ھیڤی دکەم ژنوو بچە ژوورێ.",
      "err_network": "کێشەی ھێڵی ئینتەرنێت ھەیە. ھیڤی دکەم ژنوو ھەول بدەڤە.",
      "err_timeout": "سێرڤەر گەلەک درەنگ کەت. ھیڤی دکەم ژنوو ھەول بدەڤە.",
      "rate_seller": "ھەڵسەنگاندنی فرۆشیار",
      "review_comment": "ھەڵسەنگاندنا تە",
      "review_comment_hint": "ئەزموونا تە بنووسە (ئارەزوومەند)",
      "review_need_purchase": "دوای کڕین و وەرگرتنی بەرھەمێ دشێی ھەڵسەنگاندن بنووسیت.",
      "review_saved": "ھەڵسەنگاندن پاشەکەوت کر",
      "review_rate_hint": "ئەستێرەیەک لێبدە بو ھەڵسەنگاندن",
      "reviews_title": "ھەڵسەنگاندنێن",
      "reviews_empty": "ھێشتا ھیچ ھەڵسەنگاندنێک نییە. دوای وەرگرتنی داخوازیا تە یا من کەس بە ھەڵسەنگاندن بنووسیت.",
      "reviews_count": "{count} ھەڵسەنگاندن",
      "seller_reviews_empty": "ھێشتا ھیچ ھەڵسەنگاندنێک بو ئەڤ فرۆشیارە نییە.",
      "seller_reviews_title": "ھەڵسەنگاندنێن فرۆشیار",
      "submit_review": "ھنارتن",
      "write_review": "نووسینی ھەڵسەنگاندن",
      "profile_cancel": "پاشڤەچوون",
      "retry": "ژنوو ھەول بدەڤە",
      "sign_in": "چوونە ژوورێ",
    ],
    "ar": [
      "auth_review": "سجل الدخول لكتابة تقييم للمنتج",
      "err_review_comment": "يرجى كتابة مراجعة قصيرة",
      "err_review_not_purchased": "يمكن فقط للمشترين الذين استلموا هذا المنتج كتابة تقييم",
      "err_review_rating": "يجب أن يكون التقييم من 1 إلى 5 نجوم",
      "err_generic": "حدث خطأ غير متوقع. يرجى المحاولة مجدداً.",
      "err_product_not_found": "المنتج غير موجود.",
      "err_unauthorized": "انتهت الجلسة. يرجى تسجيل الدخول مرة أخرى.",
      "err_network": "مشكلة في الاتصال بالشبكة. يرجى المحاولة مجدداً.",
      "err_timeout": "استغرق الخادم وقتاً طويلاً. يرجى المحاولة مجدداً.",
      "rate_seller": "تقييم البائع",
      "review_comment": "تقييمك",
      "review_comment_hint": "شارك تجربتك (اختياري)",
      "review_need_purchase": "يمكنك كتابة تقييم بعد شراء هذا المنتج واستلامه.",
      "review_saved": "تم حفظ التقييم",
      "review_rate_hint": "اضغط على نجمة للتقييم",
      "reviews_title": "التقييمات",
      "reviews_empty": "لا توجد تقييمات بعد. كن أول من يقيّم بعد استلام طلبك.",
      "reviews_count": "{count} تقييم",
      "seller_reviews_empty": "لا توجد تقييمات لهذا البائع بعد.",
      "seller_reviews_title": "تقييمات البائع",
      "submit_review": "إرسال",
      "write_review": "اكتب تقييماً",
      "profile_cancel": "إلغاء",
      "retry": "إعادة المحاولة",
      "sign_in": "تسجيل الدخول",
    ],
    "en": [
      "auth_review": "Sign in to write a product review",
      "err_review_comment": "Please write a short review",
      "err_review_not_purchased": "Only customers who ordered this product can review it",
      "err_review_rating": "Rating must be 1–5",
      "err_generic": "Something went wrong. Try again.",
      "err_product_not_found": "Product not found.",
      "err_unauthorized": "Please sign in again.",
      "err_network": "Network problem. Please try again.",
      "err_timeout": "The server took too long. Please try again.",
      "rate_seller": "Rate seller",
      "review_comment": "Your review",
      "review_comment_hint": "Share your experience (optional)",
      "review_need_purchase": "You can write a review after you buy and receive this product.",
      "review_saved": "Review saved",
      "review_rate_hint": "Tap a star to rate",
      "reviews_title": "Reviews",
      "reviews_empty": "No reviews yet. Be the first after you receive an order.",
      "reviews_count": "{count} reviews",
      "seller_reviews_empty": "No seller reviews yet.",
      "seller_reviews_title": "Seller reviews",
      "submit_review": "Submit",
      "write_review": "Write a review",
      "profile_cancel": "Cancel",
      "retry": "Retry",
      "sign_in": "Sign in",
    ],
    "hac": [
      "auth_review": "بچۆ ژوورەوە بۆ نووسینی ھەڵسەنگاندن",
      "err_review_comment": "تکایە ھەڵسەنگاندنێکی کورت بنووسە",
      "err_review_not_purchased": "تەنھا ئەو کڕیارانەی ئەم بەرھەمەیان کڕیوە دەتوانن ھەڵسەنگاندن بنووسن",
      "err_review_rating": "ئاستی ھەڵسەنگاندن دەبێت لە 1 بۆ 5 بێت",
      "err_generic": "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.",
      "err_product_not_found": "بەرھەم نەدۆزرایەوە.",
      "err_unauthorized": "تکایە دووبارە بچۆ ژوورەوە.",
      "err_network": "کێشەی ھێڵی ئینتەرنێت ھەیە. تکایە دووبارە ھەوڵبدەرەوە.",
      "err_timeout": "سێرڤەر زۆر دواکەوت. تکایە دووبارە ھەوڵبدەرەوە.",
      "rate_seller": "ھەڵسەنگاندنی فرۆشیار",
      "review_comment": "ھەڵسەنگاندنەکەت",
      "review_comment_hint": "ئەزموونەکەت بنووسە (ئارەزوومەندانە)",
      "review_need_purchase": "دوای کڕین و وەرگرتنی بەرھەمەکە دەتوانیت ھەڵسەنگاندن بنووسیت.",
      "review_saved": "ھەڵسەنگاندن پاشەکەوت کرا",
      "review_rate_hint": "ئەستێرەیەک لێبدە بۆ ھەڵسەنگاندن",
      "reviews_title": "ھەڵسەنگاندنەکان",
      "reviews_empty": "ھێشتا ھیچ ھەڵسەنگاندنێک نییە. دوای وەرگرتنی داواکارییەکەت یەکەم کەس بە ھەڵسەنگاندن بنووسیت.",
      "reviews_count": "{count} ھەڵسەنگاندن",
      "seller_reviews_empty": "ھێشتا ھیچ ھەڵسەنگاندنێک بۆ ئەم فرۆشیارە نییە.",
      "seller_reviews_title": "ھەڵسەنگاندنەکانی فرۆشیار",
      "submit_review": "ناردن",
      "write_review": "نووسینی ھەڵسەنگاندن",
      "profile_cancel": "پاشگەزبوونەوە",
      "retry": "دووبارە ھەوڵبدەرەوە",
      "sign_in": "چوونەژوورەوە",
    ],
  ]

  static func line(_ key: String) -> String {
    let lang = code
    return tables[lang]?[key] ?? tables["ckb"]?[key] ?? tables["en"]?[key] ?? key
  }

  static func count(_ n: Int) -> String {
    line("reviews_count").replacingOccurrences(of: "{count}", with: String(n))
  }

  static func average(_ value: Double?) -> String {
    guard let value else { return "—" }
    let formatter = NumberFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.minimumFractionDigits = 1
    formatter.maximumFractionDigits = 1
    formatter.numberStyle = .decimal
    return formatter.string(from: NSNumber(value: value)) ?? "0.0"
  }

  static func explain(code: Int, json: [String: Any]) -> String {
    let key = ReviewJSON.text(json["errorKey"]).isEmpty ? ReviewJSON.text(json["error_key"]) : ReviewJSON.text(json["errorKey"])
    if !key.isEmpty, let known = tables[self.code]?[key] ?? tables["ckb"]?[key] {
      return known
    }
    let server = ReviewJSON.text(json["error"])
    if server.unicodeScalars.contains(where: { $0.value > 127 }) { return server }
    if code == 401 || code == 403 { return line("err_unauthorized") }
    if [502, 503, 504, 520, 522, 523, 530].contains(code) { return line("err_network") }
    return line("err_generic")
  }

  private static var code: String {
    let stored = (UserDefaults.standard.string(forKey: "flutter.sysLang") ?? "").lowercased()
    switch stored {
    case "en", "kmr": return "en"
    case "ar": return "ar"
    case "bad": return "bad"
    case "hac": return "hac"
    case "ckb", "ku", "": return "ckb"
    default:
      let pref = Locale.preferredLanguages.first?.lowercased() ?? ""
      if pref.hasPrefix("en") { return "en" }
      if pref.hasPrefix("ar") { return "ar" }
      return "ckb"
    }
  }
}
