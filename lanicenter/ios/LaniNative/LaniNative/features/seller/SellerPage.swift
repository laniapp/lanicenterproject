import Foundation
import SwiftUI
import UIKit

/// Buyer seller store. Port of `supplier_screen.dart` plus `seller_reviews_section.dart`.
/// There is no seller README in this tree. Product rows come only from the supplier payload.
///
/// GET    /api/storefront/suppliers/{id}
/// POST   /api/storefront/suppliers/{id}/save
/// DELETE /api/storefront/suppliers/{id}/save
/// POST   /api/storefront/inquiries                 {"sellerId","message"}
/// GET    /api/storefront/seller-reviews?sellerId=
/// POST   /api/storefront/seller-reviews            {"sellerId","rating","comment"}
/// GET    /api/storefront/products/{id}
/// GET    /api/storefront/cart
/// PUT    /api/storefront/cart                      {"productId","quantity","variantId"?}
enum SellerEndpoints {
  static let webHost = "https://lanicenter.com"

  static func supplier(_ id: String) -> String { "api/storefront/suppliers/\(encode(id))" }
  static func save(_ id: String) -> String { "api/storefront/suppliers/\(encode(id))/save" }
  static func product(_ id: String) -> String { "api/storefront/products/\(encode(id))" }
  static let reviews = "api/storefront/seller-reviews"
  static let inquiries = "api/storefront/inquiries"
  static let cart = "api/storefront/cart"

  static func shareText(name: String, id: String) -> String {
    var parts = URLComponents()
    parts.queryItems = [URLQueryItem(name: "id", value: id)]
    let query = parts.percentEncodedQuery ?? "id="
    let title = name.isEmpty ? SellerCopy.of("supplier_title") : name
    return "\(title)\n\(webHost)/supplier?\(query)"
  }

  private static func encode(_ id: String) -> String {
    var allowed = CharacterSet.urlPathAllowed
    allowed.remove(charactersIn: "/")
    return id.addingPercentEncoding(withAllowedCharacters: allowed) ?? id
  }
}

enum SellerCopy {
  static func of(_ key: String) -> String {
    lines[key] ?? lines["err_generic"] ?? key
  }

  static func count(_ key: String, _ n: Int) -> String {
    of(key).replacingOccurrences(of: "{count}", with: String(n))
  }

  static func named(_ key: String, _ name: String) -> String {
    of(key).replacingOccurrences(of: "{name}", with: name)
  }

  private static let lines = [
    "add_to_cart": "بیخە سەبەتەی کڕین",
    "added_to_cart": "{name} خرایە سەبەتەی کڕین",
    "auth_follow": "بچۆ ژوورەوە بۆ شوێنکەوتنی فرۆشیاران",
    "auth_review": "بچۆ ژوورەوە بۆ نووسینی ھەڵسەنگاندن",
    "auth_sheet_default": "بچۆ ژوورەوە بۆ بەردەوامبوون",
    "err_generic": "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.",
    "err_inquiry_restricted": "تکایە ژمارەی مۆبایل، ناونیشان، یان ناوی ھەژماری تر مەنوسە. تەنھا لەسەر بەرھەمەکە بپرسە.",
    "err_insufficient_stock": "بڕی پێویست لەم بەرھەمە لە کۆگا بەردەست نییە.",
    "err_network": "کێشەی ھێڵی ئینتەرنێت ھەیە. تکایە دووبارە ھەوڵبدەرەوە.",
    "err_out_of_stock": "ھەندێک لە بەرھەمەکان لە کۆگا نەماون.",
    "err_product_not_found": "بەرھەم نەدۆزرایەوە.",
    "err_review_not_purchased": "تەنھا ئەو کڕیارانەی ئەم بەرھەمەیان کڕیوە دەتوانن ھەڵسەنگاندن بنووسن",
    "err_review_rating": "ئاستی ھەڵسەنگاندن دەبێت لە 1 بۆ 5 بێت",
    "err_timeout": "وەڵامەکە زۆر دواکەوت. دووبارە ھەوڵبدەرەوە.",
    "err_unauthorized": "تکایە دووبارە بچۆ ژوورەوە.",
    "follow": "شوێن بکەوە",
    "followers_count": "{count} شوێنکەوتوو",
    "following": "شوێنکەوتوو",
    "inquiry_anonymous_hint": "ناو و ژمارەی مۆبایلت بە پارێزراوی دەمێنێتەوە. فرۆشیار تەنھا پرسیارەکەت دەبینێت.",
    "inquiry_message_hint": "پێویستت بە چییە؟ (بڕ، ڕەنگ، قەبارە…)",
    "inquiry_sent": "نێردرا. فرۆشیار دەتوانێت لە ڕێگەی Lani وەڵام بداتەوە بەبێ ئەوەی ناسنامەت بزانێت.",
    "profile_cancel": "پاشگەزبوونەوە",
    "rate_seller": "ھەڵسەنگاندنی فرۆشیار",
    "retry": "دووبارە ھەوڵبدەرەوە",
    "review_comment": "ھەڵسەنگاندنەکەت",
    "review_comment_hint": "بۆچوونەکەت بنووسە (ئارەزوومەندانە)",
    "review_rate_hint": "ئەستێرەیەک لێبدە بۆ ھەڵسەنگاندن",
    "review_saved": "ھەڵسەنگاندن پاشەکەوت کرا",
    "reviews_count": "{count} ھەڵسەنگاندن",
    "seller_reviews_empty": "ھێشتا ھیچ ھەڵسەنگاندنێک بۆ ئەم فرۆشیارە نییە.",
    "seller_reviews_title": "ھەڵسەنگاندنەکانی فرۆشیار",
    "send": "ناردن",
    "send_inquiry": "پرسیارکردن لە فرۆشیار",
    "share": "ھاوبەشکردن",
    "shop_now": "ئێستا کڕین بکە",
    "submit_review": "ناردن",
    "supplier_products": "بەرھەمەکان",
    "supplier_products_empty": "ھێشتا ھیچ بەرھەمێک لەم فرۆشیارە نییە.",
    "supplier_title": "فرۆشیار",
    "supplier_top_rated": "بەرزترین ھەڵسەنگاندن",
    "supplier_verified": "پشتڕاستکراو",
    "variations_multi_hint": "بۆ ھەر مۆدێلێک بڕێک دابنێ، پاشان ھەمووی بخە سەبەتەی کڕین.",
    "variations_sheet_title": "مۆدێل و بڕ دیاری بکە",
  ]
}

