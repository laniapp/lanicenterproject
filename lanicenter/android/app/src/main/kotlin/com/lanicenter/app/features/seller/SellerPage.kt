package com.lanicenter.app.features.seller

import android.content.Intent
import android.graphics.BitmapFactory
import android.net.Uri
import android.view.HapticFeedbackConstants
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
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
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.lanicenter.app.ApiBase
import com.lanicenter.app.BuyerSession
import com.lanicenter.app.HttpBody
import com.lanicenter.app.TextLine
import com.lanicenter.app.features.reviews.SellerReviewsSection
import com.lanicenter.app.getResult
import com.lanicenter.app.iqd
import com.lanicenter.app.requestResult
import java.net.SocketTimeoutException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.util.Locale

/**
 * Buyer seller store. Port of supplier_screen.dart.
 * There is no seller README in this tree. Product rows come only from the supplier payload.
 *
 * GET    /api/storefront/suppliers/{id}
 * POST   /api/storefront/suppliers/{id}/save
 * DELETE /api/storefront/suppliers/{id}/save
 * POST   /api/storefront/inquiries                 {sellerId, message}
 * GET    /api/storefront/seller-reviews?sellerId=   (SellerReviewsSection)
 * POST   /api/storefront/seller-reviews            (SellerReviewsSection)
 * GET    /api/storefront/products/{id}
 * GET    /api/storefront/cart
 * PUT    /api/storefront/cart                      {productId, quantity, variantId?}
 */
private const val WebHost = "https://lanicenter.com"
private val Ocean = Color(0xFF2563EB)
private val Canvas = Color(0xFFF2F2F7)
private val Ink = Color(0xFF1C1C1E)
private val Muted = Color(0xFF6B7280)
private val Danger = Color(0xFFDC2626)
private val Star = Color(0xFFF5A524)

private enum class SellerPhase { Loading, Ready, Failed }

private data class SellerMini(
    val id: String,
    val title: String,
    val price: Double,
    val listPrice: Double?,
    val image: String?,
)

private data class SellerSku(
    val id: String,
    val title: String,
    val price: Double,
    val cap: Int?,
    val available: Boolean,
)

private data class SellerFull(
    val id: String,
    val title: String,
    val variantId: String?,
    val available: Boolean,
    val inStock: Boolean,
    val skus: List<SellerSku>,
) {
    val canBuyOne: Boolean
        get() {
            if (!available || !inStock) return false
            val sku = skus.firstOrNull() ?: return true
            if (skus.size > 1) return true
            if (!sku.available) return false
            if (sku.cap != null && sku.cap <= 0) return false
            return true
        }
}

private data class SellerStore(
    val name: String,
    val city: String,
    val verified: Boolean,
    val topRated: Boolean,
    val following: Boolean,
    val ratingAvg: Double?,
    val reviewCount: Int,
    val followerCount: Int,
    val logo: String?,
    val cover: String?,
    val bio: String,
    val products: List<SellerMini>,
) {
    val displayName: String get() = name.ifBlank { line("supplier_title") }
    val ratingText: String
        get() = ratingAvg?.let { String.format(Locale.US, "%.1f", it) } ?: "—"
}

