package com.lanicenter.app.features.returns

import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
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
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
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
import com.lanicenter.app.ApiBase
import com.lanicenter.app.BuyerSession
import com.lanicenter.app.Ocean
import com.lanicenter.app.TextLine
import com.lanicenter.app.getResult
import com.lanicenter.app.postResult
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.IOException
import java.net.SocketTimeoutException
import java.util.Locale

/**
 * Buyer return request from CartService.requestReturn and OrderDetailScreen._return.
 *
 * GET  /api/storefront/orders/{id}
 * POST /api/storefront/orders/{id}/return   {"reason": string}
 *
 * The Dart buyer app has no refund endpoint. Payment gateway /return URLs are not refunds.
 */
private val Canvas = Color(0xFFF2F2F7)
private val Ink = Color(0xFF1C1C1E)
private val Muted = Color(0xFF6B7280)

private enum class ReturnPhase { Loading, Ready, Failed }

data class ReturnOrder(
    val id: String,
    val status: String,
    val serverCanReturn: Boolean,
    val returnReason: String,
) {
    val returned: Boolean get() = status.equals("RETURNED", ignoreCase = true)

    /** Dart: canReturn == true or status DELIVERED, and not already returned. */
    val mayRequest: Boolean
        get() = (serverCanReturn || status.equals("DELIVERED", ignoreCase = true)) && !returned
}

data class ReturnReceipt(
    val id: String,
    val status: String,
)

class ReturnsCallError(message: String) : Exception(message)

object ReturnsApi {
    fun load(id: String): ReturnOrder {
        val clean = id.trim()
        if (clean.isEmpty()) throw ReturnsCallError(copy("err_order_not_found"))
        val body = call("GET", clean, "", null)
        val order = body.optJSONObject("order") ?: body
        val status = order.optString("status").trim()
        val parsedId = order.optString("id").trim().ifBlank { clean }
        if (status.isEmpty() && parsedId.isEmpty()) throw ReturnsCallError(copy("err_generic"))
        val reason = order.optString("returnReason").trim().let { if (it == "null") "" else it }
        return ReturnOrder(
            id = parsedId,
            status = status,
            serverCanReturn = order.opt("canReturn") == true,
            returnReason = reason,
        )
    }

    fun request(id: String, reason: String): ReturnReceipt {
        val clean = id.trim()
        val why = reason.trim()
        if (clean.isEmpty()) throw ReturnsCallError(copy("err_order_not_found"))
        if (why.length < 3) throw ReturnsCallError(copy("err_return_reason"))
        val body = call("POST", clean, "return", JSONObject().put("reason", why))
        val status = body.optString("status").trim().ifBlank { "RETURNED" }
        val parsedId = body.optString("id").trim().ifBlank { clean }
        return ReturnReceipt(id = parsedId, status = status)
    }
}

