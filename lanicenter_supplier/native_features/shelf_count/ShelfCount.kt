package com.lanicenter.supplier

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.time.Instant
import java.time.LocalDateTime
import java.time.OffsetDateTime
import java.time.ZoneId
import java.util.Locale
import kotlin.math.abs
import kotlin.math.floor

// Port of shelf count: count_screen.dart, stock_movement.dart, CounterNotifier.recordCount.

enum class CounterRole {
    owner,
    counter,
    shelf,
    driver,
    books,
    ;

    val canCount: Boolean
        get() = this == owner || this == shelf
}

data class CounterProduct(
    val id: String,
    val nameCkb: String,
    val nameEn: String,
    val nameAr: String,
    val priceIqd: Int,
    val stock: Int,
) {
    fun nameFor(lang: String): String {
        if (lang == "en") {
            val english = nameEn.trim()
            if (english.isNotEmpty()) return english
        }
        if (lang == "ar") {
            val arabic = nameAr.trim()
            if (arabic.isNotEmpty()) return arabic
        }
        val sorani = nameCkb.trim()
        if (sorani.isNotEmpty()) return sorani
        val english = nameEn.trim()
        if (english.isNotEmpty()) return english
        return nameAr.trim()
    }

    fun toJson(): JSONObject {
        return JSONObject()
            .put("id", id)
            .put("nameCkb", nameCkb)
            .put("nameEn", nameEn)
            .put("nameAr", nameAr)
            .put("priceIqd", priceIqd)
            .put("stock", stock)
    }

    companion object {
        fun fromJson(json: JSONObject): CounterProduct {
            return CounterProduct(
                id = ShelfJson.string(json.opt("id")),
                nameCkb = ShelfJson.string(json.opt("nameCkb")),
                nameEn = ShelfJson.string(json.opt("nameEn")),
                nameAr = ShelfJson.string(json.opt("nameAr")),
                priceIqd = ShelfJson.roundInt(json.opt("priceIqd")),
                stock = ShelfJson.roundInt(json.opt("stock")),
            )
        }
    }
}

data class StockMovement(
    val id: String,
    val productId: String,
    val name: String,
    val previous: Int,
    val counted: Int,
    val at: Instant,
    val reason: String = "Counter Check",
    val status: String = "queued",
) {
    val difference: Int
        get() = counted - previous

    fun toJson(): JSONObject {
        return JSONObject()
            .put("id", id)
            .put("productId", productId)
            .put("name", name)
            .put("previous", previous)
            .put("counted", counted)
            .put("difference", difference)
            .put("reason", reason)
            .put("at", ShelfJson.iso(at))
            .put("status", status)
    }

    companion object {
        fun fromJson(json: JSONObject): StockMovement {
            return StockMovement(
                id = ShelfJson.string(json.opt("id")),
                productId = ShelfJson.string(json.opt("productId")),
                name = ShelfJson.string(json.opt("name")),
                previous = ShelfJson.roundInt(json.opt("previous")),
                counted = ShelfJson.roundInt(json.opt("counted")),
                at = ShelfJson.date(if (json.has("at")) json.opt("at") else null),
                reason = if (ShelfJson.missing(json, "reason")) "Counter Check" else ShelfJson.string(json.opt("reason")),
                status = if (ShelfJson.missing(json, "status")) "queued" else ShelfJson.string(json.opt("status")),
            )
        }
    }
}

data class ShelfCountState(
    val ready: Boolean = false,
    val loadingCatalog: Boolean = false,
    val busy: Boolean = false,
    val error: String = "",
    val notice: String = "",
    val query: String = "",
    val products: List<CounterProduct> = emptyList(),
    val role: CounterRole = CounterRole.counter,
) {
    val visible: List<CounterProduct>
        get() {
            val q = query.trim().lowercase(Locale.ROOT)
            if (q.isEmpty()) return products.take(12)
            return products.filter { product ->
                val blob = "${product.nameCkb} ${product.nameEn} ${product.nameAr}".lowercase(Locale.ROOT)
                blob.contains(q)
            }.take(30)
        }
}

enum class ShelfPhase {
    loading,
    locked,
    failed,
    empty,
    list,
    ;

    companion object {
        const val skeletonRows = 6
    }
}

