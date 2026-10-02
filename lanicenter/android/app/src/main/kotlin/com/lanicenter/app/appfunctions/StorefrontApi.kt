package com.lanicenter.app.appfunctions

import android.content.Context
import android.net.Uri
import androidx.appfunctions.AppFunctionDeniedException
import androidx.appfunctions.AppFunctionInvalidArgumentException
import org.json.JSONArray
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.nio.charset.StandardCharsets

/**
 * Minimal storefront HTTP client for AppFunctions (no Flutter engine required).
 */
class StorefrontApi(private val context: Context) {
    private val base: String get() = AppFunctionsSession.apiBase(context)

    fun requireToken(): String =
        AppFunctionsSession.accessToken(context)
            ?: throw AppFunctionDeniedException(
                "Buyer is not signed in. Open Lani Center and sign in, then retry.",
            )

    fun searchProducts(query: String, limit: Int): ProductSearchResult {
        val pageSize = limit.coerceIn(1, 24)
        val uri = Uri.parse("$base/api/storefront/products").buildUpon()
            .appendQueryParameter("q", query.trim())
            .appendQueryParameter("pageSize", pageSize.toString())
            .appendQueryParameter("page", "1")
            .build()
        val json = request("GET", uri.toString(), auth = false)
        val items = json.optJSONArray("items") ?: json.optJSONArray("products") ?: JSONArray()
        val products = mutableListOf<ProductSummary>()
        for (i in 0 until items.length()) {
            val p = items.optJSONObject(i) ?: continue
            products.add(p.toProductSummary())
        }
        val total = json.optInt("total", products.size)
        return ProductSearchResult(products = products, total = total)
    }

    fun getProduct(productId: String): ProductSummary {
        val id = productId.trim()
        if (id.isEmpty()) {
            throw AppFunctionInvalidArgumentException("productId is required")
        }
        val json = request("GET", "$base/api/storefront/products/$id", auth = false)
        val product = json.optJSONObject("product") ?: json
        return product.toProductSummary()
    }

    fun getCart(): CartSnapshotResult {
        val json = request("GET", "$base/api/storefront/cart", auth = true)
        return json.toCartSnapshot()
    }

    fun upsertCart(productId: String, quantity: Int, variantId: String?): CartSnapshotResult {
        val body = JSONObject().apply {
            put("productId", productId.trim())
            put("quantity", quantity)
            if (!variantId.isNullOrBlank()) put("variantId", variantId.trim())
        }
        val json = request("PUT", "$base/api/storefront/cart", auth = true, body = body)
        return json.toCartSnapshot()
    }

    fun checkout(
        customerName: String,
        phone: String,
        governorate: String,
        district: String,
        landmark: String,
        paymentMethod: String,
    ): MutationResult {
        val body = JSONObject().apply {
            put("customerName", customerName.trim())
            put("phone", phone.trim())
            put("governorate", governorate.trim())
            put("district", district.trim())
            put("landmark", landmark.trim())
            put("paymentMethod", paymentMethod.trim().ifEmpty { "COD" })
            put("appChannel", true)
            put("clientChannel", "app")
            put("vip", false)
        }
        val json = request("POST", "$base/api/storefront/checkout", auth = true, body = body)
        val orderId = firstOrderId(json)
        val message = if (orderId.isNotEmpty()) {
            "Order placed successfully. Order id: $orderId"
        } else {
            "Order placed successfully."
        }
        return MutationResult(
            success = true,
            message = message,
            needsConfirmation = false,
            orderId = orderId,
            cartItemCount = 0,
        )
    }

    fun listOrders(limit: Int): OrderListResult {
        val json = request("GET", "$base/api/storefront/orders", auth = true)
        val items = json.optJSONArray("items")
            ?: json.optJSONArray("orders")
            ?: JSONArray()
        val max = limit.coerceIn(1, 20)
        val orders = mutableListOf<OrderSummary>()
        for (i in 0 until minOf(items.length(), max)) {
            val o = items.optJSONObject(i) ?: continue
            orders.add(
                OrderSummary(
                    id = o.optString("id").ifBlank { o.optString("orderId") },
                    status = o.optString("status").ifBlank { o.optString("state") },
                    total = moneyString(o, "total", "grandTotal", "amount"),
                    createdAt = o.optString("createdAt").ifBlank { o.optString("created_at") },
                ),
            )
        }
        return OrderListResult(orders = orders)
    }

