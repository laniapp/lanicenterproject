package com.lanicenter.app.features.coupons

import android.view.HapticFeedbackConstants
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.lanicenter.app.BuyerSession
import com.lanicenter.app.TextLine
import java.net.HttpURLConnection
import java.net.SocketTimeoutException
import java.net.URL
import java.text.NumberFormat
import java.util.Locale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject

/** Buyer coupon preview. Dart posts `{ code }` and, after a quote, sends `couponCode` on checkout. */
object CouponEndpoints {
    const val PREVIEW = "/api/storefront/coupons/preview"
    const val CHECKOUT = "/api/storefront/checkout"
    const val CHECKOUT_FIELD = "couponCode"
    const val BASE = "http://127.0.0.1:3010"
}

private val Ocean = Color(0xFF2563EB)
private val Canvas = Color(0xFFF2F2F7)
private val Ink = Color(0xFF1C1C1E)
private val Muted = Color(0x993C3C43)
private val Success = Color(0xFF059669)
private val Warning = Color(0xFFD97706)
private val Danger = Color(0xFFDC2626)
private val Shimmer = Color(0xFFD8D8DE)
private val EaseOutCubic = CubicBezierEasing(0.33f, 1f, 0.68f, 1f)

private fun copy(key: String): String = when (key) {
    "coupon_applied" -> "کوپۆن جێبەجێ کرا"
    "coupon_apply" -> "جێبەجێکردن"
    "coupon_clear" -> "لابردن"
    "coupon_code" -> "کۆدی کۆپۆن"
    "coupon_hint" -> "بۆ نموونە: WELCOME10"
    "coupon_empty" -> "کۆدەکە بنووسە و جێبەجێی بکە."
    "you_save" -> "داشکاندن"
    "retry" -> "دووبارە ھەوڵبدەرەوە"
    "back" -> "گەڕانەوە"
    "err_cart_empty" -> "سەبەتەکەت بەتاڵە"
    "err_coupon_exhausted" -> "سنووری بەکارھێنانی ئەم کۆپۆنە تەواو بووە"
    "err_coupon_expired" -> "ئەم کۆپۆنە بەسەرچووە"
    "err_coupon_invalid" -> "کۆپۆن دروست نییە یان ناچالاکە"
    "err_coupon_min_order" -> "کۆی داواکاری کەمترە لە کەمترین بڕی پێویست بۆ ئەم کۆپۆنە"
    "err_coupon_not_started" -> "ئەم کۆپۆنە ھێشتا چالاک نەکراوە"
    "err_coupon_single_seller" -> "کۆپۆن تەنھا بۆ سەبەتەی یەک فرۆشیار کار دەکات"
    "err_generic" -> "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
    "err_network" -> "کێشەی ھێڵی ئینتەرنێت ھەیە. تکایە دووبارە ھەوڵبدەرەوە."
    "err_storefront_org" -> "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
    "err_timeout" -> "وەڵامەکە زۆر دواکەوت. دووبارە ھەوڵبدەرەوە."
    "err_unauthorized" -> "تکایە دووبارە بچۆ ژوورەوە."
    else -> "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
}

/** Same fold the server uses before lookup: trim, drop spaces, uppercase. */
fun normalizeCouponCode(raw: String): String =
    raw.trim().uppercase(Locale.US).replace(Regex("\\s+"), "")

data class CouponQuote(
    val couponId: String,
    val code: String,
    val type: String,
    val value: Double,
    val discountIqd: Long,
    val subtotalIqd: Long,
    val totalIqd: Long,
)

class BuyerCouponState {
    var code by mutableStateOf("")
        private set
    var quote by mutableStateOf<CouponQuote?>(null)
        private set
    var errorMessage by mutableStateOf<String?>(null)
        private set
    var busy by mutableStateOf(false)
        private set
    private var appliedRaw = ""

    val checkoutCode: String?
        get() {
            if (quote == null) return null
            val trimmed = code.trim()
            return trimmed.ifBlank { null }
        }

    fun edit(next: String) {
        code = next
        if (quote != null && normalizeCouponCode(next) != normalizeCouponCode(appliedRaw)) {
            quote = null
            errorMessage = null
            appliedRaw = ""
        }
    }

    fun clear() {
        code = ""
        quote = null
        errorMessage = null
        appliedRaw = ""
    }

