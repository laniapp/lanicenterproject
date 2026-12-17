package com.lanicenter.supplier

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.SocketTimeoutException
import java.net.URL
import java.net.URLEncoder
import java.text.NumberFormat
import java.time.Instant
import java.util.Locale

class LaniSupplierModel(context: Context) {
    private val app = context.applicationContext

    fun context(): Context = app
    var lang by mutableStateOf(readLang())
    var showCounter by mutableStateOf(false)
    var loadingHub by mutableStateOf(true)
    var hubError by mutableStateOf<String?>(null)
    var name by mutableStateOf("")
    var sellerId by mutableStateOf("local")
    var canSell by mutableStateOf(true)
    var stats by mutableStateOf<LaniStats?>(null)
    var today by mutableStateOf<LaniToday?>(null)
    var todayError by mutableStateOf<String?>(null)
    var loadingCatalog by mutableStateOf(false)
    var catalogError by mutableStateOf<String?>(null)
    var products by mutableStateOf<List<LaniProduct>>(emptyList())
    var query by mutableStateOf("")
    var lines by mutableStateOf<List<LaniTicketLine>>(emptyList())
    var dayId by mutableStateOf<String?>(null)
    var pending by mutableStateOf(0)
    var queuedNotice by mutableStateOf(false)
    var payOpen by mutableStateOf(false)
    var payMethod by mutableStateOf("cash")
    var customerName by mutableStateOf("")
    var busy by mutableStateOf(false)
    var openCash by mutableStateOf("")
    var openPerson by mutableStateOf("")
    var openNote by mutableStateOf("")
    var openError by mutableStateOf("")
    var flow by mutableStateOf("splash")
    var ticketOpen by mutableStateOf(false)
    var phone by mutableStateOf("")
    var email by mutableStateOf("")
    var username by mutableStateOf("")
    var businessType by mutableStateOf("")
    var role by mutableStateOf("")
    var owner by mutableStateOf(false)

    val rtl: Boolean get() = lang == "ckb" || lang == "ar" || lang == "bad"
    val totalIqd: Int get() = lines.sumOf { it.lineIqd }
    val payBlocked: Boolean get() = lines.isEmpty() || lines.any { it.outOfStock }
    val canConfirmPay: Boolean
        get() {
            if (busy || payBlocked || dayId == null) return false
            if (payMethod == "debt" && customerName.trim().isEmpty()) return false
            return true
        }
    val matches: List<LaniProduct>
        get() {
            val needle = query.trim().lowercase()
            if (needle.isEmpty()) return emptyList()
            return products.filter { product ->
                "${product.nameCkb} ${product.nameEn} ${product.nameAr} ${product.sku} ${product.barcode} ${product.id}"
                    .lowercase()
                    .contains(needle)
            }.take(30)
        }

    fun t(key: String): String = LaniCopy.text(key, lang)

    suspend fun loadHub() {
        loadingHub = stats == null
        hubError = null
        val token = LaniSession.token(app)
        if (token.isNullOrEmpty()) {
            hubError = "err_unauthorized"
            loadingHub = false
            return
        }
        try {
            val staff = withContext(Dispatchers.IO) { LaniApi.me(token, lang) }
            name = staff.name
            sellerId = staff.sellerId
            canSell = staff.canSell
            phone = staff.phone
            email = staff.email
            username = staff.username
            businessType = staff.businessType
            role = staff.role
            owner = staff.owner
            if (openPerson.isEmpty()) openPerson = staff.name
            stats = withContext(Dispatchers.IO) { LaniApi.dashboard(token, lang) }
            try {
                today = withContext(Dispatchers.IO) { LaniApi.today(token, lang) }
                todayError = null
            } catch (error: LaniApiException) {
                today = null
                todayError = error.key
            } catch (_: Exception) {
                today = null
                todayError = "err_generic"
            }
            refreshQueue()
            loadingHub = false
        } catch (error: LaniApiException) {
            hubError = error.key
            loadingHub = false
        } catch (_: Exception) {
            hubError = "err_generic"
            loadingHub = false
        }
    }

    suspend fun loadCatalog() {
        catalogError = null
        if (products.isEmpty()) loadingCatalog = true
        val token = LaniSession.token(app)
        if (token.isNullOrEmpty()) {
            catalogError = "err_unauthorized"
            loadingCatalog = false
            return
        }
        try {
            products = withContext(Dispatchers.IO) { LaniApi.products(token, lang) }
            loadingCatalog = false
        } catch (error: LaniApiException) {
            if (products.isEmpty()) {
                catalogError = if (error.key == "err_generic") "counter_load_failed" else error.key
            }
            loadingCatalog = false
        } catch (_: Exception) {
            if (products.isEmpty()) catalogError = "counter_load_failed"
            loadingCatalog = false
        }
    }

    fun refreshQueue() {
        dayId = LaniOutbox.openDayId(app, sellerId)
        pending = LaniOutbox.pendingCount(app, sellerId)
    }

    fun openDay() {
        val person = openPerson.trim()
        if (person.isEmpty()) {
            openError = "name"
            return
        }
        val cash = openCash.trim().toIntOrNull() ?: 0
        LaniOutbox.openDay(app, sellerId, cash, person, openNote.trim())
        openError = ""
        refreshQueue()
    }

    fun add(product: LaniProduct) {
        val available = product.stock.coerceAtLeast(0)
        val label = product.name(lang)
        val next = lines.toMutableList()
        val index = next.indexOfFirst { it.productId == product.id }
        if (index >= 0) {
            val line = next[index]
            if (line.qty + 1 > available) return
            next[index] = line.copy(qty = line.qty + 1, stock = available)
            lines = next
            return
        }
        if (available <= 0) {
            next.add(LaniTicketLine(product.id, label, product.priceIqd, 1, 0, ""))
        } else {
            next.add(LaniTicketLine(product.id, label, product.priceIqd, 1, available, ""))
        }
        lines = next
    }

