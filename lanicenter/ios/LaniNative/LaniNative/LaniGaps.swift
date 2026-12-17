import SwiftUI
import MapKit
import PhotosUI
import WebKit

struct LaniDealsHost: View {
  @State private var productId: String?

  var body: some View {
    LaniDealsScreen(onProduct: { productId = $0 })
      .navigationDestination(item: $productId) { picked in
        LaniProductScreen(id: picked)
      }
  }
}

struct LaniSettingsGate: View {
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    LaniSettingsScreen(onBack: { dismiss() })
  }
}

struct LaniSellerHost: View {
  let id: String
  @State private var productId: String?

  var body: some View {
    SellerPage(sellerId: id, onProduct: { productId = $0 })
      .navigationDestination(item: $productId) { picked in
        LaniProductScreen(id: picked)
      }
  }
}

struct LaniMissingScreen: View {
  var body: some View {
    VStack(spacing: 12) {
      Text("ئەم بەستەرە شکاوە").font(.system(size: 22, weight: .bold))
      Text("ئەم بەستەرە دروست نییە. بگەڕێوە بۆ پەڕەی سەرەکی بۆ بەردەوامبوون لە کڕین.")
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
    }
    .padding(24)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(LaniChrome.canvas)
  }
}

struct LaniClassifiedPane: View {
  let vertical: String
  let backToShop: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title).font(.system(size: 18, weight: .bold)).foregroundStyle(LaniChrome.ocean)
      Text(banner).font(.system(size: 14, weight: .semibold))
      Text("ئەم بەشە بەم زووانە بە تەواوی چالاک دەبێت. ئێستا دەتوانیت کاتالۆگی Lani بگەڕێیت.")
      Button("گەڕانەوە بۆ بازاڕ", action: backToShop)
        .buttonStyle(LaniSpringButtonStyle())
    }
  }

  private var title: String {
    switch vertical {
    case "cars": return "ئۆتۆمبێل"
    case "realEstate": return "خانووبەرە"
    default: return "مارکێت پڵەیس"
    }
  }

  private var banner: String {
    switch vertical {
    case "cars": return "دەست بکە بە فرۆشتن"
    case "realEstate": return "ئێستا موڵکەکەت بفرۆشە"
    default: return "باشترین ئۆفەرەکان"
    }
  }
}

struct LaniPinMap: View {
  @Binding var latitude: Double?
  @Binding var longitude: Double?
  @State private var position = MapCameraPosition.region(
    MKCoordinateRegion(
      center: CLLocationCoordinate2D(latitude: 35.5613, longitude: 45.4304),
      span: MKCoordinateSpan(latitudeDelta: 0.08, longitudeDelta: 0.08)
    )
  )

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text("دیاریکردن لەسەر نەخشە").font(.system(size: 14, weight: .semibold))
      MapReader { proxy in
        Map(position: $position) {
          if let latitude, let longitude {
            Marker("", coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude))
          }
        }
        .onTapGesture { point in
          if let coordinate = proxy.convert(point, from: .local) {
            latitude = coordinate.latitude
            longitude = coordinate.longitude
          }
        }
      }
      .frame(height: 160)
      .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
  }
}

struct LaniAvatarButton: View {
  let name: String
  let email: String
  let phone: String
  let onNote: (String) -> Void
  @State private var item: PhotosPickerItem?

  var body: some View {
    PhotosPicker(selection: $item, matching: .images) {
      Text("گۆڕینی وێنە")
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(LaniChrome.ocean)
    }
    .onChange(of: item) { _, next in
      guard let next else { return }
      Task { await upload(next) }
    }
  }

  private func upload(_ item: PhotosPickerItem) async {
    do {
      guard let data = try await item.loadTransferable(type: Data.self), !data.isEmpty else { return }
      let encoded = data.base64EncodedString()
      let body = try await LaniAPI.send(
        path: "api/storefront/auth/me",
        method: "PATCH",
        body: [
          "name": name,
          "email": email,
          "phone": phone,
          "avatarUrl": "data:image/jpeg;base64,\(encoded)",
        ],
        auth: true
      )
      if ((body as? [String: Any])?["buyer"]) != nil {
        onNote("وێنەی پڕۆفایل نوێکرایەوە")
      } else {
        onNote("ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.")
      }
    } catch LaniAPIError.unauthorized {
      onNote("بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت")
    } catch {
      onNote("ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.")
    }
  }
}

