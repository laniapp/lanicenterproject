package com.lanicenter.app.features.loyalty

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.Velocity
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.lanicenter.app.BuyerSession
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.net.ConnectException
import java.net.HttpURLConnection
import java.net.SocketException
import java.net.SocketTimeoutException
import java.net.URL
import java.net.URLEncoder
import java.net.UnknownHostException
import java.util.Locale

private val Ocean = Color(0xFF2563EB)
private val Canvas = Color(0xFFF2F2F7)
private val Ink = Color(0xFF1C1C1E)
private val Muted = Color(0xFF3C3C43)
private const val ApiBase = "http://127.0.0.1:3010"

private const val PATH_LOYALTY = "api/storefront/loyalty"
private const val PATH_EARN = "api/storefront/loyalty/earn-preview"
private const val PATH_CART = "api/storefront/cart"

private data class LoyaltyAccount(val points: Int, val tier: String)

private sealed interface LoyaltyPhase {
    data object Loading : LoyaltyPhase
    data class SignedOut(val message: String) : LoyaltyPhase
    data class Failed(val message: String) : LoyaltyPhase
    data object Ready : LoyaltyPhase
}

@Composable
fun LoyaltyScreen(onBack: () -> Unit, onSignIn: () -> Unit) {
    val context = LocalContext.current
    val rtl = loyaltyRtl()
    CompositionLocalProvider(LocalLayoutDirection provides if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr) {
        var phase by remember { mutableStateOf<LoyaltyPhase>(LoyaltyPhase.Loading) }
        var account by remember { mutableStateOf(LoyaltyAccount(0, "BRONZE")) }
        var pointsPreview by remember { mutableIntStateOf(0) }
        var refreshing by remember { mutableStateOf(false) }
        val reload = remember { mutableIntStateOf(0) }
        val pull = remember { mutableFloatStateOf(0f) }
        val refreshingFlag = remember { mutableStateOf(false) }
        val scroll = rememberScrollState()
        val connection = remember(scroll, pull, reload, refreshingFlag) {
            object : NestedScrollConnection {
                override fun onPreScroll(available: Offset, source: NestedScrollSource): Offset {
                    if (available.y < 0f && pull.floatValue > 0f) {
                        val eat = available.y.coerceAtLeast(-pull.floatValue)
                        pull.floatValue += eat
                        return Offset(0f, eat)
                    }
                    return Offset.Zero
                }

                override fun onPostScroll(consumed: Offset, available: Offset, source: NestedScrollSource): Offset {
                    if (source == NestedScrollSource.UserInput && available.y > 0f && scroll.value == 0) {
                        pull.floatValue = (pull.floatValue + available.y * 0.5f).coerceAtMost(160f)
                        return Offset(0f, available.y)
                    }
                    return Offset.Zero
                }

                override suspend fun onPreFling(available: Velocity): Velocity {
                    val fire = pull.floatValue > 88f
                    pull.floatValue = 0f
                    if (fire && !refreshingFlag.value) reload.intValue += 1
                    return Velocity.Zero
                }
            }
        }
        val owner = LocalLifecycleOwner.current
        val skipResume = remember { mutableIntStateOf(1) }
        DisposableEffect(owner) {
            val observer = LifecycleEventObserver { _, event ->
                if (event == Lifecycle.Event.ON_RESUME) {
                    if (skipResume.intValue > 0) skipResume.intValue -= 1
                    else if (!refreshingFlag.value) reload.intValue += 1
                }
            }
            owner.lifecycle.addObserver(observer)
            onDispose { owner.lifecycle.removeObserver(observer) }
        }
        LaunchedEffect(reload.intValue) {
            val ticket = reload.intValue
            BuyerSession.load(context)
            refreshing = true
            refreshingFlag.value = true
            if (phase !is LoyaltyPhase.Ready) phase = LoyaltyPhase.Loading
            try {
                if (BuyerSession.token.isNullOrEmpty()) {
                    phase = LoyaltyPhase.SignedOut(LoyaltyCopy.auth)
                    return@LaunchedEffect
                }
                val outcome = withContext(Dispatchers.IO) {
                    val total = cartSubtotal()
                    coroutineScope {
                        val loyalty = async { loyaltyGet(PATH_LOYALTY) }
                        val earn = async {
                            loyaltyGet(PATH_EARN, mapOf("cartTotal" to formatCart(total)))
                        }
                        loyalty.await() to earn.await()
                    }
                }
                val (loyalty, earn) = outcome
                when {
                    loyalty.code == 401 || loyalty.code == 403 || earn.code == 401 || earn.code == 403 ->
                        phase = LoyaltyPhase.SignedOut(LoyaltyCopy.unauthorized)
                    loyalty.code !in 200..299 -> phase = LoyaltyPhase.Failed(explain(loyalty))
                    earn.code !in 200..299 -> phase = LoyaltyPhase.Failed(explain(earn))
                    else -> {
                        account = parseAccount(loyalty.body)
                        pointsPreview = parsePreview(earn.body)
                        phase = LoyaltyPhase.Ready
                    }
                }
            } finally {
                if (reload.intValue == ticket) {
                    refreshing = false
                    refreshingFlag.value = false
                }
            }
        }
        Column(Modifier.fillMaxSize().background(Canvas)) {
            Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp)) {
                BasicText(
                    text = "گەڕان",
                    modifier = Modifier.align(Alignment.CenterStart).clickable(onClick = onBack),
                    style = TextStyle(color = Ocean, fontSize = 16.sp, fontWeight = FontWeight.SemiBold),
                )
                BasicText(
                    text = LoyaltyCopy.title,
                    modifier = Modifier.align(Alignment.Center),
                    style = TextStyle(color = Ink, fontSize = 17.sp, fontWeight = FontWeight.SemiBold),
                )
            }
            if (refreshing && phase is LoyaltyPhase.Ready) {
                Box(Modifier.fillMaxWidth().height(3.dp).background(Ocean))
            }
            val pullDp = with(LocalDensity.current) { pull.floatValue.toDp() }
            Column(
                Modifier
                    .weight(1f)
                    .fillMaxWidth()
                    .nestedScroll(connection)
                    .verticalScroll(scroll)
                    .padding(16.dp),
            ) {
                if (pullDp > 0.dp) Spacer(Modifier.height(pullDp))
                when (val current = phase) {
                    LoyaltyPhase.Loading -> LoyaltySkeleton()
                    is LoyaltyPhase.SignedOut -> LoyaltyMessage(current.message, LoyaltyCopy.signIn, onSignIn)
                    is LoyaltyPhase.Failed -> LoyaltyMessage(current.message, LoyaltyCopy.retry) {
                        if (!refreshingFlag.value) reload.intValue += 1
                    }
                    LoyaltyPhase.Ready -> LoyaltyReady(account, pointsPreview)
                }
            }
        }
    }
}

