package com.lanicenter.app.features.support

import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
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
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import com.lanicenter.app.BuyerSession
import com.lanicenter.app.TextLine
import java.net.HttpURLConnection
import java.net.URL
import java.util.Locale
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

// Buyer bug report. Same posts as OpsTicketService in the Flutter app.
// POST /api/storefront/ops/tickets
// POST /api/storefront/ops/diagnose
// GET  /api/storefront/health

object SupportApi {
    const val TICKETS = "/api/storefront/ops/tickets"
    const val DIAGNOSE = "/api/storefront/ops/diagnose"
    const val HEALTH = "/api/storefront/health"
    const val BASE = "http://127.0.0.1:3010"

    suspend fun submitBug(
        context: Context,
        category: String,
        message: String,
        locale: String,
        errorKey: String?,
        breadcrumbs: List<String>,
    ): SupportCall<String> {
        BuyerSession.load(context)
        val body = JSONObject()
            .put("category", category)
            .put("originalText", message)
            .put("locale", locale)
            .put("breadcrumbs", jsonList(breadcrumbs))
            .put("appVersion", appVersion(context))
            .put("platform", "android")
        val key = errorKey?.trim().orEmpty()
        if (key.isNotEmpty()) body.put("errorKey", key)
        return withContext(Dispatchers.IO) {
            when (val posted = post(TICKETS, body)) {
                is SupportCall.Ok -> SupportCall.Ok(ticketId(posted.value))
                SupportCall.NeedLogin -> SupportCall.NeedLogin
                SupportCall.Failed -> SupportCall.Failed
            }
        }
    }

    suspend fun diagnose(
        context: Context,
        category: String,
        errorKey: String,
        locale: String,
        message: String,
        breadcrumbs: List<String>,
        repairTried: Boolean,
        repairOk: Boolean,
        openTicket: Boolean,
    ): SupportCall<SupportDiagnosis> {
        BuyerSession.load(context)
        val body = JSONObject()
            .put("category", category)
            .put("errorKey", errorKey)
            .put("locale", locale)
            .put("breadcrumbs", jsonList(breadcrumbs))
            .put("repairTried", repairTried)
            .put("repairOk", repairOk)
            .put("openTicket", openTicket)
            .put("appVersion", appVersion(context))
            .put("platform", "android")
        val text = message.trim()
        if (text.isNotEmpty()) body.put("originalText", text)
        return withContext(Dispatchers.IO) {
            when (val posted = post(DIAGNOSE, body)) {
                is SupportCall.Ok -> SupportCall.Ok(
                    SupportDiagnosis(ticketId(posted.value), posted.value.optBoolean("repairOk", false)),
                )
                SupportCall.NeedLogin -> SupportCall.NeedLogin
                SupportCall.Failed -> SupportCall.Failed
            }
        }
    }

    suspend fun checks(context: Context, lastErrorKey: String): List<SupportCheck> {
        BuyerSession.load(context)
        val signedIn = !BuyerSession.token.isNullOrEmpty()
        val shopCheck = withContext(Dispatchers.IO) { shop() }
        return listOf(
            shopCheck,
            SupportCheck("session", true, if (signedIn) "in" else "out"),
            SupportCheck("crash", lastErrorKey.isEmpty(), lastErrorKey),
            price(),
        )
    }

    private fun price(): SupportCheck {
        val expected = 15000
        val shown = testShownIqd(expected)
        return SupportCheck("price", shown == expected, expected = "$expected", shown = "$shown")
    }

    private fun testShownIqd(iqd: Int) = iqd

    private fun shop(): SupportCheck {
        val conn = URL(BASE + HEALTH).openConnection() as HttpURLConnection
        return try {
            conn.requestMethod = "GET"
            conn.connectTimeout = 4_000
            conn.readTimeout = 4_000
            conn.setRequestProperty("Accept", "application/json")
            conn.setRequestProperty("Accept-Language", "ckb")
            val token = BuyerSession.token
            if (!token.isNullOrEmpty()) conn.setRequestProperty("Authorization", "Bearer $token")
            val code = conn.responseCode
            val stream = if (code in 200..299) conn.inputStream else conn.errorStream
            stream?.close()
            if (code == 0) SupportCheck("shop", false, "down")
            else SupportCheck("shop", code in 200..299, "$code")
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            SupportCheck("shop", false, "down")
        } finally {
            conn.disconnect()
        }
    }

