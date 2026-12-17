import SwiftUI

enum OpsDeskLang: String {
  case en, ckb, bad, ar
  var rtl: Bool { self != .en }
  static func current() -> OpsDeskLang {
    let raw = UserDefaults.standard.string(forKey: "flutter.adminSysLang")?
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .lowercased() ?? "ckb"
    switch raw {
    case "en": return .en
    case "ar": return .ar
    case "bad", "badini", "bahdini": return .bad
    default: return .ckb
    }
  }
}

struct OpsDeskCopy {
  let lang: OpsDeskLang
  var rtl: Bool { lang.rtl }
  private let table: [String: String]
  static func current() -> OpsDeskCopy {
    let lang = OpsDeskLang.current()
    return OpsDeskCopy(lang: lang, table: tables[lang] ?? tables[.ckb] ?? [:])
  }
  func t(_ key: String) -> String { table[key] ?? key }
  private static let tables: [OpsDeskLang: [String: String]] = [
    .en: [
      "sign_in": "Sign in", "email": "Email", "password": "Password", "phone": "Phone",
      "logout": "Sign out", "dashboard": "Dashboard", "supporters": "Suppliers",
      "orders": "Orders", "finance": "Finance", "moderation": "Moderation",
      "ops_inbox": "OPS inbox", "verified": "Verified", "empty": "Nothing here yet.",
      "hide": "Hide", "unhide": "Show", "all": "All", "search": "Search", "status": "Status",
      "queues": "Queues", "stuck_payment": "Stuck payment", "undelivered": "Undelivered",
      "cod_risk": "Cash on delivery risk", "returns": "Returns", "total_orgs": "Suppliers",
      "active_orgs": "Active", "new_orgs": "New (period)", "suspended_orgs": "Suspended",
      "orders_period": "Orders (period)", "gmv": "GMV", "fee_revenue": "Fee revenue",
      "not_loaded": "The list is not loaded.", "sign_in_failed": "Sign-in failed.",
      "authenticator": "Authenticator code", "code_not_sent": "The code was not sent.",
      "not_received": "Not received", "active": "Active", "hidden": "Hidden", "retry": "Retry",
      "held": "Held", "releasable": "Ready to release", "pending_payout": "Pending payout",
    ],
    .ckb: [
      "sign_in": "چوونەژوورەوە", "email": "ئیمەیڵ", "password": "وشەی نھێنی", "phone": "تەلەفۆن",
      "logout": "دەرچوون", "dashboard": "داشبۆرد", "supporters": "فرۆشیارەکان",
      "orders": "داواکارییەکان", "finance": "دارایی", "moderation": "چاودێری",
      "ops_inbox": "سندوقی OPS", "verified": "پشتڕاستکراو", "empty": "لێرە ھێشتا شتێک نییە.",
      "hide": "شاردنەوە", "unhide": "پیشاندان", "all": "ھەموو", "search": "گەڕان", "status": "دۆخ",
      "queues": "ڕیزەکان", "stuck_payment": "پارەدانی گیریخواردوو", "undelivered": "نەگەیشتوو",
      "cod_risk": "مەترسی پارە لە گەیاندن", "returns": "گەڕاوەکان", "total_orgs": "کۆی فرۆشیارەکان",
      "active_orgs": "چالاک", "new_orgs": "نوێ لەم ماوەیە", "suspended_orgs": "ڕاگیراو",
      "orders_period": "داواکارییەکان (ماوە)", "gmv": "کۆی فرۆشتن", "fee_revenue": "داھاتی کرێ",
      "not_loaded": "لیستەکە بار نەکرا.", "sign_in_failed": "چوونەژوورەوە سەرنەکەوت.",
      "authenticator": "کۆدی پشتڕاستکردنەوە", "code_not_sent": "کۆدەکە نەنێردرا.",
      "not_received": "نەگەیشتووە", "active": "چالاک", "hidden": "شاراوە", "retry": "ھەوڵبدەرەوە",
      "held": "گیراو", "releasable": "ئامادەی بەردان", "pending_payout": "پارەدانی چاوەڕوان",
    ],
    .bad: [
      "sign_in": "چوونە ژوورێ", "email": "ئیمەیل", "password": "پەسۆرد", "phone": "تەلەفۆن",
      "logout": "چوونە دەرێ", "dashboard": "داشبۆرد", "supporters": "فرۆشیار",
      "orders": "داخوازی", "finance": "دارایی", "moderation": "چاودێری",
      "ops_inbox": "سندووقا OPS", "verified": "پشتڕاستکراو", "empty": "ل ڤێرێ ھێشتا چ نینە.",
      "hide": "ڤەشارتن", "unhide": "نیشاندان", "all": "ھەمی", "search": "گەڕیان", "status": "دۆخ",
      "queues": "ڕیز", "stuck_payment": "پارەدانا گیریخواری", "undelivered": "نەگەھشتی",
      "cod_risk": "مەترسیا پارەیێ ل گەھاندنێ", "returns": "ڤەگەڕیاو", "total_orgs": "کۆما فرۆشیارا",
      "active_orgs": "چالاک", "new_orgs": "نوی د ڤێ ماوەیێ دا", "suspended_orgs": "ڕاگیراو",
      "orders_period": "داخوازی (ماوە)", "gmv": "کۆما فرۆتنێ", "fee_revenue": "داھاتا کرێ",
      "not_loaded": "لیست بار نەبوو.", "sign_in_failed": "چوونە ژوورێ سەرنەکەفت.",
      "authenticator": "کۆدا پشتڕاستکرنێ", "code_not_sent": "کۆد نەھاتە ھنارتن.",
      "not_received": "نەگەھشتی", "active": "چالاک", "hidden": "ڤەشارتی", "retry": "ھەول بدەڤە",
      "held": "گرتی", "releasable": "ئامادەیە بۆ بەردان", "pending_payout": "پارەدانا چاوەڕوان",
    ],
    .ar: [
      "sign_in": "تسجيل الدخول", "email": "البريد", "password": "كلمة المرور", "phone": "الهاتف",
      "logout": "تسجيل الخروج", "dashboard": "لوحة التحكم", "supporters": "الموردون",
      "orders": "الطلبات", "finance": "المالية", "moderation": "الإشراف",
      "ops_inbox": "صندوق OPS", "verified": "موثّق", "empty": "لا يوجد شيء هنا بعد.",
      "hide": "إخفاء", "unhide": "إظهار", "all": "الكل", "search": "بحث", "status": "الحالة",
      "queues": "الطوابير", "stuck_payment": "دفع عالق", "undelivered": "لم يُسلّم",
      "cod_risk": "مخاطر الدفع عند التسليم", "returns": "المرتجعات", "total_orgs": "الموردون",
      "active_orgs": "نشط", "new_orgs": "جديد في الفترة", "suspended_orgs": "موقوف",
      "orders_period": "الطلبات في الفترة", "gmv": "إجمالي المبيعات", "fee_revenue": "إيراد الرسوم",
      "not_loaded": "القائمة لم تُحمّل.", "sign_in_failed": "فشل تسجيل الدخول.",
      "authenticator": "رمز المصادقة", "code_not_sent": "لم يُرسل الرمز.",
      "not_received": "لم يصل", "active": "نشط", "hidden": "مخفي", "retry": "إعادة المحاولة",
      "held": "محجوز", "releasable": "جاهز للإفراج", "pending_payout": "دفعة معلّقة",
    ],
  ]
}

struct DeskFact: Identifiable {
  let id: String
  let label: String
  let value: String
  let numeric: Bool
}

struct DeskRow: Identifiable {
  let id: String
  let title: String
  let subtitle: String
  let trailing: String
  let facts: [DeskFact]
}

enum DeskPhase { case loading, ready, notLoaded, failed }

