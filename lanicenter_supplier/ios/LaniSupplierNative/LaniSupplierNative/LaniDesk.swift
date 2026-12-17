import AVFoundation
import SwiftUI
import UIKit

struct LaniDeskView: View {
  @EnvironmentObject private var model: LaniSupplierModel

  var body: some View {
    switch model.flow {
    case "more":
      LaniMoreView()
    case "close":
      LaniCloseDayView()
    case "shelf":
      LaniShelfView()
    case "online":
      LaniOnlineView()
    case "driver":
      LaniDriverView()
    case "categories":
      LaniCategoryView()
    case "security":
      LaniSecurityView()
    case "photos":
      LaniProductPhotosView()
    case "id-scan":
      LaniIdScanView()
    case "id-corners":
      LaniCornerView()
    case "id-review":
      LaniIdReviewView()
    case "kyc-doc":
      LaniKycCaptureView(kind: "id_front", frontCamera: false)
    case "kyc-selfie":
      LaniKycCaptureView(kind: "selfie", frontCamera: true)
    case "coupons":
      LaniCouponView()
    case "notifications":
      LaniRemoteList(title: "notifications", path: "/api/notifications", query: ["page": "1", "pageSize": "40"], titleKey: "title", subtitleKey: "body", trailing: "mark")
    case "staff":
      LaniStaffStatusView()
    case "roles":
      LaniRoleView()
    case "settings":
      LaniSettingsView()
    case "reviews":
      LaniRemoteList(title: "reviews", path: "/api/seller-reviews", query: [:], titleKey: "comment", subtitleKey: "rating")
    case "audit":
      LaniRemoteList(title: "audit_logs", path: "/api/audit-logs", query: ["page": "1", "pageSize": "20", "kind": "ALL", "sort": "timestamp:desc"], titleKey: "action", subtitleKey: "createdAt")
    case "reports":
      LaniReportsView()
    case "kyc":
      LaniKycView()
    case "inquiries":
      LaniInquiryView()
    case "promote":
      LaniPromoteView()
    case "bug":
      LaniBugView()
    case "barcode":
      LaniBarcodeView()
    case "create-product":
      LaniCreateProductView()
    case "create-order":
      LaniCreateOrderView()
    default:
      LaniMoreView()
    }
  }
}

struct LaniMoreView: View {
  @EnvironmentObject private var model: LaniSupplierModel

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        LaniBack(title: model.t("more"))
        more("counter_close", "close")
        more("counter_shelf", "shelf")
        more("counter_online", "online")
        more("counter_driver", "driver")
        more("categories", "categories")
        more("coupons", "coupons")
        more("notifications", "notifications")
        more("staff", "staff")
        more("roles", "roles")
        more("settings", "settings")
        more("reviews", "reviews")
        more("audit_logs", "audit")
        more("reports", "reports")
        more("kyc_title", "kyc")
        more("inquiries", "inquiries")
        more("promote", "promote")
        more("report_bug_title", "bug")
        more("sku", "barcode")
        more("nav_products", "create-product")
        more("nav_orders", "create-order")
        more("change_password", "security")
        more("nav_products", "photos")
        more("kyc_title", "id-scan")
      }
      .padding(.bottom, 24)
    }
    .background(LaniColor.canvas)
  }

  private func more(_ key: String, _ flow: String) -> some View {
    Button(model.t(key)) { model.flow = flow }
      .buttonStyle(LaniEmeraldButtonStyle())
      .padding(.horizontal, 16)
  }
}