    suspend fun apply() {
        val trimmed = code.trim()
        if (trimmed.isEmpty()) {
            quote = null
            errorMessage = null
            appliedRaw = ""
            return
        }
        if (busy) return
        busy = true
        errorMessage = null
        try {
            when (val result = withContext(Dispatchers.IO) { previewCoupon(trimmed) }) {
                is CouponPreview.Ok -> {
                    quote = result.quote
                    appliedRaw = trimmed
                    errorMessage = null
                }
                is CouponPreview.Err -> {
                    quote = null
                    appliedRaw = ""
                    errorMessage = result.message
                }
            }
        } finally {
            busy = false
        }
    }
}

/** Dart adds `couponCode` only after preview stored a quote. */
fun couponCheckoutField(state: BuyerCouponState): Pair<String, String>? {
    val code = state.checkoutCode ?: return null
    return CouponEndpoints.CHECKOUT_FIELD to code
}

private sealed interface CouponPreview {
    data class Ok(val quote: CouponQuote) : CouponPreview
    data class Err(val message: String) : CouponPreview
}

private fun previewCoupon(code: String): CouponPreview {
    val conn = URL(CouponEndpoints.BASE + CouponEndpoints.PREVIEW).openConnection() as HttpURLConnection
    return try {
        conn.requestMethod = "POST"
        conn.connectTimeout = 20_000
        conn.readTimeout = 20_000
        conn.doOutput = true
        conn.setRequestProperty("Accept", "application/json")
        conn.setRequestProperty("Content-Type", "application/json")
        val token = BuyerSession.token
        if (!token.isNullOrEmpty()) conn.setRequestProperty("Authorization", "Bearer $token")
        conn.outputStream.use { it.write(JSONObject().put("code", code).toString().toByteArray(Charsets.UTF_8)) }
        val status = conn.responseCode
        val stream = if (status in 200..299) conn.inputStream else conn.errorStream
        val text = stream?.bufferedReader(Charsets.UTF_8)?.use { it.readText() }.orEmpty()
        val json = if (text.isBlank()) null else runCatching { JSONObject(text) }.getOrNull()
        if (status == 401 || status == 403) return CouponPreview.Err(copy("err_unauthorized"))
        if (status !in 200..299) return CouponPreview.Err(messageFor(json))
        if (json != null && json.has("ok") && !json.isNull("ok") && !json.optBoolean("ok", true)) {
            return CouponPreview.Err(messageFor(json))
        }
        val quote = parseQuote(json) ?: return CouponPreview.Err(copy("err_generic"))
        CouponPreview.Ok(quote)
    } catch (_: SocketTimeoutException) {
        CouponPreview.Err(copy("err_timeout"))
    } catch (_: java.io.IOException) {
        CouponPreview.Err(copy("err_network"))
    } finally {
        conn.disconnect()
    }
}

private fun messageFor(json: JSONObject?): String {
    if (json == null) return copy("err_generic")
    val key = text(json, "errorKey").ifBlank { text(json, "error_key") }
    return if (key.isBlank()) copy("err_generic") else copy(key)
}

private fun parseQuote(json: JSONObject?): CouponQuote? {
    if (json == null) return null
    val couponId = text(json, "couponId")
    val code = text(json, "code")
    if (couponId.isBlank() || code.isBlank()) return null
    val discount = longValue(json, "discountIqd") ?: return null
    val subtotal = longValue(json, "subtotalIqd") ?: return null
    val total = longValue(json, "totalIqd") ?: return null
    val rawType = text(json, "type").uppercase(Locale.US)
    return CouponQuote(
        couponId = couponId,
        code = code,
        type = if (rawType == "PERCENT") "PERCENT" else "FIXED_IQD",
        value = doubleValue(json, "value"),
        discountIqd = discount,
        subtotalIqd = subtotal,
        totalIqd = total,
    )
}

private fun text(json: JSONObject, key: String): String {
    val value = json.optString(key).trim()
    return if (value.isEmpty() || value == "null") "" else value
}

private fun longValue(json: JSONObject, key: String): Long? {
    if (!json.has(key) || json.isNull(key)) return null
    return when (val raw = json.opt(key)) {
        is Number -> raw.toLong()
        is String -> raw.toLongOrNull()
        else -> null
    }
}

private fun doubleValue(json: JSONObject, key: String): Double {
    if (!json.has(key) || json.isNull(key)) return 0.0
    return when (val raw = json.opt(key)) {
        is Number -> raw.toDouble()
        is String -> raw.toDoubleOrNull() ?: 0.0
        else -> 0.0
    }
}

private fun iqdDigits(value: Long): String =
    NumberFormat.getIntegerInstance(Locale.US).format(value)