enum OpsDeskSection: String, CaseIterable {
  case inbox, dashboard, sellers, catalog, orders, finance
  case buyers, bank, inquiries, dropship, owners, categories, applications, kyc, people, audit, security, support, installLinks, settings, monetization, health, account, serviceEvents, search
  func title(_ copy: OpsDeskCopy) -> String {
    switch self {
    case .inbox: return copy.t("ops_inbox")
    case .dashboard: return copy.t("dashboard")
    case .sellers: return copy.t("supporters")
    case .catalog: return copy.t("moderation")
    case .orders: return copy.t("orders")
    case .finance: return copy.t("finance")
    case .buyers: return copy.lang == .ckb ? "کڕیاران" : copy.lang == .ar ? "المشترون" : copy.lang == .bad ? "کڕیار" : "Buyers"
    case .bank: return copy.lang == .ckb ? "بانک" : copy.lang == .ar ? "البنك" : "Bank"
    case .inquiries: return copy.lang == .ckb ? "پرسیارەکان" : copy.lang == .ar ? "الاستفسارات" : "Inquiries"
    case .dropship: return copy.lang == .ckb ? "دروپشیپ" : "Dropship"
    case .owners: return copy.lang == .ckb ? "خاوەنەکان" : copy.lang == .ar ? "المالكون" : "Owners"
    case .categories: return copy.lang == .ckb ? "پۆلەکان" : copy.lang == .ar ? "الفئات" : "Categories"
    case .applications: return copy.lang == .ckb ? "داواکاریی فرۆشیار" : copy.lang == .ar ? "طلبات المورد" : "Supplier applications"
    case .kyc: return copy.lang == .ckb ? "پشکنینی بەڵگە" : copy.lang == .ar ? "مراجعة الوثائق" : "KYC review"
    case .people: return copy.lang == .ckb ? "خەڵک" : copy.lang == .ar ? "الأشخاص" : "People"
    case .audit: return copy.lang == .ckb ? "تۆماری چالاکی" : copy.lang == .ar ? "سجل النشاط" : "Audit log"
    case .security: return copy.lang == .ckb ? "ئاسایش" : copy.lang == .ar ? "الأمان" : "Security"
    case .support: return copy.lang == .ckb ? "بەستەری دێسک" : copy.lang == .ar ? "روابط الدعم" : "Support links"
    case .installLinks: return copy.lang == .ckb ? "بەستەری دامەزراندن" : copy.lang == .ar ? "روابط التثبيت" : "Install links"
    case .settings: return copy.lang == .ckb ? "ڕێکخستنەکان" : copy.lang == .ar ? "الإعدادات" : "Settings"
    case .monetization: return copy.lang == .ckb ? "داھات" : copy.lang == .ar ? "الإيراد" : "Monetization"
    case .health: return copy.lang == .ckb ? "تەندروستی سیستەم" : copy.lang == .ar ? "صحة النظام" : "Health"
    case .account: return copy.lang == .ckb ? "ھەژمار" : copy.lang == .ar ? "الحساب" : "Account"
    case .serviceEvents: return copy.lang == .ckb ? "ڕووداوەکانی خزمەت" : copy.lang == .ar ? "أحداث الخدمة" : "Service events"
    case .search: return copy.lang == .ckb ? "گەڕان" : copy.lang == .ar ? "بحث" : "Search"
    }
  }
}

enum OpsHttp {
  struct Reply { let code: Int; let json: Any? }
  static func send(path: String, method: String = "GET", query: [String: String] = [:], body: [String: Any]? = nil) async -> Reply {
    guard var parts = URLComponents(string: "https://api.lanicenter.com" + path) else {
      return Reply(code: 0, json: nil)
    }
    if !query.isEmpty {
      parts.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
    }
    guard let url = parts.url else { return Reply(code: 0, json: nil) }
    var request = URLRequest(url: url)
    request.httpMethod = method
    request.timeoutInterval = 45
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue(OpsDeskCopy.current().lang.rawValue, forHTTPHeaderField: "Accept-Language")
    if let bearer = OpsSession.bearer(), !bearer.isEmpty {
      request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
    }
    if let body {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = try? JSONSerialization.data(withJSONObject: body)
    }
    do {
      let (data, response) = try await URLSession.shared.data(for: request)
      let code = (response as? HTTPURLResponse)?.statusCode ?? 0
      let json = data.isEmpty ? nil : (try? JSONSerialization.jsonObject(with: data))
      return Reply(code: code, json: json)
    } catch {
      return Reply(code: 0, json: nil)
    }
  }

  /// Raw response body. Callers show an image or write a file. The bytes are not logged.
  static func bytes(path: String, query: [String: String] = [:]) async -> (Int, Data) {
    guard var parts = URLComponents(string: "https://api.lanicenter.com" + path) else { return (0, Data()) }
    if !query.isEmpty {
      parts.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
    }
    guard let url = parts.url else { return (0, Data()) }
    var request = URLRequest(url: url)
    request.timeoutInterval = 45
    request.setValue(OpsDeskCopy.current().lang.rawValue, forHTTPHeaderField: "Accept-Language")
    if let bearer = OpsSession.bearer(), !bearer.isEmpty {
      request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
    }
    do {
      let (data, response) = try await URLSession.shared.data(for: request)
      let code = (response as? HTTPURLResponse)?.statusCode ?? 0
      return (code, data)
    } catch {
      return (0, Data())
    }
  }

  /// Byte length only. The body is not logged or shown.
  static func byteCount(path: String) async -> (Int, Int) {
    guard let url = URL(string: "https://api.lanicenter.com" + path) else { return (0, 0) }
    var request = URLRequest(url: url)
    request.timeoutInterval = 45
    request.setValue(OpsDeskCopy.current().lang.rawValue, forHTTPHeaderField: "Accept-Language")
    if let bearer = OpsSession.bearer(), !bearer.isEmpty {
      request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
    }
    do {
      let (data, response) = try await URLSession.shared.data(for: request)
      let code = (response as? HTTPURLResponse)?.statusCode ?? 0
      return (code, data.count)
    } catch {
      return (0, 0)
    }
  }
}

func opsText(_ value: Any?) -> String {
  switch value {
  case let text as String: return text.trimmingCharacters(in: .whitespacesAndNewlines)
  case let number as NSNumber: return number.stringValue
  default: return ""
  }
}

func opsMap(_ value: Any?) -> [String: Any]? {
  value as? [String: Any]
}

func opsList(_ value: Any?) -> [[String: Any]] {
  (value as? [Any] ?? []).compactMap { $0 as? [String: Any] }
}

func opsGrouped(_ value: Any?) -> String {
  guard let number = value as? NSNumber else {
    let raw = opsText(value)
    guard let parsed = Double(raw) else { return "" }
    return OpsDeskFormat.decimal.string(from: NSNumber(value: parsed)) ?? raw
  }
  return OpsDeskFormat.decimal.string(from: number) ?? number.stringValue
}

func opsBool(_ value: Any?, default defaultValue: Bool) -> Bool {
  switch value {
  case let flag as Bool: return flag
  case let number as NSNumber: return number.boolValue
  default: return defaultValue
  }
}

func opsMoney(_ value: Any?) -> String {
  let grouped = opsGrouped(value)
  return grouped.isEmpty ? "" : grouped + " IQD"
}

private enum OpsDeskFormat {
  static let decimal: NumberFormatter = {
    let formatter = NumberFormatter()
    formatter.numberStyle = .decimal
    formatter.maximumFractionDigits = 0
    return formatter
  }()
}

private func opsSafeMessage(_ json: Any?, secret: String, fallback: String) -> String {
  guard let map = opsMap(json) else { return fallback }
  let message = opsText(map["error"])
  if message.isEmpty || message.count > 160 { return fallback }
  if !secret.isEmpty && message.localizedCaseInsensitiveContains(secret) { return fallback }
  return message
}

