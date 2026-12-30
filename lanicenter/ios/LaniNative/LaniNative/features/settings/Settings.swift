import LocalAuthentication
import SwiftUI
import UIKit
import UserNotifications

/// Buyer languages the profile picker and settings screen share.
/// Kurdish Sorani, Badini, and Arabic lay out right to left. English stays left to right.
enum LaniBuyerLanguage: String, CaseIterable, Identifiable {
  case ckb
  case bad
  case ar
  case en

  var id: String { rawValue }
  static let picker: [LaniBuyerLanguage] = [.ckb, .bad, .ar, .en]

  /// ckb and ar are right to left, and Badini uses the same Arabic script.
  var rtl: Bool { self != .en }

  var short: String {
    switch self {
    case .ckb: return "کو"
    case .bad: return "باد"
    case .ar: return "ع"
    case .en: return "EN"
    }
  }

  static func parse(_ raw: String?) -> LaniBuyerLanguage {
    switch raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
    case "en": return .en
    case "ar": return .ar
    case "bad", "badini", "bahdini": return .bad
    default: return .ckb
    }
  }

  /// Reads `flutter.sysLang` and stores the normalized code when a retired value is still saved.
  static func load() -> LaniBuyerLanguage {
    let raw = UserDefaults.standard.string(forKey: LaniPrefKey.lang)
    let lang = parse(raw)
    if raw != lang.rawValue {
      UserDefaults.standard.set(lang.rawValue, forKey: LaniPrefKey.lang)
    }
    return lang
  }

  static func save(_ lang: LaniBuyerLanguage) {
    UserDefaults.standard.set(lang.rawValue, forKey: LaniPrefKey.lang)
  }
}

enum LaniPrefKey {
  static let lang = "flutter.sysLang"
  static let currency = "flutter.buyer_display_currency"
  static let font = "flutter.buyer_ui_font"
  static let idle = "flutter.lani_idle_lock_minutes_v1"
  static let notify = "flutter.lani_notify_orders_v1"
  static let biometric = "flutter.lani_biometric_lock_v1"
  static let softDismiss = "flutter.lani_soft_update_dismissed_for"
  static let idleChoices = [0, 5, 15, 30]
}

enum LaniCurrency: String, CaseIterable, Identifiable {
  case iqd = "IQD"
  case usd = "USD"
  case eur = "EUR"

  var id: String { rawValue }
  var labelKey: String {
    switch self {
    case .iqd: return "currency_iqd"
    case .usd: return "currency_usd"
    case .eur: return "currency_eur"
    }
  }

  static func parse(_ raw: String?) -> LaniCurrency {
    switch raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
    case "USD": return .usd
    case "EUR": return .eur
    default: return .iqd
    }
  }
}

enum LaniFontChoice: String, CaseIterable, Identifiable {
  case ubuntu = "Ubuntu"
  case nrt = "NRT"
  case peshang = "Peshang"

  var id: String { rawValue }

  func label(for lang: LaniBuyerLanguage) -> String {
    switch (self, lang) {
    case (.ubuntu, .ckb): return "ئوبونتو"
    case (.ubuntu, .ar): return "أوبونتو"
    case (.peshang, .ckb): return "پێشەنگ"
    case (.peshang, .ar): return "بيشانغ"
    case (.ubuntu, _): return "Ubuntu"
    case (.nrt, _): return "NRT"
    case (.peshang, _): return "Peshang"
    }
  }

  static func active(stored: String?, lang: LaniBuyerLanguage) -> String {
    let value = (stored ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if value.isEmpty { return lang == .en ? ubuntu.rawValue : nrt.rawValue }
    if value == "k24" || value == "k24kurdish" { return nrt.rawValue }
    if let match = allCases.first(where: { $0.rawValue.lowercased() == value }) {
      return match.rawValue
    }
    if value == "nunito" || value == "nunito sans" { return "Nunito Sans" }
    return lang == .en ? ubuntu.rawValue : nrt.rawValue
  }
}

enum LaniPrefStore {
  static func currency() -> LaniCurrency {
    LaniCurrency.parse(UserDefaults.standard.string(forKey: LaniPrefKey.currency))
  }

  static func setCurrency(_ value: LaniCurrency) {
    UserDefaults.standard.set(value.rawValue, forKey: LaniPrefKey.currency)
    LaniDisplayMoney.currency = value.rawValue
  }

  static func fontRaw() -> String? {
    let value = UserDefaults.standard.string(forKey: LaniPrefKey.font)?
      .trimmingCharacters(in: .whitespacesAndNewlines)
    if let value, !value.isEmpty { return value }
    return nil
  }

  static func setFont(_ id: String) {
    UserDefaults.standard.set(id, forKey: LaniPrefKey.font)
  }

  static func idle() -> Int {
    guard UserDefaults.standard.object(forKey: LaniPrefKey.idle) != nil else { return 0 }
    let value = UserDefaults.standard.integer(forKey: LaniPrefKey.idle)
    return LaniPrefKey.idleChoices.contains(value) ? value : 0
  }

  static func setIdle(_ minutes: Int) {
    let value = LaniPrefKey.idleChoices.contains(minutes) ? minutes : 0
    UserDefaults.standard.set(value, forKey: LaniPrefKey.idle)
  }

  static func notify() -> Bool {
    guard UserDefaults.standard.object(forKey: LaniPrefKey.notify) != nil else { return true }
    return UserDefaults.standard.bool(forKey: LaniPrefKey.notify)
  }

  static func setNotify(_ on: Bool) {
    UserDefaults.standard.set(on, forKey: LaniPrefKey.notify)
  }

  static func biometric() -> Bool {
    UserDefaults.standard.bool(forKey: LaniPrefKey.biometric)
  }

  static func setBiometric(_ on: Bool) {
    UserDefaults.standard.set(on, forKey: LaniPrefKey.biometric)
  }
}

/// Display currency and the last chrome exchange rates. Stored currency stays IQD in the API.
enum LaniDisplayMoney {
  static var currency = "IQD"
  static var usdToIqd = 1475.0
  static var eurToIqd = 1590.0