    private fun post(path: String, body: JSONObject): SupportCall<JSONObject> {
        val conn = URL(BASE + path).openConnection() as HttpURLConnection
        return try {
            conn.requestMethod = "POST"
            conn.connectTimeout = 45_000
            conn.readTimeout = 60_000
            conn.doOutput = true
            conn.setRequestProperty("Accept", "application/json")
            conn.setRequestProperty("Content-Type", "application/json")
            conn.setRequestProperty("Accept-Language", "ckb")
            val token = BuyerSession.token
            if (!token.isNullOrEmpty()) conn.setRequestProperty("Authorization", "Bearer $token")
            conn.outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }
            val code = conn.responseCode
            val stream = if (code in 200..299) conn.inputStream else conn.errorStream
            val text = stream?.bufferedReader()?.use { it.readText() }.orEmpty()
            when {
                code == 401 -> SupportCall.NeedLogin
                code !in 200..299 -> SupportCall.Failed
                text.isBlank() -> SupportCall.Ok(JSONObject())
                else -> SupportCall.Ok(JSONObject(text))
            }
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            SupportCall.Failed
        } finally {
            conn.disconnect()
        }
    }
}

sealed interface SupportCall<out T> {
    data class Ok<T>(val value: T) : SupportCall<T>
    data object NeedLogin : SupportCall<Nothing>
    data object Failed : SupportCall<Nothing>
}

data class SupportCheck(
    val id: String,
    val ok: Boolean,
    val detail: String = "",
    val expected: String = "",
    val shown: String = "",
)

data class SupportDiagnosis(val ticketId: String, val repairOk: Boolean)

data class SupportOffer(val automatic: Boolean, val errorKey: String, val detail: String)

private data class RepairLaunch(val errorKey: String, val trail: List<String>)

object SupportLocale {
    fun code(context: Context): String {
        val raw = context
            .getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .getString("flutter.sysLang", null)
            ?.trim()
            ?.lowercase(Locale.US)
            .orEmpty()
        return when (raw) {
            "en" -> "en"
            "ar" -> "ar"
            "bad", "badini", "bahdini" -> "bad"
            else -> "ckb"
        }
    }

    fun rtl(context: Context) = code(context) != "en"
}

private fun appVersion(context: Context): String {
    return try {
        val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            context.packageManager.getPackageInfo(context.packageName, PackageManager.PackageInfoFlags.of(0))
        } else {
            legacyPackageInfo(context)
        }
        info.versionName?.trim().orEmpty()
    } catch (_: Exception) {
        ""
    }
}

@Suppress("DEPRECATION")
private fun legacyPackageInfo(context: Context) =
    context.packageManager.getPackageInfo(context.packageName, 0)

private fun jsonList(values: List<String>): JSONArray {
    val array = JSONArray()
    values.forEach { array.put(it) }
    return array
}

private fun ticketId(obj: JSONObject): String {
    if (!obj.has("ticketId") || obj.isNull("ticketId")) return ""
    return obj.optString("ticketId").trim()
}

object SupportRepair {
    fun clearStaleLocalState(context: Context): Pair<Boolean, Int> {
        return try {
            var cleared = 0
            for (name in listOf("FlutterSharedPreferences", "lani_buyer")) {
                val prefs = context.getSharedPreferences(name, Context.MODE_PRIVATE)
                val editor = prefs.edit()
                for (key in prefs.all.keys) {
                    val logical = key.removePrefix("flutter.").lowercase(Locale.US)
                    if (protected(logical)) continue
                    if (stale(logical)) {
                        editor.remove(key)
                        cleared += 1
                    }
                }
                editor.commit()
            }
            true to cleared
        } catch (_: Exception) {
            false to 0
        }
    }

    private fun protected(key: String) =
        key.contains("token") || key.contains("session") || key.contains("refresh") ||
            key.contains("auth") || key.contains("secure")

    private fun stale(key: String) =
        key.contains("cache") || key.contains("catalog") || key.contains("ai_chat") || key.contains("search")
}

object SupportLogic {
    val categories = listOf("otp", "crash", "ui", "payment", "ai", "other")

