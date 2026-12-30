package com.lanicenter.app.features.wishlist

import android.content.Context
import android.graphics.BitmapFactory
import android.net.Uri
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.lanicenter.app.ApiBase
import com.lanicenter.app.BuyerSession
import com.lanicenter.app.Ocean
import com.lanicenter.app.TextLine
import com.lanicenter.app.iqd
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.SocketTimeoutException
import java.net.URL

/**
 * Buyer wishlist. Routes match CartService / WishlistShelfNotifier in the Dart app.
 * GET  /api/storefront/wishlist
 * POST /api/storefront/wishlist/toggle   {"productId"}
 * GET  /api/storefront/products/:id
 * PUT  /api/storefront/cart              {"productId","quantity","variantId"?}
 * /favorites is the same screen. There is no separate favorites route.
 */
private const val PREFS = "lani_wishlist"
private const val GUEST = "lani_guest_wish_v1"
private const val MEMBER = "lani_member_wish_v1"
private const val SHELF = "lani_wish_shelf_v1"
private const val GUEST_CART = "lani_guest_cart_v2"
private const val MAX_QTY = 9999

private val PageCanvas = Color(0xFFF2F2F7)
private val Ink = Color(0xFF1C1C1E)
private val Muted = Color(0xFF6B7280)
private val HeartOn = Color(0xFFBA1A1A)

private object WishCopy {
    const val title = "دڵخوازەکان"
    const val empty = "ھیچ بەرھەمێک لە دڵخوازەکان نییە.\nپەنجە بنێ بە ئایکۆنی دڵ لەسەر ھەر بەرھەمێک بۆ پاشەکەوتکردنی لێرە."
    const val partial = "نەتوانرا ھەندێک لە بەرھەمەکانی دڵخوازەکان باربکرێن"
    const val shop = "ئێستا کڕین بکە"
    const val retry = "دووبارە ھەوڵبدەرەوە"
    const val added = "خرایە سەبەتەی کڕین"
    const val add = "بیخە سەبەتەی کڕین"
    const val heartAdd = "زیادکردن بۆ دڵخوازەکان"
    const val remove = "سڕینەوە لە دڵخوازەکان"
    const val back = "گەڕانەوە"
    const val sheetTitle = "مۆدێل و بڕ دیاری بکە"
    const val sheetHint = "بۆ ھەر مۆدێلێک بڕێک دابنێ، پاشان ھەمووی بخە سەبەتەی کڕین."
    const val pickQty = "بۆ ئەو مۆدێلانەی دەتەوێت بڕەکە دیاری بکە"

    fun addCount(count: Int): String {
        if (count <= 1) return "1 دانە بخە سەبەتەی کڕین"
        return "$count دانە بخە سەبەتەی کڕین"
    }
}

private fun wishMessage(key: String): String = when (key) {
    "err_network" -> "کێشەی ھێڵی ئینتەرنێت ھەیە. تکایە دووبارە ھەوڵبدەرەوە."
    "err_timeout" -> "وەڵامەکە زۆر دواکەوت. دووبارە ھەوڵبدەرەوە."
    "err_unauthorized" -> "تکایە دووبارە بچۆ ژوورەوە."
    "err_product_not_found", "err_product_not_found_org" -> "بەرھەم نەدۆزرایەوە."
    "err_out_of_stock" -> "ھەندێک لە بەرھەمەکان لە کۆگا نەماون."
    "err_insufficient_stock" -> "بڕی پێویست لەم بەرھەمە لە کۆگا بەردەست نییە."
    else -> "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
}

private class WishException(val key: String) : Exception(key)

private class WishVariant(
    val id: String,
    val title: String,
    val available: Boolean,
    val stock: Int,
)

private class WishProduct(
    val id: String,
    val title: String,
    val price: Double,
    val image: String?,
    val trackInventory: Boolean,
    val variants: List<WishVariant>,
    val source: JSONObject,
) {
    fun defaultVariantId(): String? {
        val sellable = variants.firstOrNull { it.available && (!trackInventory || it.stock > 0) }
        val any = variants.firstOrNull { it.available && it.id.isNotBlank() }
        val first = variants.firstOrNull { it.id.isNotBlank() }
        return (sellable ?: any ?: first)?.id?.takeIf { it.isNotBlank() }
    }
}

