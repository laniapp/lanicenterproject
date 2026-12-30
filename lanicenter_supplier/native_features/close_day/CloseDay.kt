package com.lanicenter.supplier

import android.content.Context
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.text.NumberFormat
import java.time.Instant
import java.time.LocalDateTime
import java.time.OffsetDateTime
import java.util.Locale
import kotlin.math.floor
import org.json.JSONObject

private val Canvas = Color(0xFFF2F2F7)
private val Emerald = Color(0xFF0F766E)
private val EmeraldPressed = Color(0xFF115E59)
private val Danger = Color(0xFFDC2626)
private val Ink = Color(0xFF000000)
private val Ink2 = Color(0xFF3C3C43)
private val Shadow = Color(0x0A000000)
private val EaseOutCubic = CubicBezierEasing(0.33f, 1f, 0.68f, 1f)
private val Tabular = TextStyle(fontFeatureSettings = "tnum")
private const val PrefsName = "FlutterSharedPreferences"

/**
 * Dart `CloseDayScreen` plus `CounterNotifier.closeDay`.
 * The screen reads and writes the seller counter snapshot. It does not call HTTP.
 */
object CloseDayApi {
    const val httpEndpoint = "README missing"

    /** Plugin key for Dart `lani_counter_v1_{sellerId}`. */
    fun storageKey(sellerId: String): String = "flutter.lani_counter_v1_${CloseDay.seller(sellerId)}"
}

@Composable
fun CloseDayScreen(
    sellerId: String,
    role: String,
    fullAccess: Boolean,
    lang: String,
    onDone: () -> Unit,
) {
    val context = LocalContext.current.applicationContext
    val model = remember(sellerId) { CloseDayModel(sellerId) }
    var counted by remember(sellerId) { mutableStateOf("") }
    var reason by remember(sellerId) { mutableStateOf("") }
    val pack = CloseDay.pack(lang)
    LaunchedEffect(sellerId) { model.load(context) }
    CompositionLocalProvider(
        LocalLayoutDirection provides if (CloseDay.rtl(pack)) LayoutDirection.Rtl else LayoutDirection.Ltr,
    ) {
        Box(Modifier.fillMaxSize().background(Canvas)) {
            val day = model.openDay
            when {
                !model.ready -> CloseDaySkeleton()
                !CloseDay.canClose(role, fullAccess) -> CloseDayNote(CloseDay.text("counter_owner_only", pack))
                day == null -> CloseDayNote(CloseDay.text("counter_day_closed", pack))
                else -> CloseDayEditor(
                    day = day,
                    root = model.root,
                    lang = pack,
                    counted = counted,
                    reason = reason,
                    busy = model.busy,
                    onCounted = { counted = CloseDay.digits(it) },
                    onReason = { reason = it },
                    onClose = {
                        val parsed = CloseDay.parseCounted(counted) ?: return@CloseDayEditor
                        val fail = model.close(context, parsed, reason)
                        if (fail == null) onDone()
                    },
                )
            }
        }
    }
}

private class CloseDayModel(sellerId: String) {
    private val sellerId = CloseDay.seller(sellerId)
    var ready by mutableStateOf(false)
    var busy by mutableStateOf(false)
    var root by mutableStateOf(JSONObject())
    var openDay by mutableStateOf<JSONObject?>(null)

    fun load(context: Context) {
        val loaded = CloseDay.read(context, sellerId)
        root = loaded
        openDay = CloseDay.openDay(loaded)
        ready = true
    }

    /** Same results as Dart: null, "closed", or "reason". */
    fun close(context: Context, countedIqd: Long, reason: String): String? {
        val day = openDay
        if (busy || day == null) return "closed"
        val expected = CloseDay.expectedCash(day, root)
        if (countedIqd != expected && CloseDay.words(reason) < 3) return "reason"
        val next = try {
            JSONObject(root.toString())
        } catch (_: Exception) {
            return "closed"
        }
        next.put("day", JSONObject.NULL)
        next.put("lastClosed", CloseDay.closedRecord(day, countedIqd, reason))
        busy = true
        val saved = CloseDay.write(context, sellerId, next)
        busy = false
        if (!saved) return "closed"
        root = next
        openDay = null
        return null
    }
}

object CloseDay {
    fun seller(raw: String): String {
        val trimmed = raw.trim()
        return if (trimmed.isEmpty()) "local" else trimmed
    }

    fun canClose(role: String, fullAccess: Boolean): Boolean {
        if (fullAccess) return true
        return role == "SUPER_ADMIN" || role == "ADMIN"
    }

