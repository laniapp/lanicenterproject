import SwiftUI
import UIKit

struct LaniBack: View {
  @EnvironmentObject private var model: LaniSupplierModel
  var title: String

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Button(model.t("nav_dashboard")) { model.flow = "hub" }
        .font(.system(size: 15, weight: .bold))
        .foregroundStyle(LaniColor.emerald)
      Text(title)
        .font(.system(size: 28, weight: .bold))
        .foregroundStyle(LaniColor.ink)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 16)
    .padding(.top, 12)
  }
}

struct LaniLoginView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @State private var identifier = ""
  @State private var password = ""
  @State private var phone = ""
  @State private var code = ""
  @State private var challenge = ""
  @State private var step = "password"
  @State private var busy = false
  @State private var errorKey = ""

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        LaniBack(title: model.t("sign_in"))
        if !errorKey.isEmpty {
          Text(model.t(errorKey))
            .foregroundStyle(LaniColor.danger)
            .padding(.horizontal, 16)
        }
        if step == "password" {
          field(model.t("identifier"), text: $identifier)
          field(model.t("password"), text: $password)
          Button(model.t("sign_in")) { Task { await passwordLogin() } }
            .buttonStyle(LaniEmeraldButtonStyle())
            .disabled(busy)
            .padding(.horizontal, 16)
          field(model.t("phone"), text: $phone)
          Button(model.t("send_code")) { Task { await sendOtp() } }
            .buttonStyle(LaniEmeraldButtonStyle())
            .disabled(busy)
            .padding(.horizontal, 16)
        } else {
          field(model.t("otp_code"), text: $code)
          Button(model.t("sign_in")) { Task { await submitCode() } }
            .buttonStyle(LaniEmeraldButtonStyle())
            .disabled(busy)
            .padding(.horizontal, 16)
        }
      }
      .padding(.bottom, 24)
    }
    .background(LaniColor.canvas)
  }

  private func field(_ label: String, text: Binding<String>) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(label).font(.system(size: 13, weight: .semibold)).foregroundStyle(LaniColor.ink2)
      TextField(label, text: text)
        .textFieldStyle(.plain)
        .padding(.horizontal, 12)
        .frame(height: 48)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
    .padding(.horizontal, 16)
  }

  private func passwordLogin() async {
    busy = true
    errorKey = ""
    do {
      let json = try await LaniApi.post(
        "/api/auth/login-pass",
        body: [
          "identifier": identifier.trimmingCharacters(in: .whitespacesAndNewlines),
          "password": password,
          "deviceId": LaniSession.deviceId(),
        ],
        token: nil,
        lang: model.lang
      )
      try await finish(json)
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
    busy = false
  }

  private func sendOtp() async {
    busy = true
    errorKey = ""
    do {
      _ = try await LaniApi.post(
        "/api/auth/send-otp",
        body: [
          "phoneNumber": phone.trimmingCharacters(in: .whitespacesAndNewlines),
          "provider": "whatsapp",
          "app": "supplier",
          "purpose": "login",
        ],
        token: nil,
        lang: model.lang
      )
      step = "otp"
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
    busy = false
  }

  private func submitCode() async {
    busy = true
    errorKey = ""
    let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
    do {
      let json: Any
      if step == "2fa" {
        json = try await LaniApi.post(
          "/api/auth/2fa/verify",
          body: [
            "challengeId": challenge,
            "method": "totp",
            "code": trimmed,
            "deviceId": LaniSession.deviceId(),
          ],
          token: nil,
          lang: model.lang
        )
      } else if step == "device" {
        json = try await LaniApi.post(
          "/api/auth/device/verify",
          body: [
            "challengeId": challenge,
            "code": trimmed,
            "deviceId": LaniSession.deviceId(),
          ],
          token: nil,
          lang: model.lang
        )
      } else {
        json = try await LaniApi.post(
          "/api/auth/verify-otp",
          body: [
            "phoneNumber": phone.trimmingCharacters(in: .whitespacesAndNewlines),
            "code": trimmed,
            "deviceId": LaniSession.deviceId(),
            "app": "supplier",
          ],
          token: nil,
          lang: model.lang
        )
      }
      try await finish(json)
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
    busy = false
  }

  private func finish(_ json: Any) async throws {
    guard let data = json as? [String: Any] else { throw LaniApiError(key: "err_generic") }
    if data["requires2FA"] as? Bool == true {
      challenge = laniString(data["challengeId"])
      step = "2fa"
      code = ""
      return
    }
    if data["requiresDeviceVerification"] as? Bool == true {
      challenge = laniString(data["challengeId"])
      step = "device"
      code = ""
      return
    }
    let token = laniString(data["token"]).trimmingCharacters(in: .whitespacesAndNewlines)
    if token.isEmpty { throw LaniApiError(key: "err_generic") }
    LaniSession.saveToken(token)
    model.flow = "hub"
    await model.loadHub()
  }
}

struct LaniOrdersView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @State private var rows: [[String: Any]] = []
  @State private var detail: [String: Any]?
  @State private var loading = true
  @State private var errorKey = ""
  @State private var chat = ""
  @State private var messages: [[String: Any]] = []

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        LaniBack(title: model.t("nav_orders"))
        if loading {
          LaniSkeleton(rows: 4).padding(.horizontal, 16)
        } else if !errorKey.isEmpty {
          LaniMessage(text: model.t(errorKey), action: model.t("retry")) { Task { await load() } }
            .padding(.horizontal, 16)
        } else if rows.isEmpty {
          Text(model.t("empty")).padding(.horizontal, 16)
        } else if let detail {
          orderDetail(detail)
        } else {
          ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
            Button {
              withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
                self.detail = row
              }
              Task { await loadDetail(laniString(row["id"])) }
            } label: {
              VStack(alignment: .leading, spacing: 4) {
                Text(laniString(row["customerName"]).isEmpty ? laniString(row["id"]) : laniString(row["customerName"]))
                  .font(.system(size: 16, weight: .bold))
                  .foregroundStyle(LaniColor.ink)
                Text("\(laniString(row["status"])) · \(LaniMoney.iqd(laniDouble(row["codAmountIqd"])))")
                  .font(.system(size: 13, weight: .semibold))
                  .monospacedDigit()
                  .foregroundStyle(LaniColor.emerald)
              }
              .padding(12)
              .frame(maxWidth: .infinity, alignment: .leading)
              .background(Color.white)
              .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
          }
        }
      }
      .padding(.bottom, 24)
    }
    .background(LaniColor.canvas)
    .task { await load() }
  }

  private func orderDetail(_ row: [String: Any]) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Button(model.t("nav_orders")) { detail = nil }
        .foregroundStyle(LaniColor.emerald)
      Text(laniString(row["customerName"])).font(.system(size: 20, weight: .bold))
      Text(laniString(row["phone"])).foregroundStyle(LaniColor.ink2)
      Text(laniString(row["status"])).foregroundStyle(LaniColor.emerald)
      Text(LaniMoney.iqd(laniDouble(row["codAmountIqd"]))).monospacedDigit().font(.system(size: 22, weight: .bold))
      let lines = (row["lines"] as? [Any]) ?? ((row["paymentMeta"] as? [String: Any])?["items"] as? [Any]) ?? []
      ForEach(Array(lines.enumerated()), id: \.offset) { _, item in
        if let line = item as? [String: Any] {
          Text("\(laniString(line["name"] ?? line["productName"])) × \(laniInt(line["qty"] ?? line["quantity"]))")
        }
      }
      ForEach(["PENDING", "PROCESSING", "DISPATCHED", "DELIVERED", "RETURNED", "FAILED"], id: \.self) { status in
        Button(status) { Task { await setStatus(laniString(row["id"]), status) } }
          .foregroundStyle(LaniColor.emerald)
      }
      ForEach(Array(messages.enumerated()), id: \.offset) { _, message in
        Text(laniString(message["body"] ?? message["text"]))
      }
      TextField(model.t("counter_note"), text: $chat)
        .padding(12)
        .background(LaniColor.canvas)
      Button(model.t("saved")) { Task { await sendChat(laniString(row["id"])) } }
        .foregroundStyle(LaniColor.emerald)
      Button(model.t("delete")) { Task { await removeOrder(laniString(row["id"])) } }
        .foregroundStyle(LaniColor.danger)
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.white)
    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    .padding(.horizontal, 16)
  }

  private func load() async {
    loading = rows.isEmpty
    errorKey = ""
    guard let token = LaniSession.token() else {
      errorKey = "err_unauthorized"
      loading = false
      return
    }
    do {
      let json = try await LaniApi.get("/api/orders", query: ["page": "1", "pageSize": "20", "status": "ALL"], token: token, lang: model.lang)
      rows = laniRows(json)
      loading = false
    } catch let error as LaniApiError {
      errorKey = error.key
      loading = false
    } catch {
      errorKey = "err_generic"
      loading = false
    }
  }

  private func setStatus(_ id: String, _ status: String) async {
    guard let token = LaniSession.token() else { return }
    let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
    _ = try? await LaniApi.patch("/api/orders/\(encoded)/status", body: ["status": status], token: token, lang: model.lang)
    await loadDetail(id)
  }

  private func sendChat(_ id: String) async {
    guard let token = LaniSession.token(), !chat.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
    let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
    _ = try? await LaniApi.post("/api/orders/\(encoded)/messages", body: ["body": chat], token: token, lang: model.lang)
    chat = ""
    await loadDetail(id)
  }

  private func removeOrder(_ id: String) async {
    guard let token = LaniSession.token() else { return }
    let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
    try? await LaniApi.delete("/api/orders/\(encoded)", token: token, lang: model.lang)
    detail = nil
    await load()
  }

  private func loadDetail(_ id: String) async {
    let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, let token = LaniSession.token() else { return }
    let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? trimmed
    do {
      let json = try await LaniApi.get("/api/orders/\(encoded)", query: [:], token: token, lang: model.lang)
      if let map = json as? [String: Any] {
        detail = (map["order"] as? [String: Any]) ?? map
      }
      if let chatJson = try? await LaniApi.get("/api/orders/\(encoded)/messages", query: [:], token: token, lang: model.lang),
        let map = chatJson as? [String: Any] {
        messages = (map["messages"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }
      }
    } catch {
      return
    }
  }
}

