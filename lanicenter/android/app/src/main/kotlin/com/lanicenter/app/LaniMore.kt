package com.lanicenter.app

import com.lanicenter.app.features.reviews.SellerReviewsSection

import android.content.Intent
import android.net.Uri
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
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
import java.net.URLEncoder

private enum class MorePhase { Loading, Failed, SignedOut, Ready }

@Composable
internal fun WishButton(productId: String) {
    var wished by remember { mutableStateOf(false) }
    var note by remember { mutableStateOf("") }
    val scope = rememberCoroutineScope()
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        SpringText(if (wished) "سڕینەوە لە دڵخوازەکان" else "زیادکردن بۆ دڵخوازەکان", filled = false) {
            scope.launch {
                val result = withContext(Dispatchers.IO) {
                    requestResult(
                        "POST",
                        "$ApiBase/api/storefront/wishlist/toggle",
                        JSONObject().put("productId", productId),
                    )
                }
                when {
                    result.code == 401 || result.code == 403 -> note = "بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت"
                    result.code in 200..299 -> {
                        wished = (result.body as? JSONObject)?.optBoolean("wished") == true
                        note = ""
                    }
                    else -> note = "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
                }
            }
        }
        if (note.isNotBlank()) TextLine(note, 14, Color(0xFF6B7280), FontWeight.Medium)
    }
}

@Composable
internal fun StoredDealsPage(onProduct: (String) -> Unit, onBack: () -> Unit) {
    var rows by remember { mutableStateOf<List<NativeProduct>>(emptyList()) }
    var discount by remember { mutableStateOf<Map<String, Int>>(emptyMap()) }
    var phase by remember { mutableStateOf(MorePhase.Loading) }
    LaunchedEffect(Unit) {
        val result = withContext(Dispatchers.IO) { getResult("$ApiBase/api/storefront/deals") }
        if (result.code !in 200..299) phase = MorePhase.Failed
        else {
            rows = StoreJson.products(result.body)
            discount = discountMap(result.body)
            phase = MorePhase.Ready
        }
    }
    PageColumn("ئۆفەرەکان", onBack) {
        when (phase) {
            MorePhase.Loading -> TextLine("…", 16, Color(0xFF6B7280), FontWeight.Medium)
            MorePhase.Failed -> TextLine("نەتوانرا بەرھەمەکان باربکرێن.", 16, Color(0xFF1C1C1E), FontWeight.Medium)
            else -> {
                if (rows.isEmpty()) TextLine("لە ئێستادا ھیچ داشکاندنێک بەردەست نییە", 16, Color(0xFF6B7280), FontWeight.Medium)
                rows.forEach { product ->
                    ProductRow(product) { onProduct(product.id) }
                    val pct = discount[product.id] ?: 0
                    if (pct > 0) TextLine("$pct%", 13, Color(0xFF6B7280), FontWeight.SemiBold, tabular = true)
                }
            }
        }
    }
}