struct SellerMini: Identifiable, Equatable {
  let id: String
  let title: String
  let price: Double
  let listPrice: Double?
  let imageURL: URL?
}

struct SellerSku: Identifiable, Equatable {
  let id: String
  let title: String
  let price: Double
  let cap: Int?
  let available: Bool
}

struct SellerFull: Identifiable, Equatable {
  let id: String
  let title: String
  let variantId: String?
  let available: Bool
  let inStock: Bool
  let skus: [SellerSku]

  var canBuyOne: Bool {
    if !available || !inStock { return false }
    guard let sku = skus.first, skus.count <= 1 else { return true }
    if !sku.available { return false }
    if let cap = sku.cap, cap <= 0 { return false }
    return true
  }
}

struct SellerStore: Equatable {
  var name: String
  var city: String
  var verified: Bool
  var topRated: Bool
  var following: Bool
  var ratingAvg: Double?
  var reviewCount: Int
  var followerCount: Int
  var logoURL: URL?
  var coverURL: URL?
  var bio: String
  var products: [SellerMini]

  var displayName: String {
    name.isEmpty ? SellerCopy.of("supplier_title") : name
  }

  var ratingText: String {
    guard let ratingAvg else { return "—" }
    return String(format: "%.1f", locale: Locale(identifier: "en_US"), ratingAvg)
  }
}

private enum SellerPhase {
  case loading
  case ready
  case failed
}

struct SellerPage: View {
  let sellerId: String
  var onProduct: (String) -> Void = { _ in }
  var onShop: () -> Void = {}
  var onNeedSignIn: () -> Void = {}

  @State private var phase: SellerPhase = .loading
  @State private var store: SellerStore?
  @State private var note = ""
  @State private var followBusy = false
  @State private var cartBusyId: String?
  @State private var inquiryOpen = false
  @State private var inquiryDraft = ""
  @State private var inquiryError: String?
  @State private var inquiryBusy = false
  @State private var sheetProduct: SellerFull?

  private let danger = Color(red: 220 / 255, green: 38 / 255, blue: 38 / 255)
  private let star = Color(red: 245 / 255, green: 165 / 255, blue: 36 / 255)

