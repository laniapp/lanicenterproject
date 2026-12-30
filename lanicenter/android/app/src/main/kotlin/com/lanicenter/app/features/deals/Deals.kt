package com.lanicenter.app

import android.graphics.BitmapFactory
import android.net.Uri
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.text.NumberFormat
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.UUID
import kotlin.math.abs
import kotlin.math.roundToInt

private val DealsOcean = Color(0xFF2563EB)
private val DealsOceanDeep = Color(0xFF1D4ED8)
private val DealsCanvas = Color(0xFFF2F2F7)
private val DealsInk = Color(0xFF1C1C1E)
private val DealsMuted = Color(0xFF6B7280)
private const val DealsApiBase = "http://127.0.0.1:3010"
private const val DealsMaxQty = 9999

private enum class DealsPhase { Loading, Ready, Empty, Failed }

private enum class RailPhase { Loading, Ready, Failed, Hidden }

private class DealsAuthException : Exception()

private class DealsStockException : Exception()

private class DealsHttpException(val key: String) : Exception()

private data class DealVariant(
    val id: String,
    val label: String,
    val availableStock: Int,
    val isAvailable: Boolean,
) {
    fun sellable(tracksInventory: Boolean): Boolean {
        if (!isAvailable) return false
        if (!tracksInventory) return true
        return availableStock > 0
    }
}

private data class DealItem(
    val id: String,
    val nameEn: String,
    val nameCkb: String,
    val nameAr: String,
    val image: String?,
    val price: Double,
    val compareAt: Double?,
    val discountPercent: Int,
    val sellerId: String,
    val sponsored: Boolean,
    val isAvailable: Boolean,
    val inStock: Boolean,
    val tracksInventory: Boolean,
    val variants: List<DealVariant>,
) {
    fun title(lang: String): String = when (lang) {
        "ar" -> nameAr.ifBlank { nameCkb.ifBlank { nameEn } }
        "en", "kmr" -> nameEn.ifBlank { nameCkb.ifBlank { nameAr } }
        else -> nameCkb.ifBlank { nameAr.ifBlank { nameEn } }
    }.trim()

    fun canSell(): Boolean {
        if (!isAvailable || !inStock) return false
        if (variants.isEmpty()) return true
        return variants.any { it.sellable(tracksInventory) }
    }
}

private data class DealPicker(
    val product: DealItem,
    val variantId: String,
    val quantity: Int,
)

private data class DealsCopy(
    val title: String,
    val subtitle: String,
    val empty: String,
    val endsIn: String,
    val days: String,
    val hours: String,
    val minutes: String,
    val seconds: String,
    val viewAll: String,
    val shopNow: String,
    val flash: String,
    val seeMore: String,
    val search: String,
    val cart: String,
    val retry: String,
    val added: String,
    val generic: String,
    val notFound: String,
    val add: String,
    val outOfStock: String,
    val badgeNew: String,
    val back: String,
    val confirm: String,
    val quantity: String,
    val signIn: String,
) {
    fun message(error: Throwable): String = when (error) {
        is DealsAuthException -> signIn
        is DealsStockException -> outOfStock
        is DealsHttpException -> if (error.key == "err_product_not_found") notFound else generic
        else -> generic
    }
}

private fun dealsLanguage(context: android.content.Context): String {
    val stored = context
        .getSharedPreferences("FlutterSharedPreferences", android.content.Context.MODE_PRIVATE)
        .getString("flutter.sysLang", null)
        ?.trim()
        ?.lowercase(Locale.US)
        .orEmpty()
    val raw = stored.ifBlank { Locale.getDefault().toLanguageTag().lowercase(Locale.US) }
    return when {
        raw == "en" || raw.startsWith("en") -> "en"
        raw == "ar" || raw.startsWith("ar") -> "ar"
        raw == "kmr" || raw.startsWith("kmr") -> "kmr"
        raw == "bad" || raw.contains("badini") -> "bad"
        raw == "hac" || raw.startsWith("hac") -> "hac"
        raw == "ckb" || raw.startsWith("ckb") || raw.startsWith("ku") -> "ckb"
        stored.isBlank() -> "ckb"
        else -> "ckb"
    }
}

