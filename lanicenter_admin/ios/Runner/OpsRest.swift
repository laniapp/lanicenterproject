import SwiftUI

private let opsHiddenKeys: Set<String> = [
  "token", "password", "debugcode", "otp", "secret", "mfatoken", "accesstoken", "authorization", "otpauthurl",
]

struct OpsApiAct {
  let label: String
  let method: String
  let path: String
  let body: [String: Any]
  let needsId: Bool
}

struct OpsApiSpec {
  let loads: [(String, [String: String])]
  let acts: [OpsApiAct]
  let asks: String?
}

func opsScalarFacts(_ map: [String: Any], prefix: String) -> [DeskFact] {
  var facts: [DeskFact] = []
  for (key, value) in map {
    if opsHiddenKeys.contains(key.lowercased()) { continue }
    let id = prefix.isEmpty ? key : prefix + "." + key
    if let nested = value as? [String: Any] {
      facts.append(contentsOf: opsScalarFacts(nested, prefix: id))
    } else if value is [Any] {
      continue
    } else {
      let text = opsText(value)
      if text.isEmpty { continue }
      facts.append(DeskFact(id: id, label: key, value: text, numeric: value is NSNumber))
    }
  }
  return facts
}

private func opsFirst(_ item: [String: Any], _ keys: [String]) -> String {
  for key in keys {
    let text = opsText(item[key])
    if !text.isEmpty { return text }
  }
  return ""
}

func opsCollect(_ json: Any?) -> (metrics: [DeskFact], rows: [DeskRow]) {
  guard let map = opsMap(json) else { return ([], []) }
  let metrics = opsScalarFacts(map, prefix: "")
  var rows: [DeskRow] = []
  for (key, value) in map {
    let list = opsList(value)
    if list.isEmpty { continue }
    for (index, item) in list.enumerated() {
      let realId = opsText(item["id"])
      let title = opsFirst(item, ["name", "businessName", "title", "contactName", "email", "action", "kind", "label", "publicId", "customerName", "target"])
      let subtitle = [opsText(item["phone"]), opsText(item["status"]), opsText(item["city"]), opsText(item["role"]), opsText(item["sellerName"])]
        .filter { !$0.isEmpty }
        .joined(separator: " · ")
      let trailing = opsMoney(item["balanceIqd"]).isEmpty ? opsMoney(item["amountIqd"]).isEmpty ? opsMoney(item["totalIqd"]) : opsMoney(item["amountIqd"]) : opsMoney(item["balanceIqd"])
      let facts = opsScalarFacts(item, prefix: "")
      if title.isEmpty && subtitle.isEmpty && facts.isEmpty { continue }
      let id = realId.isEmpty ? "\(key)-\(index)" : "\(key):\(realId)"
      var stamped = facts
      if !realId.isEmpty {
        stamped.insert(DeskFact(id: "rowId", label: "id", value: realId, numeric: true), at: 0)
      }
      rows.append(DeskRow(id: id, title: title.isEmpty ? (realId.isEmpty ? key : realId) : title, subtitle: subtitle, trailing: trailing, facts: stamped))
    }
  }
  return (metrics, rows)
}

func opsEnrichSeller(_ id: String) async -> [DeskFact] {
  var facts: [DeskFact] = []
  let paths = [
    "/api/platform/organizations/\(id)",
    "/api/platform/organizations/\(id)/finance",
    "/api/platform/organizations/\(id)/risk",
    "/api/platform/organizations/\(id)/ops-summary",
    "/api/platform/organizations/\(id)/store-settings",
  ]
  for path in paths {
    let reply = await OpsHttp.send(path: path)
    guard (200...299).contains(reply.code), let map = opsMap(reply.json) else { continue }
    facts.append(contentsOf: opsScalarFacts(map, prefix: path.split(separator: "/").last.map(String.init) ?? "detail"))
  }
  let products = await OpsHttp.send(path: "/api/platform/products", query: ["sellerId": id, "page": "1", "pageSize": "20"])
  let orders = await OpsHttp.send(path: "/api/platform/orders", query: ["sellerId": id, "page": "1", "pageSize": "20"])
  if let map = opsMap(products.json) {
    facts.append(DeskFact(id: "catalogCount", label: "products", value: "\(opsList(map["items"]).count)", numeric: true))
  }
  if let map = opsMap(orders.json) {
    facts.append(DeskFact(id: "orderCount", label: "orders", value: "\(opsList(map["items"]).count)", numeric: true))
  }
  return facts
}

