package com.lanicenter.supplier

import android.content.Context
import java.util.Locale
import kotlin.coroutines.cancellation.CancellationException
import kotlin.math.round
import kotlinx.coroutines.delay
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import org.json.JSONTokener

// Lani Counter online queue.
// Same orders, status machine, and local store as the supplier Dart counter.
// CounterSync.flush waits 2 seconds, then drops queued sales and shelf counts.
// That call does not use an HTTP endpoint.

data class SaleLine(
    val productId: String,
    val name: String,
    val unitIqd: Int,
    val qty: Int,
    val stock: Int,
    val note: String = "",
) {
    val outOfStock: Boolean get() = stock <= 0
    val lineIqd: Int get() = unitIqd * qty

    fun toJson(): JSONObject {
        return JSONObject()
            .put("productId", productId)
            .put("name", name)
            .put("unitIqd", unitIqd)
            .put("qty", qty)
            .put("stock", stock)
            .put("note", note)
    }

    companion object {
        fun fromJson(json: JSONObject): SaleLine {
            return SaleLine(
                productId = jsonString(if (json.isNull("productId")) null else json.opt("productId")),
                name = jsonString(if (json.isNull("name")) null else json.opt("name")),
                unitIqd = jsonInt(if (json.isNull("unitIqd")) null else json.opt("unitIqd")),
                qty = jsonInt(if (json.isNull("qty")) null else json.opt("qty")),
                stock = jsonInt(if (json.isNull("stock")) null else json.opt("stock")),
                note = jsonString(if (json.isNull("note")) null else json.opt("note")),
            )
        }
    }
}

data class OnlineOrder(
    val id: String,
    val customerName: String,
    val phone: String,
    val address: String,
    val paid: Boolean,
    val lines: List<SaleLine>,
    val status: String = "new",
) {
    val reservesStock: Boolean get() = status != "handed"

    fun toJson(): JSONObject {
        val rows = JSONArray()
        for (line in lines) rows.put(line.toJson())
        return JSONObject()
            .put("id", id)
            .put("customerName", customerName)
            .put("phone", phone)
            .put("address", address)
            .put("paid", paid)
            .put("status", status)
            .put("lines", rows)
    }

    companion object {
        fun fromJson(json: JSONObject): OnlineOrder {
            val raw = if (json.isNull("lines")) null else json.opt("lines")
            val lines = ArrayList<SaleLine>()
            if (raw is JSONArray) {
                for (index in 0 until raw.length()) {
                    val row = raw.optJSONObject(index) ?: continue
                    lines.add(SaleLine.fromJson(row))
                }
            }
            val status = if (json.isNull("status")) "new" else jsonString(json.opt("status"))
            return OnlineOrder(
                id = jsonString(if (json.isNull("id")) null else json.opt("id")),
                customerName = jsonString(if (json.isNull("customerName")) null else json.opt("customerName")),
                phone = jsonString(if (json.isNull("phone")) null else json.opt("phone")),
                address = jsonString(if (json.isNull("address")) null else json.opt("address")),
                paid = jsonBool(if (json.isNull("paid")) null else json.opt("paid")),
                lines = lines,
                status = status,
            )
        }

        fun demo(): List<OnlineOrder> {
            return listOf(
                OnlineOrder(
                    id = "1042",
                    customerName = "لانە",
                    phone = "+9647501112233",
                    address = "سلێمانی، سەروە",
                    paid = true,
                    lines = listOf(SaleLine(productId = "fav-tea", name = "چا", unitIqd = 100000, qty = 12, stock = 12)),
                    status = "new",
                ),
                OnlineOrder(
                    id = "1043",
                    customerName = "ئارام",
                    phone = "+9647704445566",
                    address = "ھەولێر، ئیتاڵی شاری ١",
                    paid = false,
                    lines = listOf(SaleLine(productId = "fav-bread", name = "نان", unitIqd = 1500, qty = 2, stock = 40)),
                    status = "packing",
                ),
                OnlineOrder(
                    id = "1048",
                    customerName = "شنیا",
                    phone = "+9647509998877",
                    address = "دھۆک، نۆھەدرا",
                    paid = false,
                    lines = listOf(SaleLine(productId = "fav-oil", name = "ڕۆن", unitIqd = 2500000, qty = 1, stock = 0)),
                    status = "ready",
                ),
            )
        }
    }
}