    fun pack(lang: String): String {
        return when (lang) {
            "en", "ckb", "ar", "bad" -> lang
            "hac", "kmr-Arab", "ku-badini", "badini" -> "bad"
            else -> "ckb"
        }
    }

    fun rtl(lang: String): Boolean {
        val code = pack(lang)
        return code == "ckb" || code == "ar" || code == "bad"
    }

    fun read(context: Context, sellerId: String): JSONObject {
        val raw = context.getSharedPreferences(PrefsName, Context.MODE_PRIVATE)
            .getString(CloseDayApi.storageKey(sellerId), null)
            ?: return JSONObject()
        return try {
            JSONObject(raw)
        } catch (_: Exception) {
            JSONObject()
        }
    }

    fun write(context: Context, sellerId: String, root: JSONObject): Boolean {
        return context.getSharedPreferences(PrefsName, Context.MODE_PRIVATE)
            .edit()
            .putString(CloseDayApi.storageKey(sellerId), root.toString())
            .commit()
    }

    fun openDay(root: JSONObject): JSONObject? {
        if (!root.has("day") || root.isNull("day")) return null
        val day = root.optJSONObject("day") ?: return null
        return if (isOpen(day)) day else null
    }

    fun expectedCash(day: JSONObject, root: JSONObject): Long {
        return jsonLong(value(day, "cashOpenIqd")) + methodTotal(root, textOr(day, "id", ""), "cash")
    }

    fun cardTotal(day: JSONObject, root: JSONObject): Long {
        return methodTotal(root, textOr(day, "id", ""), "card")
    }

    fun debtAdded(day: JSONObject, root: JSONObject): Long {
        return methodTotal(root, textOr(day, "id", ""), "debt")
    }

    fun methodTotal(root: JSONObject, dayId: String, method: String): Long {
        val sales = root.optJSONArray("sales") ?: return 0L
        var taken = 0L
        for (index in 0 until sales.length()) {
            val sale = sales.optJSONObject(index) ?: continue
            if (textOr(sale, "dayId", "") != dayId) continue
            val status = textOr(sale, "status", "queued")
            if (status == "rejected") continue
            val saleMethod = textOr(sale, "method", "cash")
            if (saleMethod != method) continue
            taken += jsonLong(value(sale, "totalIqd"))
        }
        return taken
    }

    fun words(value: String): Int {
        return value.trim().split(Regex("\\s+")).count { it.isNotEmpty() }
    }

    fun digits(raw: String): String = raw.filter { it in '0'..'9' }

    fun parseCounted(raw: String): Long? {
        val text = raw.trim()
        if (text.isEmpty()) return null
        return text.toLongOrNull()
    }

    fun closedRecord(day: JSONObject, countedIqd: Long, reason: String): JSONObject {
        val opened = textOr(day, "openedAt", "")
        return JSONObject()
            .put("id", textOr(day, "id", ""))
            .put("openedAt", if (opened.isEmpty()) isoNow() else opened)
            .put("cashOpenIqd", jsonLong(value(day, "cashOpenIqd")))
            .put("personName", textOr(day, "personName", ""))
            .put("note", textOr(day, "note", ""))
            .put("closedAt", isoNow())
            .put("cashCloseIqd", countedIqd)
            .put("reason", reason.trim())
    }

    fun text(key: String, lang: String): String {
        val code = pack(lang)
        return copy[code]?.get(key) ?: copy.getValue("en")[key] ?: key
    }

    fun phrase(iqd: Long, lang: String): String {
        val negative = iqd < 0
        val magnitude = if (iqd == Long.MIN_VALUE) Long.MAX_VALUE else if (negative) -iqd else iqd
        val sign = if (negative) "\u2212" else ""
        val digits: String
        val million: Boolean?
        when {
            magnitude >= 1_000_000L -> {
                digits = trim(magnitude / 1_000_000.0, 2)
                million = true
            }
            magnitude >= 100_000L -> {
                digits = trim(magnitude / 1_000.0, 1)
                million = false
            }
            else -> {
                digits = grouped(magnitude)
                million = null
            }
        }
        return join(sign, digits, lang, million)
    }

    private fun isOpen(day: JSONObject): Boolean {
        if (!day.has("closedAt") || day.isNull("closedAt")) return true
        val closed = textOr(day, "closedAt", "").trim()
        if (closed.isEmpty()) return true
        return !parsesIso(closed)
    }