struct LaniCatalogView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @State private var rows: [LaniProduct] = []
  @State private var search = ""
  @State private var editing: String?
  @State private var retail = ""
  @State private var wholesale = ""
  @State private var stock = ""
  @State private var loading = true
  @State private var busy = false
  @State private var errorKey = ""
  @State private var notice = ""

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        LaniBack(title: model.t("nav_products"))
        TextField(model.t("counter_search"), text: $search)
          .textFieldStyle(.plain)
          .padding(.horizontal, 12)
          .frame(height: 48)
          .background(Color.white)
          .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
          .padding(.horizontal, 16)
          .onSubmit { Task { await load() } }
        if loading {
          LaniSkeleton(rows: 4).padding(.horizontal, 16)
        } else if !errorKey.isEmpty && rows.isEmpty {
          LaniMessage(text: model.t(errorKey), action: model.t("retry")) { Task { await load() } }
            .padding(.horizontal, 16)
        } else if rows.isEmpty {
          Text(model.t("empty")).padding(.horizontal, 16)
        } else {
          if !notice.isEmpty {
            Text(model.t(notice)).foregroundStyle(LaniColor.emerald).padding(.horizontal, 16)
          }
          ForEach(rows) { product in
            VStack(alignment: .leading, spacing: 8) {
              Text(product.name(lang: model.lang)).font(.system(size: 16, weight: .bold))
              Text("\(model.t("sku")) \(product.sku)")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(LaniColor.ink2)
              Text("\(model.t("price_retail")) \(LaniMoney.iqd(Double(product.priceIqd))) · \(model.t("price_wholesale")) \(LaniMoney.iqd(Double(product.wholesaleIqd)))")
                .font(.system(size: 13, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(LaniColor.emerald)
              Button(model.t("delete")) { Task { await remove(product) } }
                .foregroundStyle(LaniColor.danger)
              if editing == product.id {
                TextField(model.t("price_retail"), text: $retail).textFieldStyle(.plain)
                TextField(model.t("price_wholesale"), text: $wholesale).textFieldStyle(.plain)
                TextField(model.t("sku"), text: $stock).textFieldStyle(.plain)
                Button(model.t("saved")) { Task { await save(product) } }
                  .buttonStyle(LaniEmeraldButtonStyle())
                  .disabled(busy)
              } else {
                Button(model.t("price_wholesale")) {
                  editing = product.id
                  retail = "\(product.priceIqd)"
                  wholesale = "\(product.wholesaleIqd)"
                  stock = "\(product.stock)"
                }
                .foregroundStyle(LaniColor.emerald)
              }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.horizontal, 16)
          }
        }
      }
      .padding(.bottom, 24)
    }
    .background(LaniColor.canvas)
    .task { await load() }
  }

  private func load() async {
    loading = rows.isEmpty
    errorKey = ""
    guard let token = LaniSession.token() else {
      errorKey = "err_unauthorized"
      loading = false
      return
    }
    do {
      var query = ["page": "1", "pageSize": "40", "sort": "name:asc"]
      let needle = search.trimmingCharacters(in: .whitespacesAndNewlines)
      if !needle.isEmpty { query["search"] = needle }
      let json = try await LaniApi.get("/api/products", query: query, token: token, lang: model.lang)
      rows = laniProducts(json)
      loading = false
    } catch let error as LaniApiError {
      errorKey = error.key
      loading = false
    } catch {
      errorKey = "err_generic"
      loading = false
    }
  }

  private func remove(_ product: LaniProduct) async {
    guard let token = LaniSession.token() else { return }
    let encoded = product.id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? product.id
    do {
      try await LaniApi.delete("/api/products/\(encoded)", token: token, lang: model.lang)
      await load()
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }

  private func save(_ product: LaniProduct) async {
    guard let token = LaniSession.token() else { return }
    busy = true
    notice = ""
    let name = product.name(lang: model.lang)
    let retailIqd = Int(retail.filter(\.isNumber)) ?? product.priceIqd
    let wholesaleIqd = Int(wholesale.filter(\.isNumber)) ?? product.wholesaleIqd
    let stockCount = Int(stock.filter(\.isNumber)) ?? product.stock
    let encoded = product.id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? product.id
    do {
      _ = try await LaniApi.put(
        "/api/products/\(encoded)",
        body: [
          "name": name,
          "nameEn": product.nameEn,
          "nameCkb": product.nameCkb.isEmpty ? name : product.nameCkb,
          "nameAr": product.nameAr,
          "sku": product.sku,
          "retailPriceUsd": retailIqd,
          "wholesalePriceUsd": wholesaleIqd,
          "stock": stockCount,
          "stockSuly": stockCount,
          "isAvailable": true,
        ],
        token: token,
        lang: model.lang
      )
      notice = "saved"
      editing = nil
      await load()
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
    busy = false
  }
}

struct LaniFinanceView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @State private var summary: [String: Any] = [:]
  @State private var settlements: [[String: Any]] = []
  @State private var ledger: [[String: Any]] = []
  @State private var amount = ""
  @State private var method = "FIB"
  @State private var loading = true
  @State private var errorKey = ""
  @State private var notice = ""

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        LaniBack(title: model.t("earnings"))
        Text(model.t("earnings_hint"))
          .font(.system(size: 14))
          .foregroundStyle(LaniColor.ink2)
          .padding(.horizontal, 16)
        if loading {
          LaniSkeleton(rows: 3).padding(.horizontal, 16)
        } else if !errorKey.isEmpty && summary.isEmpty {
          LaniMessage(text: model.t(errorKey), action: model.t("retry")) { Task { await load() } }
            .padding(.horizontal, 16)
        } else {
          let earnings = summary["earnings"] as? [String: Any] ?? [:]
          let period = summary["period"] as? [String: Any] ?? [:]
          moneyRow(model.t("earnings_balance"), laniDouble(earnings["balance"]))
          moneyRow(model.t("earnings_released_net"), laniDouble(earnings["releasedNet"]))
          moneyRow(model.t("earnings_held_net"), laniDouble(earnings["heldNet"]))
          moneyRow(model.t("earnings_paid_out"), laniDouble(earnings["paidOut"]))
          Text("\(model.t("credits")) \(LaniMoney.iqd(laniDouble(period["credits"]))) · \(model.t("debits")) \(LaniMoney.iqd(laniDouble(period["debits"]))) · \(model.t("period_net")) \(LaniMoney.iqd(laniDouble(period["net"])))")
            .font(.system(size: 13, weight: .bold))
            .monospacedDigit()
            .padding(.horizontal, 16)
          Text(model.t("order_settlements")).font(.system(size: 18, weight: .bold)).padding(.horizontal, 16)
          if settlements.isEmpty {
            Text(model.t("empty")).padding(.horizontal, 16)
          }
          ForEach(Array(settlements.enumerated()), id: \.offset) { _, row in
            Text("\(laniString(row["status"])) · \(laniString(row["orderId"])) · \(LaniMoney.iqd(laniDouble(row["netSellerIqd"])))")
              .font(.system(size: 14, weight: .semibold))
              .monospacedDigit()
              .padding(.horizontal, 16)
          }
          Text(model.t("ledger")).font(.system(size: 18, weight: .bold)).padding(.horizontal, 16)
          ForEach(Array(ledger.enumerated()), id: \.offset) { _, row in
            Text("\(laniString(row["kind"])) · \(LaniMoney.iqd(laniDouble(row["amountIqd"] ?? row["amount"])))")
              .font(.system(size: 14, weight: .semibold))
              .monospacedDigit()
              .padding(.horizontal, 16)
          }
          TextField(model.t("wallet_amount"), text: $amount)
            .textFieldStyle(.plain)
            .keyboardType(.numberPad)
            .padding(.horizontal, 12)
            .frame(height: 48)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.horizontal, 16)
          HStack {
            ForEach(["FIB", "FASTPAY", "ZAIN", "QI", "ASIAPAY"], id: \.self) { id in
              Button(id) { method = id }
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(method == id ? Color.white : LaniColor.emerald)
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
                .background(method == id ? LaniColor.emerald : Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
          }
          .padding(.horizontal, 16)
          Button(model.t("wallet_topup")) { Task { await topUp() } }
            .buttonStyle(LaniEmeraldButtonStyle())
            .padding(.horizontal, 16)
          if !notice.isEmpty {
            Text(notice).padding(.horizontal, 16)
          }
        }
      }
      .padding(.bottom, 24)
    }
    .background(LaniColor.canvas)
    .task { await load() }
  }

  private func moneyRow(_ label: String, _ value: Double) -> some View {
    HStack {
      Text(label).font(.system(size: 15, weight: .semibold))
      Spacer()
      Text(LaniMoney.iqd(value)).font(.system(size: 16, weight: .bold)).monospacedDigit().foregroundStyle(LaniColor.emerald)
    }
    .padding(12)
    .background(Color.white)
    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    .padding(.horizontal, 16)
  }

  private func load() async {
    loading = summary.isEmpty
    errorKey = ""
    guard let token = LaniSession.token() else {
      errorKey = "err_unauthorized"
      loading = false
      return
    }
    do {
      let summaryJson = try await LaniApi.get("/api/earnings/summary", query: [:], token: token, lang: model.lang)
      summary = summaryJson as? [String: Any] ?? [:]
      let settlementJson = try await LaniApi.get("/api/earnings/settlements", query: ["page": "1", "pageSize": "20", "status": "OPEN"], token: token, lang: model.lang)
      settlements = laniRows(settlementJson)
      let ledgerJson = try await LaniApi.get("/api/earnings/ledger", query: ["page": "1", "pageSize": "30"], token: token, lang: model.lang)
      ledger = laniRows(ledgerJson)
      loading = false
    } catch let error as LaniApiError {
      errorKey = error.key
      loading = false
    } catch {
      errorKey = "err_generic"
      loading = false
    }
  }

  private func topUp() async {
    guard let token = LaniSession.token() else { return }
    let iqd = Int(amount.filter(\.isNumber)) ?? 0
    if iqd < 1000 {
      notice = model.t("wallet_amount")
      return
    }
    do {
      let json = try await LaniApi.post(
        "/api/earnings/topup",
        body: ["amountIqd": iqd, "paymentMethod": method],
        token: token,
        lang: model.lang
      )
      let root = json as? [String: Any] ?? [:]
      let topup = root["topup"] as? [String: Any] ?? [:]
      let payment = topup["payment"] as? [String: Any] ?? [:]
      let urlText = laniString(payment["payUrl"]).isEmpty ? laniString(payment["personalAppLink"]) : laniString(payment["payUrl"])
      if let url = URL(string: urlText), !urlText.isEmpty {
        await UIApplication.shared.open(url)
      }
      notice = model.t("wallet_pending")
    } catch let error as LaniApiError {
      notice = model.t(error.key)
    } catch {
      notice = model.t("err_generic")
    }
  }
}