  var body: some View {
    Group {
      switch phase {
      case .loading:
        SellerSkeleton()
      case .failed:
        LaniRetry(message: note.isEmpty ? SellerCopy.of("err_generic") : note) {
          await reload(initial: true)
        }
      case .ready:
        if let store {
          ready(store)
        } else {
          LaniRetry(message: SellerCopy.of("err_generic")) { await reload(initial: true) }
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(LaniChrome.canvas)
    .navigationTitle(store?.displayName ?? SellerCopy.of("supplier_title"))
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      if phase == .ready, let store {
        ToolbarItem(placement: .topBarTrailing) {
          ShareLink(item: SellerEndpoints.shareText(name: store.name, id: sellerId)) {
            Image(systemName: "square.and.arrow.up")
          }
          .accessibilityLabel(SellerCopy.of("share"))
        }
      }
    }
    .sheet(isPresented: $inquiryOpen) { inquirySheet }
    .sheet(item: $sheetProduct) { full in
      variantSheet(full)
    }
    .task(id: sellerId) { await reload(initial: true) }
  }

  private func ready(_ store: SellerStore) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        if let cover = store.coverURL {
          LaniRemoteImage(url: cover, letter: store.displayName)
            .frame(maxWidth: .infinity)
            .frame(height: 160)
            .clipped()
        }
        VStack(alignment: .leading, spacing: 12) {
          HStack(alignment: .top, spacing: 12) {
            logo(store)
            VStack(alignment: .leading, spacing: 6) {
              Text(store.displayName)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Color.primary)
              if !store.city.isEmpty {
                Text(store.city)
                  .font(.system(size: 13))
                  .foregroundStyle(.secondary)
              }
              chipRow(store)
            }
            Spacer(minLength: 0)
          }
          HStack(spacing: 8) {
            followButton(store)
            inquiryButton
          }
          .disabled(followBusy)
          if store.followerCount > 0 {
            Text(SellerCopy.count("followers_count", store.followerCount))
              .font(.system(size: 12).monospacedDigit())
              .foregroundStyle(.secondary)
          }
          if !store.bio.isEmpty {
            Text(store.bio)
              .font(.system(size: 16))
              .foregroundStyle(Color.primary)
              .lineSpacing(4)
          }
          if !note.isEmpty {
            Text(note)
              .font(.system(size: 14))
              .foregroundStyle(Color.primary)
          }
          SellerReviewsSection(sellerId: sellerId)
          Text(SellerCopy.of("supplier_products"))
            .font(.system(size: 16, weight: .bold))
          if store.products.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
              Text(SellerCopy.of("supplier_products_empty"))
                .foregroundStyle(.secondary)
              Button(action: onShop) {
                Text(SellerCopy.of("shop_now"))
                  .font(.system(size: 16, weight: .semibold))
                  .foregroundStyle(.white)
                  .padding(.horizontal, 18)
                  .padding(.vertical, 12)
                  .background(LaniChrome.ocean, in: Capsule())
              }
              .buttonStyle(LaniSpringButtonStyle())
            }
            .padding(.bottom, 12)
          } else {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
              ForEach(store.products) { product in
                productCard(product)
              }
            }
          }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 28)
      }
    }
  }

  private func logo(_ store: SellerStore) -> some View {
    RoundedRectangle(cornerRadius: 14, style: .continuous)
      .fill(LaniChrome.ocean.opacity(0.12))
      .frame(width: 72, height: 72)
      .overlay {
        if store.logoURL != nil {
          LaniRemoteImage(url: store.logoURL, letter: store.displayName)
        } else {
          Image(systemName: "storefront")
            .font(.system(size: 28, weight: .semibold))
            .foregroundStyle(LaniChrome.ocean)
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
  }

  private func chipRow(_ store: SellerStore) -> some View {
    HStack(spacing: 6) {
      if store.verified { chip(SellerCopy.of("supplier_verified")) }
      if store.topRated { chip(SellerCopy.of("supplier_top_rated")) }
      HStack(spacing: 4) {
        Image(systemName: "star.fill")
          .font(.system(size: 14))
          .foregroundStyle(star)
        Text(store.ratingText)
          .font(.system(size: 14, weight: .bold).monospacedDigit())
        Text(SellerCopy.count("reviews_count", store.reviewCount))
          .font(.system(size: 12).monospacedDigit())
          .foregroundStyle(.secondary)
      }
    }
  }

  private func chip(_ label: String) -> some View {
    Text(label)
      .font(.system(size: 11, weight: .bold))
      .foregroundStyle(LaniChrome.ocean)
      .padding(.horizontal, 8)
      .padding(.vertical, 3)
      .background(Color.white, in: Capsule())
      .shadow(color: .black.opacity(0.06), radius: 6, y: 1)
  }

  private func followButton(_ store: SellerStore) -> some View {
    Button {
      Task { await toggleFollow() }
    } label: {
      Text(followBusy ? "…" : SellerCopy.of(store.following ? "following" : "follow"))
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(LaniChrome.ocean)
        .lineLimit(2)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color.white, in: Capsule())
        .shadow(color: .black.opacity(0.06), radius: 8, y: 2)
        .opacity(followBusy ? 0.45 : 1)
    }
    .buttonStyle(LaniSpringButtonStyle())
  }

  private var inquiryButton: some View {
    Button {
      inquiryDraft = ""
      inquiryError = nil
      inquiryOpen = true
    } label: {
      Text(SellerCopy.of("send_inquiry"))
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(.white)
        .lineLimit(2)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(LaniChrome.ocean.opacity(followBusy ? 0.45 : 1), in: Capsule())
    }
    .buttonStyle(LaniSpringButtonStyle())
  }

  private func productCard(_ product: SellerMini) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Button {
        onProduct(product.id)
      } label: {
        VStack(alignment: .leading, spacing: 8) {
          LaniRemoteImage(url: product.imageURL, letter: product.title.isEmpty ? product.id : product.title)
            .frame(maxWidth: .infinity)
            .frame(height: 120)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
          Text(product.title.isEmpty ? product.id : product.title)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Color.primary)
            .lineLimit(2)
            .multilineTextAlignment(.leading)
          Text(LaniJSON.iqd(product.price))
            .font(.system(size: 14, weight: .bold).monospacedDigit())
            .foregroundStyle(LaniChrome.ocean)
          if let list = product.listPrice {
            Text(LaniJSON.iqd(list))
              .font(.system(size: 12, weight: .semibold).monospacedDigit())
              .strikethrough()
              .foregroundStyle(.secondary)
          }
        }
      }
      .buttonStyle(LaniSpringButtonStyle())
      Button {
        Task { await addMini(product) }
      } label: {
        Text(cartBusyId == product.id ? "…" : SellerCopy.of("add_to_cart"))
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(.white)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 8)
          .background(LaniChrome.ocean.opacity(cartBusyId == nil ? 1 : 0.45), in: Capsule())
      }
      .buttonStyle(LaniSpringButtonStyle())
      .disabled(cartBusyId != nil)
    }
    .padding(10)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    .shadow(color: .black.opacity(0.06), radius: 8, y: 2)
  }

  private var inquirySheet: some View {
    NavigationStack {
      VStack(alignment: .leading, spacing: 12) {
        Text(SellerCopy.of("inquiry_anonymous_hint"))
          .foregroundStyle(.secondary)
        TextField(SellerCopy.of("inquiry_message_hint"), text: $inquiryDraft, axis: .vertical)
          .lineLimit(3 ... 6)
          .padding(12)
          .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
          .shadow(color: .black.opacity(0.06), radius: 8, y: 2)
        if let inquiryError {
          Text(inquiryError).foregroundStyle(danger)
        }
        Button {
          Task { await sendInquiry() }
        } label: {
          Text(inquiryBusy ? "…" : SellerCopy.of("send"))
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(LaniChrome.ocean.opacity(inquiryBusy ? 0.45 : 1), in: Capsule())
        }
        .buttonStyle(LaniSpringButtonStyle())
        .disabled(inquiryBusy)
        Spacer(minLength: 0)
      }
      .padding(16)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
      .background(LaniChrome.canvas)
      .navigationTitle(SellerCopy.of("send_inquiry"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(SellerCopy.of("profile_cancel")) { inquiryOpen = false }
        }
      }
    }
    .presentationDetents([.medium, .large])
  }

  private func variantSheet(_ full: SellerFull) -> some View {
    SellerVariantSheet(full: full, busy: cartBusyId != nil) {
      sheetProduct = nil
    } onAdd: { picks in
      Task { await addPicks(full, picks) }
    }
  }

  private func reload(initial: Bool) async {
    let id = sellerId.trimmingCharacters(in: .whitespacesAndNewlines)
    if initial {
      phase = .loading
      note = ""
    }
    if id.isEmpty {
      note = SellerCopy.of("err_generic")
      phase = .failed
      return
    }
    do {
      let next = try await SellerAPI.supplier(id)
      store = next
      phase = .ready
    } catch let error as SellerAPI.CallError {
      if initial {
        note = error.message
        phase = .failed
      } else {
        note = error.message
      }
      return
    } catch {
      if initial { phase = .failed }
      note = SellerCopy.of("err_generic")
    }
  }

  private func toggleFollow() async {
    guard !followBusy, var current = store else { return }
    if !LaniSession.signedIn {
      onNeedSignIn()
      note = SellerCopy.of("auth_follow")
      return
    }
    followBusy = true
    defer { followBusy = false }
    let was = current.following
    do {
      try await SellerAPI.setFollowing(sellerId, follow: !was)
      UIImpactFeedbackGenerator(style: .light).impactOccurred()
      current.following = !was
      store = current
      note = ""
      await reload(initial: false)
    } catch let error as SellerAPI.CallError {
      if error.unauthorized {
        onNeedSignIn()
        note = SellerCopy.of("auth_follow")
      } else {
        note = error.message
      }
    } catch {
      note = SellerCopy.of("err_generic")
    }
  }

  private func sendInquiry() async {
    if inquiryBusy { return }
    let message = inquiryDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    if message.isEmpty { return }
    if SellerInquiry.restricted(message) || message.utf16.count < 3 || message.utf16.count > 2000 {
      inquiryError = SellerInquiry.restricted(message) ? SellerCopy.of("err_inquiry_restricted") : SellerCopy.of("err_generic")
      return
    }
    inquiryBusy = true
    inquiryError = nil
    defer { inquiryBusy = false }
    do {
      try await SellerAPI.inquire(sellerId: sellerId, message: message)
      UIImpactFeedbackGenerator(style: .light).impactOccurred()
      inquiryOpen = false
      inquiryDraft = ""
      note = SellerCopy.of("inquiry_sent")
    } catch let error as SellerAPI.CallError {
      inquiryError = error.message
    } catch {
      inquiryError = SellerCopy.of("err_generic")
    }
  }

  private func addMini(_ product: SellerMini) async {
    if cartBusyId != nil { return }
    if !LaniSession.signedIn {
      onNeedSignIn()
      note = SellerCopy.of("auth_sheet_default")
      return
    }
    cartBusyId = product.id
    defer { cartBusyId = nil }
    do {
      let full = try await SellerAPI.product(product.id)
      if full.skus.count > 1 {
        cartBusyId = nil
        sheetProduct = full
        return
      }
      if !full.canBuyOne {
        note = SellerCopy.of("err_out_of_stock")
        return
      }
      let variant = full.skus.first?.id ?? full.variantId
      try await SellerAPI.add(productId: full.id, variantId: variant, add: 1)
      UIImpactFeedbackGenerator(style: .light).impactOccurred()
      let title = full.title.isEmpty ? (product.title.isEmpty ? product.id : product.title) : full.title
      note = SellerCopy.named("added_to_cart", title)
    } catch let error as SellerAPI.CallError {
      if error.unauthorized {
        onNeedSignIn()
        note = SellerCopy.of("auth_sheet_default")
      } else {
        note = error.message
      }
    } catch {
      note = SellerCopy.of("err_generic")
    }
  }

  private func addPicks(_ full: SellerFull, _ picks: [String: Int]) async {
    let chosen = picks.filter { $0.value > 0 }
    if chosen.isEmpty || cartBusyId != nil { return }
    if !LaniSession.signedIn {
      onNeedSignIn()
      note = SellerCopy.of("auth_sheet_default")
      return
    }
    cartBusyId = full.id
    defer { cartBusyId = nil }
    do {
      for (variantId, qty) in chosen.sorted(by: { $0.key < $1.key }) {
        try await SellerAPI.add(productId: full.id, variantId: variantId, add: qty)
      }
      UIImpactFeedbackGenerator(style: .light).impactOccurred()
      sheetProduct = nil
      note = SellerCopy.named("added_to_cart", full.title.isEmpty ? full.id : full.title)
    } catch let error as SellerAPI.CallError {
      if error.unauthorized {
        onNeedSignIn()
        note = SellerCopy.of("auth_sheet_default")
      } else {
        note = error.message
      }
    } catch {
      note = SellerCopy.of("err_generic")
    }
  }
}

