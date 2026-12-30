package com.lanicenter.app.features.settings

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.net.Uri
import android.os.Build
import android.os.CancellationSignal
import android.view.HapticFeedbackConstants
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.appupdate.AppUpdateOptions
import com.google.android.play.core.install.model.AppUpdateType
import com.google.android.play.core.install.model.UpdateAvailability
import com.lanicenter.app.BuyerSession
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.Locale
import kotlin.coroutines.resume

private val Ocean = Color(0xFF2563EB)
private val Canvas = Color(0xFFF2F2F7)
private val Ink = Color(0xFF1C1C1E)
private val Muted = Color(0xFF6B7280)
private val Soft = Color(0xFFEFF6FF)
private val Danger = Color(0xFFDC2626)
private const val ApiBase = "http://127.0.0.1:3010"
private const val PackageId = "com.lanicenter.app"
private const val WhatsAppDigits = "9647711095000"

private object Pref {
    const val file = "FlutterSharedPreferences"
    const val lang = "flutter.sysLang"
    const val currency = "flutter.buyer_display_currency"
    const val font = "flutter.buyer_ui_font"
    const val idle = "flutter.lani_idle_lock_minutes_v1"
    const val notify = "flutter.lani_notify_orders_v1"
    const val biometric = "flutter.lani_biometric_lock_v1"
    const val softDismiss = "flutter.lani_soft_update_dismissed_for"
    val idleChoices = listOf(0, 5, 15, 30)
}

private class FlutterPrefs(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences(Pref.file, Context.MODE_PRIVATE)

    fun string(key: String): String? = (prefs.all[key] as? String)?.trim()?.ifEmpty { null }

    fun putString(key: String, value: String) {
        prefs.edit().putString(key, value).apply()
    }

    fun bool(key: String, default: Boolean): Boolean = when (val value = prefs.all[key]) {
        is Boolean -> value
        else -> default
    }

    fun putBool(key: String, value: Boolean) {
        prefs.edit().putBoolean(key, value).apply()
    }

    fun int(key: String, default: Int): Int = when (val value = prefs.all[key]) {
        is Int -> value
        is Long -> value.toInt()
        else -> default
    }

    fun putInt(key: String, value: Int) {
        prefs.edit().putLong(key, value.toLong()).apply()
    }

    fun removePrefixes(prefixes: List<String>) {
        val editor = prefs.edit()
        for (key in prefs.all.keys) {
            if (prefixes.any { key.startsWith(it) }) editor.remove(key)
        }
        editor.apply()
    }
}

enum class LaniBuyerLanguage(val code: String, val rtl: Boolean) {
    Ckb("ckb", true),
    Bad("bad", true),
    Ar("ar", true),
    En("en", false);

    val short: String
        get() = when (this) {
            Ckb -> "کو"
            Bad -> "باد"
            Ar -> "ع"
            En -> "EN"
        }

    companion object {
        val picker = listOf(Ckb, Bad, Ar, En)

        fun parse(raw: String?): LaniBuyerLanguage = when (raw?.trim()?.lowercase(Locale.US)) {
            "en" -> En
            "ar" -> Ar
            "bad", "badini", "bahdini" -> Bad
            else -> Ckb
        }

        fun load(context: Context): LaniBuyerLanguage {
            val prefs = FlutterPrefs(context)
            val raw = prefs.string(Pref.lang)
            val lang = parse(raw)
            if (raw != lang.code) prefs.putString(Pref.lang, lang.code)
            return lang
        }

        fun save(context: Context, lang: LaniBuyerLanguage) {
            FlutterPrefs(context).putString(Pref.lang, lang.code)
        }
    }
}

fun laniBuyerRtl(context: Context): Boolean =
    LaniBuyerLanguage.parse(FlutterPrefs(context).string(Pref.lang)).rtl

private enum class LaniCurrency(val code: String, val labelKey: String) {
    Iqd("IQD", "currency_iqd"),
    Usd("USD", "currency_usd"),
    Eur("EUR", "currency_eur");

    companion object {
        fun parse(raw: String?): LaniCurrency = when (raw?.trim()?.uppercase(Locale.US)) {
            "USD" -> Usd
            "EUR" -> Eur
            else -> Iqd
        }
    }
}

private enum class LaniFontChoice(val id: String) {
    Ubuntu("Ubuntu"),
    Nrt("NRT"),
    Peshang("Peshang");

    fun label(lang: LaniBuyerLanguage): String = when (this) {
        Ubuntu -> when (lang) {
            LaniBuyerLanguage.Ckb -> "ئوبونتو"
            LaniBuyerLanguage.Ar -> "أوبونتو"
            else -> "Ubuntu"
        }
        Nrt -> "NRT"
        Peshang -> when (lang) {
            LaniBuyerLanguage.Ckb -> "پێشەنگ"
            LaniBuyerLanguage.Ar -> "بيشانغ"
            else -> "Peshang"
        }
    }

    companion object {
        fun active(stored: String?, lang: LaniBuyerLanguage): String {
            val value = stored?.trim()?.lowercase(Locale.US).orEmpty()
            if (value.isEmpty()) return if (lang == LaniBuyerLanguage.En) Ubuntu.id else Nrt.id
            if (value == "k24" || value == "k24kurdish") return Nrt.id
            entries.firstOrNull { it.id.lowercase(Locale.US) == value }?.let { return it.id }
            if (value == "nunito" || value == "nunito sans") return "Nunito Sans"
            return if (lang == LaniBuyerLanguage.En) Ubuntu.id else Nrt.id
        }
    }
}

private object LaniDisplayMoney {
    var currency: String = "IQD"
    var usdToIqd: Double = 1475.0
    var eurToIqd: Double = 1590.0

    fun refresh() {
        val result = http("$ApiBase/api/storefront/chrome", "GET", null, null)
        val exchange = result.body?.optJSONObject("exchange") ?: return
        val usd = exchange.optDouble("usdToIqd", 0.0)
        val eur = exchange.optDouble("eurToIqd", 0.0)
        if (usd > 0) usdToIqd = usd
        if (eur > 0) eurToIqd = eur
    }
}