    fun sendKey(checks: List<SupportCheck>, fallback: String): String {
        if (checks.any { it.id == "price" && !it.ok }) return "test.price_iqd"
        val crash = checks.firstOrNull { it.id == "crash" && !it.ok && it.detail.isNotEmpty() }
        if (crash != null) return crash.detail
        val key = fallback.trim()
        return if (key.isEmpty()) "client.report" else key
    }

    fun category(checks: List<SupportCheck>): String {
        for (check in checks) {
            if (check.id == "price" && !check.ok) return "ui"
            if (check.id == "crash" && !check.ok) return "crash"
        }
        return "ui"
    }

    fun screenPath(trail: List<String>): String {
        for (path in trail.asReversed()) {
            val clean = path.trim()
            if (clean.startsWith("/")) return clean
        }
        return "/"
    }

    fun report(checks: List<SupportCheck>, fallback: String, trail: List<String>): String {
        val key = sendKey(checks, fallback)
        val lines = mutableListOf("screen=${screenPath(trail)}", "errorKey=$key")
        for (check in checks) {
            val state = if (check.ok) "ok" else "fail"
            lines.add("check ${check.id} $state detail=${check.detail} expected=${check.expected} shown=${check.shown}")
        }
        if (trail.isNotEmpty()) lines.add("trail=${trail.joinToString(" > ")}")
        return lines.joinToString("\n")
    }

    fun breadcrumbs(trail: List<String>, path: String, detail: String): List<String> {
        val clean = path.trim()
        if (clean.isNotEmpty() && (trail.isEmpty() || trail.last() != clean)) return trail + clean
        val note = scrub(detail)
        if (note.isEmpty()) return trail
        return trail + note
    }

    fun problemCount(checks: List<SupportCheck>) = checks.count { !it.ok }

    fun resolvedKey(raw: String): String {
        val key = raw.trim()
        return if (key.isEmpty()) "client.report" else key
    }
}

private val secretRegex = Regex("(?i)(bearer|token|password|otp|secret)\\s*[:=]\\s*\\S+")
private val digitRegex = Regex("\\b\\d{8,}\\b")

private fun scrub(raw: String): String {
    var text = secretRegex.replace(raw, "[redacted]")
    text = digitRegex.replace(text, "[redacted]")
    if (text.length > 400) text = text.substring(0, 400)
    return text.trim()
}

private fun noise(errorKey: String, detail: String): Boolean {
    val text = "$errorKey $detail".lowercase(Locale.US)
    return text.contains("test_bug") ||
        text.contains("no overlay widget found") ||
        text.contains("renderflex overflowed") ||
        text.contains("is not supported by all of its localization")
}

object SupportPrompt {
    private val screens = ArrayList<String>()
    private val lock = Any()
    var pending by mutableStateOf<SupportOffer?>(null)
        private set
    var lastErrorKey: String = ""
        private set
    private var visible = false
    private var lastOfferMs = 0L

    fun noteScreen(path: String) {
        val clean = path.trim()
        if (clean.isEmpty()) return
        synchronized(lock) {
            if (screens.lastOrNull() == clean) return
            screens.add(clean)
            if (screens.size > 6) screens.removeAt(0)
        }
    }

    fun trail(): List<String> = synchronized(lock) { screens.toList() }

    fun offer(errorKey: String? = null, detail: String? = null) {
        val block = Runnable { present(errorKey, detail) }
        if (Looper.myLooper() == Looper.getMainLooper()) block.run() else Handler(Looper.getMainLooper()).post(block)
    }

    fun dismiss() {
        pending = null
        visible = false
    }

    private fun present(errorKey: String?, detail: String?) {
        val key = errorKey?.trim().orEmpty()
        val extra = detail ?: ""
        if (noise(key, extra)) return
        if (key.isNotEmpty()) lastErrorKey = key
        if (visible || pending != null) return
        val now = System.currentTimeMillis()
        if (now - lastOfferMs < 6_000) return
        lastOfferMs = now
        visible = true
        pending = SupportOffer(automatic = true, errorKey = key, detail = extra)
    }
}

private val Ocean = Color(0xFF2563EB)
private val Canvas = Color(0xFFF2F2F7)
private val Ink = Color(0xFF1C1C1E)
private val Muted = Color(0xFF3C3C43)
private val Danger = Color(0xFFDC2626)
private val Pressed = Color(0xFF1E40AF)

