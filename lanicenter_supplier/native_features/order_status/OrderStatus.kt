package com.lanicenter.supplier

import java.net.HttpURLConnection
import java.net.ProtocolException
import java.net.SocketTimeoutException
import java.net.URI
import java.net.URL
import java.net.URLEncoder

/// Seller order status change.
/// Dart `SellerApi.updateOrderStatus` / `ApiConstants.orderStatus`:
/// PATCH /api/orders/{id}/status
/// Body always includes `status`. `note` and `trackingCode` are sent only when non-empty.
object OrderStatus {
    const val method: String = "PATCH"
    const val productionBase: String = "https://api.lanicenter.com"
    val sellerStatuses: List<String> = listOf(
        "PENDING",
        "AWAITING_PAYMENT",
        "PROCESSING",
        "DISPATCHED",
        "DELIVERED",
        "RETURNED",
        "FAILED",
    )

    data class Draft(
        val status: String,
        val note: String,
        val trackingCode: String,
    )

    enum class Tone(val foregroundARGB: Long, val backgroundAlpha: Double) {
        SUCCESS(0xFF059669, 0.10),
        WARNING(0xFFD97706, 0.10),
        DANGER(0xFFDC2626, 0.10),
        MUTED(0x993C3C43, 0.12),
    }

    class Failure(
        val key: String,
        val statusCode: Int? = null,
        val serverMessage: String? = null,
        val retryAfterSeconds: Int? = null,
        val retryable: Boolean = false,
    ) : Exception(key)

    /** List-row status painted before the save returns. Removed when the save fails. */
    class Overrides {
        private val lock = Any()
        private val values = LinkedHashMap<String, String>()

        fun displayed(orderId: String, serverStatus: String): String {
            synchronized(lock) {
                return values[orderId] ?: serverStatus
            }
        }

        fun paint(orderId: String, status: String) {
            synchronized(lock) {
                values[orderId] = status
            }
        }

        fun rollback(orderId: String) {
            synchronized(lock) {
                values.remove(orderId)
            }
        }
    }

    fun path(orderId: String): String = "/api/orders/$orderId/status"

    /** The status sheet stays closed until the signed-in staff phone is verified. */
    fun phoneAllowsChange(phoneVerified: Boolean): Boolean = phoneVerified

    fun showsTrackingField(selected: String): Boolean = selected == "DISPATCHED"

    /**
     * Null when the seller confirmed a sheet that changes nothing.
     * Tracking is taken from the field only for DISPATCHED. Other statuses keep the current code.
     */
    fun draft(
        currentStatus: String,
        currentTracking: String,
        selected: String,
        note: String,
        trackingField: String,
    ): Draft? {
        val trimmedNote = note.trim()
        val tracking = if (selected == "DISPATCHED") trackingField.trim() else currentTracking
        if (selected == currentStatus && tracking == currentTracking && trimmedNote.isEmpty()) {
            return null
        }
        return Draft(status = selected, note = trimmedNote, trackingCode = tracking)
    }

    fun body(status: String, note: String = "", trackingCode: String = ""): Map<String, String> {
        val payload = LinkedHashMap<String, String>()
        payload["status"] = status
        if (note.isNotEmpty()) payload["note"] = note
        if (trackingCode.isNotEmpty()) payload["trackingCode"] = trackingCode
        return payload
    }

    fun tone(status: String): Tone {
        return when (status.uppercase()) {
            "DELIVERED", "COMPLETED", "PAID" -> Tone.SUCCESS
            "PENDING", "PROCESSING", "CONFIRMED", "AWAITING_PAYMENT", "DISPATCHED", "SHIPPED", "OUT_FOR_DELIVERY" -> Tone.WARNING
            "FAILED", "RETURNED", "CANCELLED", "CANCELED" -> Tone.DANGER
            else -> Tone.MUTED
        }
    }

    fun text(key: String, lang: String = "en"): String {
        return labels[language(lang)]?.get(key) ?: key
    }