private func opsSpec(_ section: OpsDeskSection) -> OpsApiSpec {
  switch section {
  case .buyers:
    return OpsApiSpec(loads: [("/api/platform/buyers", ["page": "1", "pageSize": "40"])], acts: [
      OpsApiAct(label: "Active", method: "POST", path: "/api/platform/buyers/{id}/active", body: ["isActive": true], needsId: true),
    ], asks: nil)
  case .bank:
    return OpsApiSpec(loads: [("/api/platform/bank", [:])], acts: [], asks: nil)
  case .inquiries:
    return OpsApiSpec(loads: [("/api/platform/inquiries", ["page": "1", "pageSize": "40"])], acts: [], asks: nil)
  case .dropship:
    return OpsApiSpec(loads: [
      ("/api/platform/dropship/products", ["page": "1", "pageSize": "40"]),
      ("/api/platform/dropship/jobs", [:]),
    ], acts: [
      OpsApiAct(label: "Process queue", method: "POST", path: "/api/platform/dropship/process", body: [:], needsId: false),
    ], asks: nil)
  case .owners:
    return OpsApiSpec(loads: [("/api/platform/owners", [:])], acts: [
      OpsApiAct(label: "Deactivate", method: "POST", path: "/api/platform/owners/{id}/active", body: ["isActive": false], needsId: true),
    ], asks: nil)
  case .categories:
    return OpsApiSpec(loads: [("/api/platform/categories", [:])], acts: [], asks: nil)
  case .applications:
    return OpsApiSpec(loads: [("/api/platform/supplier-applications", [:])], acts: [
      OpsApiAct(label: "Reviewing", method: "PATCH", path: "/api/platform/supplier-applications/{id}", body: ["status": "REVIEWING"], needsId: true),
      OpsApiAct(label: "Approved", method: "PATCH", path: "/api/platform/supplier-applications/{id}", body: ["status": "APPROVED"], needsId: true),
      OpsApiAct(label: "Rejected", method: "PATCH", path: "/api/platform/supplier-applications/{id}", body: ["status": "REJECTED"], needsId: true),
    ], asks: nil)
  case .kyc:
    return OpsApiSpec(loads: [("/api/platform/kyc/sellers", ["status": "PENDING_REVIEW"])], acts: [
      OpsApiAct(label: "Approve", method: "POST", path: "/api/platform/kyc/sellers/{id}/approve", body: [:], needsId: true),
      OpsApiAct(label: "Reject", method: "POST", path: "/api/platform/kyc/sellers/{id}/reject", body: ["rejectionReason": "incomplete"], needsId: true),
      OpsApiAct(label: "Suspend", method: "POST", path: "/api/platform/kyc/sellers/{id}/suspend", body: [:], needsId: true),
    ], asks: nil)
  case .people:
    return OpsApiSpec(loads: [], acts: [
      OpsApiAct(label: "Ban device", method: "POST", path: "/api/platform/people/device-ban", body: ["active": true], needsId: true),
    ], asks: "id")
  case .audit:
    return OpsApiSpec(loads: [("/api/platform/audit-logs", ["page": "1", "pageSize": "50"])], acts: [], asks: nil)
  case .security:
    return OpsApiSpec(loads: [
      ("/api/platform/security-audit/history", ["page": "1", "pageSize": "30"]),
      ("/api/platform/security-audit/schedule", [:]),
      ("/api/platform/security-audit/targets", [:]),
    ], acts: [
      OpsApiAct(label: "Scan self", method: "POST", path: "/api/platform/security-audit/self", body: [:], needsId: false),
    ], asks: nil)
  case .support:
    return OpsApiSpec(loads: [("/api/platform/support-desk/invites", [:])], acts: [
      OpsApiAct(label: "New link", method: "POST", path: "/api/platform/support-desk/invites", body: ["expiresInHours": 24, "maxUses": 5, "oneTime": false], needsId: false),
      OpsApiAct(label: "Revoke", method: "POST", path: "/api/platform/support-desk/invites/{id}/revoke", body: [:], needsId: true),
    ], asks: nil)
  case .installLinks:
    return OpsApiSpec(loads: [("/api/platform/install-invites", [:])], acts: [
      OpsApiAct(label: "Buyer link", method: "POST", path: "/api/platform/install-invites", body: ["audience": "buyer", "artifact": "android", "expiresInHours": 24, "maxUses": 5, "oneTime": false], needsId: false),
      OpsApiAct(label: "Revoke", method: "POST", path: "/api/platform/install-invites/{id}/revoke", body: [:], needsId: true),
    ], asks: nil)
  case .settings:
    return OpsApiSpec(loads: [
      ("/api/platform/settings", [:]),
      ("/api/platform/remote-config", [:]),
      ("/api/platform/marketplace/feature-flags", [:]),
    ], acts: [], asks: nil)
  case .monetization:
    return OpsApiSpec(loads: [
      ("/api/platform/monetization/settings", [:]),
      ("/api/platform/monetization/memberships", [:]),
      ("/api/platform/monetization/promotions", [:]),
    ], acts: [], asks: nil)
  case .health:
    return OpsApiSpec(loads: [("/api/platform/health-ops", [:])], acts: [], asks: nil)
  case .account:
    return OpsApiSpec(loads: [("/api/platform/me", [:])], acts: [], asks: nil)
  case .serviceEvents:
    return OpsApiSpec(loads: [("/api/platform/services/events", ["page": "1", "pageSize": "40"])], acts: [
      OpsApiAct(label: "Resend code", method: "POST", path: "/api/platform/services/otp/resend", body: ["app": "buyer", "purpose": "login", "channel": "whatsapp"], needsId: false),
      OpsApiAct(label: "Reset limit", method: "POST", path: "/api/platform/services/abuse/reset", body: ["keyType": "phone", "action": "otp_start"], needsId: false),
    ], asks: "phone")
  case .search:
    return OpsApiSpec(loads: [], acts: [], asks: "q")
  default:
    return OpsApiSpec(loads: [], acts: [], asks: nil)
  }
}

