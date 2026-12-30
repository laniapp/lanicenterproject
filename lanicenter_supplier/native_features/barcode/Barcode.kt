package com.lanicenter.supplier.barcode

import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.SocketTimeoutException
import java.net.URL
import java.net.URLEncoder

/**
 * Seller barcode lookup. A scan does not call a barcode route.
 * It trims the code and searches the catalog the way
 * `listProductsPage` does after `_scanToSearch`:
 * `GET /api/products?lite=1&page=1&pageSize=20&search=<code>&sort=name:asc`
 */
object Barcode {
    const val productsPath: String = "/api/products"
    const val productionOrigin: String = "https://api.lanicenter.com"
    const val appVersion: String = "1.0.47+52"

    class Failure(val key: String, val status: Int? = null) : Exception(key)

    data class Product(
        val id: String,
        val sku: String,
        val barcode: String,
        val nameEn: String,
        val nameCkb: String,
        val nameAr: String,
        val brand: String,
        val image: String,
        val retailPrice: Double,
        val wholesalePrice: Double,
        val stock: Int,
        val isAvailable: Boolean,
        val variantSkus: List<String>,
    )

    data class Page(
        val items: List<Product>,
        val total: Int,
        val page: Int,
        val pageSize: Int,
        val totalPages: Int,
    )

    /** Empty or whitespace-only codes return an empty page and do not call the API. */
    fun lookup(
        code: String,
        token: String,
        lang: String = "ckb",
        baseURL: String = productionOrigin,
        page: Int = 1,
        pageSize: Int = 20,
        availability: String = "ALL",
        sort: String = "name:asc",
        lite: Boolean = true,
        deviceId: String = "",
        hardwareId: String = "",
    ): Page {
        val search = code.trim()
        if (search.isEmpty()) {
            return Page(emptyList(), 0, 1, pageSize, 1)
        }
        val origin = originString(baseURL)
        val language = lang.trim().ifEmpty { "ckb" }
        val query = queryItems(lite, page, pageSize, search, availability, sort)
        var attempt = 0
        while (true) {
            val outcome = request(
                origin,
                query,
                token.trim(),
                language,
                deviceId.trim(),
                hardwareId.trim(),
            )
            outcome.page?.let { return it }
            val cap = if (outcome.status == 429) 2 else 3
            if (outcome.transient && attempt < cap) {
                Thread.sleep(retryWaitMs(outcome, attempt).toLong())
                attempt += 1
                continue
            }
            throw Failure(outcome.key ?: "err_generic", outcome.status)
        }
    }

    private class Outcome(
        val page: Page? = null,
        val status: Int? = null,
        val key: String? = null,
        val transient: Boolean = false,
        val retryAfter: String? = null,
    )

    private fun request(
        origin: String,
        query: List<Pair<String, String>>,
        token: String,
        lang: String,
        deviceId: String,
        hardwareId: String,
    ): Outcome {
        val joined = query.joinToString("&") { (key, value) ->
            "${URLEncoder.encode(key, "UTF-8")}=${URLEncoder.encode(value, "UTF-8")}"
        }
        val url = if (joined.isEmpty()) "$origin$productsPath" else "$origin$productsPath?$joined"
        val connection = (URL(url).openConnection() as HttpURLConnection).apply {
            requestMethod = "GET"
            connectTimeout = 45_000
            readTimeout = 60_000
            useCaches = false
            instanceFollowRedirects = true
            setRequestProperty("Accept", "application/json")
            setRequestProperty("Accept-Language", lang)
            setRequestProperty("X-Client", "lanicenter-supplier-flutter")
            setRequestProperty("User-Agent", "LaniSupplier/$appVersion (android)")
            if (token.isNotEmpty()) setRequestProperty("Authorization", "Bearer $token")
            if (deviceId.isNotEmpty()) setRequestProperty("X-Device-Id", deviceId)
            if (hardwareId.isNotEmpty()) setRequestProperty("X-Hardware-Id", hardwareId)
        }
        try {
            val status = try {
                connection.responseCode
            } catch (_: SocketTimeoutException) {
                return Outcome(key = "err_timeout", transient = true)
            } catch (_: Exception) {
                return Outcome(key = "err_network", transient = true)
            }
            val retryAfter = connection.getHeaderField("Retry-After")
            val bytes = try {
                val stream = if (status in 200..299) connection.inputStream else connection.errorStream
                stream?.bufferedReader()?.use { it.readText() } ?: ""
            } catch (_: SocketTimeoutException) {
                return Outcome(status = status, key = "err_timeout", transient = true, retryAfter = retryAfter)
            } catch (_: Exception) {
                return Outcome(status = status, key = "err_network", transient = true, retryAfter = retryAfter)
            }
            if (status in 200..299) {
                val trimmed = bytes.trim()
                val json: Any = try {
                    when {
                        trimmed.startsWith("[") -> JSONArray(trimmed)
                        trimmed.startsWith("{") -> JSONObject(trimmed)
                        else -> return Outcome(status = status, key = "err_generic")
                    }
                } catch (_: Exception) {
                    return Outcome(status = status, key = "err_generic")
                }
                return Outcome(page = parsePage(json), status = status)
            }
            val key = failureKey(status, errorKey(bytes))
            val transient = status == 408 || status == 429 || status >= 500
            return Outcome(status = status, key = key, transient = transient, retryAfter = retryAfter)
        } finally {
            connection.disconnect()
        }
    }