  static func refreshRates() async {
    guard let url = LaniHTTP.url(path: "api/storefront/chrome") else { return }
    let (code, body) = await LaniHTTP.send(url: url, method: "GET", json: nil, auth: false)
    guard (200 ... 299).contains(code),
          let obj = body as? [String: Any],
          let exchange = obj["exchange"] as? [String: Any] else { return }
    let usd = LaniHTTP.number(exchange["usdToIqd"])
    let eur = LaniHTTP.number(exchange["eurToIqd"])
    if usd > 0 { usdToIqd = usd }
    if eur > 0 { eurToIqd = eur }
  }
}

private enum LaniCopy {
  static let raw = """
{"ckb":{"back":"گەڕانەوە","settings_title":"ڕێکخستنەکان","settings_profile_sub":"زمان، ئاسایش، کاش و پشتگیری","settings_section_general":"گشتی","language":"زمان","lang_ckb":"کوردی","lang_bad":"بادینی","lang_ar":"العربية","lang_en":"English","currency":"دراو","currency_iqd":"دینار","currency_usd":"USD","currency_eur":"EUR","settings_section_security":"ئاسایش","biometric_lock":"قوفڵی بایۆمەتری","biometric_unavailable":"ئەم ئامێرە پشتگیری ناکات یان قوفڵی شاشە دانەنراوە.","biometric_enable_reason":"پشتڕاستی بکەرەوە بۆ چالاککردنی قوفڵی ئەپەکە","biometric_system_hint":"پەنجەمۆر، دەموچاو، یان PINی ئامێرەکە","biometric_use_device_pin":"بەکارھێنانی PINی ئامێرەکە","biometric_failed":"نەتوانرا ناسنامە پشتڕاست بکرێتەوە. دووبارە ھەوڵبدەرەوە.","biometric_lockout":"ھەوڵی ھەڵە زۆر درا. PINی ئامێر بەکاربھێنە یان کەمێک چاوەڕێ بکە.","biometric_not_enrolled":"ھیچ پەنجەمۆر یان دەموچاوێک تۆمار نەکراوە. لە ڕێکخستنەکانی مۆبایلەکەتی زیاد بکە.","profile_cancel":"پاشگەزبوونەوە","app_name":"Lani","session_idle_title":"قوفڵکردنی خۆکار","session_idle_sub":"قوفڵکردن یان دەرچوون دوای کاتێکی دیاریکراو لە بێچالاکی کاتێک لە ژوورەوەیت","session_idle_off":"ناچالاکە","session_idle_minutes":"{m} خولەک","settings_section_alerts":"ئاگادارییەکان","notifications_orders":"ئاگاداری دۆخی داواکاری","notifications_permission_denied":"مۆڵەتی ئاگادارییەکان ڕەتکرایەوە. لە ڕێکخستنەکانی سیستەم چالاکی بکە.","settings_section_data":"داتا و پشتگیری","settings_clear_cache":"پاککردنەوەی کاش","settings_clear_cache_sub":"بەتاڵکردنی شوێنی گیراو بە وێنەی بەرھەمەکان","settings_clear_cache_confirm":"وێنە داگیراوەکانی ئەم ئامێرە پاکبکرێنەوە؟","settings_cache_cleared":"کاشەکە پاک کرایەوە","settings_cache_failed":"نەتوانرا کاش پاکبکرێتەوە","legal_title":"یاسا و پاراستنی نھێنی","privacy_policy":"سیاسەتی پاراستنی نھێنی","terms_of_use":"مەرجەکانی بەکارھێنان","legal_privacy_body":"Lani زانیاری کڕیار (ناو، مۆبایل، ناونیشان، داواکاری) تەنھا بۆ جێبەجێکردن، گەیاندن و پشتگیری بەکاردەھێنێت. زانیارییەکان بە ھیچ جۆرێک نافرۆشرێن؛ ھاوبەشانی پارەدان و گەیاندن تەنھا ئەوە وەردەگرن کە پێویستە.","legal_terms_body":"بە بەکارھێنانی ئەپەکە، تۆ لەگەڵ مەرجەکانی کڕین، نرخی IQD، ڕێساکانی کەمترین بڕی داواکاری (MOQ) و سیاسەتی گەیاندن ڕازیت. پارەدان لە ڕێگەی پارەدان بە کاش لە کاتی گەیاندن یان جزدانە عێراقییەکان (FIB، FastPay، ZainCash، Qi) ئەنجام دەدرێت کاتێک کارا بن.","support_whatsapp":"پشتگیری WhatsApp","support_whatsapp_sub":"پەیوەندی ڕاستەوخۆ لەگەڵ پشتگیری Lani","support_open_failed":"نەتوانرا پشتگیری بکرێتەوە","settings_delete_account":"سڕینەوەی ھەژمار","settings_delete_account_sub":"ناچالاککردنی ھەژمار بە یەکجاری","settings_delete_step_body":"ھەژمارەکەت تا 30 ڕۆژ دەتوانرێت بگەڕێندرێتەوە. دوای ئەوە، ئەگەر داواکاریی کراوەت نەبێت، دەسڕدرێتەوە.","settings_delete_type_hint":"بۆ دڵنیابوونەوە بنووسە DELETE","settings_delete_type_mismatch":"دەبێت DELETE بنووسیت.","settings_delete_account_done":"ھەژمار سڕایەوە","continue":"بەردەوامبە","err_generic":"ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.","err_open_orders":"سەرەتا داواکارییە کراوەکان تەواو بکە، دواتر ھەژمارەکە دابخە.","settings_section_about":"دەربارەی ئەپ","rate_app":"ھەڵسەنگاندنی ئەپ","rate_app_sub":"ڕای خۆت لەسەر Google Play بنووسە","rate_app_failed":"نەتوانرا پەڕەی کۆگا بکرێتەوە","settings_check_update":"پشکنین بۆ نوێکردنەوە","settings_check_update_sub":"بەراوردکردنی ئەم وەشانە لەگەڵ وەشانی گووگڵ پلەی","settings_app_version":"وەشانی ئەپ","update_up_to_date":"تۆ نوێترین وەشان بەکاردەھێنیت","update_up_to_date_version":"ئەپەکەت نوێیە ({version})","update_version_line":"دامەزراو {current} ← بەردەست {live}","force_update_title":"نوێکردنەوە پێویستە","force_update_body":"ئەم وەشانە چیتر پشتگیری ناکرێت. تکایە ئەپەکە نوێبکەرەوە بۆ بەردەوامبوون.","soft_update_title":"نوێکردنەوە بەردەستە","soft_update_body":"وەشانێکی نوێتر بە کۆمەڵێک باشترسازی ئامادەیە. نوێی بکەرەوە کاتێک گونجاو بوو.","update_now":"ئێستا نوێی بکەرەوە","update_later":"دواتر","update_open_play":"نوێکردنەوە لە گووگڵ پلەی","update_open_app_store":"نوێکردنەوە لە ئەپ ستۆر","update_store_missing":"ئەم نوێکردنەوەیە ھێشتا لە ستۆر نییە.","update_download_failed":"داگرتنەکە نەکرا. لە ڕێگەی وێبگەڕەوە دەکرێتەوە.","style_font":"شێوازی فۆنت"},"bad":{"back":"زڤڕین","settings_title":"ڕێکخستن","settings_profile_sub":"زمان، ئاسایش، کاش و پشتگیری","settings_section_general":"گشتی","language":"زمان","lang_ckb":"کوردی","lang_bad":"بادینی","lang_ar":"العربية","lang_en":"English","currency":"دراو","currency_iqd":"دینار","currency_usd":"USD","currency_eur":"EUR","settings_section_security":"ئاسایش","biometric_lock":"قوفڵی بایۆمەتری","biometric_unavailable":"ئەڤ ئامێرە پشتگیری ناکات یان قوفڵی شاشە دانەنراوە.","biometric_enable_reason":"پشتڕاستی بکەڤە بو چالاککرنا قوفڵی ئەپێ","biometric_system_hint":"پەنجەمۆر، دەموچاو، یان PINی ئامێرێ","biometric_use_device_pin":"بکارئینانی PINی ئامێرێ","biometric_failed":"نەشێت ناسنامە پشتڕاست بکرێتەوە. ژنوو ھەول بدەڤە.","biometric_lockout":"ھەوڵی ھەڵە زۆر درا. PINی ئامێر بەکاربھێنە یان کەمێک چاوەڕێ بکە.","biometric_not_enrolled":"ھیچ پەنجەمۆر یان دەموچاوێک تۆمار نەکریە. ژ ڕێکخستنی مۆبایلا تە زێدە بکە.","profile_cancel":"پاشڤەچوون","app_name":"Lani","session_idle_title":"قوفڵکرنا خۆکار","session_idle_sub":"قوفڵکرن یان دەرچوون دوای کاتێکی دیاریکراو ژ بێچالاکی کاتێک ژ ژوورەوەیت","session_idle_off":"ناچالاکە","session_idle_minutes":"{m} خولەک","settings_section_alerts":"ئاگاداری","notifications_orders":"ئاگاداری دۆخی داخوازی","notifications_permission_denied":"مۆڵەتی ئاگاداری ڕەتکرایەوە. ژ ڕێکخستنی سیستەم چالاکی بکە.","settings_section_data":"داتا و پشتگیری","settings_clear_cache":"پاککرنا کاش","settings_clear_cache_sub":"بەتاڵکرنا شوێنی گیراو بە وێنەی بەرھەم","settings_clear_cache_confirm":"وێنە داگرتیێن ئەڤ ئامێرە پاک بکرن؟","settings_cache_cleared":"کاش بە سەرکەوتوویی پاککرایەوە","settings_cache_failed":"نەشێت کاش پاک بکرێ","legal_title":"یاسا و پاراستنی نھێنی","privacy_policy":"سیاسەتی پاراستنی نھێنی","terms_of_use":"مەرجێن بکارئینان","legal_privacy_body":"Lani زانیاری کڕیار (ناو، مۆبایل، ناڤنیشان، داخوازی) تەنھا بو جێبەجێکرن، گەیاندن و پشتگیری بەکاردھینیت. زانیارییێن بە ھیچ جۆرێک نافرۆشرێن؛ ھاوبەشانی پارەدان و گەیاندن تەنھا ئەوە وەردگرن کە پێدڤیە.","legal_terms_body":"بە بکارئینانی ئەپێ، تە دگەل مەرجێن کڕین، نرخی IQD، ڕێساکانی کەمترین بڕی داخوازی (MOQ) و سیاسەتی گەیاندن ڕازیت. پارەدان ژ ڕێکا پارەدان بە کاش د کاتێ گەیاندن یان جزدانە عێراقییێن (FIB، FastPay، ZainCash، Qi) ئەنجام دەدرێت کاتێک کارا بن.","support_whatsapp":"پشتگیری WhatsApp","support_whatsapp_sub":"پەیوەندی ڕاستەوخۆ دگەل پشتگیری Lani","support_open_failed":"نەشێت پشتگیری بکرێتەوە","settings_delete_account":"ژێبەرنا ھەژمارێ","settings_delete_account_sub":"ناچالاککرنا ھەژمار بە یەکجاری","settings_delete_step_body":"ھەژمارا تە تا 30 ڕۆژان دشێت بھێتەڤە. پاشی، ئەگەر داخوازیا کریە نەبیت، دھێتە ژێبرن.","settings_delete_type_hint":"بو دڵنیابوونێ بنڤیسە DELETE","settings_delete_type_mismatch":"دڤێت DELETE بنڤیسی.","settings_delete_account_done":"ھەژمار ژێبەری","continue":"بەردەوامبە","err_generic":"ھەڵەیەک ڕوویدا. ژنوو ھەول بدەڤە.","err_open_orders":"سەرەتا داخوازیێت کریە تەمام بکە، پاشی ھەژمارێ بگرە.","settings_section_about":"دەربارەی ئەپ","rate_app":"ھەڵسەنگاندنی ئەپ","rate_app_sub":"ڕای خۆت ل سەر Google Play بنووسە","rate_app_failed":"نەشێت پەڕەی کۆگا بکرێتەوە","settings_check_update":"پشکنین بو نوێکرن","settings_check_update_sub":"بەراوردکرنا ئەڤ وەشانە دگەل وەشانا گووگڵ پلەی","settings_app_version":"وەشانی ئەپ","update_up_to_date":"تۆ نوێترین وەشان بەکاردەھێنیت","update_up_to_date_version":"ئەپا تە نوێیە ({version})","update_version_line":"دامەزراو {current} ← بەردەست {live}","force_update_title":"نوێکرن پێدڤیە","force_update_body":"ئەڤ وەشانە چیتر پشتگیری ناکرێت. ھیڤی دکەم ئەپێ نوێبکەڤە بو بەردەوامبوون.","soft_update_title":"نوێکرن بەردەستە","soft_update_body":"وەشانێکی نوێتر بە کۆمەڵێک باشترسازی ئامادەیە. نوێی بکەڤە کاتێک گونجاو بوو.","update_now":"نوکە نوێی بکەڤە","update_later":"پاشێ","update_open_play":"نوێکرن ل گووگڵ پلەی","update_open_app_store":"نوێکرن ل ئەپ ستۆر","update_store_missing":"ئەڤ نوێکرنە ھێشتا ل ستۆرێ نینە.","update_download_failed":"داگرتن سەرکەوتوو نەبوو. ژ ڕێکا وێبگەڕەوە دێتە کرن.","style_font":"شێوازی فۆنت"},"ar":{"back":"رجوع","settings_title":"الإعدادات","settings_profile_sub":"اللغة، الأمان، الذاكرة المؤقتة والدعم","settings_section_general":"عام","language":"اللغة","lang_ckb":"کوردی","lang_bad":"باديني","lang_ar":"العربية","lang_en":"English","currency":"العملة","currency_iqd":"دينار","currency_usd":"USD","currency_eur":"EUR","settings_section_security":"الأمان","biometric_lock":"القفل البيومتري","biometric_unavailable":"الجهاز غير مدعوم أو لم يتم تعيين قفل للشاشة.","biometric_enable_reason":"قم بالتأكيد لتفعيل قفل التطبيق","biometric_system_hint":"بصمة الإصبع أو الوجه أو PIN الخاص بالجهاز","biometric_use_device_pin":"استخدام PIN الجهاز","biometric_failed":"تعذر التحقق من الهوية. حاول مجدداً.","biometric_lockout":"محاولات خاطئة كثيرة. استخدم PIN الجهاز أو انتظر قليلاً.","biometric_not_enrolled":"لم يتم تسجيل أي بصمة إصبع أو وجه. أضف واحداً من إعدادات الهاتف.","profile_cancel":"إلغاء","app_name":"Lani","session_idle_title":"القفل التلقائي","session_idle_sub":"قفل التطبيق أو تسجيل الخروج بعد فترة خمول أثناء تسجيل الدخول","session_idle_off":"متوقف","session_idle_minutes":"{m} دقيقة","settings_section_alerts":"التنبيهات","notifications_orders":"تنبيهات حالة الطلب","notifications_permission_denied":"تم رفض إذن الإشعارات. يرجى تفعيله من إعدادات النظام.","settings_section_data":"البيانات والدعم","settings_clear_cache":"مسح الذاكرة المؤقتة","settings_clear_cache_sub":"تفريغ المساحة المستخدمة لصور المنتجات","settings_clear_cache_confirm":"هل تريد مسح الصور المحملة مؤقتاً من هذا الجهاز؟","settings_cache_cleared":"تم مسح الذاكرة المؤقتة بنجاح","settings_cache_failed":"تعذر مسح الذاكرة المؤقتة","legal_title":"الشروط والخصوصية","privacy_policy":"سياسة الخصوصية","terms_of_use":"شروط الاستخدام","legal_privacy_body":"تستخدم Lani بيانات العملاء (الاسم، الهاتف، العنوان، الطلبات) فقط لتنفيذ وتوصيل الطلبات والدعم. لا يتم بيع البيانات إطلاقاً؛ ويتلقى شركاء الدفع والتوصيل المعلومات اللازمة فقط.","legal_terms_body":"باستخدام التطبيق، فإنك توافق على شروط الشراء، والتسعير بـ IQD، وقواعد الحد الأدنى للطلب (MOQ)، وسياسات التوصيل. الدفع متاح نقداً عند الاستلام أو عبر المحافظ العراقية (FIB، FastPay، ZainCash، Qi) عند تفعيلها.","support_whatsapp":"الدعم عبر WhatsApp","support_whatsapp_sub":"محادثة مباشرة مع دعم Lani","support_open_failed":"تعذر فتح الدعم","settings_delete_account":"حذف الحساب","settings_delete_account_sub":"إلغاء تفعيل هذا الحساب نهائياً","settings_delete_step_body":"يبقى الحساب قابلاً للاسترجاع لمدة 30 يوماً. بعدها يُحذف إذا لم يكن لديك طلب مفتوح.","settings_delete_type_hint":"اكتب DELETE للتأكيد","settings_delete_type_mismatch":"اكتب DELETE كما هو.","settings_delete_account_done":"تم حذف الحساب","continue":"متابعة","err_generic":"حدث خطأ غير متوقع. يرجى المحاولة مجدداً.","err_open_orders":"أنهِ الطلبات المفتوحة قبل إغلاق الحساب.","settings_section_about":"حول التطبيق","rate_app":"تقييم التطبيق","rate_app_sub":"اترك تقييمك على متجر Google Play","rate_app_failed":"تعذر فتح صفحة المتجر","settings_check_update":"التحقق من وجود تحديثات","settings_check_update_sub":"مقارنة هذا الإصدار مع النسخة على Google Play","settings_app_version":"إصدار التطبيق","update_up_to_date":"أنت تستخدم أحدث إصدار","update_up_to_date_version":"تطبيقك محدّث ({version})","update_version_line":"المثبت {current} ← المتاح {live}","force_update_title":"تحديث إجباري مطلوب","force_update_body":"هذا الإصدار لم يعد مدعوماً. يرجى تحديث التطبيق للمتابعة.","soft_update_title":"يتوفر تحديث جديد","soft_update_body":"يتوفر إصدار أحدث يتضمن تحسينات ومزايا جديدة. قم بالتحديث عندما يناسبك.","update_now":"تحديث الآن","update_later":"لاحقاً","update_open_play":"التحديث من Google Play","update_open_app_store":"التحديث من App Store","update_store_missing":"هذا التحديث غير موجود في المتجر بعد.","update_download_failed":"فشل التنزيل. سيتم فتح الرابط في المتصفح.","style_font":"نمط الخط"},"en":{"back":"Back","settings_title":"Settings","settings_profile_sub":"Language, security, cache & support","settings_section_general":"General","language":"Language","lang_ckb":"کوردی","lang_bad":"Badînî","lang_ar":"العربية","lang_en":"English","currency":"Currency","currency_iqd":"IQD","currency_usd":"USD","currency_eur":"EUR","settings_section_security":"Security","biometric_lock":"Biometric lock","biometric_unavailable":"Device unsupported or no screen lock set.","biometric_enable_reason":"Confirm to enable app lock","biometric_system_hint":"Fingerprint, face, or device PIN","biometric_use_device_pin":"Use device PIN","biometric_failed":"Could not verify. Try again.","biometric_lockout":"Too many attempts. Use device PIN or wait.","biometric_not_enrolled":"No fingerprint/face enrolled. Add one in phone Settings.","profile_cancel":"Cancel","app_name":"Lani","session_idle_title":"Auto-lock","session_idle_sub":"Lock or sign out after idle time while signed in","session_idle_off":"Off","session_idle_minutes":"{m} min","settings_section_alerts":"Alerts","notifications_orders":"Order status alerts","notifications_permission_denied":"Notification permission denied. Enable it in system settings.","settings_section_data":"Data & support","settings_clear_cache":"Clear cache","settings_clear_cache_sub":"Free space used by product images","settings_clear_cache_confirm":"Clear downloaded images from this device?","settings_cache_cleared":"Cache cleared","settings_cache_failed":"Could not clear cache","legal_title":"Terms & privacy","privacy_policy":"Privacy policy","terms_of_use":"Terms of use","legal_privacy_body":"Lani uses customer data (name, phone, address, orders) only to fulfill, deliver, and support orders. Data is not sold; payment/delivery partners receive only what is required.","legal_terms_body":"By using the app you accept purchase terms, IQD pricing, MOQ rules, and delivery policies. Payment is cash on delivery or Iraqi wallets (FIB, FastPay, Zain, Qi) when enabled.","support_whatsapp":"WhatsApp support","support_whatsapp_sub":"Chat with Lani support","support_open_failed":"Could not open WhatsApp","settings_delete_account":"Delete account","settings_delete_account_sub":"Permanently deactivate this account","settings_delete_step_body":"Your account stays recoverable for 30 days. After that it is removed if you have no open order. This is not instant.","settings_delete_type_hint":"Type DELETE to confirm","settings_delete_type_mismatch":"Type DELETE exactly.","settings_delete_account_done":"Account deleted","continue":"Continue","err_generic":"Something went wrong. Try again.","err_open_orders":"Finish open orders before closing the account.","settings_section_about":"About","rate_app":"Rate the app","rate_app_sub":"Leave a review on Google Play","rate_app_failed":"Could not open the store","settings_check_update":"Check for updates","settings_check_update_sub":"Compare this version with the one on Google Play","settings_app_version":"App version","update_up_to_date":"You're on the latest version","update_up_to_date_version":"You're up to date ({version})","update_version_line":"Installed {current} → live {live}","force_update_title":"Update required","force_update_body":"This version is no longer supported. Please update the app to continue.","soft_update_title":"Update available","soft_update_body":"A newer version is ready with improvements. Update when you can.","update_now":"Update now","update_later":"Later","update_open_play":"Update on Google Play","update_open_app_store":"Update on the App Store","update_store_missing":"This update is not on the store yet.","update_download_failed":"Download failed. Opening browser instead.","style_font":"Text style"}}
"""