    /** Dart `statusLabel`. SHIPPED displays as DISPATCHED. CANCELED displays as CANCELLED. */
    fun label(status: String, lang: String = "en", translate: ((String) -> String)? = null): String {
        val upper = status.uppercase()
        val alias = when (upper) {
            "SHIPPED" -> "DISPATCHED"
            "CANCELED" -> "CANCELLED"
            else -> upper
        }
        val primary = "status_$alias"
        val secondary = "status_${alias.lowercase()}"
        val lookup = translate ?: { key -> text(key, lang) }
        val first = lookup(primary)
        if (first != primary) return first
        val second = lookup(secondary)
        if (second != secondary) return second
        return status
    }

    fun update(
        orderId: String,
        status: String,
        note: String = "",
        trackingCode: String = "",
        token: String,
        lang: String = "ckb",
        baseUrl: String = productionBase,
        deviceId: String = "",
    ) {
        val url = requestUrl(baseUrl, orderId)
        val bytes = encodeJson(body(status, note, trackingCode)).toByteArray(Charsets.UTF_8)
        var attempt = 0
        while (true) {
            try {
                send(url, bytes, token, lang, deviceId)
                return
            } catch (failure: Failure) {
                val limit = if (failure.statusCode == 429) 2 else 3
                if (!failure.retryable || attempt >= limit) throw failure
                val wait = waitMilliseconds(failure.statusCode, attempt, failure.retryAfterSeconds)
                attempt += 1
                sleep(wait)
            } catch (error: SocketTimeoutException) {
                if (attempt >= 3) throw Failure(key = "err_timeout", retryable = true)
                val wait = 450 * (attempt + 1)
                attempt += 1
                sleep(wait)
            } catch (_: Exception) {
                if (attempt >= 3) throw Failure(key = "err_network", retryable = true)
                val wait = 450 * (attempt + 1)
                attempt += 1
                sleep(wait)
            }
        }
    }

    /** Paints the new status, then PATCHes. Rolls the paint back when the request fails. */
    fun save(
        orderId: String,
        draft: Draft,
        token: String,
        lang: String = "ckb",
        baseUrl: String = productionBase,
        deviceId: String = "",
        paint: () -> Unit,
        rollback: () -> Unit,
    ) {
        paint()
        try {
            update(
                orderId = orderId,
                status = draft.status,
                note = draft.note,
                trackingCode = draft.trackingCode,
                token = token,
                lang = lang,
                baseUrl = baseUrl,
                deviceId = deviceId,
            )
        } catch (error: Exception) {
            rollback()
            throw error
        }
    }

    private fun language(lang: String): String {
        return when (lang.trim().lowercase()) {
            "ckb", "ku", "sorani" -> "ckb"
            "bad", "hac", "kmr-arab", "badini", "ku-badini" -> "bad"
            "ar", "ar-iq" -> "ar"
            else -> "en"
        }
    }

    private fun requestUrl(baseUrl: String, orderId: String): URL {
        val root = baseUrl.trim().trimEnd('/')
        val uri = try {
            URI(root)
        } catch (_: Exception) {
            throw Failure(key = "err_generic")
        }
        val scheme = uri.scheme?.lowercase()
        if ((scheme != "https" && scheme != "http") || uri.host.isNullOrEmpty()) {
            throw Failure(key = "err_generic")
        }
        val segment = URLEncoder.encode(orderId, "UTF-8").replace("+", "%20")
        return URI("$root/api/orders/$segment/status").toURL()
    }

