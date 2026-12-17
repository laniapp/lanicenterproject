package com.lanicenter.app.features.notifications

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.BitmapFactory
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.lanicenter.app.ApiBase
import com.lanicenter.app.BuyerSession
import com.lanicenter.app.MainActivity
import com.lanicenter.app.Ocean
import com.lanicenter.app.R
import com.lanicenter.app.TextLine
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.TimeUnit

private const val ORDERS = "api/storefront/orders"
private const val PUSH_CONFIG = "api/storefront/push-config"
private const val PUSH_TOKEN = "api/storefront/push-token"
private const val PREFS = "FlutterSharedPreferences"
private const val INBOX = "flutter.lani_engagement_inbox_v1"
private const val ALERTS = "flutter.lani_notify_orders_v1"
private const val STATUSES = "flutter.lani_order_status_map_v1"
private const val LANG = "flutter.sysLang"
private const val CHANNEL = "lani_orders_v2"
private const val EXTRA_ORDER = "lani_order_id"
private const val EXTRA_ROUTE = "lani_route"

private val Canvas = Color(0xFFF2F2F7)
private val Ink = Color(0xFF1C1C1E)
private val Secondary = Color(0xFF6B7280)

data class LaniEngagementNote(
    val title: String,
    val body: String,
    val route: String,
    val at: Long,
)

data class LaniNoticeOrder(
    val id: String,
    val status: String,
    val total: String?,
)

data class LaniOrderChange(
    val orderId: String,
    val status: String,
)

sealed interface LaniOrdersResult {
    data class Ready(val orders: List<LaniNoticeOrder>) : LaniOrdersResult
    data object Failed : LaniOrdersResult
}

private enum class InboxPhase { Loading, SignedOut, Failed, Ready }

object LaniNotifications {
    var hint by mutableStateOf<String?>(null)
    var hintOrderId by mutableStateOf<String?>(null)
    var pendingOrderId by mutableStateOf<String?>(null)
    var pendingRoute by mutableStateOf<String?>(null)
    var permissionDenied by mutableStateOf(false)

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val alertLock = Mutex()
    private var pollJob: Job? = null
    private var pumpJob: Job? = null
    private var attached = false
    @Volatile private var active = false
    @Volatile private var pumpGen = 0
    @Volatile private var backoff = 2
    @Volatile private var topic: String? = null
    @Volatile private var sseUrl: String? = null
    @Volatile private var fcmToken: String? = null
    @Volatile private var sseConn: HttpURLConnection? = null
    private val seenIds = ArrayDeque<String>()
    private val seenSet = HashSet<String>()

    val remotePushActive: Boolean
        get() = (active && !topic.isNullOrEmpty()) || !fcmToken.isNullOrEmpty()

    fun start(context: Context, fcmToken: String? = null) {
        if (!fcmToken.isNullOrEmpty()) this.fcmToken = fcmToken
        val app = context.applicationContext
        BuyerSession.load(app)
        attach(context)
        deliver(context.findActivity()?.intent)
        pollJob?.cancel()
        pollJob = scope.launch {
            sync(app)
            if (BuyerSession.token.isNullOrEmpty()) return@launch
            checkAlerts(app)
            while (coroutineContext[Job]?.isActive != false) {
                delay(if (remotePushActive) 180_000 else 45_000)
                BuyerSession.load(app)
                if (BuyerSession.token.isNullOrEmpty()) return@launch
                checkAlerts(app)
            }
        }
    }

    fun stop() {
        pollJob?.cancel()
        pollJob = null
        stopNtfy(keepFlags = false)
    }

    suspend fun clear(context: Context) {
        val app = context.applicationContext
        val ntfy = topic
        val fcm = fcmToken
        stop()
        withContext(Dispatchers.IO) {
            if (!ntfy.isNullOrEmpty()) deleteToken(app, ntfy)
            if (!fcm.isNullOrEmpty()) deleteToken(app, fcm)
        }
        fcmToken = null
    }

    fun setOrderAlerts(context: Context, enabled: Boolean) {
        val app = context.applicationContext
        scope.launch(Dispatchers.IO) {
            prefs(app).edit().putBoolean(ALERTS, enabled).commit()
            sync(app)
        }
    }