struct LaniCloseDayView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @State private var counted = ""
  @State private var reason = ""
  @State private var errorKey = ""

  var body: some View {
    let expected = LaniOutbox.expectedCash(model.sellerId)
    let typed = Int(counted.filter(\.isNumber)) ?? 0
    let words = reason.split(whereSeparator: { $0.isWhitespace }).filter { !$0.isEmpty }.count
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        LaniBack(title: model.t("counter_close"))
        if !model.owner {
          Text(model.t("counter_owner_only")).padding(.horizontal, 16)
        } else if model.dayId == nil {
          Text(model.t("counter_day_closed")).padding(.horizontal, 16)
        } else {
          Text("\(model.t("counter_expected")) \(LaniMoney.phrase(expected, lang: model.lang))")
            .font(.system(size: 20, weight: .bold))
            .monospacedDigit()
            .padding(.horizontal, 16)
          field(model.t("counter_cash"), text: $counted, numbers: true)
          field(model.t("counter_note"), text: $reason, numbers: false)
          if !errorKey.isEmpty { Text(model.t("counter_person_needed")).foregroundStyle(LaniColor.danger).padding(.horizontal, 16) }
          Button(model.t("counter_close")) {
            let needs = counted.isEmpty == false && typed != expected
            if needs && words < 3 {
              errorKey = "reason"
              return
            }
            let result = LaniOutbox.closeDay(sellerId: model.sellerId, counted: typed, reason: reason)
            if result == nil {
              model.refreshQueue()
              model.flow = "hub"
            } else {
              errorKey = result ?? ""
            }
          }
          .buttonStyle(LaniEmeraldButtonStyle())
          .padding(.horizontal, 16)
          .disabled(counted.isEmpty)
        }
      }
    }
    .background(LaniColor.canvas)
  }

  private func field(_ label: String, text: Binding<String>, numbers: Bool) -> some View {
    TextField(label, text: text)
      .keyboardType(numbers ? .numberPad : .default)
      .padding(12)
      .background(Color.white)
      .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
      .padding(.horizontal, 16)
  }
}

struct LaniShelfView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @State private var counted = ""
  @State private var picked: LaniProduct?

  var body: some View {
    let allowed = model.owner || model.role.lowercased().contains("stock") || model.role.lowercased().contains("shelf")
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        LaniBack(title: model.t("counter_shelf"))
        if !allowed {
          Text(model.t("counter_not_role")).padding(.horizontal, 16)
        } else if model.products.isEmpty {
          Text(model.t("empty")).padding(.horizontal, 16)
        } else {
          ForEach(model.products.prefix(40)) { product in
            Button {
              picked = product
              counted = "\(product.stock)"
            } label: {
              HStack {
                Text(product.name(lang: model.lang)).foregroundStyle(LaniColor.ink)
                Spacer()
                Text("\(product.stock)").monospacedDigit().foregroundStyle(LaniColor.emerald)
              }
              .padding(12)
              .background(Color.white)
              .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
          }
          if let product = picked {
            TextField(model.t("counter_shelf"), text: $counted)
              .keyboardType(.numberPad)
              .padding(12)
              .background(Color.white)
              .padding(.horizontal, 16)
            Button(model.t("saved")) {
              let next = Int(counted.filter(\.isNumber)) ?? product.stock
              LaniOutbox.recordCount(
                sellerId: model.sellerId,
                productId: product.id,
                name: product.name(lang: model.lang),
                previous: product.stock,
                counted: next
              )
              model.flow = "more"
            }
            .buttonStyle(LaniEmeraldButtonStyle())
            .padding(.horizontal, 16)
          }
        }
      }
    }
    .background(LaniColor.canvas)
    .task { if model.products.isEmpty { await model.loadCatalog() } }
  }
}

struct LaniOnlineView: View {
  @EnvironmentObject private var model: LaniSupplierModel

  var body: some View {
    let orders = LaniOutbox.onlineOrders(model.sellerId).filter { laniString($0["status"]) != "handed" }
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        LaniBack(title: model.t("counter_online"))
        if orders.isEmpty {
          Text(model.t("empty")).padding(.horizontal, 16)
        }
        ForEach(Array(orders.enumerated()), id: \.offset) { _, order in
          let status = laniString(order["status"])
          VStack(alignment: .leading, spacing: 6) {
            Text(laniString(order["customerName"])).font(.system(size: 16, weight: .bold))
            Text(status).foregroundStyle(LaniColor.emerald)
            if status == "new" || status == "packing" {
              Button(status == "new" ? "packing" : "ready") {
                let next = status == "new" ? "packing" : "ready"
                LaniOutbox.setOnlineStatus(sellerId: model.sellerId, id: laniString(order["id"]), status: next)
                model.flow = "online"
              }
              .foregroundStyle(LaniColor.emerald)
            }
          }
          .padding(12)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(Color.white)
          .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
          .padding(.horizontal, 16)
        }
      }
    }
    .background(LaniColor.canvas)
  }
}

struct LaniDriverView: View {
  @EnvironmentObject private var model: LaniSupplierModel