    private fun retryWaitMs(outcome: Outcome, attempt: Int): Int {
        if (outcome.status == 429) {
            val seconds = outcome.retryAfter?.toIntOrNull()
            if (seconds != null && seconds > 0) return (seconds * 1000).coerceIn(800, 8000)
            return 1200 * (attempt + 1)
        }
        return 450 * (attempt + 1)
    }

    private fun failureKey(status: Int, errorKey: String?): String {
        if (!errorKey.isNullOrEmpty()) return errorKey
        if (status == 401) return "err_unauthorized"
        if (status == 403) return "err_forbidden"
        if (status == 404) return "err_not_found"
        if (status == 502 || status == 503 || status == 504 || status == 520 || status == 522 || status == 523 || status == 530) {
            return "err_network"
        }
        return "err_generic"
    }

    private fun errorKey(body: String): String? {
        val trimmed = body.trim()
        if (!trimmed.startsWith("{")) return null
        val json = try {
            JSONObject(trimmed)
        } catch (_: Exception) {
            return null
        }
        if (!json.has("errorKey") || json.isNull("errorKey")) return null
        val key = flexText(json.opt("errorKey")).trim()
        return key.ifEmpty { null }
    }

    private fun originString(raw: String): String {
        val trimmed = raw.trim().trim('/')
        val url = try {
            URL(trimmed)
        } catch (_: Exception) {
            throw Failure("err_generic")
        }
        val scheme = url.protocol.lowercase()
        if (scheme != "https" && scheme != "http") throw Failure("err_generic")
        if (url.host.isNullOrEmpty()) throw Failure("err_generic")
        val port = url.port
        val defaultPort = if (scheme == "https") 443 else 80
        return if (port == -1 || port == defaultPort) {
            "$scheme://${url.host}"
        } else {
            "$scheme://${url.host}:$port"
        }
    }

    private fun queryItems(
        lite: Boolean,
        page: Int,
        pageSize: Int,
        search: String,
        availability: String,
        sort: String,
    ): List<Pair<String, String>> {
        val items = ArrayList<Pair<String, String>>()
        if (lite) items.add("lite" to "1")
        items.add("page" to page.toString())
        items.add("pageSize" to pageSize.toString())
        if (search.isNotEmpty()) items.add("search" to search)
        val stock = availability.trim()
        if (stock.isNotEmpty() && stock != "ALL") items.add("availability" to stock)
        val order = sort.trim()
        if (order.isNotEmpty()) items.add("sort" to order)
        return items
    }

    private fun parsePage(json: Any): Page {
        if (json is JSONArray) {
            val items = parseItems(json)
            return Page(items, items.size, 1, items.size, 1)
        }
        val map = json as? JSONObject ?: JSONObject()
        val items = parseItems(map.optJSONArray("items") ?: JSONArray())
        val total = flexInt(map.opt("total"))
        val page = flexInt(map.opt("page"))
        val pageSize = flexInt(map.opt("pageSize"))
        val reportedPages = flexInt(map.opt("totalPages"))
        val resolvedTotal = if (total > 0) total else items.size
        val resolvedPage = if (page > 0) page else 1
        val resolvedSize = if (pageSize > 0) pageSize else items.size
        val totalPages = when {
            reportedPages > 0 -> reportedPages
            resolvedSize > 0 -> {
                val pages = kotlin.math.ceil(resolvedTotal.toDouble() / resolvedSize.toDouble()).toInt()
                pages.coerceIn(1, 999999)
            }
            else -> 1
        }
        return Page(items, resolvedTotal, resolvedPage, resolvedSize, totalPages)
    }

    private fun parseItems(rows: JSONArray): List<Product> {
        val items = ArrayList<Product>()
        for (index in 0 until rows.length()) {
            val row = rows.optJSONObject(index) ?: continue
            items.add(parseProduct(row))
        }
        return items
    }