    fun orderAlerts(context: Context): Boolean {
        val store = prefs(context)
        if (!store.contains(ALERTS)) return true
        return store.getBoolean(ALERTS, true)
    }

    fun loadNotes(context: Context): List<LaniEngagementNote> {
        val raw = prefs(context).getString(INBOX, null).orEmpty()
        if (raw.isEmpty()) return emptyList()
        return try {
            val rows = JSONArray(raw)
            buildList {
                for (i in 0 until rows.length()) {
                    noteFrom(rows.optJSONObject(i))?.let { add(it) }
                }
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    suspend fun addNote(context: Context, title: String, body: String, route: String) {
        if (title.isEmpty() && body.isEmpty()) return
        withContext(Dispatchers.IO) {
            val now = System.currentTimeMillis()
            val current = loadNotes(context)
            if (current.any { it.title == title && it.body == body && now - it.at < 3_600_000 }) return@withContext
            val dest = if (route.startsWith("/")) route else "/"
            val next = listOf(LaniEngagementNote(title, body, dest, now)) + current
            val array = JSONArray()
            next.take(30).forEach { note ->
                array.put(
                    JSONObject()
                        .put("title", note.title)
                        .put("body", note.body)
                        .put("route", note.route)
                        .put("at", note.at),
                )
            }
            prefs(context).edit().putString(INBOX, array.toString()).commit()
        }
    }

    suspend fun fetchOrders(context: Context): LaniOrdersResult = withContext(Dispatchers.IO) {
        val result = request(context, "GET", ORDERS, null)
        if (result.code !in 200..299) return@withContext LaniOrdersResult.Failed
        val obj = result.body as? JSONObject ?: return@withContext LaniOrdersResult.Failed
        val items = obj.optJSONArray("items") ?: return@withContext LaniOrdersResult.Ready(emptyList())
        val orders = buildList {
            for (i in 0 until items.length()) {
                val row = items.optJSONObject(i) ?: continue
                add(
                    LaniNoticeOrder(
                        id = text(row, "id"),
                        status = text(row, "status"),
                        total = totalText(row),
                    ),
                )
            }
        }
        LaniOrdersResult.Ready(orders)
    }

    fun detectChanges(context: Context, orders: List<LaniNoticeOrder>): List<LaniOrderChange> {
        if (!orderAlerts(context) || orders.isEmpty()) return emptyList()
        val prev = loadStatuses(context)
        val next = linkedMapOf<String, String>()
        val changes = mutableListOf<LaniOrderChange>()
        for (order in orders) {
            if (order.id.isEmpty()) continue
            next[order.id] = order.status
            val old = prev[order.id]
            if (!old.isNullOrEmpty() && old != order.status) {
                changes.add(LaniOrderChange(order.id, order.status))
            }
        }
        saveStatuses(context, next)
        if (prev.isEmpty()) return emptyList()
        return changes
    }

    suspend fun checkAlerts(context: Context) {
        if (!alertLock.tryLock()) return
        try {
            val changes = withContext(Dispatchers.IO) {
                BuyerSession.load(context)
                if (BuyerSession.token.isNullOrEmpty() || !orderAlerts(context)) return@withContext emptyList()
                val loaded = fetchOrders(context)
                val orders = (loaded as? LaniOrdersResult.Ready)?.orders ?: return@withContext emptyList()
                val found = detectChanges(context, orders)
                for (change in found) {
                    showOrder(
                        context,
                        change.orderId,
                        pushTitle(change.status),
                        updatedLine(change.orderId, change.status),
                    )
                }
                found
            }
            val first = changes.firstOrNull() ?: return
            withContext(Dispatchers.Main) {
                hint = updatedLine(first.orderId, first.status)
                hintOrderId = first.orderId
            }
        } finally {
            alertLock.unlock()
        }
    }

    fun onForegroundMessage(
        context: Context,
        data: Map<String, String>,
        title: String?,
        body: String?,
    ) {
        if (!isBuyer(data)) return
        val resolvedTitle = title?.takeIf { it.isNotEmpty() } ?: data["title"]?.takeIf { it.isNotEmpty() } ?: "Lani"
        val resolvedBody = body ?: data["body"].orEmpty()
        if (data["type"] == "campaign") {
            val route = data["route"] ?: "/"
            scope.launch {
                addNote(context, resolvedTitle, resolvedBody, route)
                showCampaign(context, resolvedTitle, resolvedBody, route)
            }
            return
        }
        val orderId = data["orderId"].orEmpty()
        if (orderId.isEmpty() && resolvedBody.isEmpty()) return
        showOrder(context, orderId.ifEmpty { "order" }, resolvedTitle, resolvedBody)
    }

    fun onBackgroundData(context: Context, data: Map<String, String>) {
        if (data["type"] == "campaign") {
            val title = data["title"]?.takeIf { it.isNotEmpty() } ?: "Lani"
            val body = data["body"].orEmpty()
            val route = data["route"] ?: "/"
            scope.launch {
                addNote(context, title, body, route)
                showCampaign(context, title, body, route)
            }
            return
        }
        val orderId = data["orderId"].orEmpty()
        val body = data["body"].orEmpty()
        if (orderId.isEmpty() && body.isEmpty()) return
        val title = data["title"]?.takeIf { it.isNotEmpty() } ?: "Lani"
        showOrder(context, orderId.ifEmpty { "order" }, title, body)
    }

    fun deliver(intent: Intent?) {
        if (intent == null) return
        val order = intent.getStringExtra(EXTRA_ORDER).orEmpty()
        val route = intent.getStringExtra(EXTRA_ROUTE).orEmpty()
        if (order.isNotEmpty()) {
            pendingOrderId = order
            intent.removeExtra(EXTRA_ORDER)
        } else if (route.startsWith("/")) {
            pendingRoute = route
            intent.removeExtra(EXTRA_ROUTE)
        }
    }

    fun orderStatus(status: String): String = when (status.trim().uppercase()) {
        "PENDING" -> "چاوەڕوانکراو"
        "AWAITING_PAYMENT" -> "چاوەڕوانی پارەدان"
        "PROCESSING", "CONFIRMED", "PAID" -> "پشتڕاستکراوە"
        "SHIPPED", "DISPATCHED", "OUT_FOR_DELIVERY" -> "نێردراوە"
        "DELIVERED" -> "گەیشتووە"
        "RETURNED" -> "داوای گەڕاندنەوە کراوە"
        "CANCELLED", "CANCELED", "FAILED" -> "ھەڵوەشاوەتەوە"
        else -> "نوێکردنەوەی دۆخ"
    }

    fun orderSubtitle(id: String, total: String?): String {
        if (id.isEmpty()) return "داواکارییەکانم"
        val short = if (id.length > 8) id.substring(0, 8) else id
        return if (total != null) "#$short · $total" else "#$short"
    }

    private suspend fun sync(context: Context) {
        withContext(Dispatchers.IO) {
            BuyerSession.load(context)
            val lang = lang(context)
            syncNtfy(context, lang)
            syncFcm(context, lang)
        }
    }

    private suspend fun syncNtfy(context: Context, lang: String) {
        if (BuyerSession.token.isNullOrEmpty()) {
            stopNtfy(keepFlags = false)
            return
        }
        if (!orderAlerts(context)) {
            stopNtfy(keepFlags = false)
            return
        }
        val result = withContext(Dispatchers.IO) { request(context, "GET", PUSH_CONFIG, null) }
        val obj = result.body as? JSONObject
        val ntfy = obj?.optJSONObject("ntfy")
        if (result.code !in 200..299 || ntfy == null || !isTrue(ntfy, "enabled")) {
            stopNtfy(keepFlags = false)
            return
        }
        val nextTopic = ntfy.optString("topic")
        val sse = ntfy.optString("sseUrl")
        if (nextTopic.isEmpty() || sse.isEmpty()) {
            stopNtfy(keepFlags = false)
            return
        }
        val url = withSinceLatest(sse) ?: run {
            stopNtfy(keepFlags = false)
            return
        }
        val posted = postToken(context, nextTopic, "ntfy", lang)
        if (!posted) return
        if (sseUrl == url && active) return
        listen(context, url, nextTopic)
    }

    private suspend fun syncFcm(context: Context, lang: String) {
        if (BuyerSession.token.isNullOrEmpty()) return
        var token = fcmToken
        if (token.isNullOrEmpty()) {
            if (!hasPlayServices(context) || !firebaseReady(context)) return
            token = fcmTokenBlocking()
        }
        if (token.isNullOrEmpty()) return
        fcmToken = token
        if (!orderAlerts(context)) {
            deleteToken(context, token)
            fcmToken = null
            return
        }
        postToken(context, token, "android", lang)
    }

    private fun listen(context: Context, url: String, topic: String) {
        stopNtfy(keepFlags = true)
        this.topic = topic
        sseUrl = url
        active = true
        backoff = 2
        val gen = pumpGen
        pumpJob = scope.launch(Dispatchers.IO) { pump(context, url, gen) }
    }

    private fun stopNtfy(keepFlags: Boolean) {
        active = false
        pumpGen += 1
        sseConn?.disconnect()
        pumpJob?.cancel()
        pumpJob = null
        if (!keepFlags) {
            topic = null
            sseUrl = null
        }
    }

    private suspend fun pump(context: Context, url: String, gen: Int) {
        while (active && gen == pumpGen) {
            var conn: HttpURLConnection? = null
            try {
                conn = (URL(url).openConnection() as HttpURLConnection).apply {
                    requestMethod = "GET"
                    connectTimeout = 20_000
                    readTimeout = 0
                    setRequestProperty("Accept", "text/event-stream")
                    instanceFollowRedirects = true
                }
                sseConn = conn
                val code = conn.responseCode
                if (code != 200) error("ntfy")
                backoff = 2
                conn.inputStream.bufferedReader(Charsets.UTF_8).use { reader ->
                    while (active && gen == pumpGen) {
                        val line = reader.readLine() ?: break
                        if (!line.startsWith("data:")) continue
                        val raw = line.substring(5).trim()
                        if (raw.isEmpty() || raw == "null") continue
                        handleNtfy(context, raw)
                    }
                }
            } catch (cancelled: kotlinx.coroutines.CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                if (!active || gen != pumpGen) break
            } finally {
                conn?.disconnect()
                if (sseConn === conn) sseConn = null
            }
            if (!active || gen != pumpGen) break
            val wait = backoff
            backoff = (backoff * 2).coerceIn(2, 60)
            delay(wait * 1000L)
        }
    }

    private suspend fun handleNtfy(context: Context, raw: String) {
        val map = try {
            JSONObject(raw)
        } catch (_: Exception) {
            return
        }
        val event = map.optString("event")
        if (event == "open" || event == "keepalive" || event == "poll_request" || event == "subscription") return
        if (event.isNotEmpty() && event != "message") return
        val id = map.optString("id")
        if (id.isNotEmpty() && !rememberNtfy(id)) return
        val timeSec = jsonLong(map, "time")
        if (timeSec > 0 && System.currentTimeMillis() / 1000 - timeSec > 45) return
        val title = map.optString("title").ifBlank { "Lani" }
        var body = map.optString("message").ifBlank { map.optString("body") }
        var orderId = ""
        var type = ""
        var route = "/"
        val extrasIdx = body.lastIndexOf("\n\n{")
        if (extrasIdx >= 0) {
            try {
                val extras = JSONObject(body.substring(extrasIdx + 2))
                orderId = extras.optString("orderId")
                type = extras.optString("type")
                route = extras.optString("route").ifBlank { "/" }
            } catch (_: Exception) {
            }
            body = body.substring(0, extrasIdx).trim()
        }
        if (type == "campaign") {
            addNote(context, title, body, route)
            showCampaign(context, title, body, route)
            return
        }
        if (body.isEmpty() && orderId.isEmpty()) return
        showOrder(context, orderId.ifEmpty { "order" }, title, body)
    }

    private fun postToken(context: Context, token: String, platform: String, lang: String): Boolean {
        val body = JSONObject().put("token", token).put("platform", platform).put("lang", lang)
        val result = request(context, "POST", PUSH_TOKEN, body)
        return result.code in 200..299
    }

    private fun deleteToken(context: Context, token: String) {
        val body = JSONObject().put("token", token)
        request(context, "DELETE", PUSH_TOKEN, body)
    }

    private fun showOrder(context: Context, orderId: String, title: String, body: String) {
        notify(context, title, body, orderId, campaign = false)
    }

    private fun showCampaign(context: Context, title: String, body: String, route: String) {
        val dest = if (route.startsWith("/")) route else "/"
        notify(context, title, body, "go:$dest", campaign = true)
    }

    private fun notify(context: Context, title: String, body: String, payload: String, campaign: Boolean) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        val sound = Uri.parse("android.resource://${context.packageName}/${R.raw.lani_order}")
        if (Build.VERSION.SDK_INT >= 26) {
            val channel = NotificationChannel(CHANNEL, "نوێکردنەوەی داواکاری", NotificationManager.IMPORTANCE_HIGH)
            channel.description = "گۆڕانی دۆخی داواکاری"
            channel.enableVibration(true)
            val attrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            channel.setSound(sound, attrs)
            manager.createNotificationChannel(channel)
        }
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            if (payload.startsWith("go:")) putExtra(EXTRA_ROUTE, payload.removePrefix("go:"))
            else putExtra(EXTRA_ORDER, payload)
        }
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val pending = PendingIntent.getActivity(context, stableId(payload), intent, flags)
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context).setPriority(Notification.PRIORITY_HIGH)
        }
        builder
            .setSmallIcon(R.drawable.ic_stat_lani)
            .setContentTitle(title)
            .setContentText(body)
            .setAutoCancel(true)
            .setContentIntent(pending)
            .setCategory(if (campaign) Notification.CATEGORY_RECOMMENDATION else Notification.CATEGORY_STATUS)
        val large = BitmapFactory.decodeResource(context.resources, R.drawable.ic_notification_large)
        if (large != null) builder.setLargeIcon(large)
        try {
            manager.notify(stableId(payload), builder.build())
        } catch (_: SecurityException) {
        }
    }

    private fun attach(context: Context) {
        val activity = context.findActivity() ?: return
        if (attached) return
        attached = true
        activity.addOnNewIntentListener { intent ->
            activity.intent = intent
            deliver(intent)
        }
    }

    private fun fcmTokenBlocking(): String? = try {
        val messaging = Class.forName("com.google.firebase.messaging.FirebaseMessaging")
        val instance = messaging.getMethod("getInstance").invoke(null)
        val task = messaging.getMethod("getToken").invoke(instance)
        val taskClass = Class.forName("com.google.android.gms.tasks.Task")
        val tasks = Class.forName("com.google.android.gms.tasks.Tasks")
        val token = tasks.getMethod("await", taskClass, java.lang.Long.TYPE, TimeUnit::class.java)
            .invoke(null, task, 8L, TimeUnit.SECONDS) as? String
        token?.takeIf { it.isNotEmpty() }
    } catch (_: Throwable) {
        null
    }

    private fun firebaseReady(context: Context): Boolean {
        return try {
            val firebase = Class.forName("com.google.firebase.FirebaseApp")
            val getApps = firebase.getMethod("getApps", Context::class.java)
            val apps = getApps.invoke(null, context) as? List<*>
            if (apps.isNullOrEmpty()) {
                firebase.getMethod("initializeApp", Context::class.java).invoke(null, context)
            }
            val ready = getApps.invoke(null, context) as? List<*>
            ready != null && ready.isNotEmpty()
        } catch (_: Throwable) {
            false
        }
    }

    private fun hasPlayServices(context: Context): Boolean = try {
        val availability = Class.forName("com.google.android.gms.common.GoogleApiAvailability")
        val instance = availability.getMethod("getInstance").invoke(null)
        val code = availability.getMethod("isGooglePlayServicesAvailable", Context::class.java)
            .invoke(instance, context) as? Int
        code == 0
    } catch (_: Throwable) {
        false
    }

    private fun request(context: Context, method: String, path: String, json: JSONObject?): HttpResult {
        BuyerSession.load(context)
        val conn = URL("$ApiBase/$path").openConnection() as HttpURLConnection
        return try {
            conn.requestMethod = method
            conn.connectTimeout = 20_000
            conn.readTimeout = 20_000
            conn.setRequestProperty("Accept", "application/json")
            val token = BuyerSession.token
            if (!token.isNullOrEmpty()) conn.setRequestProperty("Authorization", "Bearer $token")
            if (json != null) {
                conn.doOutput = true
                conn.setRequestProperty("Content-Type", "application/json")
                conn.outputStream.use { it.write(json.toString().toByteArray(Charsets.UTF_8)) }
            }
            val code = conn.responseCode
            val stream = if (code in 200..299) conn.inputStream else conn.errorStream
            val text = stream?.bufferedReader(Charsets.UTF_8)?.use { it.readText() }.orEmpty()
            val body: Any? = when {
                text.isBlank() -> null
                text.trimStart().startsWith("[") -> runCatching { JSONArray(text) }.getOrNull()
                else -> runCatching { JSONObject(text) }.getOrNull()
            }
            HttpResult(code, body)
        } catch (cancelled: kotlinx.coroutines.CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            HttpResult(0, null)
        } finally {
            conn.disconnect()
        }
    }

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun loadStatuses(context: Context): Map<String, String> {
        val raw = prefs(context).getString(STATUSES, null).orEmpty()
        if (raw.isEmpty()) return emptyMap()
        return try {
            val obj = JSONObject(raw)
            buildMap {
                val keys = obj.keys()
                while (keys.hasNext()) {
                    val key = keys.next()
                    put(key, obj.optString(key))
                }
            }
        } catch (_: Exception) {
            emptyMap()
        }
    }

    private fun saveStatuses(context: Context, map: Map<String, String>) {
        val obj = JSONObject()
        map.forEach { (key, value) -> obj.put(key, value) }
        prefs(context).edit().putString(STATUSES, obj.toString()).commit()
    }

    private fun lang(context: Context): String {
        val stored = prefs(context).getString(LANG, null)?.trim().orEmpty()
        if (stored.isEmpty()) return "ckb"
        return stored.take(16)
    }

    private fun withSinceLatest(raw: String): String? {
        val uri = Uri.parse(raw)
        if (uri.scheme.isNullOrEmpty() || uri.host.isNullOrEmpty()) return null
        val builder = uri.buildUpon().clearQuery()
        var saw = false
        for (name in uri.queryParameterNames) {
            if (name == "since") {
                builder.appendQueryParameter("since", "latest")
                saw = true
            } else {
                for (value in uri.getQueryParameters(name)) builder.appendQueryParameter(name, value)
            }
        }
        if (!saw) builder.appendQueryParameter("since", "latest")
        return builder.build().toString()
    }

    private fun noteFrom(obj: JSONObject?): LaniEngagementNote? {
        if (obj == null) return null
        val title = if (obj.isNull("title")) "" else obj.optString("title")
        val body = if (obj.isNull("body")) "" else obj.optString("body")
        if (title.isEmpty() && body.isEmpty()) return null
        val routeRaw = if (obj.isNull("route")) "" else obj.optString("route")
        val route = if (routeRaw.startsWith("/")) routeRaw else "/"
        return LaniEngagementNote(title, body, route, jsonLong(obj, "at"))
    }

    private fun text(obj: JSONObject, key: String): String {
        if (!obj.has(key) || obj.isNull(key)) return ""
        val value = obj.get(key)
        return when (value) {
            is String -> value
            is Number -> value.toString()
            else -> ""
        }
    }

    private fun totalText(obj: JSONObject): String? {
        if (!obj.has("total") || obj.isNull("total")) return null
        val value = obj.get("total")
        return when (value) {
            is Number -> {
                val number = value.toDouble()
                if (number % 1.0 == 0.0) number.toLong().toString() else number.toString()
            }
            is String -> value
            else -> null
        }
    }

    private fun jsonLong(obj: JSONObject, key: String): Long {
        if (!obj.has(key) || obj.isNull(key)) return 0
        val value = obj.get(key)
        return when (value) {
            is Number -> value.toLong()
            is String -> value.toLongOrNull() ?: 0
            else -> 0
        }
    }

    private fun isTrue(obj: JSONObject, key: String): Boolean {
        if (!obj.has(key) || obj.isNull(key)) return false
        return obj.get(key) is Boolean && obj.getBoolean(key)
    }

    private fun isBuyer(data: Map<String, String>): Boolean {
        val audience = data["audience"]?.lowercase().orEmpty()
        val app = data["app"]?.lowercase().orEmpty()
        if (audience.isNotEmpty() && audience != "buyer") return false
        if (app.isNotEmpty() && app != "buyer") return false
        return true
    }

    private fun pushTitle(status: String): String = when (status.uppercase()) {
        "PROCESSING", "CONFIRMED", "PAID" -> "داواکاری پشتڕاستکرایەوە"
        "DISPATCHED", "SHIPPED", "OUT_FOR_DELIVERY" -> "داواکاری نێردرا"
        "DELIVERED" -> "داواکاری گەیشت"
        "CANCELLED", "CANCELED", "FAILED" -> "داواکاری ھەڵوەشێنرایەوە"
        else -> "ئاگاداری دۆخی داواکاری"
    }

    private fun updatedLine(orderId: String, status: String): String {
        val short = if (orderId.length > 8) orderId.substring(0, 8) else orderId
        return "داواکاری #$short: ${orderStatus(status)}"
    }

    private fun rememberNtfy(id: String): Boolean {
        synchronized(seenSet) {
            if (!seenSet.add(id)) return false
            seenIds.addLast(id)
            while (seenIds.size > 80) seenSet.remove(seenIds.removeFirst())
            return true
        }
    }

    private fun stableId(key: String): Int {
        var hash = 0
        for (ch in key) hash = 31 * hash + ch.code
        return hash and 0x7fffffff
    }
}

