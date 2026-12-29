package com.lanicenter.lanicenter_supplier

import android.view.HapticFeedbackConstants
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.Canvas
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.SocketTimeoutException
import java.net.URL
import java.net.URLEncoder
import java.nio.charset.StandardCharsets
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

// Supplier order thread. Same routes as lanicenter_supplier SellerApi.
// GET  /api/orders/{orderId}/messages
// POST /api/orders/{orderId}/messages   {"body": "<text>"}
// GET  /api/live?access_token=          SSE; refresh when the event is chat
// README missing

private enum class OrderChatPhase { Loading, Ready, Failed }

private enum class OrderChatLiveEnd { Stop, Opened, Failed }

private data class OrderChatFailure(
    val status: Int,
    val key: String,
    val serverMessage: String,
) : Exception()

private data class OrderChatMessage(
    val id: String,
    val senderType: String,
    val senderId: String,
    val body: String,
    val createdAt: String?,
) {
    val isStaff: Boolean get() = senderType == "SELLER_STAFF"
    val pending: Boolean get() = id.startsWith("pending-")
}

private class OrderChatHolder {
    var ticket: Int = 0
    var orderId: String = ""
    var token: String = ""
    var lang: String = "ckb"
    var deviceId: String = ""
    var baseUrl: String = OrderChatApi.PRODUCTION_ORIGIN
}

private object OrderChatJson {
    fun string(value: Any?): String {
        if (value == null || value == JSONObject.NULL) return ""
        return value.toString()
    }

    fun fromObject(obj: JSONObject): OrderChatMessage {
        return OrderChatMessage(
            id = field(obj, "id"),
            senderType = field(obj, "senderType"),
            senderId = field(obj, "senderId"),
            body = field(obj, "body"),
            createdAt = field(obj, "createdAt").ifEmpty { null },
        )
    }

    fun list(root: JSONObject): List<OrderChatMessage> {
        if (!root.has("messages") || root.isNull("messages")) return emptyList()
        val raw = root.get("messages")
        if (raw !is JSONArray) throw OrderChatFailure(200, "err_generic", "")
        val rows = ArrayList<OrderChatMessage>(raw.length())
        for (index in 0 until raw.length()) {
            val item = raw.optJSONObject(index) ?: continue
            rows.add(fromObject(item))
        }
        return rows
    }

    private fun field(obj: JSONObject, key: String): String {
        if (!obj.has(key) || obj.isNull(key)) return ""
        return string(obj.get(key))
    }
}

private object OrderChatLive {
    fun shouldReload(eventName: String, json: JSONObject, orderId: String): Boolean {
        if (kind(eventName, json) != "chat") return false
        val target = orderIdOf(json)
        val wanted = orderId.trim()
        return target.isNotEmpty() && target == wanted
    }

    fun kind(eventName: String, json: JSONObject): String {
        val name = eventName.trim()
        if (name.isNotEmpty() && name != "message") return name
        val inner = OrderChatJson.string(if (json.isNull("type")) null else json.opt("type")).trim()
        return inner.ifEmpty { name }
    }

    fun orderIdOf(json: JSONObject): String {
        val payload = json.optJSONObject("payload")
        if (payload != null) {
            val nested = field(payload, "orderId")
            if (nested.isNotEmpty()) return nested
            val alt = field(payload, "id")
            if (alt.isNotEmpty()) return alt
        }
        return field(json, "orderId")
    }

    private fun field(obj: JSONObject, key: String): String {
        if (!obj.has(key) || obj.isNull(key)) return ""
        return OrderChatJson.string(obj.get(key)).trim()
    }
}

private class OrderChatSse {
    var eventName: String = "message"
    private val buffer = StringBuilder()
    private var hasData = false

    fun feed(rawLine: String): Pair<String, String>? {
        val line = rawLine.removeSuffix("\r")
        if (line.startsWith(":")) return null
        if (line.startsWith("event:")) {
            eventName = line.substring(6).trim()
            return null
        }
        if (line.startsWith("data:")) {
            val chunk = line.substring(5).trim()
            if (hasData) buffer.append('\n')
            buffer.append(chunk)
            hasData = true
            return null
        }
        if (line.isNotEmpty() || !hasData) return null
        val name = eventName
        val body = buffer.toString().trim()
        eventName = "message"
        buffer.setLength(0)
        hasData = false
        return name to body
    }
}

