import Foundation
import SwiftUI

/// Dart `CloseDayScreen` plus `CounterNotifier.closeDay`.
/// The screen reads and writes the seller counter snapshot. It does not call HTTP.
enum CloseDayApi {
  static let httpEndpoint = "README missing"

  /// Plugin key for Dart `lani_counter_v1_{sellerId}`.
  static func storageKey(sellerId: String) -> String {
    "flutter.lani_counter_v1_\(CloseDayStore.seller(sellerId))"
  }
}

struct CloseDayScreen: View {
  var sellerId: String
  var role: String
  var fullAccess: Bool
  var lang: String
  var onDone: () -> Void

  @StateObject private var model = CloseDayModel()
  @State private var counted = ""
  @State private var reason = ""

  private var pack: String { CloseDayCopy.pack(lang) }

  var body: some View {
    Group {
      if !model.ready {
        skeleton
      } else if !CloseDayStore.canClose(role: role, fullAccess: fullAccess) {
        note(CloseDayCopy.text("counter_owner_only", pack))
      } else if model.openDay == nil {
        note(CloseDayCopy.text("counter_day_closed", pack))
      } else if let day = model.openDay {
        editor(day)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(CloseDayColor.canvas)
    .environment(\.layoutDirection, CloseDayCopy.rtl(pack) ? .rightToLeft : .leftToRight)
    .task(id: sellerId) {
      counted = ""
      reason = ""
      model.load(sellerId)
    }
  }

  private var skeleton: some View {
    ScrollView {
      VStack(spacing: 12) {
        ForEach(CloseDaySkeleton.rows) { row in
          RoundedRectangle(cornerRadius: row.height > 40 ? 999 : 12, style: .continuous)
            .fill(Color.white)
            .frame(height: row.height)
            .shadow(color: CloseDayColor.shadow, radius: 8, y: 2)
        }
      }
      .padding(EdgeInsets(top: 16, leading: 16, bottom: 32, trailing: 16))
    }
  }

  private func note(_ text: String) -> some View {
    Text(text)
      .font(.system(size: 16, weight: .semibold))
      .foregroundStyle(CloseDayColor.ink)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .padding(16)
  }

  private func editor(_ day: [String: Any]) -> some View {
    let sales = model.sales
    let dayId = CloseDayStore.text(day["id"])
    let expected = CloseDayStore.expectedCash(day: day, sales: sales)
    let card = CloseDayStore.methodTotal(dayId: dayId, method: "card", sales: sales)
    let debt = CloseDayStore.methodTotal(dayId: dayId, method: "debt", sales: sales)
    let typed = !countedTrimmed.isEmpty
    let parsed = Int(countedTrimmed)
    let difference = (parsed ?? 0) - expected
    let needsReason = typed && parsed != nil && difference != 0
    let canClose = typed && parsed != nil && !model.busy && (!needsReason || CloseDayStore.words(reason) >= 3)
    return ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        Text(CloseDayCopy.text("counter_close", pack))
          .font(.system(size: 28, weight: .bold))
          .foregroundStyle(CloseDayColor.ink)
          .lineSpacing(7)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.bottom, 16)
        moneyLine(CloseDayCopy.text("counter_expected", pack), CloseDayMoney.phrase(expected, lang: pack))
        moneyLine(CloseDayCopy.text("counter_card_total", pack), CloseDayMoney.phrase(card, lang: pack))
        moneyLine(CloseDayCopy.text("counter_debt_added", pack), CloseDayMoney.phrase(debt, lang: pack))
        Color.clear.frame(height: 8)
        field(CloseDayCopy.text("counter_counted", pack), text: countedBinding, digits: true)
        if typed, let parsed {
          VStack(alignment: .leading, spacing: 12) {
            Text(CloseDayMoney.phrase(parsed, lang: pack))
              .font(.system(size: 16, weight: .heavy))
              .monospacedDigit()
              .foregroundStyle(CloseDayColor.ink)
            Text("\(CloseDayCopy.text("counter_difference", pack)) \(CloseDayMoney.phrase(difference, lang: pack))")
              .font(.system(size: 18, weight: .heavy))
              .monospacedDigit()
              .foregroundStyle(difference == 0 ? CloseDayColor.ink : CloseDayColor.danger)
          }
          .padding(.top, 8)
          .frame(maxWidth: .infinity, alignment: .leading)
          .transition(.opacity)
        }
        if needsReason {
          VStack(alignment: .leading, spacing: 8) {
            field(CloseDayCopy.text("counter_reason", pack), text: $reason, digits: false)
            Text(CloseDayCopy.text("counter_reason_needed", pack))
              .font(.system(size: 15))
              .foregroundStyle(CloseDayColor.ink2)
              .fixedSize(horizontal: false, vertical: true)
          }
          .padding(.top, 12)
          .frame(maxWidth: .infinity, alignment: .leading)
          .transition(.opacity)
        }
        Button(CloseDayCopy.text("counter_close", pack)) {
          guard let parsed else { return }
          let fail = model.close(countedIqd: parsed, reason: reason)
          if fail == nil { onDone() }
        }
        .buttonStyle(CloseDayButtonStyle())
        .disabled(!canClose)
        .opacity(canClose ? 1 : 0.4)
        .padding(.top, 20)
      }
      .padding(EdgeInsets(top: 16, leading: 16, bottom: 32, trailing: 16))
      .animation(.timingCurve(0.33, 1, 0.68, 1, duration: 0.22), value: countedTrimmed)
      .animation(.timingCurve(0.33, 1, 0.68, 1, duration: 0.22), value: needsReason)
    }
  }

  private var countedTrimmed: String {
    counted.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private var countedBinding: Binding<String> {
    Binding(
      get: { counted },
      set: { counted = CloseDayStore.digits($0) }
    )
  }

  private func moneyLine(_ label: String, _ value: String) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 12) {
      Text(label)
        .font(.system(size: 16, weight: .bold))
        .foregroundStyle(CloseDayColor.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
      Text(value)
        .font(.system(size: 16, weight: .heavy))
        .monospacedDigit()
        .foregroundStyle(CloseDayColor.ink)
    }
    .padding(.bottom, 10)
  }

  private func field(_ label: String, text: Binding<String>, digits: Bool) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(label)
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(CloseDayColor.ink2)
      TextField(label, text: text)
        .textFieldStyle(.plain)
        .keyboardType(digits ? .numberPad : .default)
        .padding(.horizontal, 12)
        .frame(height: 48)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: CloseDayColor.shadow, radius: 8, y: 2)
    }
  }
}