  static let table: [String: [String: String]] = {
    guard let data = raw.data(using: .utf8),
          let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      return [:]
    }
    var out: [String: [String: String]] = [:]
    for (lang, value) in root {
      guard let map = value as? [String: Any] else { continue }
      var row: [String: String] = [:]
      for (key, item) in map {
        if let text = item as? String { row[key] = text }
      }
      out[lang] = row
    }
    return out
  }()

  static func t(_ key: String, _ lang: LaniBuyerLanguage, _ vars: [String: String] = [:]) -> String {
    var value = table[lang.rawValue]?[key] ?? table["ckb"]?[key] ?? table["en"]?[key] ?? key
    for (name, replacement) in vars {
      value = value.replacingOccurrences(of: "{\(name)}", with: replacement)
    }
    return latinDigits(value)
  }

  static func latinDigits(_ input: String) -> String {
    var out = ""
    for scalar in input.unicodeScalars {
      let code = scalar.value
      if (0x0660 ... 0x0669).contains(code) {
        out.append(String(Int(code - 0x0660)))
      } else if (0x06F0 ... 0x06F9).contains(code) {
        out.append(String(Int(code - 0x06F0)))
      } else if code == 0x066C {
        out.append(",")
      } else if code == 0x066B {
        out.append(".")
      } else {
        out.unicodeScalars.append(scalar)
      }
    }
    return out
  }
}

