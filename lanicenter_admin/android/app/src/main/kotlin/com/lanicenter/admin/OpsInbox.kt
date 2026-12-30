package com.lanicenter.admin

import android.content.Context
import android.graphics.RenderEffect
import android.graphics.Shader
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.HapticFeedbackConstants
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Spring
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.asComposeRenderEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.ProtocolException
import java.net.URL
import java.net.URLEncoder
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.DateTimeParseException
import java.time.format.FormatStyle
import java.util.Locale
import kotlin.math.min

private val Rose = Color(0xFFE11D48)
private val CanvasColor = Color(0xFFF2F2F7)
private val Ink = Color(0xFF1C1917)
private val Muted = Color(0xFF57534E)
private val PageSize = 40
private val Tabular = TextStyle(fontFeatureSettings = "tnum")

private enum class OpsLang { EN, CKB, BAD, AR }

private class OpsCopy(val lang: OpsLang) {
    val rtl: Boolean = lang != OpsLang.EN

    fun t(key: String): String = (tables[lang] ?: tables.getValue(OpsLang.CKB))[key] ?: key

    fun statusLabel(raw: String): String = when (raw) {
        "OPEN" -> t("svc_status_open")
        "TRIAGED" -> t("svc_status_triaged")
        "RESOLVED" -> t("svc_status_resolved")
        "CLOSED" -> t("svc_status_closed")
        "" -> t("all")
        else -> raw
    }

    fun sourceLabel(raw: String): String = when (raw) {
        "BUYER" -> t("svc_source_buyer")
        "SUPPLIER" -> t("svc_source_supplier")
        "SYSTEM" -> t("svc_source_system")
        "OPERATOR" -> t("svc_source_operator")
        "" -> t("all")
        else -> raw
    }