enum class CounterRole {
    owner,
    counter,
    shelf,
    driver,
    books,
}

sealed class OnlineQueueBody {
    abstract val actionEnabled: Boolean

    data object Loading : OnlineQueueBody() {
        override val actionEnabled: Boolean = false
    }

    data object Locked : OnlineQueueBody() {
        override val actionEnabled: Boolean = false
    }

    data object Failed : OnlineQueueBody() {
        override val actionEnabled: Boolean = true
    }

    data class Empty(override val actionEnabled: Boolean) : OnlineQueueBody()

    data class Rows(override val actionEnabled: Boolean) : OnlineQueueBody()
}

data class OnlineQueueCard(
    val orderId: String,
    val title: String,
    val statusKey: String?,
    val statusLabel: String,
    val lines: List<String>,
    val actionKey: String?,
    val actionLabel: String?,
)

class OnlineQueueStoreException(message: String) : IllegalStateException(message)

object OnlineQueueText {
    const val title = "counter_online"
    const val empty = "counter_online_empty"
    const val sync = "counter_sync"
    const val syncFailed = "counter_sync_failed"
    const val notRole = "counter_not_role"
    const val retry = "retry"
    const val statusNew = "counter_status_new"
    const val statusPacking = "counter_status_packing"
    const val statusReady = "counter_status_ready"
    const val statusOut = "counter_status_out"

    fun text(key: String, lang: String): String {
        val pack = table[lang]
        if (pack != null && pack.containsKey(key)) return pack.getValue(key)
        val english = table.getValue("en")
        return english[key] ?: key
    }

    private val table: Map<String, Map<String, String>> = mapOf(
        "en" to mapOf(
            title to "Online orders",
            empty to "No online order is waiting.",
            statusNew to "New",
            statusPacking to "Packing",
            statusReady to "Ready",
            statusOut to "Out with the driver",
            sync to "Send waiting sales",
            syncFailed to "The waiting sales did not send.",
            notRole to "This screen is for the person on the counter.",
            retry to "Retry",
        ),
        "ckb" to mapOf(
            title to "داواکاریی ئەپ",
            empty to "ھیچ داواکارییەکی ئەپ چاوەڕێ نییە.",
            statusNew to "نوێ",
            statusPacking to "ئامادەکردن",
            statusReady to "ئامادەیە",
            statusOut to "لەگەڵ شۆفێردایە",
            sync to "فرۆشتنی چاوەڕوان بنێرە",
            syncFailed to "فرۆشتنی چاوەڕوان نەنێردرا.",
            notRole to "تەنھا کەسی Lani Counter دەتوانێت ئەم پەڕەیە ببینێت.",
            retry to "ھەوڵ بدەرەوە",
        ),
        "bad" to mapOf(
            title to "داخوازییا ئۆنلاین",
            empty to "چ داخوازییا ئۆنلاین چاڤەڕێ نینە.",
            statusNew to "نوێ",
            statusPacking to "ئامادەکرن",
            statusReady to "ئامادەیە",
            statusOut to "ل گەل شۆفێری",
            sync to "فرۆتنا چاڤەڕێ بنێرە",
            syncFailed to "فرۆتنا چاڤەڕێ نەھاتە ھنارتن.",
            notRole to "ئەڤ شاشە بو کەسێ کاشێرە.",
            retry to "ھەوڵ بدەرەوە",
        ),
        "ar" to mapOf(
            title to "طلبات أونلاين",
            empty to "لا يوجد طلب أونلاين بالانتظار.",
            statusNew to "جديد",
            statusPacking to "تجهيز",
            statusReady to "جاهز",
            statusOut to "مع السائق",
            sync to "أرسل المبيعات المنتظرة",
            syncFailed to "لم تُرسل المبيعات المنتظرة.",
            notRole to "هذه الشاشة للشخص على الكاشير.",
            retry to "إعادة المحاولة",
        ),
    )
}