private fun dealsCopy(lang: String): DealsCopy = when (lang) {
    "en", "kmr" -> DealsCopy(
        title = "Deals",
        subtitle = "Unbeatable offers, limited time only!",
        empty = "No deals right now",
        endsIn = "Deal ends in",
        days = "Days",
        hours = "Hours",
        minutes = "Minutes",
        seconds = "Seconds",
        viewAll = "View all deals",
        shopNow = "Shop now",
        flash = "Discounts & limited offers",
        seeMore = "See more",
        search = "Search",
        cart = "Cart",
        retry = "Retry",
        added = "Added to cart",
        generic = "Something went wrong. Try again.",
        notFound = "Product not found.",
        add = "Add to Cart",
        outOfStock = "Out of stock",
        badgeNew = "New",
        back = "Back",
        confirm = "Confirm",
        quantity = "Quantity",
        signIn = "Sign in",
    )
    "ar" -> DealsCopy(
        title = "العروض",
        subtitle = "عروض لا تُقاوم، لفترة محدودة!",
        empty = "لا توجد عروض متوفرة حالياً",
        endsIn = "ينتهي العرض خلال",
        days = "أيام",
        hours = "ساعات",
        minutes = "دقائق",
        seconds = "ثوانٍ",
        viewAll = "عرض كل العروض",
        shopNow = "تسوق الآن",
        flash = "خصومات وعروض محدودة",
        seeMore = "عرض المزيد",
        search = "بحث",
        cart = "السلة",
        retry = "إعادة المحاولة",
        added = "تمت الإضافة إلى السلة",
        generic = "حدث خطأ غير متوقع. يرجى المحاولة مجدداً.",
        notFound = "المنتج غير موجود.",
        add = "أضف إلى السلة",
        outOfStock = "غير متوفر",
        badgeNew = "جديد",
        back = "رجوع",
        confirm = "تأكيد",
        quantity = "الكمية",
        signIn = "تسجيل الدخول",
    )
    "bad" -> DealsCopy(
        title = "داشکاندن",
        subtitle = "ئۆفەرە بەنرخێن، بو ماوەیەکی سنووردار!",
        empty = "ژ نوکەدا ھیچ داشکاندندنێک بەردەست نینە",
        endsIn = "ئۆفەرێ کۆتایی دێت ژ",
        days = "ڕۆژ",
        hours = "کاتژمێر",
        minutes = "خولەک",
        seconds = "چرکە",
        viewAll = "ھەمی داشکاندندن",
        shopNow = "نوکە کڕین بکە",
        flash = "داشکاندن و ئۆفەرێن کاتی",
        seeMore = "بینینی زیاتر",
        search = "گەڕیان",
        cart = "سەبەت",
        retry = "ژنوو ھەول بدەڤە",
        added = "زێدەکر بو سەبەت",
        generic = "ھەڵەیەک ڕوویدا. ژنوو ھەول بدەڤە.",
        notFound = "بەرھەم نەدۆزرایەوە.",
        add = "زێدەکرن بو سەبەت",
        outOfStock = "بەردەست نینە",
        badgeNew = "نوێ",
        back = "زڤڕین",
        confirm = "پشتڕاستکرن",
        quantity = "بڕ",
        signIn = "چوونە ژوورێ",
    )
    "hac" -> DealsCopy(
        title = "داشکاندنەکان",
        subtitle = "ئۆفەرە بەنرخەکان، بۆ ماوەیەکی سنووردار!",
        empty = "لە ئێستادا ھیچ داشکاندنێک بەردەست نییە",
        endsIn = "ئۆفەرەکە کۆتایی دێت لە",
        days = "ڕۆژ",
        hours = "کاتژمێر",
        minutes = "خولەک",
        seconds = "چرکە",
        viewAll = "ھەموو داشکاندنەکان",
        shopNow = "ئێستا کڕین بکە",
        flash = "داشکان و ئۆفەرە کاتییەکان",
        seeMore = "بینینی زیاتر",
        search = "گەڕان",
        cart = "سەبەتە",
        retry = "دووبارە ھەوڵبدەرەوە",
        added = "زیادکرا بۆ سەبەتە",
        generic = "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.",
        notFound = "بەرھەم نەدۆزرایەوە.",
        add = "زیادکردن بۆ سەبەتە",
        outOfStock = "بەردەست نییە",
        badgeNew = "نوێ",
        back = "گەڕانەوە",
        confirm = "پشتڕاستکردنەوە",
        quantity = "بڕ",
        signIn = "چوونەژوورەوە",
    )
    else -> DealsCopy(
        title = "داشکاندنەکان",
        subtitle = "ئۆفەرە بەنرخەکان، بۆ ماوەیەکی سنووردار!",
        empty = "لە ئێستادا ھیچ داشکاندنێک بەردەست نییە",
        endsIn = "ئۆفەرەکە کۆتایی دێت لە",
        days = "ڕۆژ",
        hours = "کاتژمێر",
        minutes = "خولەک",
        seconds = "چرکە",
        viewAll = "ھەموو داشکاندنەکان",
        shopNow = "ئێستا کڕین بکە",
        flash = "داشکان و ئۆفەرە کاتییەکان",
        seeMore = "بینینی زیاتر",
        search = "گەڕان",
        cart = "سەبەتەی کڕین",
        retry = "دووبارە ھەوڵبدەرەوە",
        added = "خرایە سەبەتەی کڕین",
        generic = "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.",
        notFound = "بەرھەم نەدۆزرایەوە.",
        add = "بیخە سەبەتەی کڕین",
        outOfStock = "لەبەردەستدا نەماوە",
        badgeNew = "نوێ",
        back = "گەڕانەوە",
        confirm = "پشتڕاستکردنەوە",
        quantity = "بڕ",
        signIn = "چوونەژوورەوە",
    )
}

private fun iqdLabel(lang: String): String = when (lang) {
    "en", "kmr" -> "IQD"
    "ar" -> "دينار"
    else -> "دینار"
}

private fun formatIqd(value: Double, tight: Boolean, lang: String): String {
    val rounded = value.roundToInt()
    val magnitude = abs(rounded)
    val label = iqdLabel(lang)
    if (tight && magnitude >= 100_000) return compactIqd(magnitude, lang, label)
    val digits = NumberFormat.getIntegerInstance(Locale.US).format(rounded)
    return "$digits $label"
}

private fun compactIqd(magnitude: Int, lang: String, label: String): String {
    if (magnitude >= 1_000_000) {
        return scaledIqd(trimDecimals(magnitude / 1_000_000.0, 2), million = true, lang = lang, label = label)
    }
    return scaledIqd(trimDecimals(magnitude / 1_000.0, 1), million = false, lang = lang, label = label)
}

private fun scaledIqd(text: String, million: Boolean, lang: String, label: String): String {
    val (word, dinar) = when (lang) {
        "ar" -> (if (million) "مليون" else "الف") to "دينار"
        "kmr" -> (if (million) "milyon" else "hezar") to "dînar"
        "en" -> return "$text${if (million) "M" else "K"} $label"
        else -> (if (million) "ملیۆن" else "ھەزار") to "دینار"
    }
    return "\u2066$text\u2069 $word $dinar"
}

private fun trimDecimals(value: Double, places: Int): String {
    val fixed = String.format(Locale.US, "%.${places}f", value)
    return fixed.replace(Regex("0+$"), "").replace(Regex("\\.$"), "")
}

private data class DealClock(val days: Int, val hours: Int, val minutes: Int, val seconds: Int)

private fun dealClock(nowMs: Long): DealClock {
    val calendar = Calendar.getInstance()
    calendar.timeInMillis = nowMs
    calendar.set(Calendar.HOUR_OF_DAY, 0)
    calendar.set(Calendar.MINUTE, 0)
    calendar.set(Calendar.SECOND, 0)
    calendar.set(Calendar.MILLISECOND, 0)
    calendar.add(Calendar.DATE, 1)
    var end = calendar.timeInMillis
    if (nowMs >= end) {
        calendar.timeInMillis = nowMs
        calendar.set(Calendar.HOUR_OF_DAY, 0)
        calendar.set(Calendar.MINUTE, 0)
        calendar.set(Calendar.SECOND, 0)
        calendar.set(Calendar.MILLISECOND, 0)
        calendar.add(Calendar.DATE, 1)
        end = calendar.timeInMillis
    }
    val seconds = ((end - nowMs) / 1000L).toInt().coerceAtLeast(0)
    return DealClock(
        days = (seconds / 86_400).coerceIn(0, 99),
        hours = (seconds / 3_600) % 24,
        minutes = (seconds / 60) % 60,
        seconds = seconds % 60,
    )
}