@MainActor
final class CloseDayModel: ObservableObject {
  @Published private(set) var ready = false
  @Published private(set) var busy = false
  @Published private(set) var openDay: [String: Any]?

  private var sellerId = "local"
  private var root: [String: Any] = [:]

  var sales: [Any] { root["sales"] as? [Any] ?? [] }

  func load(_ sellerId: String) {
    self.sellerId = CloseDayStore.seller(sellerId)
    root = CloseDayStore.read(self.sellerId)
    openDay = CloseDayStore.openDay(in: root)
    ready = true
  }

  /// Same results as Dart: nil, "closed", or "reason".
  func close(countedIqd: Int, reason: String) -> String? {
    if busy || openDay == nil { return "closed" }
    guard let day = openDay else { return "closed" }
    let expected = CloseDayStore.expectedCash(day: day, sales: sales)
    if countedIqd != expected && CloseDayStore.words(reason) < 3 { return "reason" }
    busy = true
    var next = root
    next["day"] = NSNull()
    next["lastClosed"] = CloseDayStore.closedRecord(day, countedIqd: countedIqd, reason: reason)
    let saved = CloseDayStore.write(sellerId, next)
    busy = false
    if !saved { return "closed" }
    root = next
    openDay = nil
    return nil
  }
}

enum CloseDayStore {
  static func seller(_ raw: String) -> String {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? "local" : trimmed
  }