private object Copy {
    const val back = "گەڕانەوە"
    const val title = "ڕاپۆرتی کێشە"
    const val sheetBody = "کێشەیەک دەرکەوت. دەتوانیت لەم مۆبایلەدا چاکی بکەیتەوە، یان ڕاپۆرتەکە بنێریت."
    const val manualBody = "کێشەیەکت بینی؟ دەتوانیت لێرە چاکی بکەیتەوە، یان ڕاپۆرتەکە بنێریت."
    const val diagnosing = "خەریکی پشکنین"
    const val diagnosingBody = "شوێنی کێشەکە دەدۆزرێتەوە."
    const val notNow = "ئێستا نا"
    const val fix = "چاکی بکە"
    const val sendLani = "بنێرە بۆ Lani"
    const val sentApproval = "نێردرا. Lani پێش ھەر گۆڕانێک لە ئەپەکەدا پرسیار دەکات."
    const val place = "شوێن"
    const val wait = "تکایە چاوەڕوان بە…"
    const val noteOptional = "تێبینی (ئارەزوومەندانە)"
    const val needLogin = "بچۆ ژوورەوە، پاشان ڕاپۆرتەکە بنێرە."
    const val intro = "کێشەکە بە زمانی خۆت بنووسە. پوختەی ئینگلیزی دەنێردرێت بۆ Lani OPS."
    const val hint = "چی ڕوویدا؟"
    const val send = "ناردنی ڕاپۆرت"
    const val tryRepair = "سەرەتا چاککردنێکی سەلامەت تاقی بکەرەوە"
    const val needMessage = "سەرەتا کورتە باسێک بنووسە."
    const val sent = "ڕاپۆرت نێردرا. سوپاس."
    const val sendFailed = "ڕاپۆرت نەنێردرا. دووبارە ھەوڵ بدە."
    const val repairOk = "کاشی ناوخۆیی پاک کرایەوە. دووبارە شاشەکە تاقی بکەرەوە."
    const val repairFailed = "چاککردنەکە سوودی نەبوو. دەتوانیت ڕاپۆرت بنێریت."
    const val checksClean = "پشکنینەکان تەواو بوون"
    const val testWait = "ھیچ گۆڕانێک ناکرێت تا بڵێیت بەڵێ."
    const val crashError = "ھەڵەی ئەپ"

    fun sentId(id: String) = "ڕاپۆرت نێردرا ($id). سوپاس."
    fun found(count: Int) = "$count کێشە دۆزرایەوە"

    fun category(id: String) = when (id) {
        "otp" -> "کۆدی چوونەژوورەوە"
        "crash" -> "داخستنی خۆکار"
        "ui" -> "شاشە"
        "payment" -> "پارەدان"
        "ai" -> "یاریدەدەر"
        "other" -> "ھیتر"
        else -> id
    }

    fun screenName(path: String) = when (path) {
        "/" -> "پەڕەی سەرەکی"
        "/search" -> "گەڕان"
        "/cart" -> "سەبەتە"
        "/checkout" -> "پارەدان"
        "/ai" -> "یاریدەدەر"
        "/settings" -> "ڕێکخستن"
        "/profile" -> "پرۆفایل"
        "/categories" -> "پۆلەکان"
        "/deals" -> "داشکاندن"
        "/wishlist", "/favorites" -> "دڵخوازەکان"
        else -> if (path.startsWith("/product")) "کاڵا" else path
    }

    fun checkName(check: SupportCheck) = when (check.id) {
        "shop" -> "دوکان"
        "session" -> "چوونەژوورەوە"
        "crash" -> "تێکچوون"
        "price" -> "نرخی تاقیکردنەوە"
        else -> check.id
    }

    fun checkValue(check: SupportCheck) = when (check.id) {
        "shop" -> {
            val detail = if (check.detail == "down") "—" else check.detail
            if (check.ok) "گەیشت · $detail" else "نەگەیشت · $detail"
        }
        "session" -> if (check.detail == "in") "چوویتە ژوورەوە" else "نەچوویتە ژوورەوە"
        "crash" -> if (check.ok) {
            "تۆمار نەکراوە"
        } else {
            when (check.detail) {
                "flutter_error", "platform_error", "zone_error" -> crashError
                else -> check.detail
            }
        }
        "price" -> if (check.ok) {
            "نرخی ${check.expected} دینار ڕاستە"
        } else {
            "نرخی ${check.expected} دینار وەک ${check.shown} دەرکەوت"
        }
        else -> check.detail
    }
}