data class CountPad(
    val digits: String = "",
    val saving: Boolean = false,
) {
    fun tap(key: String): CountPad {
        if (key == "c") return copy(digits = "")
        if (digits.length < maxDigits) return copy(digits = digits + key)
        return this
    }

    val counted: Int?
        get() = digits.toIntOrNull()

    val ready: Boolean
        get() = counted != null && !saving

    val display: String
        get() = if (digits.isEmpty()) "0" else digits

    fun beginConfirm(): Pair<CountPad, Int>? {
        val value = counted ?: return null
        if (saving) return null
        return copy(saving = true) to value
    }

    companion object {
        val keys = listOf("1", "2", "3", "4", "5", "6", "7", "8", "9", "c", "0")
        const val maxDigits = 6
        const val reason = "Counter Check"
    }
}

fun counterRoleOf(user: JSONObject?): CounterRole {
    if (user == null) return CounterRole.counter
    val role = if (ShelfJson.missing(user, "role")) "" else ShelfJson.string(user.opt("role"))
    val fullAccess = ShelfJson.bool(user.opt("fullAccess")) || role == "SUPER_ADMIN"
    val canAdmin = role == "SUPER_ADMIN" || role == "ADMIN"
    if (canAdmin || fullAccess) return CounterRole.owner
    val lowered = role.lowercase(Locale.ROOT)
    if (lowered.contains("account")) return CounterRole.books
    if (lowered.contains("driver")) return CounterRole.driver
    if (lowered.contains("stock") || lowered.contains("shelf")) return CounterRole.shelf
    return CounterRole.counter
}

fun shelfSellerId(user: JSONObject?): String {
    val seller = ShelfJson.optionalString(user, "sellerId")
    val id = ShelfJson.optionalString(user, "id")
    val picked = (seller ?: id ?: "local").trim()
    return if (picked.isEmpty()) "local" else picked
}

fun shelfPhase(state: ShelfCountState): ShelfPhase {
    if (!state.ready || (state.loadingCatalog && state.products.isEmpty())) return ShelfPhase.loading
    if (state.role != CounterRole.owner && state.role != CounterRole.shelf) return ShelfPhase.locked
    if (state.error.isNotEmpty() && state.products.isEmpty()) return ShelfPhase.failed
    if (state.visible.isEmpty()) return ShelfPhase.empty
    return ShelfPhase.list
}

class ShelfCount(
    context: Context,
    user: JSONObject?,
    baseURL: String = "https://api.lanicenter.com",
) {
    private val app = context.applicationContext
    val sellerId: String = shelfSellerId(user)
    val baseURL: String = baseURL.trim().trimEnd('/').ifEmpty { "https://api.lanicenter.com" }
    var state: ShelfCountState = ShelfCountState(role = counterRoleOf(user))
        private set
    var onChange: (() -> Unit)? = null

    val phase: ShelfPhase
        get() = shelfPhase(state)

    val showsSavedNotice: Boolean
        get() = phase == ShelfPhase.list && state.notice == "counted"

    fun text(key: String, lang: String): String = ShelfCopy.tr(key, lang)

    fun shelfLine(stock: Int, lang: String): String = "${text("counter_on_shelf", lang)} $stock"

    fun boot() {
        state = state.copy(products = ShelfDisk.catalog(app, sellerId), ready = true)
        publish()
    }

    suspend fun start(token: String, lang: String) {
        boot()
        refreshCatalog(token, lang)
    }

    fun setQuery(value: String) {
        state = state.copy(query = value)
        publish()
    }

    fun setBusy(value: Boolean) {
        state = state.copy(busy = value)
        publish()
    }

    suspend fun refreshCatalog(token: String, lang: String) {
        state = state.copy(loadingCatalog = true, error = "")
        publish()
        val loaded = withContext(Dispatchers.IO) {
            try {
                ShelfHttp.get(baseURL, productsPath, productsQuery, token, lang)
            } catch (error: ShelfHttpException) {
                error
            }
        }
        if (loaded is JSONArray || loaded is JSONObject) {
            val products = ShelfJson.products(loaded)
            state = state.copy(loadingCatalog = false, products = products)
            ShelfDisk.writeCatalog(app, sellerId, products)
        } else {
            val message = if (loaded is ShelfHttpException) loaded.message else ShelfCopy.fallback("err_generic")
            state = state.copy(
                loadingCatalog = false,
                error = if (state.products.isEmpty()) message.orEmpty() else "",
            )
        }
        publish()
    }

    fun recordCount(product: CounterProduct, counted: Int, lang: String) {
        if (state.busy || counted < 0) return
        val movement = StockMovement(
            id = ShelfJson.nowId(),
            productId = product.id,
            name = product.nameFor(lang),
            previous = product.stock,
            counted = counted,
            at = Instant.now(),
        )
        val products = state.products.toMutableList()
        val index = products.indexOfFirst { it.id == product.id }
        if (index >= 0) {
            products[index] = CounterProduct(
                id = product.id,
                nameCkb = product.nameCkb,
                nameEn = product.nameEn,
                nameAr = product.nameAr,
                priceIqd = product.priceIqd,
                stock = counted,
            )
        }
        state = state.copy(products = products, notice = "counted")
        ShelfDisk.addMovement(app, sellerId, movement, products)
        publish()
    }

    fun confirm(pad: CountPad, product: CounterProduct, lang: String): CountPad? {
        val (next, counted) = pad.beginConfirm() ?: return null
        recordCount(product, counted, lang)
        return next
    }

    fun pendingMovements(): List<StockMovement> {
        return ShelfDisk.movements(app, sellerId).filter { it.status == "queued" }
    }

    fun removeSyncedMovements(ids: Collection<String>) {
        ShelfDisk.removeMovements(app, sellerId, ids)
    }

    private fun publish() {
        onChange?.invoke()
    }

    companion object {
        const val route = "/counter/shelf"
        const val productsPath = "/api/products"
        val productsQuery: Map<String, String> = linkedMapOf(
            "lite" to "1",
            "page" to "1",
            "pageSize" to "500",
            "sort" to "name:asc",
        )
        const val storagePrefix = "flutter.lani_counter_v1_"
    }
}