  static func canClose(role: String, fullAccess: Bool) -> Bool {
    if fullAccess { return true }
    return role == "SUPER_ADMIN" || role == "ADMIN"
  }

  static func read(_ sellerId: String) -> [String: Any] {
    guard let raw = UserDefaults.standard.string(forKey: CloseDayApi.storageKey(sellerId: sellerId)),
      let data = raw.data(using: .utf8),
      let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { return [:] }
    return object
  }

  static func write(_ sellerId: String, _ object: [String: Any]) -> Bool {
    guard JSONSerialization.isValidJSONObject(object),
      let data = try? JSONSerialization.data(withJSONObject: object),
      let raw = String(data: data, encoding: .utf8)
    else { return false }
    UserDefaults.standard.set(raw, forKey: CloseDayApi.storageKey(sellerId: sellerId))
    return true
  }

  static func openDay(in root: [String: Any]) -> [String: Any]? {
    guard let day = root["day"] as? [String: Any], isOpen(day) else { return nil }
    return day
  }

  static func expectedCash(day: [String: Any], sales: [Any]) -> Int {
    intValue(day["cashOpenIqd"]) + methodTotal(dayId: text(day["id"]), method: "cash", sales: sales)
  }

  static func methodTotal(dayId: String, method: String, sales: [Any]) -> Int {
    var taken = 0
    for item in sales {
      guard let sale = item as? [String: Any] else { continue }
      if text(sale["dayId"]) != dayId { continue }
      let status = sale["status"] == nil || sale["status"] is NSNull ? "queued" : text(sale["status"])
      if status == "rejected" { continue }
      let saleMethod = sale["method"] == nil || sale["method"] is NSNull ? "cash" : text(sale["method"])
      if saleMethod != method { continue }
      taken += intValue(sale["totalIqd"])
    }
    return taken
  }

  static func words(_ value: String) -> Int {
    value.split { $0.isWhitespace }.filter { !$0.isEmpty }.count
  }

  static func digits(_ raw: String) -> String {
    String(raw.unicodeScalars.filter { $0.value >= 48 && $0.value <= 57 })
  }

  static func closedRecord(_ day: [String: Any], countedIqd: Int, reason: String) -> [String: Any] {
    let opened = text(day["openedAt"])
    return [
      "id": text(day["id"]),
      "openedAt": opened.isEmpty ? isoNow() : opened,
      "cashOpenIqd": intValue(day["cashOpenIqd"]),
      "personName": text(day["personName"]),
      "note": text(day["note"]),
      "closedAt": isoNow(),
      "cashCloseIqd": countedIqd,
      "reason": reason.trimmingCharacters(in: .whitespacesAndNewlines),
    ]
  }

  static func text(_ raw: Any?) -> String {
    if raw == nil || raw is NSNull { return "" }
    if let value = raw as? String { return value }
    guard let number = raw as? NSNumber else { return "" }
    if CFGetTypeID(number) == CFBooleanGetTypeID() {
      return number.boolValue ? "true" : "false"
    }
    return number.stringValue
  }

  static func intValue(_ raw: Any?) -> Int {
    if raw == nil || raw is NSNull { return 0 }
    if let value = raw as? String {
      return Int(value.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
    }
    guard let number = raw as? NSNumber else { return 0 }
    if CFGetTypeID(number) == CFBooleanGetTypeID() { return 0 }
    let rounded = number.doubleValue.rounded()
    if !rounded.isFinite || rounded >= Double(Int.max) || rounded <= Double(Int.min) { return 0 }
    return Int(rounded)
  }

  private static func isOpen(_ day: [String: Any]) -> Bool {
    if day["closedAt"] == nil || day["closedAt"] is NSNull { return true }
    let closed = text(day["closedAt"]).trimmingCharacters(in: .whitespacesAndNewlines)
    if closed.isEmpty { return true }
    return !parses(closed)
  }

  private static func parses(_ raw: String) -> Bool {
    let iso = ISO8601DateFormatter()
    iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if iso.date(from: raw) != nil { return true }
    iso.formatOptions = [.withInternetDateTime]
    if iso.date(from: raw) != nil { return true }
    let local = DateFormatter()
    local.locale = Locale(identifier: "en_US_POSIX")
    local.timeZone = TimeZone.current
    for format in [
      "yyyy-MM-dd'T'HH:mm:ss.SSSSSS",
      "yyyy-MM-dd'T'HH:mm:ss.SSS",
      "yyyy-MM-dd'T'HH:mm:ss",
    ] {
      local.dateFormat = format
      if local.date(from: raw) != nil { return true }
    }
    return false
  }

  private static func isoNow() -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.string(from: Date())
  }
}

