package com.lanicenter.buyer.support

import android.os.Handler
import android.os.Looper
import org.json.JSONObject
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/**
 * Chatwoot ActionCable client for contact [pubsubToken] (RoomChannel).
 * Mirrors Flutter `SupportCableClient`.
 */
class SupportCableClient(
    private val cableUrl: String,
    private val pubsubToken: String,
    private val onMessage: ((JSONObject) -> Unit)? = null,
    private val onTyping: ((typing: Boolean, agentName: String?) -> Unit)? = null,
    private val onStatus: ((String) -> Unit)? = null,
    private val onConnectionChanged: ((Boolean) -> Unit)? = null,
) {
    private val main = Handler(Looper.getMainLooper())
    private val disposed = AtomicBoolean(false)
    private val connected = AtomicBoolean(false)
    private val attempt = AtomicInteger(0)
    private var socket: WebSocket? = null
    private var presenceRunnable: Runnable? = null
    private var reconnectRunnable: Runnable? = null

    private val identifier: String = JSONObject()
        .put("channel", "RoomChannel")
        .put("pubsub_token", pubsubToken)
        .toString()

    private val client: OkHttpClient = OkHttpClient.Builder()
        .pingInterval(25, TimeUnit.SECONDS)
        .readTimeout(0, TimeUnit.MILLISECONDS)
        .build()

    val isConnected: Boolean get() = connected.get()

    fun connect() {
        if (disposed.get()) return
        reconnectRunnable?.let { main.removeCallbacks(it) }
        closeSocket(notify = false)
        val req = Request.Builder().url(cableUrl).build()
        socket = client.newWebSocket(req, object : WebSocketListener() {
            override fun onMessage(webSocket: WebSocket, text: String) {
                main.post { onData(text) }
            }

            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
                main.post { handleDisconnect() }
            }

            override fun onClosed(webSocket: WebSocket, code: Int, reason: String) {
                main.post { handleDisconnect() }
            }
        })
    }

    fun dispose() {
        disposed.set(true)
        reconnectRunnable?.let { main.removeCallbacks(it) }
        stopPresence()
        closeSocket(notify = true)
    }

    private fun closeSocket(notify: Boolean) {
        stopPresence()
        try {
            socket?.close(1000, null)
        } catch (_: Exception) {
        }
        socket = null
        if (connected.getAndSet(false) && notify) {
            onConnectionChanged?.invoke(false)
        }
    }

    private fun handleDisconnect() {
        if (disposed.get()) return
        val was = connected.get()
        closeSocket(notify = false)
        if (was) onConnectionChanged?.invoke(false)
        scheduleReconnect()
    }

    private fun scheduleReconnect() {
        if (disposed.get()) return
        reconnectRunnable?.let { main.removeCallbacks(it) }
        val n = attempt.getAndIncrement().coerceAtMost(5)
        val delayMs = (800L * (1L shl n)).coerceIn(800L, 20_000L)
        val r = Runnable { if (!disposed.get()) connect() }
        reconnectRunnable = r
        main.postDelayed(r, delayMs)
    }

    private fun onData(raw: String) {
        if (disposed.get()) return
        val packet = runCatching { JSONObject(raw) }.getOrNull() ?: return
        when (packet.optString("type")) {
            "welcome" -> {
                subscribe()
                return
            }
            "ping", "disconnect" -> return
            "reject_subscription" -> {
                handleDisconnect()
                return
            }
            "confirm_subscription" -> {
                attempt.set(0)
                if (!connected.getAndSet(true)) {
                    onConnectionChanged?.invoke(true)
                }
                startPresence()
                return
            }
        }
        val message = packet.optJSONObject("message") ?: return
        val event = message.optString("event")
        val data = if (message.has("data")) message.opt("data") else message
        dispatch(event, data)
    }

    private fun subscribe() {
        send(
            JSONObject()
                .put("command", "subscribe")
                .put("identifier", identifier),
        )
    }

    private fun startPresence() {
        stopPresence()
        val ping = Runnable {
            send(
                JSONObject()
                    .put("command", "message")
                    .put("identifier", identifier)
                    .put("data", JSONObject().put("action", "update_presence").toString()),
            )
        }
        presenceRunnable = object : Runnable {
            override fun run() {
                if (disposed.get() || !connected.get()) return
                ping.run()
                main.postDelayed(this, 30_000L)
            }
        }
        ping.run()
        main.postDelayed(presenceRunnable!!, 30_000L)
    }

    private fun stopPresence() {
        presenceRunnable?.let { main.removeCallbacks(it) }
        presenceRunnable = null
    }

    private fun send(payload: JSONObject) {
        socket?.send(payload.toString())
    }

    private fun dispatch(event: String, data: Any?) {
        val effective = event.ifEmpty { event.replace('_', '.') }
        when (effective) {
            "message.created", "message_created", "message.updated", "message_updated" -> {
                val map = when (data) {
                    is JSONObject -> data
                    else -> null
                } ?: return
                onMessage?.invoke(map)
            }
            "conversation.typing_on", "conversation_typing_on" -> handleTyping(data, true)
            "conversation.typing_off", "conversation_typing_off" -> handleTyping(data, false)
            "conversation.status_changed", "conversation_status_changed" -> {
                val status = (data as? JSONObject)?.optString("status").orEmpty()
                if (status.isNotBlank()) onStatus?.invoke(status)
            }
        }
    }

    private fun handleTyping(data: Any?, on: Boolean) {
        if (data !is JSONObject) {
            onTyping?.invoke(on, null)
            return
        }
        val user = data.optJSONObject("user")
        var name: String? = null
        var isAgent = true
        if (user != null) {
            name = user.optString("available_name").ifBlank { user.optString("name") }.ifBlank { null }
            val t = user.optString("type").lowercase()
            if (t == "contact") isAgent = false
        }
        if (!isAgent) return
        onTyping?.invoke(on, name)
    }

    companion object {
        const val DEFAULT_CABLE_URL = "wss://support.lanicenter.com/cable"
    }
}