object OnlineQueue {
    const val flushEmpty = "empty"
    const val skeletonRows = 4
    val nextStatus = mapOf("new" to "packing", "packing" to "ready")

    fun storageKey(sellerId: String): String = "flutter.lani_counter_v1_$sellerId"

    fun resolveSellerId(sellerId: String?, userId: String?): String {
        val chosen = sellerId ?: userId ?: "local"
        val trimmed = chosen.trim()
        return if (trimmed.isEmpty()) "local" else trimmed
    }

    fun counterRoleOf(signedIn: Boolean, role: String, fullAccess: Boolean): CounterRole {
        if (!signedIn) return CounterRole.counter
        if (fullAccess || role == "SUPER_ADMIN" || role == "ADMIN") return CounterRole.owner
        val lowered = role.lowercase(Locale.ROOT)
        if (lowered.contains("account")) return CounterRole.books
        if (lowered.contains("driver")) return CounterRole.driver
        if (lowered.contains("stock") || lowered.contains("shelf")) return CounterRole.shelf
        return CounterRole.counter
    }

    fun counterCanSell(role: CounterRole): Boolean {
        return role == CounterRole.owner || role == CounterRole.counter
    }

    fun visible(orders: List<OnlineOrder>): List<OnlineOrder> {
        return orders.filter { it.status != "handed" }
    }

    fun reservedQty(orders: List<OnlineOrder>, productId: String): Int {
        var qty = 0
        for (order in orders) {
            if (!order.reservesStock) continue
            for (line in order.lines) {
                if (line.productId == productId) qty += line.qty
            }
        }
        return qty
    }

    fun statusKey(status: String): String? {
        return when (status) {
            "new" -> OnlineQueueText.statusNew
            "packing" -> OnlineQueueText.statusPacking
            "ready" -> OnlineQueueText.statusReady
            "out" -> OnlineQueueText.statusOut
            else -> null
        }
    }

    fun actionKey(status: String): String? {
        return when (status) {
            "new" -> OnlineQueueText.statusPacking
            "packing" -> OnlineQueueText.statusReady
            else -> null
        }
    }

    fun boot(context: Context, sellerId: String): List<OnlineOrder> {
        val root = loadRoot(context, sellerId)
        if (jsonBool(if (root.isNull("onlineSeeded")) null else root.opt("onlineSeeded"))) {
            return parseOrders(root.opt("onlineOrders"))
        }
        val seeded = OnlineOrder.demo()
        root.put("onlineOrders", ordersJson(seeded))
        root.put("onlineSeeded", true)
        saveRoot(context, sellerId, root)
        return seeded
    }

    fun advanceOnline(context: Context, sellerId: String, orderId: String): List<OnlineOrder> {
        return update(context, sellerId) { order ->
            val status = nextStatus[order.status]
            if (order.id == orderId && status != null) order.copy(status = status) else order
        }
    }

    fun handOver(context: Context, sellerId: String, orderId: String): List<OnlineOrder> {
        return update(context, sellerId) { order ->
            if (order.id == orderId) order.copy(status = "handed") else order
        }
    }

    fun markOut(context: Context, sellerId: String, orderId: String): List<OnlineOrder> {
        return update(context, sellerId) { order ->
            if (order.id == orderId && order.status == "ready") order.copy(status = "out") else order
        }
    }

    suspend fun flush(context: Context, sellerId: String): String? {
        val saleIds = pendingIds(loadRoot(context, sellerId), "sales")
        val movementIds = pendingIds(loadRoot(context, sellerId), "movements")
        if (saleIds.isEmpty() && movementIds.isEmpty()) return flushEmpty
        delay(2_000)
        if (saleIds.isNotEmpty()) remove(context, sellerId, "sales", saleIds.toSet())
        if (movementIds.isNotEmpty()) remove(context, sellerId, "movements", movementIds.toSet())
        return null
    }