    fun setQty(productId: String, qty: Int) {
        val next = lines.toMutableList()
        val index = next.indexOfFirst { it.productId == productId }
        if (index < 0) return
        if (qty <= 0) {
            next.removeAt(index)
        } else if (qty <= next[index].stock) {
            next[index] = next[index].copy(qty = qty)
        } else {
            return
        }
        lines = next
    }

    fun confirmPay() {
        val openDay = dayId ?: return
        if (!canConfirmPay) return
        busy = true
        val customer = if (payMethod == "debt") customerName.trim() else ""
        LaniOutbox.enqueue(app, sellerId, openDay, lines, payMethod, customer)
        val sold = lines
        products = products.map { product ->
            val line = sold.find { it.productId == product.id } ?: return@map product
            val left = product.stock - line.qty
            product.copy(stock = if (left < 0) 0 else left)
        }
        lines = emptyList()
        customerName = ""
        payMethod = "cash"
        payOpen = false
        queuedNotice = true
        busy = false
        refreshQueue()
    }

    private fun readLang(): String {
        val stored = app.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .getString("flutter.sysLang", null)
        return if (stored == "en" || stored == "ckb" || stored == "bad" || stored == "ar") stored else "ckb"
    }
}

data class LaniStats(val products: Int, val orders: Int, val customers: Int, val revenue: Double)
data class LaniToday(val orders: Int, val revenue: Double, val pending: Int)
data class LaniProduct(
    val id: String,
    val nameCkb: String,
    val nameEn: String,
    val nameAr: String,
    val priceIqd: Int,
    val stock: Int,
    val sku: String = "",
    val barcode: String = "",
    val wholesaleIqd: Int = 0,
) {
    fun name(lang: String): String {
        val order = when (lang) {
            "en" -> listOf(nameEn, nameCkb, nameAr)
            "ar" -> listOf(nameAr, nameEn, nameCkb)
            else -> listOf(nameCkb, nameEn, nameAr)
        }
        return order.firstOrNull { it.trim().isNotEmpty() }?.trim().orEmpty()
    }
}

data class LaniTicketLine(
    val productId: String,
    val name: String,
    val unitIqd: Int,
    val qty: Int,
    val stock: Int,
    val note: String,
) {
    val lineIqd: Int get() = unitIqd * qty
    val outOfStock: Boolean get() = stock <= 0
}

class LaniApiException(val key: String) : Exception()

internal object LaniSession {
    fun token(context: Context): String? {
        return try {
            val spec = KeyGenParameterSpec.Builder(
                MasterKey.DEFAULT_MASTER_KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setKeySize(256)
                .build()
            val masterKey = MasterKey.Builder(context).setKeyGenParameterSpec(spec).build()
            val prefs = EncryptedSharedPreferences.create(
                context,
                "FlutterSecureStorage",
                masterKey,
                EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
                EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM,
            )
            val prefix = "VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIHNlY3VyZSBzdG9yYWdlCg"
            prefs.getString("${prefix}_lani_supplier_access", null)?.trim()?.ifEmpty { null }
        } catch (_: Exception) {
            null
        }
    }

    fun saveToken(context: Context, value: String) {
        write(context, "lani_supplier_access", value)
    }

    fun deviceId(context: Context): String {
        val existing = readKey(context, "lani_supplier_device_id")
        if (!existing.isNullOrEmpty()) return existing
        val id = "f_${System.currentTimeMillis() * 1000}"
        write(context, "lani_supplier_device_id", id)
        return id
    }

    private fun readKey(context: Context, key: String): String? {
        return try {
            prefs(context).getString(prefixed(key), null)?.trim()?.ifEmpty { null }
        } catch (_: Exception) {
            null
        }
    }

    private fun write(context: Context, key: String, value: String) {
        prefs(context).edit().putString(prefixed(key), value).apply()
    }

    private fun prefixed(key: String): String {
        return "VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIHNlY3VyZSBzdG9yYWdlCg_$key"
    }

    private fun prefs(context: Context): android.content.SharedPreferences {
        val spec = KeyGenParameterSpec.Builder(
            MasterKey.DEFAULT_MASTER_KEY_ALIAS,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
        )
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setKeySize(256)
            .build()
        val masterKey = MasterKey.Builder(context).setKeyGenParameterSpec(spec).build()
        return EncryptedSharedPreferences.create(
            context,
            "FlutterSecureStorage",
            masterKey,
            EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
            EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM,
        )
    }
}

internal object LaniApi {
    fun me(token: String, lang: String): LaniStaff {
        val root = get("/api/auth/me", emptyMap(), token, lang) as? JSONObject
            ?: throw LaniApiException("err_generic")
        val user = root.optJSONObject("user") ?: throw LaniApiException("err_generic")
        val seller = user.optString("sellerId").trim()
        val id = user.optString("id").trim()
        val sellerId = seller.ifEmpty { id.ifEmpty { "local" } }
        val role = user.optString("role")
        val fullAccess = user.optBoolean("fullAccess") || role == "SUPER_ADMIN"
        return LaniStaff(
            name = user.optString("name").trim(),
            sellerId = sellerId,
            canSell = canSell(role, fullAccess),
            phone = user.optString("phoneNumber").trim(),
            email = user.optString("email").trim(),
            username = user.optString("username").trim(),
            businessType = user.optString("businessType").trim(),
            role = role,
            owner = fullAccess || role == "SUPER_ADMIN" || role == "ADMIN",
        )
    }