@Composable
private fun LoyaltyReady(account: LoyaltyAccount, pointsPreview: Int) {
    Column(Modifier.fillMaxWidth()) {
        BasicText(
            text = LoyaltyCopy.tier(account.tier),
            modifier = Modifier.fillMaxWidth(),
            style = TextStyle(color = Ink, fontSize = 22.sp, fontWeight = FontWeight.ExtraBold),
        )
        Spacer(Modifier.height(8.dp))
        BasicText(
            text = LoyaltyCopy.points(account.points),
            modifier = Modifier.fillMaxWidth(),
            style = TextStyle(
                color = Muted,
                fontSize = 16.sp,
                fontWeight = FontWeight.Normal,
                fontFeatureSettings = "tnum",
            ),
        )
        if (account.points <= 0) {
            Spacer(Modifier.height(16.dp))
            Column(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(16.dp))
                    .background(Color.White)
                    .padding(14.dp),
            ) {
                BasicText(
                    text = LoyaltyCopy.howTitle,
                    modifier = Modifier.fillMaxWidth(),
                    style = TextStyle(color = Ink, fontSize = 15.sp, fontWeight = FontWeight.ExtraBold),
                )
                Spacer(Modifier.height(8.dp))
                BasicText(
                    text = LoyaltyCopy.howBody,
                    modifier = Modifier.fillMaxWidth(),
                    style = TextStyle(color = Muted, fontSize = 13.5.sp, fontWeight = FontWeight.Normal, lineHeight = 20.sp),
                )
            }
        }
        Spacer(Modifier.height(16.dp))
        Column(
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(16.dp))
                .background(Color.White)
                .padding(16.dp),
        ) {
            BasicText(
                text = LoyaltyCopy.earnTitle,
                modifier = Modifier.fillMaxWidth(),
                style = TextStyle(color = Ink, fontSize = 16.sp, fontWeight = FontWeight.SemiBold),
            )
            Spacer(Modifier.height(4.dp))
            BasicText(
                text = LoyaltyCopy.earnPoints(pointsPreview),
                modifier = Modifier.fillMaxWidth(),
                style = TextStyle(
                    color = Muted,
                    fontSize = 14.sp,
                    fontWeight = FontWeight.Normal,
                    fontFeatureSettings = "tnum",
                ),
            )
        }
        Spacer(Modifier.height(12.dp))
        BasicText(
            text = LoyaltyCopy.hint,
            modifier = Modifier.fillMaxWidth(),
            style = TextStyle(color = Muted, fontSize = 16.sp, fontWeight = FontWeight.Normal, lineHeight = 22.sp),
        )
    }
}