object ShelfCopy {
    fun tr(key: String, lang: String): String {
        val code = shelfLang(lang)
        return table[code]?.get(key) ?: table["en"]?.get(key) ?: key
    }

    fun fallback(key: String): String = errors[key] ?: key

    private fun shelfLang(raw: String): String {
        return when (raw.trim().lowercase(Locale.ROOT)) {
            "en" -> "en"
            "ar" -> "ar"
            "bad", "badini", "bahdini" -> "bad"
            else -> "ckb"
        }
    }

    val errors = mapOf(
        "err_network" to "Network problem. Please try again.",
        "err_timeout" to "The server took too long. Please try again.",
        "err_unauthorized" to "Please sign in again.",
        "err_forbidden" to "You do not have permission for this action.",
        "err_not_found" to "This could not be found. Try again later.",
        "err_generic" to "Something went wrong. Try again.",
        "err_payload_too_large" to "Image is too large for upload. Try a smaller photo or fewer images.",
    )

    private val table = mapOf(
        "en" to mapOf(
            "counter_shelf" to "Shelf count",
            "counter_shelf_only" to "This screen is for the shelf or the owner.",
            "counter_search" to "Search products",
            "counter_search_empty" to "No product matches that search.",
            "counter_on_shelf" to "On the shelf",
            "counter_count_saved" to "The count is saved and waiting to send.",
            "counter_count_confirm" to "Save count",
            "counter_load_failed" to "The product list did not load.",
            "retry" to "Retry",
        ),
        "ckb" to mapOf(
            "counter_shelf" to "ژماردنی ڕەفە",
            "counter_shelf_only" to "ئەم پەڕەیە بۆ کەسی ڕەفە یان خاوەنە.",
            "counter_search" to "گەڕان لە کاڵاکان",
            "counter_search_empty" to "ھیچ کاڵایەک بەم گەڕانە نەدۆزرایەوە.",
            "counter_on_shelf" to "لەسەر ڕەفە",
            "counter_count_saved" to "ژماردنەکە تۆمار کرا و چاوەڕێی ناردنە.",
            "counter_count_confirm" to "ژماردنەکە تۆمار بکە",
            "counter_load_failed" to "لیستی کاڵاکان نەھات.",
            "retry" to "ھەوڵ بدەرەوە",
        ),
        "bad" to mapOf(
            "counter_shelf" to "ژمێرینا ڕەفێ",
            "counter_shelf_only" to "ئەڤ شاشە بو ڕەفێ یان خاوەنی یە.",
            "counter_search" to "گەڕیان د کاڵایان",
            "counter_search_empty" to "چ کاڵا ب ڤێ گەڕیانێ نەھاتنە دیتن.",
            "counter_on_shelf" to "ل سەر ڕەفێ",
            "counter_count_saved" to "ژمێرین ھاتە تۆمارکرن و چاڤەڕێیا ھنارتنێ یە.",
            "counter_count_confirm" to "ژمێرینێ تۆمار بکە",
            "counter_load_failed" to "لیستا کاڵایان نەھات.",
            "retry" to "ھەوڵ بدەرەوە",
        ),
        "ar" to mapOf(
            "counter_shelf" to "عد الرف",
            "counter_shelf_only" to "هذه الشاشة للرف أو للمالك.",
            "counter_search" to "ابحث عن المنتجات",
            "counter_search_empty" to "لا يوجد منتج يطابق البحث.",
            "counter_on_shelf" to "على الرف",
            "counter_count_saved" to "تم حفظ العد وهو بانتظار الإرسال.",
            "counter_count_confirm" to "حفظ العد",
            "counter_load_failed" to "تعذر تحميل قائمة المنتجات.",
            "retry" to "إعادة المحاولة",
        ),
    )
}