    fun dashboard(token: String, lang: String): LaniStats {
        val root = get("/api/dashboard", emptyMap(), token, lang) as? JSONObject
            ?: throw LaniApiException("err_generic")
        val stats = root.optJSONObject("stats") ?: JSONObject()
        return LaniStats(
            products = flexInt(stats, "productCount"),
            orders = flexInt(stats, "orderCount"),
            customers = flexInt(stats, "customerCount", "userCount"),
            revenue = flexDouble(stats, "totalRevenueIqd", "totalRevenue"),
        )
    }

    fun today(token: String, lang: String): LaniToday {
        val root = get("/api/reports/today", emptyMap(), token, lang) as? JSONObject
            ?: throw LaniApiException("err_generic")
        return LaniToday(
            orders = flexInt(root, "orders", "totalOrders"),
            revenue = flexDouble(root, "revenueIqd", "codAmountIqd"),
            pending = flexInt(root, "pending"),
        )
    }

    fun products(token: String, lang: String): List<LaniProduct> {
        val json = get(
            "/api/products",
            mapOf("lite" to "1", "page" to "1", "pageSize" to "500", "sort" to "name:asc"),
            token,
            lang,
        )
        val rows = when (json) {
            is JSONArray -> json
            is JSONObject -> json.optJSONArray("items") ?: JSONArray()
            else -> JSONArray()
        }
        val products = ArrayList<LaniProduct>()
        for (index in 0 until rows.length()) {
            val row = rows.optJSONObject(index) ?: continue
            val sku = row.optString("sku").trim()
            val id = sku.ifEmpty { row.optString("id").trim() }
            if (id.isEmpty()) continue
            val retail = unitPrice(row)
            val tiers = tierPrices(row.optJSONArray("priceTiers"))
            val wholesaleField = flexDouble(row, "wholesalePriceUsd", "wholesalePrice")
            val wholesale = if (tiers.size > 1) tiers[1] else wholesaleField
            products.add(
                LaniProduct(
                    id = id,
                    nameCkb = row.optString("nameCkb"),
                    nameEn = row.optString("nameEn"),
                    nameAr = row.optString("nameAr"),
                    priceIqd = retail,
                    stock = stock(row),
                    sku = sku,
                    barcode = row.optString("barcode").trim(),
                    wholesaleIqd = kotlin.math.round(wholesale).toInt().coerceAtLeast(0),
                ),
            )
        }
        return products
    }

    internal fun post(path: String, body: JSONObject, token: String?, lang: String): Any {
        return send(path, "POST", body, token, lang)
    }

    internal fun put(path: String, body: JSONObject, token: String, lang: String): Any {
        return send(path, "PUT", body, token, lang)
    }

    internal fun patch(path: String, body: JSONObject, token: String, lang: String): Any {
        return send(path, "PATCH", body, token, lang)
    }

    internal fun delete(path: String, token: String, lang: String) {
        val connection = (URL("https://api.lanicenter.com$path").openConnection() as HttpURLConnection).apply {
            requestMethod = "DELETE"
            connectTimeout = 45_000
            readTimeout = 60_000
            setRequestProperty("Accept", "application/json")
            setRequestProperty("Accept-Language", lang)
            setRequestProperty("Authorization", "Bearer $token")
        }
        try {
            readResponse(connection)
        } finally {
            connection.disconnect()
        }
    }

    private fun send(path: String, method: String, body: JSONObject, token: String?, lang: String): Any {
        val connection = (URL("https://api.lanicenter.com$path").openConnection() as HttpURLConnection).apply {
            requestMethod = method
            connectTimeout = 45_000
            readTimeout = 60_000
            doOutput = true
            useCaches = false
            setRequestProperty("Accept", "application/json")
            setRequestProperty("Content-Type", "application/json")
            setRequestProperty("Accept-Language", lang)
            setRequestProperty("X-Client", "lanicenter-supplier-flutter")
            setRequestProperty("User-Agent", "LaniSupplier/1.0.47+52 (android)")
            if (!token.isNullOrEmpty()) setRequestProperty("Authorization", "Bearer $token")
        }
        try {
            connection.outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }
            return readResponse(connection)
        } finally {
            connection.disconnect()
        }
    }

    internal fun get(path: String, query: Map<String, String>, token: String, lang: String): Any {
        val joined = query.entries.joinToString("&") { (key, value) ->
            "${URLEncoder.encode(key, "UTF-8")}=${URLEncoder.encode(value, "UTF-8")}"
        }
        val url = if (joined.isEmpty()) {
            "https://api.lanicenter.com$path"
        } else {
            "https://api.lanicenter.com$path?$joined"
        }
        val connection = (URL(url).openConnection() as HttpURLConnection).apply {
            requestMethod = "GET"
            connectTimeout = 45_000
            readTimeout = 60_000
            useCaches = false
            setRequestProperty("Accept", "application/json")
            setRequestProperty("Accept-Language", lang)
            setRequestProperty("X-Client", "lanicenter-supplier-flutter")
            setRequestProperty("User-Agent", "LaniSupplier/1.0.47+52 (android)")
            setRequestProperty("Authorization", "Bearer $token")
        }
        try {
            val code = try {
                connection.responseCode
            } catch (_: SocketTimeoutException) {
                throw LaniApiException("err_timeout")
            } catch (_: Exception) {
                throw LaniApiException("err_network")
            }
            if (code == 401 || code == 403) throw LaniApiException("err_unauthorized")
            if (code == 502 || code == 503 || code == 504 || code == 520 || code == 522 || code == 523 || code == 530) {
                throw LaniApiException("err_network")
            }
            if (code !in 200..299) throw LaniApiException("err_generic")
            val body = connection.inputStream.bufferedReader().use { it.readText() }
            val trimmed = body.trim()
            return when {
                trimmed.startsWith("[") -> JSONArray(trimmed)
                trimmed.startsWith("{") -> JSONObject(trimmed)
                else -> throw LaniApiException("err_generic")
            }
        } finally {
            connection.disconnect()
        }
    }