private sealed interface WishOutcome {
    data class Ready(val items: List<WishProduct>, val failed: Int) : WishOutcome
    data class Failed(val key: String) : WishOutcome
}

private sealed interface WishPhase {
    data object Loading : WishPhase
    data object Ready : WishPhase
    data class Failed(val message: String) : WishPhase
}

private object WishlistStore {
    val ids = MutableStateFlow<Set<String>>(emptySet())
    private val gate = Any()
    private var generation = 0

    fun peekMember(context: Context): List<WishProduct> {
        if (!signedIn()) return emptyList()
        val local = readIds(context, MEMBER)
        if (local.isEmpty()) return emptyList()
        ids.value = local
        return readShelf(context).filter { it.id in local }
    }

    suspend fun load(context: Context): WishOutcome = withContext(Dispatchers.IO) {
        val gen = bump()
        if (!signedIn()) {
            val guest = readIds(context, GUEST)
            if (matches(gen)) ids.value = guest
            if (guest.isEmpty()) return@withContext WishOutcome.Ready(emptyList(), 0)
            val out = mutableListOf<WishProduct>()
            var failed = 0
            for (id in guest) {
                try {
                    out += fetchProduct(id)
                } catch (error: CancellationException) {
                    throw error
                } catch (_: Exception) {
                    failed += 1
                }
            }
            val current = ids.value
            return@withContext WishOutcome.Ready(out.filter { it.id in current }.distinctBy { it.id }, failed)
        }
        val guest = readIds(context, GUEST)
        if (guest.isNotEmpty()) {
            try {
                syncGuest(context, guest)
            } catch (error: CancellationException) {
                throw error
            } catch (_: Exception) {
            }
        }
        try {
            val items = fetchServer(context)
            val serverIds = items.map { it.id }.toSet()
            if (matches(gen)) ids.value = serverIds
            val current = ids.value
            WishOutcome.Ready(items.filter { it.id in current }.distinctBy { it.id }, 0)
        } catch (error: CancellationException) {
            throw error
        } catch (error: WishException) {
            val local = readIds(context, MEMBER)
            synchronized(gate) {
                if (gen == generation && ids.value.isEmpty()) ids.value = local
            }
            val cached = readShelf(context).filter { it.id in ids.value }
            if (cached.isNotEmpty()) WishOutcome.Ready(cached, 0) else WishOutcome.Failed(error.key)
        } catch (_: Exception) {
            WishOutcome.Failed("err_generic")
        }
    }

    suspend fun toggle(context: Context, productId: String): Boolean = withContext(Dispatchers.IO) {
        val id = productId.trim()
        if (id.isEmpty()) return@withContext false
        val gen = bump()
        val wished = synchronized(gate) {
            val next = ids.value.toMutableSet()
            val on = !next.contains(id)
            if (on) next.add(id) else next.remove(id)
            ids.value = next
            if (signedIn()) writeIds(context, MEMBER, next) else writeIds(context, GUEST, next)
            on
        }
        if (!signedIn()) return@withContext wished
        try {
            val serverWished = postToggle(id)
            synchronized(gate) {
                if (gen != generation) return@synchronized
                val corrected = ids.value.toMutableSet()
                if (serverWished) corrected.add(id) else corrected.remove(id)
                ids.value = corrected
                writeIds(context, MEMBER, corrected)
            }
        } catch (error: CancellationException) {
            throw error
        } catch (_: Exception) {
            return@withContext wished
        }
        wished
    }

