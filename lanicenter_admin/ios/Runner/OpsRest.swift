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
    return OpsApiSpec(loads: [("/api/platform/bank", [:])], acts: [
      OpsApiAct(label: "Adjust", method: "POST", path: "/api/platform/bank/adjust", body: [:], needsId: false),
    ], asks: "kind|id|direction|amount|provider|note")
  case .inquiries:
    return OpsApiSpec(loads: [("/api/platform/inquiries", ["page": "1", "pageSize": "40"])], acts: [], asks: nil)
  case .dropship:
    return OpsApiSpec(loads: [
      ("/api/platform/dropship/products", ["page": "1", "pageSize": "40"]),
      ("/api/platform/dropship/jobs", [:]),
    ], acts: [
      OpsApiAct(label: "Process queue", method: "POST", path: "/api/platform/dropship/process", body: [:], needsId: false),
      OpsApiAct(label: "Explore", method: "POST", path: "/api/platform/dropship/explore", body: [:], needsId: false),
      OpsApiAct(label: "Add URL", method: "POST", path: "/api/platform/dropship/add-from-url", body: [:], needsId: false),
      OpsApiAct(label: "Create", method: "POST", path: "/api/platform/dropship/products", body: [:], needsId: false),
      OpsApiAct(label: "Repair titles", method: "POST", path: "/api/platform/dropship/repair-titles-bulk", body: [:], needsId: false),
    ], asks: "query|url|name|price")
  case .owners:
    return OpsApiSpec(loads: [("/api/platform/owners", [:])], acts: [
      OpsApiAct(label: "Deactivate", method: "POST", path: "/api/platform/owners/{id}/active", body: ["isActive": false], needsId: true),
      OpsApiAct(label: "Create owner", method: "POST", path: "/api/platform/owners", body: [:], needsId: false),
    ], asks: "name|email|password")
  case .categories:
    return OpsApiSpec(loads: [("/api/platform/categories", [:])], acts: [
      OpsApiAct(label: "Create", method: "POST", path: "/api/platform/categories", body: [:], needsId: false),
      OpsApiAct(label: "Rename", method: "PUT", path: "/api/platform/categories/{id}", body: [:], needsId: true),
      OpsApiAct(label: "Delete", method: "DELETE", path: "/api/platform/categories/{id}", body: [:], needsId: true),
      OpsApiAct(label: "Attributes", method: "GET", path: "/api/platform/categories/{id}/attributes", body: [:], needsId: true),
      OpsApiAct(label: "Add attribute", method: "POST", path: "/api/platform/categories/{id}/attributes", body: [:], needsId: true),
    ], asks: "name|type")
  case .applications:
    return OpsApiSpec(loads: [("/api/platform/supplier-applications", [:])], acts: [
      OpsApiAct(label: "Reviewing", method: "PATCH", path: "/api/platform/supplier-applications/{id}", body: ["status": "REVIEWING"], needsId: true),
      OpsApiAct(label: "Approved", method: "PATCH", path: "/api/platform/supplier-applications/{id}", body: ["status": "APPROVED"], needsId: true),
      OpsApiAct(label: "Rejected", method: "PATCH", path: "/api/platform/supplier-applications/{id}", body: ["status": "REJECTED"], needsId: true),
      OpsApiAct(label: "Provision", method: "POST", path: "/api/platform/supplier-applications/{id}/provision", body: [:], needsId: true),
    ], asks: "email|password|name")
  case .kyc:
    return OpsApiSpec(loads: [("/api/platform/kyc/sellers", ["status": "PENDING_REVIEW"])], acts: [
      OpsApiAct(label: "Approve", method: "POST", path: "/api/platform/kyc/sellers/{id}/approve", body: [:], needsId: true),
      OpsApiAct(label: "Reject", method: "POST", path: "/api/platform/kyc/sellers/{id}/reject", body: [:], needsId: true),
      OpsApiAct(label: "Suspend", method: "POST", path: "/api/platform/kyc/sellers/{id}/suspend", body: [:], needsId: true),
      OpsApiAct(label: "Document", method: "GET", path: "/api/platform/kyc/sellers/{id}/documents/{doc}/file", body: [:], needsId: true),
    ], asks: "doc")
  case .people:
    return OpsApiSpec(loads: [], acts: [
      OpsApiAct(label: "Ban device", method: "POST", path: "/api/platform/people/device-ban", body: ["active": true], needsId: true),
      OpsApiAct(label: "Notify", method: "POST", path: "/api/platform/people/notify", body: [:], needsId: true),
      OpsApiAct(label: "Edit profile", method: "POST", path: "/api/platform/people/profile", body: [:], needsId: true),
    ], asks: "id|kind|name")
  case .audit:
    return OpsApiSpec(loads: [("/api/platform/audit-logs", ["page": "1", "pageSize": "50"])], acts: [
      OpsApiAct(label: "CSV", method: "GET", path: "/api/platform/audit-logs/export", body: [:], needsId: false),
    ], asks: nil)
  case .security:
    return OpsApiSpec(loads: [
      ("/api/platform/security-audit/history", ["page": "1", "pageSize": "30"]),
      ("/api/platform/security-audit/schedule", [:]),
      ("/api/platform/security-audit/targets", [:]),
    ], acts: [
      OpsApiAct(label: "Scan self", method: "POST", path: "/api/platform/security-audit/self", body: [:], needsId: false),
      OpsApiAct(label: "Scan URL", method: "POST", path: "/api/platform/security-audit/url", body: [:], needsId: false),
      OpsApiAct(label: "PDF", method: "GET", path: "/api/platform/security-audit/{id}/pdf", body: [:], needsId: true),
      OpsApiAct(label: "Diff", method: "GET", path: "/api/platform/security-audit/{id}/diff", body: [:], needsId: true),
      OpsApiAct(label: "Delete", method: "DELETE", path: "/api/platform/security-audit/{id}", body: [:], needsId: true),
      OpsApiAct(label: "Rescan", method: "POST", path: "/api/platform/security-audit/{id}/rescan", body: [:], needsId: true),
    ], asks: "url")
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
    ], acts: [
      OpsApiAct(label: "Save settings", method: "POST", path: "/api/platform/settings", body: [:], needsId: false),
      OpsApiAct(label: "Save remote", method: "PUT", path: "/api/platform/remote-config", body: [:], needsId: false),
    ], asks: "key|value")
  case .monetization:
    return OpsApiSpec(loads: [
      ("/api/platform/monetization/settings", [:]),
      ("/api/platform/monetization/memberships", [:]),
      ("/api/platform/monetization/promotions", [:]),
    ], acts: [
      OpsApiAct(label: "Save", method: "PUT", path: "/api/platform/monetization/settings", body: [:], needsId: false),
      OpsApiAct(label: "Coupon", method: "POST", path: "/api/platform/coupons", body: [:], needsId: false),
    ], asks: "code|type|value")
  case .health:
    return OpsApiSpec(loads: [("/api/platform/health-ops", [:])], acts: [], asks: nil)
  case .account:
    return OpsApiSpec(loads: [("/api/platform/me", [:])], acts: [
      OpsApiAct(label: "TOTP setup", method: "POST", path: "/api/platform/totp/setup", body: [:], needsId: false),
      OpsApiAct(label: "TOTP confirm", method: "POST", path: "/api/platform/totp/confirm", body: [:], needsId: false),
      OpsApiAct(label: "TOTP disable", method: "POST", path: "/api/platform/totp/disable", body: [:], needsId: false),
    ], asks: "code|password")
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
  @State private var payloads: [String: Any] = [:]
  @State private var kycShots: [OpsKycShot] = []
  @State private var kycZoom: UIImage?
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
          if section == .kyc {
            ForEach(kycShots) { shot in
              VStack(alignment: .leading, spacing: 6) {
                if !shot.kind.isEmpty { Text(shot.kind).font(.system(size: 13, weight: .semibold)) }
                if let image = shot.image {
                  Button { kycZoom = image } label: {
                    Image(uiImage: image)
                      .resizable()
                      .scaledToFill()
                      .frame(maxWidth: .infinity)
                      .frame(height: shot.kind == "SELFIE_WITH_ID" ? 220 : 160)
                      .clipped()
                      .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                  }
                  .buttonStyle(.plain)
                } else {
                  Button(copy.lang == .ckb ? "بینینی بەڵگەنامە" : "Open the document") {
                    Task { await reloadKyc(shot.id) }
                  }
                }
              }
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
    .overlay {
      if let image = kycZoom {
        ZStack {
          Color.black.ignoresSafeArea()
          Image(uiImage: image).resizable().scaledToFit().padding(16)
        }
        .onTapGesture { kycZoom = nil }
      }
    }
    .onChange(of: selected?.id) { id in
      kycShots = []
      kycZoom = nil
      guard let id, section == .buyers || section == .kyc else { return }
      Task { await enrich(id) }
    }
    .task { if section != .people && section != .search { load() } }
  }

  private func load() {
    phase = .loading
    let asked = query.trimmingCharacters(in: .whitespacesAndNewlines)
    Task {
      if spec.asks != nil, section == .people || section == .search {
        if asked.isEmpty { phase = .ready; metrics = []; rows = []; return }
        let path = section == .people ? "/api/platform/people" : "/api/platform/search"
        let value = section == .people ? String(asked.split(separator: "|").first ?? "") : asked
        let key = section == .people ? "id" : "q"
        let reply = await OpsHttp.send(path: path, query: [key: value])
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
      var bag: [String: Any] = [:]
      for load in spec.loads {
        let reply = await OpsHttp.send(path: load.0, query: load.1)
        if let json = reply.json { bag[load.0] = json }
        replies.append(reply)
      }
      payloads = bag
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
      let source: Any? = reply.json is [Any] ? ["items": reply.json as Any] : reply.json
      let collected = opsCollect(source)
      metrics.append(contentsOf: collected.metrics)
      rows.append(contentsOf: collected.rows)
    }
    self.metrics = metrics
    self.rows = rows
    phase = .ready
  }

  private func enrich(_ id: String) async {
    if section == .buyers {
      let reply = await OpsHttp.send(path: "/api/platform/buyers/\(id)")
      guard (200...299).contains(reply.code), let root = opsMap(reply.json), let row = selected, row.id == id else { return }
      let buyer = opsMap(root["buyer"]) ?? root
      selected = DeskRow(id: row.id, title: row.title, subtitle: row.subtitle, trailing: row.trailing, facts: row.facts + opsScalarFacts(buyer, prefix: "buyer"))
    }
    if section == .kyc {
      let sellerId = selected?.facts.first { $0.id == "rowId" }?.value ?? String(id.split(separator: ":").last ?? Substring(id))
      guard !sellerId.isEmpty else { return }
      let reply = await OpsHttp.send(path: "/api/platform/kyc/sellers/\(sellerId)")
      guard (200...299).contains(reply.code), let root = opsMap(reply.json), let row = selected, row.id == id else { return }
      let documents = opsList(root["documents"]).compactMap { item -> (String, String)? in
        let docId = opsText(item["id"])
        if docId.isEmpty { return nil }
        return (docId, opsText(item["kind"]))
      }
      var facts = row.facts + opsScalarFacts(root, prefix: "kyc")
      let listed = documents.map(\.0).joined(separator: ", ")
      if !listed.isEmpty { facts.append(DeskFact(id: "docs", label: "documents", value: listed, numeric: true)) }
      selected = DeskRow(id: row.id, title: row.title, subtitle: row.subtitle, trailing: row.trailing, facts: facts)
      var shots: [OpsKycShot] = []
      for (docId, kind) in documents {
        let file = await OpsHttp.bytes(path: "/api/platform/kyc/sellers/\(sellerId)/documents/\(docId)/file")
        let image = (200...299).contains(file.0) ? UIImage(data: file.1) : nil
        shots.append(OpsKycShot(id: docId, kind: kind, image: image))
      }
      if selected?.id == id { kycShots = shots }
    }
  }

  private func reloadKyc(_ docId: String) async {
    let sellerId = selected?.facts.first { $0.id == "rowId" }?.value ?? ""
    guard !sellerId.isEmpty, !docId.isEmpty else { return }
    let file = await OpsHttp.bytes(path: "/api/platform/kyc/sellers/\(sellerId)/documents/\(docId)/file")
    let image = (200...299).contains(file.0) ? UIImage(data: file.1) : nil
    if let index = kycShots.firstIndex(where: { $0.id == docId }) {
      kycShots[index] = OpsKycShot(id: docId, kind: kycShots[index].kind, image: image)
    }
    if let image { kycZoom = image }
  }

  private func bits() -> [String] {
    query.split(separator: "|").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
  }

  private func run(_ act: OpsApiAct, row: DeskRow?) {
    guard !busy else { return }
    let id = row?.facts.first { $0.id == "rowId" }?.value ?? ""
    if act.needsId && id.isEmpty { return }
    let filled = opsActionBody(act: act, id: id, bits: bits(), payloads: payloads)
    if filled == nil { note = copy.t("sign_in_failed"); return }
    var body = filled ?? [:]
    if section == .people && !id.isEmpty { body["id"] = id }
    if section == .serviceEvents, let phone = bits().first {
      body["phone"] = phone
      body["raw"] = phone
    }
    busy = true
    note = ""
    var path = act.path.replacingOccurrences(of: "{id}", with: id)
    if path.contains("{doc}") {
      let doc = bits().first ?? ""
      if doc.isEmpty { busy = false; note = copy.t("sign_in_failed"); return }
      path = path.replacingOccurrences(of: "{doc}", with: doc)
    }
    Task {
      if act.method == "GET" && path.contains("/documents/") && path.hasSuffix("/file") {
        let file = await OpsHttp.bytes(path: path)
        busy = false
        if file.0 == 401 || file.0 == 403 { phase = .notLoaded; return }
        guard (200...299).contains(file.0), let image = UIImage(data: file.1) else {
          note = copy.t("sign_in_failed")
          return
        }
        kycZoom = image
        return
      }
      if act.method == "GET" && path.contains("/audit-logs/export") {
        let file = await OpsHttp.bytes(path: path)
        busy = false
        if file.0 == 401 || file.0 == 403 { phase = .notLoaded; return }
        guard (200...299).contains(file.0) else { note = copy.t("sign_in_failed"); return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("platform-audit.csv")
        do {
          try file.1.write(to: url, options: .atomic)
          OpsCsvHost.shared.present(url)
          note = copy.lang == .ckb ? "ھەناردن پاشەکەوت کرا" : "Export saved"
        } catch {
          note = copy.t("sign_in_failed")
        }
        return
      }
      if act.method == "GET" && path.contains("/pdf") {
        let counted = await OpsHttp.byteCount(path: path)
        busy = false
        if counted.0 == 401 || counted.0 == 403 { phase = .notLoaded; return }
        note = (200...299).contains(counted.0) ? "\(counted.1)" : copy.t("sign_in_failed")
        return
      }
      let reply = await OpsHttp.send(path: path, method: act.method, body: act.method == "GET" || act.method == "DELETE" ? nil : body)
      busy = false
      if reply.code == 401 || reply.code == 403 { phase = .notLoaded; return }
      if path.contains("/diff") || path.hasSuffix("/attributes"), var current = selected {
        let shown = opsMap(reply.json) ?? ((reply.json as? [Any]).map { ["items": $0] })
        if let shown {
          current = DeskRow(id: current.id, title: current.title, subtitle: current.subtitle, trailing: current.trailing, facts: current.facts + opsScalarFacts(shown, prefix: "detail"))
          selected = current
        }
      }
      if path.hasSuffix("/setup"), let map = opsMap(reply.json) {
        let shown = [opsText(map["otpauthUrl"]), opsText(map["secret"])].filter { !$0.isEmpty }.joined(separator: "\n")
        if !shown.isEmpty { note = shown }
      }
      if note.isEmpty { note = (200...299).contains(reply.code) ? "" : copy.t("sign_in_failed") }
      if (200...299).contains(reply.code) && !path.hasSuffix("/setup") && !path.contains("/diff") && !path.hasSuffix("/attributes") { load() }
    }
  }
}

private func opsActionBody(act: OpsApiAct, id: String, bits: [String], payloads: [String: Any]) -> [String: Any]? {
  if act.method == "GET" || act.method == "DELETE" { return act.body }
  switch act.path {
  case "/api/platform/bank/adjust":
    guard bits.count >= 5, let amount = Int(bits[3]) else { return nil }
    var body: [String: Any] = ["kind": bits[0], "id": bits[1], "direction": bits[2], "amountIqd": amount, "provider": bits[4]]
    if bits.count >= 6 { body["note"] = bits[5] }
    return body
  case "/api/platform/dropship/explore":
    guard let query = bits.first else { return nil }
    return ["query": query, "limit": 8]
  case "/api/platform/dropship/add-from-url":
    guard let url = bits.first else { return nil }
    return ["url": url]
  case "/api/platform/dropship/products":
    guard bits.count >= 2, let price = Int(bits[1]) else { return nil }
    var body: [String: Any] = ["name": bits[0], "retailPriceIqd": price, "sourceStore": "manual", "dropshipStatus": "READY"]
    if bits.count >= 3 { body["sourceUrl"] = bits[2] }
    return body
  case "/api/platform/dropship/repair-titles-bulk":
    guard bits.count >= 2 else { return nil }
    return ["titles": [bits[0]: bits[1]], "dryRun": false]
  case "/api/platform/owners":
    guard bits.count >= 3 else { return nil }
    return ["name": bits[0], "email": bits[1], "password": bits[2], "role": "STAFF"]
  case "/api/platform/categories":
    guard let name = bits.first else { return nil }
    return ["name": name, "nameEn": name, "nameCkb": name, "nameAr": name, "skipAiLocalize": true]
  case "/api/platform/categories/{id}":
    guard let name = bits.first else { return nil }
    return ["name": name, "nameEn": name, "nameCkb": name, "nameAr": name]
  case "/api/platform/categories/{id}/attributes":
    guard let name = bits.first else { return nil }
    return ["attributeName": name, "attributeType": bits.count > 1 ? bits[1] : "text", "isRequired": false, "sortOrder": 0]
  case "/api/platform/supplier-applications/{id}/provision":
    guard bits.count >= 2 else { return nil }
    var body: [String: Any] = ["ownerEmail": bits[0], "ownerPassword": bits[1]]
    if bits.count >= 3 { body["ownerName"] = bits[2] }
    return body
  case "/api/platform/kyc/sellers/{id}/reject":
    return ["rejectionReason": bits.first ?? "incomplete"]
  case "/api/platform/people/notify":
    let rest = bits.first == id ? Array(bits.dropFirst()) : bits
    guard rest.count >= 2 else { return nil }
    return ["audience": "buyer", "id": id, "kind": rest[0], "title": rest[1], "body": rest.count > 2 ? rest[2] : rest[1]]
  case "/api/platform/people/profile":
    let rest = bits.first == id ? Array(bits.dropFirst()) : bits
    guard rest.count >= 2 else { return nil }
    return ["id": id, "kind": rest[0], "name": rest[1]]
  case "/api/platform/security-audit/url":
    guard let url = bits.first else { return nil }
    return ["url": url]
  case "/api/platform/settings":
    guard var settings = opsMap(opsMap(payloads["/api/platform/settings"])?["settings"]) else { return nil }
    if bits.count >= 2 { settings[bits[0]] = bits[1] }
    return ["settings": settings]
  case "/api/platform/remote-config":
    guard var remote = opsMap(payloads["/api/platform/remote-config"]) else { return nil }
    if bits.count >= 2 { remote[bits[0]] = bits[1] }
    return remote
  case "/api/platform/monetization/settings":
    return opsMap(payloads["/api/platform/monetization/settings"])
  case "/api/platform/coupons":
    guard bits.count >= 3, let value = Double(bits[2]) else { return nil }
    return ["code": bits[0], "type": bits[1], "value": value, "minOrderIqd": bits.count > 3 ? Int(bits[3]) ?? 0 : 0]
  case "/api/platform/totp/confirm":
    guard let code = bits.first else { return nil }
    return ["code": code]
  case "/api/platform/totp/disable":
    guard let password = bits.first else { return nil }
    return ["password": password]
  default:
    return act.body
  }
}

struct OpsKycShot: Identifiable {
  let id: String
  let kind: String
  let image: UIImage?
}

final class OpsCsvHost: NSObject, UIDocumentInteractionControllerDelegate {
  static let shared = OpsCsvHost()
  private var controller: UIDocumentInteractionController?

  func present(_ url: URL) {
    let preview = UIDocumentInteractionController(url: url)
    preview.delegate = self
    preview.name = "platform-audit.csv"
    controller = preview
    guard let root = Self.root else { return }
    if !preview.presentPreview(animated: true) {
      preview.presentOptionsMenu(from: root.view.bounds, in: root.view, animated: true)
    }
  }

  func documentInteractionControllerViewControllerForPreview(_ controller: UIDocumentInteractionController) -> UIViewController {
    Self.root ?? UIViewController()
  }

  private static var root: UIViewController? {
    UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows)
      .first { $0.isKeyWindow }?
      .rootViewController
  }
}