    private fun readResponse(connection: HttpURLConnection): Any {
        val code = try {
            connection.responseCode
        } catch (_: SocketTimeoutException) {
            throw LaniApiException("err_timeout")
        } catch (_: Exception) {
            throw LaniApiException("err_network")
        }
        if (code == 401 || code == 403) throw LaniApiException("err_unauthorized")
        if (code == 502 || code == 503 || code == 504 || code == 520 || code == 522 || code == 523 || code == 530) {
            throw LaniApiException("err_network")
        }
        if (code !in 200..299) throw LaniApiException("err_generic")
        val text = connection.inputStream.bufferedReader().use { it.readText() }.trim()
        if (text.isEmpty()) return JSONObject()
        return when {
            text.startsWith("[") -> JSONArray(text)
            text.startsWith("{") -> JSONObject(text)
            else -> throw LaniApiException("err_generic")
        }
    }

    private fun canSell(role: String, fullAccess: Boolean): Boolean {
        if (fullAccess || role == "SUPER_ADMIN" || role == "ADMIN") return true
        val lowered = role.lowercase()
        if (lowered.contains("account") || lowered.contains("driver")) return false
        if (lowered.contains("stock") || lowered.contains("shelf")) return false
        return true
    }

    private fun unitPrice(json: JSONObject): Int {
        val parsed = tierPrices(json.optJSONArray("priceTiers"))
        val price = when {
            parsed.isNotEmpty() -> parsed.first()
            else -> {
                val retail = flexDouble(json, "retailPriceUsd", "retailPrice")
                val wholesale = flexDouble(json, "wholesalePriceUsd", "wholesalePrice")
                val divider = flexDouble(json, "dividerPriceUsd", "dividerPrice")
                when {
                    retail > 0 -> retail
                    wholesale > 0 -> wholesale
                    else -> divider
                }
            }
        }
        val rounded = kotlin.math.round(price).toInt()
        return if (rounded < 0) 0 else rounded
    }

    private fun tierPrices(raw: JSONArray?): List<Double> {
        if (raw == null) return emptyList()
        val tiers = ArrayList<Pair<Int, Double>>()
        val seen = HashSet<Int>()
        for (index in 0 until raw.length()) {
            val row = raw.optJSONObject(index) ?: continue
            val price = flexDouble(row, "price", "unitPrice")
            if (price <= 0) continue
            val moqRaw = flexInt(row, "moq", "minQty").let { if (it < 1) flexInt(row, "qty") else it }
            val moq = if (moqRaw < 1) 1 else moqRaw
            if (!seen.add(moq)) continue
            tiers.add(moq to price)
            if (tiers.size >= 5) break
        }
        return tiers.sortedBy { it.first }.map { it.second }
    }

    private fun stock(json: JSONObject): Int {
        val variants = json.optJSONArray("variants")
        if (variants != null && variants.length() > 0) {
            var sum = 0
            for (index in 0 until variants.length()) {
                val count = flexInt(variants.optJSONObject(index) ?: JSONObject(), "stock")
                if (count > 0) sum += count
            }
            return sum
        }
        val suly = flexInt(json, "stockSuly", "stock")
        val erbil = flexInt(json, "stockErbil")
        val combined = suly + erbil
        val total = if (combined > 0) combined else suly
        return if (total < 0) 0 else total
    }

    private fun flexInt(json: JSONObject, key: String, fallback: String? = null): Int {
        val raw = if (json.has(key) && !json.isNull(key)) json.opt(key) else if (fallback != null && json.has(fallback) && !json.isNull(fallback)) json.opt(fallback) else null
        return when (raw) {
            is Int -> raw
            is Long -> raw.toInt()
            is Double -> raw.toInt()
            is Number -> raw.toInt()
            is String -> raw.trim().toDoubleOrNull()?.toInt() ?: 0
            else -> 0
        }
    }

    private fun flexDouble(json: JSONObject, key: String, fallback: String? = null): Double {
        val raw = if (json.has(key) && !json.isNull(key)) json.opt(key) else if (fallback != null && json.has(fallback) && !json.isNull(fallback)) json.opt(fallback) else null
        return when (raw) {
            is Double -> raw
            is Number -> raw.toDouble()
            is String -> raw.trim().toDoubleOrNull() ?: 0.0
            else -> 0.0
        }
    }
}

internal data class LaniStaff(
    val name: String,
    val sellerId: String,
    val canSell: Boolean,
    val phone: String = "",
    val email: String = "",
    val username: String = "",
    val businessType: String = "",
    val role: String = "",
    val owner: Boolean = false,
)

internal object LaniOutbox {
    fun openDayId(context: Context, sellerId: String): String? {
        val root = load(context, sellerId)
        if (!root.has("day") || root.isNull("day")) return null
        val day = root.optJSONObject("day") ?: return null
        if (day.has("closedAt") && !day.isNull("closedAt") && day.optString("closedAt").isNotEmpty()) return null
        return day.optString("id").ifEmpty { null }
    }

    fun pendingCount(context: Context, sellerId: String): Int {
        val sales = load(context, sellerId).optJSONArray("sales") ?: return 0
        var count = 0
        for (index in 0 until sales.length()) {
            val sale = sales.optJSONObject(index) ?: continue
            val status = sale.optString("status")
            if (status.isEmpty() || status == "queued") count += 1
        }
        return count
    }