private object LaniCopy {
    private const val raw = """
{"ckb":{"back":"گەڕانەوە","settings_title":"ڕێکخستنەکان","settings_profile_sub":"زمان، ئاسایش، کاش و پشتگیری","settings_section_general":"گشتی","language":"زمان","lang_ckb":"کوردی","lang_bad":"بادینی","lang_ar":"العربية","lang_en":"English","currency":"دراو","currency_iqd":"دینار","currency_usd":"USD","currency_eur":"EUR","style_font":"شێوازی فۆنت","settings_section_security":"ئاسایش","biometric_lock":"قوفڵی بایۆمەتری","biometric_unavailable":"ئەم ئامێرە پشتگیری ناکات یان قوفڵی شاشە دانەنراوە.","biometric_enable_reason":"پشتڕاستی بکەرەوە بۆ چالاککردنی قوفڵی ئەپەکە","biometric_system_hint":"پەنجەمۆر، دەموچاو، یان PINی ئامێرەکە","biometric_use_device_pin":"بەکارھێنانی PINی ئامێرەکە","biometric_failed":"نەتوانرا ناسنامە پشتڕاست بکرێتەوە. دووبارە ھەوڵبدەرەوە.","biometric_lockout":"ھەوڵی ھەڵە زۆر درا. PINی ئامێر بەکاربھێنە یان کەمێک چاوەڕێ بکە.","biometric_not_enrolled":"ھیچ پەنجەمۆر یان دەموچاوێک تۆمار نەکراوە. لە ڕێکخستنەکانی مۆبایلەکەتی زیاد بکە.","profile_cancel":"پاشگەزبوونەوە","app_name":"Lani","session_idle_title":"قوفڵکردنی خۆکار","session_idle_sub":"قوفڵکردن یان دەرچوون دوای کاتێکی دیاریکراو لە بێچالاکی کاتێک لە ژوورەوەیت","session_idle_off":"ناچالاکە","session_idle_minutes":"{m} خولەک","settings_section_alerts":"ئاگادارییەکان","notifications_orders":"ئاگاداری دۆخی داواکاری","notifications_permission_denied":"مۆڵەتی ئاگادارییەکان ڕەتکرایەوە. لە ڕێکخستنەکانی سیستەم چالاکی بکە.","settings_section_data":"داتا و پشتگیری","settings_clear_cache":"پاککردنەوەی کاش","settings_clear_cache_sub":"بەتاڵکردنی شوێنی گیراو بە وێنەی بەرھەمەکان","settings_clear_cache_confirm":"وێنە داگیراوەکانی ئەم ئامێرە پاکبکرێنەوە؟","settings_cache_cleared":"کاشەکە پاک کرایەوە","settings_cache_failed":"نەتوانرا کاش پاکبکرێتەوە","legal_title":"یاسا و پاراستنی نھێنی","privacy_policy":"سیاسەتی پاراستنی نھێنی","terms_of_use":"مەرجەکانی بەکارھێنان","legal_privacy_body":"Lani زانیاری کڕیار (ناو، مۆبایل، ناونیشان، داواکاری) تەنھا بۆ جێبەجێکردن، گەیاندن و پشتگیری بەکاردەھێنێت. زانیارییەکان بە ھیچ جۆرێک نافرۆشرێن؛ ھاوبەشانی پارەدان و گەیاندن تەنھا ئەوە وەردەگرن کە پێویستە.","legal_terms_body":"بە بەکارھێنانی ئەپەکە، تۆ لەگەڵ مەرجەکانی کڕین، نرخی IQD، ڕێساکانی کەمترین بڕی داواکاری (MOQ) و سیاسەتی گەیاندن ڕازیت. پارەدان لە ڕێگەی پارەدان بە کاش لە کاتی گەیاندن یان جزدانە عێراقییەکان (FIB، FastPay، ZainCash، Qi) ئەنجام دەدرێت کاتێک کارا بن.","support_whatsapp":"پشتگیری WhatsApp","support_whatsapp_sub":"پەیوەندی ڕاستەوخۆ لەگەڵ پشتگیری Lani","support_open_failed":"نەتوانرا پشتگیری بکرێتەوە","settings_delete_account":"سڕینەوەی ھەژمار","settings_delete_account_sub":"ناچالاککردنی ھەژمار بە یەکجاری","settings_delete_step_body":"ھەژمارەکەت تا 30 ڕۆژ دەتوانرێت بگەڕێندرێتەوە. دوای ئەوە، ئەگەر داواکاریی کراوەت نەبێت، دەسڕدرێتەوە.","settings_delete_type_hint":"بۆ دڵنیابوونەوە بنووسە DELETE","settings_delete_type_mismatch":"دەبێت DELETE بنووسیت.","settings_delete_account_done":"ھەژمار سڕایەوە","continue":"بەردەوامبە","err_generic":"ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.","err_open_orders":"سەرەتا داواکارییە کراوەکان تەواو بکە، دواتر ھەژمارەکە دابخە.","settings_section_about":"دەربارەی ئەپ","rate_app":"ھەڵسەنگاندنی ئەپ","rate_app_sub":"ڕای خۆت لەسەر Google Play بنووسە","rate_app_failed":"نەتوانرا پەڕەی کۆگا بکرێتەوە","settings_check_update":"پشکنین بۆ نوێکردنەوە","settings_check_update_sub":"بەراوردکردنی ئەم وەشانە لەگەڵ وەشانی گووگڵ پلەی","settings_app_version":"وەشانی ئەپ","update_up_to_date":"تۆ نوێترین وەشان بەکاردەھێنیت","update_up_to_date_version":"ئەپەکەت نوێیە ({version})","update_version_line":"دامەزراو {current} ← بەردەست {live}","force_update_title":"نوێکردنەوە پێویستە","force_update_body":"ئەم وەشانە چیتر پشتگیری ناکرێت. تکایە ئەپەکە نوێبکەرەوە بۆ بەردەوامبوون.","soft_update_title":"نوێکردنەوە بەردەستە","soft_update_body":"وەشانێکی نوێتر بە کۆمەڵێک باشترسازی ئامادەیە. نوێی بکەرەوە کاتێک گونجاو بوو.","update_now":"ئێستا نوێی بکەرەوە","update_later":"دواتر","update_open_play":"نوێکردنەوە لە گووگڵ پلەی","update_open_app_store":"نوێکردنەوە لە ئەپ ستۆر","update_store_missing":"ئەم نوێکردنەوەیە ھێشتا لە ستۆر نییە.","update_download_failed":"داگرتنەکە نەکرا. لە ڕێگەی وێبگەڕەوە دەکرێتەوە."},"bad":{"back":"زڤڕین","settings_title":"ڕێکخستن","settings_profile_sub":"زمان، ئاسایش، کاش و پشتگیری","settings_section_general":"گشتی","language":"زمان","lang_ckb":"کوردی","lang_bad":"بادینی","lang_ar":"العربية","lang_en":"English","currency":"دراو","currency_iqd":"دینار","currency_usd":"USD","currency_eur":"EUR","style_font":"شێوازی فۆنت","settings_section_security":"ئاسایش","biometric_lock":"قوفڵی بایۆمەتری","biometric_unavailable":"ئەڤ ئامێرە پشتگیری ناکات یان قوفڵی شاشە دانەنراوە.","biometric_enable_reason":"پشتڕاستی بکەڤە بو چالاککرنا قوفڵی ئەپێ","biometric_system_hint":"پەنجەمۆر، دەموچاو، یان PINی ئامێرێ","biometric_use_device_pin":"بکارئینانی PINی ئامێرێ","biometric_failed":"نەشێت ناسنامە پشتڕاست بکرێتەوە. ژنوو ھەول بدەڤە.","biometric_lockout":"ھەوڵی ھەڵە زۆر درا. PINی ئامێر بەکاربھێنە یان کەمێک چاوەڕێ بکە.","biometric_not_enrolled":"ھیچ پەنجەمۆر یان دەموچاوێک تۆمار نەکریە. ژ ڕێکخستنی مۆبایلا تە زێدە بکە.","profile_cancel":"پاشڤەچوون","app_name":"Lani","session_idle_title":"قوفڵکرنا خۆکار","session_idle_sub":"قوفڵکرن یان دەرچوون دوای کاتێکی دیاریکراو ژ بێچالاکی کاتێک ژ ژوورەوەیت","session_idle_off":"ناچالاکە","session_idle_minutes":"{m} خولەک","settings_section_alerts":"ئاگاداری","notifications_orders":"ئاگاداری دۆخی داخوازی","notifications_permission_denied":"مۆڵەتی ئاگاداری ڕەتکرایەوە. ژ ڕێکخستنی سیستەم چالاکی بکە.","settings_section_data":"داتا و پشتگیری","settings_clear_cache":"پاککرنا کاش","settings_clear_cache_sub":"بەتاڵکرنا شوێنی گیراو بە وێنەی بەرھەم","settings_clear_cache_confirm":"وێنە داگرتیێن ئەڤ ئامێرە پاک بکرن؟","settings_cache_cleared":"کاش بە سەرکەوتوویی پاککرایەوە","settings_cache_failed":"نەشێت کاش پاک بکرێ","legal_title":"یاسا و پاراستنی نھێنی","privacy_policy":"سیاسەتی پاراستنی نھێنی","terms_of_use":"مەرجێن بکارئینان","legal_privacy_body":"Lani زانیاری کڕیار (ناو، مۆبایل، ناڤنیشان، داخوازی) تەنھا بو جێبەجێکرن، گەیاندن و پشتگیری بەکاردھینیت. زانیارییێن بە ھیچ جۆرێک نافرۆشرێن؛ ھاوبەشانی پارەدان و گەیاندن تەنھا ئەوە وەردگرن کە پێدڤیە.","legal_terms_body":"بە بکارئینانی ئەپێ، تە دگەل مەرجێن کڕین، نرخی IQD، ڕێساکانی کەمترین بڕی داخوازی (MOQ) و سیاسەتی گەیاندن ڕازیت. پارەدان ژ ڕێکا پارەدان بە کاش د کاتێ گەیاندن یان جزدانە عێراقییێن (FIB، FastPay، ZainCash، Qi) ئەنجام دەدرێت کاتێک کارا بن.","support_whatsapp":"پشتگیری WhatsApp","support_whatsapp_sub":"پەیوەندی ڕاستەوخۆ دگەل پشتگیری Lani","support_open_failed":"نەشێت پشتگیری بکرێتەوە","settings_delete_account":"ژێبەرنا ھەژمارێ","settings_delete_account_sub":"ناچالاککرنا ھەژمار بە یەکجاری","settings_delete_step_body":"ھەژمارا تە تا 30 ڕۆژان دشێت بھێتەڤە. پاشی، ئەگەر داخوازیا کریە نەبیت، دھێتە ژێبرن.","settings_delete_type_hint":"بو دڵنیابوونێ بنڤیسە DELETE","settings_delete_type_mismatch":"دڤێت DELETE بنڤیسی.","settings_delete_account_done":"ھەژمار ژێبەری","continue":"بەردەوامبە","err_generic":"ھەڵەیەک ڕوویدا. ژنوو ھەول بدەڤە.","err_open_orders":"سەرەتا داخوازیێت کریە تەمام بکە، پاشی ھەژمارێ بگرە.","settings_section_about":"دەربارەی ئەپ","rate_app":"ھەڵسەنگاندنی ئەپ","rate_app_sub":"ڕای خۆت ل سەر Google Play بنووسە","rate_app_failed":"نەشێت پەڕەی کۆگا بکرێتەوە","settings_check_update":"پشکنین بو نوێکرن","settings_check_update_sub":"بەراوردکرنا ئەڤ وەشانە دگەل وەشانا گووگڵ پلەی","settings_app_version":"وەشانی ئەپ","update_up_to_date":"تۆ نوێترین وەشان بەکاردەھێنیت","update_up_to_date_version":"ئەپا تە نوێیە ({version})","update_version_line":"دامەزراو {current} ← بەردەست {live}","force_update_title":"نوێکرن پێدڤیە","force_update_body":"ئەڤ وەشانە چیتر پشتگیری ناکرێت. ھیڤی دکەم ئەپێ نوێبکەڤە بو بەردەوامبوون.","soft_update_title":"نوێکرن بەردەستە","soft_update_body":"وەشانێکی نوێتر بە کۆمەڵێک باشترسازی ئامادەیە. نوێی بکەڤە کاتێک گونجاو بوو.","update_now":"نوکە نوێی بکەڤە","update_later":"پاشێ","update_open_play":"نوێکرن ل گووگڵ پلەی","update_open_app_store":"نوێکرن ل ئەپ ستۆر","update_store_missing":"ئەڤ نوێکرنە ھێشتا ل ستۆرێ نینە.","update_download_failed":"داگرتن سەرکەوتوو نەبوو. ژ ڕێکا وێبگەڕەوە دێتە کرن."},"ar":{"back":"رجوع","settings_title":"الإعدادات","settings_profile_sub":"اللغة، الأمان، الذاكرة المؤقتة والدعم","settings_section_general":"عام","language":"اللغة","lang_ckb":"کوردی","lang_bad":"باديني","lang_ar":"العربية","lang_en":"English","currency":"العملة","currency_iqd":"دينار","currency_usd":"USD","currency_eur":"EUR","style_font":"نمط الخط","settings_section_security":"الأمان","biometric_lock":"القفل البيومتري","biometric_unavailable":"الجهاز غير مدعوم أو لم يتم تعيين قفل للشاشة.","biometric_enable_reason":"قم بالتأكيد لتفعيل قفل التطبيق","biometric_system_hint":"بصمة الإصبع أو الوجه أو PIN الخاص بالجهاز","biometric_use_device_pin":"استخدام PIN الجهاز","biometric_failed":"تعذر التحقق من الهوية. حاول مجدداً.","biometric_lockout":"محاولات خاطئة كثيرة. استخدم PIN الجهاز أو انتظر قليلاً.","biometric_not_enrolled":"لم يتم تسجيل أي بصمة إصبع أو وجه. أضف واحداً من إعدادات الهاتف.","profile_cancel":"إلغاء","app_name":"Lani","session_idle_title":"القفل التلقائي","session_idle_sub":"قفل التطبيق أو تسجيل الخروج بعد فترة خمول أثناء تسجيل الدخول","session_idle_off":"متوقف","session_idle_minutes":"{m} دقيقة","settings_section_alerts":"التنبيهات","notifications_orders":"تنبيهات حالة الطلب","notifications_permission_denied":"تم رفض إذن الإشعارات. يرجى تفعيله من إعدادات النظام.","settings_section_data":"البيانات والدعم","settings_clear_cache":"مسح الذاكرة المؤقتة","settings_clear_cache_sub":"تفريغ المساحة المستخدمة لصور المنتجات","settings_clear_cache_confirm":"هل تريد مسح الصور المحملة مؤقتاً من هذا الجهاز؟","settings_cache_cleared":"تم مسح الذاكرة المؤقتة بنجاح","settings_cache_failed":"تعذر مسح الذاكرة المؤقتة","legal_title":"الشروط والخصوصية","privacy_policy":"سياسة الخصوصية","terms_of_use":"شروط الاستخدام","legal_privacy_body":"تستخدم Lani بيانات العملاء (الاسم، الهاتف، العنوان، الطلبات) فقط لتنفيذ وتوصيل الطلبات والدعم. لا يتم بيع البيانات إطلاقاً؛ ويتلقى شركاء الدفع والتوصيل المعلومات اللازمة فقط.","legal_terms_body":"باستخدام التطبيق، فإنك توافق على شروط الشراء، والتسعير بـ IQD، وقواعد الحد الأدنى للطلب (MOQ)، وسياسات التوصيل. الدفع متاح نقداً عند الاستلام أو عبر المحافظ العراقية (FIB، FastPay، ZainCash، Qi) عند تفعيلها.","support_whatsapp":"الدعم عبر WhatsApp","support_whatsapp_sub":"محادثة مباشرة مع دعم Lani","support_open_failed":"تعذر فتح الدعم","settings_delete_account":"حذف الحساب","settings_delete_account_sub":"إلغاء تفعيل هذا الحساب نهائياً","settings_delete_step_body":"يبقى الحساب قابلاً للاسترجاع لمدة 30 يوماً. بعدها يُحذف إذا لم يكن لديك طلب مفتوح.","settings_delete_type_hint":"اكتب DELETE للتأكيد","settings_delete_type_mismatch":"اكتب DELETE كما هو.","settings_delete_account_done":"تم حذف الحساب","continue":"متابعة","err_generic":"حدث خطأ غير متوقع. يرجى المحاولة مجدداً.","err_open_orders":"أنهِ الطلبات المفتوحة قبل إغلاق الحساب.","settings_section_about":"حول التطبيق","rate_app":"تقييم التطبيق","rate_app_sub":"اترك تقييمك على متجر Google Play","rate_app_failed":"تعذر فتح صفحة المتجر","settings_check_update":"التحقق من وجود تحديثات","settings_check_update_sub":"مقارنة هذا الإصدار مع النسخة على Google Play","settings_app_version":"إصدار التطبيق","update_up_to_date":"أنت تستخدم أحدث إصدار","update_up_to_date_version":"تطبيقك محدّث ({version})","update_version_line":"المثبت {current} ← المتاح {live}","force_update_title":"تحديث إجباري مطلوب","force_update_body":"هذا الإصدار لم يعد مدعوماً. يرجى تحديث التطبيق للمتابعة.","soft_update_title":"يتوفر تحديث جديد","soft_update_body":"يتوفر إصدار أحدث يتضمن تحسينات ومزايا جديدة. قم بالتحديث عندما يناسبك.","update_now":"تحديث الآن","update_later":"لاحقاً","update_open_play":"التحديث من Google Play","update_open_app_store":"التحديث من App Store","update_store_missing":"هذا التحديث غير موجود في المتجر بعد.","update_download_failed":"فشل التنزيل. سيتم فتح الرابط في المتصفح."},"en":{"back":"Back","settings_title":"Settings","settings_profile_sub":"Language, security, cache & support","settings_section_general":"General","language":"Language","lang_ckb":"کوردی","lang_bad":"Badînî","lang_ar":"العربية","lang_en":"English","currency":"Currency","currency_iqd":"IQD","currency_usd":"USD","currency_eur":"EUR","style_font":"Text style","settings_section_security":"Security","biometric_lock":"Biometric lock","biometric_unavailable":"Device unsupported or no screen lock set.","biometric_enable_reason":"Confirm to enable app lock","biometric_system_hint":"Fingerprint, face, or device PIN","biometric_use_device_pin":"Use device PIN","biometric_failed":"Could not verify. Try again.","biometric_lockout":"Too many attempts. Use device PIN or wait.","biometric_not_enrolled":"No fingerprint/face enrolled. Add one in phone Settings.","profile_cancel":"Cancel","app_name":"Lani","session_idle_title":"Auto-lock","session_idle_sub":"Lock or sign out after idle time while signed in","session_idle_off":"Off","session_idle_minutes":"{m} min","settings_section_alerts":"Alerts","notifications_orders":"Order status alerts","notifications_permission_denied":"Notification permission denied. Enable it in system settings.","settings_section_data":"Data & support","settings_clear_cache":"Clear cache","settings_clear_cache_sub":"Free space used by product images","settings_clear_cache_confirm":"Clear downloaded images from this device?","settings_cache_cleared":"Cache cleared","settings_cache_failed":"Could not clear cache","legal_title":"Terms & privacy","privacy_policy":"Privacy policy","terms_of_use":"Terms of use","legal_privacy_body":"Lani uses customer data (name, phone, address, orders) only to fulfill, deliver, and support orders. Data is not sold; payment/delivery partners receive only what is required.","legal_terms_body":"By using the app you accept purchase terms, IQD pricing, MOQ rules, and delivery policies. Payment is cash on delivery or Iraqi wallets (FIB, FastPay, Zain, Qi) when enabled.","support_whatsapp":"WhatsApp support","support_whatsapp_sub":"Chat with Lani support","support_open_failed":"Could not open WhatsApp","settings_delete_account":"Delete account","settings_delete_account_sub":"Permanently deactivate this account","settings_delete_step_body":"Your account stays recoverable for 30 days. After that it is removed if you have no open order. This is not instant.","settings_delete_type_hint":"Type DELETE to confirm","settings_delete_type_mismatch":"Type DELETE exactly.","settings_delete_account_done":"Account deleted","continue":"Continue","err_generic":"Something went wrong. Try again.","err_open_orders":"Finish open orders before closing the account.","settings_section_about":"About","rate_app":"Rate the app","rate_app_sub":"Leave a review on Google Play","rate_app_failed":"Could not open the store","settings_check_update":"Check for updates","settings_check_update_sub":"Compare this version with the one on Google Play","settings_app_version":"App version","update_up_to_date":"You're on the latest version","update_up_to_date_version":"You're up to date ({version})","update_version_line":"Installed {current} → live {live}","force_update_title":"Update required","force_update_body":"This version is no longer supported. Please update the app to continue.","soft_update_title":"Update available","soft_update_body":"A newer version is ready with improvements. Update when you can.","update_now":"Update now","update_later":"Later","update_open_play":"Update on Google Play","update_open_app_store":"Update on the App Store","update_store_missing":"This update is not on the store yet.","update_download_failed":"Download failed. Opening browser instead."}}
"""