private object OrderChatCopy {
    const val MISSING = "README missing"

    fun normalize(raw: String): String {
        return when (raw.lowercase().trim()) {
            "en" -> "en"
            "ar" -> "ar"
            "bad", "badini", "bahdini" -> "bad"
            else -> "ckb"
        }
    }

    fun isRtl(lang: String): Boolean = normalize(lang) != "en"

    fun text(key: String, lang: String): String = value(key, lang) ?: MISSING

    fun value(key: String, lang: String): String? {
        val code = normalize(lang)
        table[code]?.get(key)?.let { return it }
        if (code == "bad") table["ckb"]?.get(key)?.let { return it }
        if (code != "en") table["en"]?.get(key)?.let { return it }
        return null
    }

    fun softMin(key: String, fallback: String, lang: String): String {
        value(key, lang)?.let { return it }
        value(fallback, lang)?.let { return it }
        return MISSING
    }

    fun explain(failure: OrderChatFailure, lang: String): String {
        val server = failure.serverMessage.trim()
        val key = failure.key.trim()
        if (failure.status == 413 || server.lowercase().contains("too large")) {
            return text("err_payload_too_large", lang)
        }
        if (key.isNotEmpty()) {
            value(key, lang)?.let { return it }
            if (normalize(lang) != "en") return text("err_generic", lang)
            if (server.isNotEmpty()) return server
        }
        when (failure.status) {
            401 -> return text("err_unauthorized", lang)
            403 -> return text("err_forbidden", lang)
            404 -> return text("err_not_found", lang)
            502, 503, 504, 520, 522, 523, 530 -> return text("err_network", lang)
        }
        if (server.isNotEmpty()) {
            if (looksTechnical(server)) return text("err_generic", lang)
            if (normalize(lang) != "en" && asciiSentence.matches(server)) return text("err_generic", lang)
            return server
        }
        return text("err_generic", lang)
    }

    private fun looksTechnical(message: String): Boolean {
        val lower = message.lowercase()
        if (
            lower.contains("dioexception") ||
            lower.contains("socketexception") ||
            lower.contains("httpexception") ||
            lower.contains("xmlhttprequest") ||
            lower.contains("<html")
        ) {
            return true
        }
        return message.trim().lowercase() == "not found"
    }

    private val asciiSentence = Regex("^[A-Za-z0-9 ,.\\-_/]+$")