private enum SettingsPaint {
  static let ink = Color(red: 28 / 255, green: 28 / 255, blue: 30 / 255)
  static let muted = Color(red: 107 / 255, green: 114 / 255, blue: 128 / 255)
  static let soft = Color(red: 239 / 255, green: 246 / 255, blue: 255 / 255)
  static let danger = Color(red: 220 / 255, green: 38 / 255, blue: 38 / 255)
}

private enum SettingsDialog {
  case clearCache
  case deleteIntro
  case deleteType
  case update
}

struct LaniSettingsScreen: View {
  var onBack: () -> Void
  var onSignedOut: () -> Void = {}

  @State private var lang = LaniBuyerLanguage.load()
  @State private var currency = LaniPrefStore.currency()
  @State private var fontStored = LaniPrefStore.fontRaw()
  @State private var idle = LaniPrefStore.idle()
  @State private var notifyOn = LaniPrefStore.notify()
  @State private var signedIn = LaniSession.signedIn
  @State private var versionText = LaniAppVersion.current
  @State private var bioReady: Bool?
  @State private var bioOn = false
  @State private var bioSubtitle = ""
  @State private var legal = false
  @State private var busy = false
  @State private var note = ""
  @State private var noteIsError = false
  @State private var dialog: SettingsDialog?
  @State private var deleteTyped = ""
  @State private var updateForce = false
  @State private var updateMessage = ""
  @State private var pendingSoft = ""