enum CloseDayMoney {
  static func phrase(_ iqd: Int, lang: String) -> String {
    let negative = iqd < 0
    let magnitude = iqd == Int.min ? Int.max : (negative ? -iqd : iqd)
    let sign = negative ? "\u{2212}" : ""
    let digits: String
    let million: Bool?
    if magnitude >= 1_000_000 {
      digits = trim(Double(magnitude) / 1_000_000, places: 2)
      million = true
    } else if magnitude >= 100_000 {
      digits = trim(Double(magnitude) / 1_000, places: 1)
      million = false
    } else {
      digits = grouped(magnitude)
      million = nil
    }
    return join(sign, digits, lang: lang, million: million)
  }

  private static func join(_ sign: String, _ digits: String, lang: String, million: Bool?) -> String {
    let number = "\u{2066}\(sign)\(digits)\u{2069}"
    if lang == "en" {
      if million == nil { return "\(number) IQD" }
      return "\(number)\(million == true ? "M" : "K") IQD"
    }
    let unit = million == nil ? dinar(lang) : "\(scale(lang, million: million == true)) \(dinar(lang))"
    return "\(number) \u{2067}\(unit)\u{2069}"
  }

  private static func scale(_ lang: String, million: Bool) -> String {
    if lang == "ar" { return million ? "مليون" : "الف" }
    return million ? "ملیۆن" : "ھەزار"
  }

  private static func dinar(_ lang: String) -> String {
    lang == "ar" ? "دينار" : "دینار"
  }

  private static func trim(_ value: Double, places: Int) -> String {
    let fixed = String(format: "%.\(places)f", locale: Locale(identifier: "en_US_POSIX"), value)
    var text = fixed
    if let range = text.range(of: #"0+$"#, options: .regularExpression) {
      text.replaceSubrange(range, with: "")
    }
    if text.hasSuffix(".") { text.removeLast() }
    return text
  }

  private static func grouped(_ value: Int) -> String {
    let formatter = NumberFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.numberStyle = .decimal
    formatter.maximumFractionDigits = 0
    formatter.minimumFractionDigits = 0
    formatter.usesGroupingSeparator = true
    formatter.groupingSeparator = ","
    return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
  }
}

enum CloseDayCopy {
  static func pack(_ lang: String) -> String {
    switch lang {
    case "en", "ckb", "ar", "bad":
      return lang
    case "hac", "kmr-Arab", "ku-badini", "badini":
      return "bad"
    default:
      return "ckb"
    }
  }

  static func rtl(_ lang: String) -> Bool {
    let code = pack(lang)
    return code == "ckb" || code == "ar" || code == "bad"
  }

  static func text(_ key: String, _ lang: String) -> String {
    let code = pack(lang)
    if let value = table[code]?[key] { return value }
    return table["en"]?[key] ?? key
  }