  var body: some View {
    let allowed = model.owner || model.role.lowercased().contains("driver")
    let orders = LaniOutbox.onlineOrders(model.sellerId).filter {
      let status = laniString($0["status"])
      return status == "ready" || status == "out"
    }
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        LaniBack(title: model.t("counter_driver"))
        if !allowed {
          Text(model.t("counter_driver_only")).padding(.horizontal, 16)
        } else if orders.isEmpty {
          Text(model.t("counter_driver_empty")).padding(.horizontal, 16)
        } else {
          ForEach(Array(orders.enumerated()), id: \.offset) { _, order in
            let status = laniString(order["status"])
            VStack(alignment: .leading, spacing: 6) {
              Text(laniString(order["customerName"])).font(.system(size: 16, weight: .bold))
              Text(laniString(order["address"])).foregroundStyle(LaniColor.ink2)
              Text(laniString(order["phone"]))
              Button(status == "ready" ? "out" : "handed") {
                let next = status == "ready" ? "out" : "handed"
                LaniOutbox.setOnlineStatus(sellerId: model.sellerId, id: laniString(order["id"]), status: next)
                model.flow = "driver"
              }
              .foregroundStyle(LaniColor.emerald)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.horizontal, 16)
          }
        }
      }
    }
    .background(LaniColor.canvas)
  }
}