    companion object {
        fun current(context: Context): OpsCopy {
            val raw = context
                .getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                .getString("flutter.adminSysLang", null)
                ?.trim()
                ?.lowercase(Locale.US)
                ?: "ckb"
            val lang = when (raw) {
                "en" -> OpsLang.EN
                "ar" -> OpsLang.AR
                "bad", "badini", "bahdini" -> OpsLang.BAD
                else -> OpsLang.CKB
            }
            return OpsCopy(lang)
        }

        private val tables: Map<OpsLang, Map<String, String>> = mapOf(
            OpsLang.EN to mapOf(
                "all" to "All",
                "search" to "Search",
                "status" to "Status",
                "back" to "Back",
                "phone" to "Phone",
                "retry" to "Retry",
                "prev_page" to "Previous",
                "next_page" to "Next",
                "ops_inbox" to "OPS inbox",
                "ops_inbox_empty" to "Buyer and seller reports show up here.",
                "ops_inbox_empty_filtered" to "No reports match this filter.",
                "ops_inbox_show_all" to "Show every report",
                "services_search_hint" to "Phone, error key, or event kind",
                "svc_status_open" to "Open",
                "svc_status_triaged" to "In review",
                "svc_status_resolved" to "Resolved",
                "svc_status_closed" to "Closed",
                "svc_source_buyer" to "Buyer",
                "svc_source_supplier" to "Seller",
                "svc_source_system" to "System",
                "svc_source_operator" to "Operator",
                "svc_field_source" to "Source",
                "svc_field_error" to "Error key",
                "svc_field_platform" to "Platform",
                "svc_field_version" to "App version",
                "svc_field_device" to "Device",
                "svc_field_resolved" to "Resolved",
                "svc_field_report" to "Their report",
                "svc_field_steps" to "Steps",
                "svc_field_before" to "What happened before",
                "buyer_field_id" to "Buyer ID",
                "seller_id" to "Supplier ID",
                "people_staff" to "Staff",
                "inbox_not_loaded" to "The ticket list is not loaded.",
                "list_failed" to "The ticket list did not load.",
                "status_failed" to "The status did not change.",
            ),
            OpsLang.CKB to mapOf(
                "all" to "ھەموو",
                "search" to "گەڕان",
                "status" to "دۆخ",
                "back" to "گەڕانەوە",
                "phone" to "تەلەفۆن",
                "retry" to "ھەوڵبدەرەوە",
                "prev_page" to "پێشوو",
                "next_page" to "دواتر",
                "ops_inbox" to "سندوقی OPS",
                "ops_inbox_empty" to "ڕاپۆرتی کڕیار و فرۆشیار لێرە دەردەکەوێت.",
                "ops_inbox_empty_filtered" to "بەم فلتەرە ھیچ ڕاپۆرتێک نییە.",
                "ops_inbox_show_all" to "ھەموو ڕاپۆرتەکان ببینە",
                "services_search_hint" to "ژمارەی مۆبایل، کلیلی ھەڵە، یان جۆری ڕووداو",
                "svc_status_open" to "کراوە",
                "svc_status_triaged" to "لە پشکنیندایە",
                "svc_status_resolved" to "چارەسەر کراوە",
                "svc_status_closed" to "داخراوە",
                "svc_source_buyer" to "کڕیار",
                "svc_source_supplier" to "فرۆشیار",
                "svc_source_system" to "سیستەم",
                "svc_source_operator" to "کارمەند",
                "svc_field_source" to "سەرچاوە",
                "svc_field_error" to "کلیلی ھەڵە",
                "svc_field_platform" to "پلاتفۆرم",
                "svc_field_version" to "وەشانی ئەپ",
                "svc_field_device" to "ئامێر",
                "svc_field_resolved" to "کاتی چارەسەر",
                "svc_field_report" to "ڕاپۆرتی خۆی",
                "svc_field_steps" to "ھەنگاوەکان",
                "svc_field_before" to "پێش ئەوە",
                "buyer_field_id" to "ناسنامەی کڕیار",
                "seller_id" to "ناسنامەی فرۆشیار",
                "people_staff" to "ستاف",
                "inbox_not_loaded" to "لیستی ڕاپۆرتەکان بار نەکرا.",
                "list_failed" to "لیستی ڕاپۆرتەکان بار نەبوو.",
                "status_failed" to "دۆخەکە نەگۆڕا.",
            ),
            OpsLang.BAD to mapOf(
                "all" to "ھەمی",
                "search" to "گەڕیان",
                "status" to "دۆخ",
                "back" to "زڤڕین",
                "phone" to "تەلەفۆن",
                "retry" to "ھەول بدەڤە",
                "prev_page" to "بەرێ",
                "next_page" to "پاشێ",
                "ops_inbox" to "سندووقا OPS",
                "ops_inbox_empty" to "ڕاپۆرتێت کڕیار و فرۆشیاری ل ڤێرێ دەرکەڤن.",
                "ops_inbox_empty_filtered" to "چ ڕاپۆرت دگەل ڤی فلتەری ناگونجن.",
                "ops_inbox_show_all" to "ھەمی ڕاپۆرتان نیشان بدە",
                "services_search_hint" to "ژمارە، کلیلا ھەڵەیێ، یان جۆرێ ڕووداوی",
                "svc_status_open" to "ڤەکری",
                "svc_status_triaged" to "پشکنین",
                "svc_status_resolved" to "چارەسەرکری",
                "svc_status_closed" to "گرتی",
                "svc_source_buyer" to "کڕیار",
                "svc_source_supplier" to "فرۆشیار",
                "svc_source_system" to "سیستەم",
                "svc_source_operator" to "کارمەند",
                "svc_field_source" to "ژێدەر",
                "svc_field_error" to "کلیلێ خەلەتیێ",
                "svc_field_platform" to "پلاتفۆرم",
                "svc_field_version" to "وەشانێ ئەپی",
                "svc_field_device" to "ئامێر",
                "svc_field_resolved" to "دەمێ چارەسەری",
                "svc_field_report" to "ڕاپۆرتا خۆ",
                "svc_field_steps" to "ھەنگاڤ",
                "svc_field_before" to "بەری ڤێ چ بوو",
                "buyer_field_id" to "ناسناما کڕیار",
                "seller_id" to "ناسناما دابینکەر",
                "people_staff" to "ستاف",
                "inbox_not_loaded" to "لیستا ڕاپۆرتان بار نەبوو.",
                "list_failed" to "لیستا ڕاپۆرتان بار نەبوو.",
                "status_failed" to "دۆخ نەگوهۆری.",
            ),
            OpsLang.AR to mapOf(
                "all" to "الكل",
                "search" to "بحث",
                "status" to "الحالة",
                "back" to "رجوع",
                "phone" to "الهاتف",
                "retry" to "إعادة المحاولة",
                "prev_page" to "السابق",
                "next_page" to "التالي",
                "ops_inbox" to "صندوق OPS",
                "ops_inbox_empty" to "تقارير المشتري والبائع تظهر هنا.",
                "ops_inbox_empty_filtered" to "لا يوجد تقرير يطابق هذا التصفية.",
                "ops_inbox_show_all" to "عرض كل التقارير",
                "services_search_hint" to "هاتف أو مفتاح خطأ أو نوع الحدث",
                "svc_status_open" to "مفتوح",
                "svc_status_triaged" to "قيد المراجعة",
                "svc_status_resolved" to "تم الحل",
                "svc_status_closed" to "مغلق",
                "svc_source_buyer" to "المشتري",
                "svc_source_supplier" to "البائع",
                "svc_source_system" to "النظام",
                "svc_source_operator" to "الموظف",
                "svc_field_source" to "المصدر",
                "svc_field_error" to "مفتاح الخطأ",
                "svc_field_platform" to "المنصة",
                "svc_field_version" to "إصدار التطبيق",
                "svc_field_device" to "الجهاز",
                "svc_field_resolved" to "وقت الحل",
                "svc_field_report" to "تقريره",
                "svc_field_steps" to "الخطوات",
                "svc_field_before" to "ما حدث قبلها",
                "buyer_field_id" to "معرّف المشتري",
                "seller_id" to "معرّف المورّد",
                "people_staff" to "الموظفون",
                "inbox_not_loaded" to "قائمة التقارير لم تُحمّل.",
                "list_failed" to "تعذر تحميل قائمة التقارير.",
                "status_failed" to "لم تتغير الحالة.",
            ),
        )
    }
}