    private val table: Map<String, Map<String, String>> = mapOf(
        "en" to mapOf(
            "chat" to "Chat",
            "chat_empty" to "No messages yet. Say hello to the buyer.",
            "empty" to "Nothing here yet",
            "customer" to "Customer",
            "type_message" to "Type a message",
            "retry" to "Retry",
            "send" to "Send",
            "no_access" to "You do not have access to this section.",
            "err_generic" to "Something went wrong. Try again.",
            "err_network" to "Network problem. Please try again.",
            "err_timeout" to "The server took too long. Please try again.",
            "err_unauthorized" to "Please sign in again.",
            "err_forbidden" to "You do not have permission for this action.",
            "err_not_found" to "This could not be found. Try again later.",
            "err_validation" to "Please check the form and try again.",
            "err_order_not_found_org" to "Order not found for your organization.",
            "err_payload_too_large" to "Image is too large for upload. Try a smaller photo or fewer images.",
            "err_device_banned" to "This device is blocked.",
        ),
        "ckb" to mapOf(
            "chat" to "گفتوگۆ",
            "chat_empty" to "ھێشتا نامە نییە. سڵاو بە کڕیار بڵێ.",
            "empty" to "ھیچ شتێک نییە",
            "customer" to "کڕیار",
            "type_message" to "نامە بنووسە",
            "retry" to "ھەوڵ بدەرەوە",
            "send" to "ناردن",
            "no_access" to "دەستت بەم بەشە ناگات.",
            "err_generic" to "ھەڵەیەک ڕوویدا. دووبارە ھەوڵ بدە.",
            "err_network" to "کێشەی تۆڕ. دووبارە ھەوڵبدە.",
            "err_timeout" to "سێرڤەر زۆر دواکەوت. دووبارە ھەوڵبدە.",
            "err_unauthorized" to "تکایە دووبارە بچۆ ژوورەوە.",
            "err_forbidden" to "دەسەڵاتت بۆ ئەم کردارە نییە.",
            "err_not_found" to "نەدۆزرایەوە. دواتر ھەوڵ بدە.",
            "err_validation" to "فۆرمەکە بپشکنە و دووبارە ھەوڵ بدە.",
            "err_order_not_found_org" to "داواکاری بۆ ڕێکخراوەکەت نەدۆزرایەوە.",
            "err_payload_too_large" to "وێنەکە زۆر گەورەیە. وێنەیەکی بچووکتر یان ژمارەیەکی کەمتر ھەڵبژێرە.",
            "err_device_banned" to "ئەم ئامێرە قەدەغە کراوە.",
        ),
        "bad" to mapOf(
            "chat" to "گفتوگۆ",
            "chat_empty" to "ھێشتا نامە نییە. سلاڤ بە کڕیار بڵێ.",
            "empty" to "ھیچ شتێک نییە",
            "customer" to "کڕیار",
            "type_message" to "نامە بنووسە",
            "retry" to "ھەوڵ بدەرەوە",
            "send" to "ھنارتن",
            "no_access" to "دەستت بەم بەشە ناگات.",
            "err_generic" to "ھەڵەیەک ڕوویدا. ژنوو ھەوڵ بدە.",
            "err_network" to "کێشەی تۆڕ. ژنوو ھەول بدە.",
            "err_timeout" to "سێرڤەر گەلەک درەنگ کەت. ژنوو ھەول بدە.",
            "err_unauthorized" to "ھیڤی دکەم ژنوو بچە ژوورێ.",
            "err_forbidden" to "دەسەڵاتت بو ئەڤ کردارە نییە.",
            "err_not_found" to "نەھاتە دیتن. پاشێ ھەوڵ بدە.",
            "err_validation" to "فۆرمێ بپشکنە و ژنوو ھەوڵ بدە.",
            "err_order_not_found_org" to "داخوازی بو ڕێکخراوا تە نەھاتە دیتن.",
            "err_payload_too_large" to "وێنێ زۆر گەورەیە. وێنەیەکی بچووکتر یان ژمارەیەکی کەمتر ھەلبژێرە.",
            "err_device_banned" to "ئەڤ ئامێرە ھاتییە قەدەغەکرن.",
        ),
        "ar" to mapOf(
            "chat" to "محادثة",
            "chat_empty" to "لا رسائل بعد. قل مرحباً للمشتري.",
            "empty" to "لا يوجد شيء بعد",
            "customer" to "العميل",
            "type_message" to "اكتب رسالة",
            "retry" to "إعادة المحاولة",
            "send" to "إرسال",
            "no_access" to "ليس لديك صلاحية لهذا القسم.",
            "err_generic" to "حدث خطأ. حاول مرة أخرى.",
            "err_network" to "مشكلة في الشبكة. حاول مرة أخرى.",
            "err_timeout" to "استغرق الخادم وقتاً طويلاً. حاول مرة أخرى.",
            "err_unauthorized" to "يرجى تسجيل الدخول مرة أخرى.",
            "err_forbidden" to "ليس لديك صلاحية لهذا الإجراء.",
            "err_not_found" to "تعذر العثور على هذا. حاول لاحقاً.",
            "err_validation" to "تحقق من النموذج وحاول مرة أخرى.",
            "err_order_not_found_org" to "الطلب غير موجود لمؤسستك.",
            "err_payload_too_large" to "الصورة كبيرة جداً للرفع. جرّب صورة أصغر أو عدداً أقل.",
            "err_device_banned" to "هذا الجهاز محظور.",
        ),
    )
}

private val ChatEmerald = Color(0xFF0F766E)
private val ChatInk = Color.Black
private val ChatMuted = Color(0x993C3C43)
private val ChatLine = Color(0x4A3C3C43)
private val ChatShimmer = Color(0xFFD8D8DE)
private val ChatShadow = Color(0x0A0F172A)