    private fun request(
        method: String,
        url: String,
        auth: Boolean,
        body: JSONObject? = null,
    ): JSONObject {
        val conn = (URL(url).openConnection() as HttpURLConnection).apply {
            requestMethod = method
            connectTimeout = 20_000
            readTimeout = 30_000
            setRequestProperty("Accept", "application/json")
            setRequestProperty("Content-Type", "application/json")
            if (auth) {
                setRequestProperty("Authorization", "Bearer ${requireToken()}")
            }
            doInput = true
            if (body != null) {
                doOutput = true
            }
        }
        try {
            if (body != null) {
                OutputStreamWriter(conn.outputStream, StandardCharsets.UTF_8).use { w ->
                    w.write(body.toString())
                }
            }
            val code = conn.responseCode
            val stream = if (code in 200..299) conn.inputStream else conn.errorStream
            val text = stream?.use { inp ->
                BufferedReader(InputStreamReader(inp, StandardCharsets.UTF_8)).readText()
            }.orEmpty()
            if (code == 401 || code == 403) {
                throw AppFunctionDeniedException(
                    "Buyer session expired or denied ($code). Sign in again in Lani Center.",
                )
            }
            if (code !in 200..299) {
                val err = runCatching { JSONObject(text).optString("error") }.getOrNull()
                    ?.takeIf { it.isNotBlank() }
                    ?: text.take(240).ifBlank { "HTTP $code" }
                throw AppFunctionInvalidArgumentException(err)
            }
            if (text.isBlank()) return JSONObject()
            return JSONObject(text)
        } finally {
            conn.disconnect()
        }
    }

    private fun JSONObject.toProductSummary(): ProductSummary {
        val variants = optJSONArray("variants")
        var defaultVariant = ""
        if (variants != null && variants.length() > 0) {
            defaultVariant = variants.optJSONObject(0)?.optString("id").orEmpty()
        }
        val seller = optJSONObject("seller")
        return ProductSummary(
            id = optString("id"),
            title = optString("title").ifBlank { optString("name") },
            price = moneyString(this, "price", "displayPrice", "minPrice"),
            sellerName = seller?.optString("name")
                ?.ifBlank { seller.optString("storeName") }
                .orEmpty(),
            defaultVariantId = defaultVariant,
        )
    }

    private fun JSONObject.toCartSnapshot(): CartSnapshotResult {
        val items = optJSONArray("items") ?: JSONArray()
        val lines = mutableListOf<CartLine>()
        for (i in 0 until items.length()) {
            val it = items.optJSONObject(i) ?: continue
            val product = it.optJSONObject("product")
            lines.add(
                CartLine(
                    productId = it.optString("productId")
                        .ifBlank { product?.optString("id").orEmpty() },
                    variantId = it.optString("variantId"),
                    title = it.optString("title")
                        .ifBlank { product?.optString("title").orEmpty() }
                        .ifBlank { product?.optString("name").orEmpty() },
                    quantity = it.optInt("quantity", 1),
                    unitPrice = moneyString(it, "unitPrice", "price", "lineTotal"),
                ),
            )
        }
        return CartSnapshotResult(
            items = lines,
            itemCount = lines.sumOf { it.quantity },
            total = moneyString(this, "total", "subtotal", "grandTotal"),
        )
    }

    private fun moneyString(obj: JSONObject, vararg keys: String): String {
        for (k in keys) {
            if (!obj.has(k) || obj.isNull(k)) continue
            val v = obj.opt(k) ?: continue
            when (v) {
                is Number -> return v.toString()
                is String -> if (v.isNotBlank()) return v
            }
        }
        return ""
    }

    private fun firstOrderId(json: JSONObject): String {
        val direct = json.optString("orderId").ifBlank { json.optString("id") }
        if (direct.isNotBlank()) return direct
        val orders = json.optJSONArray("orders") ?: json.optJSONArray("createdOrders")
        if (orders != null && orders.length() > 0) {
            val first = orders.optJSONObject(0)
            return first?.optString("id")?.ifBlank { first.optString("orderId") }.orEmpty()
        }
        return ""
    }
}