private data class OpsTicket(
    val id: String,
    val source: String,
    val category: String,
    val status: String,
    val title: String,
    val summary: String,
    val steps: String,
    val originalText: String,
    val originalLocale: String,
    val buyerId: String,
    val sellerId: String,
    val staffId: String,
    val phoneMask: String,
    val appVersion: String,
    val platform: String,
    val deviceInfo: String,
    val errorKey: String,
    val breadcrumbs: List<String>,
    val resolvedAt: String,
    val createdAt: String,
) {
    fun replacing(status: String, resolvedAt: String) = copy(status = status, resolvedAt = resolvedAt)
}

private data class OpsFact(val label: String, val value: String, val numeric: Boolean)

private enum class OpsPhase { Loading, Ready, NotLoaded, Failed }

private sealed interface OpsLoad {
    data class Ready(val tickets: List<OpsTicket>, val total: Int) : OpsLoad
    data object NotLoaded : OpsLoad
    data object Failed : OpsLoad
}

private sealed interface OpsPatch {
    data class Updated(val status: String, val resolvedAt: String) : OpsPatch
    data object NotLoaded : OpsPatch
    data object Failed : OpsPatch
}

internal object OpsSession {
    private var launchBearer: String? = null

    fun rememberLaunch(token: String) {
        val trimmed = token.trim()
        if (trimmed.isNotEmpty()) launchBearer = trimmed
    }

    fun store(context: Context, token: String) {
        val trimmed = token.trim()
        if (trimmed.isEmpty()) return
        rememberLaunch(trimmed)
        secure(context) { clazz, storage ->
            val key = clazz.getMethod("addPrefixToKey", String::class.java)
                .invoke(storage, "lani_admin_access") as String
            clazz.getMethod("write", String::class.java, String::class.java)
                .invoke(storage, key, trimmed)
        }
    }

    fun clear(context: Context) {
        launchBearer = null
        secure(context) { clazz, storage ->
            val key = clazz.getMethod("addPrefixToKey", String::class.java)
                .invoke(storage, "lani_admin_access") as String
            clazz.getMethod("delete", String::class.java).invoke(storage, key)
        }
        context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .edit()
            .remove("flutter.lani_admin_access")
            .apply()
    }

    private fun secure(context: Context, body: (Class<*>, Any) -> Unit) {
        try {
            val clazz = Class.forName("com.it_nomads.fluttersecurestorage.FlutterSecureStorage")
            val storage = clazz.getConstructor(Context::class.java, Map::class.java).newInstance(
                context.applicationContext,
                mapOf("encryptedSharedPreferences" to "true"),
            )
            body(clazz, storage)
        } catch (_: Throwable) {
            return
        }
    }

    fun bearer(context: Context): String? {
        val launch = launchBearer?.trim().orEmpty()
        if (launch.isNotEmpty()) return launch
        val secure = readSecure(context)
        if (!secure.isNullOrEmpty()) return secure
        val legacy = context
            .getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .getString("flutter.lani_admin_access", null)
            ?.trim()
            .orEmpty()
        return legacy.ifEmpty { null }
    }

    private fun readSecure(context: Context): String? {
        return try {
            val clazz = Class.forName("com.it_nomads.fluttersecurestorage.FlutterSecureStorage")
            val storage = clazz
                .getConstructor(Context::class.java, Map::class.java)
                .newInstance(
                    context.applicationContext,
                    mapOf("encryptedSharedPreferences" to "true"),
                )
            val key = clazz.getMethod("addPrefixToKey", String::class.java)
                .invoke(storage, "lani_admin_access") as String
            val value = clazz.getMethod("read", String::class.java).invoke(storage, key) as String?
            value?.trim()?.ifEmpty { null }
        } catch (_: Throwable) {
            null
        }
    }
}

private object OpsInboxApi {
    private const val root = "https://api.lanicenter.com/api/platform/ops-tickets"

    fun load(context: Context, page: Int, query: String, status: String, source: String, lang: String): OpsLoad {
        val pairs = mutableListOf("page" to page.toString(), "pageSize" to PageSize.toString())
        if (query.isNotEmpty()) pairs += "q" to query
        if (status.isNotEmpty()) pairs += "status" to status
        if (source.isNotEmpty()) pairs += "source" to source
        val url = root + "?" + pairs.joinToString("&") { (key, value) ->
            URLEncoder.encode(key, "UTF-8") + "=" + URLEncoder.encode(value, "UTF-8")
        }
        val response = request(context, url, "GET", null, lang) ?: return OpsLoad.Failed
        if (response.code == 401 || response.code == 403) return OpsLoad.NotLoaded
        if (response.code != 200) return OpsLoad.Failed
        return parseList(response.body) ?: OpsLoad.Failed
    }