    private fun parsesIso(raw: String): Boolean {
        return try {
            Instant.parse(raw)
            true
        } catch (_: Exception) {
            try {
                OffsetDateTime.parse(raw)
                true
            } catch (_: Exception) {
                try {
                    LocalDateTime.parse(raw)
                    true
                } catch (_: Exception) {
                    false
                }
            }
        }
    }

    private fun isoNow(): String = Instant.now().toString()

    private fun value(json: JSONObject, key: String): Any? {
        if (!json.has(key) || json.isNull(key)) return null
        return json.opt(key)
    }

    private fun textOr(json: JSONObject, key: String, fallback: String): String {
        val raw = value(json, key) ?: return fallback
        return jsonText(raw)
    }

    private fun jsonText(raw: Any?): String {
        return when (raw) {
            null, JSONObject.NULL -> ""
            is String -> raw
            is Number -> {
                val asLong = raw.toLong()
                if (raw.toDouble() == asLong.toDouble()) asLong.toString() else raw.toString()
            }
            else -> raw.toString()
        }
    }

    private fun jsonLong(raw: Any?): Long {
        return when (raw) {
            null, JSONObject.NULL -> 0L
            is Long -> raw
            is Int -> raw.toLong()
            is Double -> roundAway(raw)
            is Float -> roundAway(raw.toDouble())
            is Number -> roundAway(raw.toDouble())
            is String -> raw.trim().toLongOrNull() ?: 0L
            else -> 0L
        }
    }

    /** Dart `num.round`: halves move away from zero. */
    private fun roundAway(value: Double): Long {
        if (value.isNaN() || value.isInfinite()) return 0L
        val negative = value < 0
        val magnitude = if (negative) -value else value
        if (magnitude > Long.MAX_VALUE.toDouble()) return 0L
        val whole = floor(magnitude)
        val rounded = if (magnitude - whole >= 0.5) whole + 1.0 else whole
        if (rounded > Long.MAX_VALUE.toDouble()) return 0L
        val asLong = rounded.toLong()
        return if (negative) -asLong else asLong
    }

    private fun join(sign: String, digits: String, lang: String, million: Boolean?): String {
        val number = "\u2066$sign$digits\u2069"
        if (lang == "en") {
            if (million == null) return "$number IQD"
            return "$number${if (million) "M" else "K"} IQD"
        }
        val unit = if (million == null) {
            dinar(lang)
        } else {
            "${scale(lang, million)} ${dinar(lang)}"
        }
        return "$number \u2067$unit\u2069"
    }

    private fun scale(lang: String, million: Boolean): String {
        if (lang == "ar") return if (million) "مليون" else "الف"
        return if (million) "ملیۆن" else "ھەزار"
    }

    private fun dinar(lang: String): String = if (lang == "ar") "دينار" else "دینار"

    private fun trim(value: Double, places: Int): String {
        val fixed = String.format(Locale.US, "%.${places}f", value)
        return fixed.replace(Regex("0+$"), "").replace(Regex("\\.$"), "")
    }

    private fun grouped(value: Long): String {
        return NumberFormat.getIntegerInstance(Locale.US).format(value)
    }