private fun twoDigits(value: Int): String = value.coerceIn(0, 99).toString().padStart(2, '0')

private object DealsApi {
    fun loadDeals(lang: String): List<DealItem> {
        val json = call("GET", "/api/storefront/deals", null, auth = true, timeoutMs = 20_000)
        val rows = json.optJSONArray("products") ?: JSONArray()
        val deals = mutableListOf<DealItem>()
        for (index in 0 until rows.length()) {
            val row = rows.optJSONObject(index) ?: continue
            val deal = parseDeal(row, lang) ?: continue
            deals.add(deal)
        }
        return deals
    }

    fun loadProduct(id: String, lang: String): DealItem {
        val encoded = Uri.encode(id.trim())
        val json = call("GET", "/api/storefront/products/$encoded", null, auth = true, timeoutMs = 20_000)
        val row = json.optJSONObject("product") ?: json
        return parseDeal(row, lang) ?: throw DealsHttpException("err_product_not_found")
    }

    fun cartCount(): Int {
        if (BuyerSession.token.isNullOrBlank()) return 0
        return try {
            itemCount(call("GET", "/api/storefront/cart", null, auth = true, timeoutMs = 20_000))
        } catch (_: DealsAuthException) {
            0
        }
    }

    fun addToCart(
        context: android.content.Context,
        product: DealItem,
        variantId: String?,
        quantity: Int,
        lang: String,
    ): Int {
        if (BuyerSession.token.isNullOrBlank()) throw DealsAuthException()
        val cart = call("GET", "/api/storefront/cart", null, auth = true, timeoutMs = 20_000)
        val existing = lineQuantity(cart, product.id, variantId)
        val variant = product.variants.firstOrNull { it.id == variantId }
        val cap = when {
            !product.tracksInventory -> DealsMaxQty
            variant != null -> variant.availableStock
            else -> DealsMaxQty
        }
        if (cap <= existing || cap <= 0) throw DealsStockException()
        val next = (existing + quantity).coerceIn(1, minOf(DealsMaxQty, cap))
        val body = JSONObject().put("productId", product.id).put("quantity", next)
        if (!variantId.isNullOrBlank()) body.put("variantId", variantId)
        val saved = call("PUT", "/api/storefront/cart", body, auth = true, timeoutMs = 20_000)
        runCatching { recordAdd(context, product, lang) }
        val count = itemCount(saved)
        return if (count >= 0) count else existing + (next - existing)
    }

    fun click(productId: String) {
        val id = productId.trim()
        if (id.isEmpty()) return
        runCatching {
            call(
                "POST",
                "/api/storefront/insights",
                JSONObject().put("productId", id).put("type", "click"),
                auth = true,
                timeoutMs = 4_000,
            )
        }
    }

    private fun recordAdd(context: android.content.Context, product: DealItem, lang: String) {
        val props = JSONObject()
            .put("session_id", sessionId(context))
            .put("product_id", product.id)
            .put("locale", lang)
            .put("platform", "android")
        if (product.sellerId.isNotBlank()) props.put("seller_id", product.sellerId)
        val version = appVersion(context)
        if (version.isNotBlank()) props.put("app_version", version)
        val event = JSONObject()
            .put("name", "add_to_cart")
            .put("props", props)
            .put("ts", utcStamp())
        runCatching {
            call(
                "POST",
                "/api/storefront/events",
                JSONObject().put("events", JSONArray().put(event)),
                auth = true,
                timeoutMs = 4_000,
            )
        }
        val telemetry = JSONObject()
            .put("kind", "event")
            .put("name", "add_to_cart")
            .put("meta", props)
            .put("platform", "android")
        if (version.isNotBlank()) telemetry.put("appVersion", version)
        runCatching { call("POST", "/api/storefront/telemetry", telemetry, auth = true, timeoutMs = 4_000) }
    }

    private fun sessionId(context: android.content.Context): String {
        val prefs = context.getSharedPreferences("lani_buyer", android.content.Context.MODE_PRIVATE)
        val existing = prefs.getString("funnel_session_id", null)?.trim().orEmpty()
        if (existing.isNotEmpty()) return existing
        val created = UUID.randomUUID().toString().replace("-", "")
        prefs.edit().putString("funnel_session_id", created).apply()
        return created
    }

    private fun appVersion(context: android.content.Context): String = runCatching {
        @Suppress("DEPRECATION")
        context.packageManager.getPackageInfo(context.packageName, 0).versionName.orEmpty()
    }.getOrDefault("")