@Composable
fun SellerPage(
    sellerId: String,
    onBack: () -> Unit,
    onProduct: (String) -> Unit = { _ -> },
    onShop: () -> Unit = {},
    onNeedSignIn: () -> Unit = {},
) {
    val context = LocalContext.current
    val view = LocalView.current
    val scope = rememberCoroutineScope()
    var phase by remember { mutableStateOf(SellerPhase.Loading) }
    var store by remember { mutableStateOf<SellerStore?>(null) }
    var note by remember { mutableStateOf("") }
    var followBusy by remember { mutableStateOf(false) }
    var cartBusyId by remember { mutableStateOf<String?>(null) }
    var inquiryOpen by remember { mutableStateOf(false) }
    var inquiryDraft by remember { mutableStateOf("") }
    var inquiryError by remember { mutableStateOf<String?>(null) }
    var inquiryBusy by remember { mutableStateOf(false) }
    var sheet by remember { mutableStateOf<SellerFull?>(null) }
    val rtl = sellerRtl()

    suspend fun load(initial: Boolean) {
        val id = sellerId.trim()
        if (initial) {
            phase = SellerPhase.Loading
            note = ""
        }
        if (id.isEmpty()) {
            note = line("err_generic")
            phase = SellerPhase.Failed
            return
        }
        val result = withContext(Dispatchers.IO) {
            runCatching { getResult("$ApiBase/api/storefront/suppliers/${Uri.encode(id)}") }
        }
        result.onSuccess { http ->
            if (http.code !in 200..299) {
                note = sellerMessage(http)
                if (initial) phase = SellerPhase.Failed
            } else {
                store = parseStore(http.body as? JSONObject ?: JSONObject())
                phase = SellerPhase.Ready
            }
        }.onFailure { error ->
            note = if (error is SocketTimeoutException) line("err_timeout") else line("err_network")
            if (initial) phase = SellerPhase.Failed
        }
    }

    LaunchedEffect(sellerId) {
        BuyerSession.load(context)
        load(true)
    }

    CompositionLocalProvider(LocalLayoutDirection provides if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr) {
        Box(Modifier.fillMaxSize().background(Canvas)) {
            Column(Modifier.fillMaxSize()) {
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    TextLine(line("back"), 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onBack))
                    if (phase == SellerPhase.Ready && store != null) {
                        TextLine(
                            line("share"),
                            16,
                            Ocean,
                            FontWeight.SemiBold,
                            Modifier.clickable {
                                val current = store ?: return@clickable
                                val send = Intent(Intent.ACTION_SEND).apply {
                                    type = "text/plain"
                                    putExtra(Intent.EXTRA_TEXT, shareText(current.name, sellerId))
                                }
                                runCatching { context.startActivity(Intent.createChooser(send, line("share"))) }
                            },
                        )
                    }
                }
                when (phase) {
                    SellerPhase.Loading -> Column(
                        Modifier.padding(16.dp),
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        listOf(140, 56, 200).forEach { height ->
                            Box(
                                Modifier.fillMaxWidth().height(height.dp).clip(RoundedCornerShape(16.dp)).background(Color.White),
                            )
                        }
                    }
                    SellerPhase.Failed -> Column(
                        Modifier.padding(16.dp),
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        TextLine(note.ifBlank { line("err_generic") }, 16, Ink, FontWeight.Medium)
                        PressLabel(line("retry"), filled = true) { scope.launch { load(true) } }
                    }
                    SellerPhase.Ready -> {
                        val current = store
                        if (current == null) {
                            TextLine(line("err_generic"), 16, Ink, FontWeight.Medium, Modifier.padding(16.dp))
                        } else {
                            LazyColumn(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                                if (!current.cover.isNullOrBlank()) {
                                    item {
                                        SellerImage(current.cover, current.displayName, Modifier.fillMaxWidth().height(160.dp))
                                    }
                                }
                                item {
                                    Column(
                                        Modifier.padding(horizontal = 16.dp),
                                        verticalArrangement = Arrangement.spacedBy(12.dp),
                                    ) {
                                        Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.Top) {
                                            SellerImage(
                                                current.logo,
                                                current.displayName,
                                                Modifier.size(72.dp).clip(RoundedCornerShape(14.dp)),
                                            )
                                            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                                TextLine(current.displayName, 18, Ink, FontWeight.Bold)
                                                if (current.city.isNotBlank()) TextLine(current.city, 13, Muted, FontWeight.Medium)
                                                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                                                    if (current.verified) Chip(line("supplier_verified"))
                                                    if (current.topRated) Chip(line("supplier_top_rated"))
                                                    TextLine("★", 14, Star, FontWeight.Bold)
                                                    TextLine(current.ratingText, 14, Ink, FontWeight.Bold, tabular = true)
                                                    TextLine(count("reviews_count", current.reviewCount), 12, Muted, FontWeight.Medium, tabular = true)
                                                }
                                            }
                                        }
                                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                            PressLabel(
                                                if (followBusy) "…" else line(if (current.following) "following" else "follow"),
                                                filled = false,
                                                enabled = !followBusy,
                                                modifier = Modifier.weight(1f),
                                            ) {
                                                if (followBusy) return@PressLabel
                                                scope.launch {
                                                    BuyerSession.load(context)
                                                    if (BuyerSession.token.isNullOrBlank()) {
                                                        onNeedSignIn()
                                                        note = line("auth_follow")
                                                        return@launch
                                                    }
                                                    followBusy = true
                                                    val method = if (current.following) "DELETE" else "POST"
                                                    val http = withContext(Dispatchers.IO) {
                                                        runCatching {
                                                            requestResult(method, "$ApiBase/api/storefront/suppliers/${Uri.encode(sellerId.trim())}/save", null)
                                                        }
                                                    }
                                                    http.onSuccess { result ->
                                                        if (result.code in 200..299) {
                                                            note = ""
                                                            view.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
                                                            load(false)
                                                        } else if (result.code == 401 || result.code == 403) {
                                                            onNeedSignIn()
                                                            note = line("auth_follow")
                                                        } else {
                                                            note = sellerMessage(result)
                                                        }
                                                    }.onFailure { error ->
                                                        note = if (error is SocketTimeoutException) line("err_timeout") else line("err_network")
                                                    }
                                                    followBusy = false
                                                }
                                            }
                                            PressLabel(
                                                line("send_inquiry"),
                                                filled = true,
                                                enabled = !followBusy,
                                                modifier = Modifier.weight(1f),
                                            ) {
                                                inquiryDraft = ""
                                                inquiryError = null
                                                inquiryOpen = true
                                            }
                                        }
                                        if (current.followerCount > 0) {
                                            TextLine(count("followers_count", current.followerCount), 12, Muted, FontWeight.Medium, tabular = true)
                                        }
                                        if (current.bio.isNotBlank()) TextLine(current.bio, 16, Ink, FontWeight.Normal)
                                        if (note.isNotBlank()) TextLine(note, 14, Ink, FontWeight.Medium)
                                        SellerReviewsSection(sellerId = sellerId.trim(), onRequestSignIn = onNeedSignIn)
                                        TextLine(line("supplier_products"), 16, Ink, FontWeight.Bold)
                                    }
                                }
                                if (current.products.isEmpty()) {
                                    item {
                                        Column(
                                            Modifier.padding(horizontal = 16.dp).padding(bottom = 28.dp),
                                            verticalArrangement = Arrangement.spacedBy(12.dp),
                                        ) {
                                            TextLine(line("supplier_products_empty"), 16, Muted, FontWeight.Medium)
                                            PressLabel(line("shop_now"), filled = true, onClick = onShop)
                                        }
                                    }
                                } else {
                                    items(current.products.chunked(2), key = { row -> row.joinToString { it.id } }) { row ->
                                        Row(
                                            Modifier.fillMaxWidth().padding(horizontal = 16.dp),
                                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                                        ) {
                                            row.forEach { product ->
                                                ProductCard(
                                                    product,
                                                    busy = cartBusyId != null,
                                                    adding = cartBusyId == product.id,
                                                    modifier = Modifier.weight(1f),
                                                    onOpen = { onProduct(product.id) },
                                                    onAdd = {
                                                        if (cartBusyId != null) return@ProductCard
                                                        scope.launch {
                                                            BuyerSession.load(context)
                                                            if (BuyerSession.token.isNullOrBlank()) {
                                                                onNeedSignIn()
                                                                note = line("auth_sheet_default")
                                                                return@launch
                                                            }
                                                            cartBusyId = product.id
                                                            val loaded = withContext(Dispatchers.IO) {
                                                                runCatching { loadFull(product.id) }
                                                            }
                                                            loaded.onSuccess { full ->
                                                                if (full.skus.size > 1) {
                                                                    cartBusyId = null
                                                                    sheet = full
                                                                } else if (!full.canBuyOne) {
                                                                    note = line("err_out_of_stock")
                                                                    cartBusyId = null
                                                                } else {
                                                                    val added = withContext(Dispatchers.IO) {
                                                                        runCatching { addCart(full.id, full.skus.firstOrNull()?.id ?: full.variantId, 1) }
                                                                    }
                                                                    added.onSuccess {
                                                                        view.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
                                                                        val title = full.title.ifBlank { product.title.ifBlank { product.id } }
                                                                        note = named("added_to_cart", title)
                                                                    }.onFailure { error ->
                                                                        note = error.message ?: line("err_generic")
                                                                        if (error is NeedSignIn) onNeedSignIn()
                                                                    }
                                                                    cartBusyId = null
                                                                }
                                                            }.onFailure { error ->
                                                                note = when (error) {
                                                                    is SocketTimeoutException -> line("err_timeout")
                                                                    is NeedSignIn -> {
                                                                        onNeedSignIn()
                                                                        error.message ?: line("err_unauthorized")
                                                                    }
                                                                    is IllegalStateException -> error.message ?: line("err_generic")
                                                                    else -> line("err_network")
                                                                }
                                                                cartBusyId = null
                                                            }
                                                        }
                                                    },
                                                )
                                            }
                                            if (row.size == 1) Spacer(Modifier.weight(1f))
                                        }
                                    }
                                    item { Spacer(Modifier.height(16.dp)) }
                                }
                            }
                        }
                    }
                }
            }
            if (inquiryOpen) {
                Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.28f)).clickable { if (!inquiryBusy) inquiryOpen = false })
                Column(
                    Modifier
                        .align(Alignment.BottomCenter)
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(topStart = 20.dp, topEnd = 20.dp))
                        .background(Canvas)
                        .clickable(indication = null, interactionSource = remember { MutableInteractionSource() }) {}
                        .padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    TextLine(line("send_inquiry"), 18, Ink, FontWeight.Bold)
                    TextLine(line("inquiry_anonymous_hint"), 14, Muted, FontWeight.Medium)
                    BasicTextField(
                        value = inquiryDraft,
                        onValueChange = {
                            inquiryDraft = it
                            inquiryError = null
                        },
                        textStyle = TextStyle(color = Ink, fontSize = 16.sp),
                        cursorBrush = SolidColor(Ocean),
                        modifier = Modifier.fillMaxWidth().heightIn(min = 96.dp).shadow(2.dp, RoundedCornerShape(16.dp)).background(Color.White, RoundedCornerShape(16.dp)).padding(12.dp),
                        decorationBox = { inner ->
                            Box {
                                if (inquiryDraft.isEmpty()) TextLine(line("inquiry_message_hint"), 16, Muted, FontWeight.Medium)
                                inner()
                            }
                        },
                    )
                    inquiryError?.let { TextLine(it, 13, Danger, FontWeight.Medium) }
                    PressLabel(if (inquiryBusy) "…" else line("send"), filled = true, enabled = !inquiryBusy) {
                        if (inquiryBusy) return@PressLabel
                        val message = inquiryDraft.trim()
                        if (message.isEmpty()) return@PressLabel
                        if (inquiryRestricted(message) || message.length < 3 || message.length > 2000) {
                            inquiryError = if (inquiryRestricted(message)) line("err_inquiry_restricted") else line("err_generic")
                            return@PressLabel
                        }
                        inquiryBusy = true
                        scope.launch {
                            val http = withContext(Dispatchers.IO) {
                                runCatching {
                                    requestResult(
                                        "POST",
                                        "$ApiBase/api/storefront/inquiries",
                                        JSONObject().put("sellerId", sellerId.trim()).put("message", message),
                                    )
                                }
                            }
                            http.onSuccess { result ->
                                if (result.code in 200..299) {
                                    view.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
                                    inquiryOpen = false
                                    inquiryDraft = ""
                                    note = line("inquiry_sent")
                                } else {
                                    inquiryError = sellerMessage(result)
                                }
                            }.onFailure { error ->
                                inquiryError = if (error is SocketTimeoutException) line("err_timeout") else line("err_network")
                            }
                            inquiryBusy = false
                        }
                    }
                    PressLabel(line("profile_cancel"), filled = false, enabled = !inquiryBusy) {
                        inquiryOpen = false
                    }
                }
            }
            val picking = sheet
            if (picking != null) {
                VariantSheet(
                    full = picking,
                    busy = cartBusyId != null,
                    onClose = { if (cartBusyId == null) sheet = null },
                    onAdd = { picks ->
                        if (cartBusyId != null) return@VariantSheet
                        scope.launch {
                            BuyerSession.load(context)
                            if (BuyerSession.token.isNullOrBlank()) {
                                onNeedSignIn()
                                note = line("auth_sheet_default")
                                return@launch
                            }
                            cartBusyId = picking.id
                            var failed: String? = null
                            for ((variantId, qty) in picks.toSortedMap()) {
                                if (qty <= 0) continue
                                val added = withContext(Dispatchers.IO) { runCatching { addCart(picking.id, variantId, qty) } }
                                if (added.isFailure) {
                                    val error = added.exceptionOrNull()
                                    failed = error?.message ?: line("err_generic")
                                    if (error is NeedSignIn) onNeedSignIn()
                                    break
                                }
                            }
                            if (failed == null && picks.values.any { it > 0 }) {
                                view.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
                                note = named("added_to_cart", picking.title.ifBlank { picking.id })
                                sheet = null
                            } else if (failed != null) {
                                note = failed
                            }
                            cartBusyId = null
                        }
                    },
                )
            }
        }
    }
}

