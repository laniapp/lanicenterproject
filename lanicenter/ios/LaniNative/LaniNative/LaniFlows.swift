import SwiftUI
import UIKit

struct LaniCity: Identifiable, Hashable {
  static let all: [LaniCity] = [
    LaniCity(en: "Erbil", ckb: "ھەولێر"),
    LaniCity(en: "Sulaymaniyah", ckb: "سلێمانی"),
    LaniCity(en: "Duhok", ckb: "دھۆک"),
    LaniCity(en: "Halabja", ckb: "ھەڵەبجە"),
    LaniCity(en: "Baghdad", ckb: "بەغدا"),
    LaniCity(en: "Basra", ckb: "بەسرە"),
    LaniCity(en: "Najaf", ckb: "نەجەف"),
    LaniCity(en: "Karbala", ckb: "کەربەلا"),
    LaniCity(en: "Kirkuk", ckb: "کەرکووک"),
    LaniCity(en: "Mosul", ckb: "مووسڵ"),
  ]

  let en: String
  let ckb: String
  var id: String { en }

  static var selected: String {
    get { UserDefaults.standard.string(forKey: "lani.city") ?? "Sulaymaniyah" }
    set { UserDefaults.standard.set(newValue, forKey: "lani.city") }
  }
}

struct LaniLoginScreen: View {
  @Environment(\.dismiss) private var dismiss
  @State private var phone = ""
  @State private var code = ""
  @State private var sent = false
  @State private var mfa = ""
  @State private var busy = false
  @State private var note = ""

  var body: some View {
    Form {
      Section("ژمارەی مۆبایل") {
        TextField("07", text: $phone)
          .keyboardType(.phonePad)
          .textContentType(.telephoneNumber)
      }
      if sent {
        Section("کۆد") {
          TextField("کۆد", text: $code)
            .keyboardType(.numberPad)
            .textContentType(.oneTimeCode)
        }
      }
      if !mfa.isEmpty {
        Section("دوو ھەنگاو") {
          TextField("کۆدی دووەم", text: $code)
            .keyboardType(.numberPad)
        }
      }
      if !note.isEmpty {
        Text(note).foregroundStyle(.secondary)
      }
      Button(busy ? "…" : (sent ? "پشتڕاستکردنەوە" : "ناردنی کۆد")) {
        Task { await submit() }
      }
      .disabled(busy || phone.trimmingCharacters(in: .whitespaces).count < 10)
    }
    .navigationTitle("چوونەژوورەوە")
    .navigationBarTitleDisplayMode(.inline)
  }

  private func submit() async {
    busy = true
    note = ""
    defer { busy = false }
    let digits = phone.trimmingCharacters(in: .whitespacesAndNewlines)
    do {
      if !mfa.isEmpty {
        let body = try await LaniAPI.send(
          path: "api/storefront/auth/2fa/verify",
          method: "POST",
          body: ["mfaToken": mfa, "code": code],
          auth: false
        )
        if storeSession(body) { dismiss() }
        else { note = "چوونەژوورەوە تەواو نەبوو" }
        return
      }
      if !sent {
        _ = try await LaniAPI.send(
          path: "api/storefront/auth/send-login-otp",
          method: "POST",
          body: ["phone": digits, "provider": "telegram", "app": "buyer"],
          auth: false
        )
        sent = true
        note = "کۆدەکە نێردرا"
        return
      }
      let body = try await LaniAPI.send(
        path: "api/storefront/auth/verify-login-otp",
        method: "POST",
        body: ["phone": digits, "code": code],
        auth: false
      )
      if let token = (body as? [String: Any])?["mfaToken"] as? String, !token.isEmpty {
        mfa = token
        code = ""
        note = "کۆدی دووەم پێویستە"
        return
      }
      if storeSession(body) { dismiss() }
      else { note = "چوونەژوورەوە تەواو نەبوو" }
    } catch {
      note = "نەتوانرا بچیتە ژوورەوە"
    }
  }