private object OrderChatApi {
    const val PRODUCTION_ORIGIN = "https://api.lanicenter.com"

    fun messagesPath(orderId: String): String {
        val encoded = URLEncoder.encode(orderId, StandardCharsets.UTF_8.name()).replace("+", "%20")
        return "/api/orders/$encoded/messages"
    }

    fun list(base: String, orderId: String, token: String, lang: String, deviceId: String): List<OrderChatMessage> {
        val json = request(
            method = "GET",
            base = base,
            path = messagesPath(orderId),
            body = null,
            token = token,
            lang = lang,
            deviceId = deviceId,
            accept = "application/json",
        )
        val root = json as? JSONObject ?: throw OrderChatFailure(200, "err_generic", "")
        return OrderChatJson.list(root)
    }

    fun post(base: String, orderId: String, body: String, token: String, lang: String, deviceId: String): OrderChatMessage {
        val payload = JSONObject().put("body", body)
        val json = request(
            method = "POST",
            base = base,
            path = messagesPath(orderId),
            body = payload,
            token = token,
            lang = lang,
            deviceId = deviceId,
            accept = "application/json",
        )
        val root = json as? JSONObject ?: throw OrderChatFailure(200, "err_generic", "")
        val nested = root.optJSONObject("message")
        return OrderChatJson.fromObject(nested ?: root)
    }

    suspend fun watch(
        base: String,
        token: String,
        lang: String,
        deviceId: String,
        onEvent: (String, JSONObject) -> Unit,
    ): OrderChatLiveEnd = withContext(Dispatchers.IO) {
        val origin = try {
            resolvedOrigin(base)
        } catch (_: OrderChatFailure) {
            return@withContext OrderChatLiveEnd.Failed
        }
        val encoded = URLEncoder.encode(token, StandardCharsets.UTF_8.name())
        val connection = (URL("$origin/api/live?access_token=$encoded").openConnection() as HttpURLConnection).apply {
            requestMethod = "GET"
            connectTimeout = 45_000
            readTimeout = 0
            useCaches = false
            setRequestProperty("Accept", "text/event-stream")
            setRequestProperty("Accept-Encoding", "identity")
            applyHeaders(this, lang, token, deviceId, jsonBody = false)
        }
        coroutineContext[Job]?.invokeOnCompletion { connection.disconnect() }
        try {
            val code = connection.responseCode
            if (code == 401 || code == 403) return@withContext OrderChatLiveEnd.Stop
            if (code != 200) return@withContext OrderChatLiveEnd.Failed
            val reader = BufferedReader(InputStreamReader(connection.inputStream, StandardCharsets.UTF_8))
            val parser = OrderChatSse()
            while (isActive) {
                val line = reader.readLine() ?: break
                val event = parser.feed(line) ?: continue
                val json = try {
                    JSONObject(event.second)
                } catch (_: Exception) {
                    continue
                }
                withContext(Dispatchers.Main) { onEvent(event.first, json) }
            }
            OrderChatLiveEnd.Opened
        } catch (error: CancellationException) {
            throw error
        } catch (_: SocketTimeoutException) {
            OrderChatLiveEnd.Failed
        } catch (_: Exception) {
            OrderChatLiveEnd.Failed
        } finally {
            connection.disconnect()
        }
    }

    private fun request(
        method: String,
        base: String,
        path: String,
        body: JSONObject?,
        token: String,
        lang: String,
        deviceId: String,
        accept: String,
    ): Any {
        val origin = resolvedOrigin(base)
        val connection = (URL(origin + path).openConnection() as HttpURLConnection).apply {
            requestMethod = method
            connectTimeout = 45_000
            readTimeout = 60_000
            useCaches = false
            doOutput = body != null
            setRequestProperty("Accept", accept)
            applyHeaders(this, lang, token, deviceId, jsonBody = body != null)
        }
        try {
            if (body != null) {
                connection.outputStream.use { it.write(body.toString().toByteArray(StandardCharsets.UTF_8)) }
            }
            val code = try {
                connection.responseCode
            } catch (_: SocketTimeoutException) {
                throw OrderChatFailure(0, "err_timeout", "")
            } catch (error: CancellationException) {
                throw error
            } catch (_: Exception) {
                throw OrderChatFailure(0, "err_network", "")
            }
            val stream = if (code in 200..299) connection.inputStream else connection.errorStream
            val text = stream?.bufferedReader(StandardCharsets.UTF_8)?.use { it.readText() }.orEmpty()
            if (code !in 200..299) throw decodedFailure(code, text)
            val trimmed = text.trim()
            if (trimmed.isEmpty()) return JSONObject()
            return when {
                trimmed.startsWith("{") -> JSONObject(trimmed)
                trimmed.startsWith("[") -> JSONArray(trimmed)
                else -> throw OrderChatFailure(code, "err_generic", "")
            }
        } finally {
            connection.disconnect()
        }
    }