  var body: some View {
    ZStack {
      LaniChrome.canvas.ignoresSafeArea()
      VStack(alignment: .leading, spacing: 0) {
        ScrollView {
          VStack(alignment: .leading, spacing: 20) {
            Button(action: goBack) {
              Text(t("back"))
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(LaniChrome.ocean)
            }
            .buttonStyle(LaniSpringButtonStyle())
            if legal {
              legalBody
            } else {
              settingsBody
            }
          }
          .padding(16)
          .frame(maxWidth: .infinity, alignment: .leading)
        }
      }
      if dialog != nil {
        dialogLayer
      }
    }
    .environment(\.layoutDirection, lang.rtl ? .rightToLeft : .leftToRight)
    .task { await boot() }
  }

  private var settingsBody: some View {
    VStack(alignment: .leading, spacing: 20) {
      VStack(alignment: .leading, spacing: 6) {
        Text(t("settings_title"))
          .font(.system(size: 22, weight: .bold))
          .foregroundStyle(SettingsPaint.ink)
        Text(t("settings_profile_sub"))
          .font(.system(size: 14, weight: .medium))
          .foregroundStyle(SettingsPaint.muted)
        if !note.isEmpty {
          Text(note)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(noteIsError ? SettingsPaint.danger : SettingsPaint.ink)
        }
      }
      section(t("settings_section_general")) {
        preference(t("language")) {
          chips(LaniBuyerLanguage.picker.map { item in
            (item.rawValue, t("lang_\(item.rawValue)"), item == lang)
          }) { id in
            guard let next = LaniBuyerLanguage(rawValue: id) else { return }
            lightHaptic()
            LaniBuyerLanguage.save(next)
            lang = next
            refreshBiometric()
          }
        }
        preference(t("currency")) {
          chips(LaniCurrency.allCases.map { item in
            (item.rawValue, t(item.labelKey), item == currency)
          }) { id in
            guard let next = LaniCurrency(rawValue: id) else { return }
            lightHaptic()
            LaniPrefStore.setCurrency(next)
            currency = next
          }
        }
        preference(t("style_font")) {
          let active = LaniFontChoice.active(stored: fontStored, lang: lang)
          chips(LaniFontChoice.allCases.map { item in
            (item.rawValue, item.label(for: lang), item.rawValue == active)
          }) { id in
            lightHaptic()
            LaniPrefStore.setFont(id)
            fontStored = id
          }
        }
      }
      section(t("settings_section_security")) {
        biometricRow
        VStack(alignment: .leading, spacing: 4) {
          Text(t("session_idle_title"))
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(SettingsPaint.ink)
          Text(t("session_idle_sub"))
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(SettingsPaint.muted)
          chips(LaniPrefKey.idleChoices.map { minutes in
            (String(minutes), idleLabel(minutes), idle == minutes)
          }) { id in
            let minutes = Int(id) ?? 0
            lightHaptic()
            LaniPrefStore.setIdle(minutes)
            idle = LaniPrefKey.idleChoices.contains(minutes) ? minutes : 0
          }
          .padding(.top, 8)
        }
      }
      section(t("settings_section_alerts")) {
        switchRow(t("notifications_orders"), on: notifyOn) { setNotify($0) }
      }
      section(t("settings_section_data")) {
        cell(t("settings_clear_cache"), t("settings_clear_cache_sub")) {
          mediumHaptic()
          dialog = .clearCache
        }
        cell(t("legal_title"), t("privacy_policy")) {
          lightHaptic()
          legal = true
        }
        cell(t("support_whatsapp"), t("support_whatsapp_sub")) {
          Task { await openWhatsApp() }
        }
        if signedIn {
          cell(t("settings_delete_account"), t("settings_delete_account_sub"), danger: true) {
            mediumHaptic()
            dialog = .deleteIntro
          }
        }
      }
      section(t("settings_section_about")) {
        cell(t("rate_app"), t("rate_app_sub")) {
          Task { await rateApp() }
        }
        cell(t("settings_check_update"), t("settings_check_update_sub"), dimmed: busy) {
          Task { await checkUpdate() }
        }
        VStack(alignment: .leading, spacing: 2) {
          Text(t("settings_app_version"))
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(SettingsPaint.ink)
          Text(versionText)
            .font(.system(size: 13, weight: .medium).monospacedDigit())
            .foregroundStyle(SettingsPaint.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
      }
    }
  }

  private var legalBody: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(t("legal_title"))
        .font(.system(size: 22, weight: .bold))
        .foregroundStyle(SettingsPaint.ink)
      Text(t("privacy_policy"))
        .font(.system(size: 18, weight: .bold))
        .foregroundStyle(LaniChrome.ocean)
      Text(t("legal_privacy_body"))
        .font(.system(size: 15))
        .foregroundStyle(SettingsPaint.muted)
        .lineSpacing(4)
      Text(t("terms_of_use"))
        .font(.system(size: 18, weight: .bold))
        .foregroundStyle(LaniChrome.ocean)
        .padding(.top, 12)
      Text(t("legal_terms_body"))
        .font(.system(size: 15))
        .foregroundStyle(SettingsPaint.muted)
        .lineSpacing(4)
    }
  }