struct LaniRemoteList: View {
  @EnvironmentObject private var model: LaniSupplierModel
  var title: String
  var path: String
  var query: [String: String]
  var titleKey: String
  var subtitleKey: String
  var trailing: String = ""
  @State private var rows: [[String: Any]] = []
  @State private var loading = true
  @State private var errorKey = ""
  @State private var notice = ""

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        LaniBack(title: model.t(title))
        if trailing == "mark" {
          Button(model.t("saved")) { Task { await post("/api/notifications/read-all") } }
            .padding(.horizontal, 16)
          Button(model.t("delete")) { Task { await post("/api/notifications/clear") } }
            .padding(.horizontal, 16)
        }
        if loading {
          LaniSkeleton(rows: 3).padding(.horizontal, 16)
        } else if !errorKey.isEmpty {
          Text(model.t(errorKey)).padding(.horizontal, 16)
        } else if rows.isEmpty {
          Text(model.t("empty")).padding(.horizontal, 16)
        } else {
          if !notice.isEmpty { Text(model.t(notice)).padding(.horizontal, 16) }
          ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
            VStack(alignment: .leading, spacing: 4) {
              Text(line(row, titleKey)).font(.system(size: 16, weight: .bold))
              Text(line(row, subtitleKey)).foregroundStyle(LaniColor.ink2)
              if title == "nav_orders" || path == "/api/orders" {
                orderActions(row)
              }
              if path == "/api/products" {
                Button(model.t("delete")) { Task { await delete("/api/products/\(encoded(laniString(row["id"])))") } }
                  .foregroundStyle(LaniColor.danger)
              }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.horizontal, 16)
          }
        }
      }
    }
    .background(LaniColor.canvas)
    .task { await load() }
  }

  private func line(_ row: [String: Any], _ key: String) -> String {
    let direct = laniString(row[key])
    if !direct.isEmpty { return direct }
    if key == "nameCkb" { return laniString(row["name"] ?? row["nameEn"]) }
    if key == "title" { return laniString(row["titleCkb"] ?? row["message"]) }
    if key == "body" { return laniString(row["bodyCkb"] ?? row["body"]) }
    if key == "action" { return laniString(row["action"] ?? row["summary"] ?? row["kind"]) }
    if key == "createdAt" { return laniString(row["createdAt"] ?? row["timestamp"]) }
    return ""
  }

  @ViewBuilder
  private func orderActions(_ row: [String: Any]) -> some View {
    let id = encoded(laniString(row["id"]))
    ScrollView(.horizontal) {
      HStack {
        ForEach(["PENDING", "PROCESSING", "DISPATCHED", "DELIVERED", "RETURNED", "FAILED"], id: \.self) { status in
          Button(status) { Task { await patch("/api/orders/\(id)/status", ["status": status]) } }
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(LaniColor.emerald)
        }
      }
    }
  }

  private func encoded(_ id: String) -> String {
    id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
  }

  private func load() async {
    loading = rows.isEmpty
    guard let token = LaniSession.token() else {
      errorKey = "err_unauthorized"
      loading = false
      return
    }
    do {
      let json = try await LaniApi.get(path, query: query, token: token, lang: model.lang)
      if let list = json as? [Any] {
        rows = list.compactMap { $0 as? [String: Any] }
      } else if let map = json as? [String: Any] {
        let raw = (map["items"] as? [Any]) ?? (map["inquiries"] as? [Any]) ?? []
        rows = raw.compactMap { $0 as? [String: Any] }
      }
      loading = false
    } catch let error as LaniApiError {
      errorKey = error.key
      loading = false
    } catch {
      errorKey = "err_generic"
      loading = false
    }
  }

  private func post(_ path: String) async {
    guard let token = LaniSession.token() else { return }
    do {
      _ = try await LaniApi.post(path, body: [:], token: token, lang: model.lang)
      notice = "saved"
      await load()
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }

  private func patch(_ path: String, _ body: [String: Any]) async {
    guard let token = LaniSession.token() else { return }
    do {
      _ = try await LaniApi.patch(path, body: body, token: token, lang: model.lang)
      notice = "saved"
      await load()
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }

  private func delete(_ path: String) async {
    guard let token = LaniSession.token() else { return }
    do {
      try await LaniApi.delete(path, token: token, lang: model.lang)
      notice = "saved"
      await load()
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }
}

struct LaniCouponView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @State private var code = ""
  @State private var value = ""
  @State private var rows: [[String: Any]] = []
  @State private var errorKey = ""

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        LaniBack(title: model.t("coupons"))
        TextField("code", text: $code).padding(12).background(Color.white).padding(.horizontal, 16)
        TextField(model.t("wallet_amount"), text: $value).keyboardType(.numberPad).padding(12).background(Color.white).padding(.horizontal, 16)
        Button(model.t("saved")) { Task { await create() } }
          .buttonStyle(LaniEmeraldButtonStyle())
          .padding(.horizontal, 16)
        if !errorKey.isEmpty { Text(model.t(errorKey)).padding(.horizontal, 16) }
        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
          Text("\(laniString(row["code"])) · \(laniString(row["value"]))")
            .monospacedDigit()
            .padding(.horizontal, 16)
        }
      }
    }
    .background(LaniColor.canvas)
    .task { await reload() }
  }

  private func reload() async {
    guard let token = LaniSession.token() else { return }
    if let json = try? await LaniApi.get("/api/coupons", query: [:], token: token, lang: model.lang) {
      if let list = json as? [Any] {
        rows = list.compactMap { $0 as? [String: Any] }
      } else if let map = json as? [String: Any] {
        rows = (map["items"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }
      }
    }
  }

  private func create() async {
    guard let token = LaniSession.token() else { return }
    let amount = Int(value.filter(\.isNumber)) ?? 0
    if code.trimmingCharacters(in: .whitespaces).count < 2 || amount <= 0 {
      errorKey = "err_generic"
      return
    }
    do {
      _ = try await LaniApi.post(
        "/api/coupons",
        body: ["code": code.trimmingCharacters(in: .whitespaces), "type": "FIXED", "value": amount, "isActive": true],
        token: token,
        lang: model.lang
      )
      code = ""
      value = ""
      await reload()
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }
}

struct LaniRoleView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @State private var name = ""
  @State private var rows: [[String: Any]] = []
  @State private var errorKey = ""

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        LaniBack(title: "roles")
        TextField(model.t("account"), text: $name).padding(12).background(Color.white).padding(.horizontal, 16)
        Button(model.t("saved")) { Task { await create() } }.buttonStyle(LaniEmeraldButtonStyle()).padding(.horizontal, 16)
        if !errorKey.isEmpty { Text(model.t(errorKey)).padding(.horizontal, 16) }
        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
          Text(laniString(row["name"])).padding(.horizontal, 16)
        }
      }
    }
    .background(LaniColor.canvas)
    .task { await reload() }
  }

  private func reload() async {
    guard let token = LaniSession.token() else { return }
    if let json = try? await LaniApi.get("/api/roles", query: [:], token: token, lang: model.lang) {
      let list = (json as? [Any]) ?? ((json as? [String: Any])?["items"] as? [Any]) ?? []
      rows = list.compactMap { $0 as? [String: Any] }
    }
  }

  private func create() async {
    guard let token = LaniSession.token(), !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
    do {
      _ = try await LaniApi.post("/api/roles", body: ["name": name.trimmingCharacters(in: .whitespaces)], token: token, lang: model.lang)
      name = ""
      await reload()
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }
}