    private fun applyHeaders(
        connection: HttpURLConnection,
        lang: String,
        token: String,
        deviceId: String,
        jsonBody: Boolean,
    ) {
        connection.setRequestProperty("Accept-Language", OrderChatCopy.normalize(lang))
        connection.setRequestProperty("X-Client", "lanicenter-supplier-flutter")
        connection.setRequestProperty("User-Agent", "LaniSupplier/1.0.47+52 (android)")
        val trimmed = token.trim()
        if (trimmed.isNotEmpty()) connection.setRequestProperty("Authorization", "Bearer $trimmed")
        val device = deviceId.trim()
        if (device.isNotEmpty()) connection.setRequestProperty("X-Device-Id", device)
        if (jsonBody) connection.setRequestProperty("Content-Type", "application/json")
    }

    private fun resolvedOrigin(raw: String): String {
        var value = raw.trim()
        if (value.isEmpty()) value = PRODUCTION_ORIGIN
        while (value.endsWith("/")) value = value.dropLast(1)
        val url = try {
            URL(value)
        } catch (_: Exception) {
            throw OrderChatFailure(0, "err_generic", "")
        }
        val scheme = url.protocol.lowercase()
        if ((scheme != "https" && scheme != "http") || url.host.isNullOrEmpty()) {
            throw OrderChatFailure(0, "err_generic", "")
        }
        return value
    }

    private fun decodedFailure(status: Int, text: String): OrderChatFailure {
        val trimmed = text.trim()
        if (trimmed.startsWith("{")) {
            val json = try {
                JSONObject(trimmed)
            } catch (_: Exception) {
                return OrderChatFailure(status, "", "")
            }
            val key = if (json.isNull("errorKey")) "" else OrderChatJson.string(json.opt("errorKey")).trim()
            val error = if (json.isNull("error")) "" else OrderChatJson.string(json.opt("error")).trim()
            val message = if (json.isNull("message")) "" else OrderChatJson.string(json.opt("message")).trim()
            return OrderChatFailure(status, key, error.ifEmpty { message })
        }
        if (trimmed.isNotEmpty() && !trimmed.contains("<")) {
            return OrderChatFailure(status, "", trimmed)
        }
        return OrderChatFailure(status, "", "")
    }
}

private fun merged(server: List<OrderChatMessage>, pending: List<OrderChatMessage>): List<OrderChatMessage> {
    if (pending.isEmpty()) return server
    val ids = server.map { it.id }.toSet()
    return server + pending.filter { it.id !in ids }
}

@Composable
fun OrderChat(
    orderId: String,
    token: String,
    lang: String = "ckb",
    deviceId: String = "",
    baseUrl: String = OrderChatApi.PRODUCTION_ORIGIN,
    modifier: Modifier = Modifier,
) {
    val langCode = OrderChatCopy.normalize(lang)
    CompositionLocalProvider(
        LocalLayoutDirection provides if (OrderChatCopy.isRtl(langCode)) LayoutDirection.Rtl else LayoutDirection.Ltr,
    ) {
        OrderChatPane(
            orderId = orderId,
            token = token,
            lang = lang,
            deviceId = deviceId,
            baseUrl = baseUrl,
            modifier = modifier,
        )
    }
}