    private val table: Map<String, Map<String, String>> by lazy {
        val root = runCatching { JSONObject(raw.trim()) }.getOrNull() ?: return@lazy emptyMap()
        val out = mutableMapOf<String, Map<String, String>>()
        val langs = root.keys()
        while (langs.hasNext()) {
            val lang = langs.next()
            val obj = root.optJSONObject(lang) ?: continue
            val row = mutableMapOf<String, String>()
            val keys = obj.keys()
            while (keys.hasNext()) {
                val key = keys.next()
                row[key] = obj.optString(key)
            }
            out[lang] = row
        }
        out
    }

    fun has(key: String, lang: LaniBuyerLanguage): Boolean =
        table[lang.code]?.containsKey(key) == true || table["ckb"]?.containsKey(key) == true || table["en"]?.containsKey(key) == true

    fun t(key: String, lang: LaniBuyerLanguage, vars: Map<String, String> = emptyMap()): String {
        var value = table[lang.code]?.get(key) ?: table["ckb"]?.get(key) ?: table["en"]?.get(key) ?: key
        vars.forEach { (name, replacement) -> value = value.replace("{$name}", replacement) }
        return latinDigits(value)
    }

    private fun latinDigits(input: String): String {
        val out = StringBuilder()
        for (ch in input) {
            val code = ch.code
            when {
                code in 0x0660..0x0669 -> out.append(('0'.code + (code - 0x0660)).toChar())
                code in 0x06F0..0x06F9 -> out.append(('0'.code + (code - 0x06F0)).toChar())
                code == 0x066C -> out.append(',')
                code == 0x066B -> out.append('.')
                else -> out.append(ch)
            }
        }
        return out.toString()
    }
}