    fun patch(context: Context, id: String, status: String, lang: String): OpsPatch {
        val url = root + "/" + URLEncoder.encode(id, "UTF-8").replace("+", "%20")
        val body = JSONObject().put("status", status).toString()
        val response = request(context, url, "PATCH", body, lang) ?: return OpsPatch.Failed
        if (response.code == 401 || response.code == 403) return OpsPatch.NotLoaded
        if (response.code !in 200..299) return OpsPatch.Failed
        val ticket = try {
            JSONObject(response.body).optJSONObject("ticket")
        } catch (_: Throwable) {
            null
        } ?: return OpsPatch.Failed
        val next = jsonString(ticket.opt("status"))
        if (next.isEmpty()) return OpsPatch.Failed
        return OpsPatch.Updated(next, jsonString(ticket.opt("resolvedAt")))
    }

    private data class HttpResult(val code: Int, val body: String)

    private fun request(context: Context, url: String, method: String, body: String?, lang: String): HttpResult? {
        return try {
            val connection = (URL(url).openConnection() as HttpURLConnection)
            try {
                try {
                    connection.requestMethod = method
                } catch (_: ProtocolException) {
                    val field = HttpURLConnection::class.java.getDeclaredField("method")
                    field.isAccessible = true
                    field.set(connection, method)
                }
                connection.connectTimeout = 45_000
                connection.readTimeout = 60_000
                connection.setRequestProperty("Accept", "application/json")
                connection.setRequestProperty("Accept-Language", lang)
                val bearer = OpsSession.bearer(context)
                if (!bearer.isNullOrEmpty()) {
                    connection.setRequestProperty("Authorization", "Bearer $bearer")
                }
                if (body != null) {
                    connection.doOutput = true
                    connection.setRequestProperty("Content-Type", "application/json")
                    connection.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }
                }
                val code = connection.responseCode
                val stream = if (code in 200..299) connection.inputStream else connection.errorStream
                val text = stream?.bufferedReader()?.use { it.readText() }.orEmpty()
                HttpResult(code, text)
            } finally {
                connection.disconnect()
            }
        } catch (_: Throwable) {
            null
        }
    }
}

private fun parseList(body: String): OpsLoad.Ready? {
    val objectJson = try {
        JSONObject(body)
    } catch (_: Throwable) {
        return null
    }
    val raw = objectJson.optJSONArray("items") ?: return null
    val tickets = buildList {
        for (index in 0 until raw.length()) {
            val row = raw.optJSONObject(index) ?: continue
            ticketFrom(row)?.let { add(it) }
        }
    }
    val total = if (objectJson.has("total")) objectJson.optInt("total", tickets.size) else tickets.size
    return OpsLoad.Ready(tickets, total)
}

private fun ticketFrom(map: JSONObject): OpsTicket? {
    val id = jsonString(map.opt("id"))
    if (id.isEmpty()) return null
    return OpsTicket(
        id = id,
        source = jsonString(map.opt("source")),
        category = jsonString(map.opt("category")),
        status = jsonString(map.opt("status")),
        title = jsonString(map.opt("title")),
        summary = jsonString(map.opt("summary")),
        steps = jsonString(map.opt("steps")),
        originalText = jsonString(map.opt("originalText")),
        originalLocale = jsonString(map.opt("originalLocale")),
        buyerId = jsonString(map.opt("buyerId")),
        sellerId = jsonString(map.opt("sellerId")),
        staffId = jsonString(map.opt("staffId")),
        phoneMask = jsonString(map.opt("phoneMask")),
        appVersion = jsonString(map.opt("appVersion")),
        platform = jsonString(map.opt("platform")),
        deviceInfo = jsonString(map.opt("deviceInfo")),
        errorKey = jsonString(map.opt("errorKey")),
        breadcrumbs = crumbLines(map.opt("breadcrumbs")),
        resolvedAt = jsonString(map.opt("resolvedAt")),
        createdAt = jsonString(map.opt("createdAt")),
    )
}

private fun jsonString(value: Any?): String {
    if (value == null || value == JSONObject.NULL) return ""
    return when (value) {
        is String -> value.trim()
        is Number -> value.toString()
        else -> ""
    }
}

private fun crumbLines(raw: Any?): List<String> {
    if (raw == null || raw == JSONObject.NULL) return emptyList()
    if (raw is JSONArray) {
        val lines = ArrayList<String>()
        for (index in 0 until raw.length()) {
            val text = crumbText(raw.opt(index))
            if (text.isNotEmpty()) lines.add(text)
            if (lines.size == 8) break
        }
        return lines
    }
    val text = crumbText(raw)
    return if (text.isEmpty()) emptyList() else listOf(text)
}

private fun crumbText(item: Any?): String {
    if (item == null || item == JSONObject.NULL) return ""
    if (item is JSONObject) {
        for (key in listOf("message", "msg", "text", "raw", "route", "screen", "path")) {
            val text = jsonString(item.opt(key))
            if (text.isNotEmpty()) return text
        }
        return ""
    }
    return jsonString(item)
}

private fun displayTime(raw: String): String {
    val trimmed = raw.trim()
    if (trimmed.isEmpty()) return ""
    val instant = try {
        Instant.parse(trimmed)
    } catch (_: DateTimeParseException) {
        null
    } ?: return trimmed
    return DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT)
        .withZone(ZoneId.systemDefault())
        .format(instant)
}