@Composable
private fun LoyaltyMessage(message: String, action: String, onClick: () -> Unit) {
    Column(
        Modifier.fillMaxWidth().padding(top = 48.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        BasicText(
            text = message,
            modifier = Modifier.fillMaxWidth(),
            style = TextStyle(
                color = Muted,
                fontSize = 16.sp,
                fontWeight = FontWeight.Medium,
                textAlign = TextAlign.Center,
            ),
        )
        BasicText(
            text = action,
            modifier = Modifier
                .clip(RoundedCornerShape(24.dp))
                .background(Ocean)
                .clickable(onClick = onClick)
                .padding(horizontal = 18.dp, vertical = 12.dp),
            style = TextStyle(color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.SemiBold),
        )
    }
}

@Composable
private fun LoyaltySkeleton() {
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Box(Modifier.fillMaxWidth().height(28.dp).clip(RoundedCornerShape(8.dp)).background(Color.White))
        Box(Modifier.fillMaxWidth(0.46f).height(18.dp).clip(RoundedCornerShape(8.dp)).background(Color.White))
        Box(Modifier.fillMaxWidth().height(88.dp).clip(RoundedCornerShape(16.dp)).background(Color.White))
        Box(Modifier.fillMaxWidth().height(72.dp).clip(RoundedCornerShape(16.dp)).background(Color.White))
    }
}

private object LoyaltyCopy {
    const val title = "خەڵاتی Lani"
    const val auth = "بچۆ ژوورەوە بۆ خەڵات"
    const val signIn = "چوونەژوورەوە"
    const val retry = "دووبارە ھەوڵبدەرەوە"
    const val earnTitle = "خاڵ لەسەر ئەم سەبەتە"
    const val hint = "خاڵ لە دوای تەواوبوونی داواکاری. ئاستەکان ڕێژەی باشتر دەکەنەوە."
    const val howTitle = "چۆن خاڵ بەدەست بھێنیت"
    const val howBody = "دوای تەواوبوونی داواکاری خاڵ وەردەگریت. ئاستی بەرزتر ڕێژەی باشتر دەدات. خاڵەکان دوای سەرکەوتنی پارەدان دەردەکەون."
    const val unauthorized = "تکایە دووبارە بچۆ ژوورەوە."
    const val generic = "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
    const val network = "کێشەی ھێڵی ئینتەرنێت ھەیە. تکایە دووبارە ھەوڵبدەرەوە."
    const val timeout = "وەڵامەکە زۆر دواکەوت. دووبارە ھەوڵبدەرەوە."

    fun points(value: Int) = "$value خاڵ"
    fun earnPoints(value: Int) = "نزیکەی $value خاڵ"

    fun tier(raw: String): String {
        val label = when (raw.lowercase(Locale.US)) {
            "bronze" -> "برۆنز"
            "silver" -> "زیو"
            "gold" -> "زێڕ"
            "platinum" -> "پلاتین"
            else -> raw.ifBlank { "BRONZE" }
        }
        return "ئاست: $label"
    }
}

private data class LoyaltyHttp(val code: Int, val body: JSONObject?, val error: Exception?)

private fun loyaltyRtl(): Boolean {
    val lang = Locale.getDefault().language.lowercase(Locale.US)
    if (lang == "en") return false
    return lang == "ckb" || lang == "ar" || lang == "ku" || lang.isEmpty()
}

private fun formatCart(value: Double): String {
    if (value.isNaN() || value.isInfinite() || value <= 0.0) return "0"
    val asLong = value.toLong()
    if (asLong.toDouble() == value && asLong >= 0) return asLong.toString()
    return String.format(Locale.US, "%.2f", value)
}

private fun cartSubtotal(): Double {
    val result = loyaltyGet(PATH_CART)
    if (result.code !in 200..299) return 0.0
    return subtotalOf(result.body)
}