@Composable
internal fun StoredWishlistPage(onProduct: (String) -> Unit, onBack: () -> Unit) {
    var rows by remember { mutableStateOf<List<NativeProduct>>(emptyList()) }
    var phase by remember { mutableStateOf(MorePhase.Loading) }
    var tick by remember { mutableStateOf(0) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(tick) {
        val result = withContext(Dispatchers.IO) { getResult("$ApiBase/api/storefront/wishlist") }
        when {
            result.code == 401 || result.code == 403 -> phase = MorePhase.SignedOut
            result.code !in 200..299 -> phase = MorePhase.Failed
            else -> {
                rows = wishlistProducts(result.body)
                phase = MorePhase.Ready
            }
        }
    }
    PageColumn("دڵخوازەکان", onBack) {
        when (phase) {
            MorePhase.Loading -> TextLine("…", 16, Color(0xFF6B7280), FontWeight.Medium)
            MorePhase.Failed -> TextLine("نەتوانرا بەرھەمەکان باربکرێن.", 16, Color(0xFF1C1C1E), FontWeight.Medium)
            MorePhase.SignedOut -> TextLine("بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت", 16, Color(0xFF6B7280), FontWeight.Medium)
            MorePhase.Ready -> {
                if (rows.isEmpty()) {
                    TextLine("ھیچ بەرھەمێک لە دڵخوازەکان نییە.\nپەنجە بنێ بە ئایکۆنی دڵ لەسەر ھەر بەرھەمێک بۆ پاشەکەوتکردنی لێرە.", 16, Color(0xFF6B7280), FontWeight.Medium)
                }
                rows.forEach { product ->
                    ProductRow(product) { onProduct(product.id) }
                    SpringText("سڕینەوە لە دڵخوازەکان", filled = false) {
                        scope.launch {
                            val result = withContext(Dispatchers.IO) {
                                requestResult("POST", "$ApiBase/api/storefront/wishlist/toggle", JSONObject().put("productId", product.id))
                            }
                            if (result.code in 200..299) tick += 1
                            else if (result.code == 401 || result.code == 403) phase = MorePhase.SignedOut
                            else phase = MorePhase.Failed
                        }
                    }
                }
            }
        }
    }
}

@Composable
internal fun SupplierPage(id: String, onProduct: (String) -> Unit, onBack: () -> Unit) {
    var name by remember { mutableStateOf("Lani") }
    var followers by remember { mutableStateOf(0) }
    var rating by remember { mutableStateOf<Double?>(null) }
    var following by remember { mutableStateOf(false) }
    var products by remember { mutableStateOf<List<NativeProduct>>(emptyList()) }
    var phase by remember { mutableStateOf(MorePhase.Loading) }
    var note by remember { mutableStateOf("") }
    var tick by remember { mutableStateOf(0) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(id, tick) {
        val encoded = URLEncoder.encode(id, "UTF-8")
        val result = withContext(Dispatchers.IO) { getResult("$ApiBase/api/storefront/suppliers/$encoded") }
        val supplier = (result.body as? JSONObject)?.optJSONObject("supplier")
        if (result.code !in 200..299 || supplier == null) phase = MorePhase.Failed
        else {
            name = supplierName(supplier)
            followers = supplier.optInt("followerCount", 0)
            rating = if (supplier.isNull("ratingAvg")) null else supplier.optDouble("ratingAvg")
            following = supplier.optBoolean("following")
            products = StoreJson.products(result.body)
            phase = MorePhase.Ready
        }
    }
    PageColumn("فرۆشیار", onBack) {
        when (phase) {
            MorePhase.Loading -> TextLine("…", 16, Color(0xFF6B7280), FontWeight.Medium)
            MorePhase.Failed -> TextLine("ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.", 16, Color(0xFF1C1C1E), FontWeight.Medium)
            else -> {
                TextLine(name, 22, Color(0xFF1C1C1E), FontWeight.Bold)
                TextLine("$followers شوێنکەوتوو", 14, Color(0xFF6B7280), FontWeight.Medium, tabular = true)
                rating?.let { TextLine(String.format(java.util.Locale.US, "%.1f", it), 14, Color(0xFF1C1C1E), FontWeight.SemiBold, tabular = true) }
                SpringText(if (following) "لابردنی شوێنکەوتن" else "شوێن بکەوە", filled = false) {
                    scope.launch {
                        val encoded = URLEncoder.encode(id, "UTF-8")
                        val result = withContext(Dispatchers.IO) {
                            requestResult(if (following) "DELETE" else "POST", "$ApiBase/api/storefront/suppliers/$encoded/save", null)
                        }
                        when {
                            result.code == 401 || result.code == 403 -> note = "بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت"
                            result.code in 200..299 -> {
                                note = ""
                                tick += 1
                            }
                            else -> note = "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
                        }
                    }
                }
                if (note.isNotBlank()) TextLine(note, 14, Color(0xFF6B7280), FontWeight.Medium)
                if (products.isEmpty()) TextLine("ھێشتا ھیچ کاڵایەک لێرە دانەنراوە.", 16, Color(0xFF6B7280), FontWeight.Medium)
                products.forEach { ProductRow(it) { onProduct(it.id) } }
                SellerReviewsSection(sellerId = id)
            }
        }
    }
}

@Composable
internal fun FollowingPage(onSupplier: (String) -> Unit, onProduct: (String) -> Unit, onBack: () -> Unit) {
    var shops by remember { mutableStateOf<List<NativeSupplier>>(emptyList()) }
    var products by remember { mutableStateOf<List<NativeProduct>>(emptyList()) }
    var phase by remember { mutableStateOf(MorePhase.Loading) }
    LaunchedEffect(Unit) {
        val saved = withContext(Dispatchers.IO) { getResult("$ApiBase/api/storefront/suppliers/saved") }
        val feed = withContext(Dispatchers.IO) { getResult("$ApiBase/api/storefront/suppliers/saved/feed") }
        when {
            saved.code == 401 || saved.code == 403 -> phase = MorePhase.SignedOut
            saved.code !in 200..299 || feed.code !in 200..299 -> phase = MorePhase.Failed
            else -> {
                shops = StoreJson.suppliers(saved.body)
                products = StoreJson.products(feed.body)
                phase = MorePhase.Ready
            }
        }
    }
    PageColumn("شوێنکەوتن", onBack) {
        when (phase) {
            MorePhase.Loading -> TextLine("…", 16, Color(0xFF6B7280), FontWeight.Medium)
            MorePhase.Failed -> TextLine("نەتوانرا بەرھەمەکان باربکرێن.", 16, Color(0xFF1C1C1E), FontWeight.Medium)
            MorePhase.SignedOut -> TextLine("بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت", 16, Color(0xFF6B7280), FontWeight.Medium)
            MorePhase.Ready -> {
                if (shops.isEmpty() && products.isEmpty()) {
                    TextLine("ھێشتا شوێنی ھیچ فرۆشیارێکت نەکەوتووە.\nپەڕەی فرۆشیار بکەرەوە و شوێنی بکەوە.", 16, Color(0xFF6B7280), FontWeight.Medium)
                }
                shops.forEach { shop ->
                    TextLine(shop.name, 17, Ocean, FontWeight.SemiBold, Modifier.clickable { onSupplier(shop.id) })
                }
                products.forEach { ProductRow(it) { onProduct(it.id) } }
            }
        }
    }
}

@Composable
internal fun LoyaltyPage(onBack: () -> Unit) {
    var tier by remember { mutableStateOf("") }
    var points by remember { mutableStateOf(0) }
    var preview by remember { mutableStateOf(0) }
    var phase by remember { mutableStateOf(MorePhase.Loading) }
    LaunchedEffect(Unit) {
        val cart = withContext(Dispatchers.IO) { getResult("$ApiBase/api/storefront/cart") }
        val total = cartTotal(cart.body)
        val loyalty = withContext(Dispatchers.IO) { getResult("$ApiBase/api/storefront/loyalty") }
        val earn = withContext(Dispatchers.IO) {
            getResult("$ApiBase/api/storefront/loyalty/earn-preview?cartTotal=$total")
        }
        when {
            loyalty.code == 401 || loyalty.code == 403 -> phase = MorePhase.SignedOut
            loyalty.code !in 200..299 || earn.code !in 200..299 -> phase = MorePhase.Failed
            else -> {
                val row = (loyalty.body as? JSONObject)?.optJSONObject("loyalty") ?: loyalty.body as? JSONObject
                tier = row?.optString("tier").orEmpty().ifBlank { "BRONZE" }
                points = when {
                    row == null -> 0
                    row.has("points") -> row.optInt("points")
                    else -> row.optInt("balance", 0)
                }
                preview = (earn.body as? JSONObject)?.optInt("pointsPreview", 0) ?: 0
                phase = MorePhase.Ready
            }
        }
    }
    PageColumn("خەڵاتی Lani", onBack) {
        when (phase) {
            MorePhase.Loading -> TextLine("…", 16, Color(0xFF6B7280), FontWeight.Medium)
            MorePhase.Failed -> TextLine("ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.", 16, Color(0xFF1C1C1E), FontWeight.Medium)
            MorePhase.SignedOut -> TextLine("بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت", 16, Color(0xFF6B7280), FontWeight.Medium)
            MorePhase.Ready -> {
                TextLine("ئاست: ${tierLabel(tier)}", 22, Color(0xFF1C1C1E), FontWeight.Bold)
                TextLine("$points خاڵ", 16, Color(0xFF1C1C1E), FontWeight.SemiBold, tabular = true)
                if (points == 0) {
                    TextLine("چۆن خاڵ بەدەست بھێنیت", 15, Color(0xFF1C1C1E), FontWeight.Bold)
                    TextLine("دوای تەواوبوونی داواکاری خاڵ وەردەگریت. ئاستی بەرزتر ڕێژەی باشتر دەدات. خاڵەکان دوای سەرکەوتنی پارەدان دەردەکەون.", 14, Color(0xFF6B7280), FontWeight.Medium)
                }
                TextLine("خاڵ لەسەر ئەم سەبەتە", 15, Color(0xFF1C1C1E), FontWeight.SemiBold)
                TextLine("نزیکەی $preview خاڵ", 15, Color(0xFF1C1C1E), FontWeight.Medium, tabular = true)
                TextLine("خاڵ لە دوای تەواوبوونی داواکاری. ئاستەکان ڕێژەی باشتر دەکەنەوە.", 14, Color(0xFF6B7280), FontWeight.Medium)
            }
        }
    }
}

@Composable
internal fun WalletPage(onBack: () -> Unit) {
    val context = androidx.compose.ui.platform.LocalContext.current
    var balance by remember { mutableStateOf(0.0) }
    var entries by remember { mutableStateOf<List<JSONObject>>(emptyList()) }
    var phase by remember { mutableStateOf(MorePhase.Loading) }
    var amount by remember { mutableStateOf("") }
    var method by remember { mutableStateOf("FIB") }
    var note by remember { mutableStateOf("") }
    var tick by remember { mutableStateOf(0) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(tick) {
        val result = withContext(Dispatchers.IO) { getResult("$ApiBase/api/storefront/wallet") }
        val obj = result.body as? JSONObject
        when {
            result.code == 401 || result.code == 403 -> phase = MorePhase.SignedOut
            result.code !in 200..299 || obj == null -> phase = MorePhase.Failed
            else -> {
                balance = obj.optDouble("balanceIqd", 0.0)
                val list = obj.optJSONArray("entries")
                entries = if (list == null) emptyList() else (0 until list.length()).mapNotNull { list.optJSONObject(it) }
                phase = MorePhase.Ready
            }
        }
    }
    PageColumn("جزدان", onBack) {
        when (phase) {
            MorePhase.Loading -> TextLine("…", 16, Color(0xFF6B7280), FontWeight.Medium)
            MorePhase.Failed -> TextLine("ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.", 16, Color(0xFF1C1C1E), FontWeight.Medium)
            MorePhase.SignedOut -> TextLine("بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت", 16, Color(0xFF6B7280), FontWeight.Medium)
            MorePhase.Ready -> {
                TextLine("باڵانس", 14, Color(0xFF6B7280), FontWeight.Medium)
                TextLine(iqd(balance), 32, Color(0xFF1C1C1E), FontWeight.Bold, tabular = true)
                field(amount) { amount = it }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf("FIB", "FASTPAY", "ZAIN", "QI", "ASIAPAY").forEach { id ->
                        TextLine(
                            id,
                            12,
                            if (method == id) Color.White else Color(0xFF1C1C1E),
                            FontWeight.SemiBold,
                            Modifier.clip(androidx.compose.foundation.shape.RoundedCornerShape(16.dp)).background(if (method == id) Ocean else Color.White).clickable { method = id }.padding(horizontal = 8.dp, vertical = 6.dp),
                        )
                    }
                }
                SpringText("پارە بخەرە ناو", filled = true) {
                    scope.launch {
                        val iqdAmount = amount.trim().toIntOrNull() ?: 0
                        if (iqdAmount < 1000 || iqdAmount > 20_000_000) {
                            note = "بڕ بە IQD"
                            return@launch
                        }
                        val started = withContext(Dispatchers.IO) {
                            requestResult(
                                "POST",
                                "$ApiBase/api/storefront/wallet/topup",
                                JSONObject().put("amountIqd", iqdAmount).put("paymentMethod", method),
                            )
                        }
                        if (started.code == 401 || started.code == 403) {
                            phase = MorePhase.SignedOut
                            return@launch
                        }
                        val top = (started.body as? JSONObject)?.optJSONObject("topup")
                        val payment = top?.optJSONObject("payment")
                        val raw = payment?.optString("payUrl").orEmpty().ifBlank { payment?.optString("personalAppLink").orEmpty() }
                        val uri = runCatching { Uri.parse(raw) }.getOrNull()
                        if (uri != null && !uri.scheme.isNullOrBlank()) {
                            runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, uri)) }
                        }
                        val id = top?.optString("id").orEmpty()
                        if (started.code !in 200..299 || id.isBlank()) {
                            note = "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
                            return@launch
                        }
                        note = "چاوەڕوانی پارەدان"
                        repeat(12) {
                            delay(2000)
                            val status = withContext(Dispatchers.IO) { getResult("$ApiBase/api/storefront/wallet/topup/$id") }
                            val pay = (status.body as? JSONObject)?.optJSONObject("topup")?.optString("paymentStatus").orEmpty()
                            if (pay == "PAID") {
                                note = "پارەکە گەیشت"
                                tick += 1
                                return@launch
                            }
                            if (pay == "FAILED" || pay == "EXPIRED") {
                                note = "پارەدانەکە نەکرا یان کاتەکەی بەسەرچوو. سەبەتەکەت وەک خۆی ماوەتەوە."
                                return@launch
                            }
                        }
                    }
                }
                if (note.isNotBlank()) TextLine(note, 14, Color(0xFF6B7280), FontWeight.Medium)
                TextLine("جوڵەکان", 17, Color(0xFF1C1C1E), FontWeight.Bold)
                if (entries.isEmpty()) {
                    TextLine("ھێشتا ھیچ جوڵەیەک نییە. دەتوانیت پارە بخەیتە ناو جزدانەکە.", 16, Color(0xFF6B7280), FontWeight.Medium)
                } else {
                    entries.forEach { row ->
                        val sign = if (row.optString("direction") == "credit") "+" else "−"
                        TextLine("${row.optString("provider")} · $sign${iqd(row.optDouble("amountIqd", 0.0))}", 15, Color(0xFF1C1C1E), FontWeight.Medium, tabular = true)
                        val stamp = row.optString("createdAt")
                        val extra = row.optString("note")
                        val line = listOf(stamp, extra).filter { it.isNotBlank() && it != "null" }.joinToString(" · ")
                        if (line.isNotBlank()) TextLine(line, 13, Color(0xFF6B7280), FontWeight.Medium)
                    }
                }
            }
        }
    }
}