private fun ticketFacts(ticket: OpsTicket, copy: OpsCopy): List<OpsFact> {
    val facts = ArrayList<OpsFact>()
    fun add(label: String, value: String, numeric: Boolean = false) {
        val trimmed = value.trim()
        if (trimmed.isEmpty() || trimmed == "null") return
        facts.add(OpsFact(label, trimmed, numeric))
    }
    add(copy.t("svc_field_error"), ticket.errorKey)
    add(copy.t("phone"), ticket.phoneMask, true)
    add(copy.t("svc_field_platform"), ticket.platform)
    add(copy.t("svc_field_version"), ticket.appVersion, true)
    add(copy.t("svc_field_device"), ticket.deviceInfo)
    add(copy.t("buyer_field_id"), ticket.buyerId, true)
    add(copy.t("seller_id"), ticket.sellerId, true)
    add(copy.t("people_staff"), ticket.staffId, true)
    if (ticket.resolvedAt.isNotEmpty()) {
        add(copy.t("svc_field_resolved"), displayTime(ticket.resolvedAt), true)
    }
    return facts
}

private class OpsInboxModel(private val app: Context) {
    val copy: OpsCopy = OpsCopy.current(app)
    var query by mutableStateOf("")
    var appliedQuery by mutableStateOf("")
    var status by mutableStateOf("OPEN")
    var source by mutableStateOf("")
    var page by mutableIntStateOf(1)
    var total by mutableIntStateOf(0)
    var tickets by mutableStateOf<List<OpsTicket>>(emptyList())
    var phase by mutableStateOf(OpsPhase.Loading)
    var selected by mutableStateOf<OpsTicket?>(null)
    var busy by mutableStateOf(false)
    var actionNote by mutableStateOf("")

    private var generation = 0
    private var patchToken = 0
    private val main = Handler(Looper.getMainLooper())

    val filtered: Boolean
        get() = status.isNotEmpty() || source.isNotEmpty() || appliedQuery.isNotEmpty()

    init {
        reload()
    }

    fun applySearch() {
        appliedQuery = query.trim()
        page = 1
        reload()
    }

    fun chooseStatus(value: String) {
        if (status == value) return
        status = value
        page = 1
        reload()
    }

    fun chooseSource(value: String) {
        if (source == value) return
        source = value
        page = 1
        reload()
    }

    fun showAll() {
        status = ""
        source = ""
        appliedQuery = ""
        query = ""
        page = 1
        reload()
    }

    fun previousPage() {
        if (page <= 1) return
        page -= 1
        reload()
    }

    fun nextPage() {
        if (page * PageSize >= total) return
        page += 1
        reload()
    }

    fun close() {
        selected = null
        actionNote = ""
    }

    fun setTicketStatus(id: String, next: String) {
        if (busy) return
        val current = if (selected?.id == id) selected else tickets.firstOrNull { it.id == id }
        if (current == null || current.status == next) return
        busy = true
        actionNote = ""
        patchToken += 1
        val token = patchToken
        val seen = generation
        val lang = copy.lang.name.lowercase(Locale.US)
        Thread {
            val result = OpsInboxApi.patch(app, id, next, langCode(lang))
            main.post {
                if (token != patchToken || seen != generation) {
                    busy = false
                    return@post
                }
                busy = false
                when (result) {
                    is OpsPatch.Updated -> applyLocal(id, result.status, result.resolvedAt)
                    OpsPatch.NotLoaded -> {
                        tickets = emptyList()
                        total = 0
                        selected = null
                        phase = OpsPhase.NotLoaded
                    }
                    OpsPatch.Failed -> actionNote = copy.t("status_failed")
                }
            }
        }.start()
    }

    fun reload() {
        generation += 1
        val token = generation
        phase = OpsPhase.Loading
        tickets = emptyList()
        total = 0
        actionNote = ""
        val requestPage = page
        val requestQuery = appliedQuery
        val requestStatus = status
        val requestSource = source
        val lang = langCode(copy.lang.name.lowercase(Locale.US))
        Thread {
            val result = OpsInboxApi.load(app, requestPage, requestQuery, requestStatus, requestSource, lang)
            main.post {
                if (token != generation) return@post
                when (result) {
                    is OpsLoad.Ready -> {
                        tickets = result.tickets
                        total = result.total
                        phase = OpsPhase.Ready
                        val open = selected
                        if (open != null) {
                            selected = result.tickets.firstOrNull { it.id == open.id } ?: open
                        }
                    }
                    OpsLoad.NotLoaded -> {
                        tickets = emptyList()
                        total = 0
                        selected = null
                        phase = OpsPhase.NotLoaded
                    }
                    OpsLoad.Failed -> {
                        tickets = emptyList()
                        total = 0
                        phase = OpsPhase.Failed
                    }
                }
            }
        }.start()
    }

    private fun applyLocal(id: String, status: String, resolvedAt: String) {
        tickets = tickets.map { if (it.id == id) it.replacing(status, resolvedAt) else it }
        if (selected?.id == id) {
            selected = selected?.replacing(status, resolvedAt)
        }
    }