struct OpsRootView: View {
  @State private var signedIn = OpsSession.bearer() != nil
  private var copy: OpsDeskCopy { OpsDeskCopy.current() }

  var body: some View {
    Group {
      if signedIn {
        OpsDeskView {
          signedIn = false
        }
      } else {
        OpsLoginView {
          signedIn = true
        }
      }
    }
    .environment(\.layoutDirection, copy.rtl ? .rightToLeft : .leftToRight)
    .environment(\.colorScheme, .light)
  }
}

private struct OpsLoginView: View {
  var onSignedIn: () -> Void
  @State private var email = ""
  @State private var password = ""
  @State private var phone = ""
  @State private var code = ""
  @State private var totp = ""
  @State private var phoneMode = false
  @State private var otpSent = false
  @State private var needTotp = false
  @State private var mfaToken = ""
  @State private var busy = false
  @State private var error = ""
  private var copy: OpsDeskCopy { OpsDeskCopy.current() }

  var body: some View {
    ZStack {
      Color(red: 242 / 255, green: 242 / 255, blue: 247 / 255).ignoresSafeArea()
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          Text("Lani OPS")
            .font(.system(size: 28, weight: .bold))
            .foregroundStyle(Color(red: 225 / 255, green: 29 / 255, blue: 72 / 255))
          Text(copy.t("sign_in"))
            .font(.system(size: 20, weight: .semibold))
          Picker("", selection: $phoneMode) {
            Text(copy.t("password")).tag(false)
            Text(copy.t("phone")).tag(true)
          }
          .pickerStyle(.segmented)
          if phoneMode {
            field(copy.t("phone"), text: $phone, secure: false)
            if otpSent {
              field(copy.t("authenticator"), text: $code, secure: false)
            }
          } else {
            field(copy.t("email"), text: $email, secure: false)
            field(copy.t("password"), text: $password, secure: true)
          }
          if needTotp {
            field(copy.t("authenticator"), text: $totp, secure: false)
          }
          if !error.isEmpty {
            Text(error).foregroundStyle(Color(red: 225 / 255, green: 29 / 255, blue: 72 / 255))
          }
          Button(action: submit) {
            Text(copy.t("sign_in"))
              .font(.system(size: 16, weight: .semibold))
              .foregroundStyle(Color.white)
              .frame(maxWidth: .infinity)
              .padding(.vertical, 12)
          }
          .buttonStyle(.plain)
          .background(Color(red: 225 / 255, green: 29 / 255, blue: 72 / 255))
          .clipShape(Capsule())
          .disabled(busy)
          .opacity(busy ? 0.45 : 1)
        }
        .padding(24)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(20)
      }
    }
  }

  private func field(_ label: String, text: Binding<String>, secure: Bool) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(label).font(.system(size: 12, weight: .bold)).foregroundStyle(Color(red: 87 / 255, green: 83 / 255, blue: 78 / 255))
      Group {
        if secure {
          SecureField(label, text: text)
        } else {
          TextField(label, text: text)
            .textInputAutocapitalization(.never)
            .disableAutocorrection(true)
        }
      }
      .padding(12)
      .background(Color(red: 242 / 255, green: 242 / 255, blue: 247 / 255))
      .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
  }

  private func submit() {
    guard !busy else { return }
    busy = true
    error = ""
    let snapshotEmail = email
    let snapshotPassword = password
    let snapshotPhone = phone
    let snapshotCode = code
    let snapshotTotp = totp
    let snapshotMfa = mfaToken
    let usePhone = phoneMode
    let sent = otpSent
    let totpStep = needTotp
    Task {
      let outcome = await OpsAuth.submit(
        phoneMode: usePhone,
        otpSent: sent,
        needTotp: totpStep,
        email: snapshotEmail,
        password: snapshotPassword,
        phone: snapshotPhone,
        code: snapshotCode,
        totp: snapshotTotp,
        mfaToken: snapshotMfa
      )
      busy = false
      switch outcome {
      case .signedIn:
        onSignedIn()
      case .needPasswordTotp:
        needTotp = true
      case .otpSent:
        otpSent = true
      case .needMfa(let token):
        mfaToken = token
        needTotp = true
      case .failed(let message):
        error = message
      }
    }
  }
}

private enum OpsAuth {
  enum Outcome {
    case signedIn
    case needPasswordTotp
    case otpSent
    case needMfa(String)
    case failed(String)
  }

  static func submit(phoneMode: Bool, otpSent: Bool, needTotp: Bool, email: String, password: String, phone: String, code: String, totp: String, mfaToken: String) async -> Outcome {
    let copy = OpsDeskCopy.current()
    if phoneMode {
      if needTotp && !mfaToken.isEmpty {
        return await finishMfa(token: mfaToken, code: totp, fallback: copy.t("sign_in_failed"))
      }
      if otpSent {
        let reply = await OpsHttp.send(
          path: "/api/platform/auth/verify-login-otp",
          method: "POST",
          body: {
          var payload: [String: Any] = ["phone": phone, "code": code]
          if !totp.isEmpty { payload["totpCode"] = totp }
          return payload
        }()
        )
        return finishLogin(reply, secret: code, fallback: copy.t("sign_in_failed"))
      }
      let reply = await OpsHttp.send(
        path: "/api/platform/auth/send-login-otp",
        method: "POST",
        body: ["phoneNumber": phone, "phone": phone, "provider": "whatsapp", "app": "admin"]
      )
      if reply.code == 401 || reply.code == 403 { return .failed(copy.t("sign_in_failed")) }
      if !(200...299).contains(reply.code) { return .failed(copy.t("code_not_sent")) }
      return .otpSent
    }
    var body: [String: Any] = ["email": email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), "password": password]
    if needTotp && !totp.isEmpty { body["totpCode"] = totp }
    let reply = await OpsHttp.send(path: "/api/platform/login", method: "POST", body: body)
    return finishLogin(reply, secret: password, fallback: copy.t("sign_in_failed"))
  }

  private static func finishMfa(token: String, code: String, fallback: String) async -> Outcome {
    let reply = await OpsHttp.send(
      path: "/api/platform/auth/verify-login-mfa",
      method: "POST",
      body: ["mfaToken": token, "code": code]
    )
    return finishLogin(reply, secret: code, fallback: fallback)
  }

  private static func finishLogin(_ reply: OpsHttp.Reply, secret: String, fallback: String) -> Outcome {
    guard let map = opsMap(reply.json) else {
      return reply.code == 0 ? .failed(fallback) : .failed(fallback)
    }
    let status = opsText(map["status"])
    let challenge = opsText(map["challenge"])
    if status == "mfa_required" || challenge == "totp" {
      let mfa = opsText(map["mfaToken"])
      if mfa.isEmpty { return .needPasswordTotp }
      return .needMfa(mfa)
    }
    if !(200...299).contains(reply.code) {
      return .failed(opsSafeMessage(reply.json, secret: secret, fallback: fallback))
    }
    let token = opsText(map["token"])
    if token.isEmpty { return .failed(fallback) }
    OpsSession.remember(token)
    return .signedIn
  }
}