private struct SellerSkeleton: View {
  var body: some View {
    VStack(spacing: 12) {
      block(140)
      block(56)
      block(200)
    }
    .padding(16)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
  }

  private func block(_ height: CGFloat) -> some View {
    RoundedRectangle(cornerRadius: 16, style: .continuous)
      .fill(Color.white)
      .frame(height: height)
      .frame(maxWidth: .infinity)
  }
}

private struct SellerVariantSheet: View {
  let full: SellerFull
  let busy: Bool
  let onClose: () -> Void
  let onAdd: ([String: Int]) -> Void
  @State private var qty: [String: Int] = [:]

  var body: some View {
    NavigationStack {
      VStack(alignment: .leading, spacing: 12) {
        Text(SellerCopy.of("variations_multi_hint"))
          .foregroundStyle(.secondary)
        ScrollView {
          VStack(spacing: 12) {
            ForEach(full.skus) { sku in
              HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                  Text(sku.title.isEmpty ? sku.id : sku.title)
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(2)
                  Text(LaniJSON.iqd(sku.price))
                    .font(.system(size: 14, weight: .bold).monospacedDigit())
                    .foregroundStyle(LaniChrome.ocean)
                }
                Spacer(minLength: 8)
                if !sku.available || (sku.cap ?? 1) <= 0 {
                  Text(SellerCopy.of("err_out_of_stock"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                } else {
                  stepper(sku)
                }
              }
              .padding(12)
              .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
              .shadow(color: .black.opacity(0.06), radius: 8, y: 2)
            }
          }
        }
        Button {
          onAdd(qty)
        } label: {
          Text(busy ? "…" : SellerCopy.of("add_to_cart"))
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(LaniChrome.ocean.opacity(total == 0 || busy ? 0.45 : 1), in: Capsule())
        }
        .buttonStyle(LaniSpringButtonStyle())
        .disabled(total == 0 || busy)
      }
      .padding(16)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
      .background(LaniChrome.canvas)
      .navigationTitle(SellerCopy.of("variations_sheet_title"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(SellerCopy.of("profile_cancel")) { onClose() }
        }
      }
      .onAppear {
        if qty.isEmpty {
          var seed: [String: Int] = [:]
          for sku in full.skus { seed[sku.id] = 0 }
          qty = seed
        }
      }
    }
    .presentationDetents([.medium, .large])
  }