    fun openDay(context: Context, sellerId: String, cashIqd: Int, person: String, note: String) {
        val root = load(context, sellerId)
        val day = JSONObject()
            .put("id", "${System.currentTimeMillis() * 1000}")
            .put("openedAt", Instant.now().toString())
            .put("cashOpenIqd", cashIqd)
            .put("personName", person)
            .put("note", note)
        root.put("day", day)
        save(context, sellerId, root)
    }

    fun expectedCash(context: Context, sellerId: String): Int {
        val root = load(context, sellerId)
        val day = root.optJSONObject("day") ?: return 0
        if (day.has("closedAt") && !day.isNull("closedAt") && day.optString("closedAt").isNotEmpty()) return 0
        val dayId = day.optString("id")
        var taken = day.optInt("cashOpenIqd")
        val sales = root.optJSONArray("sales") ?: return taken
        for (index in 0 until sales.length()) {
            val sale = sales.optJSONObject(index) ?: continue
            if (sale.optString("status") == "rejected") continue
            if (sale.optString("dayId") != dayId) continue
            if (sale.optString("method") != "cash") continue
            taken += sale.optInt("totalIqd")
        }
        return taken
    }

    fun closeDay(context: Context, sellerId: String, counted: Int, reason: String): String? {
        val root = load(context, sellerId)
        val day = root.optJSONObject("day") ?: return "closed"
        val expected = expectedCash(context, sellerId)
        val words = reason.trim().split(Regex("\\s+")).count { it.isNotEmpty() }
        if (counted != expected && words < 3) return "reason"
        day.put("closedAt", java.time.Instant.now().toString())
        day.put("cashCloseIqd", counted)
        day.put("reason", reason)
        root.put("lastClosed", day)
        root.remove("day")
        save(context, sellerId, root)
        return null
    }

    fun onlineOrders(context: Context, sellerId: String): JSONArray {
        return load(context, sellerId).optJSONArray("onlineOrders") ?: JSONArray()
    }

    fun setOnlineStatus(context: Context, sellerId: String, id: String, status: String) {
        val root = load(context, sellerId)
        val orders = root.optJSONArray("onlineOrders") ?: JSONArray()
        for (index in 0 until orders.length()) {
            val order = orders.optJSONObject(index) ?: continue
            if (order.optString("id") == id) order.put("status", status)
        }
        root.put("onlineOrders", orders)
        save(context, sellerId, root)
    }

    fun recordCount(context: Context, sellerId: String, productId: String, name: String, previous: Int, counted: Int) {
        val root = load(context, sellerId)
        val movements = root.optJSONArray("movements") ?: JSONArray()
        movements.put(
            JSONObject()
                .put("id", "${System.currentTimeMillis() * 1000}")
                .put("productId", productId)
                .put("name", name)
                .put("previous", previous)
                .put("counted", counted)
                .put("at", java.time.Instant.now().toString())
                .put("status", "queued"),
        )
        root.put("movements", movements)
        save(context, sellerId, root)
    }

    fun enqueue(
        context: Context,
        sellerId: String,
        dayId: String,
        lines: List<LaniTicketLine>,
        method: String,
        customerName: String,
    ) {
        val root = load(context, sellerId)
        val sales = root.optJSONArray("sales") ?: JSONArray()
        val lineRows = JSONArray()
        var total = 0
        for (line in lines) {
            total += line.lineIqd
            lineRows.put(
                JSONObject()
                    .put("productId", line.productId)
                    .put("name", line.name)
                    .put("unitIqd", line.unitIqd)
                    .put("qty", line.qty)
                    .put("stock", line.stock)
                    .put("note", line.note),
            )
        }
        sales.put(
            JSONObject()
                .put("id", "${System.currentTimeMillis() * 1000}")
                .put("dayId", dayId)
                .put("lines", lineRows)
                .put("totalIqd", total)
                .put("at", Instant.now().toString())
                .put("status", "queued")
                .put("method", method)
                .put("customerName", customerName)
                .put("note", ""),
        )
        root.put("sales", sales)
        save(context, sellerId, root)
    }

    private fun load(context: Context, sellerId: String): JSONObject {
        val raw = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .getString("flutter.lani_counter_v1_$sellerId", null)
            ?: return JSONObject()
        return try {
            JSONObject(raw)
        } catch (_: Exception) {
            JSONObject()
        }
    }

    private fun save(context: Context, sellerId: String, root: JSONObject) {
        context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .edit()
            .putString("flutter.lani_counter_v1_$sellerId", root.toString())
            .apply()
    }
}

object LaniMoney {
    fun iqd(amount: Double): String = "${grouped(kotlin.math.round(amount).toLong())} IQD"

    fun phrase(iqd: Int, lang: String): String {
        val n = kotlin.math.abs(iqd)
        val sign = if (iqd < 0) "\u2212" else ""
        return when {
            n >= 1_000_000 -> join(sign, trim(n / 1_000_000.0, 2), lang, true)
            n >= 100_000 -> join(sign, trim(n / 1_000.0, 1), lang, false)
            else -> join(sign, grouped(n.toLong()), lang, null)
        }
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
        val format = NumberFormat.getIntegerInstance(Locale.US)
        return format.format(value)
    }
}

object LaniCopy {
    fun text(key: String, lang: String): String {
        val pack = table[lang] ?: table.getValue("ckb")
        return pack[key]
            ?: more[lang]?.get(key)
            ?: more["en"]?.get(key)
            ?: table.getValue("en")[key]
            ?: key
    }