private struct OpsDeskView: View {
  var onSignOut: () -> Void
  @State private var section = OpsDeskSection.inbox
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  private var copy: OpsDeskCopy { OpsDeskCopy.current() }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack {
        Text(section.title(copy))
          .font(.system(size: 28, weight: .bold))
        Spacer()
        Button(copy.t("logout")) {
          Task {
            _ = await OpsHttp.send(path: "/api/platform/logout", method: "POST")
            OpsSession.clear()
            onSignOut()
          }
        }
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(Color(red: 225 / 255, green: 29 / 255, blue: 72 / 255))
      }
      .padding(.horizontal, 20)
      .padding(.top, 12)
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 8) {
          ForEach(OpsDeskSection.allCases, id: \.self) { item in
            let selected = item == section
            Button(item.title(copy)) { section = item }
              .font(.system(size: 13, weight: .semibold))
              .foregroundStyle(selected ? Color.white : Color(red: 28 / 255, green: 25 / 255, blue: 23 / 255))
              .padding(.horizontal, 12)
              .padding(.vertical, 8)
              .background(selected ? Color(red: 225 / 255, green: 29 / 255, blue: 72 / 255) : Color.white)
              .clipShape(Capsule())
          }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
      }
      Group {
        switch section {
        case .inbox: OpsInboxView()
        case .dashboard: OpsDashboardView()
        case .sellers: OpsSellersView()
        case .catalog: OpsCatalogView()
        case .orders: OpsOrdersView()
        case .finance: OpsFinanceView()
        default: OpsRestPage(section: section)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    .background(Color(red: 242 / 255, green: 242 / 255, blue: 247 / 255))
    .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.78), value: section)
  }
}

struct OpsSheet<Content: View>: View {
  let title: String
  let onClose: () -> Void
  @ViewBuilder var content: () -> Content
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    GeometryReader { geo in
      let width = min(440, max(280, geo.size.width - 24))
      ZStack(alignment: .trailing) {
        Color.black.opacity(0.12).ignoresSafeArea().onTapGesture(perform: onClose)
        HStack(spacing: 0) {
          Spacer(minLength: 0)
          VStack(alignment: .leading, spacing: 12) {
            HStack {
              Text(title).font(.system(size: 18, weight: .heavy)).frame(maxWidth: .infinity, alignment: .leading)
              Button(OpsDeskCopy.current().t("logout")) {}
                .hidden()
              Button(action: onClose) {
                Image(systemName: "xmark").foregroundStyle(Color(red: 225 / 255, green: 29 / 255, blue: 72 / 255))
              }
              .accessibilityLabel(OpsDeskCopy.current().t("all"))
            }
            ScrollView { content().frame(maxWidth: .infinity, alignment: .leading) }
          }
          .padding(20)
          .frame(width: width, height: geo.size.height)
          .background(Color.white)
        }
      }
    }
    .transition(.move(edge: OpsDeskCopy.current().rtl ? .leading : .trailing).combined(with: .opacity))
    .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.78), value: title)
  }
}

private struct OpsDashboardView: View {
  @State private var phase = DeskPhase.loading
  @State private var metrics: [DeskFact] = []
  @State private var rows: [DeskRow] = []
  private var copy: OpsDeskCopy { OpsDeskCopy.current() }

  var body: some View {
    OpsStateBody(phase: phase, empty: metrics.isEmpty && rows.isEmpty, onRetry: load) {
      ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], spacing: 8) {
          ForEach(metrics) { fact in
            VStack(alignment: .leading, spacing: 4) {
              Text(fact.label).font(.system(size: 12, weight: .bold)).foregroundStyle(Color(red: 87 / 255, green: 83 / 255, blue: 78 / 255))
              Text(fact.value).font(.system(size: 20, weight: .bold)).monospacedDigit()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
          }
        }
        .padding(.horizontal, 20)
        ForEach(rows) { row in
          VStack(alignment: .leading, spacing: 4) {
            Text(row.title).font(.system(size: 15, weight: .bold))
            if !row.trailing.isEmpty {
              Text(row.trailing).monospacedDigit().foregroundStyle(Color(red: 225 / 255, green: 29 / 255, blue: 72 / 255))
            }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(16)
          .background(Color.white)
          .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
          .padding(.horizontal, 20)
        }
      }
    }
    .task { load() }
  }

  private func load() {
    phase = .loading
    Task {
      let reply = await OpsHttp.send(path: "/api/platform/dashboard", query: ["days": "30"])
      if reply.code == 401 || reply.code == 403 { phase = .notLoaded; return }
      guard (200...299).contains(reply.code), let root = opsMap(reply.json) else { phase = .failed; return }
      let dash = opsMap(root["dashboard"]) ?? root
      var next: [DeskFact] = []
      func add(_ key: String, _ label: String, money: Bool = false) {
        let raw = dash[key]
        let text = money ? opsMoney(raw) : opsGrouped(raw)
        if text.isEmpty { return }
        next.append(DeskFact(id: key, label: label, value: text, numeric: true))
      }
      add("totalOrgs", copy.t("total_orgs"))
      add("activeOrgs", copy.t("active_orgs"))
      add("suspendedOrgs", copy.t("suspended_orgs"))
      add("newOrgs", copy.t("new_orgs"))
      add("ordersInPeriod", copy.t("orders_period"))
      add("gmvIqd", copy.t("gmv"), money: true)
      if let money = opsMap(dash["money"]) {
        func addMoney(_ key: String, _ label: String, isMoney: Bool) {
          let text = isMoney ? opsMoney(money[key]) : opsGrouped(money[key])
          if text.isEmpty { return }
          next.append(DeskFact(id: "money." + key, label: label, value: text, numeric: true))
        }
        addMoney("heldNetIqd", copy.t("held"), isMoney: true)
        addMoney("heldCount", copy.t("held"), isMoney: false)
        addMoney("releasableNetIqd", copy.t("releasable"), isMoney: true)
        addMoney("feeRevenueIqd", copy.t("fee_revenue"), isMoney: true)
        addMoney("pendingPayoutIqd", copy.t("pending_payout"), isMoney: true)
      }
      let queues = await OpsHttp.send(path: "/api/platform/queues")
      if (200...299).contains(queues.code) {
        let bag = opsMap(queues.json)
        let inner = opsMap(bag?["queues"]) ?? bag ?? [:]
        next.append(contentsOf: opsScalarFacts(inner, prefix: "queues"))
      }
      let sellers = opsList(dash["topSellers"]).compactMap { item -> DeskRow? in
        let name = opsText(item["name"]).isEmpty ? opsText(item["sellerName"]) : opsText(item["name"])
        let id = opsText(item["id"]).isEmpty ? name : opsText(item["id"])
        if name.isEmpty && id.isEmpty { return nil }
        let gmv = opsMoney(item["gmvIqd"])
        return DeskRow(id: id.isEmpty ? name : id, title: name.isEmpty ? id : name, subtitle: "", trailing: gmv, facts: [])
      }
      metrics = next
      rows = sellers
      phase = .ready
    }
  }
}