@Composable
fun ReturnsScreen(orderId: String, onBack: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var phase by remember { mutableStateOf(ReturnPhase.Loading) }
    var order by remember { mutableStateOf<ReturnOrder?>(null) }
    var reason by remember { mutableStateOf("") }
    var note by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var sent by remember { mutableStateOf(false) }
    var storedLang by remember { mutableStateOf(BuyerSession.language) }
    val rtl = buyerRtl(storedLang)

    LaunchedEffect(orderId) {
        BuyerSession.load(context)
        storedLang = BuyerSession.language
        phase = ReturnPhase.Loading
        note = ""
        val result = withContext(Dispatchers.IO) { runCatching { ReturnsApi.load(orderId) } }
        result.onSuccess {
            order = it
            sent = it.returned
            phase = ReturnPhase.Ready
        }.onFailure {
            note = (it as? ReturnsCallError)?.message ?: copy("err_generic")
            phase = ReturnPhase.Failed
        }
    }

    CompositionLocalProvider(LocalLayoutDirection provides if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr) {
        Column(
            Modifier
                .fillMaxSize()
                .background(Canvas)
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            TextLine("گەڕانەوە", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onBack))
            when (phase) {
                ReturnPhase.Loading -> Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    repeat(3) {
                        Box(
                            Modifier
                                .fillMaxWidth()
                                .height(88.dp)
                                .clip(RoundedCornerShape(16.dp))
                                .background(Color.White),
                        )
                    }
                }
                ReturnPhase.Failed -> Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    TextLine(note.ifBlank { copy("err_order_not_found") }, 16, Ink, FontWeight.Medium)
                    TextLine(
                        copy("retry"),
                        16,
                        Color.White,
                        FontWeight.SemiBold,
                        Modifier
                            .clip(RoundedCornerShape(24.dp))
                            .background(Ocean)
                            .clickable {
                                scope.launch {
                                    phase = ReturnPhase.Loading
                                    note = ""
                                    val result = withContext(Dispatchers.IO) { runCatching { ReturnsApi.load(orderId) } }
                                    result.onSuccess {
                                        order = it
                                        sent = it.returned
                                        phase = ReturnPhase.Ready
                                    }.onFailure {
                                        note = (it as? ReturnsCallError)?.message ?: copy("err_generic")
                                        phase = ReturnPhase.Failed
                                    }
                                }
                            }
                            .padding(horizontal = 18.dp, vertical = 12.dp),
                        align = TextAlign.Center,
                    )
                }
                ReturnPhase.Ready -> {
                    val current = order
                    if (current == null) {
                        TextLine(copy("err_generic"), 16, Ink, FontWeight.Medium)
                    } else {
                        Column(
                            Modifier.verticalScroll(rememberScrollState()),
                            verticalArrangement = Arrangement.spacedBy(16.dp),
                        ) {
                            TextLine(statusLabel(current.status), 22, Ink, FontWeight.Bold)
                            TextLine(orderTitle(current.id), 16, Ink, FontWeight.Medium, tabular = true)
                            if (current.returned || sent) {
                                TextLine(copy("return_order_done"), 16, Muted, FontWeight.Medium)
                                if (current.returnReason.isNotBlank()) {
                                    TextLine(current.returnReason, 16, Ink, FontWeight.Medium)
                                }
                            } else if (current.mayRequest) {
                                TextLine(copy("return_order_confirm"), 16, Ink, FontWeight.Medium)
                                TextLine(copy("return_reason"), 14, Ink, FontWeight.SemiBold)
                                BasicTextField(
                                    value = reason,
                                    onValueChange = { reason = it },
                                    textStyle = TextStyle(fontSize = 16.sp, color = Ink),
                                    cursorBrush = SolidColor(Ocean),
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .heightIn(min = 88.dp)
                                        .clip(RoundedCornerShape(12.dp))
                                        .background(Color.White)
                                        .padding(12.dp),
                                )
                                if (note.isNotBlank()) TextLine(note, 16, Ink, FontWeight.Medium)
                                TextLine(
                                    if (busy) "…" else copy("return_order"),
                                    16,
                                    Color.White,
                                    FontWeight.SemiBold,
                                    Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(24.dp))
                                        .background(Ocean.copy(alpha = if (busy) 0.45f else 1f))
                                        .clickable(enabled = !busy) {
                                            if (busy) return@clickable
                                            val why = reason.trim()
                                            if (why.length < 3) {
                                                note = copy("err_return_reason")
                                                return@clickable
                                            }
                                            busy = true
                                            note = ""
                                            scope.launch {
                                                val result = withContext(Dispatchers.IO) {
                                                    runCatching { ReturnsApi.request(orderId, why) }
                                                }
                                                val receipt = result.getOrNull()
                                                if (receipt != null) {
                                                    order = current.copy(
                                                        status = receipt.status,
                                                        serverCanReturn = false,
                                                        returnReason = why,
                                                    )
                                                    val fresh = withContext(Dispatchers.IO) {
                                                        runCatching { ReturnsApi.load(orderId) }
                                                    }
                                                    fresh.getOrNull()?.let { order = it }
                                                    reason = ""
                                                    sent = true
                                                } else {
                                                    val error = result.exceptionOrNull()
                                                    note = (error as? ReturnsCallError)?.message ?: copy("err_generic")
                                                }
                                                busy = false
                                            }
                                        }
                                        .padding(vertical = 14.dp),
                                    align = TextAlign.Center,
                                )
                            } else {
                                TextLine(copy("err_order_return_blocked"), 16, Ink, FontWeight.Medium)
                            }
                            Spacer(Modifier.height(8.dp))
                        }
                    }
                }
            }
        }
    }
}

private fun buyerRtl(stored: String): Boolean {
    val code = stored.trim().lowercase(Locale.US)
    if (code == "en" || code == "kmr") return false
    if (code == "ckb" || code == "ar" || code == "bad" || code == "hac" || code == "ku") return true
    val lang = Locale.getDefault().language.lowercase(Locale.US)
    if (lang == "en") return false
    return lang == "ckb" || lang == "ar" || lang == "ku" || lang.isEmpty()
}