    private fun parseProduct(json: JSONObject): Product {
        val sku = flexText(if (json.isNull("sku")) null else json.opt("sku")).trim()
        val idRaw = flexText(if (json.isNull("id")) null else json.opt("id")).trim()
        val publicId = sku.ifEmpty { idRaw }
        val tiers = priceTiers(json)
        val retail = tiers.firstOrNull()
            ?: flexDouble(present(json, "retailPriceUsd", "retailPrice"))
        val wholesale = if (tiers.size > 1) {
            tiers[1]
        } else {
            flexDouble(present(json, "wholesalePriceUsd", "wholesalePrice"))
        }
        val variants = json.optJSONArray("variants")
        val variantSkus = ArrayList<String>()
        var variantStock = 0
        var sawVariant = false
        if (variants != null) {
            for (index in 0 until variants.length()) {
                val row = variants.optJSONObject(index) ?: continue
                sawVariant = true
                variantSkus.add(flexText(if (row.isNull("sku")) null else row.opt("sku")))
                val qty = flexInt(row.opt("stock"))
                variantStock += if (qty < 0) 0 else qty
            }
        }
        val stock = if (sawVariant) {
            variantStock
        } else {
            val suly = flexInt(present(json, "stockSuly", "stock"))
            val erbil = flexInt(if (json.isNull("stockErbil")) null else json.opt("stockErbil"))
            val combined = suly + erbil
            if (combined > 0) combined else suly
        }
        return Product(
            id = publicId,
            sku = publicId.ifEmpty { sku },
            barcode = flexText(if (json.isNull("barcode")) null else json.opt("barcode")),
            nameEn = flexText(if (json.isNull("nameEn")) null else json.opt("nameEn")),
            nameCkb = flexText(if (json.isNull("nameCkb")) null else json.opt("nameCkb")),
            nameAr = flexText(if (json.isNull("nameAr")) null else json.opt("nameAr")),
            brand = flexText(if (json.isNull("brand")) null else json.opt("brand")),
            image = flexText(if (json.isNull("image")) null else json.opt("image")),
            retailPrice = retail,
            wholesalePrice = wholesale,
            stock = stock,
            isAvailable = !isFalse(if (json.has("isAvailable")) json.opt("isAvailable") else null),
            variantSkus = variantSkus,
        )
    }

    private fun priceTiers(json: JSONObject): List<Double> {
        var tiers = parseTiers(json.opt("priceTiers"))
        if (tiers.isNotEmpty()) return tiers.map { it.price }
        val retail = flexDouble(present(json, "retailPriceUsd", "retailPrice"))
        val wholesale = flexDouble(present(json, "wholesalePriceUsd", "wholesalePrice"))
        val divider = flexDouble(present(json, "dividerPriceUsd", "dividerPrice"))
        if (retail > 0) tiers = tiers + Tier(1, retail)
        if (wholesale > 0) {
            val moq = flexInt(if (json.isNull("wholesaleMoq")) null else json.opt("wholesaleMoq"))
            tiers = tiers + Tier(if (moq < 1) 1 else moq, wholesale)
        }
        if (divider > 0) {
            val moq = flexInt(if (json.isNull("dividerMoq")) null else json.opt("dividerMoq"))
            tiers = tiers + Tier(if (moq < 1) 1 else moq, divider)
        }
        return tiers.map { it.price }
    }

    private data class Tier(val moq: Int, val price: Double)

    private fun parseTiers(raw: Any?): List<Tier> {
        val rows = raw as? JSONArray ?: return emptyList()
        val out = ArrayList<Tier>()
        val seen = HashSet<Int>()
        for (index in 0 until rows.length()) {
            val row = rows.optJSONObject(index) ?: continue
            val moqRaw = flexInt(present(row, "moq", "minQty", "qty"))
            val moq = if (moqRaw < 1) 1 else moqRaw
            val price = flexDouble(present(row, "price", "unitPrice"))
            if (price <= 0 || !seen.add(moq)) continue
            out.add(Tier(moq, price))
            if (out.size >= 5) break
        }
        return out.sortedBy { it.moq }
    }

    private fun present(json: JSONObject, vararg keys: String): Any? {
        for (key in keys) {
            if (!json.has(key) || json.isNull(key)) continue
            return json.opt(key)
        }
        return null
    }

    private fun flexText(value: Any?): String {
        if (value == null || value == JSONObject.NULL) return ""
        if (value is Double) {
            if (value % 1.0 == 0.0 && value <= Long.MAX_VALUE.toDouble() && value >= Long.MIN_VALUE.toDouble()) {
                return value.toLong().toString()
            }
            return value.toString()
        }
        if (value is Float) {
            val double = value.toDouble()
            if (double % 1.0 == 0.0) return double.toLong().toString()
            return double.toString()
        }
        if (value is Boolean) return if (value) "true" else "false"
        return value.toString()
    }

    private fun flexDouble(value: Any?): Double {
        return when (value) {
            null, JSONObject.NULL -> 0.0
            is Boolean -> 0.0
            is Number -> value.toDouble()
            is String -> value.trim().toDoubleOrNull() ?? 0.0
            else -> 0.0
        }
    }

    private fun flexInt(value: Any?): Int {
        return when (value) {
            null, JSONObject.NULL -> 0
            is Boolean -> 0
            is Number -> {
                val double = value.toDouble()
                if (double.isNaN() || double.isInfinite() || double > Int.MAX_VALUE || double < Int.MIN_VALUE) 0
                else double.toInt()
            }
            is String -> value.trim().toIntOrNull() ?: 0
            else -> 0
        }
    }

    private fun isFalse(value: Any?): Boolean = value is Boolean && !value
}
