package com.lanicenter.buyer.network

import android.content.Context
import android.content.SharedPreferences
import com.lanicenter.buyer.l10n.LaniL10n
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID
import java.util.concurrent.TimeUnit

/**
 * Live storefront client for https://api.lanicenter.com/api/storefront
 * plus support BFF + health/version endpoints.
 */
class ApiClient(
    context: Context,
    private val baseUrl: String = "https://api.lanicenter.com",
    private val supportBaseUrl: String = "https://support.lanicenter.com",
    private val client: OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(20, TimeUnit.SECONDS)
        .readTimeout(30, TimeUnit.SECONDS)
        .build(),
) {
    private val prefs: SharedPreferences =
        context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private val appContext = context.applicationContext

    var accessToken: String?
        get() = prefs.getString(KEY_ACCESS, null)?.takeIf { it.isNotBlank() }
        set(value) {
            prefs.edit().apply {
                if (value.isNullOrBlank()) remove(KEY_ACCESS) else putString(KEY_ACCESS, value)
                apply()
            }
        }

    var refreshToken: String?
        get() = prefs.getString(KEY_REFRESH, null)?.takeIf { it.isNotBlank() }
        set(value) {
            prefs.edit().apply {
                if (value.isNullOrBlank()) remove(KEY_REFRESH) else putString(KEY_REFRESH, value)
                apply()
            }
        }

    fun clearTokens() {
        prefs.edit().remove(KEY_ACCESS).remove(KEY_REFRESH).apply()
    }

    suspend fun listProducts(
        page: Int = 1,
        pageSize: Int = 24,
        discounts: Boolean = false,
        categoryId: String? = null,
        query: String? = null,
        sellerId: String? = null,
        kind: String? = null,
    ): List<Product> = withContext(Dispatchers.IO) {
        val q = buildString {
            append("page=").append(page)
            append("&pageSize=").append(pageSize)
            if (discounts) append("&discounts=1")
            if (!categoryId.isNullOrBlank()) {
                append("&categoryId=").append(java.net.URLEncoder.encode(categoryId, Charsets.UTF_8.name()))
            }
            if (!query.isNullOrBlank()) {
                append("&q=").append(java.net.URLEncoder.encode(query.trim(), Charsets.UTF_8.name()))
            }
            if (!sellerId.isNullOrBlank()) {
                append("&sellerId=").append(java.net.URLEncoder.encode(sellerId, Charsets.UTF_8.name()))
            }
            if (!kind.isNullOrBlank()) {
                append("&kind=").append(java.net.URLEncoder.encode(kind.trim(), Charsets.UTF_8.name()))
            }
        }
        parseProductList(getJson("/products?$q"))
    }

    suspend fun listSuppliers(query: String? = null): List<Supplier> = withContext(Dispatchers.IO) {
        val path = if (!query.isNullOrBlank()) {
            "/suppliers?q=" + java.net.URLEncoder.encode(query.trim(), Charsets.UTF_8.name())
        } else {
            "/suppliers"
        }
        val json = getJson(path)
        val arr = json.optJSONArray("suppliers") ?: JSONArray()
        buildList {
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                add(parseSupplier(o))
            }
        }
    }

    suspend fun supplier(id: String): SupplierDetail = withContext(Dispatchers.IO) {
        val encoded = java.net.URLEncoder.encode(id, Charsets.UTF_8.name())
        val json = getJson("/suppliers/$encoded")
        val supplierObj = json.optJSONObject("supplier") ?: json
        val products = parseProductArray(json.optJSONArray("products")).ifEmpty {
            listProducts(sellerId = id, pageSize = 24)
        }
        SupplierDetail(
            supplier = parseSupplier(supplierObj),
            products = products,
        )
    }

    suspend fun discovery(): DiscoveryData = withContext(Dispatchers.IO) {
        val json = getJson("/discovery")
        val materials = parseBannerList(json.optJSONArray("materials"))
        val collections = parseBannerList(json.optJSONArray("collections"), titleKey = "title")
        val suppliers = parseBannerList(json.optJSONArray("suppliers"))
        val featured = parseProductArray(json.optJSONArray("featured"))
        val vip = parseProductArray(json.optJSONArray("vip"))
        val deals = parseProductArray(json.optJSONArray("deals")).ifEmpty {
            (featured + vip).filter { it.discountPercent > 0 || it.sponsored }.distinctBy { it.id }
        }
        val catsArr = json.optJSONArray("categories") ?: json.optJSONArray("materials")
        val categories = buildList {
            val src = catsArr ?: JSONArray()
            for (i in 0 until src.length()) {
                val o = src.optJSONObject(i) ?: continue
                add(
                    Category(
                        id = o.optString("id"),
                        name = o.optString("name").ifBlank {
                            o.optString("nameCkb").ifBlank { o.optString("title") }
                        },
                        nameEn = o.optStringOrNull("nameEn"),
                        nameCkb = o.optStringOrNull("nameCkb"),
                        nameAr = o.optStringOrNull("nameAr"),
                        level = o.optInt("level", 1),
                        image = o.optStringOrNull("image"),
                    ),
                )
            }
        }
        DiscoveryData(
            brand = json.optString("brand", "Lani Center"),
            materials = materials,
            categories = categories,
            featured = featured,
            vip = vip,
            deals = deals,
            collections = collections,
            suppliers = suppliers,
        )
    }

    suspend fun listCategories(): List<Category> = withContext(Dispatchers.IO) {
        val body = getRaw("/categories")
        val arr = when {
            body.trimStart().startsWith("[") -> JSONArray(body)
            else -> JSONObject(body).optJSONArray("items") ?: JSONArray()
        }
        buildList {
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                add(
                    Category(
                        id = o.optString("id"),
                        name = o.optString("name").ifBlank {
                            o.optString("nameCkb").ifBlank { o.optString("nameEn") }
                        },
                        nameEn = o.optStringOrNull("nameEn"),
                        nameCkb = o.optStringOrNull("nameCkb"),
                        nameAr = o.optStringOrNull("nameAr"),
                        level = o.optInt("level", 1),
                        image = o.optStringOrNull("image"),
                    ),
                )
            }
        }
    }

    suspend fun product(id: String): Product = withContext(Dispatchers.IO) {
        val encoded = java.net.URLEncoder.encode(id, Charsets.UTF_8.name())
        parseProduct(getJson("/products/$encoded"))
    }

    suspend fun cart(): Cart = withContext(Dispatchers.IO) {
        parseCart(getJson("/cart", auth = true))
    }

    /** PUT /cart — body `{ productId, variantId?, quantity }` (0 removes). */
    suspend fun upsertCart(
        productId: String,
        quantity: Int = 1,
        variantId: String? = null,
    ): Cart = withContext(Dispatchers.IO) {
        val payload = JSONObject()
            .put("productId", productId)
            .put("quantity", quantity)
            .apply {
                if (!variantId.isNullOrBlank()) put("variantId", variantId)
            }
            .toString()
        parseCart(putJson("/cart", payload, auth = true))
    }

    suspend fun wishlist(): List<WishlistItem> = withContext(Dispatchers.IO) {
        val json = getJson("/wishlist", auth = true)
        val arr = json.optJSONArray("items") ?: JSONArray()
        buildList {
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                val productObj = o.optJSONObject("product")
                add(
                    WishlistItem(
                        id = o.optString("id"),
                        productId = o.optString("productId").ifBlank {
                            productObj?.optString("id").orEmpty()
                        },
                        product = productObj?.let { parseProduct(it) },
                    ),
                )
            }
        }
    }

    suspend fun toggleWishlist(productId: String): Boolean = withContext(Dispatchers.IO) {
        val payload = JSONObject().put("productId", productId).toString()
        val json = postJson("/wishlist/toggle", payload, auth = true)
        json.optBoolean("wished", false)
    }

    suspend fun loyalty(): LoyaltyAccount = withContext(Dispatchers.IO) {
        val json = getJson("/loyalty", auth = true)
        val row = json.optJSONObject("loyalty") ?: json
        LoyaltyAccount(
            points = row.optInt("points", row.optInt("balance", 0)),
            tier = row.optString("tier", "BRONZE").ifBlank { "BRONZE" },
        )
    }

    suspend fun loyaltyEarnPreview(cartTotal: Double): LoyaltyEarnPreview = withContext(Dispatchers.IO) {
        val json = getJson("/loyalty/earn-preview?cartTotal=$cartTotal", auth = accessToken != null)
        LoyaltyEarnPreview(
            cartTotal = json.optDouble("cartTotal", cartTotal),
            tier = json.optString("tier", "BRONZE"),
            earnRate = json.optDouble("earnRate", 0.01),
            pointsPreview = json.optInt("pointsPreview", 0),
        )
    }

    suspend fun compare(productIds: List<String>): List<Product> = withContext(Dispatchers.IO) {
        val arr = JSONArray()
        productIds.forEach { arr.put(it) }
        val payload = JSONObject().put("productIds", arr).toString()
        val json = postJson("/compare", payload, auth = false)
        parseProductArray(json.optJSONArray("items"))
    }

    /** POST `/api/storefront/ai-chat` (auth). */
    suspend fun aiChat(
        message: String,
        locale: String,
        history: List<AiChatTurn> = emptyList(),
    ): AiChatReply = withContext(Dispatchers.IO) {
        val hist = JSONArray()
        history.forEach { turn ->
            hist.put(
                JSONObject()
                    .put("role", turn.role)
                    .put("content", turn.content),
            )
        }
        val payload = JSONObject()
            .put("message", message.trim())
            .put("locale", locale)
            .put("history", hist)
            .toString()
        val json = postJson("/ai-chat", payload, auth = true)
        parseAiChatReply(json)
    }

    /** POST `/api/storefront/ai-search`. */
    suspend fun aiSearch(q: String): JSONObject = withContext(Dispatchers.IO) {
        val payload = JSONObject().put("q", q.trim()).toString()
        postJson("/ai-search", payload, auth = false)
    }

    /** POST `/api/storefront/membership/plus` (auth). */
    suspend fun buyPlus(planId: String = "plus_30", paymentMethod: String = "COD"): Boolean =
        withContext(Dispatchers.IO) {
            val payload = JSONObject()
                .put("planId", planId)
                .put("paymentMethod", paymentMethod)
                .toString()
            val json = postJson("/membership/plus", payload, auth = true)
            json.optBoolean("ok", false) || json.optJSONObject("membership") != null
        }

    fun compareIds(): List<String> {
        val raw = prefs.getString(KEY_COMPARE, "").orEmpty()
        if (raw.isBlank()) return emptyList()
        return raw.split(',').map { it.trim() }.filter { it.isNotEmpty() }.take(COMPARE_MAX)
    }

    fun compareContains(productId: String): Boolean {
        val id = productId.trim()
        return id.isNotEmpty() && compareIds().contains(id)
    }

    fun toggleCompare(productId: String): CompareToggleResult {
        val id = productId.trim()
        if (id.isEmpty()) return CompareToggleResult.REMOVED
        val next = compareIds().toMutableList()
        if (next.contains(id)) {
            next.remove(id)
            saveCompareIds(next)
            return CompareToggleResult.REMOVED
        }
        if (next.size >= COMPARE_MAX) return CompareToggleResult.FULL
        next.add(id)
        saveCompareIds(next)
        return CompareToggleResult.ADDED
    }

    fun clearCompare() {
        prefs.edit().remove(KEY_COMPARE).apply()
    }

    private fun saveCompareIds(ids: List<String>) {
        prefs.edit().putString(KEY_COMPARE, ids.take(COMPARE_MAX).joinToString(",")).apply()
    }

    suspend fun listOrders(): List<OrderSummary> = withContext(Dispatchers.IO) {
        val json = getJson("/orders", auth = true)
        val arr = json.optJSONArray("items") ?: JSONArray()
        buildList {
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                add(parseOrderSummary(o))
            }
        }
    }

    suspend fun order(id: String): OrderDetail = withContext(Dispatchers.IO) {
        val encoded = java.net.URLEncoder.encode(id, Charsets.UTF_8.name())
        parseOrderDetail(getJson("/orders/$encoded", auth = true))
    }

    suspend fun orderTracking(id: String): OrderTracking = withContext(Dispatchers.IO) {
        val encoded = java.net.URLEncoder.encode(id, Charsets.UTF_8.name())
        parseTracking(getJson("/orders/$encoded/tracking", auth = true))
    }

    suspend fun listAddresses(): List<BuyerAddress> = withContext(Dispatchers.IO) {
        val json = getJson("/addresses", auth = true)
        val arr = json.optJSONArray("items") ?: JSONArray()
        buildList {
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                add(parseAddress(o))
            }
        }
    }

    suspend fun upsertAddress(address: BuyerAddress): BuyerAddress = withContext(Dispatchers.IO) {
        val payload = JSONObject()
            .apply {
                if (address.id.isNotBlank()) put("id", address.id)
                put("fullName", address.fullName)
                put("phone", address.phone)
                put("governorate", address.governorate)
                put("district", address.district)
                put("landmark", address.landmark)
                put("isDefault", address.isDefault)
                address.latitude?.let { put("latitude", it) }
                address.longitude?.let { put("longitude", it) }
            }
            .toString()
        parseAddress(postJson("/addresses", payload, auth = true))
    }

    suspend fun deleteAddress(id: String) = withContext(Dispatchers.IO) {
        val encoded = java.net.URLEncoder.encode(id, Charsets.UTF_8.name())
        deleteRaw("/addresses/$encoded", auth = true)
    }

    suspend fun listPaymentMethods(sellerId: String? = null): List<PaymentMethods.Option> =
        withContext(Dispatchers.IO) {
            val q = if (!sellerId.isNullOrBlank()) {
                "?sellerId=" + java.net.URLEncoder.encode(sellerId, Charsets.UTF_8.name())
            } else {
                ""
            }
            runCatching {
                val json = getJson("/payment-methods$q", auth = false)
                val arr = json.optJSONArray("methods") ?: JSONArray()
                buildList {
                    for (i in 0 until arr.length()) {
                        val o = arr.optJSONObject(i) ?: continue
                        val id = o.optString("id").uppercase()
                        if (id.isBlank()) continue
                        add(
                            PaymentMethods.Option(
                                id = id,
                                label = o.optString("label").ifBlank { id },
                                type = o.optString("type", if (id == "COD") "cod" else "wallet"),
                            ),
                        )
                    }
                }.sortedBy { if (it.id == "COD") 1 else 0 }
            }.getOrElse { PaymentMethods.WALLET }
        }

    suspend fun checkout(request: CheckoutRequest): CheckoutResult = withContext(Dispatchers.IO) {
        val payload = JSONObject()
            .put("customerName", request.customerName)
            .put("phone", request.phone)
            .put("governorate", request.governorate)
            .put("district", request.district)
            .put("landmark", request.landmark)
            .put("paymentMethod", request.paymentMethod)
            .put("clientChannel", request.clientChannel)
            .put("vip", request.vip)
            .put("appChannel", request.appChannel)
            .put("qiNative", request.qiNative)
            .put("qiInAppCard", request.qiInAppCard || request.paymentMethod.equals("QI", ignoreCase = true))
            .apply {
                request.latitude?.let { put("latitude", it) }
                request.longitude?.let { put("longitude", it) }
                request.couponCode?.takeIf { it.isNotBlank() }?.let { put("couponCode", it) }
            }
            .toString()
        val json = postJson("/checkout", payload, auth = true)
        val orders = json.optJSONArray("orders")
        val primary = json.optJSONObject("order")
        val orderId = primary?.optString("id")?.takeIf { it.isNotBlank() }
            ?: orders?.optJSONObject(0)?.optString("id")?.takeIf { it.isNotBlank() }
        val paymentObj = json.optJSONObject("payment")
            ?: primary?.optJSONObject("payment")
        val payStatus = primary?.optStringOrNull("paymentStatus")
            ?: json.optStringOrNull("paymentStatus")
        CheckoutResult(
            status = json.optString("status", "ok"),
            paymentMethod = json.optStringOrNull("paymentMethod")
                ?: primary?.optStringOrNull("paymentMethod"),
            orderId = orderId,
            orderCount = orders?.length() ?: if (orderId != null) 1 else 0,
            paymentStatus = payStatus,
            payment = paymentObj?.let { parsePaymentInfo(it) },
            rawMessage = json.optStringOrNull("error"),
        )
    }

    suspend fun paymentStatus(orderId: String): PaymentStatus = withContext(Dispatchers.IO) {
        val encoded = java.net.URLEncoder.encode(orderId, Charsets.UTF_8.name())
        val json = getJson("/orders/$encoded/payment-status", auth = true)
        val paymentObj = json.optJSONObject("payment")
        PaymentStatus(
            orderId = json.optString("orderId").ifBlank { orderId },
            paymentStatus = json.optString("paymentStatus", "PENDING"),
            status = json.optString("status", ""),
            paymentMethod = json.optStringOrNull("paymentMethod"),
            payment = paymentObj?.let { parsePaymentInfo(it) },
        )
    }

    suspend fun me(): Buyer = withContext(Dispatchers.IO) {
        val json = getJson("/auth/me", auth = true)
        val buyer = json.optJSONObject("buyer") ?: json
        parseBuyer(buyer)
    }

    /** PATCH /api/storefront/auth/me — Flutter edit_profile_screen (name / phone / email). */
    suspend fun updateMe(name: String, phone: String?, email: String?): Buyer =
        withContext(Dispatchers.IO) {
            val payload = JSONObject()
                .put("name", name.trim())
                .apply {
                    if (!phone.isNullOrBlank()) put("phone", phone.trim())
                    if (!email.isNullOrBlank()) put("email", email.trim())
                }
                .toString()
            val json = patchJson("/auth/me", payload, auth = true)
            val buyer = json.optJSONObject("buyer") ?: json
            parseBuyer(buyer)
        }

    /** GET /api/storefront/suppliers/saved — followed suppliers. */
    suspend fun listSavedSuppliers(): List<Supplier> = withContext(Dispatchers.IO) {
        val json = getJson("/suppliers/saved", auth = true)
        val arr = json.optJSONArray("suppliers") ?: JSONArray()
        buildList {
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                add(parseSupplier(o))
            }
        }
    }

    suspend fun login(login: String, password: String): AuthTokens = withContext(Dispatchers.IO) {
        val payload = JSONObject()
            .put("identifier", login)
            .put("password", password)
            .toString()
        persistLogin(postJson("/auth/login", payload, auth = false))
    }

    suspend fun verifyLogin2fa(mfaToken: String, code: String): AuthTokens =
        withContext(Dispatchers.IO) {
            val payload = JSONObject()
                .put("mfaToken", mfaToken)
                .put("code", code.trim())
                .toString()
            persistLogin(postJson("/auth/2fa/verify", payload, auth = false))
        }

    suspend fun forgotPassword(phone: String): JSONObject = withContext(Dispatchers.IO) {
        val payload = JSONObject().put("phone", phone.trim()).toString()
        postJson("/auth/forgot-password", payload, auth = false)
    }

    suspend fun resetPassword(phone: String, code: String, newPassword: String): JSONObject =
        withContext(Dispatchers.IO) {
            val payload = JSONObject()
                .put("phone", phone.trim())
                .put("code", code.trim())
                .put("password", newPassword)
                .toString()
            postJson("/auth/reset-password", payload, auth = false)
        }

    suspend fun sendLoginOtp(phone: String, channel: String = "telegram"): JSONObject =
        withContext(Dispatchers.IO) {
            val payload = JSONObject()
                .put("phone", phone)
                .put("channel", channel)
                .put("provider", channel)
                .put("app", "buyer")
                .toString()
            postJson("/auth/send-login-otp", payload, auth = false)
        }

    suspend fun verifyLoginOtp(
        phone: String,
        code: String,
        channel: String? = null,
    ): AuthTokens = withContext(Dispatchers.IO) {
        val payload = JSONObject()
            .put("phone", phone)
            .put("code", code)
            .apply {
                if (!channel.isNullOrBlank()) {
                    put("channel", channel)
                    put("provider", channel)
                }
            }
            .toString()
        persistLogin(postJson("/auth/verify-login-otp", payload, auth = false))
    }

    suspend fun sendRegisterOtp(phone: String, channel: String = "telegram"): JSONObject =
        withContext(Dispatchers.IO) {
            val payload = JSONObject()
                .put("phone", phone)
                .put("channel", channel)
                .put("provider", channel)
                .put("app", "buyer")
                .toString()
            postJson("/auth/send-register-otp", payload, auth = false)
        }

    suspend fun register(
        name: String,
        password: String,
        code: String,
        phone: String? = null,
        email: String? = null,
    ): AuthTokens = withContext(Dispatchers.IO) {
        val payload = JSONObject()
            .put("name", name)
            .put("password", password)
            .put("code", code)
            .apply {
                if (!phone.isNullOrBlank()) put("phone", phone)
                if (!email.isNullOrBlank()) put("email", email)
            }
            .toString()
        persistLogin(postJson("/auth/register", payload, auth = false))
    }

    /** Exchange Google OpenID ID token for storefront session. */
    suspend fun loginWithGoogle(idToken: String): AuthTokens = withContext(Dispatchers.IO) {
        if (idToken.isBlank()) {
            error("Google ID token missing — Sign-In failed or is misconfigured (SHA / OAuth client).")
        }
        val payload = JSONObject().put("idToken", idToken).toString()
        persistLogin(postJson("/auth/google", payload, auth = false))
    }

    suspend fun openSupportSession(
        buyerId: String? = null,
        name: String? = null,
        phone: String? = null,
        email: String? = null,
        orderId: String? = null,
        source: String? = "buyer-android",
    ): SupportSession = withContext(Dispatchers.IO) {
        val payload = JSONObject().apply {
            if (!buyerId.isNullOrBlank()) put("buyerId", buyerId)
            if (!name.isNullOrBlank()) put("name", name)
            if (!phone.isNullOrBlank()) put("phone", phone)
            if (!email.isNullOrBlank()) put("email", email)
            if (!orderId.isNullOrBlank()) put("orderId", orderId)
            if (!source.isNullOrBlank()) put("source", source)
        }.toString()
        val json = postAbsolute("$supportBaseUrl/api/support/chat/session", payload)
        val token = json.optString("authToken")
        if (token.isBlank()) error("Support session missing authToken")
        SupportSession(
            authToken = token,
            pubsubToken = json.optStringOrNull("pubsubToken"),
            cableUrl = json.optStringOrNull("cableUrl"),
            contactId = json.optInt("contactId").takeIf { json.has("contactId") && !json.isNull("contactId") },
            welcomeTitle = json.optString("welcomeTitle", "Lani Center Support"),
            welcomeTagline = json.optString("welcomeTagline", ""),
            outOfOfficeMessage = json.optString("outOfOfficeMessage", ""),
            csatEnabled = json.optBoolean("csatEnabled", false),
        )
    }

    suspend fun listSupportMessages(authToken: String): List<SupportMessage> =
        withContext(Dispatchers.IO) {
            val text = getAbsolute(
                "$supportBaseUrl/api/support/chat/messages",
                extraHeaders = mapOf("X-Support-Token" to authToken),
            )
            val list = when {
                text.trimStart().startsWith("[") -> JSONArray(text)
                else -> {
                    val o = JSONObject(text)
                    o.optJSONArray("payload") ?: o.optJSONArray("items") ?: JSONArray()
                }
            }
            buildList {
                for (i in 0 until list.length()) {
                    val o = list.optJSONObject(i) ?: continue
                    val type = o.opt("message_type")
                    val fromBuyer = type == 0 || type == "incoming" || type == "0" || type == 0.0
                    val content = o.optString("content")
                    val contentType = o.optString("content_type", "text")
                    if (content.isBlank() && contentType != "input_csat") continue
                    val sender = o.optJSONObject("sender")
                    add(
                        SupportMessage(
                            id = o.optInt("id", 0),
                            content = content,
                            isFromBuyer = fromBuyer,
                            createdAt = o.optString("created_at").takeIf { it.isNotBlank() },
                            senderName = sender?.optString("name")?.takeIf { it.isNotBlank() }
                                ?: sender?.optString("available_name")?.takeIf { it.isNotBlank() },
                            contentType = contentType,
                        ),
                    )
                }
            }.sortedBy { it.id }
        }

    suspend fun sendSupportMessage(authToken: String, content: String): SupportMessage? =
        withContext(Dispatchers.IO) {
            val payload = JSONObject().put("content", content).toString()
            val json = postAbsolute(
                "$supportBaseUrl/api/support/chat/messages",
                payload,
                extraHeaders = mapOf("X-Support-Token" to authToken),
            )
            SupportMessage(
                id = json.optInt("id", 0),
                content = json.optString("content", content),
                isFromBuyer = true,
                createdAt = json.optString("created_at").takeIf { it.isNotBlank() },
                senderName = null,
                contentType = json.optString("content_type", "text"),
            )
        }

    /**
     * Soft/force update stub: `/api/health` → `/api/storefront/health` →
     * `https://app.lanicenter.com/releases/app-version.json`.
     */
    suspend fun checkAppUpdate(currentVersion: String): UpdateCheckResult =
        withContext(Dispatchers.IO) {
            val remote = tryHealth("$baseUrl/api/health")
                ?: tryHealth("$baseUrl/api/storefront/health")
                ?: tryPublishedJson("https://app.lanicenter.com")
                ?: tryPublishedJson("https://lanicenter.com")
            if (remote == null) {
                return@withContext UpdateCheckResult(
                    severity = UpdateSeverity.NONE,
                    currentVersion = currentVersion,
                )
            }
            val (min, soft, live, url) = remote
            if (min.isNotBlank() && compareVersions(currentVersion, min) < 0) {
                return@withContext UpdateCheckResult(
                    severity = UpdateSeverity.FORCE,
                    storeUrl = url,
                    minVersion = min,
                    currentVersion = currentVersion,
                    liveVersion = live.ifBlank { min },
                )
            }
            if (soft.isNotBlank() && compareVersions(currentVersion, soft) < 0) {
                val dismissed = prefs.getString(KEY_SOFT_DISMISS, null)
                if (dismissed == soft) {
                    return@withContext UpdateCheckResult(
                        severity = UpdateSeverity.NONE,
                        storeUrl = url,
                        currentVersion = currentVersion,
                        liveVersion = live.ifBlank { soft },
                    )
                }
                return@withContext UpdateCheckResult(
                    severity = UpdateSeverity.SOFT,
                    storeUrl = url,
                    minVersion = soft,
                    currentVersion = currentVersion,
                    liveVersion = live.ifBlank { soft },
                )
            }
            UpdateCheckResult(
                severity = UpdateSeverity.NONE,
                storeUrl = url,
                currentVersion = currentVersion,
                liveVersion = live.ifBlank { currentVersion },
            )
        }

    fun dismissSoftUpdate(version: String?) {
        if (version.isNullOrBlank()) return
        prefs.edit().putString(KEY_SOFT_DISMISS, version).apply()
    }

    fun currentAppVersion(): String {
        return try {
            val p = appContext.packageManager.getPackageInfo(appContext.packageName, 0)
            val name = p.versionName?.trim().orEmpty()
            val code = if (android.os.Build.VERSION.SDK_INT >= 28) {
                p.longVersionCode
            } else {
                @Suppress("DEPRECATION")
                p.versionCode.toLong()
            }
            if (name.isBlank()) "0.1.0+$code" else "$name+$code"
        } catch (_: Exception) {
            "0.1.0+1"
        }
    }

    fun logoutLocal() = clearTokens()

    /** Server revoke + clear local tokens (Flutter AuthService.logout). */
    suspend fun logout() = withContext(Dispatchers.IO) {
        val refresh = refreshToken
        try {
            val payload = JSONObject().apply {
                if (!refresh.isNullOrBlank()) put("refreshToken", refresh)
            }.toString()
            postJson("/auth/logout", payload, auth = accessToken != null)
        } catch (_: Exception) {
            /* best-effort */
        }
        clearTokens()
    }

    private fun persistLogin(json: JSONObject): AuthTokens {
        if (json.optBoolean("requires2FA", false)) {
            val mfa = json.optString("mfaToken").trim()
            if (mfa.isNotEmpty()) throw MfaRequiredException(mfa)
            error("2FA required")
        }
        return persistTokens(json)
    }

    private fun persistTokens(json: JSONObject): AuthTokens {
        val access = json.optString("accessToken")
        if (access.isBlank()) error("Login response missing accessToken")
        val refresh = json.optStringOrNull("refreshToken")
        val buyerObj = json.optJSONObject("buyer")
        val tokens = AuthTokens(
            accessToken = access,
            refreshToken = refresh,
            buyer = buyerObj?.let { parseBuyer(it) },
        )
        accessToken = tokens.accessToken
        refreshToken = tokens.refreshToken
        return tokens
    }

    private fun parseCart(json: JSONObject): Cart {
        val itemsArr = json.optJSONArray("items") ?: JSONArray()
        val items = buildList {
            for (i in 0 until itemsArr.length()) {
                val o = itemsArr.optJSONObject(i) ?: continue
                val product = o.optJSONObject("product")
                val seller = o.optJSONObject("seller")
                    ?: product?.optJSONObject("seller")
                    ?: product?.optJSONObject("supplier")
                add(
                    CartItem(
                        id = o.optString("id"),
                        productId = o.optString("productId"),
                        variantId = o.optStringOrNull("variantId"),
                        quantity = o.optInt("quantity", o.optInt("qty", 0)),
                        unitPrice = o.optDouble("unitPrice", 0.0),
                        lineTotal = o.optDouble("lineTotal", 0.0),
                        productName = product?.optString("name")?.takeIf { it.isNotBlank() }
                            ?: o.optStringOrNull("name"),
                        productImage = product?.optString("image")?.takeIf { it.isNotBlank() },
                        sellerName = seller?.optString("name")?.takeIf { it.isNotBlank() }
                            ?: o.optStringOrNull("sellerName"),
                        sellerId = seller?.optString("id")?.takeIf { it.isNotBlank() }
                            ?: o.optStringOrNull("sellerId"),
                    ),
                )
            }
        }
        return Cart(
            items = items,
            itemCount = json.optInt("itemCount", items.sumOf { it.quantity }),
            subtotal = json.optDouble("subtotal", json.optDouble("total", 0.0)),
            currency = json.optString("currency", "IQD"),
        )
    }

    private data class RemoteVersion(
        val min: String,
        val soft: String,
        val live: String,
        val url: String?,
    )

    private fun tryHealth(url: String): RemoteVersion? {
        return try {
            val text = getAbsolute(url)
            val data = JSONObject(text)
            val published = data.optString("publishedAppVersion").trim()
            val softRaw = data.optString("softMinAppVersion").trim()
            val min = data.optString("minAppVersion").trim()
            val soft = when {
                softRaw.isBlank() -> published
                published.isNotBlank() && compareVersions(softRaw, published) > 0 -> published
                else -> softRaw.ifBlank { published }
            }
            val apk = data.optStringOrNull("apkDownloadUrl")
                ?: data.optStringOrNull("androidApkUrl")
                ?: data.optStringOrNull("downloadUrl")
            RemoteVersion(min, soft, published.ifBlank { soft }, apk)
        } catch (_: Exception) {
            null
        }
    }

    private fun tryPublishedJson(host: String): RemoteVersion? {
        return try {
            val base = host.trimEnd('/')
            val text = getAbsolute("$base/releases/app-version.json")
            val data = JSONObject(text)
            val version = data.optString("version").trim()
            if (version.isBlank()) return null
            val force = data.optBoolean("forceUpdate", false)
            val file = data.optString("file").trim()
            val apkUrl = when {
                file.isNotBlank() -> "$base/releases/$file"
                else -> "$base/download/apk?app=buyer"
            }
            RemoteVersion(
                min = if (force) version else "",
                soft = if (force) "" else version,
                live = version,
                url = apkUrl,
            )
        } catch (_: Exception) {
            null
        }
    }

    private fun deviceId(): String {
        val existing = prefs.getString(KEY_DEVICE, null)?.takeIf { it.isNotBlank() }
        if (existing != null) return existing
        val created = UUID.randomUUID().toString()
        prefs.edit().putString(KEY_DEVICE, created).apply()
        return created
    }

    private fun applyStorefrontHeaders(builder: Request.Builder): Request.Builder {
        return builder
            .header("Accept", "application/json")
            .header("X-Client", "lanicenter-android")
            .header("Accept-Language", LaniL10n.language)
            .header("X-Device-Id", deviceId())
    }

    private fun getJson(path: String, auth: Boolean = false): JSONObject =
        JSONObject(getRaw(path, auth))

    private fun getRaw(path: String, auth: Boolean = false): String {
        val trimmed = if (path.startsWith("/")) path else "/$path"
        val builder = applyStorefrontHeaders(
            Request.Builder()
                .url("$baseUrl/api/storefront$trimmed")
                .get(),
        )
        if (auth) {
            val token = accessToken ?: throw ApiException(401, "Not signed in")
            builder.header("Authorization", "Bearer $token")
        }
        return execute(builder.build())
    }

    private fun postJson(path: String, jsonBody: String, auth: Boolean = false): JSONObject {
        val trimmed = if (path.startsWith("/")) path else "/$path"
        val body = jsonBody.toRequestBody(JSON_MEDIA)
        val builder = applyStorefrontHeaders(
            Request.Builder()
                .url("$baseUrl/api/storefront$trimmed")
                .header("Content-Type", "application/json")
                .post(body),
        )
        if (auth) {
            val token = accessToken ?: throw ApiException(401, "Not signed in")
            builder.header("Authorization", "Bearer $token")
        }
        return JSONObject(execute(builder.build()))
    }

    private fun putJson(path: String, jsonBody: String, auth: Boolean = false): JSONObject {
        val trimmed = if (path.startsWith("/")) path else "/$path"
        val body = jsonBody.toRequestBody(JSON_MEDIA)
        val builder = applyStorefrontHeaders(
            Request.Builder()
                .url("$baseUrl/api/storefront$trimmed")
                .header("Content-Type", "application/json")
                .put(body),
        )
        if (auth) {
            val token = accessToken ?: throw ApiException(401, "Not signed in")
            builder.header("Authorization", "Bearer $token")
        }
        return JSONObject(execute(builder.build()))
    }

    private fun patchJson(path: String, jsonBody: String, auth: Boolean = false): JSONObject {
        val trimmed = if (path.startsWith("/")) path else "/$path"
        val body = jsonBody.toRequestBody(JSON_MEDIA)
        val builder = applyStorefrontHeaders(
            Request.Builder()
                .url("$baseUrl/api/storefront$trimmed")
                .header("Content-Type", "application/json")
                .patch(body),
        )
        if (auth) {
            val token = accessToken ?: throw ApiException(401, "Not signed in")
            builder.header("Authorization", "Bearer $token")
        }
        return JSONObject(execute(builder.build()))
    }

    private fun deleteRaw(path: String, auth: Boolean = false): String {
        val trimmed = if (path.startsWith("/")) path else "/$path"
        val builder = applyStorefrontHeaders(
            Request.Builder()
                .url("$baseUrl/api/storefront$trimmed")
                .delete(),
        )
        if (auth) {
            val token = accessToken ?: throw ApiException(401, "Not signed in")
            builder.header("Authorization", "Bearer $token")
        }
        return execute(builder.build())
    }

    private fun getAbsolute(url: String, extraHeaders: Map<String, String> = emptyMap()): String {
        val builder = Request.Builder()
            .url(url)
            .header("Accept", "application/json")
            .header("X-Client", "lanicenter-android")
            .get()
        extraHeaders.forEach { (k, v) -> builder.header(k, v) }
        return execute(builder.build())
    }

    private fun postAbsolute(
        url: String,
        jsonBody: String,
        extraHeaders: Map<String, String> = emptyMap(),
    ): JSONObject {
        val body = jsonBody.toRequestBody(JSON_MEDIA)
        val builder = Request.Builder()
            .url(url)
            .header("Accept", "application/json")
            .header("Content-Type", "application/json")
            .header("X-Client", "lanicenter-android")
            .post(body)
        extraHeaders.forEach { (k, v) -> builder.header(k, v) }
        return JSONObject(execute(builder.build()))
    }

    private fun execute(request: Request, retried: Boolean = false): String {
        client.newCall(request).execute().use { response ->
            val text = response.body?.string().orEmpty()
            if (response.code == 401 && !retried && request.header("Authorization") != null) {
                if (tryRefreshAccessToken()) {
                    val token = accessToken
                    if (!token.isNullOrBlank()) {
                        val retry =
                            request.newBuilder()
                                .header("Authorization", "Bearer $token")
                                .build()
                        return execute(retry, retried = true)
                    }
                }
            }
            if (!response.isSuccessful) {
                val obj = runCatching { JSONObject(text) }.getOrNull()
                val err = obj?.optString("error")?.takeIf { it.isNotBlank() }
                    ?: "HTTP ${response.code}"
                throw ApiException(
                    code = response.code,
                    message = err,
                    errorKey = obj?.optString("errorKey")?.takeIf { it.isNotBlank() },
                    remaining = obj?.takeIf { it.has("remaining") }?.optInt("remaining"),
                    limit = obj?.takeIf { it.has("limit") }?.optInt("limit"),
                    plusActive = obj?.optBoolean("plusActive", false) == true,
                )
            }
            return text.ifBlank { "{}" }
        }
    }

    /** Align with Flutter Dio refresh interceptor — POST /auth/refresh. */
    private fun tryRefreshAccessToken(): Boolean {
        val refresh = refreshToken ?: return false
        return try {
            val payload = JSONObject().put("refreshToken", refresh).toString()
            val body = payload.toRequestBody(JSON_MEDIA)
            val req =
                Request.Builder()
                    .url("$baseUrl/api/storefront/auth/refresh")
                    .header("Accept", "application/json")
                    .header("Content-Type", "application/json")
                    .post(body)
                    .build()
            client.newCall(req).execute().use { response ->
                val text = response.body?.string().orEmpty()
                if (!response.isSuccessful) {
                    clearTokens()
                    return false
                }
                persistTokens(JSONObject(text.ifBlank { "{}" }))
                true
            }
        } catch (_: Exception) {
            clearTokens()
            false
        }
    }

    private fun parseAiChatReply(json: JSONObject): AiChatReply {
        val productIds = buildList {
            val arr = json.optJSONArray("productIds") ?: JSONArray()
            for (i in 0 until arr.length()) {
                val id = arr.optString(i).trim()
                if (id.isNotEmpty()) add(id)
            }
        }
        val suggestions = buildList {
            val arr = json.optJSONArray("suggestions") ?: JSONArray()
            for (i in 0 until arr.length()) {
                val s = arr.optString(i).trim()
                if (s.isNotEmpty()) add(s)
            }
        }
        val actions = buildList {
            val arr = json.optJSONArray("actions") ?: JSONArray()
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                val type = o.optString("type").trim()
                if (type.isEmpty()) continue
                add(
                    AiChatAction(
                        type = type,
                        query = o.optString("query").takeIf { it.isNotBlank() },
                        productId = o.optString("productId").takeIf { it.isNotBlank() },
                    ),
                )
            }
        }
        return AiChatReply(
            reply = json.optString("reply").trim(),
            searchQuery = json.optString("searchQuery").takeIf { it.isNotBlank() },
            productIds = productIds,
            suggestions = suggestions,
            actions = actions,
            remaining = if (json.has("remaining")) json.optInt("remaining") else null,
            limit = if (json.has("limit")) json.optInt("limit") else null,
            plusActive = json.optBoolean("plusActive", false),
        )
    }

        companion object {
        private const val PREFS = "lani_buyer"
        const val KEY_ACCESS = "lani_buyer_access"
        private const val KEY_REFRESH = "lani_buyer_refresh"
        private const val KEY_SOFT_DISMISS = "lani_soft_update_dismissed_for"
        private const val KEY_COMPARE = "lani_compare_ids"
        private const val KEY_DEVICE = "lani_device_id"
        private const val COMPARE_MAX = 4
        private val JSON_MEDIA = "application/json; charset=utf-8".toMediaType()

        fun parseProductList(json: JSONObject): List<Product> =
            parseProductArray(json.optJSONArray("items"))

        fun parseProductArray(arr: JSONArray?): List<Product> {
            if (arr == null) return emptyList()
            return buildList {
                for (i in 0 until arr.length()) {
                    val o = arr.optJSONObject(i) ?: continue
                    add(parseProduct(o))
                }
            }
        }

        fun parseProduct(o: JSONObject): Product {
            val variantsArr = o.optJSONArray("variants")
            val variants = buildList {
                if (variantsArr != null) {
                    for (i in 0 until variantsArr.length()) {
                        val v = variantsArr.optJSONObject(i) ?: continue
                        val attrsObj = v.optJSONObject("attributes")
                        val attrs = mutableMapOf<String, String>()
                        if (attrsObj != null) {
                            val keys = attrsObj.keys()
                            while (keys.hasNext()) {
                                val k = keys.next()
                                attrs[k] = attrsObj.optString(k)
                            }
                        }
                        val title = v.optString("titleEn").ifBlank {
                            v.optString("title").ifBlank {
                                v.optString("titleCkb").ifBlank { v.optString("sku") }
                            }
                        }
                        add(
                            ProductVariant(
                                id = v.optString("id"),
                                sku = v.optString("sku"),
                                title = title,
                                retailPrice = v.optDouble("retailPrice", v.optDouble("price", 0.0)),
                                stock = v.optInt("stock", v.optInt("availableStock", 0)),
                                isAvailable = v.optBoolean("isAvailable", true),
                                imageUrl = v.optStringOrNull("imageUrl") ?: v.optStringOrNull("image"),
                                attributes = attrs,
                            ),
                        )
                    }
                }
            }
            val tiersArr = o.optJSONArray("priceTiers")
            val tiers = buildList {
                if (tiersArr != null) {
                    for (i in 0 until tiersArr.length()) {
                        val t = tiersArr.optJSONObject(i) ?: continue
                        add(
                            PriceTier(
                                tier = t.optString("tier", "t${i + 1}"),
                                minQty = t.optInt("minQty", t.optInt("moq", 1)),
                                unitPrice = t.optDouble("unitPrice", t.optDouble("price", 0.0)),
                            ),
                        )
                    }
                }
            }.sortedBy { it.minQty }
            return Product(
                id = o.optString("id"),
                name = o.optString("name").ifBlank {
                    o.optString("nameCkb").ifBlank { o.optString("nameEn") }
                },
                nameEn = o.optStringOrNull("nameEn"),
                nameCkb = o.optStringOrNull("nameCkb"),
                nameAr = o.optStringOrNull("nameAr"),
                brand = o.optStringOrNull("brand"),
                category = o.optStringOrNull("category"),
                condition = o.optStringOrNull("condition"),
                price = o.optDouble("price", 0.0),
                retailPrice = o.optDouble("retailPrice", o.optDouble("price", 0.0)),
                image = o.optStringOrNull("image"),
                inStock = o.optBoolean("inStock", true),
                priceUnit = o.optString("priceUnit", "IQD"),
                discountPercent = o.optInt("discountPercent", 0),
                variants = variants,
                priceTiers = tiers,
                summary = o.optStringOrNull("summary"),
                sponsored = o.optBoolean("sponsored", false),
            )
        }

        fun parseBuyer(o: JSONObject): Buyer = Buyer(
            id = o.optString("id"),
            name = o.optString("name"),
            email = o.optStringOrNull("email"),
            phone = o.optStringOrNull("phone"),
        )

        fun parsePaymentInfo(o: JSONObject): PaymentInfo {
            val deepLink = o.optStringOrNull("deepLink")
                ?: o.optStringOrNull("openUrl")
                ?: o.optStringOrNull("payUrl")
                ?: o.optStringOrNull("personalAppLink")
                ?: o.optStringOrNull("appLink")
                ?: o.optStringOrNull("mobileAppLink")
            return PaymentInfo(
                qrCode = o.optStringOrNull("qrCode"),
                readableCode = o.optStringOrNull("readableCode"),
                deepLink = deepLink,
            )
        }

        fun parseOrderSummary(o: JSONObject): OrderSummary = OrderSummary(
            id = o.optString("id"),
            status = o.optString("status"),
            total = o.optDouble("total", o.optDouble("codAmountIqd", 0.0)),
            currency = o.optString("currency", "IQD"),
            paymentMethod = o.optString("paymentMethod", "COD"),
            paymentStatus = o.optString("paymentStatus", "NOT_REQUIRED"),
            governorate = o.optStringOrNull("governorate"),
            district = o.optStringOrNull("district"),
            createdAt = o.optStringOrNull("createdAt"),
            parcelsCount = o.optInt("parcelsCount", 0),
        )

        fun parseOrderDetail(o: JSONObject): OrderDetail {
            val itemsArr = o.optJSONArray("items") ?: o.optJSONArray("lines") ?: JSONArray()
            val items = buildList {
                for (i in 0 until itemsArr.length()) {
                    val line = itemsArr.optJSONObject(i) ?: continue
                    val product = line.optJSONObject("product")
                    add(
                        OrderLine(
                            productId = line.optString("productId").ifBlank {
                                product?.optString("id").orEmpty()
                            },
                            variantId = line.optStringOrNull("variantId"),
                            name = line.optString("name").ifBlank {
                                product?.optString("name").orEmpty()
                            }.ifBlank { line.optString("productId") },
                            quantity = line.optInt("quantity", line.optInt("qty", 1)),
                            unitPrice = line.optDouble("unitPrice", 0.0),
                            lineTotal = line.optDouble("lineTotal", 0.0),
                            image = product?.optStringOrNull("image") ?: line.optStringOrNull("image"),
                        ),
                    )
                }
            }
            val trackingObj = o.optJSONObject("tracking")
            return OrderDetail(
                id = o.optString("id"),
                status = o.optString("status"),
                total = o.optDouble("total", o.optDouble("codAmountIqd", 0.0)),
                currency = o.optString("currency", "IQD"),
                paymentMethod = o.optString("paymentMethod", "COD"),
                paymentStatus = o.optString("paymentStatus", "NOT_REQUIRED"),
                customerName = o.optStringOrNull("customerName"),
                phone = o.optStringOrNull("phone"),
                governorate = o.optStringOrNull("governorate"),
                district = o.optStringOrNull("district"),
                landmark = o.optStringOrNull("landmark"),
                createdAt = o.optStringOrNull("createdAt"),
                items = items,
                tracking = trackingObj?.let { parseTracking(it) },
            )
        }

        fun parseTracking(o: JSONObject): OrderTracking {
            val pipelineArr = o.optJSONArray("pipeline")
            val pipeline = if (pipelineArr != null && pipelineArr.length() > 0) {
                buildList {
                    for (i in 0 until pipelineArr.length()) add(pipelineArr.optString(i))
                }
            } else {
                listOf("PENDING", "PROCESSING", "DISPATCHED", "DELIVERED")
            }
            val eventsArr = o.optJSONArray("timeline")
                ?: o.optJSONArray("events")
                ?: o.optJSONArray("steps")
            val timeline = buildList {
                if (eventsArr != null) {
                    for (i in 0 until eventsArr.length()) {
                        val e = eventsArr.optJSONObject(i) ?: continue
                        add(
                            TrackingEvent(
                                key = e.optString("key").ifBlank { e.optString("status") },
                                label = e.optString("label").ifBlank { e.optString("title") },
                                at = e.optStringOrNull("at") ?: e.optStringOrNull("createdAt"),
                                done = e.optBoolean("done", e.optBoolean("completed", false)),
                                note = e.optStringOrNull("note"),
                            ),
                        )
                    }
                }
            }
            return OrderTracking(
                currentStatus = o.optString("currentStatus").ifBlank {
                    o.optString("status")
                },
                trackingCode = o.optStringOrNull("trackingCode") ?: o.optStringOrNull("code"),
                pipeline = pipeline,
                timeline = timeline,
            )
        }

        fun parseAddress(o: JSONObject): BuyerAddress = BuyerAddress(
            id = o.optString("id"),
            fullName = o.optString("fullName"),
            phone = o.optString("phone"),
            governorate = o.optString("governorate"),
            district = o.optString("district"),
            landmark = o.optString("landmark"),
            isDefault = o.optBoolean("isDefault", false),
            latitude = if (o.has("latitude") && !o.isNull("latitude")) o.optDouble("latitude") else null,
            longitude = if (o.has("longitude") && !o.isNull("longitude")) o.optDouble("longitude") else null,
        )

        fun parseBannerList(arr: JSONArray?, titleKey: String = "name"): List<DiscoveryBanner> {
            if (arr == null) return emptyList()
            return buildList {
                for (i in 0 until arr.length()) {
                    val o = arr.optJSONObject(i) ?: continue
                    add(
                        DiscoveryBanner(
                            id = o.optString("id"),
                            title = o.optString(titleKey).ifBlank {
                                o.optString("name").ifBlank { o.optString("title") }
                            },
                            image = o.optStringOrNull("image") ?: o.optStringOrNull("logo"),
                            subtitle = o.optStringOrNull("subtitle") ?: o.optStringOrNull("address")
                                ?: o.optStringOrNull("city"),
                        ),
                    )
                }
            }
        }

        fun parseSupplier(o: JSONObject): Supplier {
            val name = o.optString("name").ifBlank {
                o.optString("nameCkb").ifBlank {
                    o.optString("nameEn").ifBlank { o.optString("nameAr") }
                }
            }
            val bio = o.optStringOrNull("bioCkb")
                ?: o.optStringOrNull("bioEn")
                ?: o.optStringOrNull("bioAr")
            return Supplier(
                id = o.optString("id"),
                name = name,
                nameEn = o.optStringOrNull("nameEn"),
                nameCkb = o.optStringOrNull("nameCkb"),
                nameAr = o.optStringOrNull("nameAr"),
                logo = o.optStringOrNull("logo") ?: o.optStringOrNull("image"),
                cover = o.optStringOrNull("cover"),
                city = o.optStringOrNull("city"),
                website = o.optStringOrNull("website"),
                bio = bio,
                verified = o.optBoolean("verified", false),
                topRated = o.optBoolean("topRated", false),
                ratingAvg = if (o.has("ratingAvg") && !o.isNull("ratingAvg")) o.optDouble("ratingAvg") else null,
                reviewCount = o.optInt("reviewCount", 0),
                following = o.optBoolean("following", false),
                followerCount = o.optInt("followerCount", 0),
            )
        }

        fun compareVersions(a: String, b: String): Int {
            fun parts(v: String): List<Int> =
                v.trim().replace(Regex("[^0-9.+]"), "")
                    .split(Regex("[.+]"))
                    .filter { it.isNotEmpty() }
                    .map { it.toIntOrNull() ?: 0 }
            val pa = parts(a)
            val pb = parts(b)
            val n = maxOf(pa.size, pb.size)
            for (i in 0 until n) {
                val av = pa.getOrElse(i) { 0 }
                val bv = pb.getOrElse(i) { 0 }
                if (av != bv) return av.compareTo(bv)
            }
            return 0
        }

        private fun JSONObject.optStringOrNull(key: String): String? {
            if (!has(key) || isNull(key)) return null
            return optString(key).takeIf { it.isNotBlank() }
        }
    }
}