private fun statusLabel(status: String): String = when (status.trim().uppercase(Locale.US)) {
    "PENDING" -> copy("order_status_pending")
    "AWAITING_PAYMENT" -> copy("order_status_awaiting")
    "PROCESSING", "CONFIRMED", "PAID" -> copy("order_status_confirmed")
    "SHIPPED", "DISPATCHED", "OUT_FOR_DELIVERY" -> copy("order_status_shipped")
    "DELIVERED" -> copy("order_status_delivered")
    "RETURNED" -> copy("order_status_returned")
    "CANCELLED", "CANCELED", "FAILED" -> copy("order_status_cancelled")
    else -> copy("order_status_unknown")
}

private fun orderTitle(id: String): String {
    val raw = id.trim()
    val head = if (raw.length > 8) raw.substring(0, 8) else raw
    return "داواکاری \u2066${head.uppercase(Locale.US)}\u2069"
}

private fun copy(key: String): String = when (key) {
    "err_generic" -> "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
    "err_network" -> "کێشەی ھێڵی ئینتەرنێت ھەیە. تکایە دووبارە ھەوڵبدەرەوە."
    "err_timeout" -> "وەڵامەکە زۆر دواکەوت. دووبارە ھەوڵبدەرەوە."
    "err_unauthorized" -> "تکایە دووبارە بچۆ ژوورەوە."
    "err_order_return_blocked" -> "گەڕاندنەوە تەنھا بۆ ئەو داواکارییانەیە کە گەیشتوون"
    "err_return_reason" -> "تکایە ھۆکارێکی کورت بنووسە"
    "err_order_not_found" -> "داواکارییەکە نەھاتەوە"
    "order_status_awaiting" -> "چاوەڕوانی پارەدان"
    "order_status_cancelled" -> "ھەڵوەشاوەتەوە"
    "order_status_confirmed" -> "پشتڕاستکراوە"
    "order_status_delivered" -> "گەیشتووە"
    "order_status_pending" -> "چاوەڕوانکراو"
    "order_status_returned" -> "داوای گەڕاندنەوە کراوە"
    "order_status_shipped" -> "نێردراوە"
    "order_status_unknown" -> "نوێکردنەوەی دۆخ"
    "return_order" -> "داوای گەڕاندنەوە"
    "return_order_confirm" -> "دەتەوێت داوای گەڕاندنەوە بۆ ئەم داواکارییە گەیشتووە بکەیت؟"
    "return_order_done" -> "داوای گەڕاندنەوە نێردرا، فرۆشگا بەم زووانە پەیوەندیت پێوە دەکات"
    "return_reason" -> "ھۆکاری گەڕاندنەوە چییە؟"
    "retry" -> "دووبارە ھەوڵبدەرەوە"
    else -> "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
}

private fun call(method: String, id: String, action: String, json: JSONObject?): JSONObject {
    try {
        val suffix = if (action.isEmpty()) "" else "/$action"
        val url = "$ApiBase/api/storefront/orders/${Uri.encode(id)}$suffix"
        val http = if (method == "POST" && json != null) postResult(url, json) else getResult(url)
        val body = http.body as? JSONObject
        if (http.code !in 200..299 || body == null) throw failure(http.code, body)
        return body
    } catch (error: ReturnsCallError) {
        throw error
    } catch (_: SocketTimeoutException) {
        throw ReturnsCallError(copy("err_timeout"))
    } catch (_: IOException) {
        throw ReturnsCallError(copy("err_network"))
    }
}

private fun failure(status: Int, body: JSONObject?): ReturnsCallError {
    val key = body?.optString("errorKey")?.trim().orEmpty()
    if (key == "err_return_reason" || key == "err_order_return_blocked" || key == "err_unauthorized" || key == "err_order_not_found" || key == "err_generic" || key == "err_network" || key == "err_timeout") {
        return ReturnsCallError(copy(key))
    }
    if (status == 401 || status == 403) return ReturnsCallError(copy("err_unauthorized"))
    if (status == 404) return ReturnsCallError(copy("err_order_not_found"))
    if (status == 502 || status == 503 || status == 504 || status == 520 || status == 522 || status == 523 || status == 530) {
        return ReturnsCallError(copy("err_network"))
    }
    return ReturnsCallError(copy("err_generic"))
}