@Composable
private fun ProductCard(
    product: SellerMini,
    busy: Boolean,
    adding: Boolean,
    onOpen: () -> Unit,
    onAdd: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Column(
        modifier
            .shadow(2.dp, RoundedCornerShape(16.dp))
            .clip(RoundedCornerShape(16.dp))
            .background(Color.White)
            .padding(10.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Column(Modifier.clickable(onClick = onOpen), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            SellerImage(product.image, product.title.ifBlank { product.id }, Modifier.fillMaxWidth().height(120.dp).clip(RoundedCornerShape(12.dp)))
            BasicText(
                product.title.ifBlank { product.id },
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
                style = TextStyle(color = Ink, fontSize = 14.sp, fontWeight = FontWeight.SemiBold),
            )
            TextLine(iqd(product.price), 14, Ocean, FontWeight.Bold, tabular = true)
            product.listPrice?.let { list ->
                BasicText(
                    iqd(list),
                    style = TextStyle(
                        color = Muted,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.SemiBold,
                        textDecoration = TextDecoration.LineThrough,
                        fontFeatureSettings = "tnum",
                    ),
                )
            }
        }
        PressLabel(if (adding) "…" else line("add_to_cart"), filled = true, enabled = !busy, onClick = onAdd)
    }
}

@Composable
private fun VariantSheet(
    full: SellerFull,
    busy: Boolean,
    onClose: () -> Unit,
    onAdd: (Map<String, Int>) -> Unit,
) {
    var qty by remember(full.id) { mutableStateOf(full.skus.associate { it.id to 0 }) }
    val total = qty.values.sum()
    Box(Modifier.fillMaxSize()) {
    Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.28f)).clickable(onClick = onClose))
    Column(
        Modifier
            .align(Alignment.BottomCenter)
            .fillMaxWidth()
            .heightIn(max = 560.dp)
            .clip(RoundedCornerShape(topStart = 20.dp, topEnd = 20.dp))
            .background(Canvas)
            .clickable(indication = null, interactionSource = remember { MutableInteractionSource() }) {}
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        TextLine(line("variations_sheet_title"), 18, Ink, FontWeight.Bold)
        TextLine(line("variations_multi_hint"), 14, Muted, FontWeight.Medium)
        LazyColumn(Modifier.weight(1f, fill = false), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            items(full.skus, key = { it.id }) { sku ->
                Row(
                    Modifier.fillMaxWidth().shadow(2.dp, RoundedCornerShape(16.dp)).background(Color.White, RoundedCornerShape(16.dp)).padding(12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        TextLine(sku.title.ifBlank { sku.id }, 15, Ink, FontWeight.SemiBold)
                        TextLine(iqd(sku.price), 14, Ocean, FontWeight.Bold, tabular = true)
                    }
                    if (!sku.available || (sku.cap != null && sku.cap <= 0)) {
                        TextLine(line("err_out_of_stock"), 12, Muted, FontWeight.Medium)
                    } else {
                        val current = qty[sku.id] ?: 0
                        val cap = sku.cap ?: 9999
                        TextLine("−", 22, Ocean, FontWeight.Bold, Modifier.clickable(enabled = current > 0) {
                            qty = qty + (sku.id to (current - 1).coerceAtLeast(0))
                        }.padding(8.dp))
                        TextLine("$current", 16, Ink, FontWeight.Bold, tabular = true)
                        TextLine("+", 22, Ocean, FontWeight.Bold, Modifier.clickable(enabled = current < cap) {
                            qty = qty + (sku.id to (current + 1).coerceAtMost(cap))
                        }.padding(8.dp))
                    }
                }
            }
        }
        PressLabel(if (busy) "…" else line("add_to_cart"), filled = true, enabled = total > 0 && !busy) { onAdd(qty) }
        PressLabel(line("profile_cancel"), filled = false, enabled = !busy, onClick = onClose)
    }
    }
}