private enum class SettingsDialog { ClearCache, DeleteIntro, DeleteType, Update }

@Composable
fun LaniSettingsScreen(onBack: () -> Unit, onSignedOut: () -> Unit = {}) {
    val context = LocalContext.current
    val view = LocalView.current
    val scope = rememberCoroutineScope()
    val prefs = remember { FlutterPrefs(context) }
    var lang by remember { mutableStateOf(LaniBuyerLanguage.load(context)) }
    var currency by remember { mutableStateOf(LaniCurrency.parse(prefs.string(Pref.currency))) }
    var fontStored by remember { mutableStateOf(prefs.string(Pref.font)) }
    var idle by remember { mutableStateOf(prefs.int(Pref.idle, 0).let { if (it in Pref.idleChoices) it else 0 }) }
    var notifyOn by remember { mutableStateOf(prefs.bool(Pref.notify, true)) }
    var signedIn by remember { mutableStateOf(false) }
    var versionText by remember { mutableStateOf(appVersion(context)) }
    var bioReady by remember { mutableStateOf<Boolean?>(null) }
    var bioOn by remember { mutableStateOf(false) }
    var bioSubtitle by remember { mutableStateOf("") }
    var legal by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var note by remember { mutableStateOf("") }
    var noteError by remember { mutableStateOf(false) }
    var dialog by remember { mutableStateOf<SettingsDialog?>(null) }
    var deleteTyped by remember { mutableStateOf("") }
    var updateForce by remember { mutableStateOf(false) }
    var updateMessage by remember { mutableStateOf("") }
    var pendingSoft by remember { mutableStateOf("") }

    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        prefs.putBool(Pref.notify, granted)
        notifyOn = granted
        if (!granted) {
            note = LaniCopy.t("notifications_permission_denied", LaniBuyerLanguage.load(context))
            noteError = true
        }
    }

    fun t(key: String, vars: Map<String, String> = emptyMap()): String {
        val value = LaniCopy.t(key, lang, vars)
        if (value == key && key != "err_generic" && !LaniCopy.has(key, lang)) return LaniCopy.t("err_generic", lang)
        return value
    }

    fun fail(message: String) {
        note = message
        noteError = true
    }

    fun light() { view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK) }
    fun medium() { view.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK) }

    fun refreshBio() {
        bioOn = prefs.bool(Pref.biometric, false)
        val allowed = biometricAllowed(context)
        bioReady = allowed || bioOn
        bioSubtitle = if (allowed) biometricSummary(context, lang.rtl) else t("biometric_unavailable")
    }

    fun setBiometric(on: Boolean) {
        light()
        if (!on) {
            prefs.putBool(Pref.biometric, false)
            bioOn = false
            refreshBio()
            return
        }
        val activity = context.findActivity()
        if (activity == null || !biometricAllowed(context)) {
            fail(t("biometric_unavailable"))
            refreshBio()
            return
        }
        promptBiometric(activity, t("app_name"), t("biometric_system_hint")) { result ->
            when (result) {
                BioOutcome.Success -> {
                    prefs.putBool(Pref.biometric, true)
                    note = ""
                    noteError = false
                }
                BioOutcome.Canceled -> Unit
                BioOutcome.Lockout -> fail(t("biometric_lockout"))
                BioOutcome.NotEnrolled -> fail(t("biometric_not_enrolled"))
                BioOutcome.Unavailable -> fail(t("biometric_unavailable"))
                BioOutcome.Failed -> fail(t("biometric_failed"))
            }
            refreshBio()
        }
    }

    fun setNotify(on: Boolean) {
        light()
        if (!on) {
            prefs.putBool(Pref.notify, false)
            notifyOn = false
            return
        }
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            permission.launch(Manifest.permission.POST_NOTIFICATIONS)
            return
        }
        prefs.putBool(Pref.notify, true)
        notifyOn = true
    }

    val direction = if (lang.rtl) LayoutDirection.Rtl else LayoutDirection.Ltr
    CompositionLocalProvider(LocalLayoutDirection provides direction) {
        Box(Modifier.fillMaxSize().background(Canvas)) {
            Column(
                Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(20.dp),
            ) {
                Line(t("back"), 16, Ocean, FontWeight.SemiBold, Modifier.clickable {
                    if (legal) legal = false else onBack()
                })
                if (legal) {
                    Line(t("legal_title"), 22, Ink, FontWeight.Bold)
                    Line(t("privacy_policy"), 18, Ocean, FontWeight.Bold)
                    Line(t("legal_privacy_body"), 15, Muted, FontWeight.Medium)
                    Line(t("terms_of_use"), 18, Ocean, FontWeight.Bold, Modifier.padding(top = 12.dp))
                    Line(t("legal_terms_body"), 15, Muted, FontWeight.Medium)
                } else {
                    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Line(t("settings_title"), 22, Ink, FontWeight.Bold)
                        Line(t("settings_profile_sub"), 14, Muted, FontWeight.Medium)
                        if (note.isNotEmpty()) Line(note, 14, if (noteError) Danger else Ink, FontWeight.Medium)
                    }
                    section(t("settings_section_general")) {
                        preference(t("language")) {
                            chips(LaniBuyerLanguage.picker.map { it.code to t("lang_${it.code}") }, lang.code) { id ->
                                val next = LaniBuyerLanguage.entries.firstOrNull { it.code == id } ?: return@chips
                                light()
                                LaniBuyerLanguage.save(context, next)
                                lang = next
                                refreshBio()
                            }
                        }
                        preference(t("currency")) {
                            chips(LaniCurrency.entries.map { it.code to t(it.labelKey) }, currency.code) { id ->
                                val next = LaniCurrency.entries.firstOrNull { it.code == id } ?: return@chips
                                light()
                                prefs.putString(Pref.currency, next.code)
                                LaniDisplayMoney.currency = next.code
                                currency = next
                            }
                        }
                        preference(t("style_font")) {
                            val active = LaniFontChoice.active(fontStored, lang)
                            chips(LaniFontChoice.entries.map { it.id to it.label(lang) }, active) { id ->
                                light()
                                prefs.putString(Pref.font, id)
                                fontStored = id
                            }
                        }
                    }
                    section(t("settings_section_security")) {
                        when {
                            bioReady == null -> Box(Modifier.fillMaxWidth().height(44.dp).clip(RoundedCornerShape(12.dp)).background(Soft))
                            bioReady == false && !bioOn -> Column {
                                Line(t("biometric_lock"), 16, Ink, FontWeight.SemiBold)
                                Line(t("biometric_unavailable"), 13, Muted, FontWeight.Medium)
                            }
                            else -> Column {
                                switchRow(t("biometric_lock"), bioOn) { setBiometric(it) }
                                if (bioSubtitle.isNotEmpty()) Line(bioSubtitle, 13, Muted, FontWeight.Medium)
                            }
                        }
                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Line(t("session_idle_title"), 16, Ink, FontWeight.SemiBold)
                            Line(t("session_idle_sub"), 13, Muted, FontWeight.Medium)
                            chips(Pref.idleChoices.map { minutes ->
                                minutes.toString() to if (minutes <= 0) t("session_idle_off") else t("session_idle_minutes", mapOf("m" to minutes.toString()))
                            }, idle.toString()) { id ->
                                val minutes = id.toIntOrNull() ?: 0
                                val saved = if (minutes in Pref.idleChoices) minutes else 0
                                light()
                                prefs.putInt(Pref.idle, saved)
                                idle = saved
                            }
                        }
                    }
                    section(t("settings_section_alerts")) {
                        switchRow(t("notifications_orders"), notifyOn) { setNotify(it) }
                    }
                    section(t("settings_section_data")) {
                        cell(t("settings_clear_cache"), t("settings_clear_cache_sub")) {
                            medium()
                            dialog = SettingsDialog.ClearCache
                        }
                        cell(t("legal_title"), t("privacy_policy")) {
                            light()
                            legal = true
                        }
                        cell(t("support_whatsapp"), t("support_whatsapp_sub")) {
                            light()
                            if (!openExternal(context, Uri.parse("https://wa.me/$WhatsAppDigits"))) {
                                fail(t("support_open_failed"))
                            }
                        }
                        if (signedIn) {
                            cell(t("settings_delete_account"), t("settings_delete_account_sub"), danger = true) {
                                medium()
                                dialog = SettingsDialog.DeleteIntro
                            }
                        }
                    }
                    section(t("settings_section_about")) {
                        cell(t("rate_app"), t("rate_app_sub")) {
                            light()
                            if (!openPlayListing(context)) fail(t("rate_app_failed"))
                        }
                        cell(t("settings_check_update"), t("settings_check_update_sub"), dimmed = busy) {
                            scope.launch {
                                if (busy) return@launch
                                busy = true
                                note = ""
                                medium()
                                val current = appVersion(context)
                                val remote = withContext(Dispatchers.IO) { fetchUpdate() }
                                busy = false
                                val live = remote?.live.orEmpty()
                                when (remote?.severity(current) ?: UpdateSeverity.None) {
                                    UpdateSeverity.None -> {
                                        val shown = live.ifEmpty { current }
                                        note = if (shown.isEmpty()) t("update_up_to_date") else t("update_up_to_date_version", mapOf("version" to shown))
                                        noteError = false
                                    }
                                    UpdateSeverity.Soft -> {
                                        val opened = openStore(context)
                                        if (!opened) {
                                            pendingSoft = remote?.soft.orEmpty()
                                            updateForce = false
                                            updateMessage = updateBody({ key, vars -> t(key, vars) }, false, current, live.ifEmpty { remote?.soft.orEmpty() })
                                            dialog = SettingsDialog.Update
                                        }
                                    }
                                    UpdateSeverity.Force -> {
                                        pendingSoft = ""
                                        updateForce = true
                                        updateMessage = updateBody({ key, vars -> t(key, vars) }, true, current, live.ifEmpty { remote?.minApp.orEmpty() })
                                        dialog = SettingsDialog.Update
                                        openStore(context)
                                    }
                                }
                            }
                        }
                        Column(Modifier.padding(vertical = 8.dp)) {
                            Line(t("settings_app_version"), 16, Ink, FontWeight.SemiBold)
                            Line(versionText, 13, Muted, FontWeight.Medium, tabular = true)
                        }
                    }
                }
            }
            val current = dialog
            if (current != null) {
                Dialog(onDismissRequest = {
                    if (current == SettingsDialog.Update && updateForce) return@Dialog
                    if (current == SettingsDialog.Update) dismissSoft(prefs, updateForce, pendingSoft)
                    dialog = null
                }) {
                    Column(
                        Modifier.clip(RoundedCornerShape(16.dp)).background(Color.White).padding(16.dp),
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        Line(dialogTitle(current, updateForce) { t(it) }, 18, Ink, FontWeight.Bold)
                        Line(dialogMessage(current, updateMessage) { t(it) }, 15, Muted, FontWeight.Medium)
                        if (current == SettingsDialog.DeleteType) {
                            BasicTextField(
                                value = deleteTyped,
                                onValueChange = { deleteTyped = it },
                                textStyle = TextStyle(color = Ink, fontSize = 16.sp, fontWeight = FontWeight.SemiBold),
                                cursorBrush = SolidColor(Ocean),
                                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Characters),
                                modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(Soft).padding(12.dp),
                            )
                        }
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            if (current != SettingsDialog.Update || !updateForce) {
                                Line(
                                    if (current == SettingsDialog.Update) t("update_later") else t("profile_cancel"),
                                    16,
                                    Ocean,
                                    FontWeight.SemiBold,
                                    Modifier.clickable {
                                        if (current == SettingsDialog.Update) dismissSoft(prefs, updateForce, pendingSoft)
                                        dialog = null
                                    },
                                )
                            }
                            Spacer(Modifier.weight(1f))
                            val destructive = current == SettingsDialog.ClearCache || current == SettingsDialog.DeleteType
                            Line(
                                dialogConfirm(current) { t(it) },
                                16,
                                Color.White,
                                FontWeight.SemiBold,
                                Modifier
                                    .clip(RoundedCornerShape(24.dp))
                                    .background(if (destructive) Danger else Ocean)
                                    .clickable(enabled = !busy) {
                                        when (current) {
                                            SettingsDialog.ClearCache -> {
                                                dialog = null
                                                if (clearCache(context, prefs)) {
                                                    note = t("settings_cache_cleared")
                                                    noteError = false
                                                } else {
                                                    fail(t("settings_cache_failed"))
                                                }
                                            }
                                            SettingsDialog.DeleteIntro -> {
                                                deleteTyped = ""
                                                dialog = SettingsDialog.DeleteType
                                            }
                                            SettingsDialog.DeleteType -> {
                                                val typed = deleteTyped.trim()
                                                dialog = null
                                                if (typed != "DELETE") {
                                                    fail(t("settings_delete_type_mismatch"))
                                                } else {
                                                    scope.launch {
                                                        if (busy) return@launch
                                                        busy = true
                                                        val result = withContext(Dispatchers.IO) { deleteAccount(context) }
                                                        busy = false
                                                        if (result.ok) {
                                                            prefs.putBool(Pref.biometric, false)
                                                            BuyerSession.clear(context)
                                                            signedIn = false
                                                            bioOn = false
                                                            note = t("settings_delete_account_done")
                                                            noteError = false
                                                            onSignedOut()
                                                            onBack()
                                                        } else {
                                                            fail(spoken(result.errorKey, lang))
                                                        }
                                                    }
                                                }
                                            }
                                            SettingsDialog.Update -> {
                                                dialog = null
                                                scope.launch {
                                                    val opened = openStore(context)
                                                    if (!opened) fail(t("update_store_missing"))
                                                }
                                            }
                                        }
                                    }
                                    .padding(horizontal = 16.dp, vertical = 10.dp),
                            )
                        }
                    }
                }
            }
        }
    }

    LaunchedEffect(Unit) {
        BuyerSession.load(context)
        signedIn = !BuyerSession.token.isNullOrBlank()
        versionText = appVersion(context)
        LaniDisplayMoney.currency = currency.code
        refreshBio()
        withContext(Dispatchers.IO) { runCatching { LaniDisplayMoney.refresh() } }
    }
}