private struct OpsSellersView: View {
  @State private var phase = DeskPhase.loading
  @State private var rows: [DeskRow] = []
  @State private var query = ""
  @State private var verifiedOnly = false
  @State private var selected: DeskRow?
  @State private var busy = false
  @State private var note = ""
  @State private var draft = ""
  private var copy: OpsDeskCopy { OpsDeskCopy.current() }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
    TextField(copy.lang == .ckb ? "ئیمەیڵ|وشە|ناو" : "email|password|name", text: $draft)
      .padding(12)
      .background(Color.white)
      .clipShape(Capsule())
      .padding(.horizontal, 20)
    OpsListChrome(query: $query, onSearch: load, phase: phase, rows: shown, onRetry: load, selected: $selected, note: note) { row in
      VStack(alignment: .leading, spacing: 8) {
        Button(copy.t("verified")) { toggleVerified(row) }
        Button(copy.lang == .ckb ? "ئەندامی تیم" : "Add team") { addTeam(row) }
        Button(copy.lang == .ckb ? "پارەدان" : "Payout") { sellerPayout(row) }
        Button(copy.lang == .ckb ? "بەردانی حساب" : "Release settlement") { sellerRelease(row) }
        Button(copy.lang == .ckb ? "ڕێکخستنی فرۆشگا" : "Save store") { saveStore(row) }
      }
      .disabled(busy)
    }
    .safeAreaInset(edge: .top, spacing: 0) {
      Toggle(copy.t("verified"), isOn: $verifiedOnly)
        .font(.system(size: 13, weight: .semibold))
        .tint(Color(red: 225 / 255, green: 29 / 255, blue: 72 / 255))
        .padding(.horizontal, 20)
        .padding(.bottom, 4)
    }
    .task { load() }
    .onChange(of: selected?.id) { id in
      guard let id else { return }
      let real = id.split(separator: ":").last.map(String.init) ?? id
      Task {
        let extra = await opsEnrichSeller(real)
        if selected?.id == id {
          if let row = selected {
            selected = DeskRow(id: row.id, title: row.title, subtitle: row.subtitle, trailing: row.trailing, facts: row.facts + extra)
          }
        }
      }
    }
    }
  }

  private var shown: [DeskRow] {
    verifiedOnly ? rows.filter { $0.facts.contains { $0.id == "verified" && $0.value == "true" } } : rows
  }

  private func parts() -> [String] {
    draft.split(separator: "|").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
  }

  private func addTeam(_ row: DeskRow) {
    let bits = parts()
    guard bits.count >= 2, !busy else { note = copy.t("sign_in_failed"); return }
    busy = true
    Task {
      let reply = await OpsHttp.send(path: "/api/platform/organizations/\(row.id)/owners", method: "POST", body: [
        "email": bits[0], "password": bits[1], "name": bits.count > 2 ? bits[2] : "Owner", "storeRole": "OWNER",
      ])
      busy = false
      note = (200...299).contains(reply.code) ? "" : copy.t("sign_in_failed")
    }
  }

  private func sellerPayout(_ row: DeskRow) {
    let bits = parts()
    guard let amount = Int(bits.first ?? ""), amount > 0, !busy else { note = copy.t("sign_in_failed"); return }
    busy = true
    Task {
      let reply = await OpsHttp.send(path: "/api/platform/payouts", method: "POST", body: ["sellerId": row.id, "amountIqd": amount, "provider": "manual"])
      busy = false
      note = (200...299).contains(reply.code) ? "" : copy.t("sign_in_failed")
    }
  }

  private func sellerRelease(_ row: DeskRow) {
    let typed = parts().count == 1 ? parts()[0] : ""
    let id = row.facts.first { $0.id.contains("settlement") }?.value ?? typed
    guard !id.isEmpty, !busy else { note = copy.t("sign_in_failed"); return }
    busy = true
    Task {
      let reply = await OpsHttp.send(path: "/api/platform/settlements/\(id)/release", method: "POST")
      busy = false
      note = (200...299).contains(reply.code) ? "" : copy.t("sign_in_failed")
    }
  }

  private func saveStore(_ row: DeskRow) {
    let bits = parts()
    guard bits.count >= 2, !busy else { note = copy.t("sign_in_failed"); return }
    busy = true
    Task {
      let reply = await OpsHttp.send(path: "/api/platform/organizations/\(row.id)/store-settings", method: "POST", body: [
        "settings": ["companyName": bits[0], "sysSupportPhone": bits[1], "publicVerified": "true"],
        "verified": true,
      ])
      busy = false
      note = (200...299).contains(reply.code) ? "" : copy.t("sign_in_failed")
    }
  }

  private func load() {
    phase = .loading
    Task {
      var queryItems = ["page": "1", "pageSize": "50"]
      let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
      if !q.isEmpty { queryItems["q"] = q }
      let reply = await OpsHttp.send(path: "/api/platform/organizations", query: queryItems)
      if reply.code == 401 || reply.code == 403 { phase = .notLoaded; rows = []; return }
      guard (200...299).contains(reply.code), let root = opsMap(reply.json) else { phase = .failed; rows = []; return }
      let list = opsList(root["organizations"]).isEmpty ? opsList(root["items"]) : opsList(root["organizations"])
      rows = list.compactMap(sellerRow)
      phase = .ready
    }
  }

  private func sellerRow(_ item: [String: Any]) -> DeskRow? {
    let id = opsText(item["id"])
    if id.isEmpty { return nil }
    let name = opsText(item["name"])
    let verified = opsBool(item["verified"], default: false)
    let facts = [
      DeskFact(id: "verified", label: copy.t("verified"), value: verified ? "true" : "false", numeric: false),
      DeskFact(id: "phone", label: copy.t("phone"), value: opsText(item["phone"]), numeric: true),
      DeskFact(id: "type", label: copy.t("status"), value: opsText(item["businessType"]), numeric: false),
      DeskFact(id: "products", label: copy.t("moderation"), value: opsGrouped(item["products"]), numeric: true),
      DeskFact(id: "orders", label: copy.t("orders"), value: opsGrouped(item["orders"]), numeric: true),
    ].filter { !$0.value.isEmpty }
    let subtitle = [opsText(item["publicId"]), opsText(item["businessType"]), verified ? copy.t("verified") : ""]
      .filter { !$0.isEmpty }.joined(separator: " · ")
    return DeskRow(id: id, title: name.isEmpty ? id : name, subtitle: subtitle, trailing: opsBool(item["isActive"], default: true) ? copy.t("active") : copy.t("suspended_orgs"), facts: facts)
  }

  private func toggleVerified(_ row: DeskRow) {
    let current = row.facts.first { $0.id == "verified" }?.value == "true"
    guard !busy else { return }
    busy = true
    note = ""
    Task {
      let reply = await OpsHttp.send(path: "/api/platform/suppliers/\(row.id)/flags", method: "POST", body: ["verified": !current])
      busy = false
      if reply.code == 401 || reply.code == 403 { phase = .notLoaded; return }
      if !(200...299).contains(reply.code) { note = copy.t("sign_in_failed"); return }
      load()
    }
  }
}

private struct OpsCatalogView: View {
  @State private var phase = DeskPhase.loading
  @State private var rows: [DeskRow] = []
  @State private var query = ""
  @State private var selected: DeskRow?
  @State private var busy = false
  @State private var note = ""
  private var copy: OpsDeskCopy { OpsDeskCopy.current() }

  var body: some View {
    OpsListChrome(query: $query, onSearch: load, phase: phase, rows: rows, onRetry: load, selected: $selected, note: note) { row in
      let hidden = row.trailing == copy.t("hidden")
      Button(hidden ? copy.t("unhide") : copy.t("hide")) { setHidden(row, hide: !hidden) }
        .disabled(busy)
    }
    .task { load() }
  }

  private func load() {
    phase = .loading
    Task {
      var queryItems = ["page": "1", "pageSize": "40"]
      let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
      if !q.isEmpty { queryItems["q"] = q }
      let reply = await OpsHttp.send(path: "/api/platform/products", query: queryItems)
      if reply.code == 401 || reply.code == 403 { phase = .notLoaded; rows = []; return }
      guard (200...299).contains(reply.code), let root = opsMap(reply.json) else { phase = .failed; rows = []; return }
      rows = opsList(root["items"]).compactMap(productRow)
      phase = .ready
    }
  }

  private func productRow(_ item: [String: Any]) -> DeskRow? {
    let id = opsText(item["id"])
    if id.isEmpty { return nil }
    let name = [opsText(item["nameCkb"]), opsText(item["nameEn"]), opsText(item["brand"])].first { !$0.isEmpty } ?? id
    let seller = opsText(item["sellerName"]).isEmpty ? opsText(item["sellerId"]) : opsText(item["sellerName"])
    let available = opsBool(item["isAvailable"], default: true)
    let price = opsMoney(item["priceIqd"]).isEmpty ? opsMoney(item["minPriceIqd"]) : opsMoney(item["priceIqd"])
    var facts = [
      DeskFact(id: "seller", label: copy.t("supporters"), value: seller, numeric: false),
      DeskFact(id: "price", label: "IQD", value: price, numeric: true),
    ].filter { !$0.value.isEmpty }
    if facts.isEmpty { facts = [] }
    return DeskRow(id: id, title: name, subtitle: seller, trailing: available ? copy.t("active") : copy.t("hidden"), facts: facts)
  }