@Composable
internal fun AddressesPage(onBack: () -> Unit) {
    var rows by remember { mutableStateOf<List<JSONObject>>(emptyList()) }
    var phase by remember { mutableStateOf(MorePhase.Loading) }
    var adding by remember { mutableStateOf(false) }
    var fullName by remember { mutableStateOf("") }
    var phone by remember { mutableStateOf("") }
    var governorate by remember { mutableStateOf("Sulaymaniyah") }
    var district by remember { mutableStateOf("") }
    var landmark by remember { mutableStateOf("") }
    var note by remember { mutableStateOf("") }
    var tick by remember { mutableStateOf(0) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(tick) {
        val result = withContext(Dispatchers.IO) { getResult("$ApiBase/api/storefront/addresses") }
        when {
            result.code == 401 || result.code == 403 -> phase = MorePhase.SignedOut
            result.code !in 200..299 -> phase = MorePhase.Failed
            else -> {
                val list = (result.body as? JSONObject)?.optJSONArray("items")
                rows = if (list == null) emptyList() else (0 until list.length()).mapNotNull { list.optJSONObject(it) }
                phase = MorePhase.Ready
            }
        }
    }
    PageColumn("ناونیشانە پاشەکەوتکراوەکان", onBack) {
        when (phase) {
            MorePhase.Loading -> TextLine("…", 16, Color(0xFF6B7280), FontWeight.Medium)
            MorePhase.Failed -> TextLine("ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.", 16, Color(0xFF1C1C1E), FontWeight.Medium)
            MorePhase.SignedOut -> TextLine("بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت", 16, Color(0xFF6B7280), FontWeight.Medium)
            MorePhase.Ready -> {
                SpringText("زیادکردنی ناونیشان", filled = false) { adding = !adding }
                if (adding) {
                    field(fullName) { fullName = it }
                    field(phone) { phone = it }
                    cities.forEach { (en, ckb) ->
                        TextLine(ckb, 15, if (governorate == en) Ocean else Color(0xFF1C1C1E), FontWeight.SemiBold, Modifier.clickable { governorate = en })
                    }
                    field(district) { district = it }
                    field(landmark) { landmark = it }
                    SpringText("پاشەکەوتکردنی ناونیشان", filled = true) {
                        scope.launch {
                            if (fullName.trim().length < 2 || phone.trim().length < 2 || district.trim().length < 2 || landmark.trim().length < 2) {
                                note = "پێویستە"
                                return@launch
                            }
                            val result = withContext(Dispatchers.IO) {
                                requestResult(
                                    "POST",
                                    "$ApiBase/api/storefront/addresses",
                                    JSONObject()
                                        .put("fullName", fullName.trim())
                                        .put("phone", phone.trim())
                                        .put("governorate", governorate)
                                        .put("district", district.trim())
                                        .put("landmark", landmark.trim())
                                        .put("isDefault", false),
                                )
                            }
                            when {
                                result.code == 401 || result.code == 403 -> phase = MorePhase.SignedOut
                                result.code in 200..299 -> {
                                    note = "ناونیشان پاشەکەوت کرا"
                                    adding = false
                                    tick += 1
                                }
                                else -> note = "ناونیشان پاشەکەوت نەبوو. داواکاری ھەر جێبەجێ دەبێت."
                            }
                        }
                    }
                }
                if (note.isNotBlank()) TextLine(note, 14, Color(0xFF6B7280), FontWeight.Medium)
                if (rows.isEmpty()) TextLine("ھیچ ناونیشانێکی پاشەکەوتکراو نییە", 16, Color(0xFF6B7280), FontWeight.Medium)
                rows.forEach { row ->
                    TextLine(row.optString("fullName"), 16, Color(0xFF1C1C1E), FontWeight.SemiBold)
                    TextLine(row.optString("phone"), 14, Color(0xFF1C1C1E), FontWeight.Medium, tabular = true)
                    TextLine("${row.optString("governorate")} · ${row.optString("district")}", 14, Color(0xFF6B7280), FontWeight.Medium)
                    TextLine(row.optString("landmark"), 14, Color(0xFF6B7280), FontWeight.Medium)
                    val id = row.optString("id")
                    if (id.isNotBlank()) {
                        SpringText("سڕینەوە", filled = false) {
                            scope.launch {
                                val result = withContext(Dispatchers.IO) {
                                    requestResult("DELETE", "$ApiBase/api/storefront/addresses/$id", null)
                                }
                                if (result.code in 200..299) tick += 1 else note = "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
internal fun EditProfilePage(onBack: () -> Unit) {
    var name by remember { mutableStateOf("") }
    var email by remember { mutableStateOf("") }
    var phone by remember { mutableStateOf("") }
    var phase by remember { mutableStateOf(MorePhase.Loading) }
    var note by remember { mutableStateOf("") }
    val scope = rememberCoroutineScope()
    LaunchedEffect(Unit) {
        val result = withContext(Dispatchers.IO) { getResult("$ApiBase/api/storefront/auth/me") }
        val buyer = (result.body as? JSONObject)?.optJSONObject("buyer")
        when {
            result.code == 401 || result.code == 403 -> phase = MorePhase.SignedOut
            result.code !in 200..299 || buyer == null -> phase = MorePhase.Failed
            else -> {
                name = buyer.optString("name")
                email = buyer.optString("email").let { if (it == "null") "" else it }
                phone = buyer.optString("phone").let { if (it == "null") "" else it }
                phase = MorePhase.Ready
            }
        }
    }
    PageColumn("دەستکاری ھەژمار", onBack) {
        when (phase) {
            MorePhase.Loading -> TextLine("…", 16, Color(0xFF6B7280), FontWeight.Medium)
            MorePhase.Failed -> TextLine("ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.", 16, Color(0xFF1C1C1E), FontWeight.Medium)
            MorePhase.SignedOut -> TextLine("بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت", 16, Color(0xFF6B7280), FontWeight.Medium)
            MorePhase.Ready -> {
                field(name) { name = it }
                field(email) { email = it }
                field(phone) { phone = it }
                SpringText("پاشەکەوتکردنی پڕۆفایل", filled = true) {
                    scope.launch {
                        if (name.trim().length < 2) {
                            note = "پێویستە"
                            return@launch
                        }
                        val result = withContext(Dispatchers.IO) {
                            requestResult(
                                "PATCH",
                                "$ApiBase/api/storefront/auth/me",
                                JSONObject().put("name", name.trim()).put("email", email.trim()).put("phone", phone.trim()),
                            )
                        }
                        when {
                            result.code == 401 || result.code == 403 -> phase = MorePhase.SignedOut
                            result.code in 200..299 && (result.body as? JSONObject)?.optJSONObject("buyer") != null -> note = "پڕۆفایل پاشەکەوت کرا"
                            else -> note = "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
                        }
                    }
                }
                if (note.isNotBlank()) TextLine(note, 14, Color(0xFF6B7280), FontWeight.Medium)
            }
        }
    }
}

@Composable
internal fun NotesPage(onOrder: (String) -> Unit, onBack: () -> Unit) {
    var rows by remember { mutableStateOf<List<Pair<String, String>>>(emptyList()) }
    var phase by remember { mutableStateOf(MorePhase.Loading) }
    var tick by remember { mutableStateOf(0) }
    LaunchedEffect(tick) {
        val result = withContext(Dispatchers.IO) { getResult("$ApiBase/api/storefront/orders") }
        val obj = result.body as? JSONObject
        val list = obj?.optJSONArray("items") ?: obj?.optJSONArray("orders")
        when {
            result.code == 401 || result.code == 403 -> phase = MorePhase.SignedOut
            result.code !in 200..299 || list == null -> phase = MorePhase.Failed
            else -> {
                rows = (0 until list.length()).mapNotNull { index ->
                    val row = list.optJSONObject(index) ?: return@mapNotNull null
                    val id = row.optString("id").ifBlank { row.optString("orderId") }
                    if (id.isBlank()) null else id to row.optString("status")
                }
                phase = MorePhase.Ready
            }
        }
    }
    PageColumn("ئاگادارییەکان", onBack) {
        when (phase) {
            MorePhase.Loading -> TextLine("…", 16, Color(0xFF6B7280), FontWeight.Medium)
            MorePhase.Failed -> {
                TextLine("پەیوەندیت بە ئینتەرنێتەوە نییە. دوای پەیوەستبوونەوە دووبارە ھەوڵبدەرەوە.", 16, Color(0xFF1C1C1E), FontWeight.Medium)
                SpringText("دووبارە ھەوڵبدەرەوە", filled = false) { tick += 1 }
            }
            MorePhase.SignedOut -> TextLine("بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت", 16, Color(0xFF6B7280), FontWeight.Medium)
            MorePhase.Ready -> {
                if (rows.isEmpty()) TextLine("ھیچ ئاگادارییەک نییە. نوێکردنەوەی داواکاری لێرە دەردەکەوێت.", 16, Color(0xFF6B7280), FontWeight.Medium)
                rows.forEach { (id, status) ->
                    Column(Modifier.clickable { onOrder(id) }.padding(vertical = 8.dp)) {
                        TextLine(id, 14, Color(0xFF1C1C1E), FontWeight.Medium, tabular = true)
                        TextLine(status, 14, Color(0xFF6B7280), FontWeight.Medium)
                    }
                }
            }
        }
    }
}

@Composable
internal fun AiPage(onProduct: (String) -> Unit, onCheckout: () -> Unit, onBack: () -> Unit) {
    var draft by remember { mutableStateOf("") }
    var lines by remember { mutableStateOf<List<Pair<String, String>>>(emptyList()) }
    var productIds by remember { mutableStateOf<List<String>>(emptyList()) }
    var openCheckout by remember { mutableStateOf(false) }
    var note by remember { mutableStateOf("") }
    var sending by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    PageColumn("Lani", onBack) {
        if (lines.isEmpty()) TextLine("ھەر پرسیارێک دەربارەی کڕین…", 16, Color(0xFF6B7280), FontWeight.Medium)
        lines.forEach { (who, text) ->
            TextLine(who, 13, Color(0xFF6B7280), FontWeight.SemiBold)
            TextLine(text, 16, Color(0xFF1C1C1E), FontWeight.Normal)
        }
        productIds.forEach { id ->
            TextLine("کردنەوەی بەرھەم", 16, Ocean, FontWeight.SemiBold, Modifier.clickable { onProduct(id) })
        }
        if (openCheckout) TextLine("تەواوکردنی کڕین", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onCheckout))
        field(draft) { draft = it }
        if (note.isNotBlank()) TextLine(note, 14, Color(0xFF6B7280), FontWeight.Medium)
        SpringText("ناردن", filled = true) {
            val text = draft.trim()
            if (text.isEmpty() || sending) return@SpringText
            scope.launch {
                sending = true
                note = ""
                val history = JSONArray()
                lines.forEach { (who, content) ->
                    history.put(JSONObject().put("role", if (who == "Lani") "assistant" else "user").put("content", content))
                }
                val result = withContext(Dispatchers.IO) {
                    requestResult(
                        "POST",
                        "$ApiBase/api/storefront/ai-chat",
                        JSONObject().put("message", text).put("locale", "ckb").put("history", history),
                    )
                }
                when {
                    result.code == 401 || result.code == 403 -> note = "بۆ یاریدەدەری زیرەک بچۆ ژوورەوە"
                    result.code !in 200..299 -> note = "نەمتوانی وەڵام بنووسم. دووبارە ھەوڵبدەرەوە یان گەڕان بکەرەوە."
                    else -> {
                        val reply = (result.body as? JSONObject)?.optString("reply").orEmpty().trim()
                        lines = lines + ("تۆ" to text)
                        draft = ""
                        if (reply.isEmpty()) note = "نەمتوانی وەڵام بنووسم. دووبارە ھەوڵبدەرەوە یان گەڕان بکەرەوە."
                        else lines = lines + ("Lani" to reply)
                        val ids = (result.body as? JSONObject)?.optJSONArray("productIds")
                        productIds = if (ids == null) emptyList() else (0 until ids.length()).map { ids.optString(it) }.filter { it.isNotBlank() }
                        openCheckout = (result.body as? JSONObject)?.optBoolean("openCheckout") == true
                    }
                }
                sending = false
            }
        }
    }
}

@Composable
internal fun SettingsPage(
    language: String,
    onLanguage: (String) -> Unit,
    onLegal: () -> Unit,
    onBug: () -> Unit,
    onBack: () -> Unit,
) {
    PageColumn("ڕێکخستنەکان", onBack) {
        TextLine("زمان", 15, Color(0xFF1C1C1E), FontWeight.Bold)
        listOf("ckb" to "کوردی", "bad" to "بادینی", "ar" to "العربية", "en" to "English").forEach { (code, title) ->
            TextLine(title, 17, if (language == code) Ocean else Color(0xFF1C1C1E), FontWeight.SemiBold, Modifier.clickable { onLanguage(code) })
        }
        SettingsExtras(language)
        TextLine("یاسا و پاراستنی نھێنی", 17, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onLegal))
        TextLine("ڕاپۆرتی کێشە", 17, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onBug))
    }
}

@Composable
internal fun LegalPage(onBack: () -> Unit) {
    PageColumn("یاسا و پاراستنی نھێنی", onBack) {
        TextLine("سیاسەتی پاراستنی نھێنی", 18, Color(0xFF1C1C1E), FontWeight.Bold)
        TextLine("Lani زانیاری کڕیار (ناو، مۆبایل، ناونیشان، داواکاری) تەنھا بۆ جێبەجێکردن، گەیاندن و پشتگیری بەکاردەھێنێت. زانیارییەکان بە ھیچ جۆرێک نافرۆشرێن؛ ھاوبەشانی پارەدان و گەیاندن تەنھا ئەوە وەردەگرن کە پێویستە.", 16, Color(0xFF1C1C1E), FontWeight.Normal)
        TextLine("مەرجەکانی بەکارھێنان", 18, Color(0xFF1C1C1E), FontWeight.Bold)
        TextLine("بە بەکارھێنانی ئەپەکە، تۆ لەگەڵ مەرجەکانی کڕین، نرخی IQD، ڕێساکانی کەمترین بڕی داواکاری (MOQ) و سیاسەتی گەیاندن ڕازیت. پارەدان لە ڕێگەی پارەدان بە کاش لە کاتی گەیاندن یان جزدانە عێراقییەکان (FIB، FastPay، ZainCash، Qi) ئەنجام دەدرێت کاتێک کارا بن.", 16, Color(0xFF1C1C1E), FontWeight.Normal)
    }
}

@Composable
internal fun BugPage(onBack: () -> Unit) {
    val context = androidx.compose.ui.platform.LocalContext.current
    var message by remember { mutableStateOf("") }
    var category by remember { mutableStateOf("other") }
    var note by remember { mutableStateOf("") }
    var sending by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    PageColumn("ڕاپۆرتی کێشە", onBack) {
        TextLine("کێشەکە بە زمانی خۆت بنووسە. پوختەی ئینگلیزی دەنێردرێت بۆ Lani OPS.", 15, Color(0xFF6B7280), FontWeight.Medium)
        listOf(
            "otp" to "کۆدی چوونەژوورەوە",
            "crash" to "داخستنی خۆکار",
            "ui" to "شاشە",
            "payment" to "پارەدان",
            "ai" to "یاریدەدەر",
            "other" to "ھیتر",
        ).forEach { (id, title) ->
            TextLine(title, 16, if (category == id) Ocean else Color(0xFF1C1C1E), FontWeight.SemiBold, Modifier.clickable { category = id })
        }
        field(message) { message = it }
        if (note.isNotBlank()) TextLine(note, 14, Color(0xFF6B7280), FontWeight.Medium)
        SpringText("ناردنی ڕاپۆرت", filled = true) {
            val text = message.trim()
            if (text.isEmpty() || sending) {
                if (text.isEmpty()) note = "سەرەتا کورتە باسێک بنووسە."
                return@SpringText
            }
            scope.launch {
                sending = true
                val version = runCatching {
                    context.packageManager.getPackageInfo(context.packageName, 0).versionName ?: ""
                }.getOrDefault("")
                val result = withContext(Dispatchers.IO) {
                    requestResult(
                        "POST",
                        "$ApiBase/api/storefront/ops/tickets",
                        JSONObject()
                            .put("category", category)
                            .put("originalText", text)
                            .put("locale", "ckb")
                            .put("breadcrumbs", JSONArray())
                            .put("appVersion", version)
                            .put("platform", "android"),
                    )
                }
                note = when {
                    result.code == 401 || result.code == 403 -> "بچۆ ژوورەوە، پاشان ڕاپۆرتەکە بنێرە."
                    result.code !in 200..299 -> "ڕاپۆرت نەنێردرا. دووبارە ھەوڵ بدە."
                    else -> {
                        val id = (result.body as? JSONObject)?.optString("ticketId").orEmpty()
                        if (id.isBlank() || id == "null") "ڕاپۆرت نێردرا. سوپاس." else "ڕاپۆرت نێردرا ($id). سوپاس."
                    }
                }
                sending = false
            }
        }
    }
}

@Composable
private fun PageColumn(title: String, onBack: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
        content = {
            TextLine("گەڕانەوە", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onBack))
            TextLine(title, 22, Color(0xFF1C1C1E), FontWeight.Bold)
            content()
        },
    )
}

@Composable
private fun SpringText(text: String, filled: Boolean, onClick: () -> Unit) {
    var down by remember { mutableStateOf(false) }
    val scale by animateFloatAsState(if (down) 0.96f else 1f, spring(dampingRatio = 0.72f, stiffness = 380f), label = text)
    val scope = rememberCoroutineScope()
    TextLine(
        text,
        16,
        if (filled) Color.White else Ocean,
        FontWeight.SemiBold,
        Modifier
            .graphicsLayer {
                scaleX = scale
                scaleY = scale
            }
            .clip(androidx.compose.foundation.shape.RoundedCornerShape(24.dp))
            .background(if (filled) Ocean else Color.White)
            .clickable {
                down = true
                onClick()
                scope.launch {
                    delay(140)
                    down = false
                }
            }
            .padding(horizontal = 16.dp, vertical = 12.dp),
    )
}

internal fun requestResult(method: String, url: String, json: JSONObject?): HttpBody {
    val conn = URL(url).openConnection() as HttpURLConnection
    return try {
        conn.requestMethod = method
        conn.connectTimeout = 20000
        conn.readTimeout = 35000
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
        val text = stream?.bufferedReader()?.use { it.readText() }.orEmpty()
        val body: Any? = if (text.isBlank()) null else runCatching { JSONObject(text) }.getOrElse { runCatching { JSONArray(text) }.getOrNull() }
        HttpBody(code, body)
    } finally {
        conn.disconnect()
    }
}

private fun discountMap(body: Any?): Map<String, Int> {
    val list = (body as? JSONObject)?.optJSONArray("products") ?: return emptyMap()
    val out = mutableMapOf<String, Int>()
    for (i in 0 until list.length()) {
        val row = list.optJSONObject(i) ?: continue
        val id = row.optString("id")
        if (id.isNotBlank()) out[id] = row.optInt("discountPercent", 0)
    }
    return out
}

private fun wishlistProducts(body: Any?): List<NativeProduct> {
    val items = (body as? JSONObject)?.optJSONArray("items") ?: return emptyList()
    val flat = JSONArray()
    for (i in 0 until items.length()) {
        val row = items.optJSONObject(i) ?: continue
        flat.put(row.optJSONObject("product") ?: row)
    }
    return StoreJson.products(JSONObject().put("items", flat))
}

private fun supplierName(obj: JSONObject): String {
    for (key in listOf("nameCkb", "name", "nameAr", "nameEn")) {
        val value = obj.optString(key).trim()
        if (value.isNotEmpty() && value != "null") return value
    }
    return "Lani"
}

private fun tierLabel(raw: String) = when (raw.uppercase()) {
    "BRONZE" -> "برۆنز"
    "SILVER" -> "زیو"
    "GOLD" -> "زێڕ"
    "PLATINUM" -> "پلاتین"
    else -> raw
}

private fun cartTotal(body: Any?): Double {
    val obj = body as? JSONObject ?: return 0.0
    if (obj.has("subtotal")) return obj.optDouble("subtotal", 0.0)
    val items = obj.optJSONArray("items") ?: return 0.0
    var sum = 0.0
    for (i in 0 until items.length()) {
        val row = items.optJSONObject(i) ?: continue
        val price = if (row.has("price")) row.optDouble("price", 0.0) else row.optDouble("unitPrice", 0.0)
        val qty = row.optDouble("quantity", 1.0)
        sum += price * qty
    }
    return sum
}