    private fun utcStamp(): String {
        val format = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US)
        format.timeZone = TimeZone.getTimeZone("UTC")
        return format.format(Date())
    }

    private fun call(method: String, path: String, body: JSONObject?, auth: Boolean, timeoutMs: Int): JSONObject {
        val conn = (URL(DealsApiBase + path).openConnection() as HttpURLConnection)
        return try {
            conn.requestMethod = method
            conn.connectTimeout = timeoutMs
            conn.readTimeout = timeoutMs
            conn.instanceFollowRedirects = true
            conn.setRequestProperty("Accept", "application/json")
            if (auth) {
                val token = BuyerSession.token
                if (!token.isNullOrBlank()) conn.setRequestProperty("Authorization", "Bearer $token")
            }
            if (body != null) {
                conn.doOutput = true
                conn.setRequestProperty("Content-Type", "application/json")
                conn.outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }
            }
            val code = conn.responseCode
            val stream = if (code in 200..299) conn.inputStream else conn.errorStream
            val text = stream?.bufferedReader(Charsets.UTF_8)?.use { it.readText() }.orEmpty()
            if (code == 401 || code == 403) throw DealsAuthException()
            val json = if (text.isBlank()) JSONObject() else try {
                JSONObject(text)
            } catch (_: Exception) {
                throw DealsHttpException("err_generic")
            }
            if (code !in 200..299) throw DealsHttpException(json.optString("errorKey").ifBlank { "err_generic" })
            json
        } finally {
            conn.disconnect()
        }
    }

    private fun parseDeal(row: JSONObject, lang: String): DealItem? {
        val id = clean(row.optString("id"))
        if (id.isEmpty()) return null
        val price = amount(row, "price") ?: 0.0
        val compareRaw = amount(row, "compareAtPrice") ?: amount(row, "listPrice")
        val compare = if (compareRaw != null && compareRaw > price) compareRaw else null
        val discount = if (row.has("discountPercent") && !row.isNull("discountPercent")) {
            row.optDouble("discountPercent").roundToInt()
        } else if (compare != null && price > 0) {
            (((compare - price) / compare) * 100.0).roundToInt()
        } else {
            0
        }
        val mode = clean(row.optString("fulfillmentMode")).uppercase(Locale.US)
        val tracks = mode != "DROPSHIP" && row.optBoolean("trackInventory", true)
        val available = !row.has("isAvailable") || row.isNull("isAvailable") || row.optBoolean("isAvailable", true)
        val stockTotal = row.optInt("stockTotal", row.optInt("stock", 0)).coerceAtLeast(0)
        val inStock = when {
            !available -> false
            !tracks -> row.optBoolean("inStock", true)
            row.has("inStock") && !row.isNull("inStock") -> row.optBoolean("inStock")
            else -> stockTotal > 0
        }
        val variants = mutableListOf<DealVariant>()
        val rawVariants = row.optJSONArray("variants")
        if (rawVariants != null) {
            for (index in 0 until rawVariants.length()) {
                val variant = rawVariants.optJSONObject(index)?.let { parseVariant(it, lang) } ?: continue
                variants.add(variant)
            }
        }
        var image = media(firstText(row, "image", "thumbnail", "thumb", "coverImage", "primaryImage", "mainImage"))
        if (image == null && rawVariants != null) {
            for (index in 0 until rawVariants.length()) {
                val variant = rawVariants.optJSONObject(index) ?: continue
                image = media(clean(variant.optString("imageUrl")))
                if (image != null) break
            }
        }
        return DealItem(
            id = id,
            nameEn = clean(row.optString("nameEn")),
            nameCkb = clean(row.optString("nameCkb")),
            nameAr = clean(row.optString("nameAr")),
            image = image,
            price = price,
            compareAt = compare,
            discountPercent = discount.coerceAtLeast(0),
            sellerId = clean(row.optString("sellerId")),
            sponsored = row.optBoolean("sponsored", false),
            isAvailable = available,
            inStock = inStock,
            tracksInventory = tracks,
            variants = variants,
        )
    }

    private fun parseVariant(row: JSONObject, lang: String): DealVariant? {
        val id = clean(row.optString("id"))
        if (id.isEmpty()) return null
        val attrs = row.optJSONObject("attributes")
        val parts = listOf(
            attr(row, attrs, "Model", "model"),
            attr(row, attrs, "color", "Color"),
            attr(row, attrs, "size", "Size"),
            clean(row.optString("customText")),
        ).filter { it.isNotEmpty() }
        val title = when (lang) {
            "ar" -> firstText(row, "titleAr", "titleEn", "titleCkb")
            "en", "kmr" -> firstText(row, "titleEn", "titleCkb", "titleAr")
            else -> firstText(row, "titleCkb", "titleEn", "titleAr")
        }
        val label = when {
            parts.isNotEmpty() -> parts.joinToString(" · ")
            title.isNotEmpty() -> title
            else -> clean(row.optString("sku")).ifBlank { id }
        }
        val stock = row.optInt("stock", 0).coerceAtLeast(0)
        val reserved = row.optInt("stockReserved", 0).coerceAtLeast(0)
        val availableStock = (stock - reserved).coerceIn(0, stock)
        val isAvailable = !row.has("isAvailable") || row.isNull("isAvailable") || row.optBoolean("isAvailable", true)
        return DealVariant(id, label, availableStock, isAvailable)
    }

    private fun attr(row: JSONObject, attrs: JSONObject?, vararg keys: String): String {
        for (key in keys) {
            val top = clean(row.optString(key))
            if (top.isNotEmpty()) return top
            val nested = clean(attrs?.optString(key).orEmpty())
            if (nested.isNotEmpty()) return nested
        }
        return ""
    }

    private fun lineQuantity(json: JSONObject, productId: String, variantId: String?): Int {
        val items = json.optJSONArray("items") ?: return 0
        val want = variantId?.trim().orEmpty()
        var total = 0
        for (index in 0 until items.length()) {
            val row = items.optJSONObject(index) ?: continue
            val product = row.optJSONObject("product")
            val pid = clean(row.optString("productId")).ifBlank { clean(product?.optString("id").orEmpty()) }
            if (pid != productId) continue
            val vid = clean(row.optString("variantId"))
            if (want.isEmpty() && vid.isNotEmpty()) continue
            if (want.isNotEmpty() && vid != want) continue
            total += row.optInt("quantity", row.optInt("qty", 0)).coerceAtLeast(0)
        }
        return total
    }

    private fun itemCount(json: JSONObject): Int {
        val items = json.optJSONArray("items") ?: return -1
        var total = 0
        for (index in 0 until items.length()) {
            val row = items.optJSONObject(index) ?: continue
            total += row.optInt("quantity", row.optInt("qty", 0)).coerceAtLeast(0)
        }
        return total
    }

    private fun amount(row: JSONObject, key: String): Double? {
        if (!row.has(key) || row.isNull(key)) return null
        val value = row.optDouble(key, Double.NaN)
        return if (value.isNaN()) null else value
    }

    private fun firstText(row: JSONObject, vararg keys: String): String {
        for (key in keys) {
            val value = clean(row.optString(key))
            if (value.isNotEmpty()) return value
        }
        return ""
    }

    private fun clean(value: String?): String {
        val text = value?.trim().orEmpty()
        return if (text.isEmpty() || text == "null") "" else text
    }

    private fun media(raw: String): String? {
        if (raw.isBlank()) return null
        if (raw.startsWith("http://") || raw.startsWith("https://")) return raw
        val path = if (raw.startsWith("/")) raw else "/$raw"
        return DealsApiBase + path
    }
}