private object ShelfJson {
    fun missing(json: JSONObject, key: String): Boolean = !json.has(key) || json.isNull(key)

    fun bool(value: Any?): Boolean = value is Boolean && value

    fun string(value: Any?): String {
        if (value == null || value == JSONObject.NULL) return ""
        return when (value) {
            is String -> value
            is Boolean -> if (value) "true" else "false"
            is Double -> {
                if (value.isNaN() || value.isInfinite()) ""
                else if (value % 1.0 == 0.0) value.toLong().toString()
                else value.toString()
            }
            is Float -> string(value.toDouble())
            else -> value.toString()
        }
    }

    fun optionalString(json: JSONObject?, key: String): String? {
        if (json == null || missing(json, key)) return null
        return string(json.opt(key))
    }

    fun double(value: Any?): Double {
        if (value == null || value == JSONObject.NULL || value is Boolean) return 0.0
        return when (value) {
            is Number -> value.toDouble()
            is String -> value.trim().toDoubleOrNull() ?: 0.0
            else -> 0.0
        }
    }

    fun truncInt(value: Any?): Int {
        if (value == null || value == JSONObject.NULL || value is Boolean) return 0
        return when (value) {
            is Int -> value
            is Long -> value.coerceIn(Int.MIN_VALUE.toLong(), Int.MAX_VALUE.toLong()).toInt()
            is Double -> if (value.isNaN() || value.isInfinite()) 0 else value.toInt()
            is Float -> truncInt(value.toDouble())
            is Number -> truncInt(value.toDouble())
            is String -> value.toIntOrNull() ?: 0
            else -> 0
        }
    }

    fun roundInt(value: Any?): Int {
        if (value == null || value == JSONObject.NULL || value is Boolean) return 0
        return when (value) {
            is Int -> value
            is Long -> truncInt(value)
            is Double -> roundHalfAway(value)
            is Float -> roundHalfAway(value.toDouble())
            is Number -> roundHalfAway(value.toDouble())
            is String -> value.toIntOrNull() ?: 0
            else -> 0
        }
    }

    fun roundPrice(value: Double): Int {
        val rounded = roundHalfAway(value)
        return if (rounded < 0) 0 else rounded
    }

    fun present(json: JSONObject, vararg keys: String): Any? {
        for (key in keys) {
            if (!missing(json, key)) return json.opt(key)
        }
        return null
    }

    fun products(json: Any): List<CounterProduct> {
        val rows = when (json) {
            is JSONArray -> json
            is JSONObject -> json.optJSONArray("items") ?: JSONArray()
            else -> JSONArray()
        }
        val out = ArrayList<CounterProduct>()
        for (index in 0 until rows.length()) {
            val row = rows.optJSONObject(index) ?: continue
            val product = product(row) ?: continue
            out.add(product)
        }
        return out
    }

    fun nowId(): String {
        val now = Instant.now()
        val micros = now.epochSecond * 1_000_000L + now.nano / 1_000L
        return micros.toString()
    }