  private func storeSession(_ body: Any) -> Bool {
    guard let obj = body as? [String: Any] else { return false }
    let token = (obj["accessToken"] as? String) ?? ""
    if token.isEmpty { return false }
    LaniSession.token = token
    return true
  }
}

struct LaniCityScreen: View {
  @State private var chosen = LaniCity.selected

  var body: some View {
    List(LaniCity.all) { city in
      Button {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.78)) {
          chosen = city.en
          LaniCity.selected = city.en
        }
      } label: {
        HStack {
          Text(city.ckb)
          Spacer()
          if chosen == city.en {
            Image(systemName: "checkmark").foregroundStyle(LaniChrome.ocean)
          }
        }
      }
      .buttonStyle(LaniSpringButtonStyle())
    }
    .navigationTitle("شار")
    .navigationBarTitleDisplayMode(.inline)
  }
}

struct LaniCheckoutScreen: View {
  @State private var name = ""
  @State private var phone = ""
  @State private var district = ""
  @State private var landmark = ""
  @State private var methods: [String] = []
  @State private var method = ""
  @State private var note = ""
  @State private var orderId = ""
  @State private var payURL: URL?
  @State private var busy = false
  @State private var holder = ""
  @State private var pan = ""
  @State private var expiry = ""
  @State private var cvc = ""
  @StateObject private var coupon = LaniCouponModel()
  @State private var webPay: URL?

  var body: some View {
    Form {
      TextField("ناو", text: $name)
      TextField("مۆبایل", text: $phone).keyboardType(.phonePad)
      NavigationLink("شار: \(LaniCity.all.first { $0.en == LaniCity.selected }?.ckb ?? LaniCity.selected)") {
        LaniCityScreen()
      }
      TextField("گەڕەک", text: $district)
      TextField("نیشانە", text: $landmark)
      LaniCouponForm(model: coupon)
      if methods.isEmpty {
        Text("شێوازەکانی پارەدان نەھاتنەوە").foregroundStyle(.secondary)
      } else {
        Picker("پارەدان", selection: $method) {
          ForEach(methods, id: \.self) { item in
            Text(label(item)).tag(item)
          }
        }
      }
      if !note.isEmpty { Text(note).foregroundStyle(.secondary) }
      if !orderId.isEmpty {
        Text("ژمارەی داواکاری: \(orderId)").font(.system(.body, design: .monospaced))
      }
      if let payURL {
        Button("کردنەوەی پارەدان") { UIApplication.shared.open(payURL) }
      }
      if method == "QI", !orderId.isEmpty {
        TextField("ناوی سەر کارت", text: $holder)
        TextField("ژمارەی کارت", text: $pan).keyboardType(.numberPad)
        TextField("بەسەرچوون", text: $expiry)
        SecureField("CVV", text: $cvc)
        Button("ناردنی کارت") { Task { await chargeQi() } }
          .disabled(busy)
      }
      Button(busy ? "…" : "تۆمارکردنی داواکاری") { Task { await place() } }
        .disabled(busy || name.trimmingCharacters(in: .whitespaces).count < 2 || district.isEmpty || landmark.isEmpty)
    }
    .navigationTitle("تەواوکردنی کڕین")
    .navigationBarTitleDisplayMode(.inline)
    .sheet(isPresented: Binding(get: { webPay != nil }, set: { if !$0 { webPay = nil } })) {
      if let webPay {
        NavigationStack { LaniPayWebScreen(url: webPay, orderId: orderId) }
      }
    }
    .task { await loadMethods() }
  }

  private func label(_ id: String) -> String {
    switch id {
    case "COD": return "پارەدان لە گەیاندن"
    case "FIB": return "FIB"
    case "FASTPAY": return "FastPay"
    case "ZAIN": return "ZainCash"
    case "QI": return "SuperQi"
    default: return id
    }
  }