    private val more: Map<String, Map<String, String>> = mapOf(
        "en" to mapOf(
            "sign_in" to "Sign in",
            "categories" to "Categories",
            "coupons" to "Coupons",
            "inquiries" to "Inquiries",
            "counter_close" to "Close the day",
            "counter_expected" to "Cash expected",
            "counter_owner_only" to "Only the owner can close the day.",
            "counter_day_closed" to "This day is already closed. Open a new day before selling.",
            "counter_shelf" to "Shelf count",
            "counter_driver" to "Driver",
            "counter_driver_only" to "This screen is for the driver.",
            "counter_driver_empty" to "Nothing is ready for delivery.",
            "notifications" to "Notifications",
            "promote" to "Promote",
            "reviews" to "Reviews",
            "settings" to "Settings",
            "staff" to "Staff",
            "report_bug_title" to "Report a problem",
            "delete" to "Delete",
            "more" to "More",
            "kyc_title" to "Seller verification",
            "audit_logs" to "Activity log",
            "reports" to "Reports",
            "counter_online" to "Online orders",
            "change_password" to "Change password",
            "current_password" to "Current password",
            "new_password" to "New password",
            "sessions" to "Login sessions",
            "passkey" to "Passkey",
            "ban_staff" to "Ban",
            "temp_ban_staff" to "Temp ban",
            "reinstate_staff" to "Reinstate",
            "identifier" to "Email or phone",
            "password" to "Password",
            "otp_code" to "Verification code",
            "send_code" to "Send code",
            "nav_orders" to "Orders",
            "nav_products" to "Products",
            "earnings" to "Earnings",
            "earnings_balance" to "Balance owed",
            "earnings_released_net" to "Released (net)",
            "earnings_held_net" to "Held (net)",
            "earnings_paid_out" to "Paid by Staff",
            "earnings_hint" to "Platform holds customer payments. Released earnings wait for Staff payout. You cannot request payouts yourself.",
            "order_settlements" to "Order settlements",
            "ledger" to "Ledger",
            "credits" to "Credits",
            "debits" to "Debits",
            "period_net" to "Net",
            "phone" to "Phone",
            "account" to "Account",
            "saved" to "Saved",
            "sku" to "SKU",
            "empty" to "Nothing here yet",
            "price_retail" to "Retail price",
            "price_wholesale" to "Wholesale price",
            "wallet_topup" to "Add money",
            "wallet_amount" to "Amount in IQD",
            "wallet_pending" to "Waiting for payment",
        ),
        "ckb" to mapOf(
            "sign_in" to "چوونەژوورەوە",
            "categories" to "پۆلەکان",
            "coupons" to "کۆپۆنەکان",
            "inquiries" to "پرسیارەکان",
            "counter_close" to "ڕۆژەکە دابخە",
            "counter_expected" to "پارەی چاوەڕوانکراو",
            "counter_owner_only" to "تەنھا خاوەن دەتوانێت ڕۆژەکە دابخات.",
            "counter_day_closed" to "ئەم ڕۆژە داخراوە. پێش فرۆشتن ڕۆژێکی نوێ بکەرەوە.",
            "counter_shelf" to "ژماردنی ڕەفە",
            "counter_driver" to "شۆفێر",
            "counter_driver_only" to "ئەم پەڕەیە بۆ شۆفێرە.",
            "counter_driver_empty" to "ھیچ شتێک ئامادە نییە بۆ گەیاندن.",
            "notifications" to "ئاگادارییەکان",
            "promote" to "پرۆمۆت",
            "reviews" to "ھەڵسەنگاندنەکان",
            "settings" to "ڕێکخستنەکان",
            "staff" to "ستاف",
            "report_bug_title" to "ڕاپۆرتی کێشە",
            "delete" to "سڕینەوە",
            "more" to "زیاتر",
            "kyc_title" to "پشتڕاستکردنەوەی فرۆشیار",
            "audit_logs" to "تۆماری چالاکی",
            "reports" to "ڕاپۆرتەکان",
            "counter_online" to "داواکاریی ئەپ",
            "change_password" to "گۆڕینی وشەی نھێنی",
            "current_password" to "وشەی نھێنی ئێستا",
            "new_password" to "وشەی نھێنی نوێ",
            "sessions" to "چوونەژوورەوەکان",
            "passkey" to "پاسکی",
            "ban_staff" to "بلۆککردن",
            "temp_ban_staff" to "قەدەغەی کاتی",
            "reinstate_staff" to "گەڕاندنەوە",
            "identifier" to "ئیمەیڵ یان مۆبایل",
            "password" to "وشەی نھێنی",
            "otp_code" to "کۆدی دڵنیاکردنەوە",
            "send_code" to "ناردنی کۆد",
            "nav_orders" to "داواکارییەکان",
            "nav_products" to "بەرھەمەکان",
            "earnings" to "داھات",
            "earnings_balance" to "قەرزی ماوە",
            "earnings_released_net" to "جزدانی فرۆشیار (پوخت)",
            "earnings_held_net" to "ڕاگیراو (پوخت)",
            "earnings_paid_out" to "ستاف داویەتی",
            "earnings_hint" to "پلاتفۆرم پارەی کڕیار دەگرێت. قازانجی ئازادکراو چاوەڕێی پارەدانی ستافی پلاتفۆرمە، خۆت ناتوانیت داوای پارەدان بکەیت.",
            "order_settlements" to "یەکلاکردنەوەی داواکاری",
            "ledger" to "تۆماری ژمێریاری",
            "credits" to "قەرز",
            "debits" to "قەرزار",
            "period_net" to "پوختە",
            "phone" to "مۆبایل",
            "account" to "ھەژمار",
            "saved" to "پاشەکەوت کرا",
            "sku" to "کۆد",
            "empty" to "ھیچ شتێک نییە",
            "price_retail" to "نرخی تاک",
            "price_wholesale" to "نرخی کۆ",
            "wallet_topup" to "پارە بخەرە ناو",
            "wallet_amount" to "بڕ بە IQD",
            "wallet_pending" to "چاوەڕوانی پارەدان",
        ),
        "bad" to mapOf(
            "sign_in" to "چوونە ژوورێ",
            "identifier" to "ئیمەیڵ یان مۆبایل",
            "password" to "پەسۆرد",
            "nav_orders" to "داخوازی",
            "nav_products" to "بەرھەم",
            "order_settlements" to "یەکلاڤەکرنا داخوازی",
            "saved" to "پاشەکەوت کر",
            "wallet_topup" to "پارە تێکە",
            "wallet_amount" to "بڕ ب IQD",
            "wallet_pending" to "چاوەڕێیا پارەدانێ",
            "earnings_hint" to "پلاتفۆرم پارەی کڕیار دگریت. قازانجی ئازادکراو چاوەڕێی پارەدانی ستافی پلاتفۆرمە، خۆت نشێی داوای پارەدان بکەیت.",
        ),
        "ar" to mapOf(
            "sign_in" to "تسجيل الدخول",
            "identifier" to "البريد أو الهاتف",
            "password" to "كلمة المرور",
            "otp_code" to "رمز التحقق",
            "send_code" to "إرسال الرمز",
            "nav_orders" to "الطلبات",
            "nav_products" to "المنتجات",
            "earnings" to "الأرباح",
            "earnings_balance" to "المستحق",
            "earnings_released_net" to "المُفرَج عنه (صافي)",
            "earnings_held_net" to "المحجوز (صافي)",
            "earnings_paid_out" to "دفعه الموظفون",
            "earnings_hint" to "المنصة تحتفظ بمدفوعات العملاء. الأرباح المفرج عنها تنتظر دفعات فريق المنصة، لا يمكنك طلب صرف بنفسك.",
            "order_settlements" to "تسويات الطلبات",
            "ledger" to "دفتر الأستاذ",
            "credits" to "إيداعات",
            "debits" to "سحوبات",
            "period_net" to "صافي",
            "phone" to "الهاتف",
            "account" to "الحساب",
            "saved" to "تم الحفظ",
            "sku" to "الرمز",
            "empty" to "لا يوجد شيء بعد",
            "price_retail" to "سعر التجزئة",
            "price_wholesale" to "سعر الجملة",
            "wallet_topup" to "إضافة رصيد",
            "wallet_amount" to "المبلغ بـ IQD",
            "wallet_pending" to "بانتظار الدفع",
        ),
    )