    fun iso(date: Instant): String {
        val zoned = date.atZone(ZoneId.systemDefault())
        return String.format(
            Locale.US,
            "%04d-%02d-%02dT%02d:%02d:%02d.%06d",
            zoned.year,
            zoned.monthValue,
            zoned.dayOfMonth,
            zoned.hour,
            zoned.minute,
            zoned.second,
            zoned.nano / 1_000,
        )
    }

    fun date(value: Any?): Instant {
        val text = string(value)
        if (text.isEmpty() || text == "null") return Instant.now()
        return parseDate(text) ?: Instant.now()
    }

    private fun product(json: JSONObject): CounterProduct? {
        val sku = string(json.opt("sku")).trim()
        val idRaw = string(json.opt("id")).trim()
        val id = if (sku.isEmpty()) idRaw else sku
        if (id.isEmpty()) return null
        var tiers = tiersFrom(json.optJSONArray("priceTiers"))
        if (tiers.isEmpty()) {
            val retail = double(present(json, "retailPriceUsd", "retailPrice"))
            val wholesale = double(present(json, "wholesalePriceUsd", "wholesalePrice"))
            val divider = double(present(json, "dividerPriceUsd", "dividerPrice"))
            if (retail > 0) tiers = tiers + Tier(1, retail)
            if (wholesale > 0) {
                var moq = truncInt(json.opt("wholesaleMoq"))
                if (moq < 1) moq = 1
                tiers = tiers + Tier(moq, wholesale)
            }
            if (divider > 0) {
                var moq = truncInt(json.opt("dividerMoq"))
                if (moq < 1) moq = 1
                tiers = tiers + Tier(moq, divider)
            }
        }
        val price = if (tiers.isEmpty()) 0 else roundPrice(tiers[0].price)
        val stockRaw = stock(json)
        return CounterProduct(
            id = id,
            nameCkb = string(json.opt("nameCkb")),
            nameEn = string(json.opt("nameEn")),
            nameAr = string(json.opt("nameAr")),
            priceIqd = price,
            stock = if (stockRaw < 0) 0 else stockRaw,
        )
    }

    private data class Tier(val moq: Int, val price: Double)

    private fun tiersFrom(raw: JSONArray?): List<Tier> {
        if (raw == null) return emptyList()
        val out = ArrayList<Tier>()
        val seen = HashSet<Int>()
        for (index in 0 until raw.length()) {
            val row = raw.optJSONObject(index) ?: continue
            val price = double(present(row, "price", "unitPrice"))
            if (price <= 0) continue
            var moq = truncInt(present(row, "moq", "minQty", "qty"))
            if (moq < 1) moq = 1
            if (!seen.add(moq)) continue
            out.add(Tier(moq, price))
            if (out.size >= 5) break
        }
        return out.sortedBy { it.moq }
    }

    private fun stock(json: JSONObject): Int {
        val variants = json.optJSONArray("variants")
        if (variants != null && variants.length() > 0) {
            var sum = 0
            for (index in 0 until variants.length()) {
                val row = variants.optJSONObject(index) ?: continue
                val count = truncInt(row.opt("stock"))
                sum += if (count < 0) 0 else count
            }
            return sum
        }
        val suly = truncInt(present(json, "stockSuly", "stock"))
        val erbil = truncInt(json.opt("stockErbil"))
        val combined = suly + erbil
        return if (combined > 0) combined else suly
    }

    private fun roundHalfAway(value: Double): Int {
        if (value.isNaN() || value.isInfinite()) return 0
        val sign = if (value < 0) -1 else 1
        val magnitude = floor(abs(value) + 0.5)
        if (magnitude >= Int.MAX_VALUE) {
            return if (sign < 0) Int.MIN_VALUE else Int.MAX_VALUE
        }
        return sign * magnitude.toInt()
    }

    private fun parseDate(text: String): Instant? {
        return try {
            val hasZone = text.endsWith("Z") ||
                text.contains('+') ||
                text.lastIndexOf('-') > 7
            if (hasZone) {
                OffsetDateTime.parse(text).toInstant()
            } else {
                LocalDateTime.parse(text).atZone(ZoneId.systemDefault()).toInstant()
            }
        } catch (_: Exception) {
            null
        }
    }
}

private object ShelfDisk {
    fun catalog(context: Context, sellerId: String): List<CounterProduct> {
        val raw = load(context, sellerId).optJSONArray("catalog") ?: return emptyList()
        val out = ArrayList<CounterProduct>()
        for (index in 0 until raw.length()) {
            val row = raw.optJSONObject(index) ?: continue
            out.add(CounterProduct.fromJson(row))
        }
        return out
    }