@Composable
private fun OrderChatPane(
    orderId: String,
    token: String,
    lang: String,
    deviceId: String,
    baseUrl: String,
    modifier: Modifier,
) {
    val holder = remember { OrderChatHolder() }
    val scope = rememberCoroutineScope()
    val view = LocalView.current
    var server by remember { mutableStateOf<List<OrderChatMessage>>(emptyList()) }
    var pending by remember { mutableStateOf<List<OrderChatMessage>>(emptyList()) }
    var phase by remember { mutableStateOf(OrderChatPhase.Loading) }
    var failure by remember { mutableStateOf<OrderChatFailure?>(null) }
    var draft by remember { mutableStateOf("") }
    var sending by remember { mutableStateOf(false) }
    var sendFailure by remember { mutableStateOf<OrderChatFailure?>(null) }
    var generation by remember { mutableStateOf(0) }
    val langCode = OrderChatCopy.normalize(lang)

    suspend fun reload(ticket: Int, silent: Boolean) {
        if (holder.ticket != ticket) return
        generation += 1
        val gen = generation
        val keep = silent || server.isNotEmpty() || pending.isNotEmpty()
        if (!keep) {
            phase = OrderChatPhase.Loading
            failure = null
        }
        try {
            val rows = withContext(Dispatchers.IO) {
                OrderChatApi.list(holder.baseUrl, holder.orderId, holder.token, holder.lang, holder.deviceId)
            }
            if (holder.ticket != ticket || gen != generation) return
            server = rows
            phase = OrderChatPhase.Ready
            failure = null
        } catch (error: CancellationException) {
            throw error
        } catch (error: OrderChatFailure) {
            if (holder.ticket != ticket || gen != generation) return
            if (keep && phase == OrderChatPhase.Ready) {
                sendFailure = error
            } else {
                phase = OrderChatPhase.Failed
                failure = error
            }
        } catch (_: Exception) {
            if (holder.ticket != ticket || gen != generation) return
            val generic = OrderChatFailure(0, "err_generic", "")
            if (keep && phase == OrderChatPhase.Ready) {
                sendFailure = generic
            } else {
                phase = OrderChatPhase.Failed
                failure = generic
            }
        }
    }

    suspend fun watch(ticket: Int) {
        var attempt = 0
        while (holder.ticket == ticket) {
            val outcome = try {
                OrderChatApi.watch(holder.baseUrl, holder.token, holder.lang, holder.deviceId) { name, json ->
                    if (holder.ticket == ticket && OrderChatLive.shouldReload(name, json, holder.orderId)) {
                        scope.launch { reload(ticket, silent = true) }
                    }
                }
            } catch (error: CancellationException) {
                throw error
            } catch (_: Exception) {
                OrderChatLiveEnd.Failed
            }
            if (outcome == OrderChatLiveEnd.Stop || holder.ticket != ticket) return
            if (outcome == OrderChatLiveEnd.Opened) attempt = 0
            attempt = (attempt + 1).coerceAtMost(6)
            val seconds = (3 * (1 shl (attempt - 1).coerceAtMost(5))).coerceIn(3, 60)
            delay(seconds * 1000L)
        }
    }

    LaunchedEffect(orderId, token, lang, deviceId, baseUrl) {
        holder.ticket += 1
        val mine = holder.ticket
        holder.orderId = orderId.trim()
        holder.token = token
        holder.lang = OrderChatCopy.normalize(lang)
        holder.deviceId = deviceId
        holder.baseUrl = baseUrl
        pending = emptyList()
        sending = false
        sendFailure = null
        draft = ""
        server = emptyList()
        phase = OrderChatPhase.Loading
        failure = null
        coroutineScope {
            val live = launch { watch(mine) }
            reload(mine, silent = false)
            live.join()
        }
    }

    fun send() {
        val text = draft.trim()
        if (text.isEmpty() || sending) return
        view.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
        val optimistic = OrderChatMessage(
            id = "pending-${System.nanoTime() / 1000}",
            senderType = "SELLER_STAFF",
            senderId = "",
            body = text,
            createdAt = null,
        )
        pending = pending + optimistic
        sending = true
        draft = ""
        sendFailure = null
        val mine = holder.ticket
        scope.launch {
            try {
                withContext(Dispatchers.IO) {
                    OrderChatApi.post(holder.baseUrl, holder.orderId, text, holder.token, holder.lang, holder.deviceId)
                }
                pending = pending.filter { it.id != optimistic.id }
                sending = false
                reload(mine, silent = true)
            } catch (error: CancellationException) {
                throw error
            } catch (error: OrderChatFailure) {
                pending = pending.filter { it.id != optimistic.id }
                sendFailure = error
                sending = false
            } catch (_: Exception) {
                pending = pending.filter { it.id != optimistic.id }
                sendFailure = OrderChatFailure(0, "err_generic", "")
                sending = false
            }
        }
    }

    val thread = merged(server, pending)
    val canSend = !sending && draft.trim().isNotEmpty()
    Column(
        modifier
            .fillMaxWidth()
            .shadow(8.dp, RoundedCornerShape(16.dp), ambientColor = ChatShadow, spotColor = ChatShadow)
            .background(Color.White, RoundedCornerShape(16.dp))
            .padding(horizontal = 14.dp, vertical = 12.dp),
    ) {
        Text(
            OrderChatCopy.text("chat", langCode),
            color = ChatInk,
            fontSize = 16.sp,
            fontWeight = FontWeight.Bold,
            modifier = Modifier.padding(bottom = 8.dp),
        )
        Spacer(Modifier.height(8.dp))
        when (phase) {
            OrderChatPhase.Loading -> OrderChatSkeleton()
            OrderChatPhase.Failed -> OrderChatFailureBody(
                failure = failure,
                lang = langCode,
                onRetry = { scope.launch { reload(holder.ticket, silent = false) } },
            )
            OrderChatPhase.Ready -> {
                if (thread.isEmpty()) {
                    Text(
                        OrderChatCopy.softMin("chat_empty", "empty", langCode),
                        color = ChatMuted,
                        fontSize = 15.sp,
                        modifier = Modifier.padding(vertical = 12.dp),
                    )
                } else {
                    thread.forEach { message ->
                        key(message.id) {
                            OrderChatBubble(message, langCode)
                        }
                    }
                }
            }
        }
        sendFailure?.let { error ->
            Text(
                OrderChatCopy.explain(error, langCode),
                color = ChatMuted,
                fontSize = 13.sp,
                modifier = Modifier.padding(top = 8.dp),
            )
        }
        OrderChatComposer(
            draft = draft,
            hint = OrderChatCopy.text("type_message", langCode),
            sendLabel = OrderChatCopy.text("send", langCode),
            sending = sending,
            canSend = canSend,
            onDraft = { if (!sending) draft = it },
            onSend = { send() },
            modifier = Modifier.padding(top = 10.dp),
        )
    }
}