struct LaniSupportChatScreen: View {
  @State private var lines: [(String, String)] = []
  @State private var draft = ""
  @State private var token = ""
  @State private var note = ""
  @State private var welcome = ""
  @State private var sending = false

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      if !welcome.isEmpty { Text(welcome).font(.system(size: 16, weight: .semibold)) }
      if lines.isEmpty && note.isEmpty {
        Text("پەیامێک بنووسە بۆ پشتگیری Lani.").foregroundStyle(.secondary)
      }
      ScrollView {
        VStack(alignment: .leading, spacing: 8) {
          ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
            Text(line.0).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
            Text(line.1)
          }
        }
      }
      if !note.isEmpty { Text(note).foregroundStyle(.secondary) }
      TextField("پەیام", text: $draft).textFieldStyle(.roundedBorder)
      Button(sending ? "…" : "ناردن") { Task { await send() } }
        .buttonStyle(LaniSpringButtonStyle())
        .disabled(sending || token.isEmpty)
    }
    .padding(16)
    .background(LaniChrome.canvas)
    .navigationTitle("پشتگیری")
    .navigationBarTitleDisplayMode(.inline)
    .task { await openSession() }
  }

  private func openSession() async {
    var payload: [String: Any] = ["source": "buyer"]
    if let me = try? await LaniAPI.data(path: "api/storefront/auth/me"),
       let buyer = (me as? [String: Any])?["buyer"] as? [String: Any] {
      if let name = buyer["name"] as? String, !name.isEmpty { payload["name"] = name }
      if let phone = buyer["phone"] as? String, !phone.isEmpty { payload["phone"] = phone }
      if let email = buyer["email"] as? String, !email.isEmpty { payload["email"] = email }
    }
    do {
      let body = try await LaniAPI.send(path: "api/support/chat/session", method: "POST", body: payload, auth: LaniSession.signedIn)
      let obj = body as? [String: Any] ?? [:]
      token = (obj["authToken"] as? String) ?? ""
      welcome = (obj["welcomeTitle"] as? String) ?? ""
      let tag = (obj["welcomeTagline"] as? String) ?? ""
      if !tag.isEmpty { welcome = welcome.isEmpty ? tag : "\(welcome)\n\(tag)" }
      let office = (obj["outOfOfficeMessage"] as? String) ?? ""
      if !office.isEmpty { note = office }
      if token.isEmpty {
        note = "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
        return
      }
      await reload()
    } catch {
      note = "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
    }
  }

  private func reload() async {
    guard !token.isEmpty else { return }
    guard let body = try? await supportGet() else { return }
    let list: [Any]
    if let obj = body as? [String: Any], let payload = obj["payload"] as? [Any] { list = payload }
    else if let raw = body as? [Any] { list = raw }
    else { list = [] }
    lines = list.compactMap { row in
      guard let obj = row as? [String: Any] else { return nil }
      let content = (obj["content"] as? String) ?? ""
      if content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return nil }
      let type = obj["message_type"]
      let fromBuyer = (type as? Int) == 0 || (type as? String) == "0" || (type as? String) == "incoming"
      return (fromBuyer ? "تۆ" : "Lani", content)
    }
  }

  private func send() async {
    let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    if text.isEmpty || token.isEmpty || sending { return }
    sending = true
    defer { sending = false }
    do {
      _ = try await supportSend(text)
      draft = ""
      await reload()
    } catch {
      note = "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
    }
  }

  private func supportGet() async throws -> Any {
    try await supportCall(method: "GET", body: nil)
  }

  private func supportSend(_ content: String) async throws -> Any {
    try await supportCall(method: "POST", body: ["content": content])
  }

  private func supportCall(method: String, body: [String: Any]?) async throws -> Any {
    guard var parts = URLComponents(url: LaniAPI.base, resolvingAgainstBaseURL: false) else {
      throw LaniAPIError.failed
    }
    parts.path = "/api/support/chat/messages"
    guard let url = parts.url else { throw LaniAPIError.failed }
    var request = URLRequest(url: url)
    request.httpMethod = method
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue(token, forHTTPHeaderField: "X-Support-Token")
    if LaniSession.signedIn, let access = LaniSession.token {
      request.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization")
    }
    if let body {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = try JSONSerialization.data(withJSONObject: body)
    }
    let (data, response) = try await URLSession.shared.data(for: request)
    let code = (response as? HTTPURLResponse)?.statusCode ?? 0
    guard (200 ... 299).contains(code) else { throw LaniAPIError.failed }
    if data.isEmpty { return [String: Any]() }
    return try JSONSerialization.jsonObject(with: data)
  }
}

struct LaniPayWebScreen: View {
  let url: URL
  let orderId: String
  @State private var note = "چاوەڕوانی پارەدان"

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(note).font(.system(size: 14, weight: .medium))
      LaniWebView(url: url) { landed in
        Task { await landedOn(landed) }
      }
    }
    .padding(12)
    .background(LaniChrome.canvas)
    .navigationTitle("پارەدان")
    .navigationBarTitleDisplayMode(.inline)
  }

  private func landedOn(_ landed: URL) async {
    let raw = landed.absoluteString.lowercased()
    let returned = raw.contains("/pay/return") || raw.contains("status=paid") || raw.contains("status=success") || raw.contains("/success") || raw.contains("payment-success")
    guard returned, !orderId.isEmpty else { return }
    guard let body = try? await LaniAPI.data(path: "api/storefront/orders/\(orderId)") else { return }
    let order = (body as? [String: Any])?["order"] as? [String: Any] ?? body as? [String: Any]
    let status = (order?["status"] as? String) ?? ""
    if status == "PAID" {
      note = "پارەکە گەیشت"
    } else if !status.isEmpty {
      note = status
    }
  }
}