  private func setHidden(_ row: DeskRow, hide: Bool) {
    guard !busy else { return }
    busy = true
    Task {
      let reply = await OpsHttp.send(path: "/api/platform/products/\(row.id)/hide", method: "POST", body: ["hide": hide])
      busy = false
      if reply.code == 401 || reply.code == 403 { phase = .notLoaded; return }
      if !(200...299).contains(reply.code) { note = copy.t("sign_in_failed"); return }
      load()
    }
  }
}

private struct OpsOrdersView: View {
  @State private var phase = DeskPhase.loading
  @State private var rows: [DeskRow] = []
  @State private var query = ""
  @State private var status = ""
  @State private var queue = ""
  @State private var selected: DeskRow?
  @State private var busy = false
  @State private var note = ""
  @State private var draft = ""
  private var copy: OpsDeskCopy { OpsDeskCopy.current() }
  private let statuses = ["", "PENDING", "AWAITING_PAYMENT", "PROCESSING", "DISPATCHED", "DELIVERED", "RETURNED", "FAILED"]
  private var queues: [(String, String)] {
    [("", copy.t("all")), ("stuck_payment", copy.t("stuck_payment")), ("undelivered", copy.t("undelivered")), ("cod_risk", copy.t("cod_risk")), ("returns", copy.t("returns"))]
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      ScrollView(.horizontal, showsIndicators: false) {
        HStack {
          ForEach(queues, id: \.0) { item in
            Button(item.1) { queue = item.0; load() }
              .font(.system(size: 13, weight: .semibold))
              .padding(.horizontal, 10)
              .padding(.vertical, 6)
              .background(queue == item.0 ? Color(red: 225 / 255, green: 29 / 255, blue: 72 / 255) : Color.white)
              .foregroundStyle(queue == item.0 ? Color.white : Color.black)
              .clipShape(Capsule())
          }
        }
      }
      .padding(.horizontal, 20)
      TextField(copy.lang == .ckb ? "ھۆکار" : "Reason", text: $draft)
        .padding(12)
        .background(Color.white)
        .clipShape(Capsule())
        .padding(.horizontal, 20)
      OpsListChrome(query: $query, onSearch: load, phase: phase, rows: rows, onRetry: load, selected: $selected, note: note) { row in
        VStack(alignment: .leading, spacing: 8) {
          Button(copy.t("not_received")) { flag(row) }
          Button(copy.lang == .ckb ? "تێبینی" : "Note") { orderAct(row, "note") }
          Button(copy.lang == .ckb ? "پارەدانی نائاسایی" : "Payment exception") { orderAct(row, "payment_exception") }
          Button(copy.lang == .ckb ? "گەڕاندنەوە" : "Mark return") { orderAct(row, "mark_return") }
          Button(copy.lang == .ckb ? "ھەڵوەشاندنەوە" : "Force cancel") { orderAct(row, "force_cancel") }
          Button(copy.lang == .ckb ? "سڕینەوەی داواکاری" : "Delete order") { orderAct(row, "delete") }
          Button(copy.lang == .ckb ? "ڕاگرتنی کڕیار" : "Ban buyer") { banBuyer(row) }
          Button(copy.lang == .ckb ? "ڕاگرتنی فرۆشیار" : "Block supplier") { blockSeller(row) }
          Button(copy.lang == .ckb ? "شاردنەوەی کاڵا" : "Hide line") { hideLine(row) }
        }
        .disabled(busy)
      }
    }
    .task { load() }
    .onChange(of: selected?.id) { id in
      guard let id else { return }
      Task { await loadOrderDetail(id) }
    }
  }

  private func load() {
    phase = .loading
    Task {
      var queryItems = ["page": "1", "pageSize": "40"]
      let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
      if !q.isEmpty { queryItems["q"] = q }
      if !status.isEmpty { queryItems["status"] = status }
      if !queue.isEmpty { queryItems["filter"] = queue }
      let reply = await OpsHttp.send(path: "/api/platform/orders", query: queryItems)
      if reply.code == 401 || reply.code == 403 { phase = .notLoaded; rows = []; return }
      guard (200...299).contains(reply.code), let root = opsMap(reply.json) else { phase = .failed; rows = []; return }
      rows = opsList(root["items"]).compactMap(orderRow)
      phase = .ready
    }
  }

  private func orderRow(_ item: [String: Any]) -> DeskRow? {
    let id = opsText(item["id"])
    if id.isEmpty { return nil }
    let customer = opsText(item["customerName"])
    let seller = opsText(item["sellerName"])
    let statusText = opsText(item["status"])
    let pay = [opsText(item["paymentMethod"]), opsText(item["paymentStatus"])].filter { !$0.isEmpty }.joined(separator: " · ")
    let total = opsMoney(item["totalIqd"])
    let facts = [
      DeskFact(id: "seller", label: copy.t("supporters"), value: seller, numeric: false),
      DeskFact(id: "status", label: copy.t("status"), value: statusText, numeric: false),
      DeskFact(id: "pay", label: copy.t("queues"), value: pay, numeric: false),
      DeskFact(id: "total", label: "IQD", value: total, numeric: true),
    ].filter { !$0.value.isEmpty }
    return DeskRow(id: id, title: customer.isEmpty ? id : customer, subtitle: [seller, statusText].filter { !$0.isEmpty }.joined(separator: " · "), trailing: total, facts: facts)
  }

  private func fact(_ row: DeskRow, _ id: String) -> String {
    row.facts.first { $0.id == id }?.value ?? ""
  }

  private func loadOrderDetail(_ id: String) async {
    let reply = await OpsHttp.send(path: "/api/platform/orders/\(id)")
    guard (200...299).contains(reply.code), let root = opsMap(reply.json), let row = selected, row.id == id else { return }
    let order = opsMap(root["order"]) ?? root
    let buyerId = opsText(opsMap(order["buyer"])?["id"])
    let sellerId = opsText(opsMap(order["seller"])?["id"])
    let productId = opsList(order["lines"]).compactMap { line -> String? in
      let direct = opsText(line["productId"])
      if !direct.isEmpty { return direct }
      let nested = opsText(opsMap(line["product"])?["id"])
      return nested.isEmpty ? nil : nested
    }.first ?? ""
    var facts = row.facts
    if !buyerId.isEmpty { facts.append(DeskFact(id: "buyerId", label: "buyerId", value: buyerId, numeric: true)) }
    if !sellerId.isEmpty { facts.append(DeskFact(id: "sellerId", label: "sellerId", value: sellerId, numeric: true)) }
    if !productId.isEmpty { facts.append(DeskFact(id: "productId", label: "productId", value: productId, numeric: true)) }
    selected = DeskRow(id: row.id, title: row.title, subtitle: row.subtitle, trailing: row.trailing, facts: facts)
  }

  private func banBuyer(_ row: DeskRow) {
    let id = fact(row, "buyerId")
    let reason = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !id.isEmpty, !reason.isEmpty, !busy else { note = copy.t("sign_in_failed"); return }
    busy = true
    Task {
      let reply = await OpsHttp.send(path: "/api/platform/buyers/\(id)/active", method: "POST", body: ["isActive": false, "reason": reason])
      busy = false
      note = (200...299).contains(reply.code) ? "" : copy.t("sign_in_failed")
    }
  }

  private func blockSeller(_ row: DeskRow) {
    let id = fact(row, "sellerId")
    let reason = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !id.isEmpty, !reason.isEmpty, !busy else { note = copy.t("sign_in_failed"); return }
    busy = true
    Task {
      let reply = await OpsHttp.send(path: "/api/platform/organizations/\(id)/active", method: "POST", body: ["isActive": false, "reason": reason])
      busy = false
      note = (200...299).contains(reply.code) ? "" : copy.t("sign_in_failed")
    }
  }

  private func hideLine(_ row: DeskRow) {
    let id = fact(row, "productId")
    guard !id.isEmpty, !busy else { note = copy.t("sign_in_failed"); return }
    busy = true
    Task {
      let reply = await OpsHttp.send(path: "/api/platform/products/\(id)/hide", method: "POST", body: ["hide": true])
      busy = false
      note = (200...299).contains(reply.code) ? "" : copy.t("sign_in_failed")
    }
  }

  private func orderAct(_ row: DeskRow, _ action: String) {
    guard !busy else { return }
    busy = true
    Task {
      let reply = await OpsHttp.send(path: "/api/platform/orders/\(row.id)/action", method: "POST", body: ["action": action])
      busy = false
      if reply.code == 401 || reply.code == 403 { phase = .notLoaded; return }
      note = (200...299).contains(reply.code) ? "" : copy.t("sign_in_failed")
      if (200...299).contains(reply.code) { load() }
    }
  }

  private func flag(_ row: DeskRow) {
    guard !busy else { return }
    busy = true
    Task {
      let reply = await OpsHttp.send(path: "/api/platform/orders/\(row.id)/not-received", method: "POST")
      busy = false
      if reply.code == 401 || reply.code == 403 { phase = .notLoaded; return }
      note = (200...299).contains(reply.code) ? "" : copy.t("sign_in_failed")
    }
  }
}