private data class HttpResult(val code: Int, val body: Any?)

private fun Context.findActivity(): ComponentActivity? {
    var current: Context = this
    while (current is ContextWrapper) {
        if (current is ComponentActivity) return current
        current = current.baseContext
    }
    return null
}

@Composable
fun NotificationsPage(
    onBack: () -> Unit,
    onSignIn: () -> Unit,
    onOpenOrder: (String) -> Unit,
    onOpenRoute: (String) -> Unit,
) {
    val context = LocalContext.current
    var phase by remember { mutableStateOf(InboxPhase.Loading) }
    var notes by remember { mutableStateOf<List<LaniEngagementNote>>(emptyList()) }
    var orders by remember { mutableStateOf<List<LaniNoticeOrder>>(emptyList()) }
    var reload by remember { mutableStateOf(0) }
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        LaniNotifications.permissionDenied = !granted
    }
    LaunchedEffect(Unit) {
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            launcher.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
    }
    LaunchedEffect(reload) {
        LaniNotifications.start(context)
        BuyerSession.load(context)
        if (BuyerSession.token.isNullOrEmpty()) {
            phase = InboxPhase.SignedOut
            notes = emptyList()
            orders = emptyList()
            return@LaunchedEffect
        }
        if (phase != InboxPhase.Ready) phase = InboxPhase.Loading
        when (val loaded = LaniNotifications.fetchOrders(context)) {
            LaniOrdersResult.Failed -> phase = InboxPhase.Failed
            is LaniOrdersResult.Ready -> {
                notes = LaniNotifications.loadNotes(context)
                orders = loaded.orders
                phase = InboxPhase.Ready
            }
        }
    }
    LaunchedEffect(LaniNotifications.pendingOrderId) {
        val id = LaniNotifications.pendingOrderId
        if (!id.isNullOrEmpty()) {
            LaniNotifications.pendingOrderId = null
            onOpenOrder(id)
        }
    }
    LaunchedEffect(LaniNotifications.pendingRoute) {
        val route = LaniNotifications.pendingRoute
        if (!route.isNullOrEmpty()) {
            LaniNotifications.pendingRoute = null
            if (route.startsWith("/orders/")) {
                val id = route.removePrefix("/orders/")
                if (id.isNotEmpty() && !id.contains("/")) {
                    onOpenOrder(id)
                    return@LaunchedEffect
                }
            }
            onOpenRoute(route)
        }
    }
    val activity = context.findActivity()
    DisposableEffect(activity) {
        if (activity != null) LaniNotifications.deliver(activity.intent)
        onDispose { }
    }
    Column(Modifier.fillMaxSize().background(Canvas)) {
        TextLine(
            "گەڕانەوە",
            16,
            Ocean,
            FontWeight.SemiBold,
            Modifier.clickable(onClick = onBack).padding(start = 16.dp, top = 16.dp, end = 16.dp),
        )
        TextLine(
            "ئاگادارییەکان",
            22,
            Ink,
            FontWeight.Bold,
            Modifier.padding(start = 16.dp, top = 8.dp, end = 16.dp, bottom = 8.dp),
        )
        when (phase) {
            InboxPhase.Loading -> Column(
                Modifier.padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                repeat(4) {
                    Box(
                        Modifier
                            .fillMaxWidth()
                            .height(72.dp)
                            .clip(RoundedCornerShape(16.dp))
                            .background(Color.White),
                    )
                }
            }
            InboxPhase.SignedOut -> Prompt(
                "بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت",
                "چوونەژوورەوە / تۆمارکردنی ھەژمار",
                onSignIn,
            )
            InboxPhase.Failed -> Prompt(
                "پەیوەندیت بە ئینتەرنێتەوە نییە. دوای پەیوەستبوونەوە دووبارە ھەوڵبدەرەوە.",
                "دووبارە ھەوڵبدەرەوە",
            ) {
                phase = InboxPhase.Loading
                reload += 1
            }
            InboxPhase.Ready -> ReadyList(notes, orders, onOpenOrder, onOpenRoute)
        }
    }
}