    fun writeCatalog(context: Context, sellerId: String, products: List<CounterProduct>) {
        val root = load(context, sellerId)
        root.put("catalog", catalogArray(products))
        save(context, sellerId, root)
    }

    fun movements(context: Context, sellerId: String): List<StockMovement> {
        return rawMovements(load(context, sellerId)).map { StockMovement.fromJson(it) }
    }

    fun addMovement(
        context: Context,
        sellerId: String,
        movement: StockMovement,
        products: List<CounterProduct>,
    ) {
        val root = load(context, sellerId)
        val rows = JSONArray()
        for (row in rawMovements(root)) {
            if (ShelfJson.string(row.opt("id")) == movement.id) continue
            rows.put(row)
        }
        rows.put(movement.toJson())
        root.put("movements", rows)
        root.put("catalog", catalogArray(products))
        save(context, sellerId, root)
    }

    fun removeMovements(context: Context, sellerId: String, ids: Collection<String>) {
        val done = ids.toSet()
        if (done.isEmpty()) return
        val root = load(context, sellerId)
        val rows = JSONArray()
        for (row in rawMovements(root)) {
            if (done.contains(ShelfJson.string(row.opt("id")))) continue
            rows.put(row)
        }
        root.put("movements", rows)
        save(context, sellerId, root)
    }

    private fun catalogArray(products: List<CounterProduct>): JSONArray {
        val rows = JSONArray()
        for (product in products) rows.put(product.toJson())
        return rows
    }

    private fun rawMovements(root: JSONObject): List<JSONObject> {
        val raw = root.optJSONArray("movements") ?: return emptyList()
        val out = ArrayList<JSONObject>()
        for (index in 0 until raw.length()) {
            val row = raw.optJSONObject(index) ?: continue
            out.add(row)
        }
        return out
    }

    private fun load(context: Context, sellerId: String): JSONObject {
        val raw = prefs(context).getString(ShelfCount.storagePrefix + sellerId, null) ?: return JSONObject()
        return try {
            JSONObject(raw)
        } catch (_: Exception) {
            JSONObject()
        }
    }

    private fun save(context: Context, sellerId: String, root: JSONObject) {
        prefs(context).edit().putString(ShelfCount.storagePrefix + sellerId, root.toString()).commit()
    }

    private fun prefs(context: Context) =
        context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
}

private class ShelfHttpException(message: String) : Exception(message)

private object ShelfHttp {
    fun get(
        baseURL: String,
        path: String,
        query: Map<String, String>,
        token: String,
        lang: String,
    ): Any {
        var attempt = 0
        while (true) {
            val fetch = once(baseURL, path, query, token, lang)
            if (fetch.json != null) return fetch.json
            val max = if (fetch.status == 429) 2 else 3
            val transient = fetch.timedOut || fetch.network ||
                fetch.status == 408 || fetch.status == 429 || (fetch.status ?: 0) >= 500
            if (transient && attempt < max) {
                try {
                    Thread.sleep(waitMs(fetch.status, attempt, fetch.retryAfter))
                } catch (_: InterruptedException) {
                    throw ShelfHttpException(message(null, null, false, false))
                }
                attempt += 1
                continue
            }
            throw ShelfHttpException(message(fetch.status, fetch.body, fetch.timedOut, fetch.network))
        }
    }

    private class Fetch(
        val json: Any?,
        val status: Int?,
        val body: String?,
        val retryAfter: String?,
        val timedOut: Boolean,
        val network: Boolean,
    )