struct LaniSettingsView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @State private var rows: [[String: Any]] = []
  @State private var keyName = ""
  @State private var value = ""
  @State private var errorKey = ""

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        LaniBack(title: model.t("settings"))
        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
          Text("\(laniString(row["key"])) = \(laniString(row["value"]))")
            .padding(.horizontal, 16)
        }
        TextField("key", text: $keyName).padding(12).background(Color.white).padding(.horizontal, 16)
        TextField(model.t("saved"), text: $value).padding(12).background(Color.white).padding(.horizontal, 16)
        Button(model.t("saved")) { Task { await save() } }.buttonStyle(LaniEmeraldButtonStyle()).padding(.horizontal, 16)
        if !errorKey.isEmpty { Text(model.t(errorKey)).padding(.horizontal, 16) }
      }
    }
    .background(LaniColor.canvas)
    .task { await reload() }
  }

  private func reload() async {
    guard let token = LaniSession.token() else { return }
    if let json = try? await LaniApi.get("/api/settings", query: [:], token: token, lang: model.lang),
      let list = json as? [Any] {
      rows = list.compactMap { $0 as? [String: Any] }
    }
  }

  private func save() async {
    guard let token = LaniSession.token(), !keyName.isEmpty else { return }
    do {
      _ = try await LaniApi.post("/api/settings", body: [keyName: value], token: token, lang: model.lang)
      await reload()
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }
}

struct LaniReportsView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @State private var points: [Double] = []
  @State private var labels: [String] = []
  @State private var insights: [[String: Any]] = []
  @State private var errorKey = ""

  var body: some View {
    let maxValue = max(points.max() ?? 1, 1)
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        LaniBack(title: model.t("reports"))
        if !errorKey.isEmpty { Text(model.t(errorKey)).padding(.horizontal, 16) }
        HStack(alignment: .bottom, spacing: 6) {
          ForEach(Array(points.enumerated()), id: \.offset) { index, value in
            VStack {
              Text(index < labels.count ? labels[index] : "")
                .font(.system(size: 10))
                .lineLimit(1)
              RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(LaniColor.emerald)
                .frame(height: CGFloat(value / maxValue) * 120)
            }
            .frame(maxWidth: .infinity)
          }
        }
        .frame(height: 160)
        .padding(.horizontal, 16)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: points)
        ForEach(Array(insights.enumerated()), id: \.offset) { _, row in
          Text("\(laniString(row["name"] ?? row["nameCkb"])) · \(LaniMoney.iqd(laniDouble(row["revenueIqd"] ?? row["qty"])))")
            .monospacedDigit()
            .padding(.horizontal, 16)
        }
      }
    }
    .background(LaniColor.canvas)
    .task { await load() }
  }

  private func load() async {
    guard let token = LaniSession.token() else {
      errorKey = "err_unauthorized"
      return
    }
    let end = ISO8601DateFormatter().string(from: Date())
    let start = ISO8601DateFormatter().string(from: Date().addingTimeInterval(-14 * 86400))
    do {
      let sales = try await LaniApi.get("/api/reports/sales", query: ["from": start, "to": end, "groupBy": "day"], token: token, lang: model.lang)
      if let map = sales as? [String: Any] {
        let series = (map["series"] as? [Any]) ?? (map["points"] as? [Any]) ?? (map["items"] as? [Any]) ?? []
        points = series.compactMap { item -> Double? in
          guard let row = item as? [String: Any] else { return nil }
          return laniDouble(row["revenueIqd"] ?? row["revenue"] ?? row["orders"] ?? row["y"])
        }
        labels = series.compactMap { item -> String? in
          guard let row = item as? [String: Any] else { return nil }
          let raw = laniString(row["day"] ?? row["date"] ?? row["label"])
          return raw.isEmpty ? nil : String(raw.prefix(5))
        }
      }
      let insight = try await LaniApi.get("/api/reports/product-insights", query: ["from": start, "to": end], token: token, lang: model.lang)
      if let map = insight as? [String: Any] {
        insights = ((map["items"] as? [Any]) ?? []).compactMap { $0 as? [String: Any] }
      }
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }
}