  private var total: Int { qty.values.reduce(0, +) }

  private func stepper(_ sku: SellerSku) -> some View {
    let current = qty[sku.id] ?? 0
    let cap = sku.cap ?? 9999
    return HStack(spacing: 8) {
      Button {
        qty[sku.id] = max(0, current - 1)
      } label: {
        Image(systemName: "minus.circle")
      }
      .buttonStyle(LaniSpringButtonStyle())
      .disabled(current <= 0)
      Text("\(current)")
        .font(.system(size: 16, weight: .bold).monospacedDigit())
        .frame(minWidth: 24)
      Button {
        qty[sku.id] = min(cap, current + 1)
      } label: {
        Image(systemName: "plus.circle")
      }
      .buttonStyle(LaniSpringButtonStyle())
      .disabled(current >= cap)
    }
  }
}

private enum SellerAPI {
  struct CallError: Error {
    let message: String
    let unauthorized: Bool
  }

  static func supplier(_ id: String) async throws -> SellerStore {
    let body = try await send(method: "GET", path: SellerEndpoints.supplier(id), query: [], json: nil)
    return SellerJSON.store(body)
  }

  static func setFollowing(_ id: String, follow: Bool) async throws {
    _ = try await send(method: follow ? "POST" : "DELETE", path: SellerEndpoints.save(id), query: [], json: nil)
  }

  static func inquire(sellerId: String, message: String) async throws {
    _ = try await send(
      method: "POST",
      path: SellerEndpoints.inquiries,
      query: [],
      json: ["sellerId": sellerId, "message": message]
    )
  }

  static func product(_ id: String) async throws -> SellerFull {
    let body = try await send(method: "GET", path: SellerEndpoints.product(id), query: [], json: nil)
    guard let full = SellerJSON.full(body) else {
      throw CallError(message: SellerCopy.of("err_product_not_found"), unauthorized: false)
    }
    return full
  }

  static func add(productId: String, variantId: String?, add: Int) async throws {
    let cart = try await send(method: "GET", path: SellerEndpoints.cart, query: [], json: nil)
    let existing = SellerJSON.cartQty(cart, productId: productId, variantId: variantId ?? "")
    var payload: [String: Any] = ["productId": productId, "quantity": existing + max(add, 1)]
    if let variantId, !variantId.isEmpty { payload["variantId"] = variantId }
    _ = try await send(method: "PUT", path: SellerEndpoints.cart, query: [], json: payload)
  }

  private static func send(method: String, path: String, query: [URLQueryItem], json: [String: Any]?) async throws -> [String: Any] {
    guard var parts = URLComponents(url: LaniAPI.base, resolvingAgainstBaseURL: false) else {
      throw CallError(message: SellerCopy.of("err_network"), unauthorized: false)
    }
    parts.percentEncodedPath = "/" + path
    if !query.isEmpty { parts.queryItems = query }
    guard let url = parts.url else {
      throw CallError(message: SellerCopy.of("err_network"), unauthorized: false)
    }
    var request = URLRequest(url: url)
    request.httpMethod = method
    request.timeoutInterval = 20
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue("ckb", forHTTPHeaderField: "Accept-Language")
    if let token = LaniSession.token {
      request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    }
    if let json {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = try JSONSerialization.data(withJSONObject: json)
    }
    let data: Data
    let code: Int
    do {
      let (payload, response) = try await URLSession.shared.data(for: request)
      data = payload
      code = (response as? HTTPURLResponse)?.statusCode ?? 0
    } catch let error as URLError {
      if error.code == .timedOut {
        throw CallError(message: SellerCopy.of("err_timeout"), unauthorized: false)
      }
      throw CallError(message: SellerCopy.of("err_network"), unauthorized: false)
    } catch {
      throw CallError(message: SellerCopy.of("err_generic"), unauthorized: false)
    }
    let body = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    if !(200 ... 299).contains(code) {
      throw failure(code, body)
    }
    return body
  }

  private static func failure(_ status: Int, _ body: [String: Any]) -> CallError {
    let key = SellerJSON.text(body["errorKey"])
    if SellerCopy.of(key) != SellerCopy.of("err_generic") || key == "err_generic" {
      if !key.isEmpty, SellerJSON.known(key) {
        return CallError(message: SellerCopy.of(key), unauthorized: status == 401 || status == 403 || key == "err_unauthorized")
      }
    }
    if status == 401 || status == 403 {
      return CallError(message: SellerCopy.of("err_unauthorized"), unauthorized: true)
    }
    if [502, 503, 504, 520, 522, 523, 530].contains(status) {
      return CallError(message: SellerCopy.of("err_network"), unauthorized: false)
    }
    let server = SellerJSON.text(body["error"])
    if server.unicodeScalars.contains(where: { $0.value > 127 }) {
      return CallError(message: server, unauthorized: false)
    }
    return CallError(message: SellerCopy.of("err_generic"), unauthorized: false)
  }
}

private enum SellerJSON {
  static func known(_ key: String) -> Bool {
    [
      "err_generic", "err_network", "err_timeout", "err_unauthorized",
      "err_inquiry_restricted", "err_review_not_purchased", "err_review_rating",
      "err_out_of_stock", "err_insufficient_stock", "err_product_not_found",
    ].contains(key)
  }