    private fun once(
        baseURL: String,
        path: String,
        query: Map<String, String>,
        token: String,
        lang: String,
    ): Fetch {
        val joined = query.entries.joinToString("&") { (key, value) ->
            "${URLEncoder.encode(key, "UTF-8")}=${URLEncoder.encode(value, "UTF-8")}"
        }
        val url = if (joined.isEmpty()) "$baseURL$path" else "$baseURL$path?$joined"
        val connection = (URL(url).openConnection() as HttpURLConnection).apply {
            requestMethod = "GET"
            connectTimeout = 45_000
            readTimeout = 60_000
            useCaches = false
            val language = lang.trim().ifEmpty { "ckb" }
            setRequestProperty("Accept", "application/json")
            setRequestProperty("Accept-Language", language)
            setRequestProperty("X-Client", "lanicenter-supplier-flutter")
            setRequestProperty("User-Agent", "LaniSupplier/1.0.47+52 (android)")
            if (token.isNotEmpty()) setRequestProperty("Authorization", "Bearer $token")
        }
        try {
            val code = try {
                connection.responseCode
            } catch (error: java.net.SocketTimeoutException) {
                return Fetch(null, null, null, null, true, false)
            } catch (_: Exception) {
                return Fetch(null, null, null, null, false, true)
            }
            val stream = if (code in 200..299) connection.inputStream else connection.errorStream
            val body = stream?.bufferedReader()?.use { it.readText() }.orEmpty()
            if (code in 200..299) {
                val trimmed = body.trim()
                val json: Any = try {
                    when {
                        trimmed.startsWith("[") -> JSONArray(trimmed)
                        trimmed.startsWith("{") -> JSONObject(trimmed)
                        else -> return Fetch(null, code, body, null, false, false)
                    }
                } catch (_: Exception) {
                    return Fetch(null, code, body, null, false, false)
                }
                return Fetch(json, code, body, null, false, false)
            }
            return Fetch(null, code, body, connection.getHeaderField("Retry-After"), false, false)
        } catch (error: java.net.SocketTimeoutException) {
            return Fetch(null, null, null, null, true, false)
        } catch (_: Exception) {
            return Fetch(null, null, null, null, false, true)
        } finally {
            connection.disconnect()
        }
    }

    private fun waitMs(status: Int?, attempt: Int, retryAfter: String?): Long {
        if (status == 429) {
            val seconds = retryAfter?.toIntOrNull()
            if (seconds != null && seconds > 0) {
                return (seconds * 1000L).coerceIn(800L, 8000L)
            }
            return 1200L * (attempt + 1)
        }
        return 450L * (attempt + 1)
    }

    private fun message(status: Int?, body: String?, timedOut: Boolean, network: Boolean): String {
        var key = ""
        var serverMsg = ""
        val trimmed = body?.trim().orEmpty()
        if (trimmed.startsWith("{")) {
            val map = try {
                JSONObject(trimmed)
            } catch (_: Exception) {
                null
            }
            if (map != null) {
                key = ShelfJson.string(map.opt("errorKey"))
                val err = ShelfJson.string(map.opt("error"))
                val msg = ShelfJson.string(map.opt("message"))
                serverMsg = if (err.isNotEmpty()) err else msg
            }
        } else if (trimmed.startsWith("\"")) {
            serverMsg = try {
                JSONArray("[$trimmed]").optString(0)
            } catch (_: Exception) {
                trimmed.trim('"')
            }
        } else if (trimmed.isNotEmpty()) {
            serverMsg = trimmed
        }
        if (status == 413 || serverMsg.lowercase(Locale.ROOT).contains("too large")) {
            return ShelfCopy.fallback("err_payload_too_large")
        }
        if (key.isNotEmpty()) {
            val localized = ShelfCopy.fallback(key)
            if (localized != key) return localized
            if (serverMsg.isNotEmpty()) return serverMsg
        }
        if (status == 401) return ShelfCopy.fallback("err_unauthorized")
        if (status == 403) {
            if (serverMsg.isNotEmpty()) return serverMsg
            return ShelfCopy.fallback("err_forbidden")
        }
        if (status == 404) return ShelfCopy.fallback("err_not_found")
        if (status == 502 || status == 503 || status == 504 || status == 520 || status == 522 || status == 523 || status == 530) {
            return ShelfCopy.fallback("err_network")
        }
        if (timedOut) return ShelfCopy.fallback("err_timeout")
        if (network) return ShelfCopy.fallback("err_network")
        if (serverMsg.isNotEmpty()) {
            if (looksTechnical(serverMsg)) return ShelfCopy.fallback("err_generic")
            return serverMsg
        }
        return ShelfCopy.fallback("err_generic")
    }

    private fun looksTechnical(message: String): Boolean {
        val trimmed = message.trim()
        if (trimmed.equals("Not Found", ignoreCase = true)) return true
        val pattern = Regex("DioException|SocketException|HttpException|XMLHttpRequest|<html", RegexOption.IGNORE_CASE)
        return pattern.containsMatchIn(message)
    }
}