struct LaniWebView: UIViewRepresentable {
  let url: URL
  let onNavigate: (URL) -> Void

  func makeUIView(context: Context) -> WKWebView {
    let view = WKWebView()
    view.navigationDelegate = context.coordinator
    view.load(URLRequest(url: url))
    return view
  }

  func updateUIView(_ uiView: WKWebView, context: Context) {}

  func makeCoordinator() -> Coordinator { Coordinator(onNavigate: onNavigate) }

  final class Coordinator: NSObject, WKNavigationDelegate {
    let onNavigate: (URL) -> Void
    init(onNavigate: @escaping (URL) -> Void) { self.onNavigate = onNavigate }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
      if let landed = navigationAction.request.url { onNavigate(landed) }
      return .allow
    }
  }
}

struct LaniOnboardingScreen: View {
  @AppStorage("lani_onboarding_done_v5") private var done = false
  @AppStorage("flutter.sysLang") private var lang = "ckb"
  @AppStorage("flutter.buyer_display_currency") private var currency = "IQD"
  @State private var page = 0

  var body: some View {
    VStack(spacing: 16) {
      HStack {
        Spacer()
        Button("تێپەڕاندن") { done = true }
          .buttonStyle(LaniSpringButtonStyle())
      }
      Text("Lani").font(.system(size: 28, weight: .bold)).foregroundStyle(LaniChrome.ocean)
      Group {
        switch page {
        case 0:
          VStack(alignment: .leading, spacing: 8) {
            Text("زمان ھەڵبژێرە").font(.system(size: 22, weight: .bold))
            Text("دەتوانیت ھەر کاتێک لە ڕێکخستنەکان بیگۆڕیت.").foregroundStyle(.secondary)
            langButton("کوردی", "ckb")
            langButton("بادینی", "bad")
            langButton("العربية", "ar")
            langButton("English", "en")
          }
        case 1:
          VStack(alignment: .leading, spacing: 8) {
            Text("دراوەکەت ھەڵبژێرە").font(.system(size: 22, weight: .bold))
            Text("نرخەکان لە IQD دەگۆڕدرێن. دەتوانیت لە ڕێکخستنەکان بیگۆڕیت.").foregroundStyle(.secondary)
            currencyButton("دینار", "IQD")
            currencyButton("USD", "USD")
            currencyButton("EUR", "EUR")
          }
        case 2:
          info("ھەموو شتێک لە یەک شوێندا بکڕە", "تاکفرۆشی یان کۆفرۆشی، تێکڕای جۆری بەرھەمەکان لە فرۆشیاران و کارگەکانەوە ببینە، وەک بازاڕێکی گشتگیر.")
        case 3:
          info("ڕاستەوخۆ لە کارگە و فرۆشیارەکان بکڕە", "بەراوردی فرۆشیاران بکە، نرخی کۆفرۆشی بە کەمترین بڕی داواکاری (MOQ) بەدەستبھێنە و بە دڵنیاییەوە بۆ کارەکەت داوابکە.")
        default:
          info("لە Lani بەرھەمەکانت بفرۆشە", "کارگە، بازرگانی کۆفرۆشی، یان فرۆشگات ھەیە؟ داواکاری پێشکەش بکە بۆ بوون بە فرۆشیار و بگە بە کڕیارانی تاک و کۆ.")
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      Spacer()
      Button(page == 4 ? "دەستپێکردنی کڕین" : "دواتر") {
        if page == 4 { done = true } else { page += 1 }
      }
      .buttonStyle(LaniSpringButtonStyle())
    }
    .padding(24)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(LaniChrome.canvas)
  }

  private func langButton(_ title: String, _ code: String) -> some View {
    Button(title) { lang = code }
      .buttonStyle(LaniSpringButtonStyle())
      .foregroundStyle(lang == code ? LaniChrome.ocean : Color.primary)
  }

  private func currencyButton(_ title: String, _ code: String) -> some View {
    Button(title) { currency = code }
      .buttonStyle(LaniSpringButtonStyle())
      .foregroundStyle(currency == code ? LaniChrome.ocean : Color.primary)
  }

  private func info(_ title: String, _ body: String) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title).font(.system(size: 22, weight: .bold))
      Text(body).foregroundStyle(.secondary)
    }
  }
}