@Composable
private fun ReadyList(
    notes: List<LaniEngagementNote>,
    orders: List<LaniNoticeOrder>,
    onOpenOrder: (String) -> Unit,
    onOpenRoute: (String) -> Unit,
) {
    val shown = orders.take(40)
    LazyColumn(
        contentPadding = PaddingValues(start = 16.dp, top = 12.dp, end = 16.dp, bottom = 24.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        if (LaniNotifications.permissionDenied) {
            item {
                TextLine(
                    "مۆڵەتی ئاگادارییەکان ڕەتکرایەوە. لە ڕێکخستنەکانی سیستەم چالاکی بکە.",
                    14,
                    Secondary,
                    FontWeight.Medium,
                )
            }
        }
        val banner = LaniNotifications.hint
        if (banner != null) {
            item {
                NoticeCard(banner, "") {
                    val id = LaniNotifications.hintOrderId
                    LaniNotifications.hint = null
                    if (!id.isNullOrEmpty()) onOpenOrder(id)
                }
            }
        }
        if (notes.isEmpty() && shown.isEmpty() && banner == null) {
            item {
                TextLine(
                    "ھیچ ئاگادارییەک نییە. نوێکردنەوەی داواکاری لێرە دەردەکەوێت.",
                    16,
                    Secondary,
                    FontWeight.Medium,
                    Modifier.fillMaxWidth().padding(top = 24.dp),
                    TextAlign.Center,
                )
            }
        }
        itemsIndexed(notes) { _, note ->
            NoticeCard(
                if (note.title.isEmpty()) "ئاگادارییەکان" else note.title,
                note.body,
            ) {
                openRoute(note.route, onOpenOrder, onOpenRoute)
            }
        }
        itemsIndexed(shown) { _, order ->
            val title = LaniNotifications.orderStatus(order.status)
            val subtitle = LaniNotifications.orderSubtitle(order.id, order.total)
            if (order.id.isEmpty()) {
                NoticeCard(title, subtitle, null)
            } else {
                NoticeCard(title, subtitle) { onOpenOrder(order.id) }
            }
        }
    }
}

private fun openRoute(route: String, onOpenOrder: (String) -> Unit, onOpenRoute: (String) -> Unit) {
    if (route.startsWith("/orders/")) {
        val id = route.removePrefix("/orders/")
        if (id.isNotEmpty() && !id.contains("/")) {
            onOpenOrder(id)
            return
        }
    }
    onOpenRoute(route)
}

@Composable
private fun NoticeCard(title: String, subtitle: String, onClick: (() -> Unit)?) {
    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(Color.White)
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier)
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        TextLine(title, 16, Ink, FontWeight.SemiBold)
        if (subtitle.isNotEmpty()) TextLine(subtitle, 14, Secondary, FontWeight.Medium, tabular = true)
    }
}

@Composable
private fun Prompt(message: String, action: String, onAction: () -> Unit) {
    Column(
        Modifier.fillMaxSize().padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        TextLine(message, 16, Secondary, FontWeight.Medium, Modifier.fillMaxWidth(), TextAlign.Center)
        TextLine(
            action,
            16,
            Color.White,
            FontWeight.SemiBold,
            Modifier
                .padding(top = 12.dp)
                .clip(RoundedCornerShape(24.dp))
                .background(Ocean)
                .clickable(onClick = onAction)
                .padding(horizontal = 18.dp, vertical = 12.dp),
        )
    }
}
