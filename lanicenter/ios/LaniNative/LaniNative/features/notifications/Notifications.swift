import CoreFoundation
import Foundation
import SwiftUI
import UserNotifications

enum LaniNotificationPaths {
  static let orders = "api/storefront/orders"
  static let pushConfig = "api/storefront/push-config"
  static let pushToken = "api/storefront/push-token"
}

struct LaniEngagementNote: Identifiable, Hashable {
  let title: String
  let body: String
  let route: String
  let at: Int64
  var id: String { "\(at)|\(title)|\(body)|\(route)" }
}

struct LaniNoticeOrder: Identifiable, Hashable {
  let id: String
  let status: String
  let total: String?
  var rowId: String { id.isEmpty ? "blank-\(status)-\(total ?? "")" : id }
}

struct LaniOrderChange: Hashable {
  let orderId: String
  let status: String
}

final class LaniNotifications: ObservableObject {
  static let shared = LaniNotifications()

  @Published var hint: String?
  @Published var hintOrderId: String?
  @Published var pendingOrderId: String?
  @Published var pendingRoute: String?
  @Published var permissionDenied = false

  var onOpenOrder: ((String) -> Void)?
  var onOpenRoute: ((String) -> Void)?

  private let inboxKey = "flutter.lani_engagement_inbox_v1"
  private let alertsKey = "flutter.lani_notify_orders_v1"
  private let statusKey = "flutter.lani_order_status_map_v1"
  private let defaults = UserDefaults.standard
  private let session: URLSession = {
    let config = URLSessionConfiguration.ephemeral
    config.timeoutIntervalForRequest = 300
    config.timeoutIntervalForResource = 86_400
    config.requestCachePolicy = .reloadIgnoringLocalCacheData
    return URLSession(configuration: config)
  }()

  private var pollTask: Task<Void, Never>?
  private var pumpTask: Task<Void, Never>?
  private var checking = false
  private var askedPermission = false
  private var active = false
  private var pumpGen = 0
  private var backoff = 2
  private var topic: String?
  private var sseURL: URL?
  private var fcmToken: String?
  private var seenIds: [String] = []
  private var seenSet = Set<String>()

  private init() {}

  var orderAlerts: Bool {
    get {
      if defaults.object(forKey: alertsKey) == nil { return true }
      return defaults.bool(forKey: alertsKey)
    }
    set { defaults.set(newValue, forKey: alertsKey) }
  }

  var remotePushActive: Bool {
    let ntfy = active && !(topic ?? "").isEmpty
    let fcm = !(fcmToken ?? "").isEmpty
    return ntfy || fcm
  }

  func start(fcmToken: String? = nil) {
    if let fcmToken, !fcmToken.isEmpty { self.fcmToken = fcmToken }
    UNUserNotificationCenter.current().delegate = LaniNotificationDelegate.shared
    pollTask?.cancel()
    pollTask = Task { [weak self] in
      guard let self else { return }
      await self.syncPush()
      guard LaniSession.signedIn else { return }
      await self.checkAlerts()
      while !Task.isCancelled {
        let seconds: UInt64 = self.remotePushActive ? 180 : 45
        try? await Task.sleep(nanoseconds: seconds * 1_000_000_000)
        if Task.isCancelled || !LaniSession.signedIn { return }
        await self.checkAlerts()
      }
    }
  }

  func stop() {
    pollTask?.cancel()
    pollTask = nil
    stopNtfy(keepFlags: false)
  }

  func clearPush() async {
    let ntfy = topic
    let fcm = fcmToken
    stop()
    if let ntfy, !ntfy.isEmpty { await deleteToken(ntfy) }
    if let fcm, !fcm.isEmpty { await deleteToken(fcm) }
    fcmToken = nil
  }

  func setOrderAlerts(_ enabled: Bool) async {
    if enabled {
      let allowed = await requestPermission()
      if !allowed {
        await MainActor.run { self.permissionDenied = true }
        return
      }
      await MainActor.run { self.permissionDenied = false }
    }
    orderAlerts = enabled
    await syncPush()
  }

  func loadNotes() -> [LaniEngagementNote] {
    guard let raw = defaults.string(forKey: inboxKey), !raw.isEmpty,
          let data = raw.data(using: .utf8),
          let rows = try? JSONSerialization.jsonObject(with: data) as? [Any] else {
      return []
    }
    return rows.compactMap(Self.note(from:))
  }