@Composable
private fun OrderChatSkeleton() {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.padding(vertical = 4.dp)) {
        repeat(3) { index ->
            Box(Modifier.fillMaxWidth()) {
                Box(
                    Modifier
                        .align(if (index == 0) Alignment.CenterStart else Alignment.CenterEnd)
                        .fillMaxWidth(if (index == 1) 0.55f else 0.86f)
                        .height(48.dp)
                        .clip(RoundedCornerShape(16.dp))
                        .background(ChatShimmer),
                )
            }
        }
    }
}

@Composable
private fun OrderChatFailureBody(
    failure: OrderChatFailure?,
    lang: String,
    onRetry: () -> Unit,
) {
    val denied = failure?.status == 403
    val message = if (denied) {
        OrderChatCopy.text("no_access", lang)
    } else {
        OrderChatCopy.explain(failure ?: OrderChatFailure(0, "err_generic", ""), lang)
    }
    Column(
        Modifier.fillMaxWidth().padding(vertical = 12.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text(message, color = ChatMuted, fontSize = 15.sp, textAlign = TextAlign.Center)
        if (!denied) {
            Button(
                onClick = onRetry,
                shape = RoundedCornerShape(16.dp),
                colors = ButtonDefaults.buttonColors(containerColor = ChatEmerald, contentColor = Color.White),
                contentPadding = PaddingValues(horizontal = 20.dp, vertical = 12.dp),
            ) {
                Text(OrderChatCopy.text("retry", lang), fontWeight = FontWeight.SemiBold)
            }
        }
    }
}

@Composable
private fun OrderChatBubble(message: OrderChatMessage, lang: String) {
    val mine = message.isStaff
    val shape = if (mine) {
        RoundedCornerShape(topStart = 16.dp, topEnd = 16.dp, bottomStart = 16.dp, bottomEnd = 4.dp)
    } else {
        RoundedCornerShape(topStart = 16.dp, topEnd = 16.dp, bottomStart = 4.dp, bottomEnd = 16.dp)
    }
    val shown by animateFloatAsState(
        targetValue = if (message.pending) 0.72f else 1f,
        animationSpec = tween(durationMillis = 200, easing = FastOutSlowInEasing),
    )
    BoxWithConstraints(Modifier.fillMaxWidth().padding(vertical = 5.dp).graphicsLayer { alpha = shown }) {
        Column(
            Modifier
                .align(if (mine) Alignment.CenterEnd else Alignment.CenterStart)
                .widthIn(max = maxWidth * 0.78f)
                .shadow(8.dp, shape, ambientColor = ChatShadow, spotColor = ChatShadow)
                .background(if (mine) ChatEmerald else Color.White, shape)
                .border(if (mine) 0.dp else 1.dp, if (mine) Color.Transparent else ChatLine, shape)
                .padding(horizontal = 14.dp, vertical = 10.dp),
            horizontalAlignment = if (mine) Alignment.End else Alignment.Start,
        ) {
            if (!mine) {
                Text(
                    OrderChatCopy.text("customer", lang),
                    color = ChatEmerald,
                    fontSize = 11.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.padding(bottom = 4.dp),
                )
            }
            Text(
                message.body,
                color = if (mine) Color.White else ChatInk,
                fontSize = 14.5.sp,
                lineHeight = 19.6.sp,
            )
        }
    }
}

@Composable
private fun OrderChatComposer(
    draft: String,
    hint: String,
    sendLabel: String,
    sending: Boolean,
    canSend: Boolean,
    onDraft: (String) -> Unit,
    onSend: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (pressed && canSend) 0.96f else 1f,
        animationSpec = tween(durationMillis = 150, easing = FastOutSlowInEasing),
    )
    Row(modifier.fillMaxWidth(), verticalAlignment = Alignment.Bottom) {
        BasicTextField(
            value = draft,
            onValueChange = onDraft,
            enabled = !sending,
            textStyle = TextStyle(color = ChatInk, fontSize = 16.sp, lineHeight = 22.sp),
            cursorBrush = SolidColor(ChatEmerald),
            maxLines = 4,
            modifier = Modifier
                .weight(1f)
                .defaultMinSize(minHeight = 48.dp)
                .shadow(8.dp, RoundedCornerShape(16.dp), ambientColor = ChatShadow, spotColor = ChatShadow)
                .background(Color.White, RoundedCornerShape(16.dp))
                .padding(horizontal = 12.dp, vertical = 10.dp),
            decorationBox = { inner ->
                Box {
                    if (draft.isEmpty()) {
                        Text(hint, color = ChatMuted, fontSize = 16.sp)
                    }
                    inner()
                }
            },
        )
        Spacer(Modifier.size(8.dp))
        Box(
            Modifier
                .size(48.dp)
                .graphicsLayer {
                    scaleX = scale
                    scaleY = scale
                }
                .clip(RoundedCornerShape(16.dp))
                .background(if (canSend) ChatEmerald else ChatEmerald.copy(alpha = 0.55f))
                .clickable(
                    interactionSource = interaction,
                    indication = null,
                    enabled = canSend,
                    onClickLabel = sendLabel,
                    onClick = onSend,
                ),
            contentAlignment = Alignment.Center,
        ) {
            if (sending) {
                CircularProgressIndicator(
                    modifier = Modifier.size(18.dp),
                    color = Color.White,
                    strokeWidth = 2.dp,
                )
            } else {
                Canvas(Modifier.size(20.dp)) {
                    val path = Path().apply {
                        moveTo(size.width * 0.10f, size.height * 0.50f)
                        lineTo(size.width * 0.90f, size.height * 0.14f)
                        lineTo(size.width * 0.62f, size.height * 0.88f)
                        close()
                    }
                    drawPath(path, Color.White)
                }
            }
        }
    }
}