  private var biometricRow: some View {
    Group {
      if bioReady == nil {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .fill(SettingsPaint.soft)
          .frame(height: 44)
      } else if bioReady == false && !bioOn {
        VStack(alignment: .leading, spacing: 2) {
          Text(t("biometric_lock"))
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(SettingsPaint.ink)
          Text(t("biometric_unavailable"))
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(SettingsPaint.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      } else {
        VStack(alignment: .leading, spacing: 2) {
          switchRow(t("biometric_lock"), on: bioOn) { setBiometric($0) }
          if !bioSubtitle.isEmpty {
            Text(bioSubtitle)
              .font(.system(size: 13, weight: .medium))
              .foregroundStyle(SettingsPaint.muted)
          }
        }
      }
    }
  }

  private var dialogLayer: some View {
    ZStack {
      Color.black.opacity(0.28)
        .ignoresSafeArea()
        .onTapGesture {
          if dialog == .update && updateForce { return }
          if dialog == .update { dismissUpdate() } else { dialog = nil }
        }
      VStack(alignment: .leading, spacing: 12) {
        Text(dialogTitle)
          .font(.system(size: 18, weight: .bold))
          .foregroundStyle(SettingsPaint.ink)
        Text(dialogMessage)
          .font(.system(size: 15))
          .foregroundStyle(SettingsPaint.muted)
        if dialog == .deleteType {
          TextField(t("settings_delete_type_hint"), text: $deleteTyped)
            .textInputAutocapitalization(.characters)
            .autocorrectionDisabled()
            .font(.system(size: 16, weight: .semibold).monospaced())
            .padding(12)
            .background(SettingsPaint.soft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        HStack(spacing: 12) {
          if dialog != .update || !updateForce {
            Button(dialog == .update ? t("update_later") : t("profile_cancel")) {
              if dialog == .update { dismissUpdate() } else { dialog = nil }
            }
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(LaniChrome.ocean)
            .buttonStyle(LaniSpringButtonStyle())
          }
          Spacer(minLength: 0)
          Button(dialogConfirm) { confirmDialog() }
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(dialogDestructive ? SettingsPaint.danger : LaniChrome.ocean, in: Capsule())
            .buttonStyle(LaniSpringButtonStyle())
            .disabled(busy)
            .opacity(busy ? 0.5 : 1)
        }
      }
      .padding(16)
      .frame(maxWidth: 420, alignment: .leading)
      .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
      .shadow(color: Color.black.opacity(0.04), radius: 12, y: 4)
      .padding(24)
    }
  }

  private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title)
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(SettingsPaint.muted)
      VStack(alignment: .leading, spacing: 14) {
        content()
      }
      .padding(14)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
      .shadow(color: Color.black.opacity(0.04), radius: 12, y: 4)
    }
  }

  private func preference<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title)
        .font(.system(size: 14, weight: .bold))
        .foregroundStyle(SettingsPaint.ink)
      content()
    }
  }

  private func chips(_ items: [(String, String, Bool)], onSelect: @escaping (String) -> Void) -> some View {
    LaniWrap(spacing: 8, rtl: lang.rtl) {
      ForEach(items, id: \.0) { item in
        Button {
          onSelect(item.0)
        } label: {
          Text(item.1)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(item.2 ? Color.white : LaniChrome.ocean)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 36)
            .background(item.2 ? LaniChrome.ocean : SettingsPaint.soft, in: Capsule())
        }
        .buttonStyle(LaniSpringButtonStyle())
        .accessibilityAddTraits(item.2 ? .isSelected : [])
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func cell(_ title: String, _ subtitle: String, danger: Bool = false, dimmed: Bool = false, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      VStack(alignment: .leading, spacing: 2) {
        Text(title)
          .font(.system(size: 16, weight: .semibold))
          .foregroundStyle(danger ? SettingsPaint.danger : SettingsPaint.ink)
        Text(subtitle)
          .font(.system(size: 13, weight: .medium))
          .foregroundStyle(SettingsPaint.muted)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.vertical, 4)
      .opacity(dimmed ? 0.5 : 1)
    }
    .buttonStyle(LaniSpringButtonStyle())
    .disabled(dimmed)
  }

  private func switchRow(_ title: String, on: Bool, change: @escaping (Bool) -> Void) -> some View {
    Toggle(isOn: Binding(get: { on }, set: change)) {
      Text(title)
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(SettingsPaint.ink)
    }
    .tint(LaniChrome.ocean)
  }

  private func idleLabel(_ minutes: Int) -> String {
    if minutes <= 0 { return t("session_idle_off") }
    return t("session_idle_minutes", ["m": String(minutes)])
  }

  private func t(_ key: String, _ vars: [String: String] = [:]) -> String {
    let value = LaniCopy.t(key, lang, vars)
    if value == key && key != "err_generic" && LaniCopy.table[lang.rawValue]?[key] == nil {
      return LaniCopy.t("err_generic", lang)
    }
    return value
  }

  private func goBack() {
    if legal {
      legal = false
    } else {
      onBack()
    }
  }

  private func boot() async {
    lang = LaniBuyerLanguage.load()
    currency = LaniPrefStore.currency()
    fontStored = LaniPrefStore.fontRaw()
    idle = LaniPrefStore.idle()
    notifyOn = LaniPrefStore.notify()
    signedIn = LaniSession.signedIn
    versionText = LaniAppVersion.current
    LaniDisplayMoney.currency = currency.rawValue
    refreshBiometric()
    await LaniDisplayMoney.refreshRates()
  }

  private func refreshBiometric() {
    bioOn = LaniPrefStore.biometric()
    // Face ID crashes the process when NSFaceIDUsageDescription is absent. Do not
    // query LAContext until that key exists. Touch ID still needs the same guard
    // because the device type is only known after the query.
    guard LaniBiometric.faceIdDeclared else {
      bioReady = bioOn
      bioSubtitle = t("biometric_unavailable")
      return
    }
    let context = LAContext()
    var error: NSError?
    let can = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    bioReady = can || bioOn
    bioSubtitle = can ? LaniBiometric.summary(context, rtl: lang.rtl) : t("biometric_unavailable")
  }

  private func setBiometric(_ on: Bool) {
    lightHaptic()
    if !on {
      LaniPrefStore.setBiometric(false)
      bioOn = false
      refreshBiometric()
      return
    }
    guard LaniBiometric.faceIdDeclared else {
      fail(t("biometric_unavailable"))
      refreshBiometric()
      return
    }
    let context = LAContext()
    context.localizedCancelTitle = t("profile_cancel")
    context.localizedFallbackTitle = t("biometric_use_device_pin")
    var error: NSError?
    guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
      fail(t("biometric_unavailable"))
      refreshBiometric()
      return
    }
    let reason = t("biometric_enable_reason")
    context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { ok, err in
      Task { @MainActor in
        if ok {
          LaniPrefStore.setBiometric(true)
          note = ""
          noteIsError = false
        } else {
          let message = LaniBiometric.message(err) { self.t($0) }
          if !message.isEmpty { fail(message) }
        }
        refreshBiometric()
      }
    }
  }

  private func setNotify(_ on: Bool) {
    lightHaptic()
    if !on {
      LaniPrefStore.setNotify(false)
      notifyOn = false
      return
    }
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { granted, _ in
      Task { @MainActor in
        LaniPrefStore.setNotify(granted)
        notifyOn = granted
        if !granted { fail(t("notifications_permission_denied")) }
      }
    }
  }

  private func clearCache() {
    if LaniCache.clear() {
      note = t("settings_cache_cleared")
      noteIsError = false
    } else {
      fail(t("settings_cache_failed"))
    }
  }

  private func openWhatsApp() async {
    lightHaptic()
    guard let url = URL(string: "https://wa.me/9647711095000") else {
      fail(t("support_open_failed"))
      return
    }
    let opened = await UIApplication.shared.open(url)
    if !opened { fail(t("support_open_failed")) }
  }

  private func rateApp() async {
    lightHaptic()
    guard let url = URL(string: "https://play.google.com/store/apps/details?id=com.lanicenter.app") else {
      fail(t("rate_app_failed"))
      return
    }
    let opened = await UIApplication.shared.open(url)
    if !opened { fail(t("rate_app_failed")) }
  }

  private func checkUpdate() async {
    if busy { return }
    busy = true
    note = ""
    mediumHaptic()
    let current = LaniAppVersion.current
    let remote = await LaniUpdate.fetch()
    busy = false
    let live = remote?.live ?? ""
    switch remote?.severity(comparedTo: current) ?? .none {
    case .none:
      let shown = live.isEmpty ? current : live
      note = shown.isEmpty ? t("update_up_to_date") : t("update_up_to_date_version", ["version": shown])
      noteIsError = false
    case .soft:
      let opened = await LaniUpdate.openAppStore()
      if !opened {
        pendingSoft = remote?.soft ?? ""
        presentUpdate(force: false, current: current, live: live.isEmpty ? (remote?.soft ?? "") : live)
      }
    case .force:
      pendingSoft = ""
      presentUpdate(force: true, current: current, live: live.isEmpty ? (remote?.minApp ?? "") : live)
      _ = await LaniUpdate.openAppStore()
    }
  }

  private func presentUpdate(force: Bool, current: String, live: String) {
    updateForce = force
    var message = t(force ? "force_update_body" : "soft_update_body")
    if !current.isEmpty && !live.isEmpty {
      message += "\n\n" + t("update_version_line", ["current": current, "live": live])
    }
    updateMessage = message
    dialog = .update
  }

  private func dismissUpdate() {
    if !updateForce && !pendingSoft.isEmpty {
      UserDefaults.standard.set(pendingSoft, forKey: LaniPrefKey.softDismiss)
    }
    dialog = nil
  }

  private func deleteAccount() async {
    if busy { return }
    busy = true
    let result = await LaniHTTP.deleteAccount()
    busy = false
    if result.ok {
      LaniPrefStore.setBiometric(false)
      LaniSession.token = nil
      signedIn = false
      bioOn = false
      note = t("settings_delete_account_done")
      noteIsError = false
      onSignedOut()
      onBack()
    } else {
      fail(spoken(result.errorKey))
    }
  }

  private func confirmDialog() {
    switch dialog {
    case .clearCache:
      dialog = nil
      clearCache()
    case .deleteIntro:
      deleteTyped = ""
      dialog = .deleteType
    case .deleteType:
      let typed = deleteTyped.trimmingCharacters(in: .whitespacesAndNewlines)
      dialog = nil
      if typed != "DELETE" {
        fail(t("settings_delete_type_mismatch"))
        return
      }
      Task { await deleteAccount() }
    case .update:
      dialog = nil
      Task {
        let opened = await LaniUpdate.openAppStore()
        if !opened { fail(t("update_store_missing")) }
      }
    case nil:
      break
    }
  }

  private var dialogTitle: String {
    switch dialog {
    case .clearCache: return t("settings_clear_cache")
    case .deleteIntro, .deleteType: return t("settings_delete_account")
    case .update: return t(updateForce ? "force_update_title" : "soft_update_title")
    case nil: return ""
    }
  }

  private var dialogMessage: String {
    switch dialog {
    case .clearCache: return t("settings_clear_cache_confirm")
    case .deleteIntro, .deleteType: return t("settings_delete_step_body")
    case .update: return updateMessage
    case nil: return ""
    }
  }

  private var dialogConfirm: String {
    switch dialog {
    case .clearCache: return t("settings_clear_cache")
    case .deleteIntro: return t("continue")
    case .deleteType: return t("settings_delete_account")
    case .update: return t("update_open_app_store")
    case nil: return ""
    }
  }

  private var dialogDestructive: Bool {
    dialog == .clearCache || dialog == .deleteType
  }

  private func spoken(_ errorKey: String?) -> String {
    guard let errorKey, !errorKey.isEmpty else { return t("err_generic") }
    let value = LaniCopy.t(errorKey, lang)
    if value == errorKey && LaniCopy.table[lang.rawValue]?[errorKey] == nil {
      return t("err_generic")
    }
    return value
  }

  private func fail(_ message: String) {
    note = message
    noteIsError = true
  }

  private func lightHaptic() {
    UIImpactFeedbackGenerator(style: .light).impactOccurred()
  }

  private func mediumHaptic() {
    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
  }
}