    private val copy: Map<String, Map<String, String>> = mapOf(
        "en" to mapOf(
            "counter_close" to "Close the day",
            "counter_expected" to "Cash expected",
            "counter_counted" to "Cash counted",
            "counter_reason" to "Why the cash is different",
            "counter_reason_needed" to "Write at least a few words about why the cash does not match.",
            "counter_card_total" to "Card total",
            "counter_debt_added" to "Debt added",
            "counter_difference" to "Difference",
            "counter_owner_only" to "Only the owner can close the day.",
            "counter_day_closed" to "This day is already closed. Open a new day before selling.",
        ),
        "ckb" to mapOf(
            "counter_close" to "ڕۆژەکە دابخە",
            "counter_expected" to "پارەی چاوەڕوانکراو",
            "counter_counted" to "پارەی ژمێردراو",
            "counter_reason" to "بۆچی پارەکە جیاوازە",
            "counter_reason_needed" to "بۆ جیاوازیی پارەکە چەند وشەیەک بنووسە.",
            "counter_card_total" to "کۆی کارت",
            "counter_debt_added" to "قەرزی زیادکراو",
            "counter_difference" to "جیاوازی",
            "counter_owner_only" to "تەنھا خاوەن دەتوانێت ڕۆژەکە دابخات.",
            "counter_day_closed" to "ئەم ڕۆژە داخراوە. پێش فرۆشتن ڕۆژێکی نوێ بکەرەوە.",
        ),
        "bad" to mapOf(
            "counter_close" to "ڕۆژێ بگڕە",
            "counter_expected" to "پارەیا چاڤەڕێکری",
            "counter_counted" to "پارەیا ژمێری",
            "counter_reason" to "بۆچی پارە جیاوازە",
            "counter_reason_needed" to "چەند پەیڤان بنڤیسە بۆچی پارە وەک ئێک نینە.",
            "counter_card_total" to "کۆیا کارتێ",
            "counter_debt_added" to "قەرزێ زێدەکری",
            "counter_difference" to "جیاوازی",
            "counter_owner_only" to "تەنھا خاوەن دشێت ڕۆژێ بگڕیت.",
            "counter_day_closed" to "ئەڤ ڕۆژە گڕتیە. بەری فرۆتنێ ڕۆژەکێ نوێ بکەڤە.",
        ),
        "ar" to mapOf(
            "counter_close" to "أغلق اليوم",
            "counter_expected" to "النقد المتوقع",
            "counter_counted" to "النقد المعدود",
            "counter_reason" to "سبب اختلاف النقد",
            "counter_reason_needed" to "اكتب بضع كلمات عن سبب اختلاف النقد.",
            "counter_card_total" to "مجموع البطاقة",
            "counter_debt_added" to "الدين المضاف",
            "counter_difference" to "الفرق",
            "counter_owner_only" to "فقط المالك يغلق اليوم.",
            "counter_day_closed" to "هذا اليوم مغلق. افتح يوماً جديداً قبل البيع.",
        ),
    )
}

@Composable
private fun CloseDayEditor(
    day: JSONObject,
    root: JSONObject,
    lang: String,
    counted: String,
    reason: String,
    busy: Boolean,
    onCounted: (String) -> Unit,
    onReason: (String) -> Unit,
    onClose: () -> Unit,
) {
    val expected = CloseDay.expectedCash(day, root)
    val card = CloseDay.cardTotal(day, root)
    val debt = CloseDay.debtAdded(day, root)
    val parsed = CloseDay.parseCounted(counted)
    val typed = counted.trim().isNotEmpty()
    val difference = if (parsed == null) null else parsed - expected
    val needsReason = typed && difference != null && difference != 0L
    val canClose = typed && parsed != null && !busy && (!needsReason || CloseDay.words(reason) >= 3)
    Column(
        Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(start = 16.dp, top = 16.dp, end = 16.dp, bottom = 32.dp),
    ) {
        TextLine(
            CloseDay.text("counter_close", lang),
            size = 28,
            weight = FontWeight.Bold,
            color = Ink,
            lineHeight = 35,
        )
        Spacer(Modifier.height(16.dp))
        CloseDayMoneyRow(CloseDay.text("counter_expected", lang), CloseDay.phrase(expected, lang))
        CloseDayMoneyRow(CloseDay.text("counter_card_total", lang), CloseDay.phrase(card, lang))
        CloseDayMoneyRow(CloseDay.text("counter_debt_added", lang), CloseDay.phrase(debt, lang))
        Spacer(Modifier.height(8.dp))
        CloseDayField(CloseDay.text("counter_counted", lang), counted, KeyboardType.Number, onCounted)
        AnimatedVisibility(
            visible = typed && parsed != null && difference != null,
            enter = fadeIn(tween(220, easing = EaseOutCubic)) + expandVertically(tween(220, easing = EaseOutCubic)),
            exit = fadeOut(tween(220, easing = EaseOutCubic)) + shrinkVertically(tween(220, easing = EaseOutCubic)),
        ) {
            val amount = parsed ?: return@AnimatedVisibility
            val gap = difference ?: return@AnimatedVisibility
            Column(Modifier.padding(top = 8.dp)) {
                TextLine(
                    CloseDay.phrase(amount, lang),
                    size = 16,
                    weight = FontWeight.ExtraBold,
                    color = Ink,
                    tabular = true,
                )
                Spacer(Modifier.height(12.dp))
                TextLine(
                    "${CloseDay.text("counter_difference", lang)} ${CloseDay.phrase(gap, lang)}",
                    size = 18,
                    weight = FontWeight.ExtraBold,
                    color = if (gap == 0L) Ink else Danger,
                    tabular = true,
                )
            }
        }
        AnimatedVisibility(
            visible = needsReason,
            enter = fadeIn(tween(220, easing = EaseOutCubic)) + expandVertically(tween(220, easing = EaseOutCubic)),
            exit = fadeOut(tween(220, easing = EaseOutCubic)) + shrinkVertically(tween(220, easing = EaseOutCubic)),
        ) {
            Column(Modifier.padding(top = 12.dp)) {
                CloseDayField(CloseDay.text("counter_reason", lang), reason, KeyboardType.Text, onReason)
                Spacer(Modifier.height(8.dp))
                TextLine(
                    CloseDay.text("counter_reason_needed", lang),
                    size = 15,
                    weight = FontWeight.Normal,
                    color = Ink2,
                )
            }
        }
        Spacer(Modifier.height(20.dp))
        val interaction = remember { MutableInteractionSource() }
        val pressed by interaction.collectIsPressedAsState()
        val scale by animateFloatAsState(
            targetValue = if (pressed && canClose) 0.98f else 1f,
            animationSpec = tween(220, easing = EaseOutCubic),
            label = "closePress",
        )
        Box(
            Modifier
                .fillMaxWidth()
                .height(48.dp)
                .graphicsLayer {
                    scaleX = scale
                    scaleY = scale
                }
                .clip(RoundedCornerShape(14.dp))
                .background(
                    when {
                        !canClose -> Emerald.copy(alpha = 0.4f)
                        pressed -> EmeraldPressed
                        else -> Emerald
                    },
                )
                .clickable(
                    interactionSource = interaction,
                    indication = null,
                    enabled = canClose,
                    onClick = onClose,
                ),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                CloseDay.text("counter_close", lang),
                color = Color.White,
                fontWeight = FontWeight.Bold,
                fontSize = 17.sp,
            )
        }
    }
}