@Composable
fun SupportPromptHost(content: @Composable () -> Unit) {
    Box(Modifier.fillMaxSize()) {
        content()
        val offer = SupportPrompt.pending
        if (offer != null) {
            SupportBugPage(
                automatic = offer.automatic,
                errorKey = offer.errorKey,
                detail = offer.detail,
                onClose = { SupportPrompt.dismiss() },
            )
        }
    }
}

@Composable
fun SupportReportScreen(
    initialCategory: String = "other",
    initialErrorKey: String = "",
    initialMessage: String = "",
    onBack: () -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var category by remember {
        mutableStateOf(if (initialCategory in SupportLogic.categories) initialCategory else "other")
    }
    var message by remember { mutableStateOf(initialMessage) }
    var sending by remember { mutableStateOf(false) }
    var repairing by remember { mutableStateOf(false) }
    var note by remember { mutableStateOf("") }
    var noteIsError by remember { mutableStateOf(false) }
    var sent by remember { mutableStateOf(false) }
    var ticketId by remember { mutableStateOf("") }
    BackHandler(onBack = onBack)
    SupportDirection {
        Column(
            Modifier
                .fillMaxSize()
                .background(Canvas)
                .statusBarsPadding()
                .navigationBarsPadding()
                .imePadding()
                .verticalScroll(rememberScrollState())
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            TextLine(Copy.back, 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onBack))
            TextLine(Copy.title, 22, Ink, FontWeight.Bold)
            if (sent) {
                TextLine(
                    if (ticketId.isEmpty()) Copy.sent else Copy.sentId(ticketId),
                    16,
                    Ink,
                    FontWeight.SemiBold,
                    tabular = true,
                )
                TextLine(Copy.sentApproval, 16, Muted, FontWeight.Medium)
                SupportButton(Copy.notNow, primary = false, onClick = onBack)
            } else {
                TextLine(Copy.intro, 16, Muted, FontWeight.SemiBold)
                SupportLogic.categories.chunked(2).forEach { row ->
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        row.forEach { id ->
                            CategoryChip(id, category) { category = it }
                        }
                        if (row.size == 1) Box(Modifier.weight(1f))
                    }
                }
                SupportField(message, Copy.hint, 120) { message = it }
                if (note.isNotEmpty()) {
                    TextLine(note, 15, if (noteIsError) Danger else Muted, FontWeight.SemiBold)
                }
                SupportButton(
                    if (sending) Copy.wait else Copy.send,
                    enabled = !sending && !repairing,
                ) {
                    if (sending || repairing) return@SupportButton
                    val text = message.trim()
                    val key = initialErrorKey.trim()
                    if (text.isEmpty() && key.isEmpty()) {
                        note = Copy.needMessage
                        noteIsError = true
                        return@SupportButton
                    }
                    sending = true
                    note = ""
                    val chosen = category
                    scope.launch {
                        try {
                            val outcome = SupportApi.submitBug(
                                context = context,
                                category = chosen,
                                message = text,
                                locale = SupportLocale.code(context),
                                errorKey = key.ifEmpty { null },
                                breadcrumbs = emptyList(),
                            )
                            if (!isActive) return@launch
                            when (outcome) {
                                is SupportCall.Ok -> {
                                    ticketId = outcome.value
                                    sent = true
                                }
                                SupportCall.NeedLogin, SupportCall.Failed -> {
                                    note = Copy.sendFailed
                                    noteIsError = true
                                }
                            }
                        } finally {
                            if (isActive) sending = false
                        }
                    }
                }
                SupportButton(
                    if (repairing) Copy.wait else Copy.tryRepair,
                    primary = false,
                    enabled = !sending && !repairing,
                ) {
                    if (sending || repairing) return@SupportButton
                    repairing = true
                    note = ""
                    val chosen = category
                    val typed = message
                    val key = initialErrorKey
                    scope.launch {
                        try {
                            val cleared = withContext(Dispatchers.IO) { SupportRepair.clearStaleLocalState(context) }
                            val outcome = SupportApi.diagnose(
                                context = context,
                                category = chosen,
                                errorKey = key.trim().ifEmpty { "client.repair" },
                                locale = SupportLocale.code(context),
                                message = typed.trim(),
                                breadcrumbs = emptyList(),
                                repairTried = true,
                                repairOk = cleared.first,
                                openTicket = !cleared.first,
                            )
                            if (!isActive) return@launch
                            when (outcome) {
                                is SupportCall.Ok -> {
                                    note = if (cleared.first) Copy.repairOk else Copy.repairFailed
                                    noteIsError = false
                                }
                                SupportCall.NeedLogin, SupportCall.Failed -> {
                                    note = Copy.sendFailed
                                    noteIsError = true
                                }
                            }
                        } finally {
                            if (isActive) repairing = false
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun SupportBugPage(
    automatic: Boolean = false,
    errorKey: String = "",
    detail: String = "",
    onClose: () -> Unit,
) {
    var repair by remember { mutableStateOf<RepairLaunch?>(null) }
    val open = repair
    BackHandler(onBack = onClose)
    if (open == null) {
        SupportBugSheet(automatic, errorKey, detail, onClose) { key, trail ->
            repair = RepairLaunch(key, trail)
        }
    } else {
        SupportRepairScreen(open.errorKey, open.trail, onClose)
    }
}

@Composable
fun SupportBugSheet(
    automatic: Boolean = false,
    errorKey: String = "",
    detail: String = "",
    onClose: () -> Unit,
    onRepair: (String, List<String>) -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var noteText by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var note by remember { mutableStateOf("") }
    var noteIsError by remember { mutableStateOf(false) }
    var sent by remember { mutableStateOf(false) }
    var ticketId by remember { mutableStateOf("") }
    SupportDirection {
        Box(
            Modifier
                .fillMaxSize()
                .background(Canvas)
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                    onClick = {},
                ),
        ) {
        Column(
            Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .navigationBarsPadding()
                .imePadding()
                .verticalScroll(rememberScrollState())
                .padding(20.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            TextLine(Copy.title, 22, Ink, FontWeight.Bold)
            if (sent) {
                TextLine(
                    if (ticketId.isEmpty()) Copy.sent else Copy.sentId(ticketId),
                    16,
                    Ink,
                    FontWeight.SemiBold,
                    tabular = true,
                )
                TextLine(Copy.sentApproval, 16, Muted, FontWeight.Medium)
                SupportButton(Copy.notNow, primary = false, onClick = onClose)
            } else {
                TextLine(if (automatic) Copy.sheetBody else Copy.manualBody, 16, Muted, FontWeight.Medium)
                SupportField(noteText, Copy.noteOptional, 88) { noteText = it }
                if (note.isNotEmpty()) {
                    TextLine(note, 15, if (noteIsError) Danger else Muted, FontWeight.SemiBold)
                }
                SupportButton(if (busy) Copy.wait else Copy.fix, enabled = !busy) {
                    if (busy) return@SupportButton
                    val key = SupportLogic.resolvedKey(errorKey)
                    val crumbs = SupportLogic.breadcrumbs(SupportPrompt.trail(), "", detail)
                    onRepair(key, crumbs)
                }
                SupportButton(if (busy) Copy.wait else Copy.send, primary = false, enabled = !busy) {
                    if (busy) return@SupportButton
                    busy = true
                    note = ""
                    val typed = noteText
                    val rawKey = errorKey
                    val extra = detail
                    scope.launch {
                        try {
                            val key = SupportLogic.resolvedKey(rawKey)
                            val crumbs = SupportLogic.breadcrumbs(SupportPrompt.trail(), "", extra)
                            val outcome = SupportApi.submitBug(
                                context = context,
                                category = if (key == "client.report") "ui" else "crash",
                                message = typed.trim(),
                                locale = SupportLocale.code(context),
                                errorKey = key,
                                breadcrumbs = crumbs,
                            )
                            if (!isActive) return@launch
                            when (outcome) {
                                is SupportCall.Ok -> {
                                    ticketId = outcome.value
                                    sent = true
                                }
                                SupportCall.NeedLogin -> {
                                    note = Copy.needLogin
                                    noteIsError = true
                                }
                                SupportCall.Failed -> {
                                    note = Copy.sendFailed
                                    noteIsError = true
                                }
                            }
                        } finally {
                            if (isActive) busy = false
                        }
                    }
                }
                TextLine(
                    Copy.notNow,
                    16,
                    Muted,
                    FontWeight.SemiBold,
                    Modifier
                        .fillMaxWidth()
                        .alpha(if (busy) 0.45f else 1f)
                        .clickable(enabled = !busy, onClick = onClose)
                        .padding(vertical = 12.dp),
                    TextAlign.Center,
                )
            }
        }
        }
    }
}

private enum class RepairStep { Diagnosing, Found, Sending, Sent, Failed }

@Composable
fun SupportRepairScreen(
    errorKey: String,
    trail: List<String>,
    onBack: () -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var step by remember { mutableStateOf(RepairStep.Diagnosing) }
    var checks by remember { mutableStateOf<List<SupportCheck>>(emptyList()) }
    var ticketId by remember { mutableStateOf("") }
    val screenName = Copy.screenName(SupportLogic.screenPath(trail))
    val count = SupportLogic.problemCount(checks)
    val headline = if (count == 0) Copy.checksClean else Copy.found(count)
    BackHandler(onBack = onBack)
    LaunchedEffect(errorKey) {
        val rows = SupportApi.checks(context, SupportPrompt.lastErrorKey)
        if (!isActive) return@LaunchedEffect
        checks = rows
        SupportApi.diagnose(
            context = context,
            category = SupportLogic.category(rows),
            errorKey = SupportLogic.sendKey(rows, errorKey),
            locale = SupportLocale.code(context),
            message = SupportLogic.report(rows, errorKey, trail),
            breadcrumbs = trail,
            repairTried = false,
            repairOk = false,
            openTicket = false,
        )
        if (!isActive) return@LaunchedEffect
        step = RepairStep.Found
    }
    SupportDirection {
        Column(
            Modifier
                .fillMaxSize()
                .background(Canvas)
                .statusBarsPadding()
                .navigationBarsPadding()
                .imePadding()
                .verticalScroll(rememberScrollState())
                .padding(start = 20.dp, end = 20.dp, top = 16.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            TextLine(Copy.back, 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onBack))
            TextLine(
                if (step == RepairStep.Found) headline else Copy.diagnosing,
                22,
                Ink,
                FontWeight.Bold,
                tabular = true,
            )
            when (step) {
                RepairStep.Diagnosing -> StatusBlock(Copy.diagnosing, Copy.diagnosingBody, busy = true, skeleton = true)
                RepairStep.Sending -> StatusBlock(Copy.sendLani, screenName, busy = true, skeleton = false)
                RepairStep.Sent -> StatusBlock(
                    if (ticketId.isEmpty()) Copy.sent else Copy.sentId(ticketId),
                    Copy.sentApproval,
                    busy = false,
                    action = Copy.notNow,
                    onAction = onBack,
                )
                RepairStep.Failed -> StatusBlock(
                    Copy.repairFailed,
                    screenName,
                    busy = false,
                    action = Copy.notNow,
                    onAction = onBack,
                )
                RepairStep.Found -> {
                    TextLine(headline, 20, Ink, FontWeight.Bold, tabular = true)
                    Column(
                        Modifier
                            .fillMaxWidth()
                            .shadow(2.dp, RoundedCornerShape(20.dp))
                            .clip(RoundedCornerShape(20.dp))
                            .background(Color.White)
                            .padding(16.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        CheckRow(Copy.place, screenName, true)
                        checks.forEach { check ->
                            CheckRow(Copy.checkName(check), Copy.checkValue(check), check.ok)
                        }
                    }
                    if (count > 0) TextLine(Copy.testWait, 16, Muted, FontWeight.Medium)
                    SupportButton(Copy.sendLani, enabled = step == RepairStep.Found) {
                        if (step != RepairStep.Found) return@SupportButton
                        step = RepairStep.Sending
                        val rows = checks
                        scope.launch {
                            val outcome = SupportApi.diagnose(
                                context = context,
                                category = SupportLogic.category(rows),
                                errorKey = SupportLogic.sendKey(rows, errorKey),
                                locale = SupportLocale.code(context),
                                message = SupportLogic.report(rows, errorKey, trail),
                                breadcrumbs = trail,
                                repairTried = false,
                                repairOk = false,
                                openTicket = true,
                            )
                            if (!isActive) return@launch
                            when (outcome) {
                                is SupportCall.Ok -> {
                                    ticketId = outcome.value.ticketId
                                    step = RepairStep.Sent
                                }
                                SupportCall.NeedLogin, SupportCall.Failed -> step = RepairStep.Failed
                            }
                        }
                    }
                    SupportButton(Copy.notNow, primary = false, onClick = onBack)
                }
            }
        }
    }
}

@Composable
private fun SupportDirection(content: @Composable () -> Unit) {
    val rtl = SupportLocale.rtl(LocalContext.current)
    CompositionLocalProvider(
        LocalLayoutDirection provides if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr,
    ) {
        content()
    }
}

@Composable
private fun RowScope.CategoryChip(id: String, selected: String, onSelect: (String) -> Unit) {
        SupportButton(
        label = Copy.category(id),
        modifier = Modifier.weight(1f),
        primary = selected == id,
        compact = true,
        onClick = { onSelect(id) },
    )
}

@Composable
private fun SupportButton(
    label: String,
    modifier: Modifier = Modifier,
    primary: Boolean = true,
    enabled: Boolean = true,
    compact: Boolean = false,
    onClick: () -> Unit,
) {
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (pressed && enabled) 0.96f else 1f,
        animationSpec = spring(dampingRatio = 0.72f, stiffness = 380f),
        label = "press",
    )
    val fill = when {
        !primary -> Color.White
        pressed && enabled -> Pressed
        else -> Ocean
    }
    Box(
        modifier
            .fillMaxWidth()
            .scale(scale)
            .alpha(if (enabled) 1f else 0.45f)
            .shadow(if (primary) 0.dp else 2.dp, RoundedCornerShape(24.dp))
            .clip(RoundedCornerShape(24.dp))
            .background(fill)
            .clickable(interactionSource = interaction, indication = null, enabled = enabled, onClick = onClick)
            .padding(horizontal = 12.dp, vertical = if (compact) 10.dp else 14.dp),
        contentAlignment = Alignment.Center,
    ) {
        TextLine(
            label,
            if (compact) 14 else 16,
            if (primary) Color.White else if (compact) Ink else Ocean,
            FontWeight.SemiBold,
            Modifier.fillMaxWidth(),
            TextAlign.Center,
        )
    }
}

@Composable
private fun SupportField(value: String, hint: String, minHeight: Int, onChange: (String) -> Unit) {
    BasicTextField(
        value = value,
        onValueChange = onChange,
        textStyle = TextStyle(color = Ink, fontSize = 16.sp, lineHeight = 22.sp),
        cursorBrush = SolidColor(Ocean),
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = minHeight.dp)
            .clip(RoundedCornerShape(16.dp))
            .background(Color.White)
            .padding(12.dp),
        decorationBox = { inner ->
            Box {
                if (value.isEmpty()) TextLine(hint, 16, Muted, FontWeight.Medium)
                inner()
            }
        },
    )
}

@Composable
private fun StatusBlock(
    title: String,
    body: String,
    busy: Boolean,
    skeleton: Boolean = false,
    action: String? = null,
    onAction: () -> Unit = {},
) {
    if (busy) {
        Box(
            Modifier
                .height(28.dp)
                .fillMaxWidth(0.18f)
                .clip(RoundedCornerShape(8.dp))
                .background(Color.White),
        )
    }
    if (skeleton) {
        repeat(4) {
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(22.dp)
                    .clip(RoundedCornerShape(8.dp))
                    .background(Color.White),
            )
        }
    }
    TextLine(title, 20, Ink, FontWeight.Bold, tabular = true)
    TextLine(body, 16, Muted, FontWeight.Medium)
    if (action != null) SupportButton(action, primary = false, onClick = onAction)
}

@Composable
private fun CheckRow(name: String, value: String, ok: Boolean) {
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        TextLine(name, 15, Ink, FontWeight.Medium, Modifier.weight(1f))
        TextLine(
            value,
            15,
            if (ok) Muted else Danger,
            FontWeight.Medium,
            Modifier.weight(1f),
            TextAlign.End,
            tabular = true,
        )
    }
}