    private fun langCode(name: String): String = when (name) {
        "en" -> "en"
        "ar" -> "ar"
        "bad" -> "bad"
        else -> "ckb"
    }
}

@Composable
internal fun OpsInboxPage() {
    val context = LocalContext.current.applicationContext
    val model = remember { OpsInboxModel(context) }
    OpsInboxScreen(model)
}

@Composable
fun OpsInboxApp() {
    OpsRoot()
}

@Composable
private fun OpsInboxScreen(model: OpsInboxModel) {
    val copy = model.copy
    val view = LocalView.current
    val springOffset = spring<IntOffset>(
        dampingRatio = 0.78f,
        stiffness = Spring.StiffnessMediumLow,
    )
    Box(Modifier.fillMaxSize().background(CanvasColor)) {
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(20.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            item {
                Text(
                    copy.t("ops_inbox"),
                    color = Ink,
                    fontSize = 28.sp,
                    fontWeight = FontWeight.Bold,
                )
            }
            item {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    OpsGlassSearch(
                        text = model.query,
                        hint = copy.t("services_search_hint"),
                        onChange = { model.query = it },
                        onSubmit = {
                            view.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
                            model.applySearch()
                        },
                        modifier = Modifier.weight(1f),
                    )
                    Button(
                        onClick = {
                            view.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
                            model.applySearch()
                        },
                        colors = ButtonDefaults.buttonColors(containerColor = Rose, contentColor = Color.White),
                        shape = RoundedCornerShape(999.dp),
                    ) {
                        Text(copy.t("search"), fontWeight = FontWeight.SemiBold)
                    }
                }
            }
            item {
                FilterBlock(
                    title = copy.t("status"),
                    values = listOf("", "OPEN", "TRIAGED", "RESOLVED", "CLOSED"),
                    selected = model.status,
                    label = copy::statusLabel,
                    onChoose = model::chooseStatus,
                )
            }
            item {
                FilterBlock(
                    title = copy.t("svc_field_source"),
                    values = listOf("", "BUYER", "SUPPLIER", "SYSTEM", "OPERATOR"),
                    selected = model.source,
                    label = copy::sourceLabel,
                    onChoose = model::chooseSource,
                )
            }
            when (model.phase) {
                OpsPhase.Loading -> item {
                    Box(Modifier.fillMaxWidth().padding(top = 28.dp), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(color = Rose)
                    }
                }
                OpsPhase.NotLoaded -> item {
                    Text(copy.t("inbox_not_loaded"), color = Ink, fontSize = 16.sp)
                }
                OpsPhase.Failed -> item {
                    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        Text(copy.t("list_failed"), color = Ink, fontSize = 16.sp)
                        OpsActionButton(copy.t("retry"), filled = true, enabled = true, onClick = model::reload)
                    }
                }
                OpsPhase.Ready -> {
                    if (model.tickets.isEmpty()) {
                        item {
                            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                                Text(
                                    copy.t(if (model.filtered) "ops_inbox_empty_filtered" else "ops_inbox_empty"),
                                    color = Ink,
                                    fontSize = 16.sp,
                                )
                                if (model.filtered) {
                                    OpsActionButton(
                                        copy.t("ops_inbox_show_all"),
                                        filled = false,
                                        enabled = true,
                                        onClick = model::showAll,
                                    )
                                }
                            }
                        }
                    } else {
                        items(model.tickets, key = { it.id }) { ticket ->
                            TicketCard(model, ticket)
                        }
                        item { Pager(model) }
                    }
                }
            }
        }
        val ticket = model.selected
        if (ticket != null) {
            Box(
                Modifier
                    .fillMaxSize()
                    .background(Color.Black.copy(alpha = 0.12f))
                    .clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                        onClick = model::close,
                    ),
            )
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.CenterEnd) {
                AnimatedVisibility(
                    visible = true,
                    enter = slideInHorizontally(springOffset) { width -> if (copy.rtl) -width else width } + fadeIn(),
                    exit = slideOutHorizontally(springOffset) { width -> if (copy.rtl) -width else width } + fadeOut(),
                ) {
                    Inspector(model, ticket)
                }
            }
        }
    }
}

@Composable
private fun FilterBlock(
    title: String,
    values: List<String>,
    selected: String,
    label: (String) -> String,
    onChoose: (String) -> Unit,
) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(title, color = Muted, fontSize = 12.sp, fontWeight = FontWeight.Bold)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            values.forEach { value ->
                OpsChip(label(value), value == selected) { onChoose(value) }
            }
        }
    }
}

@Composable
private fun OpsChip(label: String, selected: Boolean, onClick: () -> Unit) {
    val fill by animateColorAsState(
        if (selected) Rose else Color.White,
        spring(dampingRatio = 0.78f, stiffness = Spring.StiffnessMedium),
        label = "chip",
    )
    Surface(
        onClick = onClick,
        enabled = !selected,
        color = fill,
        contentColor = if (selected) Color.White else Ink,
        shape = RoundedCornerShape(999.dp),
        shadowElevation = if (selected) 0.dp else 1.dp,
        modifier = Modifier.semantics { this.selected = selected },
    ) {
        Text(
            label,
            modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp),
            fontSize = 13.sp,
            fontWeight = FontWeight.SemiBold,
        )
    }
}