struct LaniProfileView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @State private var name = ""
  @State private var username = ""
  @State private var busy = false
  @State private var notice = ""

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        LaniBack(title: model.t("account"))
        Text(model.t("phone")).padding(.horizontal, 16).foregroundStyle(LaniColor.ink2)
        Text(model.phone.isEmpty ? "—" : model.phone).font(.system(size: 18, weight: .bold)).padding(.horizontal, 16)
        Text(model.email).padding(.horizontal, 16).foregroundStyle(LaniColor.ink2)
        field(model.t("account"), text: $name)
        field(model.t("identifier"), text: $username)
        Button(model.t("saved")) { Task { await save() } }
          .buttonStyle(LaniEmeraldButtonStyle())
          .disabled(busy)
          .padding(.horizontal, 16)
        if !notice.isEmpty {
          Text(model.t(notice)).foregroundStyle(LaniColor.emerald).padding(.horizontal, 16)
        }
      }
      .padding(.bottom, 24)
    }
    .background(LaniColor.canvas)
    .onAppear {
      if name.isEmpty { name = model.name }
      if username.isEmpty { username = model.username }
    }
  }

  private func field(_ label: String, text: Binding<String>) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(label).font(.system(size: 13, weight: .semibold)).foregroundStyle(LaniColor.ink2)
      TextField(label, text: text)
        .textFieldStyle(.plain)
        .padding(.horizontal, 12)
        .frame(height: 48)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
    .padding(.horizontal, 16)
  }

  private func save() async {
    guard let token = LaniSession.token() else {
      notice = "err_unauthorized"
      return
    }
    busy = true
    do {
      _ = try await LaniApi.post(
        "/api/auth/update-account",
        body: [
          "name": name.trimmingCharacters(in: .whitespacesAndNewlines),
          "username": username.trimmingCharacters(in: .whitespacesAndNewlines),
          "email": model.email,
          "phoneNumber": model.phone,
        ],
        token: token,
        lang: model.lang
      )
      notice = "saved"
      await model.loadHub()
    } catch let error as LaniApiError {
      notice = error.key
    } catch {
      notice = "err_generic"
    }
    busy = false
  }
}