struct LaniKycView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @State private var legal = ""
  @State private var phone = ""
  @State private var nationalId = ""
  @State private var address = ""
  @State private var status = ""
  @State private var errorKey = ""
  @State private var notice = ""

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        LaniBack(title: model.t("kyc_title"))
        if !status.isEmpty { Text(status).padding(.horizontal, 16).foregroundStyle(LaniColor.emerald) }
        field("kyc", $legal)
        field("phone", $phone)
        field("sku", $nationalId)
        field("account", $address)
        Button(model.t("saved")) { Task { await save() } }.buttonStyle(LaniEmeraldButtonStyle()).padding(.horizontal, 16)
        Button(model.t("sign_in")) { Task { await submit() } }.buttonStyle(LaniEmeraldButtonStyle()).padding(.horizontal, 16)
        if !errorKey.isEmpty { Text(model.t(errorKey)).padding(.horizontal, 16) }
        if !notice.isEmpty { Text(model.t(notice)).padding(.horizontal, 16) }
      }
    }
    .background(LaniColor.canvas)
    .task { await load() }
  }

  private func field(_ key: String, _ text: Binding<String>) -> some View {
    TextField(model.t(key), text: text).padding(12).background(Color.white).padding(.horizontal, 16)
  }

  private func load() async {
    guard let token = LaniSession.token() else { return }
    if let json = try? await LaniApi.get("/api/seller/kyc", query: [:], token: token, lang: model.lang),
      let map = json as? [String: Any] {
      let profile = (map["profile"] as? [String: Any]) ?? map
      legal = laniString(profile["legalFullName"])
      phone = laniString(profile["phoneE164"])
      nationalId = laniString(profile["nationalIdNumber"])
      address = laniString(profile["addressDetail"])
      status = laniString(map["status"] ?? profile["status"])
    }
  }

  private func save() async {
    guard let token = LaniSession.token() else { return }
    do {
      _ = try await LaniApi.put(
        "/api/seller/kyc/profile",
        body: [
          "accountType": "INDIVIDUAL",
          "onboardingStep": 1,
          "legalFullName": legal,
          "phoneE164": phone,
          "nationalIdNumber": nationalId,
          "addressDetail": address,
        ],
        token: token,
        lang: model.lang
      )
      notice = "saved"
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }

  private func submit() async {
    guard let token = LaniSession.token() else { return }
    do {
      _ = try await LaniApi.post("/api/seller/kyc/submit", body: [:], token: token, lang: model.lang)
      notice = "saved"
      await load()
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }
}

struct LaniInquiryView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @State private var rows: [[String: Any]] = []
  @State private var reply = ""
  @State private var selected = ""
  @State private var errorKey = ""

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        LaniBack(title: model.t("inquiries"))
        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
          Button {
            selected = laniString(row["id"])
          } label: {
            VStack(alignment: .leading) {
              Text(laniString(row["subject"] ?? row["message"])).foregroundStyle(LaniColor.ink)
              Text(laniString(row["status"])).foregroundStyle(LaniColor.ink2)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white)
          }
          .buttonStyle(.plain)
          .padding(.horizontal, 16)
        }
        if rows.isEmpty { Text(model.t("empty")).padding(.horizontal, 16) }
        TextField(model.t("counter_note"), text: $reply).padding(12).background(Color.white).padding(.horizontal, 16)
        Button(model.t("saved")) { Task { await send() } }.buttonStyle(LaniEmeraldButtonStyle()).padding(.horizontal, 16)
        if !errorKey.isEmpty { Text(model.t(errorKey)).padding(.horizontal, 16) }
      }
    }
    .background(LaniColor.canvas)
    .task { await load() }
  }

  private func load() async {
    guard let token = LaniSession.token() else { return }
    if let json = try? await LaniApi.get("/api/inquiries", query: [:], token: token, lang: model.lang),
      let map = json as? [String: Any] {
      rows = (map["inquiries"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }
    }
  }

  private func send() async {
    guard let token = LaniSession.token(), !selected.isEmpty, !reply.trimmingCharacters(in: .whitespaces).isEmpty else { return }
    let id = selected.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? selected
    do {
      _ = try await LaniApi.post("/api/inquiries/\(id)/reply", body: ["body": reply], token: token, lang: model.lang)
      reply = ""
      await load()
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }
}

struct LaniPromoteView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @State private var kinds: [String] = []
  @State private var notice = ""
  @State private var errorKey = ""

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        LaniBack(title: model.t("promote"))
        ForEach(kinds, id: \.self) { kind in
          Button(kind) { Task { await buy(kind) } }
            .buttonStyle(LaniEmeraldButtonStyle())
            .padding(.horizontal, 16)
        }
        if kinds.isEmpty { Text(model.t("empty")).padding(.horizontal, 16) }
        if !notice.isEmpty { Text(notice).padding(.horizontal, 16) }
        if !errorKey.isEmpty { Text(model.t(errorKey)).padding(.horizontal, 16) }
      }
    }
    .background(LaniColor.canvas)
    .task { await load() }
  }

  private func load() async {
    guard let token = LaniSession.token() else { return }
    if let json = try? await LaniApi.get("/api/seller/promotions/catalog", query: [:], token: token, lang: model.lang),
      let map = json as? [String: Any] {
      let items = (map["items"] as? [Any]) ?? (map["kinds"] as? [Any]) ?? []
      kinds = items.compactMap { item in
        if let text = item as? String { return text }
        if let row = item as? [String: Any] { return laniString(row["kind"] ?? row["id"]) }
        return nil
      }.filter { !$0.isEmpty }
    }
  }

  private func buy(_ kind: String) async {
    guard let token = LaniSession.token() else { return }
    do {
      _ = try await LaniApi.post("/api/seller/promotions/quote", body: ["kind": kind], token: token, lang: model.lang)
      _ = try await LaniApi.post(
        "/api/seller/promotions/purchase",
        body: ["kind": kind, "paymentMethod": "WALLET"],
        token: token,
        lang: model.lang
      )
      notice = model.t("saved")
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }
}