/// Compact language control the guest profile header uses.
struct LaniLanguageButton: View {
  @State private var lang = LaniBuyerLanguage.load()
  @State private var open = false

  var body: some View {
    Button {
      open = true
    } label: {
      Text(lang.short)
        .font(.system(size: 12, weight: .bold))
        .foregroundStyle(LaniChrome.ocean)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(SettingsPaint.soft, in: Capsule())
    }
    .buttonStyle(LaniSpringButtonStyle())
    .accessibilityLabel(LaniCopy.t("language", lang))
    .sheet(isPresented: $open) {
      LaniLanguageSheet(lang: $lang)
        .presentationDetents([.medium])
    }
  }
}

private struct LaniLanguageSheet: View {
  @Binding var lang: LaniBuyerLanguage
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(LaniCopy.t("language", lang))
        .font(.system(size: 22, weight: .bold))
        .foregroundStyle(SettingsPaint.ink)
        .padding(.bottom, 8)
      ForEach(LaniBuyerLanguage.picker) { item in
        Button {
          UIImpactFeedbackGenerator(style: .light).impactOccurred()
          LaniBuyerLanguage.save(item)
          lang = item
          dismiss()
        } label: {
          HStack(spacing: 12) {
            Text(LaniCopy.t("lang_\(item.rawValue)", lang))
              .font(.system(size: 16, weight: .semibold))
              .foregroundStyle(item == lang ? LaniChrome.ocean : SettingsPaint.ink)
            Spacer(minLength: 0)
            if item == lang {
              Image(systemName: "checkmark")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(LaniChrome.ocean)
            }
          }
          .padding(.vertical, 12)
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(LaniSpringButtonStyle())
      }
      Spacer(minLength: 0)
    }
    .padding(16)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(LaniChrome.canvas)
    .environment(\.layoutDirection, lang.rtl ? .rightToLeft : .leftToRight)
  }
}

private struct LaniWrap: Layout {
  var spacing: CGFloat = 8
  var rtl = false

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.width ?? 0
    let rows = pack(subviews, maxWidth: width)
    let height = rows.reduce(CGFloat(0)) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0))
    return CGSize(width: width, height: height)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let rows = pack(subviews, maxWidth: bounds.width)
    var y = bounds.minY
    var index = 0
    for row in rows {
      var edge = rtl ? bounds.maxX : bounds.minX
      for size in row.sizes {
        let left = rtl ? edge - size.width : edge
        subviews[index].place(
          at: CGPoint(x: left, y: y),
          anchor: UnitPoint(x: 0, y: 0),
          proposal: ProposedViewSize(width: size.width, height: size.height)
        )
        edge += rtl ? -(size.width + spacing) : size.width + spacing
        index += 1
      }
      y += row.height + spacing
    }
  }

  private struct Row {
    var sizes: [CGSize]
    var height: CGFloat
  }

  private func pack(_ subviews: Subviews, maxWidth: CGFloat) -> [Row] {
    var rows: [Row] = []
    var sizes: [CGSize] = []
    var rowWidth: CGFloat = 0
    var rowHeight: CGFloat = 0
    let limit = maxWidth > 0 ? maxWidth : .greatestFiniteMagnitude
    for view in subviews {
      let size = view.sizeThatFits(.unspecified)
      let needed = sizes.isEmpty ? size.width : rowWidth + spacing + size.width
      if !sizes.isEmpty && needed > limit {
        rows.append(Row(sizes: sizes, height: rowHeight))
        sizes = [size]
        rowWidth = size.width
        rowHeight = size.height
      } else {
        sizes.append(size)
        rowWidth = needed
        rowHeight = max(rowHeight, size.height)
      }
    }
    if !sizes.isEmpty { rows.append(Row(sizes: sizes, height: rowHeight)) }
    return rows
  }
}

private enum LaniBiometric {
  static var faceIdDeclared: Bool {
    let value = Bundle.main.object(forInfoDictionaryKey: "NSFaceIDUsageDescription") as? String
    return value?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
  }

  static func summary(_ context: LAContext, rtl: Bool) -> String {
    let name: String
    switch context.biometryType {
    case .faceID, .opticID:
      name = rtl ? "دەموچاو" : "Face"
    case .touchID:
      name = rtl ? "پەنجەمۆر" : "Fingerprint"
    case .none:
      return rtl ? "PIN / نەخشە / وشەی نھێنی" : "PIN / pattern / password"
    @unknown default:
      name = rtl ? "بایۆمەتری" : "Biometric"
    }
    let lock = rtl ? "یان قوفڵی شاشە" : "or screen lock"
    return "\(name) · \(lock)"
  }

  static func message(_ error: Error?, t: (String) -> String) -> String {
    let code = (error as? LAError)?.code
    switch code {
    case .userCancel, .appCancel, .systemCancel, .userFallback:
      return ""
    case .biometryLockout:
      return t("biometric_lockout")
    case .biometryNotEnrolled:
      return t("biometric_not_enrolled")
    case .biometryNotAvailable, .passcodeNotSet:
      return t("biometric_unavailable")
    default:
      return t("biometric_failed")
    }
  }
}