  static func store(_ body: [String: Any]) -> SellerStore {
    let raw = body["supplier"] as? [String: Any] ?? [:]
    let name = clean(first(raw, ["nameCkb", "name", "nameEn", "nameAr"]))
    let products = (body["products"] as? [Any] ?? []).compactMap { row -> SellerMini? in
      guard let obj = row as? [String: Any] else { return nil }
      let id = text(obj["id"])
      if id.isEmpty { return nil }
      let price = double(obj["price"]) ?? 0
      let list = double(obj["listPrice"])
      return SellerMini(
        id: id,
        title: clean(first(obj, ["nameCkb", "nameEn", "name", "nameAr"])),
        price: price,
        listPrice: (list != nil && (list ?? 0) > price) ? list : nil,
        imageURL: media(obj["image"])
      )
    }
    var seen = Set<String>()
    let unique = products.filter { seen.insert($0.id).inserted }
    return SellerStore(
      name: name,
      city: text(raw["city"]),
      verified: flag(raw["verified"], default: false),
      topRated: flag(raw["topRated"], default: false),
      following: flag(raw["following"], default: false),
      ratingAvg: optionalDouble(raw["ratingAvg"]),
      reviewCount: int(raw["reviewCount"]),
      followerCount: int(raw["followerCount"]),
      logoURL: media(raw["logo"] ?? raw["image"]),
      coverURL: media(raw["cover"]),
      bio: first(raw, ["bioCkb", "bioEn"]),
      products: unique
    )
  }

  static func full(_ body: [String: Any]) -> SellerFull? {
    let product = body["product"] as? [String: Any] ?? body
    let id = text(product["id"])
    if id.isEmpty { return nil }
    let mode = text(product["fulfillmentMode"]).uppercased()
    let tracks = flag(product["trackInventory"], default: true) && mode != "DROPSHIP"
    let rows = product["variants"] as? [Any] ?? []
    var skus: [SellerSku] = []
    for row in rows {
      guard let obj = row as? [String: Any] else { continue }
      let skuId = text(obj["id"])
      if skuId.isEmpty { continue }
      let stock = optionalInt(obj["stock"])
      let reserved = optionalInt(obj["stockReserved"]) ?? 0
      let cap = tracks ? stock.map { max(0, $0 - reserved) } : nil
      let price = double(obj["retailPrice"]) ?? double(obj["price"]) ?? 0
      let titled = clean(first(obj, ["titleCkb", "titleEn", "titleAr"]))
      let color = text(obj["color"]).isEmpty ? attribute(obj, "Color", "color") : text(obj["color"])
      let size = text(obj["size"]).isEmpty ? attribute(obj, "Size", "size") : text(obj["size"])
      let bits = [color, size].filter { !$0.isEmpty }
      let title = titled.isEmpty ? (bits.isEmpty ? text(obj["sku"]) : bits.joined(separator: " · ")) : titled
      skus.append(
        SellerSku(
          id: skuId,
          title: title,
          price: price,
          cap: cap,
          available: flag(obj["isAvailable"], default: true)
        )
      )
    }
    let variant = text(product["variantId"])
    return SellerFull(
      id: id,
      title: clean(first(product, ["nameCkb", "nameEn", "name", "nameAr", "title"])),
      variantId: variant.isEmpty ? nil : variant,
      available: flag(product["isAvailable"], default: true),
      inStock: flag(product["inStock"], default: true),
      skus: skus
    )
  }

  static func cartQty(_ body: [String: Any], productId: String, variantId: String) -> Int {
    let rows = body["items"] as? [Any] ?? []
    for row in rows {
      guard let obj = row as? [String: Any] else { continue }
      let product = obj["product"] as? [String: Any] ?? [:]
      let pid = text(obj["productId"]).isEmpty ? text(product["id"]) : text(obj["productId"])
      let vid = text(obj["variantId"])
      if pid == productId && vid == variantId {
        if obj["quantity"] != nil { return int(obj["quantity"]) }
        return int(obj["qty"])
      }
    }
    return 0
  }