  func addNote(title: String, body: String, route: String) {
    if title.isEmpty && body.isEmpty { return }
    let now = Int64(Date().timeIntervalSince1970 * 1000)
    let current = loadNotes()
    if current.contains(where: { $0.title == title && $0.body == body && now - $0.at < 3_600_000 }) {
      return
    }
    let dest = route.hasPrefix("/") ? route : "/"
    let next = [LaniEngagementNote(title: title, body: body, route: dest, at: now)] + current
    let capped = Array(next.prefix(30))
    let objects: [[String: Any]] = capped.map {
      ["title": $0.title, "body": $0.body, "route": $0.route, "at": NSNumber(value: $0.at)]
    }
    guard let data = try? JSONSerialization.data(withJSONObject: objects),
          let text = String(data: data, encoding: .utf8) else { return }
    defaults.set(text, forKey: inboxKey)
  }

  func fetchOrders() async throws -> [LaniNoticeOrder] {
    let body = try await LaniAPI.data(path: LaniNotificationPaths.orders)
    guard let obj = body as? [String: Any] else { throw LaniAPIError.failed }
    guard let items = obj["items"] as? [Any] else { return [] }
    return items.compactMap { row in
      guard let map = row as? [String: Any] else { return nil }
      return LaniNoticeOrder(
        id: Self.text(map["id"]),
        status: Self.text(map["status"]),
        total: Self.totalText(map["total"])
      )
    }
  }

  func detectChanges(_ orders: [LaniNoticeOrder]) -> [LaniOrderChange] {
    if !orderAlerts || orders.isEmpty { return [] }
    let prev = loadStatuses()
    var next: [String: String] = [:]
    var changes: [LaniOrderChange] = []
    for order in orders {
      if order.id.isEmpty { continue }
      next[order.id] = order.status
      if let old = prev[order.id], !old.isEmpty, old != order.status {
        changes.append(LaniOrderChange(orderId: order.id, status: order.status))
      }
    }
    saveStatuses(next)
    if prev.isEmpty { return [] }
    return changes
  }

  func checkAlerts() async {
    if checking { return }
    checking = true
    defer { checking = false }
    guard LaniSession.signedIn, orderAlerts else { return }
    do {
      let orders = try await fetchOrders()
      let changes = detectChanges(orders)
      for change in changes {
        await showOrderUpdate(
          orderId: change.orderId,
          title: Self.pushTitle(change.status),
          body: Self.pushBody(orderId: change.orderId, status: change.status)
        )
      }
      if let first = changes.first {
        let line = Self.updatedLine(orderId: first.orderId, status: first.status)
        await MainActor.run {
          self.hint = line
          self.hintOrderId = first.orderId
        }
      }
    } catch {
      return
    }
  }

  func onForeground(data: [String: String], title: String?, body: String?) async {
    let audience = data["audience"]?.lowercased() ?? ""
    let app = data["app"]?.lowercased() ?? ""
    if !audience.isEmpty && audience != "buyer" { return }
    if !app.isEmpty && app != "buyer" { return }
    let resolvedTitle = Self.present(title) ?? Self.present(data["title"]) ?? "Lani"
    let resolvedBody = body ?? data["body"] ?? ""
    if data["type"] == "campaign" {
      let route = data["route"] ?? "/"
      addNote(title: resolvedTitle, body: resolvedBody, route: route)
      await showCampaign(title: resolvedTitle, body: resolvedBody, route: route)
      return
    }
    let orderId = data["orderId"] ?? ""
    if orderId.isEmpty && resolvedBody.isEmpty { return }
    await showOrderUpdate(orderId: orderId.isEmpty ? "order" : orderId, title: resolvedTitle, body: resolvedBody)
  }

  func onBackgroundData(data: [String: String]) async {
    if data["type"] == "campaign" {
      let title = Self.present(data["title"]) ?? "Lani"
      let body = data["body"] ?? ""
      let route = data["route"] ?? "/"
      addNote(title: title, body: body, route: route)
      await showCampaign(title: title, body: body, route: route)
      return
    }
    let orderId = data["orderId"] ?? ""
    let body = data["body"] ?? ""
    if orderId.isEmpty && body.isEmpty { return }
    let title = Self.present(data["title"]) ?? "Lani"
    await showOrderUpdate(orderId: orderId.isEmpty ? "order" : orderId, title: title, body: body)
  }