    private fun update(
        context: Context,
        sellerId: String,
        change: (OnlineOrder) -> OnlineOrder,
    ): List<OnlineOrder> {
        val updated = boot(context, sellerId).map(change)
        writeOrders(context, sellerId, updated)
        return updated
    }

    private fun writeOrders(context: Context, sellerId: String, orders: List<OnlineOrder>) {
        val root = loadRoot(context, sellerId)
        root.put("onlineOrders", ordersJson(orders))
        root.put("onlineSeeded", true)
        saveRoot(context, sellerId, root)
    }

    private fun ordersJson(orders: List<OnlineOrder>): JSONArray {
        val rows = JSONArray()
        for (order in orders) rows.put(order.toJson())
        return rows
    }

    private fun pendingIds(root: JSONObject, key: String): List<String> {
        val raw = if (root.isNull(key)) null else root.opt(key)
        if (raw !is JSONArray) return emptyList()
        val ids = ArrayList<String>()
        for (index in 0 until raw.length()) {
            val row = raw.optJSONObject(index) ?: continue
            val status = if (row.isNull("status")) "queued" else jsonString(row.opt("status"))
            if (status == "queued") {
                ids.add(jsonString(if (row.isNull("id")) null else row.opt("id")))
            }
        }
        return ids
    }

    private fun remove(context: Context, sellerId: String, key: String, ids: Set<String>) {
        if (ids.isEmpty()) return
        val root = loadRoot(context, sellerId)
        root.put(key, filtered(if (root.isNull(key)) null else root.opt(key), ids))
        saveRoot(context, sellerId, root)
    }

    private fun filtered(raw: Any?, ids: Set<String>): JSONArray {
        val next = JSONArray()
        if (raw !is JSONArray) return next
        for (index in 0 until raw.length()) {
            val row = raw.optJSONObject(index) ?: continue
            val id = jsonString(if (row.isNull("id")) null else row.opt("id"))
            if (id in ids) continue
            next.put(row)
        }
        return next
    }

    private fun parseOrders(raw: Any?): List<OnlineOrder> {
        if (raw !is JSONArray) return emptyList()
        val orders = ArrayList<OnlineOrder>()
        for (index in 0 until raw.length()) {
            val row = raw.optJSONObject(index) ?: continue
            orders.add(OnlineOrder.fromJson(row))
        }
        return orders
    }

    private fun loadRoot(context: Context, sellerId: String): JSONObject {
        val raw = prefs(context).getString(storageKey(sellerId), null)
        if (raw.isNullOrEmpty()) return JSONObject()
        val parsed = try {
            JSONTokener(raw).nextValue()
        } catch (error: JSONException) {
            throw OnlineQueueStoreException("unreadable")
        }
        return if (parsed is JSONObject) parsed else JSONObject()
    }

    private fun saveRoot(context: Context, sellerId: String, root: JSONObject) {
        val wrote = prefs(context).edit().putString(storageKey(sellerId), root.toString()).commit()
        if (!wrote) throw OnlineQueueStoreException("unwritable")
    }

    private fun prefs(context: Context) =
        context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
}

class OnlineQueueModel(context: Context) {
    private val app = context.applicationContext
    var ready: Boolean = false
        private set
    var syncing: Boolean = false
        private set
    var syncError: Boolean = false
        private set
    var canSell: Boolean = true
        private set
    var sellerId: String = "local"
        private set
    var orders: List<OnlineOrder> = emptyList()
        private set
    private var alive = true

    val visible: List<OnlineOrder> get() = OnlineQueue.visible(orders)

    val body: OnlineQueueBody
        get() {
            if (!ready) return OnlineQueueBody.Loading
            if (!canSell) return OnlineQueueBody.Locked
            if (syncError) return OnlineQueueBody.Failed
            if (visible.isEmpty()) return OnlineQueueBody.Empty(actionEnabled = !syncing)
            return OnlineQueueBody.Rows(actionEnabled = !syncing)
        }

    fun close() {
        alive = false
    }