    suspend fun add(context: Context, product: WishProduct, variantId: String?, quantity: Int) {
        val qty = quantity.coerceIn(0, MAX_QTY)
        if (qty == 0 || product.id.isBlank()) return
        val vid = variantId?.trim().orEmpty()
        withContext(Dispatchers.IO) {
            if (signedIn()) {
                val cart = request("GET", "$ApiBase/api/storefront/cart", null)
                val existing = cartQuantity(cart, product.id, vid)
                val payload = JSONObject()
                    .put("productId", product.id)
                    .put("quantity", (existing + qty).coerceAtMost(MAX_QTY))
                if (vid.isNotEmpty()) payload.put("variantId", vid)
                request("PUT", "$ApiBase/api/storefront/cart", payload)
            } else {
                addGuestCart(context, product, vid, qty)
            }
        }
    }

    private fun syncGuest(context: Context, guest: Set<String>) {
        val existing = fetchServer(context)
        val have = existing.map { it.id }.toSet()
        for (id in guest) {
            if (id in have) continue
            try {
                postToggle(id)
            } catch (error: CancellationException) {
                throw error
            } catch (_: Exception) {
            }
        }
        writeIds(context, GUEST, emptySet())
    }

    private fun fetchServer(context: Context): List<WishProduct> {
        val body = request("GET", "$ApiBase/api/storefront/wishlist", null)
        val items = parseWishlist(body)
        writeShelf(context, items)
        writeIds(context, MEMBER, items.map { it.id }.toSet())
        return items
    }

    private fun fetchProduct(id: String): WishProduct {
        val encoded = Uri.encode(id)
        val body = request("GET", "$ApiBase/api/storefront/products/$encoded", null)
        val obj = body.optJSONObject("product") ?: body
        return parseProduct(obj) ?: throw WishException("err_product_not_found")
    }

    private fun postToggle(productId: String): Boolean {
        val body = request(
            "POST",
            "$ApiBase/api/storefront/wishlist/toggle",
            JSONObject().put("productId", productId),
        )
        return body.optBoolean("wished", false)
    }

    private fun bump(): Int = synchronized(gate) { ++generation }

    private fun matches(gen: Int): Boolean = synchronized(gate) { gen == generation }
}

private fun signedIn(): Boolean = !BuyerSession.token.isNullOrBlank()

private fun prefs(context: Context) =
    context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

private fun readIds(context: Context, key: String): Set<String> {
    val store = prefs(context)
    val raw = store.getString(key, null)
    if (!raw.isNullOrBlank() && raw.trim().startsWith("[")) {
        val arr = runCatching { JSONArray(raw) }.getOrNull() ?: return emptySet()
        return buildSet {
            for (i in 0 until arr.length()) {
                val id = arr.optString(i).trim()
                if (id.isNotEmpty() && id != "null") add(id)
            }
        }
    }
    return store.getStringSet(key, null)
        .orEmpty()
        .map { it.trim() }
        .filter { it.isNotEmpty() }
        .toSet()
}

private fun writeIds(context: Context, key: String, values: Set<String>) {
    prefs(context).edit().putStringSet(key, HashSet(values)).commit()
}

private fun readShelf(context: Context): List<WishProduct> {
    val raw = prefs(context).getString(SHELF, null) ?: return emptyList()
    val arr = runCatching { JSONArray(raw) }.getOrNull() ?: return emptyList()
    val out = mutableListOf<WishProduct>()
    val seen = HashSet<String>()
    for (i in 0 until arr.length()) {
        val obj = arr.optJSONObject(i) ?: continue
        val product = parseProduct(obj) ?: continue
        if (seen.add(product.id)) out += product
    }
    return out
}

private fun writeShelf(context: Context, items: List<WishProduct>) {
    val arr = JSONArray()
    for (item in items) arr.put(JSONObject(item.source.toString()))
    prefs(context).edit().putString(SHELF, arr.toString()).commit()
}