  func open(payload: String) {
    if payload.hasPrefix("go:") {
      let route = String(payload.dropFirst(3))
      DispatchQueue.main.async {
        self.pendingRoute = route
        self.onOpenRoute?(route)
      }
      return
    }
    DispatchQueue.main.async {
      self.pendingOrderId = payload
      self.onOpenOrder?(payload)
    }
  }

  static func orderStatus(_ status: String) -> String {
    switch status.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
    case "PENDING":
      return "چاوەڕوانکراو"
    case "AWAITING_PAYMENT":
      return "چاوەڕوانی پارەدان"
    case "PROCESSING", "CONFIRMED", "PAID":
      return "پشتڕاستکراوە"
    case "SHIPPED", "DISPATCHED", "OUT_FOR_DELIVERY":
      return "نێردراوە"
    case "DELIVERED":
      return "گەیشتووە"
    case "RETURNED":
      return "داوای گەڕاندنەوە کراوە"
    case "CANCELLED", "CANCELED", "FAILED":
      return "ھەڵوەشاوەتەوە"
    default:
      return "نوێکردنەوەی دۆخ"
    }
  }

  static func orderSubtitle(id: String, total: String?) -> String {
    if id.isEmpty { return "داواکارییەکانم" }
    let short = id.count > 8 ? String(id.prefix(8)) : id
    if let total { return "#\(short) · \(total)" }
    return "#\(short)"
  }

  private func syncPush() async {
    let lang = Self.lang()
    await syncNtfy(lang: lang)
    await syncFcm(lang: lang)
  }

  private func syncNtfy(lang: String) async {
    guard LaniSession.signedIn else {
      stopNtfy(keepFlags: false)
      return
    }
    guard orderAlerts else {
      stopNtfy(keepFlags: false)
      return
    }
    if !askedPermission {
      askedPermission = true
      let allowed = await requestPermission()
      await MainActor.run { self.permissionDenied = !allowed }
    }
    do {
      let body = try await LaniAPI.data(path: LaniNotificationPaths.pushConfig)
      guard let obj = body as? [String: Any],
            let ntfy = obj["ntfy"] as? [String: Any],
            Self.isTrue(ntfy["enabled"]) else {
        stopNtfy(keepFlags: false)
        return
      }
      let nextTopic = Self.text(ntfy["topic"])
      let sse = Self.text(ntfy["sseUrl"])
      guard !nextTopic.isEmpty, !sse.isEmpty, let url = Self.withSinceLatest(sse) else {
        stopNtfy(keepFlags: false)
        return
      }
      let posted = await postToken(nextTopic, platform: "ntfy", lang: lang)
      if !posted { return }
      if sseURL == url && active { return }
      listen(url: url, topic: nextTopic)
    } catch {
      return
    }
  }

  private func syncFcm(lang: String) async {
    guard LaniSession.signedIn, let token = fcmToken, !token.isEmpty else { return }
    if !orderAlerts {
      await deleteToken(token)
      fcmToken = nil
      return
    }
    _ = await postToken(token, platform: "ios", lang: lang)
  }

  private func listen(url: URL, topic: String) {
    stopNtfy(keepFlags: true)
    self.topic = topic
    sseURL = url
    active = true
    backoff = 2
    let gen = pumpGen
    pumpTask = Task { [weak self] in
      await self?.pump(gen)
    }
  }

  private func stopNtfy(keepFlags: Bool) {
    active = false
    pumpGen += 1
    pumpTask?.cancel()
    pumpTask = nil
    if !keepFlags {
      topic = nil
      sseURL = nil
    }
  }

  private func pump(_ gen: Int) async {
    while active, let sseURL, gen == pumpGen {
      do {
        var request = URLRequest(url: sseURL)
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        let (bytes, response) = try await session.bytes(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code != 200 { throw URLError(.badServerResponse) }
        backoff = 2
        for try await line in bytes.lines {
          if !active || gen != pumpGen || Task.isCancelled { break }
          guard line.hasPrefix("data:") else { continue }
          let raw = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
          if raw.isEmpty || raw == "null" { continue }
          await handleNtfy(String(raw))
        }
      } catch {
        if !active || gen != pumpGen || Task.isCancelled { break }
      }
      if !active || gen != pumpGen || Task.isCancelled { break }
      let wait = backoff
      backoff = min(backoff * 2, 60)
      try? await Task.sleep(nanoseconds: UInt64(wait) * 1_000_000_000)
    }
  }

  private func handleNtfy(_ raw: String) async {
    guard let data = raw.data(using: .utf8),
          let map = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
    let event = Self.text(map["event"])
    if event == "open" || event == "keepalive" || event == "poll_request" || event == "subscription" {
      return
    }
    if !event.isEmpty && event != "message" { return }
    let id = Self.text(map["id"])
    if !id.isEmpty {
      if seenSet.contains(id) { return }
      seenSet.insert(id)
      seenIds.append(id)
      while seenIds.count > 80 {
        let old = seenIds.removeFirst()
        seenSet.remove(old)
      }
    }
    if let time = Self.unixSeconds(map["time"]), time > 0 {
      let age = Int64(Date().timeIntervalSince1970) - time
      if age > 45 { return }
    }
    let title = Self.text(map["title"]).isEmpty ? "Lani" : Self.text(map["title"])
    var body = Self.text(map["message"])
    if body.isEmpty { body = Self.text(map["body"]) }
    var orderId = ""
    var type = ""
    var route = "/"
    if let extrasIdx = body.range(of: "\n\n{", options: .backwards) {
      let payload = "{" + String(body[extrasIdx.upperBound...])
      if let extraData = payload.data(using: .utf8),
         let extras = try? JSONSerialization.jsonObject(with: extraData) as? [String: Any] {
        orderId = Self.text(extras["orderId"])
        type = Self.text(extras["type"])
        let parsed = Self.text(extras["route"])
        route = parsed.isEmpty ? "/" : parsed
      }
      body = String(body[..<extrasIdx.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    if type == "campaign" {
      addNote(title: title, body: body, route: route)
      await showCampaign(title: title, body: body, route: route)
      return
    }
    if body.isEmpty && orderId.isEmpty { return }
    await showOrderUpdate(orderId: orderId.isEmpty ? "order" : orderId, title: title, body: body)
  }

  private func postToken(_ token: String, platform: String, lang: String) async -> Bool {
    do {
      _ = try await LaniAPI.send(
        path: LaniNotificationPaths.pushToken,
        method: "POST",
        body: ["token": token, "platform": platform, "lang": lang],
        auth: true
      )
      return true
    } catch {
      return false
    }
  }

  private func deleteToken(_ token: String) async {
    do {
      _ = try await LaniAPI.send(
        path: LaniNotificationPaths.pushToken,
        method: "DELETE",
        body: ["token": token],
        auth: true
      )
    } catch {
      return
    }
  }

  private func requestPermission() async -> Bool {
    let center = UNUserNotificationCenter.current()
    let settings = await center.notificationSettings()
    switch settings.authorizationStatus {
    case .authorized, .provisional, .ephemeral:
      return true
    case .denied:
      return false
    case .notDetermined:
      return (try? await center.requestAuthorization(options: [.alert, .badge, .sound])) ?? false
    @unknown default:
      return false
    }
  }

  private func showOrderUpdate(orderId: String, title: String, body: String) async {
    await show(title: title, body: body, payload: orderId)
  }

  private func showCampaign(title: String, body: String, route: String) async {
    let dest = route.hasPrefix("/") ? route : "/"
    await show(title: title, body: body, payload: "go:\(dest)")
  }

  private func show(title: String, body: String, payload: String) async {
    let content = UNMutableNotificationContent()
    content.title = title
    content.body = body
    content.sound = UNNotificationSound(named: UNNotificationSoundName("lani_order.aiff"))
    content.userInfo = ["payload": payload]
    let request = UNNotificationRequest(identifier: payload, content: content, trigger: nil)
    try? await UNUserNotificationCenter.current().add(request)
  }

  private func loadStatuses() -> [String: String] {
    guard let raw = defaults.string(forKey: statusKey), !raw.isEmpty,
          let data = raw.data(using: .utf8),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      return [:]
    }
    var out: [String: String] = [:]
    for (key, value) in obj { out[key] = Self.text(value) }
    return out
  }

  private func saveStatuses(_ map: [String: String]) {
    guard let data = try? JSONSerialization.data(withJSONObject: map),
          let text = String(data: data, encoding: .utf8) else { return }
    defaults.set(text, forKey: statusKey)
  }

  private static func pushTitle(_ status: String) -> String {
    switch status.uppercased() {
    case "PROCESSING", "CONFIRMED", "PAID":
      return "داواکاری پشتڕاستکرایەوە"
    case "DISPATCHED", "SHIPPED", "OUT_FOR_DELIVERY":
      return "داواکاری نێردرا"
    case "DELIVERED":
      return "داواکاری گەیشت"
    case "CANCELLED", "CANCELED", "FAILED":
      return "داواکاری ھەڵوەشێنرایەوە"
    default:
      return "ئاگاداری دۆخی داواکاری"
    }
  }

  private static func pushBody(orderId: String, status: String) -> String {
    updatedLine(orderId: orderId, status: status)
  }

  private static func updatedLine(orderId: String, status: String) -> String {
    let short = orderId.count > 8 ? String(orderId.prefix(8)) : orderId
    return "داواکاری #\(short): \(orderStatus(status))"
  }

  private static func lang() -> String {
    let stored = UserDefaults.standard.string(forKey: "flutter.sysLang")?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if stored.isEmpty { return "ckb" }
    return String(stored.prefix(16))
  }

  private static func withSinceLatest(_ raw: String) -> URL? {
    guard var parts = URLComponents(string: raw) else { return nil }
    var items = parts.queryItems ?? []
    if let index = items.firstIndex(where: { $0.name == "since" }) {
      items[index].value = "latest"
    } else {
      items.append(URLQueryItem(name: "since", value: "latest"))
    }
    parts.queryItems = items
    return parts.url
  }

  private static func note(from row: Any) -> LaniEngagementNote? {
    guard let map = row as? [String: Any] else { return nil }
    let title = text(map["title"])
    let body = text(map["body"])
    if title.isEmpty && body.isEmpty { return nil }
    let routeRaw = text(map["route"])
    let route = routeRaw.hasPrefix("/") ? routeRaw : "/"
    return LaniEngagementNote(title: title, body: body, route: route, at: int64(map["at"]))
  }

  private static func present(_ value: String?) -> String? {
    guard let value, !value.isEmpty else { return nil }
    return value
  }

  private static func text(_ value: Any?) -> String {
    switch value {
    case let s as String:
      return s
    case let n as NSNumber:
      return n.stringValue
    default:
      return ""
    }
  }

  private static func int64(_ value: Any?) -> Int64 {
    switch value {
    case let n as NSNumber:
      return n.int64Value
    case let s as String:
      return Int64(s) ?? 0
    default:
      return 0
    }
  }

  private static func unixSeconds(_ value: Any?) -> Int64? {
    switch value {
    case let n as NSNumber:
      let raw = n.int64Value
      return raw > 0 ? raw : nil
    case let s as String:
      return Int64(s)
    default:
      return nil
    }
  }

  private static func totalText(_ value: Any?) -> String? {
    if value == nil || value is NSNull { return nil }
    if let n = value as? NSNumber {
      let number = n.doubleValue
      if number == number.rounded() { return String(format: "%.0f", number) }
      return n.stringValue
    }
    if let s = value as? String { return s }
    return nil
  }

  private static func isTrue(_ value: Any?) -> Bool {
    guard let n = value as? NSNumber else { return false }
    return CFGetTypeID(n) == CFBooleanGetTypeID() && n.boolValue
  }
}

private final class LaniNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
  static let shared = LaniNotificationDelegate()

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification
  ) async -> UNNotificationPresentationOptions {
    [.banner, .sound, .badge]
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse
  ) async {
    let payload = response.notification.request.content.userInfo["payload"] as? String ?? ""
    if payload.isEmpty { return }
    LaniNotifications.shared.open(payload: payload)
  }
}