@Composable
fun DealsPage(
    onProduct: (String) -> Unit,
    onBack: () -> Unit,
    onSearch: () -> Unit = onBack,
    onCart: () -> Unit = onBack,
    onShop: () -> Unit = onBack,
) {
    val context = LocalContext.current
    val lang = remember { dealsLanguage(context) }
    val copy = remember(lang) { dealsCopy(lang) }
    val scope = rememberCoroutineScope()
    var phase by remember { mutableStateOf(DealsPhase.Loading) }
    var deals by remember { mutableStateOf<List<DealItem>>(emptyList()) }
    var failure by remember { mutableStateOf(copy.generic) }
    var notice by remember { mutableStateOf<String?>(null) }
    var cartCount by remember { mutableStateOf(0) }
    var picker by remember { mutableStateOf<DealPicker?>(null) }
    var busy by remember { mutableStateOf(setOf<String>()) }
    val guard = remember { mutableSetOf<String>() }

    fun begin(id: String): Boolean {
        if (!guard.add(id)) return false
        busy = guard.toSet()
        return true
    }

    fun end(id: String) {
        guard.remove(id)
        busy = guard.toSet()
    }

    suspend fun reload(initial: Boolean) {
        if (initial) phase = DealsPhase.Loading
        val loaded = withContext(Dispatchers.IO) { runCatching { DealsApi.loadDeals(lang) } }
        loaded.onSuccess { rows ->
            deals = rows
            phase = if (rows.isEmpty()) DealsPhase.Empty else DealsPhase.Ready
            cartCount = withContext(Dispatchers.IO) { runCatching { DealsApi.cartCount() }.getOrDefault(cartCount) }
        }.onFailure { error ->
            failure = copy.message(error)
            if (deals.isEmpty()) phase = DealsPhase.Failed else notice = failure
        }
    }

    suspend fun commit(product: DealItem, variantId: String?, quantity: Int) {
        val count = withContext(Dispatchers.IO) {
            DealsApi.addToCart(context, product, variantId, quantity, lang)
        }
        cartCount = count
        notice = copy.added
    }

    fun open(id: String) {
        val trimmed = id.trim()
        if (trimmed.isEmpty()) return
        scope.launch(Dispatchers.IO) { DealsApi.click(trimmed) }
        onProduct(trimmed)
    }

    fun add(deal: DealItem) {
        if (!deal.canSell()) {
            notice = copy.outOfStock
            return
        }
        if (!begin(deal.id)) return
        scope.launch {
            try {
                val full = withContext(Dispatchers.IO) { DealsApi.loadProduct(deal.id, lang) }
                if (!full.canSell()) {
                    notice = copy.outOfStock
                    return@launch
                }
                if (full.variants.size > 1) {
                    val selected = full.variants.firstOrNull { it.sellable(full.tracksInventory) } ?: full.variants.first()
                    picker = DealPicker(full, selected.id, 1)
                    return@launch
                }
                val only = full.variants.firstOrNull()
                if (only != null && !only.sellable(full.tracksInventory)) {
                    notice = copy.outOfStock
                    return@launch
                }
                commit(full, only?.id, 1)
            } catch (error: Exception) {
                if (error is kotlinx.coroutines.CancellationException) throw error
                notice = copy.message(error)
            } finally {
                end(deal.id)
            }
        }
    }

    LaunchedEffect(Unit) {
        BuyerSession.load(context)
        reload(initial = true)
    }
    LaunchedEffect(notice) {
        if (notice != null) {
            delay(2200)
            notice = null
        }
    }

    Box(Modifier.fillMaxSize().background(DealsCanvas)) {
        when (phase) {
            DealsPhase.Loading -> Column(Modifier.fillMaxSize().padding(16.dp)) {
                DealsHeader(copy, cartCount, onBack, onSearch, onCart) { scope.launch { reload(false) } }
                DealsSkeleton()
            }
            DealsPhase.Failed -> Column(Modifier.fillMaxSize().padding(16.dp)) {
                DealsHeader(copy, cartCount, onBack, onSearch, onCart) { scope.launch { reload(true) } }
                Column(
                    Modifier.weight(1f).fillMaxWidth().padding(8.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center,
                ) {
                    DealText(failure, 16, DealsInk, FontWeight.Medium, Modifier.fillMaxWidth(), TextAlign.Center, 4)
                    Spacer(Modifier.height(16.dp))
                    DealFillButton(copy.retry, true) { scope.launch { reload(true) } }
                }
            }
            DealsPhase.Empty -> Column(Modifier.fillMaxSize().padding(16.dp)) {
                DealsHeader(copy, cartCount, onBack, onSearch, onCart) { scope.launch { reload(false) } }
                Column(
                    Modifier.weight(1f).fillMaxWidth().padding(8.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center,
                ) {
                    DealText(copy.empty, 16, DealsInk, FontWeight.Medium, Modifier.fillMaxWidth(), TextAlign.Center, 4)
                    Spacer(Modifier.height(16.dp))
                    DealFillButton(copy.shopNow, true, onShop)
                }
            }
            DealsPhase.Ready -> LazyVerticalGrid(
                columns = GridCells.Adaptive(168.dp),
                modifier = Modifier.fillMaxSize(),
                contentPadding = PaddingValues(16.dp),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                item(span = { GridItemSpan(maxLineSpan) }) {
                    Column {
                        DealsHeader(copy, cartCount, onBack, onSearch, onCart) { scope.launch { reload(false) } }
                        Spacer(Modifier.height(8.dp))
                        CountdownBanner(copy)
                        Spacer(Modifier.height(8.dp))
                    }
                }
                itemsIndexed(deals, key = { index, deal -> "${deal.id}#$index" }) { _, deal ->
                    DealCard(deal, lang, busy.contains(deal.id), copy, { open(deal.id) }) { add(deal) }
                }
                item(span = { GridItemSpan(maxLineSpan) }) {
                    ViewAllRow(copy, onShop)
                }
            }
        }
        val current = picker
        if (current != null) {
            VariantSheet(
                picker = current,
                copy = copy,
                lang = lang,
                busy = busy.contains(current.product.id),
                onChange = { picker = it },
                onClose = { picker = null },
                onConfirm = {
                    val chosen = picker
                    if (chosen != null && begin(chosen.product.id)) {
                        scope.launch {
                            try {
                                commit(chosen.product, chosen.variantId, chosen.quantity)
                                picker = null
                            } catch (error: Exception) {
                                if (error is kotlinx.coroutines.CancellationException) throw error
                                notice = copy.message(error)
                            } finally {
                                end(chosen.product.id)
                            }
                        }
                    }
                },
            )
        }
        val banner = notice
        if (banner != null) {
            DealText(
                banner,
                14,
                DealsInk,
                FontWeight.SemiBold,
                Modifier
                    .align(Alignment.BottomCenter)
                    .padding(16.dp)
                    .shadow(1.dp, RoundedCornerShape(16.dp))
                    .clip(RoundedCornerShape(16.dp))
                    .background(Color.White)
                    .padding(horizontal = 16.dp, vertical = 12.dp),
                TextAlign.Center,
                2,
            )
        }
    }
}

@Composable
fun DealsRail(onOpenDeals: () -> Unit, onProduct: (String) -> Unit) {
    val context = LocalContext.current
    val lang = remember { dealsLanguage(context) }
    val copy = remember(lang) { dealsCopy(lang) }
    var phase by remember { mutableStateOf(RailPhase.Loading) }
    var deals by remember { mutableStateOf<List<DealItem>>(emptyList()) }
    var failure by remember { mutableStateOf(copy.generic) }
    val scope = rememberCoroutineScope()

    suspend fun reload() {
        val loaded = withContext(Dispatchers.IO) { runCatching { DealsApi.loadDeals(lang) } }
        loaded.onSuccess { rows ->
            val shown = rows.take(16)
            deals = shown
            phase = if (shown.isEmpty()) RailPhase.Hidden else RailPhase.Ready
        }.onFailure { error ->
            if (error is java.io.IOException) {
                phase = RailPhase.Hidden
            } else {
                failure = copy.message(error)
                phase = RailPhase.Failed
            }
        }
    }

    LaunchedEffect(Unit) { reload() }
    when (phase) {
        RailPhase.Hidden -> Unit
        RailPhase.Loading -> Row(
            Modifier.fillMaxWidth().height(188.dp).horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Box(Modifier.width(140.dp).height(164.dp).clip(RoundedCornerShape(16.dp)).background(Color.White))
            Box(Modifier.width(140.dp).height(164.dp).clip(RoundedCornerShape(16.dp)).background(Color.White))
            Box(Modifier.width(140.dp).height(164.dp).clip(RoundedCornerShape(16.dp)).background(Color.White))
        }
        RailPhase.Failed -> DealText(
            failure,
            12,
            DealsMuted,
            FontWeight.Bold,
            Modifier
                .padding(horizontal = 16.dp, vertical = 8.dp)
                .shadow(1.dp, RoundedCornerShape(14.dp))
                .clip(RoundedCornerShape(14.dp))
                .background(Color.White)
                .clickable { scope.launch { phase = RailPhase.Loading; reload() } }
                .padding(horizontal = 12.dp, vertical = 10.dp),
            maxLines = 2,
        )
        RailPhase.Ready -> Column(Modifier.fillMaxWidth()) {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                DealText(copy.flash, 16, DealsInk, FontWeight.Bold, Modifier.weight(1f), maxLines = 1)
                DealText(copy.seeMore, 13, DealsOcean, FontWeight.ExtraBold, Modifier.clickable(onClick = onOpenDeals), maxLines = 1)
            }
            Row(
                Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                for (deal in deals) {
                    RailCard(deal, lang) {
                        val id = deal.id.trim()
                        if (id.isNotEmpty()) {
                            scope.launch(Dispatchers.IO) { DealsApi.click(id) }
                            onProduct(id)
                        }
                    }
                }
            }
            Spacer(Modifier.height(8.dp))
        }
    }
}

@Composable
private fun DealsHeader(
    copy: DealsCopy,
    cartCount: Int,
    onBack: () -> Unit,
    onSearch: () -> Unit,
    onCart: () -> Unit,
    onRetry: () -> Unit,
) {
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    val backGlyph = if (rtl) "›" else "‹"
    Column(Modifier.fillMaxWidth().padding(bottom = 8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            DealText(backGlyph, 22, DealsOcean, FontWeight.Bold, Modifier.clickable(onClick = onBack).padding(end = 8.dp))
            Column(Modifier.weight(1f)) {
                DealText(copy.title, 22, DealsInk, FontWeight.Bold, maxLines = 1)
                DealText(copy.subtitle, 13, DealsMuted, FontWeight.Medium, maxLines = 2)
            }
        }
        Spacer(Modifier.height(8.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
            DealText(copy.retry, 14, DealsOcean, FontWeight.SemiBold, Modifier.clickable(onClick = onRetry))
            DealText(copy.search, 14, DealsOcean, FontWeight.SemiBold, Modifier.clickable(onClick = onSearch))
            Row(Modifier.clickable(onClick = onCart), verticalAlignment = Alignment.CenterVertically) {
                DealText(copy.cart, 14, DealsOcean, FontWeight.SemiBold)
                if (cartCount > 0) {
                    Spacer(Modifier.width(6.dp))
                    DealText(cartCount.toString(), 14, DealsOcean, FontWeight.Bold, tabular = true)
                }
            }
        }
    }
}

@Composable
private fun CountdownBanner(copy: DealsCopy) {
    var now by remember { mutableStateOf(System.currentTimeMillis()) }
    LaunchedEffect(Unit) {
        while (true) {
            delay(1000)
            now = System.currentTimeMillis()
        }
    }
    val clock = dealClock(now)
    Box(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(20.dp))
            .background(DealsOcean)
            .padding(18.dp),
    ) {
        DealText("%", 72, Color.White.copy(alpha = 0.12f), FontWeight.Black, Modifier.align(Alignment.CenterEnd))
        Column(Modifier.fillMaxWidth()) {
            DealText(copy.endsIn, 14, Color.White, FontWeight.SemiBold)
            Spacer(Modifier.height(12.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                ClockCell(twoDigits(clock.days), copy.days, Modifier.weight(1f))
                ClockCell(twoDigits(clock.hours), copy.hours, Modifier.weight(1f))
                ClockCell(twoDigits(clock.minutes), copy.minutes, Modifier.weight(1f))
                ClockCell(twoDigits(clock.seconds), copy.seconds, Modifier.weight(1f))
            }
        }
    }
}

@Composable
private fun ClockCell(value: String, label: String, modifier: Modifier) {
    Column(
        modifier
            .clip(RoundedCornerShape(12.dp))
            .background(DealsOceanDeep)
            .padding(vertical = 10.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        DealText(value, 20, Color.White, FontWeight.ExtraBold, tabular = true, align = TextAlign.Center)
        DealText(label, 10, Color.White.copy(alpha = 0.85f), FontWeight.Medium, align = TextAlign.Center, maxLines = 1)
    }
}

@Composable
private fun DealCard(
    deal: DealItem,
    lang: String,
    busy: Boolean,
    copy: DealsCopy,
    onOpen: () -> Unit,
    onAdd: () -> Unit,
) {
    val enabled = deal.canSell() && !busy
    Column(
        Modifier
            .fillMaxWidth()
            .shadow(1.dp, RoundedCornerShape(16.dp))
            .clip(RoundedCornerShape(16.dp))
            .background(Color.White)
            .padding(10.dp),
    ) {
        Box(
            Modifier
                .fillMaxWidth()
                .height(120.dp)
                .clip(RoundedCornerShape(12.dp))
                .background(DealsOcean.copy(alpha = 0.12f))
                .clickable(onClick = onOpen),
        ) {
            DealPhoto(deal.image, deal.title(lang), Modifier.fillMaxSize())
            if (deal.discountPercent > 0) {
                Badge("\u200E-${deal.discountPercent}%", Modifier.align(Alignment.TopStart).padding(8.dp))
            } else if (deal.sponsored) {
                Badge(copy.badgeNew, Modifier.align(Alignment.TopStart).padding(8.dp))
            }
            if (!deal.canSell()) {
                Badge(copy.outOfStock, Modifier.align(Alignment.BottomStart).padding(8.dp), DealsInk.copy(alpha = 0.72f))
            }
        }
        Spacer(Modifier.height(8.dp))
        DealText(
            deal.title(lang).ifBlank { deal.id },
            13,
            DealsInk,
            FontWeight.SemiBold,
            Modifier.fillMaxWidth().height(36.dp).clickable(onClick = onOpen),
            maxLines = 2,
        )
        val compare = deal.compareAt
        if (compare != null && deal.discountPercent > 0) {
            DealText(formatIqd(compare, tight = true, lang = lang), 11, DealsMuted, FontWeight.SemiBold, tabular = true, strike = true, maxLines = 1)
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            DealText(
                formatIqd(deal.price, tight = true, lang = lang),
                14,
                DealsOcean,
                FontWeight.ExtraBold,
                Modifier.weight(1f),
                tabular = true,
                maxLines = 1,
            )
            PlusButton(enabled, onAdd)
        }
    }
}

@Composable
private fun RailCard(deal: DealItem, lang: String, onOpen: () -> Unit) {
    Column(
        Modifier
            .width(140.dp)
            .height(188.dp)
            .shadow(1.dp, RoundedCornerShape(16.dp))
            .clip(RoundedCornerShape(16.dp))
            .background(Color.White)
            .clickable(onClick = onOpen)
            .padding(12.dp),
    ) {
        DealPhoto(
            deal.image,
            deal.title(lang),
            Modifier.fillMaxWidth().height(72.dp).clip(RoundedCornerShape(12.dp)),
        )
        Spacer(Modifier.height(8.dp))
        DealText(deal.title(lang).ifBlank { deal.id }, 12, DealsInk, FontWeight.Bold, Modifier.weight(1f), maxLines = 2)
        DealText(formatIqd(deal.price, tight = true, lang = lang), 13, DealsOcean, FontWeight.ExtraBold, tabular = true, maxLines = 1)
        if (deal.discountPercent > 0) {
            DealText("\u200E-${deal.discountPercent}%", 12, DealsOcean, FontWeight.ExtraBold, tabular = true, maxLines = 1)
        }
    }
}

@Composable
private fun ViewAllRow(copy: DealsCopy, onShop: () -> Unit) {
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    val forward = if (rtl) "‹" else "›"
    Row(
        Modifier
            .fillMaxWidth()
            .padding(top = 4.dp, bottom = 12.dp)
            .shadow(1.dp, RoundedCornerShape(16.dp))
            .clip(RoundedCornerShape(16.dp))
            .background(Color.White)
            .clickable(onClick = onShop)
            .padding(horizontal = 16.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier.size(36.dp).clip(RoundedCornerShape(12.dp)).background(DealsOcean.copy(alpha = 0.12f)),
            contentAlignment = Alignment.Center,
        ) {
            DealText("%", 16, DealsOcean, FontWeight.Bold)
        }
        Spacer(Modifier.width(10.dp))
        DealText(copy.viewAll, 15, DealsInk, FontWeight.Bold, Modifier.weight(1f), maxLines = 1)
        DealText(forward, 18, DealsMuted, FontWeight.SemiBold)
    }
}

@Composable
private fun VariantSheet(
    picker: DealPicker,
    copy: DealsCopy,
    lang: String,
    busy: Boolean,
    onChange: (DealPicker) -> Unit,
    onClose: () -> Unit,
    onConfirm: () -> Unit,
) {
    val selected = picker.product.variants.firstOrNull { it.id == picker.variantId }
    val cap = when {
        selected == null -> 1
        !picker.product.tracksInventory -> 99
        else -> selected.availableStock.coerceIn(1, 99)
    }
    val canConfirm = selected != null && selected.sellable(picker.product.tracksInventory) && !busy
    Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.28f)).clickable(onClick = onClose)) {
        Column(
            Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .clip(RoundedCornerShape(topStart = 24.dp, topEnd = 24.dp))
                .background(Color.White)
                .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) {}
                .padding(16.dp),
        ) {
            DealText(copy.add, 18, DealsInk, FontWeight.Bold, maxLines = 1)
            Spacer(Modifier.height(8.dp))
            DealText(picker.product.title(lang).ifBlank { picker.product.id }, 14, DealsMuted, FontWeight.Medium, maxLines = 2)
            Spacer(Modifier.height(12.dp))
            for (variant in picker.product.variants) {
                val on = variant.id == picker.variantId
                val sellable = variant.sellable(picker.product.tracksInventory)
                DealText(
                    variant.label,
                    15,
                    if (sellable) DealsInk else DealsMuted,
                    if (on) FontWeight.Bold else FontWeight.Medium,
                    Modifier
                        .fillMaxWidth()
                        .padding(bottom = 8.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .background(if (on) DealsOcean.copy(alpha = 0.12f) else DealsCanvas)
                        .clickable(enabled = sellable) {
                            onChange(picker.copy(variantId = variant.id, quantity = 1))
                        }
                        .padding(horizontal = 12.dp, vertical = 12.dp),
                    maxLines = 2,
                )
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                DealText(copy.quantity, 15, DealsInk, FontWeight.SemiBold, Modifier.weight(1f))
                DealText(
                    "−",
                    22,
                    DealsOcean,
                    FontWeight.Bold,
                    Modifier.clickable(enabled = picker.quantity > 1) {
                        onChange(picker.copy(quantity = (picker.quantity - 1).coerceAtLeast(1)))
                    }.padding(8.dp),
                )
                DealText(picker.quantity.toString(), 16, DealsInk, FontWeight.Bold, tabular = true)
                DealText(
                    "+",
                    22,
                    DealsOcean,
                    FontWeight.Bold,
                    Modifier.clickable(enabled = picker.quantity < cap) {
                        onChange(picker.copy(quantity = (picker.quantity + 1).coerceAtMost(cap)))
                    }.padding(8.dp),
                )
            }
            Spacer(Modifier.height(12.dp))
            DealFillButton(copy.confirm, canConfirm, onConfirm)
            Spacer(Modifier.height(8.dp))
        }
    }
}