    fun boot(sellerId: String?, userId: String?, role: String, fullAccess: Boolean, signedIn: Boolean) {
        this.sellerId = OnlineQueue.resolveSellerId(sellerId, userId)
        canSell = OnlineQueue.counterCanSell(OnlineQueue.counterRoleOf(signedIn, role, fullAccess))
        orders = OnlineQueue.boot(app, this.sellerId)
        ready = true
    }

    fun reservedQty(productId: String): Int = OnlineQueue.reservedQty(orders, productId)

    fun advance(orderId: String) {
        orders = OnlineQueue.advanceOnline(app, sellerId, orderId)
    }

    fun handOver(orderId: String) {
        orders = OnlineQueue.handOver(app, sellerId, orderId)
    }

    fun markOut(orderId: String) {
        orders = OnlineQueue.markOut(app, sellerId, orderId)
    }

    suspend fun sync() {
        if (syncing || !alive) return
        syncing = true
        syncError = false
        try {
            OnlineQueue.flush(app, sellerId)
            if (!alive) return
            syncing = false
        } catch (error: CancellationException) {
            throw error
        } catch (_: Exception) {
            if (!alive) return
            syncing = false
            syncError = true
        }
    }

    fun cards(lang: String): List<OnlineQueueCard> {
        return visible.map { order ->
            val key = OnlineQueue.statusKey(order.status)
            val action = OnlineQueue.actionKey(order.status)
            OnlineQueueCard(
                orderId = order.id,
                title = "#${order.id}  ${order.customerName}",
                statusKey = key,
                statusLabel = if (key == null) order.status else OnlineQueueText.text(key, lang),
                lines = order.lines.map { "${it.qty}  ${it.name}" },
                actionKey = action,
                actionLabel = if (action == null) null else OnlineQueueText.text(action, lang),
            )
        }
    }

    fun banner(lang: String): String? {
        return when (body) {
            is OnlineQueueBody.Locked -> OnlineQueueText.text(OnlineQueueText.notRole, lang)
            is OnlineQueueBody.Failed -> OnlineQueueText.text(OnlineQueueText.syncFailed, lang)
            is OnlineQueueBody.Empty -> OnlineQueueText.text(OnlineQueueText.empty, lang)
            else -> null
        }
    }

    fun actionTitle(lang: String): String? {
        return when (body) {
            is OnlineQueueBody.Failed -> OnlineQueueText.text(OnlineQueueText.retry, lang)
            is OnlineQueueBody.Empty, is OnlineQueueBody.Rows -> OnlineQueueText.text(OnlineQueueText.sync, lang)
            else -> null
        }
    }
}

private fun jsonBool(raw: Any?): Boolean = raw is Boolean && raw

private fun jsonInt(raw: Any?): Int {
    return when (raw) {
        null, JSONObject.NULL -> 0
        is Boolean -> 0
        is Int -> raw
        is Long -> {
            if (raw > Int.MAX_VALUE) Int.MAX_VALUE
            else if (raw < Int.MIN_VALUE) Int.MIN_VALUE
            else raw.toInt()
        }
        is Double -> doubleToInt(raw)
        is Float -> doubleToInt(raw.toDouble())
        is Number -> doubleToInt(raw.toDouble())
        else -> raw.toString().toIntOrNull() ?: 0
    }
}

private fun doubleToInt(value: Double): Int {
    if (value.isNaN() || value.isInfinite()) return 0
    val rounded = round(value)
    if (rounded > Int.MAX_VALUE) return Int.MAX_VALUE
    if (rounded < Int.MIN_VALUE) return Int.MIN_VALUE
    return rounded.toInt()
}

private fun jsonString(raw: Any?): String {
    return when (raw) {
        null, JSONObject.NULL -> ""
        is String -> raw
        is Boolean -> if (raw) "true" else "false"
        is Double -> {
            if (raw.isNaN() || raw.isInfinite()) "0"
            else if (raw % 1.0 == 0.0 && raw <= Long.MAX_VALUE.toDouble() && raw >= Long.MIN_VALUE.toDouble()) {
                raw.toLong().toString()
            } else {
                raw.toString()
            }
        }
        is Float -> jsonString(raw.toDouble())
        is Number -> raw.toString()
        else -> raw.toString()
    }
}