private enum InboxPhase {
  case loading
  case signedOut
  case failed
  case ready
}

struct LaniNotificationsScreen: View {
  var onSignIn: () -> Void = {}
  var onOpenRoute: (String) -> Void = { _ in }

  @ObservedObject private var hub = LaniNotifications.shared
  @State private var phase: InboxPhase = .loading
  @State private var notes: [LaniEngagementNote] = []
  @State private var orders: [LaniNoticeOrder] = []
  @State private var openedOrder: String?

  var body: some View {
    Group {
      switch phase {
      case .loading:
        VStack(spacing: 10) {
          ForEach(0 ..< 4, id: \.self) { _ in
            RoundedRectangle(cornerRadius: 16, style: .continuous)
              .fill(Color.white)
              .frame(height: 72)
          }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
      case .signedOut:
        prompt(
          message: "بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت",
          action: "چوونەژوورەوە / تۆمارکردنی ھەژمار",
          run: onSignIn
        )
      case .failed:
        prompt(
          message: "پەیوەندیت بە ئینتەرنێتەوە نییە. دوای پەیوەستبوونەوە دووبارە ھەوڵبدەرەوە.",
          action: "دووبارە ھەوڵبدەرەوە"
        ) {
          phase = .loading
          Task { await reload() }
        }
      case .ready:
        readyList
      }
    }
    .background(LaniChrome.canvas)
    .navigationTitle("ئاگادارییەکان")
    .navigationBarTitleDisplayMode(.inline)
    .navigationDestination(item: $openedOrder) { id in
      LaniOrderScreen(id: id)
    }
    .task { await reload() }
    .refreshable { await reload() }
    .onAppear(perform: consumePending)
    .onChange(of: hub.pendingOrderId) { _, id in
      guard let id, !id.isEmpty else { return }
      openedOrder = id
      hub.pendingOrderId = nil
    }
  }

  private var readyList: some View {
    let shown = Array(orders.prefix(40))
    return ScrollView {
      LazyVStack(alignment: .leading, spacing: 10) {
        if hub.permissionDenied {
          Text("مۆڵەتی ئاگادارییەکان ڕەتکرایەوە. لە ڕێکخستنەکانی سیستەم چالاکی بکە.")
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(.secondary)
        }
        if let hint = hub.hint {
          Button {
            if let id = hub.hintOrderId, !id.isEmpty { openedOrder = id }
            hub.hint = nil
          } label: {
            card(title: hint, subtitle: "")
          }
          .buttonStyle(LaniSpringButtonStyle())
        }
        if notes.isEmpty && shown.isEmpty && hub.hint == nil {
          Text("ھیچ ئاگادارییەک نییە. نوێکردنەوەی داواکاری لێرە دەردەکەوێت.")
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, 24)
        }
        ForEach(Array(notes.enumerated()), id: \.offset) { _, note in
          Button {
            open(route: note.route)
          } label: {
            card(
              title: note.title.isEmpty ? "ئاگادارییەکان" : note.title,
              subtitle: note.body
            )
          }
          .buttonStyle(LaniSpringButtonStyle())
        }
        ForEach(Array(shown.enumerated()), id: \.offset) { _, order in
          if order.id.isEmpty {
            card(
              title: LaniNotifications.orderStatus(order.status),
              subtitle: LaniNotifications.orderSubtitle(id: order.id, total: order.total)
            )
          } else {
            Button {
              openedOrder = order.id
            } label: {
              card(
                title: LaniNotifications.orderStatus(order.status),
                subtitle: LaniNotifications.orderSubtitle(id: order.id, total: order.total)
              )
            }
            .buttonStyle(LaniSpringButtonStyle())
          }
        }
      }
      .padding(EdgeInsets(top: 12, leading: 16, bottom: 24, trailing: 16))
    }
  }