private fun parseAccount(body: JSONObject?): LoyaltyAccount {
    val row = body?.optJSONObject("loyalty") ?: body
    val points = when {
        row == null -> 0
        row.has("points") && !row.isNull("points") -> intOf(row.opt("points"))
        row.has("balance") && !row.isNull("balance") -> intOf(row.opt("balance"))
        else -> 0
    }
    val tierRaw = row?.optString("tier", "")?.trim().orEmpty()
    val tier = if (tierRaw.isEmpty() || tierRaw == "null") "BRONZE" else tierRaw
    return LoyaltyAccount(points, tier)
}

private fun parsePreview(body: JSONObject?): Int {
    if (body == null || !body.has("pointsPreview") || body.isNull("pointsPreview")) return 0
    return intOf(body.opt("pointsPreview"))
}

private fun subtotalOf(body: JSONObject?): Double {
    if (body == null) return 0.0
    if (body.has("subtotal") && !body.isNull("subtotal")) {
        val raw = body.optDouble("subtotal", 0.0)
        return if (raw.isNaN()) 0.0 else raw.coerceAtLeast(0.0)
    }
    val items = body.optJSONArray("items") ?: return 0.0
    var sum = 0.0
    for (i in 0 until items.length()) {
        val line = items.optJSONObject(i) ?: continue
        sum += if (line.has("lineTotal") && !line.isNull("lineTotal")) {
            line.optDouble("lineTotal", 0.0)
        } else {
            val unit = if (line.has("unitPrice") && !line.isNull("unitPrice")) {
                line.optDouble("unitPrice", 0.0)
            } else {
                line.optDouble("price", 0.0)
            }
            unit * line.optDouble("quantity", 0.0)
        }
    }
    return if (sum.isNaN()) 0.0 else sum.coerceAtLeast(0.0)
}

private fun intOf(raw: Any?): Int {
    val number = when (raw) {
        is Number -> raw.toDouble()
        is String -> raw.trim().replace(",", "").toDoubleOrNull() ?: return 0
        else -> return 0
    }
    if (number.isNaN() || number.isInfinite()) return 0
    if (number >= Int.MAX_VALUE.toDouble()) return Int.MAX_VALUE
    if (number <= Int.MIN_VALUE.toDouble()) return Int.MIN_VALUE
    return number.toInt()
}

private fun explain(result: LoyaltyHttp): String {
    val key = result.body?.optString("errorKey")?.trim().orEmpty()
    when (key) {
        "err_network" -> return LoyaltyCopy.network
        "err_timeout" -> return LoyaltyCopy.timeout
        "err_unauthorized" -> return LoyaltyCopy.unauthorized
        "err_generic" -> return LoyaltyCopy.generic
    }
    if (result.code == 401 || result.code == 403) return LoyaltyCopy.unauthorized
    if (result.code == 502 || result.code == 503 || result.code == 504 || result.code == 520 || result.code == 522 || result.code == 523 || result.code == 530) {
        return LoyaltyCopy.network
    }
    return when (result.error) {
        is SocketTimeoutException -> LoyaltyCopy.timeout
        is UnknownHostException, is ConnectException, is SocketException -> LoyaltyCopy.network
        else -> LoyaltyCopy.generic
    }
}

private fun loyaltyGet(path: String, query: Map<String, String> = emptyMap()): LoyaltyHttp {
    return try {
        val sb = StringBuilder(ApiBase.trimEnd('/')).append('/').append(path.trim('/'))
        if (query.isNotEmpty()) {
            sb.append('?')
            var first = true
            for ((key, value) in query) {
                if (!first) sb.append('&')
                first = false
                sb.append(URLEncoder.encode(key, "UTF-8"))
                sb.append('=')
                sb.append(URLEncoder.encode(value, "UTF-8"))
            }
        }
        val conn = URL(sb.toString()).openConnection() as HttpURLConnection
        try {
            conn.requestMethod = "GET"
            conn.connectTimeout = 20000
            conn.readTimeout = 20000
            conn.setRequestProperty("Accept", "application/json")
            val token = BuyerSession.token
            if (!token.isNullOrEmpty()) conn.setRequestProperty("Authorization", "Bearer $token")
            val code = conn.responseCode
            val stream = if (code in 200..299) conn.inputStream else conn.errorStream
            val text = stream?.bufferedReader()?.use { it.readText() }.orEmpty()
            val json = if (text.isBlank()) null else runCatching { JSONObject(text) }.getOrNull()
            LoyaltyHttp(code, json, null)
        } finally {
            conn.disconnect()
        }
    } catch (error: CancellationException) {
        throw error
    } catch (error: Exception) {
        LoyaltyHttp(0, null, error)
    }
}