    private val table: Map<String, Map<String, String>> = mapOf(
        "en" to mapOf(
            "nav_dashboard" to "Dashboard",
            "welcome" to "Welcome",
            "today_sales" to "Today",
            "orders_count" to "Orders",
            "status_PENDING" to "Pending",
            "stat_revenue" to "Total Revenue",
            "stat_products" to "Registered Products",
            "stat_orders" to "Total Dispatches",
            "stat_customers" to "Total Customers",
            "counter_title" to "Lani Counter",
            "counter_search" to "Search products",
            "counter_empty" to "Add a product to this sale.",
            "counter_search_empty" to "No product matches that search.",
            "counter_out" to "Out of stock",
            "counter_load_failed" to "The product list did not load.",
            "retry" to "Retry",
            "counter_pay" to "Pay",
            "counter_method_cash" to "Cash",
            "counter_method_card" to "Card",
            "counter_method_debt" to "Debt",
            "counter_customer" to "Customer",
            "counter_customer_needed" to "Choose the customer who owes this.",
            "counter_confirm_pay" to "Confirm payment",
            "counter_queued" to "This sale is waiting to send.",
            "err_generic" to "Something went wrong. Try again.",
            "err_network" to "Network problem. Please try again.",
            "err_timeout" to "The server took too long. Please try again.",
            "err_unauthorized" to "Please sign in again.",
            "counter_open" to "Open the day",
            "counter_open_body" to "Count the cash in the drawer and name who is selling.",
            "counter_cash" to "Cash in the drawer",
            "counter_person" to "Person on the counter",
            "counter_person_needed" to "Write the name of the person on the counter.",
            "counter_note" to "Note",
            "counter_not_role" to "This screen is for the person on the counter.",
        ),
        "ckb" to mapOf(
            "nav_dashboard" to "سەرەکی",
            "welcome" to "بەخێربێیت",
            "today_sales" to "ئەمڕۆ",
            "orders_count" to "داواکارییەکان",
            "status_PENDING" to "لە چاوەڕوانیدا",
            "stat_revenue" to "کۆی داھات",
            "stat_products" to "بەرھەمە تۆمارکراوەکان",
            "stat_orders" to "کۆی داواکارییەکان",
            "stat_customers" to "کۆی کڕیارەکان",
            "counter_title" to "Lani Counter",
            "counter_search" to "گەڕان لە کاڵاکان",
            "counter_empty" to "کاڵایەک بۆ ئەم فرۆشتنە زیاد بکە.",
            "counter_search_empty" to "ھیچ کاڵایەک بەم گەڕانە نەدۆزرایەوە.",
            "counter_out" to "تەواو بووە",
            "counter_load_failed" to "لیستی کاڵاکان نەھات.",
            "retry" to "ھەوڵ بدەرەوە",
            "counter_pay" to "پارەدان",
            "counter_method_cash" to "نەقد",
            "counter_method_card" to "کارت",
            "counter_method_debt" to "قەرز",
            "counter_customer" to "کڕیار",
            "counter_customer_needed" to "کڕیاری قەرزەکە ھەڵبژێرە.",
            "counter_confirm_pay" to "پارەدانەکە پشتڕاست بکەرەوە",
            "counter_queued" to "ئەم فرۆشتنە چاوەڕێی ناردنە.",
            "err_generic" to "ھەڵەیەک ڕوویدا. دووبارە ھەوڵ بدە.",
            "err_network" to "کێشەی تۆڕ. دووبارە ھەوڵبدە.",
            "err_timeout" to "سێرڤەر زۆر دواکەوت. دووبارە ھەوڵبدە.",
            "err_unauthorized" to "تکایە دووبارە بچۆ ژوورەوە.",
            "counter_open" to "ڕۆژەکە بکەرەوە",
            "counter_open_body" to "پارەی ناو قاسە بژمێرە و ناوی کەسی فرۆشتن بنووسە.",
            "counter_cash" to "پارەی ناو قاسە",
            "counter_person" to "ناوی کەسی فرۆشتن",
            "counter_person_needed" to "ناوی کەسی فرۆشتن بنووسە.",
            "counter_note" to "تێبینی",
            "counter_not_role" to "تەنھا کەسی Lani Counter دەتوانێت ئەم پەڕەیە ببینێت.",
        ),
        "bad" to mapOf(
            "nav_dashboard" to "داشبۆرد",
            "welcome" to "بەخێر بێیت",
            "today_sales" to "ئەڤرۆ",
            "orders_count" to "داخوازی",
            "status_PENDING" to "ژ چاوەڕوانیدا",
            "stat_revenue" to "کۆی داھات",
            "stat_products" to "بەرھەمە تۆمارکریێن",
            "stat_orders" to "کۆی داخوازی",
            "stat_customers" to "کۆی کڕیارێن",
            "counter_title" to "کاشێر",
            "counter_search" to "گەڕیان د کاڵایان",
            "counter_empty" to "کاڵایەکێ زێدە بکە بو ڤێ فرۆتنێ.",
            "counter_search_empty" to "چ کاڵا ب ڤێ گەڕیانێ نەھاتنە دیتن.",
            "counter_out" to "بەردەست نینە",
            "counter_load_failed" to "لیستا کاڵایان نەھات.",
            "retry" to "ھەوڵ بدەرەوە",
            "counter_pay" to "پارەدان",
            "counter_method_cash" to "کاش",
            "counter_method_card" to "کارت",
            "counter_method_debt" to "قەرز",
            "counter_customer" to "کڕیار",
            "counter_customer_needed" to "کڕیارێ قەرزدار ھەلبژێرە.",
            "counter_confirm_pay" to "پارەدانێ پشتڕاست بکە",
            "counter_queued" to "ئەڤ فرۆتنە چاڤەڕێیا ھنارتنێ یە.",
            "err_generic" to "ھەڵەیەک ڕوویدا. ژنوو ھەوڵ بدە.",
            "err_network" to "کێشەی تۆڕ. ژنوو ھەول بدە.",
            "err_timeout" to "سێرڤەر گەلەک درەنگ کەت. ژنوو ھەول بدە.",
            "err_unauthorized" to "ھیڤی دکەم ژنوو بچە ژوورێ.",
            "counter_open" to "ڕۆژێ بکەڤە",
            "counter_open_body" to "پارێ د قاسێ دا بژمێرە و ناڤێ کەسێ فرۆتنێ بنڤیسە.",
            "counter_cash" to "پارێ د قاسێ دا",
            "counter_person" to "ناڤێ کەسێ کاشێر",
            "counter_person_needed" to "ناڤێ کەسێ کاشێر بنڤیسە.",
            "counter_note" to "تێبینی",
            "counter_not_role" to "ئەڤ شاشە بو کەسێ کاشێرە.",
        ),
        "ar" to mapOf(
            "nav_dashboard" to "لوحة التحكم",
            "welcome" to "مرحباً",
            "today_sales" to "اليوم",
            "orders_count" to "الطلبات",
            "status_PENDING" to "قيد الانتظار",
            "stat_revenue" to "إجمالي الإيرادات",
            "stat_products" to "المنتجات المسجلة",
            "stat_orders" to "إجمالي الشحنات",
            "stat_customers" to "إجمالي العملاء",
            "counter_title" to "الكاشير",
            "counter_search" to "ابحث عن المنتجات",
            "counter_empty" to "أضف منتجاً لهذا البيع.",
            "counter_search_empty" to "لا يوجد منتج يطابق البحث.",
            "counter_out" to "نفد من المخزون",
            "counter_load_failed" to "تعذر تحميل قائمة المنتجات.",
            "retry" to "إعادة المحاولة",
            "counter_pay" to "ادفع",
            "counter_method_cash" to "نقد",
            "counter_method_card" to "بطاقة",
            "counter_method_debt" to "دين",
            "counter_customer" to "الزبون",
            "counter_customer_needed" to "اختر الزبون الذي عليه هذا الدين.",
            "counter_confirm_pay" to "تأكيد الدفع",
            "counter_queued" to "هذا البيع بانتظار الإرسال.",
            "err_generic" to "حدث خطأ. حاول مرة أخرى.",
            "err_network" to "مشكلة في الشبكة. حاول مرة أخرى.",
            "err_timeout" to "استغرق الخادم وقتاً طويلاً. حاول مرة أخرى.",
            "err_unauthorized" to "يرجى تسجيل الدخول مرة أخرى.",
            "counter_open" to "افتح اليوم",
            "counter_open_body" to "عد النقد في الصندوق واكتب اسم البائع.",
            "counter_cash" to "النقد في الصندوق",
            "counter_person" to "اسم البائع",
            "counter_person_needed" to "اكتب اسم الشخص على الكاشير.",
            "counter_note" to "ملاحظة",
            "counter_not_role" to "هذه الشاشة للشخص على الكاشير.",
        ),
    )
}