    private fun send(url: URL, body: ByteArray, token: String, lang: String, deviceId: String) {
        val connection = url.openConnection() as HttpURLConnection
        try {
            forcePatch(connection)
            connection.connectTimeout = 45_000
            connection.readTimeout = 60_000
            connection.useCaches = false
            connection.doOutput = true
            connection.setRequestProperty("Accept", "application/json")
            connection.setRequestProperty("Content-Type", "application/json")
            val languageCode = lang.trim()
            connection.setRequestProperty("Accept-Language", languageCode.ifEmpty { "ckb" })
            connection.setRequestProperty("X-Client", "lanicenter-supplier-flutter")
            connection.setRequestProperty("User-Agent", "LaniSupplier/1.0.47+52 (android)")
            val bearer = token.trim()
            if (bearer.isNotEmpty()) {
                connection.setRequestProperty("Authorization", "Bearer $bearer")
            }
            val device = deviceId.trim()
            if (device.isNotEmpty()) {
                connection.setRequestProperty("X-Device-Id", device)
            }
            connection.setFixedLengthStreamingMode(body.size)
            connection.outputStream.use { it.write(body) }
            val code = connection.responseCode
            if (code in 200..299) return
            val retryAfter = connection.getHeaderField("Retry-After")?.trim()?.toIntOrNull()
            val payload = readBody(connection, code)
            throw httpFailure(code, payload, retryAfter)
        } catch (error: Failure) {
            throw error
        } catch (error: SocketTimeoutException) {
            throw error
        } catch (_: Exception) {
            throw Failure(key = "err_network", retryable = true)
        } finally {
            connection.disconnect()
        }
    }

    private fun forcePatch(connection: HttpURLConnection) {
        try {
            connection.requestMethod = method
            if (connection.requestMethod.equals(method, ignoreCase = true)) return
        } catch (_: ProtocolException) {
            // Java's HttpURLConnection allow-list has no PATCH.
        }
        try {
            connection.requestMethod = "POST"
            val field = HttpURLConnection::class.java.getDeclaredField("method")
            field.isAccessible = true
            field.set(connection, method)
            if (connection.requestMethod.equals(method, ignoreCase = true)) return
        } catch (_: Exception) {
            // The real PATCH verb is required. POST would miss the route.
        }
        throw Failure(key = "err_generic")
    }

    private fun readBody(connection: HttpURLConnection, code: Int): String {
        val stream = if (code in 200..299) connection.inputStream else connection.errorStream
        if (stream == null) return ""
        return stream.bufferedReader(Charsets.UTF_8).use { reader ->
            val out = StringBuilder()
            val buf = CharArray(4096)
            while (out.length < 65_536) {
                val count = reader.read(buf)
                if (count < 0) break
                val room = 65_536 - out.length
                out.append(buf, 0, minOf(count, room))
            }
            out.toString()
        }
    }

    private fun httpFailure(status: Int, body: String, retryAfter: Int?): Failure {
        val trimmed = body.trim()
        val messageField = when {
            trimmed.startsWith("{") -> jsonStringField(trimmed, "error") ?: jsonStringField(trimmed, "message")
            trimmed.startsWith("<") || trimmed.lowercase().contains("<html") -> null
            else -> trimmed
        }
        val message = cleanMessage(messageField)
        val seconds = if ((retryAfter ?: 0) > 0) retryAfter else null
        val retryable = status == 408 || status == 429 || status >= 500
        if (status == 413 || (message != null && message.lowercase().contains("too large"))) {
            return Failure("err_payload_too_large", status, message, seconds, retryable)
        }
        val key = if (trimmed.startsWith("{")) jsonStringField(trimmed, "errorKey")?.trim().orEmpty() else ""
        if (key.isNotEmpty()) {
            return Failure(key, status, message, seconds, retryable)
        }
        val fallback = when (status) {
            401 -> "err_unauthorized"
            403 -> "err_forbidden"
            404 -> "err_not_found"
            502, 503, 504, 520, 522, 523, 530 -> "err_network"
            else -> "err_generic"
        }
        return Failure(fallback, status, message, seconds, retryable)
    }

    private fun cleanMessage(raw: String?): String? {
        val text = raw?.trim().orEmpty()
        if (text.isEmpty()) return null
        val lower = text.lowercase()
        if (lower.contains("<html") || lower.contains("dioexception") || lower.contains("socketexception")) {
            return null
        }
        if (lower == "not found") return null
        return text
    }

    private fun waitMilliseconds(statusCode: Int?, attempt: Int, retryAfterSeconds: Int?): Int {
        if (statusCode == 429 && retryAfterSeconds != null && retryAfterSeconds > 0) {
            return minOf(8000, maxOf(800, retryAfterSeconds * 1000))
        }
        if (statusCode == 429) return 1200 * (attempt + 1)
        return 450 * (attempt + 1)
    }