@Composable
fun LaniLanguageButton() {
    val context = LocalContext.current
    val view = LocalView.current
    var lang by remember { mutableStateOf(LaniBuyerLanguage.load(context)) }
    var open by remember { mutableStateOf(false) }
    val direction = if (lang.rtl) LayoutDirection.Rtl else LayoutDirection.Ltr
    CompositionLocalProvider(LocalLayoutDirection provides direction) {
        Line(
            lang.short,
            12,
            Ocean,
            FontWeight.Bold,
            Modifier
                .clip(RoundedCornerShape(20.dp))
                .background(Soft)
                .clickable { open = true }
                .padding(horizontal = 10.dp, vertical = 8.dp),
        )
        if (open) {
            Dialog(onDismissRequest = { open = false }) {
                Column(
                    Modifier.clip(RoundedCornerShape(16.dp)).background(Color.White).padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    Line(LaniCopy.t("language", lang), 22, Ink, FontWeight.Bold, Modifier.padding(bottom = 8.dp))
                    LaniBuyerLanguage.picker.forEach { item ->
                        Row(
                            Modifier.fillMaxWidth().clickable {
                                view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
                                LaniBuyerLanguage.save(context, item)
                                lang = item
                                open = false
                            }.padding(vertical = 12.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Line(
                                LaniCopy.t("lang_${item.code}", lang),
                                16,
                                if (item == lang) Ocean else Ink,
                                FontWeight.SemiBold,
                                Modifier.weight(1f),
                            )
                            if (item == lang) Box(Modifier.size(10.dp).clip(CircleShape).background(Ocean))
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun section(title: String, content: @Composable () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Line(title, 13, Muted, FontWeight.SemiBold)
        Column(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(Color.White).padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) { content() }
    }
}

@Composable
private fun preference(title: String, content: @Composable () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Line(title, 14, Ink, FontWeight.Bold)
        content()
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun chips(items: List<Pair<String, String>>, selected: String, onSelect: (String) -> Unit) {
    FlowRow(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        items.forEach { (id, label) ->
            val on = id == selected
            Line(
                label,
                14,
                if (on) Color.White else Ocean,
                FontWeight.SemiBold,
                Modifier
                    .clip(RoundedCornerShape(20.dp))
                    .background(if (on) Ocean else Soft)
                    .clickable { onSelect(id) }
                    .padding(horizontal = 12.dp, vertical = 8.dp),
            )
        }
    }
}

@Composable
private fun cell(title: String, subtitle: String, danger: Boolean = false, dimmed: Boolean = false, onClick: () -> Unit) {
    Column(
        Modifier
            .fillMaxWidth()
            .alpha(if (dimmed) 0.5f else 1f)
            .clickable(enabled = !dimmed, onClick = onClick)
            .padding(vertical = 4.dp),
    ) {
        Line(title, 16, if (danger) Danger else Ink, FontWeight.SemiBold)
        Line(subtitle, 13, Muted, FontWeight.Medium)
    }
}

@Composable
private fun switchRow(title: String, on: Boolean, onChange: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Line(title, 16, Ink, FontWeight.SemiBold, Modifier.weight(1f))
        val thumb = if (on) Alignment.CenterEnd else Alignment.CenterStart
        Box(
            Modifier
                .padding(start = 12.dp)
                .width(52.dp)
                .height(32.dp)
                .clip(RoundedCornerShape(16.dp))
                .background(if (on) Ocean else Soft)
                .clickable { onChange(!on) }
                .padding(4.dp),
            contentAlignment = thumb,
        ) {
            Box(Modifier.size(24.dp).clip(CircleShape).background(Color.White))
        }
    }
}

@Composable
private fun Line(
    text: String,
    size: Int,
    color: Color,
    weight: FontWeight,
    modifier: Modifier = Modifier,
    tabular: Boolean = false,
) {
    BasicText(
        text = text,
        modifier = modifier,
        style = TextStyle(
            color = color,
            fontSize = size.sp,
            fontWeight = weight,
            textAlign = TextAlign.Start,
            fontFeatureSettings = if (tabular) "tnum" else null,
        ),
    )
}

private fun dialogTitle(kind: SettingsDialog, force: Boolean, t: (String) -> String): String = when (kind) {
    SettingsDialog.ClearCache -> t("settings_clear_cache")
    SettingsDialog.DeleteIntro, SettingsDialog.DeleteType -> t("settings_delete_account")
    SettingsDialog.Update -> t(if (force) "force_update_title" else "soft_update_title")
}

private fun dialogMessage(kind: SettingsDialog, update: String, t: (String) -> String): String = when (kind) {
    SettingsDialog.ClearCache -> t("settings_clear_cache_confirm")
    SettingsDialog.DeleteIntro, SettingsDialog.DeleteType -> t("settings_delete_step_body")
    SettingsDialog.Update -> update
}

private fun dialogConfirm(kind: SettingsDialog, t: (String) -> String): String = when (kind) {
    SettingsDialog.ClearCache -> t("settings_clear_cache")
    SettingsDialog.DeleteIntro -> t("continue")
    SettingsDialog.DeleteType -> t("settings_delete_account")
    SettingsDialog.Update -> t("update_open_play")
}

private fun updateBody(t: (String, Map<String, String>) -> String, force: Boolean, current: String, live: String): String {
    var message = t(if (force) "force_update_body" else "soft_update_body", emptyMap())
    if (current.isNotEmpty() && live.isNotEmpty()) {
        message += "\n\n" + t("update_version_line", mapOf("current" to current, "live" to live))
    }
    return message
}

private fun spoken(key: String?, lang: LaniBuyerLanguage): String {
    if (key.isNullOrEmpty() || !LaniCopy.has(key, lang)) return LaniCopy.t("err_generic", lang)
    return LaniCopy.t(key, lang)
}

private fun dismissSoft(prefs: FlutterPrefs, force: Boolean, version: String) {
    if (!force && version.isNotEmpty()) prefs.putString(Pref.softDismiss, version)
}

private fun clearCache(context: Context, prefs: FlutterPrefs): Boolean = runCatching {
    prefs.removePrefixes(listOf("flutter.lani_cache_", "flutter.dio_cache_", "lani_cache_", "dio_cache_"))
    val names = listOf("image_cache", "image_manager_disk_cache", "libCachedImageData", "coil")
    listOfNotNull(context.cacheDir, context.externalCacheDir).forEach { root ->
        root.listFiles()?.forEach { file ->
            if (names.any { file.name.contains(it, ignoreCase = true) }) file.deleteRecursively()
        }
    }
    true
}.getOrDefault(false)

private fun Context.findActivity(): Activity? {
    var current: Context = this
    while (current is ContextWrapper) {
        if (current is Activity) return current
        current = current.baseContext
    }
    return null
}

private fun openExternal(context: Context, uri: Uri): Boolean = try {
    val intent = Intent(Intent.ACTION_VIEW, uri)
    if (context !is Activity) intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    context.startActivity(intent)
    true
} catch (_: ActivityNotFoundException) {
    false
}

private fun openPlayListing(context: Context): Boolean {
    val market = Uri.parse("market://details?id=$PackageId")
    val web = Uri.parse("https://play.google.com/store/apps/details?id=$PackageId")
    return openExternal(context, market) || openExternal(context, web)
}

private suspend fun openStore(context: Context): Boolean {
    val activity = context.findActivity() ?: return openPlayListing(context)
    return suspendCancellableCoroutine { cont ->
        val manager = AppUpdateManagerFactory.create(activity)
        manager.appUpdateInfo
            .addOnSuccessListener { info ->
                val ready = info.updateAvailability() == UpdateAvailability.UPDATE_AVAILABLE &&
                    info.isUpdateTypeAllowed(AppUpdateType.IMMEDIATE)
                if (!ready) {
                    if (cont.isActive) cont.resume(openPlayListing(activity))
                    return@addOnSuccessListener
                }
                try {
                    manager.startUpdateFlowForResult(
                        info,
                        activity,
                        AppUpdateOptions.newBuilder(AppUpdateType.IMMEDIATE).build(),
                        4817,
                    )
                    if (cont.isActive) cont.resume(true)
                } catch (_: Exception) {
                    if (cont.isActive) cont.resume(openPlayListing(activity))
                }
            }
            .addOnFailureListener {
                if (cont.isActive) cont.resume(openPlayListing(activity))
            }
    }
}

private enum class BioOutcome { Success, Canceled, Lockout, NotEnrolled, Unavailable, Failed }

private const val negativeButton = 13

private fun biometricAllowed(context: Context): Boolean {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return false
    val manager = context.getSystemService(BiometricManager::class.java) ?: return false
    val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
        manager.canAuthenticate(
            BiometricManager.Authenticators.BIOMETRIC_WEAK or BiometricManager.Authenticators.DEVICE_CREDENTIAL,
        )
    } else {
        @Suppress("DEPRECATION")
        manager.canAuthenticate()
    }
    return code == BiometricManager.BIOMETRIC_SUCCESS || code == BiometricManager.BIOMETRIC_ERROR_NONE_ENROLLED
}

private fun biometricSummary(context: Context, rtl: Boolean): String {
    val pm = context.packageManager
    val labels = mutableListOf<String>()
    if (pm.hasSystemFeature(PackageManager.FEATURE_FINGERPRINT)) labels += if (rtl) "پەنجەمۆر" else "Fingerprint"
    if (Build.VERSION.SDK_INT >= 29 && pm.hasSystemFeature(PackageManager.FEATURE_FACE)) labels += if (rtl) "دەموچاو" else "Face"
    if (labels.isEmpty()) return if (rtl) "PIN / نەخشە / وشەی نھێنی" else "PIN / pattern / password"
    labels += if (rtl) "یان قوفڵی شاشە" else "or screen lock"
    return labels.joinToString(" · ")
}

private fun promptBiometric(activity: Activity, title: String, hint: String, onResult: (BioOutcome) -> Unit) {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
        onResult(BioOutcome.Unavailable)
        return
    }
    val builder = BiometricPrompt.Builder(activity).setTitle(title).setSubtitle(hint)
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
        builder.setAllowedAuthenticators(
            BiometricManager.Authenticators.BIOMETRIC_WEAK or BiometricManager.Authenticators.DEVICE_CREDENTIAL,
        )
    } else {
        @Suppress("DEPRECATION")
        builder.setDeviceCredentialAllowed(true)
    }
    builder.build().authenticate(
        CancellationSignal(),
        activity.mainExecutor,
        object : BiometricPrompt.AuthenticationCallback() {
            override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                onResult(BioOutcome.Success)
            }

            override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                onResult(
                    when (errorCode) {
                        BiometricPrompt.BIOMETRIC_ERROR_USER_CANCELED,
                        BiometricPrompt.BIOMETRIC_ERROR_CANCELED,
                        BiometricPrompt.BIOMETRIC_ERROR_TIMEOUT,
                        negativeButton -> BioOutcome.Canceled
                        BiometricPrompt.BIOMETRIC_ERROR_LOCKOUT,
                        BiometricPrompt.BIOMETRIC_ERROR_LOCKOUT_PERMANENT -> BioOutcome.Lockout
                        BiometricPrompt.BIOMETRIC_ERROR_NO_BIOMETRICS -> BioOutcome.NotEnrolled
                        BiometricPrompt.BIOMETRIC_ERROR_HW_NOT_PRESENT,
                        BiometricPrompt.BIOMETRIC_ERROR_HW_UNAVAILABLE,
                        BiometricPrompt.BIOMETRIC_ERROR_NO_DEVICE_CREDENTIAL -> BioOutcome.Unavailable
                        else -> BioOutcome.Failed
                    },
                )
            }
        },
    )
}

private data class DeleteResult(val ok: Boolean, val errorKey: String?)

private fun deleteAccount(context: Context): DeleteResult {
    BuyerSession.load(context)
    val token = BuyerSession.token
    if (token.isNullOrBlank()) return DeleteResult(false, "err_generic")
    val result = http("$ApiBase/api/storefront/auth/me", "DELETE", """{"confirm":"DELETE"}""", token)
    if (result.code in 200..299) return DeleteResult(true, null)
    val key = result.body?.optString("errorKey")?.trim().orEmpty()
    return DeleteResult(false, key.ifEmpty { "err_generic" })
}

private data class HttpResult(val code: Int, val body: JSONObject?)

private fun http(url: String, method: String, json: String?, token: String?): HttpResult {
    val conn = URL(url).openConnection() as HttpURLConnection
    return try {
        conn.requestMethod = method
        conn.connectTimeout = 20000
        conn.readTimeout = 20000
        conn.setRequestProperty("Accept", "application/json")
        if (!token.isNullOrEmpty()) conn.setRequestProperty("Authorization", "Bearer $token")
        if (json != null) {
            val bytes = json.toByteArray(Charsets.UTF_8)
            conn.doOutput = true
            conn.setRequestProperty("Content-Type", "application/json")
            conn.setFixedLengthStreamingMode(bytes.size)
            if (method == "DELETE") conn.requestMethod = "DELETE"
            conn.outputStream.use { it.write(bytes) }
        }
        val code = conn.responseCode
        val stream = if (code in 200..299) conn.inputStream else conn.errorStream
        val text = stream?.bufferedReader()?.use { it.readText() }.orEmpty()
        HttpResult(code, if (text.isBlank()) null else runCatching { JSONObject(text) }.getOrNull())
    } catch (_: Exception) {
        HttpResult(0, null)
    } finally {
        conn.disconnect()
    }
}

private enum class UpdateSeverity { None, Soft, Force }

private data class RemoteVersion(val minApp: String, val soft: String, val published: String) {
    val live: String
        get() = published.ifEmpty { soft.ifEmpty { minApp } }

    fun severity(current: String): UpdateSeverity {
        if (minApp.isNotEmpty() && compareVersions(current, minApp) < 0) return UpdateSeverity.Force
        if (soft.isNotEmpty() && compareVersions(current, soft) < 0) return UpdateSeverity.Soft
        return UpdateSeverity.None
    }

    val useful: Boolean get() = minApp.isNotEmpty() || soft.isNotEmpty() || published.isNotEmpty()
}

private fun fetchUpdate(): RemoteVersion? {
    health("$ApiBase/api/health")?.let { return it }
    health("$ApiBase/api/storefront/health")?.let { return it }
    published("https://download.lanicenter.com/releases/app-version.json")?.let { return it }
    return published("https://lanicenter.com/releases/app-version.json")
}

private fun health(url: String): RemoteVersion? {
    val result = http(url, "GET", null, null)
    val obj = result.body ?: return null
    if (result.code !in 200..299) return null
    val remote = parseHealth(obj)
    return remote.takeIf { it.useful }
}

private fun published(url: String): RemoteVersion? {
    val result = http(url, "GET", null, null)
    val obj = result.body ?: return null
    if (result.code !in 200..299) return null
    val version = jsonText(obj, "version")
    if (version.isEmpty()) return null
    val force = obj.optBoolean("forceUpdate", false)
    return RemoteVersion(if (force) version else "", if (force) "" else version, version)
}

private fun parseHealth(obj: JSONObject): RemoteVersion {
    val published = jsonText(obj, "publishedAppVersion")
    val softRaw = jsonText(obj, "softMinAppVersion")
    val merged = newerVersion(softRaw, published)
    val soft = if (published.isNotEmpty() && merged.isNotEmpty() && compareVersions(merged, published) > 0) published else merged
    return RemoteVersion(jsonText(obj, "minAppVersion"), soft, published)
}

private fun jsonText(obj: JSONObject, key: String): String {
    if (!obj.has(key) || obj.isNull(key)) return ""
    val value = obj.opt(key)?.toString()?.trim().orEmpty()
    return if (value == "null") "" else value
}

private fun newerVersion(a: String, b: String): String {
    val left = a.trim()
    val right = b.trim()
    if (left.isEmpty()) return right
    if (right.isEmpty()) return left
    return if (compareVersions(left, right) >= 0) left else right
}

private fun compareVersions(a: String, b: String): Int {
    val left = versionParts(a)
    val right = versionParts(b)
    val count = maxOf(left.size, right.size)
    for (index in 0 until count) {
        val av = left.getOrElse(index) { 0 }
        val bv = right.getOrElse(index) { 0 }
        if (av != bv) return if (av < bv) -1 else 1
    }
    return 0
}

private fun versionParts(raw: String): List<Int> {
    val cleaned = raw.trim().filter { it.isDigit() || it == '.' || it == '+' }
    if (cleaned.isEmpty()) return emptyList()
    return cleaned.split('.', '+').filter { it.isNotEmpty() }.map { it.toIntOrNull() ?: 0 }
}

private fun appVersion(context: Context): String = runCatching {
    val info = context.packageManager.getPackageInfo(context.packageName, 0)
    val name = info.versionName?.trim().orEmpty()
    if (name.isEmpty()) return ""
    if (name.contains("+")) return name
    val build = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else {
        @Suppress("DEPRECATION")
        info.versionCode.toLong()
    }
    if (build >= 1_000_000_000L) name else "$name+$build"
}.getOrDefault("")