private fun addGuestCart(context: Context, product: WishProduct, variantId: String, quantity: Int) {
    val store = prefs(context)
    val raw = store.getString(GUEST_CART, null)
    val arr = if (raw.isNullOrBlank()) JSONArray() else runCatching { JSONArray(raw) }.getOrElse { JSONArray() }
    var found = false
    for (i in 0 until arr.length()) {
        val row = arr.optJSONObject(i) ?: continue
        val saved = row.optJSONObject("product")
        val pid = saved?.optString("id").orEmpty()
        val vid = row.optString("variantId").trim()
        if (pid == product.id && vid == variantId) {
            val next = (row.optInt("quantity", 0) + quantity).coerceIn(0, MAX_QTY)
            row.put("quantity", next)
            found = true
            break
        }
    }
    if (!found) {
        val row = JSONObject()
            .put("product", JSONObject(product.source.toString()))
            .put("quantity", quantity.coerceIn(1, MAX_QTY))
        if (variantId.isNotEmpty()) row.put("variantId", variantId)
        arr.put(row)
    }
    store.edit().putString(GUEST_CART, arr.toString()).commit()
}

private fun request(method: String, url: String, json: JSONObject?): JSONObject {
    val conn = (URL(url).openConnection() as HttpURLConnection)
    try {
        conn.requestMethod = method
        conn.connectTimeout = 20_000
        conn.readTimeout = 20_000
        conn.setRequestProperty("Accept", "application/json")
        val token = BuyerSession.token
        if (!token.isNullOrBlank()) {
            conn.setRequestProperty("Authorization", "Bearer $token")
        }
        if (json != null) {
            conn.doOutput = true
            conn.setRequestProperty("Content-Type", "application/json")
            conn.outputStream.use { it.write(json.toString().toByteArray(Charsets.UTF_8)) }
        }
        val code = conn.responseCode
        val stream = if (code in 200..299) conn.inputStream else conn.errorStream
        val text = stream?.bufferedReader()?.use { it.readText() }.orEmpty()
        val body = if (text.isBlank()) JSONObject() else runCatching { JSONObject(text) }.getOrElse { JSONObject() }
        if (code !in 200..299) throw WishException(errorKey(body, code))
        return body
    } catch (error: WishException) {
        throw error
    } catch (error: CancellationException) {
        throw error
    } catch (_: SocketTimeoutException) {
        throw WishException("err_timeout")
    } catch (_: Exception) {
        throw WishException("err_network")
    } finally {
        conn.disconnect()
    }
}

private fun errorKey(body: JSONObject, code: Int): String {
    val key = body.optString("errorKey").trim()
    if (key.isNotEmpty() && key != "null") return key
    if (code == 401 || code == 403) return "err_unauthorized"
    return "err_generic"
}

private fun parseWishlist(body: JSONObject): List<WishProduct> {
    val rows = body.optJSONArray("items") ?: return emptyList()
    val out = mutableListOf<WishProduct>()
    val seen = HashSet<String>()
    for (i in 0 until rows.length()) {
        val row = rows.optJSONObject(i) ?: continue
        val product = row.optJSONObject("product") ?: row
        val parsed = parseProduct(product) ?: continue
        if (seen.add(parsed.id)) out += parsed
    }
    return out
}

private fun parseProduct(obj: JSONObject): WishProduct? {
    val id = text(obj, "id")
    if (id.isEmpty()) return null
    val title = first(obj, "nameCkb", "name", "nameAr", "nameEn", "title").ifBlank { id }
    return WishProduct(
        id = id,
        title = title,
        price = obj.optDouble("price", 0.0),
        image = imageOf(obj),
        trackInventory = flag(obj, "trackInventory", true),
        variants = variantsOf(obj),
        source = JSONObject(obj.toString()),
    )
}

private fun variantsOf(obj: JSONObject): List<WishVariant> {
    val rows = obj.optJSONArray("variants") ?: return emptyList()
    val out = mutableListOf<WishVariant>()
    for (i in 0 until rows.length()) {
        val row = rows.optJSONObject(i) ?: continue
        val id = text(row, "id")
        if (id.isEmpty()) continue
        val stock = row.optInt("stock", 0)
        val reserved = row.optInt("stockReserved", 0)
        val available = (stock - reserved).coerceIn(0, stock.coerceAtLeast(0))
        val title = first(row, "titleCkb", "title", "titleEn", "titleAr", "sku").ifBlank { id }
        out += WishVariant(
            id = id,
            title = title,
            available = flag(row, "isAvailable", true),
            stock = available,
        )
    }
    return out
}