    private fun sleep(waitMs: Int) {
        try {
            Thread.sleep(waitMs.toLong())
        } catch (error: InterruptedException) {
            Thread.currentThread().interrupt()
            throw Failure(key = "err_generic")
        }
    }

    private fun encodeJson(fields: Map<String, String>): String {
        val parts = ArrayList<String>(fields.size)
        for ((key, value) in fields) {
            parts.add("${jsonString(key)}:${jsonString(value)}")
        }
        return "{${parts.joinToString(",")}}"
    }

    private fun jsonString(value: String): String {
        val out = StringBuilder(value.length + 2)
        out.append('"')
        for (ch in value) {
            when (ch) {
                '\\' -> out.append("\\\\")
                '"' -> out.append("\\\"")
                '\n' -> out.append("\\n")
                '\r' -> out.append("\\r")
                '\t' -> out.append("\\t")
                else -> if (ch.code < 0x20) {
                    out.append("\\u")
                    out.append(ch.code.toString(16).padStart(4, '0'))
                } else {
                    out.append(ch)
                }
            }
        }
        out.append('"')
        return out.toString()
    }

    private fun jsonStringField(json: String, key: String): String? {
        val needle = "\"$key\""
        var from = 0
        while (from < json.length) {
            val found = json.indexOf(needle, from)
            if (found < 0) return null
            var index = found + needle.length
            while (index < json.length && json[index].isWhitespace()) index++
            if (index >= json.length || json[index] != ':') {
                from = found + 1
                continue
            }
            index++
            while (index < json.length && json[index].isWhitespace()) index++
            if (index >= json.length || json[index] != '"') {
                from = found + 1
                continue
            }
            index++
            val out = StringBuilder()
            while (index < json.length) {
                val ch = json[index]
                if (ch == '"') return out.toString()
                if (ch != '\\') {
                    out.append(ch)
                    index++
                    continue
                }
                if (index + 1 >= json.length) return null
                when (val esc = json[index + 1]) {
                    '"', '\\', '/' -> {
                        out.append(esc)
                        index += 2
                    }
                    'b' -> {
                        out.append('\b')
                        index += 2
                    }
                    'f' -> {
                        out.append('\u000C')
                        index += 2
                    }
                    'n' -> {
                        out.append('\n')
                        index += 2
                    }
                    'r' -> {
                        out.append('\r')
                        index += 2
                    }
                    't' -> {
                        out.append('\t')
                        index += 2
                    }
                    'u' -> {
                        if (index + 5 >= json.length) return null
                        val hex = json.substring(index + 2, index + 6)
                        val code = hex.toIntOrNull(16) ?: return null
                        out.append(code.toChar())
                        index += 6
                    }
                    else -> return null
                }
            }
            return null
        }
        return null
    }