private enum LaniCache {
  static func clear() -> Bool {
    URLCache.shared.removeAllCachedResponses()
    let defaults = UserDefaults.standard
    for key in defaults.dictionaryRepresentation().keys {
      if key.hasPrefix("flutter.lani_cache_") || key.hasPrefix("flutter.dio_cache_")
        || key.hasPrefix("lani_cache_") || key.hasPrefix("dio_cache_") {
        defaults.removeObject(forKey: key)
      }
    }
    return true
  }
}

private enum LaniAppVersion {
  static var current: String {
    let short = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let build = (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String)?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if short.isEmpty { return build }
    if short.contains("+") { return short }
    if build.isEmpty { return short }
    if let number = Int(build), number >= 1_000_000_000 { return short }
    return "\(short)+\(build)"
  }
}

private enum LaniUpdate {
  struct Remote {
    var minApp: String
    var soft: String
    var published: String

    var live: String {
      if !published.isEmpty { return published }
      if !soft.isEmpty { return soft }
      return minApp
    }

    func severity(comparedTo current: String) -> Severity {
      if !minApp.isEmpty && LaniVersions.compare(current, minApp) < 0 { return .force }
      if !soft.isEmpty && LaniVersions.compare(current, soft) < 0 { return .soft }
      return .none
    }
  }

  enum Severity { case none, soft, force }

  static func fetch() async -> Remote? {
    if let remote = await health("api/health") { return remote }
    if let remote = await health("api/storefront/health") { return remote }
    if let remote = await published("https://download.lanicenter.com/releases/app-version.json") { return remote }
    return await published("https://lanicenter.com/releases/app-version.json")
  }

  static func openAppStore() async -> Bool {
    guard let id = await appleId() else { return false }
    if let app = URL(string: "itms-apps://apps.apple.com/app/id\(id)"),
       await UIApplication.shared.open(app) {
      return true
    }
    guard let web = URL(string: "https://apps.apple.com/app/id\(id)") else { return false }
    return await UIApplication.shared.open(web)
  }

  private static func health(_ path: String) async -> Remote? {
    guard let url = LaniHTTP.url(path: path) else { return nil }
    let (code, body) = await LaniHTTP.send(url: url, method: "GET", json: nil, auth: false)
    guard (200 ... 299).contains(code), let obj = body as? [String: Any] else { return nil }
    let remote = parseHealth(obj)
    return remote.useful ? remote : nil
  }

  private static func published(_ raw: String) async -> Remote? {
    guard let url = URL(string: raw) else { return nil }
    let (code, body) = await LaniHTTP.send(url: url, method: "GET", json: nil, auth: false)
    guard (200 ... 299).contains(code), let obj = body as? [String: Any] else { return nil }
    let version = LaniHTTP.text(obj["version"])
    if version.isEmpty { return nil }
    let force = LaniHTTP.flag(obj["forceUpdate"])
    return Remote(minApp: force ? version : "", soft: force ? "" : version, published: version)
  }

  private static func parseHealth(_ obj: [String: Any]) -> Remote {
    let published = LaniHTTP.text(obj["publishedAppVersion"])
    let softRaw = LaniHTTP.text(obj["softMinAppVersion"])
    let merged = LaniVersions.newer(softRaw, published)
    let soft = (!published.isEmpty && !merged.isEmpty && LaniVersions.compare(merged, published) > 0)
      ? published : merged
    return Remote(minApp: LaniHTTP.text(obj["minAppVersion"]), soft: soft, published: published)
  }

  private static func appleId() async -> String? {
    guard let url = URL(string: "https://itunes.apple.com/lookup?bundleId=com.lanicenter.app") else { return nil }
    let (code, body) = await LaniHTTP.send(url: url, method: "GET", json: nil, auth: false)
    guard (200 ... 299).contains(code),
          let obj = body as? [String: Any],
          let results = obj["results"] as? [Any],
          let first = results.first as? [String: Any] else { return nil }
    if let number = first["trackId"] as? NSNumber { return number.stringValue }
    let text = LaniHTTP.text(first["trackId"])
    return text.isEmpty ? nil : text
  }
}

private extension LaniUpdate.Remote {
  var useful: Bool { !minApp.isEmpty || !soft.isEmpty || !published.isEmpty }
}

private enum LaniVersions {
  static func compare(_ a: String, _ b: String) -> Int {
    let left = parts(a)
    let right = parts(b)
    let count = max(left.count, right.count)
    if count == 0 { return 0 }
    for index in 0 ..< count {
      let av = index < left.count ? left[index] : 0
      let bv = index < right.count ? right[index] : 0
      if av != bv { return av < bv ? -1 : 1 }
    }
    return 0
  }

  static func newer(_ a: String, _ b: String) -> String {
    let left = a.trimmingCharacters(in: .whitespacesAndNewlines)
    let right = b.trimmingCharacters(in: .whitespacesAndNewlines)
    if left.isEmpty { return right }
    if right.isEmpty { return left }
    return compare(left, right) >= 0 ? left : right
  }

  private static func parts(_ raw: String) -> [Int] {
    let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines).filter { ch in
      ch.isNumber || ch == "." || ch == "+"
    }
    if cleaned.isEmpty { return [] }
    return cleaned.split { $0 == "." || $0 == "+" }.map { Int($0) ?? 0 }
  }
}

private enum LaniHTTP {
  static func url(path: String) -> URL? {
    guard var parts = URLComponents(url: LaniAPI.base, resolvingAgainstBaseURL: false) else { return nil }
    parts.path = "/" + path.split(separator: "/").map(String.init).joined(separator: "/")
    return parts.url
  }

  static func send(url: URL, method: String, json: [String: Any]?, auth: Bool) async -> (Int, Any?) {
    var request = URLRequest(url: url)
    request.httpMethod = method
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.timeoutInterval = 20
    if auth, let token = LaniSession.token {
      request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    }
    if let json {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = try? JSONSerialization.data(withJSONObject: json)
    }
    do {
      let (data, response) = try await URLSession.shared.data(for: request)
      let code = (response as? HTTPURLResponse)?.statusCode ?? 0
      let body: Any? = data.isEmpty ? nil : (try? JSONSerialization.jsonObject(with: data))
      return (code, body)
    } catch {
      return (0, nil)
    }
  }

  static func deleteAccount() async -> (ok: Bool, errorKey: String?) {
    guard LaniSession.signedIn, let url = url(path: "api/storefront/auth/me") else {
      return (false, "err_generic")
    }
    let (code, body) = await send(url: url, method: "DELETE", json: ["confirm": "DELETE"], auth: true)
    if (200 ... 299).contains(code) { return (true, nil) }
    return (false, errorKey(body) ?? "err_generic")
  }

  static func text(_ value: Any?) -> String {
    switch value {
    case let text as String:
      let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
      return trimmed == "null" ? "" : trimmed
    case let number as NSNumber:
      return number.stringValue
    default:
      return ""
    }
  }

  static func number(_ value: Any?) -> Double {
    switch value {
    case let number as NSNumber:
      return number.doubleValue
    case let text as String:
      return Double(text) ?? 0
    default:
      return 0
    }
  }

  static func flag(_ value: Any?) -> Bool {
    switch value {
    case let flag as Bool:
      return flag
    case let number as NSNumber:
      return number.boolValue
    default:
      return false
    }
  }

  private static func errorKey(_ body: Any?) -> String? {
    guard let obj = body as? [String: Any] else { return nil }
    let key = text(obj["errorKey"])
    return key.isEmpty ? nil : key
  }
}