@Composable
private fun PressLabel(
    text: String,
    filled: Boolean,
    enabled: Boolean = true,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(
        if (pressed && enabled) 0.96f else 1f,
        spring(dampingRatio = 0.72f, stiffness = 380f),
        label = "press",
    )
    TextLine(
        text,
        15,
        if (filled) Color.White else Ocean,
        FontWeight.SemiBold,
        modifier
            .scale(scale)
            .clip(RoundedCornerShape(24.dp))
            .background(if (filled) Ocean.copy(alpha = if (enabled) 1f else 0.45f) else Color.White)
            .clickable(interactionSource = interaction, indication = null, enabled = enabled, onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 12.dp),
        align = TextAlign.Center,
    )
}

@Composable
private fun Chip(text: String) {
    TextLine(
        text,
        11,
        Ocean,
        FontWeight.Bold,
        Modifier.shadow(2.dp, RoundedCornerShape(20.dp)).clip(RoundedCornerShape(20.dp)).background(Color.White).padding(horizontal = 8.dp, vertical = 3.dp),
    )
}

@Composable
private fun SellerImage(url: String?, letter: String, modifier: Modifier) {
    var bitmap by remember(url) { mutableStateOf<androidx.compose.ui.graphics.ImageBitmap?>(null) }
    LaunchedEffect(url) {
        val raw = url ?: return@LaunchedEffect
        bitmap = withContext(Dispatchers.IO) {
            runCatching {
                val conn = java.net.URL(raw).openConnection() as java.net.HttpURLConnection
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
            Image(image, contentDescription = letter, modifier = Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
        } else {
            TextLine(letter.take(1), 22, Ocean, FontWeight.Bold)
        }
    }
}

private class NeedSignIn(message: String) : Exception(message)

private fun loadFull(id: String): SellerFull {
    val http = getResult("$ApiBase/api/storefront/products/${Uri.encode(id)}")
    if (http.code == 401 || http.code == 403) throw NeedSignIn(line("err_unauthorized"))
    if (http.code !in 200..299) throw IllegalStateException(sellerMessage(http))
    return parseFull(http.body as? JSONObject ?: JSONObject())
        ?: throw IllegalStateException(line("err_product_not_found"))
}

private fun addCart(productId: String, variantId: String?, add: Int) {
    val cart = getResult("$ApiBase/api/storefront/cart")
    if (cart.code == 401 || cart.code == 403) throw NeedSignIn(line("auth_sheet_default"))
    if (cart.code !in 200..299) throw IllegalStateException(sellerMessage(cart))
    val existing = cartQty(cart.body as? JSONObject, productId, variantId.orEmpty())
    val payload = JSONObject().put("productId", productId).put("quantity", existing + add.coerceAtLeast(1))
    if (!variantId.isNullOrBlank()) payload.put("variantId", variantId)
    val saved = requestResult("PUT", "$ApiBase/api/storefront/cart", payload)
    if (saved.code == 401 || saved.code == 403) throw NeedSignIn(line("auth_sheet_default"))
    if (saved.code !in 200..299) throw IllegalStateException(sellerMessage(saved))
}

private fun cartQty(body: JSONObject?, productId: String, variantId: String): Int {
    val rows = body?.optJSONArray("items") ?: return 0
    for (index in 0 until rows.length()) {
        val row = rows.optJSONObject(index) ?: continue
        val product = row.optJSONObject("product")
        val pid = text(row, "productId").ifBlank { product?.let { text(it, "id") }.orEmpty() }
        if (pid == productId && text(row, "variantId") == variantId) {
            return if (row.has("quantity") && !row.isNull("quantity")) intValue(row, "quantity") else intValue(row, "qty")
        }
    }
    return 0
}

private fun parseStore(body: JSONObject): SellerStore {
    val raw = body.optJSONObject("supplier") ?: JSONObject()
    val rows = body.optJSONArray("products") ?: JSONArray()
    val products = mutableListOf<SellerMini>()
    val seen = mutableSetOf<String>()
    for (index in 0 until rows.length()) {
        val row = rows.optJSONObject(index) ?: continue
        val id = text(row, "id")
        if (id.isBlank() || !seen.add(id)) continue
        val price = dbl(row, "price") ?: 0.0
        val list = dbl(row, "listPrice")
        products += SellerMini(
            id = id,
            title = cleanSeed(first(row, "nameCkb", "nameEn", "name", "nameAr")),
            price = price,
            listPrice = if (list != null && list > price) list else null,
            image = media(text(row, "image")),
        )
    }
    return SellerStore(
        name = cleanSeed(first(raw, "nameCkb", "name", "nameEn", "nameAr")),
        city = text(raw, "city"),
        verified = flag(raw, "verified", false),
        topRated = flag(raw, "topRated", false),
        following = flag(raw, "following", false),
        ratingAvg = dbl(raw, "ratingAvg"),
        reviewCount = intValue(raw, "reviewCount"),
        followerCount = intValue(raw, "followerCount"),
        logo = media(text(raw, "logo").ifBlank { text(raw, "image") }),
        cover = media(text(raw, "cover")),
        bio = first(raw, "bioCkb", "bioEn"),
        products = products,
    )
}

private fun parseFull(body: JSONObject): SellerFull? {
    val product = body.optJSONObject("product") ?: body
    val id = text(product, "id")
    if (id.isBlank()) return null
    val mode = text(product, "fulfillmentMode").uppercase(Locale.US)
    val tracks = flag(product, "trackInventory", true) && mode != "DROPSHIP"
    val rows = product.optJSONArray("variants") ?: JSONArray()
    val skus = mutableListOf<SellerSku>()
    for (index in 0 until rows.length()) {
        val row = rows.optJSONObject(index) ?: continue
        val skuId = text(row, "id")
        if (skuId.isBlank()) continue
        val stock = dbl(row, "stock")?.toInt()
        val reserved = dbl(row, "stockReserved")?.toInt() ?: 0
        val attrs = row.optJSONObject("attributes")
        val titled = cleanSeed(first(row, "titleCkb", "titleEn", "titleAr"))
        val color = text(row, "color").ifBlank { attrs?.let { text(it, "Color").ifBlank { text(it, "color") } }.orEmpty() }
        val size = text(row, "size").ifBlank { attrs?.let { text(it, "Size").ifBlank { text(it, "size") } }.orEmpty() }
        val bits = listOf(color, size).filter { it.isNotBlank() }
        val title = titled.ifBlank { bits.joinToString(" · ").ifBlank { text(row, "sku") } }
        skus += SellerSku(
            id = skuId,
            title = title,
            price = dbl(row, "retailPrice") ?: dbl(row, "price") ?: 0.0,
            cap = if (tracks) stock?.let { (it - reserved).coerceAtLeast(0) } else null,
            available = flag(row, "isAvailable", true),
        )
    }
    val variant = text(product, "variantId")
    return SellerFull(
        id = id,
        title = cleanSeed(first(product, "nameCkb", "nameEn", "name", "nameAr", "title")),
        variantId = variant.ifBlank { null },
        available = flag(product, "isAvailable", true),
        inStock = flag(product, "inStock", true),
        skus = skus,
    )
}

private fun sellerMessage(http: HttpBody): String {
    val body = http.body as? JSONObject
    val key = body?.optString("errorKey")?.trim().orEmpty()
    if (known(key)) return line(key)
    if (http.code == 401 || http.code == 403) return line("err_unauthorized")
    if (http.code == 502 || http.code == 503 || http.code == 504 || http.code == 520 || http.code == 522 || http.code == 523 || http.code == 530) {
        return line("err_network")
    }
    val server = body?.optString("error")?.trim().orEmpty()
    if (server.any { it.code > 127 }) return server
    return line("err_generic")
}

private fun shareText(name: String, id: String): String {
    val title = name.ifBlank { line("supplier_title") }
    return "$title\n$WebHost/supplier?id=${Uri.encode(id)}"
}

private fun media(raw: String): String? {
    if (raw.isBlank()) return null
    if (raw.startsWith("http://") || raw.startsWith("https://")) return raw
    val path = if (raw.startsWith("/")) raw else "/$raw"
    return ApiBase + path
}

private fun text(obj: JSONObject, key: String): String {
    if (!obj.has(key) || obj.isNull(key)) return ""
    val value = obj.optString(key).trim()
    return if (value == "null") "" else value
}

private fun first(obj: JSONObject, vararg keys: String): String {
    for (key in keys) {
        val value = text(obj, key)
        if (value.isNotEmpty()) return value
    }
    return ""
}

private fun flag(obj: JSONObject, key: String, fallback: Boolean): Boolean {
    if (!obj.has(key) || obj.isNull(key)) return fallback
    return when (val value = obj.opt(key)) {
        is Boolean -> value
        is Number -> value.toInt() != 0
        is String -> value.equals("true", true) || value == "1"
        else -> fallback
    }
}

private fun dbl(obj: JSONObject, key: String): Double? {
    if (!obj.has(key) || obj.isNull(key)) return null
    return when (val value = obj.opt(key)) {
        is Number -> value.toDouble()
        is String -> value.toDoubleOrNull()
        else -> null
    }
}

private fun intValue(obj: JSONObject, key: String): Int = dbl(obj, key)?.toInt() ?: 0

private fun cleanSeed(raw: String): String {
    var text = raw.trim()
    if (text.isEmpty()) return text
    val patterns = listOf(
        Regex("""\s*[—–-]\s*[A-Za-z][A-Za-z\s/-]*#\d+\s*$"""),
        Regex("""\s*#\d+\s*$"""),
        Regex("""^(?:Green|Brown|Terracotta|Emerald|White|Black|Grey|Gray|Pink|Navy|Gold|Silver|Amber|Rose|Multicolor|Floral)\s+""", RegexOption.IGNORE_CASE),
    )
    for (pattern in patterns) text = pattern.replace(text, "")
    return text.trim().ifEmpty { raw.trim() }
}

private fun sellerRtl(): Boolean {
    val lang = Locale.getDefault().language.lowercase(Locale.US)
    if (lang == "en") return false
    return lang == "ckb" || lang == "ar" || lang == "ku" || lang.isEmpty()
}

private fun line(key: String): String = when (key) {
    "add_to_cart" -> "بیخە سەبەتەی کڕین"
    "added_to_cart" -> "{name} خرایە سەبەتەی کڕین"
    "auth_follow" -> "بچۆ ژوورەوە بۆ شوێنکەوتنی فرۆشیاران"
    "auth_sheet_default" -> "بچۆ ژوورەوە بۆ بەردەوامبوون"
    "back" -> "گەڕانەوە"
    "err_generic" -> "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
    "err_inquiry_restricted" -> "تکایە ژمارەی مۆبایل، ناونیشان، یان ناوی ھەژماری تر مەنوسە. تەنھا لەسەر بەرھەمەکە بپرسە."
    "err_insufficient_stock" -> "بڕی پێویست لەم بەرھەمە لە کۆگا بەردەست نییە."
    "err_network" -> "کێشەی ھێڵی ئینتەرنێت ھەیە. تکایە دووبارە ھەوڵبدەرەوە."
    "err_out_of_stock" -> "ھەندێک لە بەرھەمەکان لە کۆگا نەماون."
    "err_product_not_found" -> "بەرھەم نەدۆزرایەوە."
    "err_review_not_purchased" -> "تەنھا ئەو کڕیارانەی ئەم بەرھەمەیان کڕیوە دەتوانن ھەڵسەنگاندن بنووسن"
    "err_review_rating" -> "ئاستی ھەڵسەنگاندن دەبێت لە 1 بۆ 5 بێت"
    "err_timeout" -> "وەڵامەکە زۆر دواکەوت. دووبارە ھەوڵبدەرەوە."
    "err_unauthorized" -> "تکایە دووبارە بچۆ ژوورەوە."
    "follow" -> "شوێن بکەوە"
    "followers_count" -> "{count} شوێنکەوتوو"
    "following" -> "شوێنکەوتوو"
    "inquiry_anonymous_hint" -> "ناو و ژمارەی مۆبایلت بە پارێزراوی دەمێنێتەوە. فرۆشیار تەنھا پرسیارەکەت دەبینێت."
    "inquiry_message_hint" -> "پێویستت بە چییە؟ (بڕ، ڕەنگ، قەبارە…)"
    "inquiry_sent" -> "نێردرا. فرۆشیار دەتوانێت لە ڕێگەی Lani وەڵام بداتەوە بەبێ ئەوەی ناسنامەت بزانێت."
    "profile_cancel" -> "پاشگەزبوونەوە"
    "retry" -> "دووبارە ھەوڵبدەرەوە"
    "reviews_count" -> "{count} ھەڵسەنگاندن"
    "send" -> "ناردن"
    "send_inquiry" -> "پرسیارکردن لە فرۆشیار"
    "share" -> "ھاوبەشکردن"
    "shop_now" -> "ئێستا کڕین بکە"
    "supplier_products" -> "بەرھەمەکان"
    "supplier_products_empty" -> "ھێشتا ھیچ بەرھەمێک لەم فرۆشیارە نییە."
    "supplier_title" -> "فرۆشیار"
    "supplier_top_rated" -> "بەرزترین ھەڵسەنگاندن"
    "supplier_verified" -> "پشتڕاستکراو"
    "variations_multi_hint" -> "بۆ ھەر مۆدێلێک بڕێک دابنێ، پاشان ھەمووی بخە سەبەتەی کڕین."
    "variations_sheet_title" -> "مۆدێل و بڕ دیاری بکە"
    else -> "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
}

private fun known(key: String): Boolean = key == "err_generic" || line(key) != line("err_generic")

private fun count(key: String, n: Int): String = line(key).replace("{count}", n.toString())

private fun named(key: String, name: String): String = line(key).replace("{name}", name)

private fun inquiryRestricted(raw: String): Boolean {
    val text = raw.trim()
    if (text.isEmpty()) return false
    val phones = listOf(
        """(?:(?:\+|00)\s*964|0)?\s*7[3-9](?:[\s.-]?\d){8}""",
        """(?:\+|00)\d{1,3}[\s.-]?\d(?:[\s.-]?\d){7,14}""",
        """\d(?:[\s.-]?\d){9,}""",
    )
    if (phones.any { Regex(it).containsMatchIn(text) }) return true
    if (Regex("""[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}""", RegexOption.IGNORE_CASE).containsMatchIn(text)) return true
    if (Regex("""(?:https?://|www\.)\S+""", RegexOption.IGNORE_CASE).containsMatchIn(text)) return true
    if (Regex("""(?:wa\.me|t\.me|bit\.ly|instagram\.com|facebook\.com|tiktok\.com|snapchat\.com)/""", RegexOption.IGNORE_CASE).containsMatchIn(text)) return true
    if (Regex("""(?:^|[^\p{L}\p{N}_])@[A-Za-z0-9._]{3,}""").containsMatchIn(text)) return true
    if (Regex("""\d{1,3}\.\d{3,}\s*[,،]\s*\d{1,3}\.\d{3,}""").containsMatchIn(text)) return true
    if (Regex("""-?\d{1,3}\.\d{3,}\s*[,،\s]\s*-?\d{1,3}\.\d{3,}""").containsMatchIn(text)) return true
    val streets = listOf(
        """\b(street|streets|road|roads|avenue|avenues|boulevard|blvd\.?|lane|lanes|drive|drv\.?|highway|highways|freeway|expressway|motorway|alley|alleys|roundabout|intersection|crossroad|bypass|flyover|overpass|underpass|ring\s*road)\b""" to true,
        """\b\d{2,4}\s*(m|meter|meters|metre|metres|متر|مەتر)\b""" to true,
        """\b(100m|120m|150m|60m|40m|30m|20m)\b""" to true,
        """\b(house|home|flat|apt\.?|apartment|villa|building|blk|block|floor|unit|#)\s*#?\s*\d{1,5}\b""" to true,
        """\b(near|next to|behind|opposite|beside|in front of|close to)\b.{0,40}\b(mosque|masjid|mall|market|hospital|school|park|hotel|university|church)\b""" to true,
        """(شارع|شوارع|طريق|طرق|زقاق|جادة|ساحة|حي|حينا|منطقة|مجمع|عمارة|بناية|شقة|طابق|فيلا)""" to false,
        """(شەقام|ڕێگا|ڕێگای|کۆلان|گەڕەک|گوند|شارۆچکە|باڵەخانە|نهۆم|خانوو|ماڵەکەم)""" to false,
        """\b(deliver(?:y)?|ship(?:ping)?|come|visit|meet|pickup|pick\s*up|drop\s*off)\b.{0,24}\b(to|at|from|my)\b""" to true,
        """(گەیاندن|بهێنرێ|بهێنە|وەربگرە|بێنە لام|هاتن بۆ)""" to false,
        """(توصيل|اوصل|تعال|قابلني|استلام من)""" to false,
        """\bplus\.codes?\b|\b[A-Z0-9]{4,8}\+[A-Z0-9]{2,3}\b""" to false,
        """(?:^|\s)///\s?\p{L}+\.\p{L}+\.\p{L}+""" to false,
        """\b(?:geo:|maps\.google|goo\.gl/maps|maps\.app\.goo\.gl|waze\.com)\b""" to true,
    )
    if (streets.any { (pattern, insensitive) ->
        val options = if (insensitive) setOf(RegexOption.IGNORE_CASE) else emptySet()
        Regex(pattern, options).containsMatchIn(text)
    }) return true
    val lower = text.lowercase(Locale.US)
    if (locationWords.any { hasWord(lower, it.lowercase(Locale.US)) }) return true
    if (accountWords.any { hasWord(lower, it.lowercase(Locale.US)) }) return true
    return false
}

private fun hasWord(text: String, word: String): Boolean {
    val escaped = Regex.escape(word)
    return Regex("(^|[^\\p{L}\\p{N}_])$escaped([^\\p{L}\\p{N}_]|$)").containsMatchIn(text)
}

private val locationWords = """
erbil
hawler
hewlêr
hewler
irbil
arbil
arbaeel
sulaymaniyah
sulaimani
suleimani
slemani
silêmanî
suli
duhok
dahuk
dohuk
dhok
baghdad
bagdad
bagdadh
kirkuk
karkuk
karkook
basra
basrah
basara
mosul
mousil
nineveh
ninawa
ninewa
najaf
karbala
kerbala
anbar
nasiriyah
nassiriyah
amarah
amara
diwaniyah
diwaniya
qadisiyah
qadisiyyah
ramadi
fallujah
falluja
tikrit
samarra
samara
zakho
zaxo
akre
aqrah
halabja
halabjah
ranya
raniye
soran
shaqlawa
koya
koysinjaq
iraq
iraqi
kurdistan
kurdistani
krg
babylon
babil
hilla
hillah
wasit
kut
al kut
dhi qar
thi qar
maysan
missan
muthanna
samawah
salahuddin
salah al din
diyala
baqubah
baquba
khanaqin
mandali
kifri
kalar
chamchamal
penjwen
qaladze
qaladiza
saidsadiq
said sadiq
darbandikhan
tasluja
arbat
bazian
amedi
amadiya
bardarash
shekhan
semel
sumel
makhmur
makhmour
hawija
daquq
altun kupri
tuz khurmatu
tooz
rawanduz
choman
mergasur
taqtaq
qushtapa
khabat
pirmam
salahaddin
korek
bnaslawa
daratu
kasnazan
khanzad
baharka
tanjero
qliasan
sarchinar
goizha
ankawa
ainkawa
italian city
dream city
empire city
naz city
english village
american village
gulan
gulan street
newroz
brayati
ronaky
ronaki
azadi
setaqan
badawa
zanco
minara
sharawani
bakhtyari
bakhtiari
hasarost
massif
nishtiman
majidi
family mall
family city
raparin
salim street
malik mahmud
malta
masike
sharia
kurani ainkawa
naza city
royal city
mr5
mr4
mr7
istanbul
ankara
diyarbakir
van
hakkari
sirnak
tehran
urmia
orumiyeh
sanandaj
kermanshah
mahabad
damascus
aleppo
qamishli
hasakah
dubai
sharjah
abu dhabi
doha
kuwait
amman
beirut
riyadh
jeddah
governorate
province
municipality
address
location
city
town
village
suburb
neighborhood
neighbourhood
district
quarter
compound
complex
camp
camp city
street
streets
road
roads
avenue
avenues
boulevard
blvd
lane
drive
highway
freeway
expressway
motorway
alley
alleys
roundabout
intersection
crossroad
bypass
flyover
overpass
ring road
ringroad
gps
coordinates
pin drop
plus code
what3words
map pin
google maps
waze
drop pin
apartment
apt
flat
villa
building
block
floor
house
home address
my house
my home
my place
deliver to
delivery to
ship to
shipped to
come to
visit me
pick up from
pickup from
drop off
meet me at
near the
next to
behind the
in front of
opposite
beside
close to
around the corner
هەولێر
سلێمانی
دهۆک
دهوك
بەغدا
کەرکووک
کەرکوک
بەسرە
مووسڵ
نەجەف
کەربەلا
زاخۆ
هەڵەبجە
ڕانیە
سۆران
شەقڵاوە
کۆیە
ئاکرێ
ئامێدی
بەردەڕەش
شێخان
سێمێل
قەڵادزێ
چەمچەماڵ
کەلار
کفری
پێنجوێن
خانەقین
مەخموور
پیرمام
کۆیسنجاق
ڕەواندز
چۆمان
مێرگەسۆر
عێراق
کوردستان
هەرێم
ئەنکاوا
عەنکاوە
گولان
نەورۆز
برایەتی
ڕوناکی
ئازادی
باختیاری
زانکۆ
منارە
شارەوانی
خەبات
قوشتەپە
بێتواتا
شار
شارەکەم
شارۆچکە
گوند
پارێزگا
ناونیشان
گەڕەک
گەڕەکەکەم
شوێن
شوێنەکەم
نەخشە
شەقام
ڕێگا
ڕێگای
کۆلان
خانوو
خانووەکەم
ماڵ
ماڵەکەم
باڵەخانە
نهۆم
شوقە
ڤێلا
کۆمەڵگا
نزیک
بەرامبەر
پشت
بەردەم
لای
بینەرە
گەیاندن بۆ
بهێنە
اربيل
أربيل
هولير
السليمانية
السليمانيه
دهوك
بغداد
كركوك
البصرة
الموصل
النجف
كربلاء
الانبار
الأنبار
الناصرية
العمارة
الديوانية
الرمادي
الفلوجة
تكريت
سامراء
زاخو
حلبجة
عقرة
راوندوز
العراق
كردستان
اقليم
إقليم
مدينة
المدينة
مدينتي
محافظة
المحافظة
عنوان
العنوان
حي
الحي
حينا
منطقة
المنطقة
مجمع
المجمع
شارع
الشارع
طريق
الطريق
زقاق
جادة
ساحة
موقع
الموقع
خريطة
الخريطة
منزل
المنزل
بيتي
دار
عمارة
بناية
شقة
طابق
فيلا
قرب
بجانب
خلف
امام
أمام
مقابل
توصيل الى
توصيل إلى
اوصل الى
""".trimIndent().lines().map { it.trim() }.filter { it.isNotEmpty() }

private val accountWords = """
instagram
facebook
telegram
whatsapp
tiktok
snapchat
viber
username
account
my name
call me
ناوم
ناوی من
ئەکاونت
هەژمارم
واتساپ
واتساب
تێلێگرام
اینستاگرام
اسمي
حسابي
يوزر
""".trimIndent().lines().map { it.trim() }.filter { it.isNotEmpty() }