private struct OpsFinanceView: View {
  @State private var phase = DeskPhase.loading
  @State private var metrics: [DeskFact] = []
  @State private var rows: [DeskRow] = []
  @State private var selected: DeskRow?
  @State private var draft = ""
  @State private var busy = false
  @State private var note = ""
  private var copy: OpsDeskCopy { OpsDeskCopy.current() }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      TextField(copy.lang == .ckb ? "فرۆشیار|بڕ" : "seller|amount", text: $draft)
        .padding(12)
        .background(Color.white)
        .clipShape(Capsule())
        .padding(.horizontal, 20)
      HStack {
        Button(copy.lang == .ckb ? "بەردانی ئامادە" : "Release ready") { bulkRelease() }.disabled(busy)
        Button(copy.lang == .ckb ? "پارەدان دروست بکە" : "Create payout") { createPayout() }.disabled(busy)
      }
      .padding(.horizontal, 20)
      if !note.isEmpty {
        Text(note).foregroundStyle(Color(red: 225 / 255, green: 29 / 255, blue: 72 / 255)).padding(.horizontal, 20)
      }
    OpsStateBody(phase: phase, empty: metrics.isEmpty && rows.isEmpty, onRetry: load) {
      ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], spacing: 8) {
          ForEach(metrics) { fact in
            VStack(alignment: .leading, spacing: 4) {
              Text(fact.label).font(.system(size: 12, weight: .bold)).foregroundStyle(Color(red: 87 / 255, green: 83 / 255, blue: 78 / 255))
              Text(fact.value).font(.system(size: 18, weight: .bold)).monospacedDigit()
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
          }
        }
        .padding(.horizontal, 20)
        ForEach(rows) { row in
          Button { selected = row } label: {
            VStack(alignment: .leading) {
              Text(row.title).font(.system(size: 15, weight: .bold)).foregroundStyle(Color(red: 28 / 255, green: 25 / 255, blue: 23 / 255))
              Text(row.subtitle).font(.system(size: 12)).foregroundStyle(Color(red: 87 / 255, green: 83 / 255, blue: 78 / 255))
              if !row.trailing.isEmpty { Text(row.trailing).monospacedDigit() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
          }
          .buttonStyle(.plain)
          .padding(.horizontal, 20)
        }
      }
    }
    .overlay {
      if let selected {
        OpsSheet(title: selected.title, onClose: { self.selected = nil }) {
          ForEach(selected.facts) { fact in
            VStack(alignment: .leading, spacing: 2) {
              Text(fact.label).font(.system(size: 12, weight: .bold)).foregroundStyle(Color(red: 87 / 255, green: 83 / 255, blue: 78 / 255))
              Text(fact.value).monospacedDigit()
            }
            .padding(.bottom, 8)
          }
          if selected.id.hasPrefix("s-") {
            Button(copy.lang == .ckb ? "بەردان" : "Release") { releaseOne(selected) }.disabled(busy)
          }
          if selected.id.hasPrefix("p-") {
            Button(copy.lang == .ckb ? "پارە درا" : "Mark paid") { markPaid(selected) }.disabled(busy)
          }
        }
      }
    }
    .task { load() }
    }
  }

  private func load() {
    phase = .loading
    Task {
      let summary = await OpsHttp.send(path: "/api/platform/finance/summary")
      let settlements = await OpsHttp.send(path: "/api/platform/settlements", query: ["page": "1", "pageSize": "40", "status": "OPEN"])
      let payouts = await OpsHttp.send(path: "/api/platform/payouts")
      if summary.code == 401 || summary.code == 403 { phase = .notLoaded; return }
      guard (200...299).contains(summary.code), let sum = opsMap(summary.json) else { phase = .failed; return }
      var next: [DeskFact] = []
      func add(_ key: String, _ label: String, money: Bool) {
        let text = money ? opsMoney(sum[key]) : opsGrouped(sum[key])
        if text.isEmpty { return }
        next.append(DeskFact(id: key, label: label, value: text, numeric: true))
      }
      add("heldNetIqd", copy.t("held"), money: true)
      add("heldCount", copy.t("held"), money: false)
      add("releasableNetIqd", copy.t("releasable"), money: true)
      add("releasableCount", copy.t("releasable"), money: false)
      add("feeRevenueIqd", copy.t("fee_revenue"), money: true)
      add("pendingPayoutIqd", copy.t("pending_payout"), money: true)
      add("pendingPayoutCount", copy.t("pending_payout"), money: false)
      metrics = next
      var list: [DeskRow] = []
      let releasable = await OpsHttp.send(path: "/api/platform/settlements", query: ["page": "1", "pageSize": "40", "status": "RELEASABLE"])
      if (200...299).contains(settlements.code), let root = opsMap(settlements.json) {
        list += opsList(root["items"]).compactMap { item in
          let id = opsText(item["id"])
          if id.isEmpty { return nil }
          let net = opsMoney(item["netIqd"]).isEmpty ? opsMoney(item["amountIqd"]) : opsMoney(item["netIqd"])
          return DeskRow(id: "s-" + id, title: opsText(item["sellerName"]).isEmpty ? id : opsText(item["sellerName"]), subtitle: opsText(item["status"]), trailing: net, facts: [
            DeskFact(id: "id", label: "id", value: id, numeric: true),
            DeskFact(id: "net", label: "IQD", value: net, numeric: true),
          ].filter { !$0.value.isEmpty })
        }
      }
      if (200...299).contains(releasable.code), let root = opsMap(releasable.json) {
        let seen = Set(list.map(\.id))
        list += opsList(root["items"]).compactMap { item in
          let id = opsText(item["id"])
          if id.isEmpty || seen.contains("s-" + id) { return nil }
          let net = opsMoney(item["netIqd"]).isEmpty ? opsMoney(item["amountIqd"]) : opsMoney(item["netIqd"])
          return DeskRow(id: "s-" + id, title: opsText(item["sellerName"]).isEmpty ? id : opsText(item["sellerName"]), subtitle: "RELEASABLE", trailing: net, facts: [
            DeskFact(id: "id", label: "id", value: id, numeric: true),
            DeskFact(id: "net", label: "IQD", value: net, numeric: true),
          ].filter { !$0.value.isEmpty })
        }
      }
      if (200...299).contains(payouts.code), let root = opsMap(payouts.json) {
        list += opsList(root["items"]).compactMap { item in
          let status = opsText(item["status"])
          if status != "PENDING" && status != "PROCESSING" { return nil }
          let id = opsText(item["id"])
          if id.isEmpty { return nil }
          let amount = opsMoney(item["amountIqd"])
          return DeskRow(id: "p-" + id, title: id, subtitle: status, trailing: amount, facts: [
            DeskFact(id: "amount", label: "IQD", value: amount, numeric: true),
            DeskFact(id: "status", label: copy.t("status"), value: status, numeric: false),
          ].filter { !$0.value.isEmpty })
        }
      }
      let ledger = await OpsHttp.send(path: "/api/platform/ledger", query: ["page": "1", "pageSize": "40"])
      if (200...299).contains(ledger.code), let root = opsMap(ledger.json) {
        list += opsList(root["items"]).compactMap { item in
          let id = opsText(item["id"])
          if id.isEmpty { return nil }
          let amount = opsMoney(item["amountIqd"]).isEmpty ? opsGrouped(item["amountIqd"]) : opsMoney(item["amountIqd"])
          return DeskRow(id: "l-" + id, title: opsText(item["accountType"]).isEmpty ? id : opsText(item["accountType"]), subtitle: opsText(item["sellerId"]), trailing: amount, facts: opsScalarFacts(item, prefix: ""))
        }
      }
      rows = list
      phase = .ready
    }
  }

  private func realFinanceId(_ row: DeskRow) -> String {
    if row.id.hasPrefix("s-") || row.id.hasPrefix("p-") || row.id.hasPrefix("l-") {
      return String(row.id.dropFirst(2))
    }
    return ""
  }

  private func bulkRelease() {
    let ids = rows.filter { $0.id.hasPrefix("s-") && $0.subtitle == "RELEASABLE" }.map { realFinanceId($0) }.filter { !$0.isEmpty }
    guard !ids.isEmpty, !busy else { note = copy.t("empty"); return }
    busy = true
    Task {
      let reply = await OpsHttp.send(path: "/api/platform/settlements/bulk-release", method: "POST", body: ["ids": ids])
      busy = false
      note = (200...299).contains(reply.code) ? "" : copy.t("sign_in_failed")
      if (200...299).contains(reply.code) { load() }
    }
  }

  private func createPayout() {
    let parts = draft.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    guard parts.count >= 2, let amount = Int(parts[1]), amount > 0, !busy else { note = copy.t("sign_in_failed"); return }
    busy = true
    Task {
      var body: [String: Any] = ["sellerId": parts[0], "amountIqd": amount, "provider": "manual"]
      if parts.count >= 3 { body["note"] = parts[2] }
      let reply = await OpsHttp.send(path: "/api/platform/payouts", method: "POST", body: body)
      busy = false
      note = (200...299).contains(reply.code) ? "" : copy.t("sign_in_failed")
      if (200...299).contains(reply.code) { load() }
    }
  }

  private func releaseOne(_ row: DeskRow) {
    let id = realFinanceId(row)
    guard !id.isEmpty, !busy else { return }
    busy = true
    Task {
      let reply = await OpsHttp.send(path: "/api/platform/settlements/\(id)/release", method: "POST")
      busy = false
      note = (200...299).contains(reply.code) ? "" : copy.t("sign_in_failed")
      if (200...299).contains(reply.code) { load() }
    }
  }

  private func markPaid(_ row: DeskRow) {
    let id = realFinanceId(row)
    guard !id.isEmpty, !busy else { return }
    busy = true
    Task {
      let reply = await OpsHttp.send(path: "/api/platform/payouts/\(id)/mark-paid", method: "POST", body: [:])
      busy = false
      note = (200...299).contains(reply.code) ? "" : copy.t("sign_in_failed")
      if (200...299).contains(reply.code) { load() }
    }
  }
}