struct OpsRestPage: View {
  let section: OpsDeskSection
  var body: some View { OpsApiPage(section: section) }
}

private struct OpsApiPage: View {
  let section: OpsDeskSection
  @State private var phase = DeskPhase.loading
  @State private var metrics: [DeskFact] = []
  @State private var rows: [DeskRow] = []
  @State private var selected: DeskRow?
  @State private var query = ""
  @State private var note = ""
  @State private var busy = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  private var copy: OpsDeskCopy { OpsDeskCopy.current() }
  private var spec: OpsApiSpec { opsSpec(section) }

  var body: some View {
    ZStack {
      VStack(alignment: .leading, spacing: 8) {
        if spec.asks != nil {
          HStack {
            TextField(copy.t("search"), text: $query)
              .padding(12)
              .background(Color.white)
              .clipShape(Capsule())
            Button(copy.t("search")) { load() }
              .foregroundStyle(Color.white)
              .padding(.horizontal, 12)
              .padding(.vertical, 10)
              .background(Color(red: 225 / 255, green: 29 / 255, blue: 72 / 255))
              .clipShape(Capsule())
          }
          .padding(.horizontal, 20)
        }
        ScrollView(.horizontal, showsIndicators: false) {
          HStack {
            ForEach(Array(spec.acts.filter { !$0.needsId }.enumerated()), id: \.offset) { _, act in
              Button(act.label) { run(act, row: nil) }
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color(red: 225 / 255, green: 29 / 255, blue: 72 / 255))
                .foregroundStyle(Color.white)
                .clipShape(Capsule())
                .disabled(busy)
            }
          }
          .padding(.horizontal, 20)
        }
        switch phase {
        case .loading:
          ProgressView().tint(Color(red: 225 / 255, green: 29 / 255, blue: 72 / 255)).frame(maxWidth: .infinity, maxHeight: .infinity)
        case .notLoaded:
          Text(copy.t("not_loaded")).padding(20)
        case .failed:
          VStack(alignment: .leading) {
            Text(copy.t("not_loaded"))
            Button(copy.t("retry")) { load() }
          }
          .padding(20)
        case .ready:
          if metrics.isEmpty && rows.isEmpty {
            Text(copy.t("empty")).padding(20)
          } else {
            ScrollView {
              LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], spacing: 8) {
                ForEach(metrics) { fact in
                  VStack(alignment: .leading, spacing: 4) {
                    Text(fact.label).font(.system(size: 12, weight: .bold)).foregroundStyle(Color(red: 87 / 255, green: 83 / 255, blue: 78 / 255))
                    Text(fact.value).font(.system(size: 16, weight: .bold)).monospacedDigit()
                  }
                  .frame(maxWidth: .infinity, alignment: .leading)
                  .padding(12)
                  .background(Color.white)
                  .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
              }
              .padding(.horizontal, 20)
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
                        Text(row.trailing).monospacedDigit().foregroundStyle(Color(red: 225 / 255, green: 29 / 255, blue: 72 / 255))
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
          ForEach(Array(spec.acts.filter { $0.needsId }.enumerated()), id: \.offset) { _, act in
            Button(act.label) { run(act, row: selected) }
              .disabled(busy)
          }
          if section == .sellers, let id = selected.facts.first(where: { $0.id == "rowId" })?.value {
            Button(copy.lang == .ckb ? "وردەکاری" : "Details") {
              Task {
                let extra = await opsEnrichSeller(id)
                if self.selected?.id == selected.id {
                  self.selected = DeskRow(id: selected.id, title: selected.title, subtitle: selected.subtitle, trailing: selected.trailing, facts: selected.facts + extra)
                }
              }
            }
          }
          if !note.isEmpty { Text(note).foregroundStyle(Color(red: 225 / 255, green: 29 / 255, blue: 72 / 255)) }
        }
        .transition(.move(edge: copy.rtl ? .leading : .trailing))
      }
    }
    .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.78), value: selected?.id)
    .task { if section != .people && section != .search { load() } }
  }

  private func load() {
    phase = .loading
    let asked = query.trimmingCharacters(in: .whitespacesAndNewlines)
    Task {
      if let key = spec.asks, section == .people || section == .search {
        if asked.isEmpty { phase = .ready; metrics = []; rows = []; return }
        let path = section == .people ? "/api/platform/people" : "/api/platform/search"
        let reply = await OpsHttp.send(path: path, query: [key: asked])
        apply([reply])
        return
      }
      if section == .serviceEvents {
        var queryItems = ["page": "1", "pageSize": "40"]
        if !asked.isEmpty { queryItems["phone"] = asked }
        let reply = await OpsHttp.send(path: "/api/platform/services/events", query: queryItems)
        apply([reply])
        return
      }
      var replies: [OpsHttp.Reply] = []
      for load in spec.loads {
        replies.append(await OpsHttp.send(path: load.0, query: load.1))
      }
      apply(replies)
    }
  }

  private func apply(_ replies: [OpsHttp.Reply]) {
    if replies.contains(where: { $0.code == 401 || $0.code == 403 }) {
      phase = .notLoaded
      metrics = []
      rows = []
      return
    }
    if replies.allSatisfy({ !(200...299).contains($0.code) }) {
      phase = .failed
      return
    }
    var metrics: [DeskFact] = []
    var rows: [DeskRow] = []
    for reply in replies where (200...299).contains(reply.code) {
      let collected = opsCollect(reply.json)
      metrics.append(contentsOf: collected.metrics)
      rows.append(contentsOf: collected.rows)
    }
    self.metrics = metrics
    self.rows = rows
    phase = .ready
  }

  private func run(_ act: OpsApiAct, row: DeskRow?) {
    guard !busy else { return }
    let id = row?.facts.first { $0.id == "rowId" }?.value ?? ""
    if act.needsId && id.isEmpty { return }
    var body = act.body
    if section == .people && !id.isEmpty { body["id"] = id }
    if section == .serviceEvents && !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      let phone = query.trimmingCharacters(in: .whitespacesAndNewlines)
      body["phone"] = phone
      body["raw"] = phone
    }
    busy = true
    note = ""
    let path = act.path.replacingOccurrences(of: "{id}", with: id)
    Task {
      let reply = await OpsHttp.send(path: path, method: act.method, body: body)
      busy = false
      if reply.code == 401 || reply.code == 403 { phase = .notLoaded; return }
      note = (200...299).contains(reply.code) ? "" : copy.t("sign_in_failed")
      if (200...299).contains(reply.code) { load() }
    }
  }
}