  private func loadMethods() async {
    do {
      let body = try await LaniAPI.data(path: "api/storefront/payment-methods")
      let rows = (body as? [String: Any])?["methods"] as? [Any] ?? []
      let ids = rows.compactMap { row -> String? in
        guard let obj = row as? [String: Any] else { return nil }
        let id = (obj["id"] as? String) ?? ""
        return id.isEmpty ? nil : id
      }
      methods = ids
      if method.isEmpty { method = ids.first ?? "" }
    } catch {
      note = "شێوازەکانی پارەدان نەھاتنەوە"
    }
  }

  private func place() async {
    busy = true
    note = ""
    defer { busy = false }
    var payload: [String: Any] = [
      "customerName": name.trimmingCharacters(in: .whitespacesAndNewlines),
      "phone": phone.trimmingCharacters(in: .whitespacesAndNewlines),
      "governorate": LaniCity.selected,
      "district": district.trimmingCharacters(in: .whitespacesAndNewlines),
      "landmark": landmark.trimmingCharacters(in: .whitespacesAndNewlines),
      "paymentMethod": method,
      "appChannel": true,
      "clientChannel": "app",
      "vip": false,
      "qiNative": false,
      "qiInAppCard": method == "QI",
    ]
    for (key, value) in LaniCouponCheckout.field(for: coupon) {
      payload[key] = value
    }
    do {
      let body = try await LaniAPI.send(path: "api/storefront/checkout", method: "POST", body: payload, auth: true)
      guard let obj = body as? [String: Any] else {
        note = "وەڵامی داواکاری نەناسرا"
        return
      }
      let order = obj["order"] as? [String: Any]
      orderId = (order?["id"] as? String) ?? ""
      if orderId.isEmpty {
        note = "داواکاری تۆمار نەکرا"
        return
      }
      let payment = obj["payment"] as? [String: Any]
      payURL = firstURL(payment, keys: ["payUrl", "personalAppLink"])
      let appLink = firstURL(payment, keys: ["appLink", "deepLink", "mobileAppLink"])
      if let appLink, appLink.scheme?.hasPrefix("http") == false {
        await UIApplication.shared.open(appLink)
        note = "بەستەری پارەدان کرایەوە. پارەدان تەواو نەبووە تا دۆخەکە بگەڕێتەوە."
      } else if let payURL {
        webPay = payURL
        note = "بەستەری پارەدان کرایەوە. پارەدان تەواو نەبووە تا دۆخەکە بگەڕێتەوە."
      } else if method == "COD" {
        note = "داواکاری تۆمار کرا"
      } else if method == "QI" {
        note = "زانیاری کارت بنێرە. پارەدان خۆکار سەرکەوتوو نییە."
      } else {
        note = "بەستەری پارەدان لە وەڵامەکەدا نەبوو"
      }
    } catch LaniAPIError.unauthorized {
      note = "بچۆ ژوورەوە بۆ تەواوکردنی کڕین"
    } catch {
      note = "تۆمارکردنی داواکاری سەرنەکەوت"
    }
  }

  private func chargeQi() async {
    busy = true
    defer { busy = false }
    do {
      let body = try await LaniAPI.send(
        path: "api/storefront/orders/\(orderId)/qi/charge",
        method: "POST",
        body: [
          "cardHolder": holder.trimmingCharacters(in: .whitespacesAndNewlines),
          "pan": pan.filter(\.isNumber),
          "expDate": expiry.trimmingCharacters(in: .whitespacesAndNewlines),
          "cvv": cvc.filter(\.isNumber),
        ],
        auth: true
      )
      let obj = body as? [String: Any]
      let status = (obj?["status"] as? String) ?? (obj?["message"] as? String) ?? ""
      note = status.isEmpty ? "دۆخی پارەدان نەگەڕایەوە" : status
    } catch {
      note = "ناردنی کارت سەرنەکەوت"
    }
  }