private func laniRows(_ json: Any) -> [[String: Any]] {
  if let list = json as? [Any] {
    return list.compactMap { $0 as? [String: Any] }
  }
  if let map = json as? [String: Any], let items = map["items"] as? [Any] {
    return items.compactMap { $0 as? [String: Any] }
  }
  return []
}

private func laniProducts(_ json: Any) -> [LaniProduct] {
  laniRows(json).compactMap { row in
    let sku = laniString(row["sku"]).trimmingCharacters(in: .whitespacesAndNewlines)
    let idRaw = laniString(row["id"]).trimmingCharacters(in: .whitespacesAndNewlines)
    let id = sku.isEmpty ? idRaw : sku
    if id.isEmpty { return nil }
    let tiers = (row["priceTiers"] as? [Any]) ?? []
    var prices: [Double] = []
    for item in tiers {
      guard let tier = item as? [String: Any] else { continue }
      let price = laniDouble(tier["price"] ?? tier["unitPrice"])
      if price > 0 { prices.append(price) }
    }
    let retail = prices.first ?? laniDouble(row["retailPriceUsd"] ?? row["retailPrice"])
    let wholesale = prices.count > 1 ? prices[1] : laniDouble(row["wholesalePriceUsd"] ?? row["wholesalePrice"])
    return LaniProduct(
      id: id,
      nameCkb: laniString(row["nameCkb"]),
      nameEn: laniString(row["nameEn"]),
      nameAr: laniString(row["nameAr"]),
      priceIqd: max(Int(retail.rounded()), 0),
      stock: max(laniInt(row["stockSuly"] ?? row["stock"]), 0),
      sku: sku,
      barcode: laniString(row["barcode"]),
      wholesaleIqd: max(Int(wholesale.rounded()), 0)
    )
  }
}