  private static let table: [String: [String: String]] = [
    "en": [
      "counter_close": "Close the day",
      "counter_expected": "Cash expected",
      "counter_counted": "Cash counted",
      "counter_reason": "Why the cash is different",
      "counter_reason_needed": "Write at least a few words about why the cash does not match.",
      "counter_card_total": "Card total",
      "counter_debt_added": "Debt added",
      "counter_difference": "Difference",
      "counter_owner_only": "Only the owner can close the day.",
      "counter_day_closed": "This day is already closed. Open a new day before selling.",
    ],
    "ckb": [
      "counter_close": "ڕۆژەکە دابخە",
      "counter_expected": "پارەی چاوەڕوانکراو",
      "counter_counted": "پارەی ژمێردراو",
      "counter_reason": "بۆچی پارەکە جیاوازە",
      "counter_reason_needed": "بۆ جیاوازیی پارەکە چەند وشەیەک بنووسە.",
      "counter_card_total": "کۆی کارت",
      "counter_debt_added": "قەرزی زیادکراو",
      "counter_difference": "جیاوازی",
      "counter_owner_only": "تەنھا خاوەن دەتوانێت ڕۆژەکە دابخات.",
      "counter_day_closed": "ئەم ڕۆژە داخراوە. پێش فرۆشتن ڕۆژێکی نوێ بکەرەوە.",
    ],
    "bad": [
      "counter_close": "ڕۆژێ بگڕە",
      "counter_expected": "پارەیا چاڤەڕێکری",
      "counter_counted": "پارەیا ژمێری",
      "counter_reason": "بۆچی پارە جیاوازە",
      "counter_reason_needed": "چەند پەیڤان بنڤیسە بۆچی پارە وەک ئێک نینە.",
      "counter_card_total": "کۆیا کارتێ",
      "counter_debt_added": "قەرزێ زێدەکری",
      "counter_difference": "جیاوازی",
      "counter_owner_only": "تەنھا خاوەن دشێت ڕۆژێ بگڕیت.",
      "counter_day_closed": "ئەڤ ڕۆژە گڕتیە. بەری فرۆتنێ ڕۆژەکێ نوێ بکەڤە.",
    ],
    "ar": [
      "counter_close": "أغلق اليوم",
      "counter_expected": "النقد المتوقع",
      "counter_counted": "النقد المعدود",
      "counter_reason": "سبب اختلاف النقد",
      "counter_reason_needed": "اكتب بضع كلمات عن سبب اختلاف النقد.",
      "counter_card_total": "مجموع البطاقة",
      "counter_debt_added": "الدين المضاف",
      "counter_difference": "الفرق",
      "counter_owner_only": "فقط المالك يغلق اليوم.",
      "counter_day_closed": "هذا اليوم مغلق. افتح يوماً جديداً قبل البيع.",
    ],
  ]
}

private struct CloseDaySkeleton: Identifiable {
  let id: Int
  let height: CGFloat

  static let rows: [CloseDaySkeleton] = [
    CloseDaySkeleton(id: 0, height: 28),
    CloseDaySkeleton(id: 1, height: 22),
    CloseDaySkeleton(id: 2, height: 22),
    CloseDaySkeleton(id: 3, height: 22),
    CloseDaySkeleton(id: 4, height: 48),
    CloseDaySkeleton(id: 5, height: 50),
  ]
}

private enum CloseDayColor {
  static let canvas = Color(red: 242 / 255, green: 242 / 255, blue: 247 / 255)
  static let emerald = Color(red: 15 / 255, green: 118 / 255, blue: 110 / 255)
  static let emeraldPressed = Color(red: 17 / 255, green: 94 / 255, blue: 89 / 255)
  static let danger = Color(red: 220 / 255, green: 38 / 255, blue: 38 / 255)
  static let ink = Color.black
  static let ink2 = Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255)
  static let shadow = Color.black.opacity(10.0 / 255.0)
}

private struct CloseDayButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 17, weight: .bold))
      .foregroundStyle(Color.white)
      .frame(maxWidth: .infinity)
      .frame(height: 48)
      .background(configuration.isPressed ? CloseDayColor.emeraldPressed : CloseDayColor.emerald)
      .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
      .scaleEffect(configuration.isPressed ? 0.98 : 1)
      .animation(.timingCurve(0.33, 1, 0.68, 1, duration: 0.22), value: configuration.isPressed)
  }
}