@Composable
fun CouponsScreen(onBack: () -> Unit) {
    val state = remember { BuyerCouponState() }
    CouponForm(state = state, onBack = onBack)
}

@Composable
fun CouponForm(state: BuyerCouponState, onBack: (() -> Unit)? = null) {
    val scope = rememberCoroutineScope()
    val view = LocalView.current
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (pressed && !state.busy) 0.94f else 1f,
        animationSpec = tween(durationMillis = 220, easing = EaseOutCubic),
        label = "couponApply",
    )
    Column(
        Modifier
            .fillMaxSize()
            .background(Canvas)
            .verticalScroll(rememberScrollState())
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        if (onBack != null) {
            TextLine(copy("back"), 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onBack))
        }
        TextLine(copy("coupon_code"), 16, Ink, FontWeight.Bold)
        BasicTextField(
            value = state.code,
            onValueChange = state::edit,
            singleLine = true,
            textStyle = TextStyle(color = Ink, fontSize = 16.sp, fontWeight = FontWeight.SemiBold),
            cursorBrush = SolidColor(Ocean),
            keyboardOptions = KeyboardOptions(
                capitalization = KeyboardCapitalization.None,
                imeAction = ImeAction.Done,
            ),
            keyboardActions = KeyboardActions(onDone = {
                if (!state.busy) {
                    view.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
                    scope.launch { state.apply() }
                }
            }),
            modifier = Modifier
                .fillMaxWidth()
                .shadow(2.dp, RoundedCornerShape(12.dp))
                .background(Color.White, RoundedCornerShape(12.dp))
                .padding(12.dp),
            decorationBox = { inner ->
                Box(Modifier.fillMaxWidth()) {
                    if (state.code.isEmpty()) {
                        TextLine(copy("coupon_hint"), 16, Muted, FontWeight.Medium)
                    }
                    inner()
                }
            },
        )
        val error = state.errorMessage
        if (error != null) {
            TextLine(error, 12, Danger, FontWeight.Medium)
        }
        if (state.busy && state.quote == null) {
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(88.dp)
                    .clip(RoundedCornerShape(16.dp))
                    .background(Shimmer),
            )
        }
        val quote = state.quote
        if (quote != null) {
            QuoteCard(quote, clearEnabled = !state.busy, onClear = state::clear)
        } else if (error == null && !state.busy) {
            TextLine(copy("coupon_empty"), 13, Muted, FontWeight.Medium)
        }
        val label = when {
            state.busy -> "…"
            error != null -> copy("retry")
            else -> copy("coupon_apply")
        }
        Box(
            Modifier
                .fillMaxWidth()
                .scale(scale)
                .clip(RoundedCornerShape(24.dp))
                .background(Ocean.copy(alpha = if (state.busy) 0.45f else 1f))
                .clickable(
                    interactionSource = interaction,
                    indication = null,
                    enabled = !state.busy,
                    onClick = {
                        view.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
                        scope.launch { state.apply() }
                    },
                )
                .padding(vertical = 12.dp),
            contentAlignment = Alignment.Center,
        ) {
            TextLine(label, 16, Color.White, FontWeight.SemiBold)
        }
    }
}

@Composable
private fun QuoteCard(quote: CouponQuote, clearEnabled: Boolean, onClear: () -> Unit) {
    Column(
        Modifier
            .fillMaxWidth()
            .shadow(2.dp, RoundedCornerShape(16.dp))
            .background(Color.White, RoundedCornerShape(16.dp))
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            TextLine(
                copy("coupon_applied"),
                15,
                Success,
                FontWeight.Bold,
                Modifier.weight(1f),
            )
            TextLine(
                copy("coupon_clear"),
                15,
                Ocean.copy(alpha = if (clearEnabled) 1f else 0.4f),
                FontWeight.Bold,
                Modifier.clickable(enabled = clearEnabled, onClick = onClear),
            )
        }
        BasicText(
            text = quote.code,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            style = TextStyle(
                color = Ink,
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold,
                fontFamily = FontFamily.Monospace,
            ),
        )
        if (quote.discountIqd > 0) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                TextLine(copy("you_save"), 13, Warning, FontWeight.Bold, Modifier.weight(1f))
                TextLine("${iqdDigits(quote.discountIqd)} IQD", 13, Warning, FontWeight.Bold, tabular = true)
            }
        }
        TextLine("کۆی نوێ: ${iqdDigits(quote.totalIqd)} IQD", 16, Ink, FontWeight.Bold, tabular = true)
    }
}