@Composable
private fun OpsActionButton(label: String, filled: Boolean, enabled: Boolean, onClick: () -> Unit) {
    val background = if (filled) Rose else Color.White
    val foreground = if (filled) Color.White else Ink
    Button(
        onClick = onClick,
        enabled = enabled,
        shape = RoundedCornerShape(999.dp),
        colors = ButtonDefaults.buttonColors(
            containerColor = background,
            contentColor = foreground,
            disabledContainerColor = background,
            disabledContentColor = foreground.copy(alpha = 0.45f),
        ),
        elevation = ButtonDefaults.buttonElevation(defaultElevation = 1.dp, disabledElevation = 0.dp),
    ) {
        Text(label, fontWeight = FontWeight.SemiBold)
    }
}

@Composable
private fun TicketCard(model: OpsInboxModel, ticket: OpsTicket) {
    val copy = model.copy
    Surface(
        shape = RoundedCornerShape(16.dp),
        color = if (model.selected?.id == ticket.id) Color(0xFFFFF1F3) else Color.White,
        shadowElevation = 2.dp,
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Column(
                Modifier
                    .fillMaxWidth()
                    .clickable { model.selected = ticket },
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Row(verticalAlignment = Alignment.Top) {
                    Text(
                        ticket.title,
                        modifier = Modifier.weight(1f),
                        color = Ink,
                        fontSize = 15.sp,
                        fontWeight = FontWeight.ExtraBold,
                    )
                    Text(
                        copy.statusLabel(ticket.status),
                        color = Rose,
                        fontSize = 14.sp,
                        fontWeight = FontWeight.Bold,
                    )
                }
                MetaLine(copy, ticket)
                if (ticket.summary.isNotEmpty()) {
                    Text(ticket.summary, color = Ink, fontSize = 15.sp)
                }
                if (ticket.steps.isNotEmpty()) {
                    Text(ticket.steps, color = Muted, fontSize = 13.sp)
                }
            }
            StatusActions(model, ticket.id, ticket.status)
        }
    }
}

@Composable
private fun MetaLine(copy: OpsCopy, ticket: OpsTicket) {
    Text(
        "${copy.sourceLabel(ticket.source)} · ${ticket.category} · ${displayTime(ticket.createdAt)}",
        color = Muted,
        fontSize = 12.sp,
        fontWeight = FontWeight.SemiBold,
        style = Tabular,
    )
}

@Composable
private fun StatusActions(model: OpsInboxModel, id: String, current: String) {
    val copy = model.copy
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            OpsActionButton(copy.statusLabel("TRIAGED"), filled = false, enabled = !model.busy && current != "TRIAGED") {
                model.setTicketStatus(id, "TRIAGED")
            }
            OpsActionButton(copy.statusLabel("RESOLVED"), filled = true, enabled = !model.busy && current != "RESOLVED") {
                model.setTicketStatus(id, "RESOLVED")
            }
            OpsActionButton(copy.statusLabel("CLOSED"), filled = false, enabled = !model.busy && current != "CLOSED") {
                model.setTicketStatus(id, "CLOSED")
            }
        }
        if (model.selected?.id == id && model.actionNote.isNotEmpty()) {
            Text(model.actionNote, color = Rose, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
        }
    }
}

@Composable
private fun Pager(model: OpsInboxModel) {
    val copy = model.copy
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(
            model.total.toString(),
            color = Ink,
            fontSize = 15.sp,
            fontWeight = FontWeight.SemiBold,
            style = Tabular,
        )
        Spacer(Modifier.weight(1f))
        OpsActionButton(copy.t("prev_page"), filled = false, enabled = model.page > 1, onClick = model::previousPage)
        Spacer(Modifier.width(8.dp))
        OpsActionButton(
            copy.t("next_page"),
            filled = false,
            enabled = model.page * PageSize < model.total,
            onClick = model::nextPage,
        )
    }
}