struct LaniBugView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @State private var message = ""
  @State private var notice = ""

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        LaniBack(title: model.t("report_bug_title"))
        TextField(model.t("counter_note"), text: $message)
          .padding(12)
          .background(Color.white)
          .padding(.horizontal, 16)
        Button(model.t("saved")) { Task { await send() } }
          .buttonStyle(LaniEmeraldButtonStyle())
          .padding(.horizontal, 16)
          .disabled(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        if !notice.isEmpty { Text(notice).padding(.horizontal, 16) }
      }
    }
    .background(LaniColor.canvas)
  }

  private func send() async {
    guard let token = LaniSession.token() else { return }
    do {
      let json = try await LaniApi.post(
        "/api/admin/ops/tickets",
        body: [
          "category": "other",
          "originalText": message.trimmingCharacters(in: .whitespacesAndNewlines),
          "locale": model.lang,
          "appVersion": "1.0.47+52",
          "platform": "ios",
        ],
        token: token,
        lang: model.lang
      )
      let id = (json as? [String: Any]).map { laniString($0["ticketId"]) } ?? ""
      notice = id.isEmpty ? model.t("saved") : id
      message = ""
    } catch let error as LaniApiError {
      notice = model.t(error.key)
    } catch {
      notice = model.t("err_generic")
    }
  }
}

struct LaniCreateProductView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @State private var name = ""
  @State private var retail = ""
  @State private var wholesale = ""
  @State private var stock = ""
  @State private var errorKey = ""

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        LaniBack(title: model.t("nav_products"))
        TextField(model.t("account"), text: $name).padding(12).background(Color.white).padding(.horizontal, 16)
        TextField(model.t("price_retail"), text: $retail).keyboardType(.numberPad).padding(12).background(Color.white).padding(.horizontal, 16)
        TextField(model.t("price_wholesale"), text: $wholesale).keyboardType(.numberPad).padding(12).background(Color.white).padding(.horizontal, 16)
        TextField(model.t("counter_shelf"), text: $stock).keyboardType(.numberPad).padding(12).background(Color.white).padding(.horizontal, 16)
        Button(model.t("saved")) { Task { await create() } }.buttonStyle(LaniEmeraldButtonStyle()).padding(.horizontal, 16)
        Button(model.t("delete")) { model.flow = "catalog" }.padding(.horizontal, 16)
        if !errorKey.isEmpty { Text(model.t(errorKey)).padding(.horizontal, 16) }
      }
    }
    .background(LaniColor.canvas)
  }

  private func create() async {
    guard let token = LaniSession.token() else { return }
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty {
      errorKey = "err_generic"
      return
    }
    let retailIqd = Int(retail.filter(\.isNumber)) ?? 0
    let wholesaleIqd = Int(wholesale.filter(\.isNumber)) ?? 0
    let stockCount = Int(stock.filter(\.isNumber)) ?? 0
    do {
      _ = try await LaniApi.post(
        "/api/products",
        body: [
          "name": trimmed,
          "nameEn": trimmed,
          "nameCkb": trimmed,
          "nameAr": trimmed,
          "retailPriceUsd": retailIqd,
          "wholesalePriceUsd": wholesaleIqd,
          "wholesaleMoq": 1,
          "stock": stockCount,
          "stockSuly": stockCount,
          "isAvailable": true,
          "skipAiLocalize": true,
          "priceTiers": [
            ["moq": 1, "price": retailIqd],
            ["moq": 1, "price": wholesaleIqd],
          ],
        ],
        token: token,
        lang: model.lang
      )
      model.flow = "catalog"
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }
}