@Composable
private fun DealsSkeleton() {
    Column(Modifier.fillMaxWidth().padding(top = 12.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Box(Modifier.fillMaxWidth().height(112.dp).clip(RoundedCornerShape(20.dp)).background(Color.White))
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Box(
                Modifier.weight(1f).height(220.dp).clip(RoundedCornerShape(16.dp)).background(Color.White),
            )
            Box(
                Modifier.weight(1f).height(220.dp).clip(RoundedCornerShape(16.dp)).background(Color.White),
            )
        }
    }
}

@Composable
private fun Badge(text: String, modifier: Modifier, color: Color = DealsOcean) {
    DealText(
        text,
        11,
        Color.White,
        FontWeight.Bold,
        modifier.clip(RoundedCornerShape(8.dp)).background(color).padding(horizontal = 8.dp, vertical = 4.dp),
        tabular = true,
        maxLines = 1,
    )
}

@Composable
private fun PlusButton(enabled: Boolean, onClick: () -> Unit) {
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (pressed && enabled) 0.94f else 1f,
        animationSpec = spring(dampingRatio = 0.72f, stiffness = 380f),
        label = "add",
    )
    Box(
        Modifier
            .scale(scale)
            .size(38.dp)
            .clip(RoundedCornerShape(19.dp))
            .background(DealsOcean.copy(alpha = if (enabled) 1f else 0.4f))
            .clickable(interactionSource = interaction, indication = null, enabled = enabled, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        DealText("+", 20, Color.White, FontWeight.Bold)
    }
}