@Composable
private fun Inspector(model: OpsInboxModel, ticket: OpsTicket) {
    val copy = model.copy
    val facts = ticketFacts(ticket, copy)
    val original = ticket.originalText.trim()
    val summary = ticket.summary.trim()
    val showReport = original.isNotEmpty() && original != summary
    val reportTitle = if (ticket.originalLocale.isEmpty()) {
        copy.t("svc_field_report")
    } else {
        copy.t("svc_field_report") + " · " + ticket.originalLocale
    }
    val width = min(440, LocalConfiguration.current.screenWidthDp - 24).coerceAtLeast(280)
    Column(
        Modifier
            .width(width.dp)
            .fillMaxHeight()
            .background(Color.White)
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                onClick = {},
            ),
    ) {
        Row(
            Modifier.padding(start = 20.dp, end = 8.dp, top = 12.dp),
            verticalAlignment = Alignment.Top,
        ) {
            Text(
                ticket.title,
                modifier = Modifier.weight(1f),
                color = Ink,
                fontSize = 18.sp,
                fontWeight = FontWeight.ExtraBold,
            )
            Box(
                Modifier
                    .size(42.dp)
                    .clickable(onClick = model::close)
                    .semantics { contentDescription = copy.t("back") },
                contentAlignment = Alignment.Center,
            ) {
                Canvas(Modifier.size(18.dp)) {
                    val stroke = Stroke(width = 1.8.dp.toPx(), cap = StrokeCap.Round)
                    drawLine(Rose, androidx.compose.ui.geometry.Offset(2f, 2f), androidx.compose.ui.geometry.Offset(size.width - 2f, size.height - 2f), strokeWidth = stroke.width, cap = StrokeCap.Round)
                    drawLine(Rose, androidx.compose.ui.geometry.Offset(size.width - 2f, 2f), androidx.compose.ui.geometry.Offset(2f, size.height - 2f), strokeWidth = stroke.width, cap = StrokeCap.Round)
                }
            }
        }
        Column(
            Modifier
                .weight(1f)
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp)
                .padding(bottom = 16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Text(copy.statusLabel(ticket.status), color = Rose, fontWeight = FontWeight.Bold)
            MetaLine(copy, ticket)
            if (summary.isNotEmpty()) {
                Text(summary, color = Ink, fontSize = 15.sp)
            }
            if (showReport) {
                FactBlock(reportTitle, original, muted = false)
            }
            if (ticket.steps.isNotEmpty()) {
                FactBlock(copy.t("svc_field_steps"), ticket.steps, muted = true)
            }
            facts.forEach { fact ->
                Column {
                    Text(fact.label, color = Muted, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                    Text(
                        fact.value,
                        color = Ink,
                        fontSize = 15.sp,
                        fontWeight = FontWeight.SemiBold,
                        style = if (fact.numeric) Tabular else TextStyle.Default,
                    )
                }
            }
            if (ticket.breadcrumbs.isNotEmpty()) {
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(copy.t("svc_field_before"), color = Muted, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                    ticket.breadcrumbs.forEach { line ->
                        Text(line, color = Muted, fontSize = 13.sp)
                    }
                }
            }
        }
        Column(Modifier.padding(start = 20.dp, end = 20.dp, bottom = 16.dp)) {
            StatusActions(model, ticket.id, ticket.status)
        }
    }
}

@Composable
private fun FactBlock(title: String, body: String, muted: Boolean) {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(title, color = Muted, fontSize = 12.sp, fontWeight = FontWeight.Bold)
        Text(body, color = if (muted) Muted else Ink, fontSize = if (muted) 14.sp else 15.sp)
    }
}

@Composable
private fun OpsGlassSearch(
    text: String,
    hint: String,
    onChange: (String) -> Unit,
    onSubmit: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier
            .height(48.dp)
            .clip(RoundedCornerShape(24.dp))
            .background(Color.White),
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            Canvas(
                Modifier
                    .fillMaxSize()
                    .graphicsLayer {
                        renderEffect = RenderEffect
                            .createBlurEffect(18f, 18f, Shader.TileMode.CLAMP)
                            .asComposeRenderEffect()
                    },
            ) {
                drawRect(Color(0xFFFFF7F8))
                drawCircle(Color(0x44E11D48), radius = size.height, center = androidx.compose.ui.geometry.Offset(size.width * 0.14f, size.height * 0.2f))
                drawCircle(Color(0x66FFFFFF), radius = size.height, center = androidx.compose.ui.geometry.Offset(size.width * 0.84f, size.height * 0.85f))
            }
        } else {
            Box(Modifier.fillMaxSize().background(Color(0xFFFFF7F8)))
        }
        Row(
            Modifier.fillMaxSize().padding(horizontal = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Canvas(Modifier.size(18.dp)) {
                val stroke = Stroke(width = 1.6.dp.toPx(), cap = StrokeCap.Round)
                drawCircle(
                    color = Rose,
                    radius = size.minDimension * 0.32f,
                    center = androidx.compose.ui.geometry.Offset(size.width * 0.42f, size.height * 0.42f),
                    style = stroke,
                )
                drawLine(
                    Rose,
                    androidx.compose.ui.geometry.Offset(size.width * 0.62f, size.height * 0.62f),
                    androidx.compose.ui.geometry.Offset(size.width * 0.86f, size.height * 0.86f),
                    strokeWidth = stroke.width,
                    cap = StrokeCap.Round,
                )
            }
            BasicTextField(
                value = text,
                onValueChange = onChange,
                singleLine = true,
                textStyle = TextStyle(
                    color = Ink,
                    fontSize = 16.sp,
                    fontWeight = FontWeight.Medium,
                    textAlign = TextAlign.Start,
                ),
                cursorBrush = SolidColor(Rose),
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                keyboardActions = KeyboardActions(onSearch = { onSubmit() }),
                modifier = Modifier
                    .weight(1f)
                    .padding(start = 8.dp),
                decorationBox = { inner ->
                    Box(contentAlignment = Alignment.CenterStart) {
                        if (text.isEmpty()) {
                            Text(hint, color = Muted, fontSize = 16.sp, maxLines = 1)
                        }
                        inner()
                    }
                },
            )
        }
    }
}