@Composable
private fun CloseDayMoneyRow(label: String, value: String) {
    Row(
        Modifier.fillMaxWidth().padding(bottom = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        TextLine(label, size = 16, weight = FontWeight.Bold, color = Ink, modifier = Modifier.weight(1f))
        TextLine(value, size = 16, weight = FontWeight.ExtraBold, color = Ink, tabular = true)
    }
}

@Composable
private fun CloseDayField(
    label: String,
    value: String,
    keyboard: KeyboardType,
    onChange: (String) -> Unit,
) {
    Column {
        TextLine(label, size = 13, weight = FontWeight.SemiBold, color = Ink2)
        Spacer(Modifier.height(6.dp))
        BasicTextField(
            value = value,
            onValueChange = onChange,
            singleLine = true,
            keyboardOptions = KeyboardOptions(keyboardType = keyboard),
            textStyle = TextStyle(color = Ink, fontSize = 16.sp),
            modifier = Modifier
                .fillMaxWidth()
                .height(48.dp)
                .shadow(2.dp, RoundedCornerShape(14.dp), ambientColor = Shadow, spotColor = Shadow)
                .clip(RoundedCornerShape(14.dp))
                .background(Color.White),
            decorationBox = { inner ->
                Box(Modifier.padding(horizontal = 12.dp), contentAlignment = Alignment.CenterStart) { inner() }
            },
        )
    }
}

@Composable
private fun CloseDayNote(text: String) {
    TextLine(
        text,
        size = 16,
        weight = FontWeight.SemiBold,
        color = Ink,
        modifier = Modifier.padding(16.dp),
    )
}

@Composable
private fun CloseDaySkeleton() {
    Column(Modifier.padding(start = 16.dp, top = 16.dp, end = 16.dp, bottom = 32.dp)) {
        listOf(28, 22, 22, 22, 48, 50).forEach { height ->
            val shape = RoundedCornerShape(if (height > 40) 999.dp else 12.dp)
            Box(
                Modifier
                    .fillMaxWidth()
                    .padding(bottom = 12.dp)
                    .height(height.dp)
                    .shadow(2.dp, shape, ambientColor = Shadow, spotColor = Shadow)
                    .clip(shape)
                    .background(Color.White),
            )
        }
    }
}

@Composable
private fun TextLine(
    text: String,
    size: Int,
    weight: FontWeight,
    color: Color,
    modifier: Modifier = Modifier,
    lineHeight: Int? = null,
    tabular: Boolean = false,
) {
    val style = if (tabular) Tabular else TextStyle.Default
    Text(
        text,
        modifier = modifier,
        color = color,
        fontSize = size.sp,
        fontWeight = weight,
        lineHeight = (lineHeight ?: size).sp,
        style = style,
    )
}