    private val labels: Map<String, Map<String, String>> = mapOf(
        "en" to mapOf(
            "cancel" to "Cancel",
            "inline_status" to "Change status",
            "phone_verify_required" to "Verify your phone in Account before this action.",
            "save" to "Save",
            "status_AWAITING_PAYMENT" to "Awaiting payment",
            "status_CANCELLED" to "Cancelled",
            "status_DELIVERED" to "Delivered",
            "status_DISPATCHED" to "Dispatched",
            "status_FAILED" to "Failed",
            "status_PENDING" to "Pending",
            "status_PROCESSING" to "Processing",
            "status_RETURNED" to "Returned",
            "status_awaiting_payment" to "Awaiting payment",
            "status_delivered" to "Delivered",
            "status_dispatched" to "Dispatched",
            "status_failed" to "Failed",
            "status_note" to "Note (optional)",
            "status_pending" to "Pending",
            "status_processing" to "Processing",
            "status_returned" to "Returned",
            "tracking_code" to "Tracking code",
            "update_status" to "Update status",
        ),
        "ckb" to mapOf(
            "cancel" to "ھەڵوەشاندنەوە",
            "inline_status" to "گۆڕینی دۆخ",
            "phone_verify_required" to "پێش ئەم کردارە مۆبایلەکەت لە ھەژمارەکەت پشتڕاست بکەوە.",
            "save" to "پاشەکەوتکردن",
            "status_AWAITING_PAYMENT" to "لە چاوەڕوانی پارەدان",
            "status_CANCELLED" to "ھەڵوەشێندراوەتەوە",
            "status_DELIVERED" to "گەیشتووە",
            "status_DISPATCHED" to "نێردراوە",
            "status_FAILED" to "سەرکەوتوو نەبوو",
            "status_PENDING" to "لە چاوەڕوانیدا",
            "status_PROCESSING" to "لە پرۆسەدایە",
            "status_RETURNED" to "گەڕێندراوەتەوە",
            "status_awaiting_payment" to "چاوەڕوانی پارەدان",
            "status_delivered" to "گەیەندراوە",
            "status_dispatched" to "نێردراوە",
            "status_failed" to "سەرنەکەوتوو",
            "status_note" to "تێبینی (ئارەزوومەندانە)",
            "status_pending" to "چاوەڕوان",
            "status_processing" to "لە پرۆسەدایە",
            "status_returned" to "گەڕێندراوەتەوە",
            "tracking_code" to "کۆدی بەدواداچوون",
            "update_status" to "نوێکردنەوەی دۆخ",
        ),
        "bad" to mapOf(
            "cancel" to "ھەڵوەشاندن",
            "inline_status" to "گوھۆڕینی دۆخ",
            "phone_verify_required" to "پێش ئەڤ کردارە مۆبایلا تە ژ ھەژمارا تە پشتڕاست بکەوە.",
            "save" to "پاشەکەوتکرن",
            "status_AWAITING_PAYMENT" to "ژ چاوەڕوانی پارەدان",
            "status_CANCELLED" to "ھەڵوەشێندراوەتەوە",
            "status_DELIVERED" to "گەیشتووە",
            "status_DISPATCHED" to "نێردراوە",
            "status_FAILED" to "سەرکەوتوو نەبوو",
            "status_PENDING" to "ژ چاوەڕوانیدا",
            "status_PROCESSING" to "ژ پرۆسەدایە",
            "status_RETURNED" to "گەڕێندراوەتەوە",
            "status_awaiting_payment" to "چاوەڕوانی پارەدان",
            "status_delivered" to "گەیەندراوە",
            "status_dispatched" to "نێردراوە",
            "status_failed" to "سەرنەکەوتوو",
            "status_note" to "تێبینی (ئارەزوومەند)",
            "status_pending" to "چاوەڕوان",
            "status_processing" to "ژ پرۆسەدایە",
            "status_returned" to "گەڕێندراوەتەوە",
            "tracking_code" to "کۆدی بەدواداچوون",
            "update_status" to "نوێکرنا دۆخ",
        ),
        "ar" to mapOf(
            "cancel" to "إلغاء",
            "inline_status" to "تغيير الحالة",
            "phone_verify_required" to "تحقق من هاتفك في الحساب قبل هذا الإجراء.",
            "save" to "حفظ",
            "status_AWAITING_PAYMENT" to "بانتظار الدفع",
            "status_CANCELLED" to "ملغى",
            "status_DELIVERED" to "تم التسليم",
            "status_DISPATCHED" to "تم الإرسال",
            "status_FAILED" to "فشل",
            "status_PENDING" to "قيد الانتظار",
            "status_PROCESSING" to "قيد المعالجة",
            "status_RETURNED" to "مرتجع",
            "status_awaiting_payment" to "بانتظار الدفع",
            "status_delivered" to "تم التسليم",
            "status_dispatched" to "تم الشحن",
            "status_failed" to "فشل",
            "status_note" to "ملاحظة (اختياري)",
            "status_pending" to "قيد الانتظار",
            "status_processing" to "قيد المعالجة",
            "status_returned" to "مرتجع",
            "tracking_code" to "رمز التتبع",
            "update_status" to "تحديث الحالة",
        ),
    )
}