private fun cartQuantity(body: JSONObject, productId: String, variantId: String): Int {
    val rows = body.optJSONArray("items") ?: return 0
    var qty = 0
    for (i in 0 until rows.length()) {
        val row = rows.optJSONObject(i) ?: continue
        val product = row.optJSONObject("product")
        val pid = text(row, "productId").ifBlank { product?.let { text(it, "id") }.orEmpty() }
        val vid = text(row, "variantId")
        if (pid == productId && vid == variantId) {
            qty = if (row.has("quantity")) row.optInt("quantity", 0) else row.optInt("qty", 0)
        }
    }
    return qty.coerceAtLeast(0)
}

private fun text(obj: JSONObject, key: String): String {
    val value = obj.optString(key).trim()
    return if (value.isEmpty() || value == "null") "" else value
}

private fun first(obj: JSONObject, vararg keys: String): String {
    for (key in keys) {
        val value = text(obj, key)
        if (value.isNotEmpty()) return value
    }
    return ""
}

private fun flag(obj: JSONObject, key: String, default: Boolean): Boolean {
    if (!obj.has(key) || obj.isNull(key)) return default
    return obj.optBoolean(key, default)
}

private fun imageOf(obj: JSONObject): String? {
    val keys = arrayOf("image", "thumbnail", "thumb", "coverImage", "primaryImage", "mainImage", "logo")
    for (key in keys) {
        media(obj.opt(key))?.let { return it }
    }
    val images = obj.optJSONArray("images")
    if (images != null) {
        for (i in 0 until images.length()) {
            media(images.opt(i))?.let { return it }
        }
    }
    return null
}

private fun media(value: Any?): String? {
    val raw = when (value) {
        is String -> value.trim()
        is JSONObject -> first(value, "url", "src", "path")
        else -> ""
    }
    if (raw.isEmpty() || raw == "null") return null
    if (raw.startsWith("http://") || raw.startsWith("https://")) return raw
    val base = ApiBase.trimEnd('/')
    val path = if (raw.startsWith("/")) raw else "/$raw"
    return base + path
}