struct LaniCreateOrderView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @State private var customer = ""
  @State private var phone = ""
  @State private var district = ""
  @State private var productId = ""
  @State private var qty = "1"
  @State private var errorKey = ""

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        LaniBack(title: model.t("nav_orders"))
        TextField(model.t("counter_customer"), text: $customer).padding(12).background(Color.white).padding(.horizontal, 16)
        TextField(model.t("phone"), text: $phone).padding(12).background(Color.white).padding(.horizontal, 16)
        TextField(model.t("account"), text: $district).padding(12).background(Color.white).padding(.horizontal, 16)
        TextField(model.t("sku"), text: $productId).padding(12).background(Color.white).padding(.horizontal, 16)
        TextField("qty", text: $qty).keyboardType(.numberPad).padding(12).background(Color.white).padding(.horizontal, 16)
        Button(model.t("saved")) { Task { await create() } }.buttonStyle(LaniEmeraldButtonStyle()).padding(.horizontal, 16)
        if !errorKey.isEmpty { Text(model.t(errorKey)).padding(.horizontal, 16) }
      }
    }
    .background(LaniColor.canvas)
    .task { if model.products.isEmpty { await model.loadCatalog() } }
  }

  private func create() async {
    guard let token = LaniSession.token() else { return }
    let match = model.products.first { $0.id == productId || $0.sku == productId }
    let count = max(Int(qty.filter(\.isNumber)) ?? 1, 1)
    let unit = match?.priceIqd ?? 0
    if customer.trimmingCharacters(in: .whitespaces).isEmpty || phone.trimmingCharacters(in: .whitespaces).count < 8 || district.trimmingCharacters(in: .whitespaces).isEmpty || match == nil {
      errorKey = "err_generic"
      return
    }
    do {
      _ = try await LaniApi.post(
        "/api/orders",
        body: [
          "customerName": customer.trimmingCharacters(in: .whitespaces),
          "phone": phone.trimmingCharacters(in: .whitespaces),
          "district": district.trimmingCharacters(in: .whitespaces),
          "parcelsCount": count,
          "totalIqd": unit * count,
          "displayCurrency": "IQD",
          "items": [[
            "productId": match?.id ?? "",
            "name": match?.name(lang: model.lang) ?? "",
            "qty": count,
            "unitIqd": unit,
          ]],
        ],
        token: token,
        lang: model.lang
      )
      model.flow = "orders"
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }
}

struct LaniBarcodeView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @State private var typed = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      LaniBack(title: model.t("sku"))
      LaniBarcodeCamera { code in
        model.query = code
        model.showCounter = true
        model.flow = "hub"
      }
      .frame(height: 240)
      .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
      .padding(.horizontal, 16)
      TextField(model.t("sku"), text: $typed)
        .padding(12)
        .background(Color.white)
        .padding(.horizontal, 16)
      Button(model.t("counter_search")) {
        model.query = typed
        model.showCounter = true
        model.flow = "hub"
      }
      .buttonStyle(LaniEmeraldButtonStyle())
      .padding(.horizontal, 16)
      Spacer()
    }
    .background(LaniColor.canvas)
  }
}

struct LaniBarcodeCamera: UIViewControllerRepresentable {
  var onCode: (String) -> Void

  func makeUIViewController(context: Context) -> LaniBarcodeController {
    let controller = LaniBarcodeController()
    controller.onCode = onCode
    return controller
  }

  func updateUIViewController(_ controller: LaniBarcodeController, context: Context) {}
}

final class LaniBarcodeController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
  var onCode: ((String) -> Void)?
  private let session = AVCaptureSession()
  private var sent = false

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .black
    guard let device = AVCaptureDevice.default(for: .video),
      let input = try? AVCaptureDeviceInput(device: device),
      session.canAddInput(input)
    else { return }
    session.addInput(input)
    let output = AVCaptureMetadataOutput()
    guard session.canAddOutput(output) else { return }
    session.addOutput(output)
    output.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
    output.metadataObjectTypes = [.ean13, .ean8, .code128, .qr]
    let preview = AVCaptureVideoPreviewLayer(session: session)
    preview.frame = view.bounds
    preview.videoGravity = .resizeAspectFill
    view.layer.addSublayer(preview)
    DispatchQueue.global(qos: .userInitiated).async { [session] in
      session.startRunning()
    }
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    view.layer.sublayers?.first?.frame = view.bounds
  }

  func metadataOutput(
    _ output: AVCaptureMetadataOutput,
    didOutput metadataObjects: [AVMetadataObject],
    from connection: AVCaptureConnection
  ) {
    guard !sent, let object = metadataObjects.first as? AVMetadataMachineReadableCodeObject, let code = object.stringValue, !code.isEmpty else { return }
    sent = true
    session.stopRunning()
    onCode?(code)
  }
}