private struct OpsListChrome<Actions: View>: View {
  @Binding var query: String
  var onSearch: () -> Void
  var phase: DeskPhase
  var rows: [DeskRow]
  var onRetry: () -> Void
  @Binding var selected: DeskRow?
  var note: String
  @ViewBuilder var actions: (DeskRow) -> Actions
  private var copy: OpsDeskCopy { OpsDeskCopy.current() }

  var body: some View {
    ZStack {
      VStack(spacing: 8) {
        HStack {
          TextField(copy.t("search"), text: $query)
            .textInputAutocapitalization(.never)
            .padding(12)
            .background(Color.white)
            .clipShape(Capsule())
            .onSubmit(onSearch)
          Button(copy.t("search"), action: onSearch)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color(red: 225 / 255, green: 29 / 255, blue: 72 / 255))
            .clipShape(Capsule())
        }
        .padding(.horizontal, 20)
        OpsStateBody(phase: phase, empty: rows.isEmpty, onRetry: onRetry) {
          ScrollView {
            LazyVStack(spacing: 8) {
              ForEach(rows) { row in
                Button { selected = row } label: {
                  HStack {
                    VStack(alignment: .leading, spacing: 4) {
                      Text(row.title).font(.system(size: 15, weight: .bold)).foregroundStyle(Color(red: 28 / 255, green: 25 / 255, blue: 23 / 255))
                      if !row.subtitle.isEmpty {
                        Text(row.subtitle).font(.system(size: 12)).foregroundStyle(Color(red: 87 / 255, green: 83 / 255, blue: 78 / 255))
                      }
                    }
                    Spacer()
                    if !row.trailing.isEmpty {
                      Text(row.trailing).font(.system(size: 13, weight: .semibold)).monospacedDigit().foregroundStyle(Color(red: 225 / 255, green: 29 / 255, blue: 72 / 255))
                    }
                  }
                  .padding(16)
                  .frame(maxWidth: .infinity, alignment: .leading)
                  .background(Color.white)
                  .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
              }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
          }
        }
      }
      if let selected {
        OpsSheet(title: selected.title, onClose: { self.selected = nil }) {
          if !selected.subtitle.isEmpty { Text(selected.subtitle) }
          ForEach(selected.facts) { fact in
            VStack(alignment: .leading, spacing: 2) {
              Text(fact.label).font(.system(size: 12, weight: .bold)).foregroundStyle(Color(red: 87 / 255, green: 83 / 255, blue: 78 / 255))
              Text(fact.value).monospacedDigit()
            }
          }
          actions(selected)
          if !note.isEmpty {
            Text(note).foregroundStyle(Color(red: 225 / 255, green: 29 / 255, blue: 72 / 255))
          }
        }
      }
    }
  }
}

private struct OpsStateBody<Content: View>: View {
  var phase: DeskPhase
  var empty: Bool
  var onRetry: () -> Void
  @ViewBuilder var content: () -> Content
  private var copy: OpsDeskCopy { OpsDeskCopy.current() }

  var body: some View {
    switch phase {
    case .loading:
      ProgressView().tint(Color(red: 225 / 255, green: 29 / 255, blue: 72 / 255)).frame(maxWidth: .infinity, maxHeight: .infinity)
    case .notLoaded:
      Text(copy.t("not_loaded")).padding(20)
    case .failed:
      VStack(alignment: .leading, spacing: 12) {
        Text(copy.t("not_loaded"))
        Button(copy.t("retry"), action: onRetry)
      }
      .padding(20)
    case .ready:
      if empty {
        Text(copy.t("empty")).padding(20)
      } else {
        content()
      }
    }
  }
}