@Composable
fun WishlistPage(
    onProduct: (String) -> Unit,
    onBack: () -> Unit,
    onShop: (() -> Unit)? = null,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val idSet by WishlistStore.ids.collectAsState()
    var products by remember { mutableStateOf<List<WishProduct>>(emptyList()) }
    var phase by remember { mutableStateOf<WishPhase>(WishPhase.Loading) }
    var failedCount by remember { mutableStateOf(0) }
    var note by remember { mutableStateOf("") }
    var busyId by remember { mutableStateOf("") }
    var picking by remember { mutableStateOf<WishProduct?>(null) }
    val shown = products.filter { it.id in idSet }.distinctBy { it.id }

    suspend fun runLoad(forceLoading: Boolean) {
        if (forceLoading || products.isEmpty()) phase = WishPhase.Loading
        when (val outcome = WishlistStore.load(context)) {
            is WishOutcome.Ready -> {
                products = outcome.items
                failedCount = outcome.failed
                phase = WishPhase.Ready
            }
            is WishOutcome.Failed -> {
                if (products.isEmpty()) phase = WishPhase.Failed(wishMessage(outcome.key))
            }
        }
    }

    LaunchedEffect(Unit) {
        BuyerSession.load(context)
        val cached = withContext(Dispatchers.IO) { WishlistStore.peekMember(context) }
        if (cached.isNotEmpty()) {
            products = cached
            phase = WishPhase.Ready
        }
        runLoad(products.isEmpty())
    }

    Box(Modifier.fillMaxSize().background(PageCanvas)) {
        Column(Modifier.fillMaxSize()) {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                TextLine(
                    WishCopy.back,
                    16,
                    Ocean,
                    FontWeight.SemiBold,
                    pressModifier(true) { onBack() },
                )
                Spacer(Modifier.width(12.dp))
                TextLine(WishCopy.title, 22, Ink, FontWeight.Bold)
            }
            Box(Modifier.weight(1f).fillMaxWidth()) {
                when (val state = phase) {
                    WishPhase.Loading -> WishSkeleton()
                    is WishPhase.Failed -> WishMessagePane(
                        message = state.message,
                        action = WishCopy.retry,
                        enabled = busyId.isEmpty(),
                    ) {
                        scope.launch { runLoad(true) }
                    }
                    WishPhase.Ready -> {
                        if (shown.isEmpty()) {
                            WishEmpty(
                                partial = failedCount > 0,
                                note = note,
                                onShop = { (onShop ?: onBack).invoke() },
                            )
                        } else {
                            LazyVerticalGrid(
                                columns = GridCells.Fixed(2),
                                contentPadding = PaddingValues(16.dp),
                                horizontalArrangement = Arrangement.spacedBy(12.dp),
                                verticalArrangement = Arrangement.spacedBy(16.dp),
                            ) {
                                if (failedCount > 0) {
                                    item(span = { GridItemSpan(maxLineSpan) }) {
                                        TextLine(WishCopy.partial, 14, Muted, FontWeight.Medium)
                                    }
                                }
                                if (note.isNotBlank()) {
                                    item(span = { GridItemSpan(maxLineSpan) }) {
                                        TextLine(note, 14, Ocean, FontWeight.SemiBold)
                                    }
                                }
                                items(shown, key = { it.id }) { product ->
                                    WishCard(
                                        product = product,
                                        wished = product.id in idSet,
                                        busy = busyId == product.id,
                                        onOpen = { onProduct(product.id) },
                                        onHeart = {
                                            scope.launch { WishlistStore.toggle(context, product.id) }
                                        },
                                        onAdd = {
                                            if (product.variants.size > 1) {
                                                picking = product
                                            } else {
                                                scope.launch {
                                                    addLines(
                                                        context = context,
                                                        product = product,
                                                        lines = listOf((product.defaultVariantId() ?: "") to 1),
                                                        setBusy = { busyId = it },
                                                        setNote = { note = it },
                                                    )
                                                }
                                            }
                                        },
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
        val sheetProduct = picking
        if (sheetProduct != null) {
            WishVariantSheet(
                product = sheetProduct,
                onDismiss = { picking = null },
                onAdd = { lines ->
                    picking = null
                    scope.launch {
                        addLines(
                            context = context,
                            product = sheetProduct,
                            lines = lines,
                            setBusy = { busyId = it },
                            setNote = { note = it },
                        )
                    }
                },
            )
        }
    }
}

private suspend fun addLines(
    context: Context,
    product: WishProduct,
    lines: List<Pair<String, Int>>,
    setBusy: (String) -> Unit,
    setNote: (String) -> Unit,
) {
    val chosen = lines.filter { it.second > 0 }
    if (chosen.isEmpty()) {
        setNote(WishCopy.pickQty)
        return
    }
    setBusy(product.id)
    try {
        for ((variantId, qty) in chosen) {
            WishlistStore.add(context, product, variantId, qty)
        }
        setNote(WishCopy.added)
    } catch (error: CancellationException) {
        throw error
    } catch (error: WishException) {
        setNote(wishMessage(error.key))
    } catch (_: Exception) {
        setNote(wishMessage("err_generic"))
    } finally {
        setBusy("")
    }
}

@Composable
private fun WishCard(
    product: WishProduct,
    wished: Boolean,
    busy: Boolean,
    onOpen: () -> Unit,
    onHeart: () -> Unit,
    onAdd: () -> Unit,
) {
    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(Color.White)
            .padding(10.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Box {
            WishImage(
                product.image,
                product.title,
                Modifier
                    .fillMaxWidth()
                    .height(110.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .then(pressModifier(true, onOpen)),
            )
            WishHeart(
                filled = wished,
                modifier = Modifier.align(Alignment.TopEnd).padding(6.dp),
                onClick = onHeart,
            )
        }
        Column(pressModifier(true, onOpen), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            TextLine(product.title, 14, Ink, FontWeight.SemiBold)
            TextLine(iqd(product.price), 14, Ocean, FontWeight.Bold, tabular = true)
        }
        WishButton(WishCopy.add, enabled = !busy, onClick = onAdd)
    }
}

@Composable
private fun WishEmpty(partial: Boolean, note: String, onShop: () -> Unit) {
    Column(
        Modifier.fillMaxSize().padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        if (partial) {
            TextLine(WishCopy.partial, 14, Muted, FontWeight.Medium, Modifier.fillMaxWidth(), TextAlign.Center)
            Spacer(Modifier.height(12.dp))
        }
        if (note.isNotBlank()) {
            TextLine(note, 14, Ocean, FontWeight.SemiBold, Modifier.fillMaxWidth(), TextAlign.Center)
            Spacer(Modifier.height(12.dp))
        }
        WishHeart(filled = false, modifier = Modifier.size(36.dp), onClick = {}, interactive = false)
        Spacer(Modifier.height(12.dp))
        TextLine(WishCopy.empty, 16, Muted, FontWeight.Medium, Modifier.fillMaxWidth(), TextAlign.Center)
        Spacer(Modifier.height(16.dp))
        WishButton(WishCopy.shop, enabled = true, onClick = onShop, modifier = Modifier.width(240.dp))
    }
}

@Composable
private fun WishMessagePane(message: String, action: String, enabled: Boolean, onAction: () -> Unit) {
    Column(
        Modifier.fillMaxSize().padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        TextLine(message, 16, Ink, FontWeight.Medium, Modifier.fillMaxWidth(), TextAlign.Center)
        Spacer(Modifier.height(16.dp))
        WishButton(action, enabled = enabled, onClick = onAction, modifier = Modifier.width(240.dp))
    }
}

@Composable
private fun WishSkeleton() {
    Row(Modifier.fillMaxWidth().padding(16.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Box(
            Modifier
                .weight(1f)
                .height(200.dp)
                .clip(RoundedCornerShape(16.dp))
                .background(Color.White.copy(alpha = 0.92f)),
        )
        Box(
            Modifier
                .weight(1f)
                .height(200.dp)
                .clip(RoundedCornerShape(16.dp))
                .background(Color.White.copy(alpha = 0.92f)),
        )
    }
}

@Composable
private fun WishVariantSheet(
    product: WishProduct,
    onDismiss: () -> Unit,
    onAdd: (List<Pair<String, Int>>) -> Unit,
) {
    var qty by remember(product.id) { mutableStateOf<Map<String, Int>>(emptyMap()) }
    var note by remember { mutableStateOf("") }
    val total = qty.values.sum()
    Box(Modifier.fillMaxSize()) {
        Box(
            Modifier
                .fillMaxSize()
                .background(Color(0x47000000))
                .then(pressModifier(true, onDismiss)),
        )
        Column(
            Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .clip(RoundedCornerShape(topStart = 20.dp, topEnd = 20.dp))
                .background(Color.White)
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                    onClick = {},
                )
                .verticalScroll(rememberScrollState())
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            TextLine(WishCopy.sheetTitle, 20, Ink, FontWeight.Bold)
            TextLine(WishCopy.sheetHint, 14, Muted, FontWeight.Medium)
            product.variants.forEach { variant ->
                Row(
                    Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(16.dp))
                        .background(PageCanvas)
                        .padding(12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        TextLine(variant.title, 16, Ink, FontWeight.SemiBold)
                        TextLine(iqd(product.price), 14, Ocean, FontWeight.SemiBold, tabular = true)
                    }
                    TextLine(
                        "−",
                        22,
                        if (variant.available) Ocean else Muted,
                        FontWeight.Bold,
                        pressModifier(variant.available) {
                            val next = ((qty[variant.id] ?: 0) - 1).coerceIn(0, MAX_QTY)
                            qty = qty + (variant.id to next)
                        }.padding(8.dp),
                    )
                    TextLine("${qty[variant.id] ?: 0}", 16, Ink, FontWeight.Bold, tabular = true)
                    TextLine(
                        "+",
                        22,
                        if (variant.available) Ocean else Muted,
                        FontWeight.Bold,
                        pressModifier(variant.available) {
                            val next = ((qty[variant.id] ?: 0) + 1).coerceIn(0, MAX_QTY)
                            qty = qty + (variant.id to next)
                        }.padding(8.dp),
                    )
                }
            }
            if (note.isNotBlank()) TextLine(note, 14, Muted, FontWeight.Medium)
            WishButton(WishCopy.addCount(total), enabled = total > 0) {
                val lines = product.variants.map { it.id to (qty[it.id] ?: 0) }.filter { it.second > 0 }
                if (lines.isEmpty()) {
                    note = WishCopy.pickQty
                } else {
                    onAdd(lines)
                }
            }
            TextLine(WishCopy.back, 16, Ocean, FontWeight.SemiBold, pressModifier(true, onDismiss))
        }
    }
}

@Composable
private fun WishButton(
    label: String,
    enabled: Boolean,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    TextLine(
        label,
        16,
        Color.White,
        FontWeight.SemiBold,
        modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(24.dp))
            .background(if (enabled) Ocean else Ocean.copy(alpha = 0.4f))
            .then(pressModifier(enabled, onClick))
            .padding(horizontal = 16.dp, vertical = 12.dp),
        TextAlign.Center,
    )
}

@Composable
private fun WishHeart(
    filled: Boolean,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
    interactive: Boolean = true,
) {
    val color = if (filled) HeartOn else Muted
    val label = if (filled) WishCopy.remove else WishCopy.heartAdd
    val tap = pressModifier(interactive, onClick)
    Canvas(
        modifier
            .size(36.dp)
            .clip(CircleShape)
            .background(Color.White)
            .semantics { contentDescription = label }
            .then(tap)
            .padding(8.dp),
    ) {
        val w = size.width
        val h = size.height
        val path = Path().apply {
            moveTo(w / 2f, h * 0.86f)
            cubicTo(-w * 0.05f, h * 0.42f, w * 0.18f, h * 0.02f, w / 2f, h * 0.36f)
            cubicTo(w * 0.82f, h * 0.02f, w * 1.05f, h * 0.42f, w / 2f, h * 0.86f)
            close()
        }
        if (filled) {
            drawPath(path, color)
        } else {
            drawPath(path, color, style = Stroke(width = 1.6.dp.toPx()))
        }
    }
}

@Composable
private fun WishImage(url: String?, letter: String, modifier: Modifier) {
    var bitmap by remember(url) { mutableStateOf<ImageBitmap?>(null) }
    LaunchedEffect(url) {
        val raw = url ?: return@LaunchedEffect
        bitmap = withContext(Dispatchers.IO) {
            runCatching {
                val conn = URL(raw).openConnection() as HttpURLConnection
                conn.connectTimeout = 8000
                conn.readTimeout = 8000
                conn.instanceFollowRedirects = true
                conn.inputStream.use { BitmapFactory.decodeStream(it)?.asImageBitmap() }
            }.getOrNull()
        }
    }
    Box(modifier.background(Ocean.copy(alpha = 0.12f)), contentAlignment = Alignment.Center) {
        val image = bitmap
        if (image != null) {
            Image(
                image,
                contentDescription = letter,
                modifier = Modifier.fillMaxSize(),
                contentScale = ContentScale.Crop,
            )
        } else {
            TextLine(letter.take(1), 22, Ocean, FontWeight.Bold)
        }
    }
}

@Composable
private fun pressModifier(enabled: Boolean, onClick: () -> Unit): Modifier {
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (pressed && enabled) 0.96f else 1f,
        animationSpec = spring(dampingRatio = 0.72f, stiffness = 380f),
        label = "press",
    )
    return Modifier
        .scale(scale)
        .clickable(
            interactionSource = interaction,
            indication = null,
            enabled = enabled,
            onClick = onClick,
        )
}