@Composable
private fun DealFillButton(text: String, enabled: Boolean, onClick: () -> Unit) {
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (pressed && enabled) 0.97f else 1f,
        animationSpec = spring(dampingRatio = 0.72f, stiffness = 380f),
        label = "fill",
    )
    Box(
        Modifier
            .fillMaxWidth()
            .scale(scale)
            .clip(RoundedCornerShape(14.dp))
            .background(DealsOcean.copy(alpha = if (enabled) 1f else 0.4f))
            .clickable(interactionSource = interaction, indication = null, enabled = enabled, onClick = onClick)
            .padding(vertical = 14.dp),
        contentAlignment = Alignment.Center,
    ) {
        DealText(text, 16, Color.White, FontWeight.SemiBold, align = TextAlign.Center, maxLines = 1)
    }
}

@Composable
private fun DealPhoto(url: String?, letter: String, modifier: Modifier) {
    var bitmap by remember(url) { mutableStateOf<ImageBitmap?>(null) }
    LaunchedEffect(url) {
        bitmap = withContext(Dispatchers.IO) {
            val raw = url?.trim().orEmpty()
            if (raw.isEmpty()) return@withContext null
            runCatching {
                val conn = (URL(raw).openConnection() as HttpURLConnection).apply {
                    connectTimeout = 8_000
                    readTimeout = 8_000
                    instanceFollowRedirects = true
                }
                try {
                    conn.inputStream.use { BitmapFactory.decodeStream(it)?.asImageBitmap() }
                } finally {
                    conn.disconnect()
                }
            }.getOrNull()
        }
    }
    Box(modifier.background(DealsOcean.copy(alpha = 0.12f)), contentAlignment = Alignment.Center) {
        val image = bitmap
        if (image != null) {
            Image(image, contentDescription = letter, modifier = Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
        } else {
            DealText(letter.trim().firstOrNull()?.toString() ?: "L", 22, DealsOcean, FontWeight.Bold)
        }
    }
}

@Composable
private fun DealText(
    text: String,
    size: Int,
    color: Color,
    weight: FontWeight,
    modifier: Modifier = Modifier,
    align: TextAlign = TextAlign.Start,
    maxLines: Int = Int.MAX_VALUE,
    tabular: Boolean = false,
    strike: Boolean = false,
) {
    BasicText(
        text = text,
        modifier = modifier,
        style = TextStyle(
            color = color,
            fontSize = size.sp,
            lineHeight = if (size >= 48) size.sp else (size + 6).sp,
            fontWeight = weight,
            textAlign = align,
            fontFeatureSettings = if (tabular) "tnum" else null,
            textDecoration = if (strike) TextDecoration.LineThrough else TextDecoration.None,
        ),
        maxLines = maxLines,
        overflow = TextOverflow.Ellipsis,
    )
}