  private func firstURL(_ obj: [String: Any]?, keys: [String]) -> URL? {
    guard let obj else { return nil }
    for key in keys {
      let raw = (obj[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      if let url = URL(string: raw), url.scheme != nil { return url }
    }
    return nil
  }
}

struct LaniOrdersScreen: View {
  @State private var orders: [LaniOrder] = []
  @State private var phase: Load = .loading

  var body: some View {
    Group {
      switch phase {
      case .loading:
        LaniSkeleton()
      case .failed:
        LaniRetry(message: "داواکارییەکان نەھاتنەوە.") { await load() }
      case .ready:
        if orders.isEmpty {
          Text("ھیچ داواکارییەک نییە").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
          List(orders) { order in
            NavigationLink {
              LaniOrderScreen(id: order.id)
            } label: {
              VStack(alignment: .leading, spacing: 4) {
                Text(order.id).font(.system(.body, design: .monospaced)).lineLimit(1)
                Text(order.status)
                Text(LaniJSON.iqd(order.total)).font(.system(size: 14, weight: .semibold).monospacedDigit()).foregroundStyle(LaniChrome.ocean)
              }
            }
          }
        }
      }
    }
    .navigationTitle("داواکارییەکان")
    .navigationBarTitleDisplayMode(.inline)
    .task { await load() }
  }

  private func load() async {
    do {
      let body = try await LaniAPI.data(path: "api/storefront/orders")
      let rows = (body as? [String: Any])?["items"] as? [Any] ?? (body as? [String: Any])?["orders"] as? [Any] ?? []
      orders = rows.compactMap { row in
        guard let obj = row as? [String: Any] else { return nil }
        let id = (obj["id"] as? String) ?? (obj["orderId"] as? String) ?? ""
        if id.isEmpty { return nil }
        let total = (obj["total"] as? NSNumber)?.doubleValue ?? 0
        return LaniOrder(id: id, status: (obj["status"] as? String) ?? "", total: total, steps: [])
      }
      phase = .ready
    } catch {
      phase = .failed
    }
  }
}

struct LaniOrderScreen: View {
  let id: String
  @State private var status = ""
  @State private var steps: [String] = []
  @State private var phase: Load = .loading

  var body: some View {
    Group {
      switch phase {
      case .loading:
        LaniSkeleton()
      case .failed:
        Text("داواکارییەکە نەھاتەوە").foregroundStyle(.secondary)
      case .ready:
        List {
          Text(status.isEmpty ? id : status).font(.system(size: 18, weight: .bold))
          ForEach(Array(steps.enumerated()), id: \.offset) { _, step in
            Text(step)
          }
          if steps.isEmpty {
            Text("ھێڵی دۆخ لە وەڵامەکەدا نەبوو").foregroundStyle(.secondary)
          }
          NavigationLink("داوای گەڕاندنەوە") { LaniReturnsScreen(orderId: id) }
        }
      }
    }
    .navigationTitle("دۆخی داواکاری")
    .navigationBarTitleDisplayMode(.inline)
    .task { await load() }
  }

  private func load() async {
    do {
      let body = try await LaniAPI.data(path: "api/storefront/orders/\(id)")
      guard let obj = body as? [String: Any] else { phase = .failed; return }
      let order = obj["order"] as? [String: Any] ?? obj
      status = (order["status"] as? String) ?? ""
      let tracking = order["tracking"] as? [String: Any] ?? obj["tracking"] as? [String: Any]
      let timeline = tracking?["timeline"] as? [Any] ?? tracking?["events"] as? [Any] ?? order["timeline"] as? [Any] ?? []
      steps = timeline.compactMap { row in
        if let text = row as? String { return text }
        guard let map = row as? [String: Any] else { return nil }
        let name = (map["status"] as? String) ?? (map["label"] as? String) ?? ""
        let note = (map["note"] as? String) ?? ""
        if name.isEmpty && note.isEmpty { return nil }
        return note.isEmpty ? name : "\(name) · \(note)"
      }
      if steps.isEmpty, let pipeline = tracking?["pipeline"] as? [Any] {
        steps = pipeline.compactMap { $0 as? String }
      }
      phase = .ready
    } catch {
      phase = .failed
    }
  }
}