  static func text(_ value: Any?) -> String {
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

  private static func attribute(_ obj: [String: Any], _ keys: String...) -> String {
    guard let attrs = obj["attributes"] as? [String: Any] else { return "" }
    return first(attrs, Array(keys))
  }

  private static func first(_ obj: [String: Any], _ keys: [String]) -> String {
    for key in keys {
      let value = text(obj[key])
      if !value.isEmpty { return value }
    }
    return ""
  }

  private static func flag(_ value: Any?, default fallback: Bool) -> Bool {
    if value == nil || value is NSNull { return fallback }
    if let flag = value as? Bool { return flag }
    if let number = value as? NSNumber { return number.boolValue }
    let raw = text(value).lowercased()
    if raw == "true" || raw == "1" { return true }
    if raw == "false" || raw == "0" { return false }
    return fallback
  }

  private static func optionalDouble(_ value: Any?) -> Double? {
    if value == nil || value is NSNull { return nil }
    if let number = value as? NSNumber { return number.doubleValue }
    return Double(text(value))
  }

  private static func double(_ value: Any?) -> Double? { optionalDouble(value) }

  private static func optionalInt(_ value: Any?) -> Int? {
    guard let number = optionalDouble(value) else { return nil }
    return Int(number)
  }

  private static func int(_ value: Any?) -> Int { optionalInt(value) ?? 0 }

  private static func media(_ value: Any?) -> URL? {
    let raw = text(value)
    if raw.isEmpty { return nil }
    if raw.hasPrefix("http://") || raw.hasPrefix("https://") { return URL(string: raw) }
    let path = raw.hasPrefix("/") ? raw : "/\(raw)"
    return URL(string: path, relativeTo: LaniAPI.base)?.absoluteURL
  }

  private static func clean(_ raw: String) -> String {
    var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if text.isEmpty { return text }
    let patterns = [
      #"\s*[—–-]\s*[A-Za-z][A-Za-z\s/-]*#\d+\s*$"#,
      #"\s*#\d+\s*$"#,
      #"(?i)^(Green|Brown|Terracotta|Emerald|White|Black|Grey|Gray|Pink|Navy|Gold|Silver|Amber|Rose|Multicolor|Floral)\s+"#,
    ]
    for pattern in patterns {
      text = text.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
    }
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? raw.trimmingCharacters(in: .whitespacesAndNewlines) : trimmed
  }
}

enum SellerInquiry {
  static func restricted(_ raw: String) -> Bool {
    let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if text.isEmpty { return false }
    if matches(#"(?:(?:\+|00)\s*964|0)?\s*7[3-9](?:[\s.-]?\d){8}"#, text, false) { return true }
    if matches(#"(?:\+|00)\d{1,3}[\s.-]?\d(?:[\s.-]?\d){7,14}"#, text, false) { return true }
    if matches(#"\d(?:[\s.-]?\d){9,}"#, text, false) { return true }
    if matches(#"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#, text, true) { return true }
    if matches(#"(?:https?:\/\/|www\.)\S+"#, text, true) { return true }
    if matches(#"(?:wa\.me|t\.me|bit\.ly|instagram\.com|facebook\.com|tiktok\.com|snapchat\.com)\/"#, text, true) { return true }
    if matches(#"(?:^|[^\p{L}\p{N}_])@[A-Za-z0-9._]{3,}"#, text, false) { return true }
    if matches(#"\d{1,3}\.\d{3,}\s*[,،]\s*\d{1,3}\.\d{3,}"#, text, false) { return true }
    if matches(#"-?\d{1,3}\.\d{3,}\s*[,،\s]\s*-?\d{1,3}\.\d{3,}"#, text, false) { return true }
    for pattern in streetPatterns where matches(pattern.0, text, pattern.1) { return true }
    let lower = text.lowercased(with: Locale(identifier: "en_US_POSIX"))
    for word in locationWords where hasWord(lower, word.lowercased(with: Locale(identifier: "en_US_POSIX"))) { return true }
    for word in accountWords where hasWord(lower, word.lowercased(with: Locale(identifier: "en_US_POSIX"))) { return true }
    return false
  }

  private static func matches(_ pattern: String, _ text: String, _ insensitive: Bool) -> Bool {
    var options: NSRegularExpression.Options = []
    if insensitive { options.insert(.caseInsensitive) }
    guard let expression = try? NSRegularExpression(pattern: pattern, options: options) else { return false }
    let range = NSRange(text.startIndex..., in: text)
    return expression.firstMatch(in: text, options: [], range: range) != nil
  }

  private static func hasWord(_ text: String, _ word: String) -> Bool {
    let escaped = NSRegularExpression.escapedPattern(for: word)
    return matches("(^|[^\\p{L}\\p{N}_])\(escaped)([^\\p{L}\\p{N}_]|$)", text, false)
  }

  private static let streetPatterns: [(String, Bool)] = [
    ("\\b(street|streets|road|roads|avenue|avenues|boulevard|blvd\\.?|lane|lanes|drive|drv\\.?|highway|highways|freeway|expressway|motorway|alley|alleys|roundabout|intersection|crossroad|bypass|flyover|overpass|underpass|ring\\s*road)\\b", true),
    ("\\b\\d{2,4}\\s*(m|meter|meters|metre|metres|متر|مەتر)\\b", true),
    ("\\b(100m|120m|150m|60m|40m|30m|20m)\\b", true),
    ("\\b(house|home|flat|apt\\.?|apartment|villa|building|blk|block|floor|unit|#)\\s*#?\\s*\\d{1,5}\\b", true),
    ("\\b(near|next to|behind|opposite|beside|in front of|close to)\\b.{0,40}\\b(mosque|masjid|mall|market|hospital|school|park|hotel|university|church)\\b", true),
    ("(شارع|شوارع|طريق|طرق|زقاق|جادة|ساحة|حي|حينا|منطقة|مجمع|عمارة|بناية|شقة|طابق|فيلا)", false),
    ("(شەقام|ڕێگا|ڕێگای|کۆلان|گەڕەک|گوند|شارۆچکە|باڵەخانە|نهۆم|خانوو|ماڵەکەم)", false),
    ("\\b(deliver(?:y)?|ship(?:ping)?|come|visit|meet|pickup|pick\\s*up|drop\\s*off)\\b.{0,24}\\b(to|at|from|my)\\b", true),
    ("(گەیاندن|بهێنرێ|بهێنە|وەربگرە|بێنە لام|هاتن بۆ)", false),
    ("(توصيل|اوصل|تعال|قابلني|استلام من)", false),
    ("\\bplus\\.codes?\\b|\\b[A-Z0-9]{4,8}\\+[A-Z0-9]{2,3}\\b", false),
    ("(?:^|\\s)///\\s?\\p{L}+\\.\\p{L}+\\.\\p{L}+", false),
    ("\\b(?:geo:|maps\\.google|goo\\.gl/maps|maps\\.app\\.goo\\.gl|waze\\.com)\\b", true),
  ]

  private static let locationWords = """
  erbil
  hawler
  hewlêr
  hewler
  irbil
  arbil
  arbaeel
  sulaymaniyah
  sulaimani
  suleimani
  slemani
  silêmanî
  suli
  duhok
  dahuk
  dohuk
  dhok
  baghdad
  bagdad
  bagdadh
  kirkuk
  karkuk
  karkook
  basra
  basrah
  basara
  mosul
  mousil
  nineveh
  ninawa
  ninewa
  najaf
  karbala
  kerbala
  anbar
  nasiriyah
  nassiriyah
  amarah
  amara
  diwaniyah
  diwaniya
  qadisiyah
  qadisiyyah
  ramadi
  fallujah
  falluja
  tikrit
  samarra
  samara
  zakho
  zaxo
  akre
  aqrah
  halabja
  halabjah
  ranya
  raniye
  soran
  shaqlawa
  koya
  koysinjaq
  iraq
  iraqi
  kurdistan
  kurdistani
  krg
  babylon
  babil
  hilla
  hillah
  wasit
  kut
  al kut
  dhi qar
  thi qar
  maysan
  missan
  muthanna
  samawah
  salahuddin
  salah al din
  diyala
  baqubah
  baquba
  khanaqin
  mandali
  kifri
  kalar
  chamchamal
  penjwen
  qaladze
  qaladiza
  saidsadiq
  said sadiq
  darbandikhan
  tasluja
  arbat
  bazian
  amedi
  amadiya
  bardarash
  shekhan
  semel
  sumel
  makhmur
  makhmour
  hawija
  daquq
  altun kupri
  tuz khurmatu
  tooz
  rawanduz
  choman
  mergasur
  taqtaq
  qushtapa
  khabat
  pirmam
  salahaddin
  korek
  bnaslawa
  daratu
  kasnazan
  khanzad
  baharka
  tanjero
  qliasan
  sarchinar
  goizha
  ankawa
  ainkawa
  italian city
  dream city
  empire city
  naz city
  english village
  american village
  gulan
  gulan street
  newroz
  brayati
  ronaky
  ronaki
  azadi
  setaqan
  badawa
  zanco
  minara
  sharawani
  bakhtyari
  bakhtiari
  hasarost
  massif
  nishtiman
  majidi
  family mall
  family city
  raparin
  salim street
  malik mahmud
  malta
  masike
  sharia
  kurani ainkawa
  naza city
  royal city
  mr5
  mr4
  mr7
  istanbul
  ankara
  diyarbakir
  van
  hakkari
  sirnak
  tehran
  urmia
  orumiyeh
  sanandaj
  kermanshah
  mahabad
  damascus
  aleppo
  qamishli
  hasakah
  dubai
  sharjah
  abu dhabi
  doha
  kuwait
  amman
  beirut
  riyadh
  jeddah
  governorate
  province
  municipality
  address
  location
  city
  town
  village
  suburb
  neighborhood
  neighbourhood
  district
  quarter
  compound
  complex
  camp
  camp city
  street
  streets
  road
  roads
  avenue
  avenues
  boulevard
  blvd
  lane
  drive
  highway
  freeway
  expressway
  motorway
  alley
  alleys
  roundabout
  intersection
  crossroad
  bypass
  flyover
  overpass
  ring road
  ringroad
  gps
  coordinates
  pin drop
  plus code
  what3words
  map pin
  google maps
  waze
  drop pin
  apartment
  apt
  flat
  villa
  building
  block
  floor
  house
  home address
  my house
  my home
  my place
  deliver to
  delivery to
  ship to
  shipped to
  come to
  visit me
  pick up from
  pickup from
  drop off
  meet me at
  near the
  next to
  behind the
  in front of
  opposite
  beside
  close to
  around the corner
  هەولێر
  سلێمانی
  دهۆک
  دهوك
  بەغدا
  کەرکووک
  کەرکوک
  بەسرە
  مووسڵ
  نەجەف
  کەربەلا
  زاخۆ
  هەڵەبجە
  ڕانیە
  سۆران
  شەقڵاوە
  کۆیە
  ئاکرێ
  ئامێدی
  بەردەڕەش
  شێخان
  سێمێل
  قەڵادزێ
  چەمچەماڵ
  کەلار
  کفری
  پێنجوێن
  خانەقین
  مەخموور
  پیرمام
  کۆیسنجاق
  ڕەواندز
  چۆمان
  مێرگەسۆر
  عێراق
  کوردستان
  هەرێم
  ئەنکاوا
  عەنکاوە
  گولان
  نەورۆز
  برایەتی
  ڕوناکی
  ئازادی
  باختیاری
  زانکۆ
  منارە
  شارەوانی
  خەبات
  قوشتەپە
  بێتواتا
  شار
  شارەکەم
  شارۆچکە
  گوند
  پارێزگا
  ناونیشان
  گەڕەک
  گەڕەکەکەم
  شوێن
  شوێنەکەم
  نەخشە
  شەقام
  ڕێگا
  ڕێگای
  کۆلان
  خانوو
  خانووەکەم
  ماڵ
  ماڵەکەم
  باڵەخانە
  نهۆم
  شوقە
  ڤێلا
  کۆمەڵگا
  نزیک
  بەرامبەر
  پشت
  بەردەم
  لای
  بینەرە
  گەیاندن بۆ
  بهێنە
  اربيل
  أربيل
  هولير
  السليمانية
  السليمانيه
  دهوك
  بغداد
  كركوك
  البصرة
  الموصل
  النجف
  كربلاء
  الانبار
  الأنبار
  الناصرية
  العمارة
  الديوانية
  الرمادي
  الفلوجة
  تكريت
  سامراء
  زاخو
  حلبجة
  عقرة
  راوندوز
  العراق
  كردستان
  اقليم
  إقليم
  مدينة
  المدينة
  مدينتي
  محافظة
  المحافظة
  عنوان
  العنوان
  حي
  الحي
  حينا
  منطقة
  المنطقة
  مجمع
  المجمع
  شارع
  الشارع
  طريق
  الطريق
  زقاق
  جادة
  ساحة
  موقع
  الموقع
  خريطة
  الخريطة
  منزل
  المنزل
  بيتي
  دار
  عمارة
  بناية
  شقة
  طابق
  فيلا
  قرب
  بجانب
  خلف
  امام
  أمام
  مقابل
  توصيل الى
  توصيل إلى
  اوصل الى
  """.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }

  private static let accountWords = """
  instagram
  facebook
  telegram
  whatsapp
  tiktok
  snapchat
  viber
  username
  account
  my name
  call me
  ناوم
  ناوی من
  ئەکاونت
  هەژمارم
  واتساپ
  واتساب
  تێلێگرام
  اینستاگرام
  اسمي
  حسابي
  يوزر
  """.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
}