  private func card(title: String, subtitle: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(title)
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(Color.primary)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
      if !subtitle.isEmpty {
        Text(subtitle)
          .font(.system(size: 14, weight: .medium).monospacedDigit())
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.leading)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
    }
    .padding(16)
    .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
  }

  private func prompt(message: String, action: String, run: @escaping () -> Void) -> some View {
    VStack(spacing: 12) {
      Text(message)
        .font(.system(size: 16, weight: .medium))
        .multilineTextAlignment(.center)
        .foregroundStyle(.secondary)
      Button(action: run) {
        Text(action)
          .font(.system(size: 16, weight: .semibold))
          .foregroundStyle(.white)
          .padding(.horizontal, 18)
          .padding(.vertical, 12)
          .background(LaniChrome.ocean, in: Capsule())
      }
      .buttonStyle(LaniSpringButtonStyle())
    }
    .padding(24)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private func open(route: String) {
    let prefix = "/orders/"
    if route.hasPrefix(prefix) {
      let id = String(route.dropFirst(prefix.count))
      if !id.isEmpty && !id.contains("/") {
        openedOrder = id
        return
      }
    }
    hub.pendingRoute = route
    onOpenRoute(route)
  }

  private func consumePending() {
    if let id = hub.pendingOrderId, !id.isEmpty {
      openedOrder = id
      hub.pendingOrderId = nil
    }
  }

  private func reload() async {
    hub.start()
    guard LaniSession.signedIn else {
      phase = .signedOut
      notes = []
      orders = []
      return
    }
    if phase != .ready { phase = .loading }
    do {
      let loaded = try await hub.fetchOrders()
      notes = hub.loadNotes()
      orders = loaded
      phase = .ready
    } catch {
      phase = .failed
    }
  }
}
