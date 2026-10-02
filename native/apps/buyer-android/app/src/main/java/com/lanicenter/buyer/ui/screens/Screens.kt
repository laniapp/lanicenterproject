package com.lanicenter.buyer.ui.screens

import android.content.Intent
import android.net.Uri
import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import coil.compose.AsyncImage
import com.lanicenter.buyer.l10n.LaniL10n
import com.lanicenter.buyer.model.AppVertical
import com.lanicenter.buyer.network.ApiClient
import com.lanicenter.buyer.network.ApiException
import com.lanicenter.buyer.network.Buyer
import com.lanicenter.buyer.network.BuyerAddress
import com.lanicenter.buyer.network.Cart
import com.lanicenter.buyer.network.Category
import com.lanicenter.buyer.network.CheckoutRequest
import com.lanicenter.buyer.network.CompareToggleResult
import com.lanicenter.buyer.network.DiscoveryBanner
import com.lanicenter.buyer.network.DiscoveryData
import com.lanicenter.buyer.network.LoyaltyAccount
import com.lanicenter.buyer.network.LoyaltyEarnPreview
import com.lanicenter.buyer.network.OrderSummary
import com.lanicenter.buyer.network.PaymentInfo
import com.lanicenter.buyer.network.PaymentMethods
import com.lanicenter.buyer.network.Product
import com.lanicenter.buyer.network.ProductVariant
import com.lanicenter.buyer.network.Supplier
import com.lanicenter.buyer.network.SupplierDetail
import com.lanicenter.buyer.network.WishlistItem
import com.lanicenter.buyer.ui.chrome.LaniGlassConfirmDialog
import com.lanicenter.buyer.ui.chrome.LaniPrimaryButton
import com.lanicenter.buyer.ui.theme.LaniColors
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import java.text.NumberFormat
import java.util.Locale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.style.TextAlign

private fun tr(key: String, fallback: String): String = LaniL10n.t(key, fallback)

private fun paymentMethodLabel(id: String): String = when (id.uppercase()) {
    "COD" -> tr("payment_cod", "Cash on delivery")
    "FIB" -> tr("pay_fib", "FIB")
    "FASTPAY" -> tr("pay_fastpay", "FastPay")
    "ZAIN" -> tr("pay_zain", "ZainCash")
    "QI" -> tr("pay_qi", "SuperQi")
    "ASIAPAY" -> tr("pay_asiapay", "AsiaPay")
    else -> id
}

@Composable
fun HomeScreen(
    onProductClick: (String) -> Unit = {},
    onOpenSearch: () -> Unit = {},
    onOpenNotifications: () -> Unit = {},
    onOpenSuppliers: () -> Unit = {},
    onOpenSupplier: (String) -> Unit = {},
    onOpenAi: () -> Unit = {},
) {
    val context = LocalContext.current
    val api = rememberApi()
    var discovery by remember { mutableStateOf<DiscoveryData?>(null) }
    var products by remember { mutableStateOf<List<Product>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf<String?>(null) }
    var vertical by remember { mutableStateOf(AppVertical.load(context)) }

    LaunchedEffect(vertical) {
        loading = true
        error = null
        if (discovery == null) {
            runCatching { api.discovery() }
                .onSuccess { discovery = it }
                .onFailure { /* discovery optional — still load products */ }
        }
        runCatching { api.listProducts(page = 1, pageSize = 24, kind = vertical.apiKind) }
            .onSuccess { products = it }
            .onFailure {
                error = it.message ?: tr("products_load_error", "Could not load products.")
                products = emptyList()
            }
        loading = false
    }

    val d = discovery
    val banners = d?.materials.orEmpty().ifEmpty { d?.collections.orEmpty() }
    val cats = d?.categories.orEmpty()
    val deals = d?.deals.orEmpty().ifEmpty {
        (d?.featured.orEmpty() + d?.vip.orEmpty()).filter { it.discountPercent > 0 }.distinctBy { it.id }
    }
    val featured = d?.featured.orEmpty().ifEmpty { d?.vip.orEmpty() }
    val suppliers = d?.suppliers.orEmpty()
    val showDiscovery = vertical == AppVertical.Shop

    Column(modifier = Modifier.fillMaxSize().padding(horizontal = 16.dp, vertical = 12.dp)) {
        VerticalSwitcherRow(
            value = vertical,
            onChanged = {
                vertical = it
                AppVertical.save(context, it)
            },
        )
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Row(
                modifier = Modifier
                    .weight(1f)
                    .clip(RoundedCornerShape(16.dp))
                    .background(LaniColors.surface)
                    .border(1.dp, LaniColors.Ocean.copy(alpha = 0.2f), RoundedCornerShape(16.dp))
                    .clickable(onClick = onOpenSearch)
                    .padding(horizontal = 12.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Icon(Icons.Filled.Search, contentDescription = null, tint = LaniColors.Ocean)
                Text(
                    tr("search_hint_products", "Search for products, brands…"),
                    color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.55f),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            IconButton(onClick = onOpenNotifications) {
                Icon(
                    Icons.Filled.Notifications,
                    contentDescription = tr("notifications", "Notifications"),
                    tint = LaniColors.Ocean,
                )
            }
        }
        if (vertical != AppVertical.Shop) {
            ClassifiedHomeShell(
                vertical = vertical,
                onBackToShop = {
                    vertical = AppVertical.Shop
                    AppVertical.save(context, AppVertical.Shop)
                },
                onBrowseCatalog = onOpenSearch,
            )
            Spacer(modifier = Modifier.height(8.dp))
        }
        Spacer(modifier = Modifier.height(8.dp))
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(12.dp))
                .border(1.dp, LaniColors.Ocean.copy(alpha = 0.35f), RoundedCornerShape(12.dp))
                .clickable(onClick = onOpenAi)
                .padding(horizontal = 12.dp, vertical = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                tr("ai_assistant_title", "AI Assistant"),
                color = LaniColors.Ocean,
                fontWeight = FontWeight.SemiBold,
            )
        }
        Spacer(modifier = Modifier.height(12.dp))
        when {
            loading -> CenterLoading()
            error != null && products.isEmpty() && d == null -> Text(error!!, color = MaterialTheme.colorScheme.error)
            else -> LazyVerticalGrid(
                columns = GridCells.Fixed(2),
                modifier = Modifier.fillMaxSize(),
                contentPadding = PaddingValues(bottom = 16.dp),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                if (showDiscovery && banners.isNotEmpty()) {
                    item(span = { GridItemSpan(2) }) {
                        HomeRailTitle(tr("section_banners", "Highlights"))
                    }
                    item(span = { GridItemSpan(2) }) {
                        BannerRail(banners)
                    }
                }
                if (showDiscovery && cats.isNotEmpty()) {
                    item(span = { GridItemSpan(2) }) {
                        HomeRailTitle(tr("categories", "Categories"))
                    }
                    item(span = { GridItemSpan(2) }) {
                        CategoryRail(cats)
                    }
                }
                if (showDiscovery && deals.isNotEmpty()) {
                    item(span = { GridItemSpan(2) }) {
                        HomeRailTitle(tr("deals_title", "Deals"))
                    }
                    item(span = { GridItemSpan(2) }) {
                        ProductRail(deals, onProductClick)
                    }
                }
                if (showDiscovery && featured.isNotEmpty()) {
                    item(span = { GridItemSpan(2) }) {
                        HomeRailTitle(tr("section_featured", "Featured"))
                    }
                    item(span = { GridItemSpan(2) }) {
                        ProductRail(featured, onProductClick)
                    }
                }
                if (showDiscovery && suppliers.isNotEmpty()) {
                    item(span = { GridItemSpan(2) }) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            HomeRailTitle(tr("suppliers", "Suppliers"))
                            TextButton(onClick = onOpenSuppliers) {
                                Text(tr("see_all", "See all"), color = LaniColors.Ocean)
                            }
                        }
                    }
                    item(span = { GridItemSpan(2) }) {
                        SupplierRail(suppliers, onOpenSupplier)
                    }
                }
                item(span = { GridItemSpan(2) }) {
                    HomeRailTitle(tr("products", "Products"))
                }
                if (products.isEmpty()) {
                    item(span = { GridItemSpan(2) }) {
                        Text(error ?: tr("no_products_match", "No products match your filters."))
                    }
                } else {
                    items(products, key = { it.id }) { product ->
                        ProductCard(product) { onProductClick(product.id) }
                    }
                }
            }
        }
    }
}

@Composable
private fun ClassifiedHomeShell(
    vertical: AppVertical,
    onBackToShop: () -> Unit,
    onBrowseCatalog: () -> Unit,
) {
    val context = LocalContext.current
    var showSellPrompt by remember { mutableStateOf(false) }
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(vertical.wash)
            .padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(18.dp))
                .background(vertical.accent)
                .clickable { showSellPrompt = true }
                .padding(horizontal = 16.dp, vertical = 22.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    tr(vertical.labelKey, vertical.labelFallback),
                    color = Color.White,
                    fontWeight = FontWeight.Black,
                    style = MaterialTheme.typography.titleMedium,
                )
                if (vertical.bannerFallback.isNotEmpty()) {
                    Spacer(modifier = Modifier.height(6.dp))
                    Text(
                        tr(vertical.bannerKey, vertical.bannerFallback),
                        color = Color.White.copy(alpha = 0.95f),
                        fontWeight = FontWeight.Bold,
                        style = MaterialTheme.typography.bodyMedium,
                    )
                }
                Spacer(modifier = Modifier.height(12.dp))
                Row(
                    modifier = Modifier
                        .clip(RoundedCornerShape(999.dp))
                        .background(Color.White)
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Icon(Icons.Filled.Add, contentDescription = null, tint = vertical.accent, modifier = Modifier.size(16.dp))
                    Text(
                        tr("vertical_start_selling", "Get started"),
                        color = vertical.accent,
                        fontWeight = FontWeight.ExtraBold,
                        style = MaterialTheme.typography.labelMedium,
                    )
                }
            }
            Icon(
                vertical.systemIcon,
                contentDescription = null,
                tint = Color.White.copy(alpha = 0.35f),
                modifier = Modifier.size(56.dp),
            )
        }
        Text(
            tr(
                "vertical_shell_soon",
                "This section is coming soon — browse the Lani catalog for now.",
            ),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f),
        )
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Button(
                onClick = onBackToShop,
                modifier = Modifier.weight(1f).height(48.dp),
                shape = RoundedCornerShape(14.dp),
                colors = ButtonDefaults.buttonColors(containerColor = vertical.accent),
            ) {
                Text(tr("vertical_back_shop", "Back to shop"))
            }
            OutlinedButton(
                onClick = onBrowseCatalog,
                modifier = Modifier.weight(1f).height(48.dp),
                shape = RoundedCornerShape(14.dp),
                colors = ButtonDefaults.outlinedButtonColors(contentColor = vertical.accent),
            ) {
                Text(tr("browse_products", "Browse products"))
            }
        }
    }
    if (showSellPrompt) {
        AlertDialog(
            onDismissRequest = { showSellPrompt = false },
            title = { Text(tr("onboarding_supplier_title", "Sell on Lani Center")) },
            text = {
                Text(
                    tr(
                        "onboarding_supplier_body",
                        "Apply to become a supplier and reach retail and wholesale buyers.",
                    ),
                )
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        showSellPrompt = false
                        runCatching {
                            context.startActivity(
                                Intent(Intent.ACTION_VIEW, Uri.parse("https://lanicenter.com")),
                            )
                        }
                    },
                ) {
                    Text(tr("onboarding_supplier_cta", "Apply as a supplier"))
                }
            },
            dismissButton = {
                TextButton(onClick = { showSellPrompt = false }) {
                    Text(tr("cancel", "Cancel"))
                }
            },
        )
    }
}

@Composable
private fun VerticalSwitcherRow(
    value: AppVertical,
    onChanged: (AppVertical) -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 8.dp, bottom = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        AppVertical.entries.forEach { v ->
            val selected = value == v
            Box(
                modifier = Modifier
                    .weight(1f)
                    .height(44.dp)
                    .clip(RoundedCornerShape(14.dp))
                    .background(if (selected) v.accent else Color.White)
                    .border(
                        width = if (selected) 0.dp else 1.dp,
                        color = if (selected) Color.Transparent else Color.Black.copy(alpha = 0.12f),
                        shape = RoundedCornerShape(14.dp),
                    )
                    .clickable {
                        if (!selected) onChanged(v)
                    }
                    .padding(horizontal = 4.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    tr(v.labelKey, v.labelFallback),
                    color = if (selected) Color.White else v.accent,
                    fontWeight = FontWeight.ExtraBold,
                    style = MaterialTheme.typography.labelSmall,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    textAlign = TextAlign.Center,
                )
            }
        }
    }
}

@Composable
private fun HomeRailTitle(title: String) {
    Text(
        title,
        style = MaterialTheme.typography.titleMedium,
        fontWeight = FontWeight.SemiBold,
        color = LaniColors.Ocean,
        modifier = Modifier.padding(top = 4.dp, bottom = 2.dp),
    )
}

@Composable
private fun BannerRail(banners: List<DiscoveryBanner>) {
    LazyRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        items(banners, key = { it.id }) { b ->
            Column(
                modifier = Modifier
                    .width(220.dp)
                    .clip(RoundedCornerShape(14.dp))
                    .background(LaniColors.OceanSoft)
                    .padding(8.dp),
            ) {
                ProductThumb(b.image, Modifier.fillMaxWidth().height(100.dp))
                Spacer(Modifier.height(6.dp))
                Text(b.title, maxLines = 2, overflow = TextOverflow.Ellipsis, fontWeight = FontWeight.Medium)
                b.subtitle?.let {
                    Text(it, maxLines = 1, overflow = TextOverflow.Ellipsis, style = MaterialTheme.typography.bodySmall)
                }
            }
        }
    }
}

@Composable
private fun CategoryRail(categories: List<Category>) {
    LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        items(categories, key = { it.id }) { cat ->
            Column(
                modifier = Modifier
                    .width(96.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(LaniColors.OceanSoft)
                    .padding(8.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                ProductThumb(cat.image, Modifier.size(56.dp))
                Spacer(Modifier.height(6.dp))
                Text(cat.name, maxLines = 2, overflow = TextOverflow.Ellipsis, style = MaterialTheme.typography.bodySmall)
            }
        }
    }
}

@Composable
private fun SupplierRail(
    suppliers: List<DiscoveryBanner>,
    onOpenSupplier: (String) -> Unit,
) {
    LazyRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        items(suppliers.take(8), key = { it.id }) { s ->
            Column(
                modifier = Modifier
                    .width(120.dp)
                    .clip(RoundedCornerShape(14.dp))
                    .background(LaniColors.OceanSoft)
                    .clickable(enabled = s.id.isNotBlank()) { onOpenSupplier(s.id) }
                    .padding(10.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                ProductThumb(s.image, Modifier.size(64.dp))
                Spacer(Modifier.height(6.dp))
                Text(s.title, maxLines = 2, overflow = TextOverflow.Ellipsis, fontWeight = FontWeight.Medium)
                s.subtitle?.let {
                    Text(it, maxLines = 1, overflow = TextOverflow.Ellipsis, style = MaterialTheme.typography.bodySmall)
                }
            }
        }
    }
}

@Composable
private fun ProductRail(products: List<Product>, onProductClick: (String) -> Unit) {
    LazyRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        items(products, key = { it.id }) { p ->
            Column(
                modifier = Modifier
                    .width(148.dp)
                    .clip(RoundedCornerShape(14.dp))
                    .background(LaniColors.OceanSoft)
                    .clickable { onProductClick(p.id) }
                    .padding(8.dp),
            ) {
                ProductThumb(p.image, Modifier.fillMaxWidth().aspectRatio(1f))
                Spacer(Modifier.height(6.dp))
                Text(p.name, maxLines = 2, overflow = TextOverflow.Ellipsis, style = MaterialTheme.typography.titleSmall)
                Text("${formatMoney(p.price)} ${p.priceUnit}", color = LaniColors.Ocean)
            }
        }
    }
}

@Composable
fun SearchScreen(
    onBack: () -> Unit,
    onProductClick: (String) -> Unit,
) {
    val api = rememberApi()
    val scope = rememberCoroutineScope()
    val keyboard = LocalSoftwareKeyboardController.current
    var query by remember { mutableStateOf("") }
    var products by remember { mutableStateOf<List<Product>>(emptyList()) }
    var loading by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var searched by remember { mutableStateOf(false) }

    fun runSearch() {
        val q = query.trim()
        if (q.isBlank()) return
        keyboard?.hide()
        scope.launch {
            loading = true
            error = null
            searched = true
            runCatching { api.listProducts(page = 1, pageSize = 24, query = q) }
                .onSuccess { products = it }
                .onFailure { error = it.message }
            loading = false
        }
    }

    Column(modifier = Modifier.fillMaxSize().padding(16.dp)) {
        TextButton(onClick = onBack) { Text(tr("back", "Back")) }
        Text(tr("search_page_title", "Search"), style = MaterialTheme.typography.headlineMedium, color = LaniColors.Ocean)
        Spacer(Modifier.height(8.dp))
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            OutlinedTextField(
                value = query,
                onValueChange = { query = it },
                modifier = Modifier.weight(1f),
                placeholder = { Text(tr("search_hint_products", "Search for products, brands…")) },
                singleLine = true,
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                keyboardActions = KeyboardActions(onSearch = { runSearch() }),
            )
            Button(
                onClick = { runSearch() },
                enabled = query.isNotBlank() && !loading,
                colors = ButtonDefaults.buttonColors(containerColor = LaniColors.Ocean),
            ) {
                Text(tr("search", "Search"))
            }
        }
        Spacer(Modifier.height(12.dp))
        when {
            loading -> CenterLoading()
            error != null -> Text(error!!, color = MaterialTheme.colorScheme.error)
            !searched -> Text(tr("search_page_hint", "Search products, brands, or product codes with fast matching"))
            else -> ProductGridState(
                loading = false,
                error = null,
                products = products,
                onProductClick = onProductClick,
                modifier = Modifier.fillMaxSize(),
            )
        }
    }
}

@Composable
fun CategoriesScreen(onProductClick: (String) -> Unit = {}) {
    val api = rememberApi()
    var categories by remember { mutableStateOf<List<Category>>(emptyList()) }
    var selectedId by remember { mutableStateOf<String?>(null) }
    var products by remember { mutableStateOf<List<Product>>(emptyList()) }
    var loadingCats by remember { mutableStateOf(true) }
    var loadingProducts by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(Unit) {
        loadingCats = true
        runCatching { api.listCategories() }
            .onSuccess { categories = it }
            .onFailure { error = it.message }
        loadingCats = false
    }

    LaunchedEffect(selectedId) {
        val id = selectedId ?: return@LaunchedEffect
        loadingProducts = true
        error = null
        runCatching { api.listProducts(page = 1, pageSize = 24, categoryId = id) }
            .onSuccess { products = it }
            .onFailure { error = it.message }
        loadingProducts = false
    }

    Column(modifier = Modifier.fillMaxSize().padding(16.dp)) {
        Text(tr("categories", "Categories"), style = MaterialTheme.typography.headlineMedium, color = LaniColors.Ocean)
        Spacer(Modifier.height(8.dp))
        when {
            loadingCats -> CenterLoading()
            selectedId == null -> {
                if (error != null) Text(error!!, color = MaterialTheme.colorScheme.error)
                LazyColumn(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    items(categories, key = { it.id }) { cat ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .clickable { selectedId = cat.id }
                                .padding(horizontal = 12.dp, vertical = 14.dp),
                            horizontalArrangement = Arrangement.SpaceBetween,
                        ) {
                            Text(
                                cat.name,
                                style = MaterialTheme.typography.titleMedium,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f),
                            )
                            Text("L${cat.level}", color = LaniColors.Ocean)
                        }
                        HorizontalDivider()
                    }
                }
            }
            else -> {
                TextButton(onClick = {
                    selectedId = null
                    products = emptyList()
                }) {
                    Text("${tr("all", "All")} ${tr("categories", "Categories")}")
                }
                Spacer(Modifier.height(8.dp))
                ProductGridState(
                    loading = loadingProducts,
                    error = error,
                    products = products,
                    onProductClick = onProductClick,
                    modifier = Modifier.fillMaxSize(),
                )
            }
        }
    }
}

@Composable
fun DealsScreen(onProductClick: (String) -> Unit = {}) {
    val api = rememberApi()
    var products by remember { mutableStateOf<List<Product>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(Unit) {
        loading = true
        runCatching { api.listProducts(page = 1, pageSize = 24, discounts = true) }
            .onSuccess { products = it }
            .onFailure { error = it.message }
        loading = false
    }

    Column(modifier = Modifier.fillMaxSize().padding(16.dp)) {
        Text(tr("deals_title", "Deals"), style = MaterialTheme.typography.headlineMedium, color = LaniColors.Ocean)
        Text(tr("deals_promo_strip", "Limited-time offers on real catalog items"), style = MaterialTheme.typography.bodyMedium)
        Spacer(Modifier.height(12.dp))
        ProductGridState(
            loading = loading,
            error = error,
            products = products,
            onProductClick = onProductClick,
            modifier = Modifier.fillMaxSize(),
        )
    }
}

@Composable
fun CartScreen(
    onCheckout: () -> Unit = {},
    onBrowse: () -> Unit = {},
) {
    val api = rememberApi()
    val scope = rememberCoroutineScope()
    var cart by remember { mutableStateOf<Cart?>(null) }
    var loading by remember { mutableStateOf(true) }
    var needsLogin by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var showAuth by remember { mutableStateOf(false) }
    var busyId by remember { mutableStateOf<String?>(null) }

    fun reload() {
        scope.launch {
            loading = true
            needsLogin = false
            error = null
            runCatching { api.cart() }
                .onSuccess { cart = it }
                .onFailure { e ->
                    if (e is ApiException && e.code == 401) {
                        needsLogin = true
                        cart = null
                    } else {
                        error = e.message
                    }
                }
            loading = false
        }
    }

    LaunchedEffect(Unit) { reload() }

    if (showAuth) {
        AuthBottomSheet(
            reason = tr("auth_checkout", "Sign in to sync your cart and checkout"),
            onDismiss = { showAuth = false },
            onAuthed = {
                showAuth = false
                reload()
            },
        )
    }

    Column(modifier = Modifier.fillMaxSize().padding(16.dp)) {
        Text(
            tr("shopping_cart_title", "Shopping cart"),
            style = MaterialTheme.typography.headlineMedium,
            color = LaniColors.primary,
        )
        Spacer(Modifier.height(12.dp))
        when {
            loading -> CenterLoading()
            needsLogin -> Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(
                    tr("profile_guest_hint", "Sign in to sync orders and wishlist"),
                    style = MaterialTheme.typography.bodyLarge,
                )
                LaniPrimaryButton(
                    label = tr("sign_in", "Sign in"),
                    onClick = { showAuth = true },
                )
            }
            error != null -> Text(error!!, color = MaterialTheme.colorScheme.error)
            cart == null || cart!!.items.isEmpty() -> Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(tr("cart_empty", "Your cart is empty"))
                LaniPrimaryButton(
                    label = tr("browse_products", "Browse products"),
                    onClick = onBrowse,
                )
            }
            else -> {
                val groups = cart!!.items.groupBy { it.sellerName ?: tr("sold_by_unknown", "Seller") }
                Text(
                    "${tr("items_count", "{count} items").replace("{count}", "${cart!!.itemCount}")} · ${formatMoney(cart!!.subtotal)} ${cart!!.currency}",
                    style = MaterialTheme.typography.titleMedium,
                )
                Spacer(Modifier.height(8.dp))
                LazyColumn(
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    groups.forEach { (seller, lines) ->
                        item {
                            Text(
                                tr("sold_by", "Sold by {name}").replace("{name}", seller),
                                fontWeight = FontWeight.SemiBold,
                                color = LaniColors.primary,
                            )
                        }
                        items(lines, key = { it.id }) { line ->
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(12.dp))
                                    .background(LaniColors.primarySoft)
                                    .padding(12.dp),
                                horizontalArrangement = Arrangement.spacedBy(12.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                ProductThumb(line.productImage, Modifier.size(56.dp))
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(
                                        line.productName ?: line.productId,
                                        maxLines = 2,
                                        overflow = TextOverflow.Ellipsis,
                                        fontWeight = FontWeight.Medium,
                                    )
                                    Text("${formatMoney(line.lineTotal)} ${tr("currency_iqd", "IQD")}")
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        IconButton(
                                            enabled = busyId == null,
                                            onClick = {
                                                scope.launch {
                                                    busyId = line.id
                                                    val next = (line.quantity - 1).coerceAtLeast(0)
                                                    runCatching {
                                                        api.upsertCart(
                                                            productId = line.productId,
                                                            quantity = next,
                                                            variantId = line.variantId,
                                                        )
                                                    }.onSuccess { cart = it }
                                                        .onFailure { error = it.message }
                                                    busyId = null
                                                }
                                            },
                                        ) {
                                            Icon(Icons.Filled.Remove, contentDescription = null, tint = LaniColors.primary)
                                        }
                                        Text("${line.quantity}", fontWeight = FontWeight.SemiBold)
                                        IconButton(
                                            enabled = busyId == null,
                                            onClick = {
                                                scope.launch {
                                                    busyId = line.id
                                                    runCatching {
                                                        api.upsertCart(
                                                            productId = line.productId,
                                                            quantity = line.quantity + 1,
                                                            variantId = line.variantId,
                                                        )
                                                    }.onSuccess { cart = it }
                                                        .onFailure { error = it.message }
                                                    busyId = null
                                                }
                                            },
                                        ) {
                                            Icon(Icons.Filled.Add, contentDescription = null, tint = LaniColors.primary)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                Spacer(modifier = Modifier.height(12.dp))
                Text(
                    "${tr("subtotal", "Subtotal")} ${formatMoney(cart!!.subtotal)} ${cart!!.currency}",
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.Bold,
                )
                Spacer(modifier = Modifier.height(8.dp))
                LaniPrimaryButton(
                    label = tr("checkout_complete", "Checkout"),
                    onClick = onCheckout,
                )
            }
        }
    }
}

@Composable
fun CheckoutScreen(onBack: () -> Unit, onDone: () -> Unit = onBack) {
    val api = rememberApi()
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var step by remember { mutableIntStateOf(0) } // 0 address, 1 summary, 2 payment
    var addresses by remember { mutableStateOf<List<BuyerAddress>>(emptyList()) }
    var cart by remember { mutableStateOf<Cart?>(null) }
    var loading by remember { mutableStateOf(true) }
    var needsLogin by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var submitting by remember { mutableStateOf(false) }
    var showAuth by remember { mutableStateOf(false) }
    var paymentOptions by remember { mutableStateOf(PaymentMethods.WALLET) }

    var customerName by remember { mutableStateOf("") }
    var phone by remember { mutableStateOf("") }
    var governorate by remember { mutableStateOf("") }
    var district by remember { mutableStateOf("") }
    var landmark by remember { mutableStateOf("") }
    var selectedAddressId by remember { mutableStateOf<String?>(null) }
    var paymentMethod by remember { mutableStateOf("FIB") }
    var couponCode by remember { mutableStateOf("") }

    var pendingOrderId by remember { mutableStateOf<String?>(null) }
    var pendingPayment by remember { mutableStateOf<PaymentInfo?>(null) }
    var pendingStatusLabel by remember { mutableStateOf("PENDING") }
    var pollJob by remember { mutableStateOf<Job?>(null) }

    fun applyAddress(a: BuyerAddress) {
        selectedAddressId = a.id
        customerName = a.fullName
        phone = a.phone
        governorate = a.governorate
        district = a.district
        landmark = a.landmark
    }

    fun reloadCheckout() {
        scope.launch {
            loading = true
            needsLogin = false
            error = null
            if (api.accessToken.isNullOrBlank()) {
                needsLogin = true
                loading = false
                return@launch
            }
            val cartResult = runCatching { api.cart() }
            val addrResult = runCatching { api.listAddresses() }
            val methodsResult = runCatching { api.listPaymentMethods() }
            cartResult
                .onSuccess { cart = it }
                .onFailure { e ->
                    if (e is ApiException && e.code == 401) needsLogin = true else error = e.message
                }
            addrResult
                .onSuccess { list ->
                    addresses = list
                    list.firstOrNull { it.isDefault }?.let { applyAddress(it) }
                        ?: list.firstOrNull()?.let { applyAddress(it) }
                }
                .onFailure { e ->
                    if (e is ApiException && e.code == 401) needsLogin = true
                }
            methodsResult.onSuccess { list ->
                val wallets = list.filter { !it.id.equals("COD", ignoreCase = true) }
                if (wallets.isNotEmpty()) {
                    paymentOptions = wallets
                    if (wallets.none { it.id.equals(paymentMethod, ignoreCase = true) }) {
                        paymentMethod = wallets.first().id
                    }
                }
            }
            loading = false
        }
    }

    LaunchedEffect(Unit) { reloadCheckout() }

    if (showAuth) {
        AuthBottomSheet(
            reason = tr("auth_checkout", "Sign in to complete checkout"),
            onDismiss = { showAuth = false },
            onAuthed = {
                showAuth = false
                reloadCheckout()
            },
        )
    }

    DisposableEffect(Unit) {
        onDispose { pollJob?.cancel() }
    }

    fun toast(msg: String) {
        Toast.makeText(context, msg, Toast.LENGTH_LONG).show()
    }

    fun dismissPending() {
        pollJob?.cancel()
        pollJob = null
        pendingOrderId = null
        pendingPayment = null
        pendingStatusLabel = "PENDING"
    }

    fun startPaymentPoll(orderId: String, seed: PaymentInfo?) {
        pollJob?.cancel()
        pendingOrderId = orderId
        pendingPayment = seed
        pendingStatusLabel = "PENDING"
        pollJob = scope.launch {
            while (isActive) {
                val status = runCatching { api.paymentStatus(orderId) }.getOrNull()
                if (status != null) {
                    pendingStatusLabel = status.paymentStatus
                    if (status.payment != null) pendingPayment = status.payment
                    when (status.paymentStatus.uppercase()) {
                        "PAID" -> {
                            dismissPending()
                            toast(tr("payment_success", "Payment confirmed. Thank you!"))
                            onDone()
                            return@launch
                        }
                        "FAILED", "CANCELLED" -> {
                            val label = status.paymentStatus.uppercase()
                            dismissPending()
                            toast(tr("payment_status_label", "Status: {status}").replace("{status}", label))
                            return@launch
                        }
                    }
                }
                delay(3_000)
            }
        }
    }

    fun placeOrder() {
        scope.launch {
            submitting = true
            val selectedAddr = addresses.firstOrNull { it.id == selectedAddressId }
            runCatching {
                api.checkout(
                    CheckoutRequest(
                        customerName = customerName.trim(),
                        phone = phone.trim(),
                        governorate = governorate.trim(),
                        district = district.trim(),
                        landmark = landmark.trim(),
                        paymentMethod = paymentMethod,
                        latitude = selectedAddr?.latitude,
                        longitude = selectedAddr?.longitude,
                        couponCode = couponCode.trim().ifBlank { null },
                        qiInAppCard = paymentMethod.equals("QI", ignoreCase = true),
                        clientChannel = "app",
                    ),
                )
            }.onSuccess { result ->
                val method = (result.paymentMethod ?: paymentMethod).uppercase()
                val payStatus = (result.paymentStatus ?: "").uppercase()
                val immediateOk = method == "COD" ||
                    payStatus == "PAID" ||
                    payStatus == "NOT_REQUIRED"
                if (immediateOk || result.orderId.isNullOrBlank()) {
                    val idPart = result.orderId?.let {
                        " " + tr("order_id", "Order {id}").replace("{id}", it)
                    }.orEmpty()
                    toast(tr("order_placed", "Order placed") + ".$idPart")
                    onDone()
                } else {
                    startPaymentPoll(result.orderId!!, result.payment)
                }
            }.onFailure { e ->
                toast(e.message ?: tr("err_generic", "Something went wrong. Try again."))
            }
            submitting = false
        }
    }

    if (pendingOrderId != null) {
        val code = pendingPayment?.readableCode
        val link = pendingPayment?.deepLink
        AlertDialog(
            onDismissRequest = { dismissPending() },
            title = { Text(tr("payment_status_pending", "Payment pending"), color = LaniColors.Ocean) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(tr("order_id", "Order {id}").replace("{id}", pendingOrderId.orEmpty()))
                    Text(
                        tr("payment_status_label", "Status: {status}").replace("{status}", pendingStatusLabel),
                        color = LaniColors.Ocean,
                        fontWeight = FontWeight.Medium,
                    )
                    if (!code.isNullOrBlank()) {
                        Text(tr("payment_code_label", "Payment code"), fontWeight = FontWeight.Medium)
                        Text(code, style = MaterialTheme.typography.titleMedium)
                    }
                    if (!link.isNullOrBlank()) {
                        Button(
                            onClick = {
                                runCatching {
                                    context.startActivity(
                                        Intent(Intent.ACTION_VIEW, Uri.parse(link)),
                                    )
                                }.onFailure {
                                    toast(tr("err_map_open", "Couldn't open maps."))
                                }
                            },
                            colors = ButtonDefaults.buttonColors(containerColor = LaniColors.Ocean),
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Text(tr("open_wallet_app", "Open wallet / bank app"))
                        }
                    }
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        CircularProgressIndicator(
                            modifier = Modifier.size(18.dp),
                            color = LaniColors.Ocean,
                            strokeWidth = 2.dp,
                        )
                        Text(
                            tr("payment_poll_retry", "Still checking payment…"),
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                }
            },
            confirmButton = {
                TextButton(onClick = { dismissPending() }) {
                    Text(tr("cancel", "Cancel"))
                }
            },
        )
    }

    Column(modifier = Modifier.fillMaxSize().padding(16.dp)) {
        TextButton(onClick = onBack) { Text(tr("back", "Back")) }
        Text(tr("checkout_title", "Checkout"), style = MaterialTheme.typography.headlineMedium, color = LaniColors.Ocean)
        Text(
            when (step) {
                0 -> "1 · ${tr("checkout_step_address", "Address")}"
                1 -> "2 · ${tr("checkout_step_summary", "Summary")}"
                else -> "3 · ${tr("checkout_step_payment", "Payment")}"
            },
            style = MaterialTheme.typography.titleMedium,
            color = LaniColors.Ocean,
        )
        Spacer(Modifier.height(12.dp))

        when {
            loading -> CenterLoading()
            needsLogin -> Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(tr("auth_checkout", "Sign in to complete checkout"))
                LaniPrimaryButton(
                    label = tr("sign_in", "Sign in"),
                    onClick = { showAuth = true },
                )
            }
            error != null -> Text(error!!, color = MaterialTheme.colorScheme.error)
            cart == null || cart!!.items.isEmpty() -> Text(tr("cart_empty", "Your cart is empty"))
            else -> {
                when (step) {
                    0 -> Column(
                        modifier = Modifier
                            .weight(1f)
                            .verticalScroll(rememberScrollState()),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        if (addresses.isNotEmpty()) {
                            Text(tr("saved_addresses", "Saved addresses"), fontWeight = FontWeight.Medium)
                            addresses.forEach { a ->
                                val selected = a.id == selectedAddressId
                                Column(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(12.dp))
                                        .border(
                                            width = if (selected) 2.dp else 1.dp,
                                            color = if (selected) LaniColors.Ocean else LaniColors.Ocean.copy(alpha = 0.3f),
                                            shape = RoundedCornerShape(12.dp),
                                        )
                                        .clickable { applyAddress(a) }
                                        .padding(12.dp),
                                ) {
                                    Text(a.fullName, fontWeight = FontWeight.Medium)
                                    Text("${a.governorate} · ${a.district}")
                                    Text(a.landmark, maxLines = 2, overflow = TextOverflow.Ellipsis)
                                    if (a.isDefault) Text(tr("set_default_address", "Default address"), color = LaniColors.Ocean)
                                }
                            }
                            HorizontalDivider()
                            Text(tr("edit_address", "Edit address"), fontWeight = FontWeight.Medium)
                        }
                        OutlinedTextField(
                            value = customerName,
                            onValueChange = { customerName = it },
                            label = { Text(tr("full_name", "Full name")) },
                            modifier = Modifier.fillMaxWidth(),
                            singleLine = true,
                        )
                        OutlinedTextField(
                            value = phone,
                            onValueChange = { phone = it },
                            label = { Text(tr("phone", "Phone")) },
                            modifier = Modifier.fillMaxWidth(),
                            singleLine = true,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Phone),
                        )
                        OutlinedTextField(
                            value = governorate,
                            onValueChange = { governorate = it },
                            label = { Text(tr("governorate", "Governorate")) },
                            modifier = Modifier.fillMaxWidth(),
                            singleLine = true,
                        )
                        OutlinedTextField(
                            value = district,
                            onValueChange = { district = it },
                            label = { Text(tr("district", "District")) },
                            modifier = Modifier.fillMaxWidth(),
                            singleLine = true,
                        )
                        OutlinedTextField(
                            value = landmark,
                            onValueChange = { landmark = it },
                            label = { Text(tr("landmark", "Landmark / address notes")) },
                            modifier = Modifier.fillMaxWidth(),
                        )
                    }
                    1 -> Column(
                        modifier = Modifier
                            .weight(1f)
                            .verticalScroll(rememberScrollState()),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        Text(tr("shipping_address", "Shipping address"), fontWeight = FontWeight.Medium)
                        Text(customerName)
                        Text(phone)
                        Text("$governorate · $district")
                        Text(landmark)
                        HorizontalDivider()
                        Text(tr("order_items", "Order items"), fontWeight = FontWeight.Medium)
                        cart!!.items.forEach { line ->
                            Text("${line.productName ?: line.productId} ×${line.quantity}")
                        }
                        Text(
                            "${tr("subtotal", "Subtotal")} ${formatMoney(cart!!.subtotal)} ${cart!!.currency}",
                            style = MaterialTheme.typography.titleMedium,
                            color = LaniColors.Ocean,
                        )
                    }
                    else -> Column(
                        modifier = Modifier
                            .weight(1f)
                            .verticalScroll(rememberScrollState()),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        Text(tr("payment_method", "Payment method"), fontWeight = FontWeight.Medium)
                        paymentOptions.forEach { opt ->
                            val selected = paymentMethod.equals(opt.id, ignoreCase = true)
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(12.dp))
                                    .background(if (selected) LaniColors.OceanSoft else MaterialTheme.colorScheme.surface)
                                    .border(
                                        width = if (selected) 2.dp else 1.dp,
                                        color = if (selected) LaniColors.Ocean else LaniColors.Ocean.copy(alpha = 0.25f),
                                        shape = RoundedCornerShape(12.dp),
                                    )
                                    .clickable { paymentMethod = opt.id }
                                    .padding(14.dp),
                                horizontalArrangement = Arrangement.SpaceBetween,
                            ) {
                                Text(
                                    paymentMethodLabel(opt.id),
                                    fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                                )
                                if (selected) Text(tr("selected_option", "Selected"), color = LaniColors.Ocean)
                            }
                        }
                        OutlinedTextField(
                            value = couponCode,
                            onValueChange = { couponCode = it },
                            label = { Text(tr("coupon_code", "Coupon code (optional)")) },
                            modifier = Modifier.fillMaxWidth(),
                            singleLine = true,
                        )
                        Text(
                            tr("payment_wallet_desc", "Pay in the wallet/bank app. Order confirms after the server verifies payment."),
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                }

                Spacer(Modifier.height(12.dp))
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    if (step > 0) {
                        TextButton(onClick = { step -= 1 }, modifier = Modifier.weight(1f)) {
                            Text(tr("checkout_back", "Back"))
                        }
                    }
                    val canAdvanceAddress = customerName.isNotBlank() &&
                        phone.isNotBlank() &&
                        governorate.isNotBlank() &&
                        district.isNotBlank() &&
                        landmark.isNotBlank()
                    LaniPrimaryButton(
                        label = when {
                            submitting -> tr("please_wait", "Please wait…")
                            step < 2 -> tr("continue", "Continue")
                            else -> tr("place_order", "Place order")
                        },
                        onClick = {
                            when (step) {
                                0 -> if (canAdvanceAddress) step = 1 else toast(tr("required", "Required"))
                                1 -> step = 2
                                else -> placeOrder()
                            }
                        },
                        enabled = !submitting && pendingOrderId == null && (step > 0 || canAdvanceAddress),
                        modifier = Modifier.weight(1f),
                    )
                }
            }
        }
    }
}

@Composable
fun WishlistScreen(
    onBack: () -> Unit,
    onProductClick: (String) -> Unit,
) {
    val api = rememberApi()
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    var items by remember { mutableStateOf<List<WishlistItem>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var needsLogin by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }

    fun reload() {
        scope.launch {
            loading = true
            needsLogin = false
            error = null
            runCatching { api.wishlist() }
                .onSuccess { items = it }
                .onFailure { e ->
                    if (e is ApiException && e.code == 401) {
                        needsLogin = true
                        items = emptyList()
                    } else {
                        error = e.message
                    }
                }
            loading = false
        }
    }

    LaunchedEffect(Unit) { reload() }

    Column(modifier = Modifier.fillMaxSize().padding(16.dp)) {
        TextButton(onClick = onBack) { Text(tr("back", "Back")) }
        Text(tr("wishlist_title", "Wishlist"), style = MaterialTheme.typography.headlineMedium, color = LaniColors.Ocean)
        Spacer(Modifier.height(12.dp))
        when {
            loading -> CenterLoading()
            needsLogin -> Text(tr("auth_wishlist", "Sign in to save wishlist items"))
            error != null -> Text(error!!, color = MaterialTheme.colorScheme.error)
            items.isEmpty() -> Text(tr("wishlist_empty", "No saved items yet.\nTap the heart on a product to save it here."))
            else -> LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                items(items, key = { it.id }) { row ->
                    val p = row.product
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .background(LaniColors.OceanSoft)
                            .clickable {
                                val id = p?.id ?: row.productId
                                if (id.isNotBlank()) onProductClick(id)
                            }
                            .padding(12.dp),
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        ProductThumb(p?.image, Modifier.size(64.dp))
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                p?.name ?: row.productId,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                                fontWeight = FontWeight.Medium,
                            )
                            if (p != null) {
                                Text("${formatMoney(p.price)} ${p.priceUnit}", color = LaniColors.Ocean)
                            }
                        }
                        TextButton(
                            onClick = {
                                val pid = p?.id ?: row.productId
                                if (pid.isBlank()) return@TextButton
                                scope.launch {
                                    runCatching { api.toggleWishlist(pid) }
                                        .onSuccess { reload() }
                                        .onFailure {
                                            Toast.makeText(
                                                context,
                                                it.message ?: tr("wishlist_partial_error", "Some items couldn't load"),
                                                Toast.LENGTH_SHORT,
                                            ).show()
                                        }
                                }
                            },
                        ) {
                            Text(tr("wishlist_remove", "Remove from wishlist"))
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun OrdersScreen(
    onBack: () -> Unit,
    onOpenOrder: (String) -> Unit = {},
) {
    val api = rememberApi()
    var orders by remember { mutableStateOf<List<OrderSummary>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var needsLogin by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(Unit) {
        loading = true
        needsLogin = false
        error = null
        runCatching { api.listOrders() }
            .onSuccess { orders = it }
            .onFailure { e ->
                if (e is ApiException && e.code == 401) needsLogin = true else error = e.message
            }
        loading = false
    }

    Column(modifier = Modifier.fillMaxSize().padding(16.dp)) {
        TextButton(onClick = onBack) { Text(tr("back", "Back")) }
        Text(tr("orders_title", "My orders"), style = MaterialTheme.typography.headlineMedium, color = LaniColors.Ocean)
        Spacer(Modifier.height(12.dp))
        when {
            loading -> CenterLoading()
            needsLogin -> Text(tr("auth_orders", "Sign in to view your orders"))
            error != null -> Text(error!!, color = MaterialTheme.colorScheme.error)
            orders.isEmpty() -> Text(tr("orders_empty", "No orders yet.\nPlace a cash-on-delivery order to see it here."))
            else -> LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                items(orders, key = { it.id }) { order ->
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .background(LaniColors.OceanSoft)
                            .clickable { onOpenOrder(order.id) }
                            .padding(12.dp),
                        verticalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        Text(order.id, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text("${order.status} · ${paymentMethodLabel(order.paymentMethod)}")
                        Text("${formatMoney(order.total)} ${order.currency}", color = LaniColors.Ocean)
                        val place = listOfNotNull(order.governorate, order.district).joinToString(" · ")
                        if (place.isNotBlank()) Text(place)
                        order.createdAt?.let { Text(it, style = MaterialTheme.typography.bodySmall) }
                    }
                }
            }
        }
    }
}

/** Legacy browser fallback — prefer [SupportChatScreen] route. */
@Composable
fun SupportScreen(onBack: () -> Unit) {
    SupportChatScreen(onBack = onBack)
}

@Composable
fun ProfileScreen(
    onOpenWishlist: () -> Unit = {},
    onOpenOrders: () -> Unit = {},
    onOpenSupport: () -> Unit = {},
    onOpenAddresses: () -> Unit = {},
    onOpenSettings: () -> Unit = {},
    onOpenNotifications: () -> Unit = {},
    onOpenSuppliers: () -> Unit = {},
    onOpenEditProfile: () -> Unit = {},
    onOpenFollowing: () -> Unit = {},
    onOpenLoyalty: () -> Unit = {},
    onOpenCompare: () -> Unit = {},
    onOpenAi: () -> Unit = {},
    onLanguageChanged: (String) -> Unit = {},
) {
    val api = rememberApi()
    val scope = rememberCoroutineScope()
    var buyer by remember { mutableStateOf<Buyer?>(null) }
    var loading by remember { mutableStateOf(true) }
    var showAuth by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var selectedLang by remember { mutableStateOf(LaniL10n.language) }

    fun refreshMe() {
        scope.launch {
            loading = true
            error = null
            if (api.accessToken.isNullOrBlank()) {
                buyer = null
                loading = false
                return@launch
            }
            runCatching { api.me() }
                .onSuccess { buyer = it }
                .onFailure { e ->
                    if (e is ApiException && e.code == 401) {
                        api.clearTokens()
                        buyer = null
                    } else {
                        error = e.message
                    }
                }
            loading = false
        }
    }

    LaunchedEffect(Unit) { refreshMe() }

    if (showAuth) {
        AuthBottomSheet(
            reason = tr("auth_profile", "Sign in to sync your account"),
            onDismiss = { showAuth = false },
            onAuthed = { b ->
                buyer = b
                if (b == null) refreshMe()
            },
        )
    }

    var confirmSignOut by remember { mutableStateOf(false) }
    if (confirmSignOut) {
        LaniGlassConfirmDialog(
            title = tr("sign_out", "Sign out"),
            message = tr("sign_out_confirm", "Sign out of Lani Center?"),
            confirmLabel = tr("sign_out", "Sign out"),
            cancelLabel = tr("cancel", "Cancel"),
            onConfirm = {
                confirmSignOut = false
                scope.launch {
                    api.logout()
                    buyer = null
                }
            },
            onDismiss = { confirmSignOut = false },
        )
    }

    val langOptions = listOf(
        "en" to tr("lang_en", "English"),
        "ar" to tr("lang_ar", "العربية"),
        "ckb" to tr("lang_ckb", "کوردی"),
        "kmr" to tr("lang_kmr", "Kurmancî"),
        "bad" to tr("lang_bad", "Badînî"),
        "hac" to tr("lang_hac", "Hawrami"),
    )

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(16.dp)
            .verticalScroll(rememberScrollState()),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text(tr("brand_name", "Lani Center"), style = MaterialTheme.typography.headlineMedium, color = LaniColors.Ocean)
        when {
            loading -> CenterLoading()
            buyer != null -> {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(20.dp))
                        .background(LaniColors.OceanSoft)
                        .padding(16.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Box(
                        Modifier
                            .size(64.dp)
                            .clip(androidx.compose.foundation.shape.CircleShape)
                            .background(LaniColors.Ocean),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            buyer!!.name.take(1).uppercase(),
                            color = Color.White,
                            fontWeight = FontWeight.Bold,
                            style = MaterialTheme.typography.headlineSmall,
                        )
                    }
                    Text(buyer!!.name, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
                    buyer!!.email?.let { Text(it, style = MaterialTheme.typography.bodyMedium) }
                    buyer!!.phone?.let { Text(it, style = MaterialTheme.typography.bodyMedium) }
                    LaniPrimaryButton(
                        label = tr("edit_profile", "Edit profile"),
                        onClick = onOpenEditProfile,
                    )
                    TextButton(onClick = { confirmSignOut = true }) {
                        Text(tr("sign_out", "Sign out"), color = LaniColors.danger)
                    }
                }
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    ProfileQuickTile(tr("wishlist_title", "Wishlist"), Modifier.weight(1f), onOpenWishlist)
                    ProfileQuickTile(tr("orders_title", "Orders"), Modifier.weight(1f), onOpenOrders)
                }
            }
            else -> {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(20.dp))
                        .background(LaniColors.OceanSoft)
                        .padding(16.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Box(
                        Modifier
                            .size(64.dp)
                            .clip(androidx.compose.foundation.shape.CircleShape)
                            .background(LaniColors.Ocean.copy(alpha = 0.35f)),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(Icons.Filled.Person, contentDescription = null, tint = LaniColors.Ocean, modifier = Modifier.size(32.dp))
                    }
                    Text(tr("profile_guest_name", "Guest"), style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
                    Text(
                        tr("profile_guest_hint", "Sign in to sync orders and wishlist"),
                        textAlign = TextAlign.Center,
                        style = MaterialTheme.typography.bodyMedium,
                    )
                    if (error != null) Text(error!!, color = MaterialTheme.colorScheme.error)
                    LaniPrimaryButton(
                        label = tr("sign_in_register", "Sign in / Register"),
                        onClick = { showAuth = true },
                    )
                }
            }
        }
        if (!loading) {
            HorizontalDivider()
            Text(tr("language", "Language"), fontWeight = FontWeight.Medium, color = LaniColors.Ocean)
            langOptions.chunked(3).forEach { row ->
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    row.forEach { (code, label) ->
                        val selected = selectedLang == code
                        Text(
                            label,
                            modifier = Modifier
                                .weight(1f)
                                .clip(RoundedCornerShape(10.dp))
                                .background(if (selected) LaniColors.OceanSoft else MaterialTheme.colorScheme.surface)
                                .border(
                                    width = if (selected) 2.dp else 1.dp,
                                    color = if (selected) LaniColors.Ocean else LaniColors.Ocean.copy(alpha = 0.25f),
                                    shape = RoundedCornerShape(10.dp),
                                )
                                .clickable {
                                    selectedLang = code
                                    onLanguageChanged(code)
                                }
                                .padding(vertical = 10.dp, horizontal = 6.dp),
                            style = MaterialTheme.typography.bodyMedium,
                            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                            color = LaniColors.Ocean,
                        )
                    }
                    repeat(3 - row.size) {
                        Spacer(modifier = Modifier.weight(1f))
                    }
                }
            }
            HorizontalDivider()
            ProfileLink(tr("notifications", "Notifications"), onOpenNotifications)
            ProfileLink(tr("wishlist_title", "Wishlist"), onOpenWishlist)
            ProfileLink(tr("orders_title", "My orders"), onOpenOrders)
            if (buyer != null) {
                ProfileLink(tr("loyalty_title", "Lani Center Rewards"), onOpenLoyalty)
                ProfileLink(tr("ai_assistant_title", "AI Assistant"), onOpenAi)
                ProfileLink(tr("following_title", "Following"), onOpenFollowing)
            }
            val compareCount = api.compareIds().size
            ProfileLink(
                if (compareCount > 0) {
                    "${tr("compare_title", "Compare")} ($compareCount)"
                } else {
                    tr("compare_title", "Compare")
                },
                onOpenCompare,
            )
            ProfileLink(tr("suppliers", "Suppliers"), onOpenSuppliers)
            ProfileLink(tr("saved_addresses", "Saved addresses"), onOpenAddresses)
            ProfileLink(tr("settings", "Settings"), onOpenSettings)
            ProfileLink(tr("support_header_fallback", "Lani Center Support"), onOpenSupport)
        }
    }
}

@Composable
private fun ProfileQuickTile(label: String, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Column(
        modifier
            .clip(RoundedCornerShape(16.dp))
            .background(LaniColors.surface)
            .border(1.dp, LaniColors.Ocean.copy(alpha = 0.2f), RoundedCornerShape(16.dp))
            .clickable(onClick = onClick)
            .padding(14.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(label, fontWeight = FontWeight.SemiBold, color = LaniColors.Ocean, textAlign = TextAlign.Center)
    }
}

@Composable
fun ProductDetailScreen(
    productId: String,
    onBack: () -> Unit,
) {
    val api = rememberApi()
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    var product by remember { mutableStateOf<Product?>(null) }
    var loading by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf<String?>(null) }
    var toggling by remember { mutableStateOf(false) }
    var selectedVariant by remember { mutableStateOf<ProductVariant?>(null) }
    var qty by remember { mutableIntStateOf(1) }
    var inCompare by remember { mutableStateOf(api.compareContains(productId)) }
    var showAuth by remember { mutableStateOf(false) }
    var pendingAfterAuth by remember { mutableStateOf<String?>(null) } // "cart" | "wishlist"

    if (showAuth) {
        AuthBottomSheet(
            reason = tr("auth_sheet_default", "Sign in to continue"),
            onDismiss = {
                showAuth = false
                pendingAfterAuth = null
            },
            onAuthed = {
                showAuth = false
                val action = pendingAfterAuth
                pendingAfterAuth = null
                if (action == "cart" || action == "wishlist") {
                    // Buttons re-enable once token present; user taps again.
                }
            },
        )
    }

    LaunchedEffect(productId) {
        loading = true
        runCatching { api.product(productId) }
            .onSuccess { p ->
                product = p
                selectedVariant = p.variants.firstOrNull { it.inStock } ?: p.variants.firstOrNull()
                val moq = p.priceTiers.minByOrNull { it.minQty }?.minQty ?: 1
                qty = moq.coerceAtLeast(1)
            }
            .onFailure { error = it.message }
        loading = false
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(16.dp)
            .verticalScroll(rememberScrollState()),
    ) {
        TextButton(onClick = onBack) { Text(tr("back", "Back")) }
        when {
            loading -> CenterLoading()
            error != null -> Text(error!!, color = MaterialTheme.colorScheme.error)
            product != null -> {
                val p = product!!
                val variant = selectedVariant
                val displayPrice = variant?.retailPrice?.takeIf { it > 0 } ?: p.price
                val displayImage = variant?.imageUrl ?: p.image
                val inStock = variant?.inStock ?: p.inStock
                ProductThumb(displayImage, Modifier.fillMaxWidth().aspectRatio(1.2f))
                Spacer(Modifier.height(12.dp))
                Text(p.name, style = MaterialTheme.typography.headlineSmall)
                p.brand?.let { Text(it, color = LaniColors.Ocean) }
                Text(
                    "${formatMoney(displayPrice)} ${p.priceUnit}",
                    style = MaterialTheme.typography.titleLarge,
                    fontWeight = FontWeight.Bold,
                )
                if (p.discountPercent > 0) {
                    Text(
                        tr("off_percent", "{pct}% OFF").replace("{pct}", "${p.discountPercent}"),
                        color = MaterialTheme.colorScheme.error,
                    )
                }
                Text(if (inStock) tr("in_stock", "In stock") else tr("out_of_stock", "Out of stock"))
                p.category?.let { Text(it, style = MaterialTheme.typography.bodyMedium) }
                p.summary?.let {
                    Spacer(Modifier.height(8.dp))
                    Text(it, style = MaterialTheme.typography.bodyMedium)
                }

                if (p.variants.isNotEmpty()) {
                    Spacer(Modifier.height(12.dp))
                    Text(tr("variants", "Variants"), fontWeight = FontWeight.SemiBold, color = LaniColors.Ocean)
                    Spacer(Modifier.height(6.dp))
                    p.variants.forEach { v ->
                        val selected = v.id == variant?.id
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(10.dp))
                                .border(
                                    if (selected) 2.dp else 1.dp,
                                    if (selected) LaniColors.Ocean else LaniColors.Ocean.copy(alpha = 0.3f),
                                    RoundedCornerShape(10.dp),
                                )
                                .clickable { selectedVariant = v }
                                .padding(12.dp),
                            horizontalArrangement = Arrangement.SpaceBetween,
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(v.label, fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal)
                                Text(
                                    if (v.inStock) tr("in_stock", "In stock") else tr("out_of_stock", "Out of stock"),
                                    style = MaterialTheme.typography.bodySmall,
                                )
                            }
                            Text("${formatMoney(v.retailPrice)} ${p.priceUnit}", color = LaniColors.Ocean)
                        }
                        Spacer(Modifier.height(6.dp))
                    }
                }

                if (p.priceTiers.isNotEmpty()) {
                    Spacer(Modifier.height(8.dp))
                    Text(tr("moq_pricing", "Quantity pricing"), fontWeight = FontWeight.SemiBold, color = LaniColors.Ocean)
                    p.priceTiers.forEach { tier ->
                        Text(
                            tr("moq_from", "From {qty}: {price}")
                                .replace("{qty}", "${tier.minQty}")
                                .replace("{price}", "${formatMoney(tier.unitPrice)} ${p.priceUnit}"),
                        )
                    }
                }

                Spacer(Modifier.height(12.dp))
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Text(tr("quantity", "Qty"), fontWeight = FontWeight.Medium)
                    IconButton(onClick = { if (qty > 1) qty -= 1 }) {
                        Icon(Icons.Filled.Remove, contentDescription = null, tint = LaniColors.Ocean)
                    }
                    Text("$qty", style = MaterialTheme.typography.titleMedium)
                    IconButton(onClick = { qty += 1 }) {
                        Icon(Icons.Filled.Add, contentDescription = null, tint = LaniColors.Ocean)
                    }
                }

                Spacer(Modifier.height(12.dp))
                var cartBusy by remember { mutableStateOf(false) }
                Button(
                    enabled = !cartBusy && inStock,
                    onClick = {
                        if (api.accessToken.isNullOrBlank()) {
                            pendingAfterAuth = "cart"
                            showAuth = true
                            return@Button
                        }
                        scope.launch {
                            cartBusy = true
                            runCatching {
                                api.upsertCart(
                                    productId = p.id,
                                    quantity = qty,
                                    variantId = variant?.id,
                                )
                            }
                                .onSuccess {
                                    Toast.makeText(
                                        context,
                                        tr("added_to_cart_short", "Added to cart"),
                                        Toast.LENGTH_SHORT,
                                    ).show()
                                }
                                .onFailure {
                                    Toast.makeText(
                                        context,
                                        it.message ?: tr("err_generic", "Something went wrong. Try again."),
                                        Toast.LENGTH_SHORT,
                                    ).show()
                                }
                            cartBusy = false
                        }
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = LaniColors.Ocean),
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Text(
                        when {
                            api.accessToken.isNullOrBlank() -> tr("auth_sheet_default", "Sign in to continue")
                            cartBusy -> tr("please_wait", "Please wait…")
                            !inStock -> tr("out_of_stock", "Out of stock")
                            else -> tr("add_to_cart", "Add to Cart")
                        },
                    )
                }
                Spacer(Modifier.height(8.dp))
                Button(
                    enabled = !toggling,
                    onClick = {
                        if (api.accessToken.isNullOrBlank()) {
                            pendingAfterAuth = "wishlist"
                            showAuth = true
                            return@Button
                        }
                        scope.launch {
                            toggling = true
                            runCatching { api.toggleWishlist(p.id) }
                                .onSuccess { wished ->
                                    Toast.makeText(
                                        context,
                                        if (wished) {
                                            tr("wishlist_add", "Add to wishlist")
                                        } else {
                                            tr("wishlist_remove", "Remove from wishlist")
                                        },
                                        Toast.LENGTH_SHORT,
                                    ).show()
                                }
                                .onFailure {
                                    Toast.makeText(
                                        context,
                                        it.message ?: tr("wishlist_partial_error", "Some items couldn't load"),
                                        Toast.LENGTH_SHORT,
                                    ).show()
                                }
                            toggling = false
                        }
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = LaniColors.Ocean),
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Text(
                        when {
                            api.accessToken.isNullOrBlank() -> tr("auth_wishlist", "Sign in to save wishlist items")
                            toggling -> tr("please_wait", "Please wait…")
                            else -> tr("semantic_wishlist", "Wishlist")
                        },
                    )
                }
                Spacer(Modifier.height(8.dp))
                Button(
                    onClick = {
                        when (api.toggleCompare(p.id)) {
                            CompareToggleResult.ADDED -> {
                                inCompare = true
                                Toast.makeText(
                                    context,
                                    tr("compare_added", "Added to compare"),
                                    Toast.LENGTH_SHORT,
                                ).show()
                            }
                            CompareToggleResult.REMOVED -> {
                                inCompare = false
                                Toast.makeText(
                                    context,
                                    tr("compare_removed", "Removed from compare"),
                                    Toast.LENGTH_SHORT,
                                ).show()
                            }
                            CompareToggleResult.FULL -> {
                                Toast.makeText(
                                    context,
                                    tr("compare_full", "Compare list is full (4)"),
                                    Toast.LENGTH_SHORT,
                                ).show()
                            }
                        }
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = LaniColors.Ocean),
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Text(
                        if (inCompare) {
                            tr("compare_removed", "Remove from compare")
                        } else {
                            tr("compare_add", "Compare")
                        },
                    )
                }
            }
        }
    }
}

@Composable
private fun ProfileLink(label: String, onClick: () -> Unit) {
    Text(
        label,
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(8.dp))
            .clickable(onClick = onClick)
            .padding(vertical = 12.dp),
        style = MaterialTheme.typography.titleMedium,
        color = LaniColors.Ocean,
    )
}

@Composable
fun SuppliersListScreen(
    onBack: () -> Unit,
    onOpenSupplier: (String) -> Unit,
) {
    val api = rememberApi()
    var items by remember { mutableStateOf<List<Supplier>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf<String?>(null) }
    var query by remember { mutableStateOf("") }
    var refreshKey by remember { mutableIntStateOf(0) }

    LaunchedEffect(refreshKey) {
        loading = true
        error = null
        runCatching { api.listSuppliers(query.trim().ifBlank { null }) }
            .onSuccess { items = it }
            .onFailure { error = it.message }
        loading = false
    }

    Column(modifier = Modifier.fillMaxSize().padding(16.dp)) {
        TextButton(onClick = onBack) { Text(tr("back", "Back")) }
        Text(
            tr("suppliers", "Suppliers"),
            style = MaterialTheme.typography.headlineMedium,
            color = LaniColors.Ocean,
        )
        Spacer(Modifier.height(8.dp))
        OutlinedTextField(
            value = query,
            onValueChange = { query = it },
            modifier = Modifier.fillMaxWidth(),
            singleLine = true,
            label = { Text(tr("search", "Search")) },
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
            keyboardActions = KeyboardActions(onSearch = { refreshKey++ }),
        )
        Spacer(Modifier.height(8.dp))
        Button(
            onClick = { refreshKey++ },
            colors = ButtonDefaults.buttonColors(containerColor = LaniColors.Ocean),
            modifier = Modifier.fillMaxWidth(),
        ) { Text(tr("search", "Search")) }
        Spacer(Modifier.height(12.dp))
        when {
            loading -> CenterLoading()
            error != null -> Text(error!!, color = MaterialTheme.colorScheme.error)
            items.isEmpty() -> Text(tr("no_suppliers", "No suppliers found."))
            else -> LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                items(items, key = { it.id }) { s ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .background(LaniColors.OceanSoft)
                            .clickable { onOpenSupplier(s.id) }
                            .padding(12.dp),
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        ProductThumb(s.logo, Modifier.size(56.dp))
                        Column(modifier = Modifier.weight(1f)) {
                            Text(s.name, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            s.city?.let { Text(it, style = MaterialTheme.typography.bodySmall) }
                            val badges = buildList {
                                if (s.verified) add(tr("verified", "Verified"))
                                if (s.topRated) add(tr("top_rated", "Top rated"))
                            }.joinToString(" · ")
                            if (badges.isNotBlank()) Text(badges, color = LaniColors.Ocean, style = MaterialTheme.typography.bodySmall)
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun SupplierScreen(
    supplierId: String,
    onBack: () -> Unit,
    onProductClick: (String) -> Unit,
) {
    val api = rememberApi()
    var detail by remember { mutableStateOf<SupplierDetail?>(null) }
    var loading by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(supplierId) {
        loading = true
        error = null
        runCatching { api.supplier(supplierId) }
            .onSuccess { detail = it }
            .onFailure { error = it.message }
        loading = false
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(16.dp)
            .verticalScroll(rememberScrollState()),
    ) {
        TextButton(onClick = onBack) { Text(tr("back", "Back")) }
        when {
            loading -> CenterLoading()
            error != null -> Text(error!!, color = MaterialTheme.colorScheme.error)
            detail != null -> {
                val s = detail!!.supplier
                ProductThumb(s.cover ?: s.logo, Modifier.fillMaxWidth().height(140.dp))
                Spacer(Modifier.height(12.dp))
                Text(s.name, style = MaterialTheme.typography.headlineMedium, color = LaniColors.Ocean)
                s.city?.let { Text(it) }
                val meta = buildList {
                    if (s.verified) add(tr("verified", "Verified"))
                    if (s.topRated) add(tr("top_rated", "Top rated"))
                    s.ratingAvg?.let { add("★ $it (${s.reviewCount})") }
                }.joinToString(" · ")
                if (meta.isNotBlank()) {
                    Text(meta, color = LaniColors.Ocean, style = MaterialTheme.typography.bodyMedium)
                }
                s.bio?.takeIf { it.isNotBlank() }?.let {
                    Spacer(Modifier.height(8.dp))
                    Text(it, style = MaterialTheme.typography.bodyMedium)
                }
                Spacer(Modifier.height(16.dp))
                Text(tr("products", "Products"), fontWeight = FontWeight.SemiBold, color = LaniColors.Ocean)
                Spacer(Modifier.height(8.dp))
                val products = detail!!.products
                if (products.isEmpty()) {
                    Text(tr("no_products_match", "No products match your filters."))
                } else {
                    products.chunked(2).forEach { row ->
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            row.forEach { p ->
                                Box(modifier = Modifier.weight(1f)) {
                                    ProductCard(p) { onProductClick(p.id) }
                                }
                            }
                            if (row.size == 1) Spacer(modifier = Modifier.weight(1f))
                        }
                        Spacer(Modifier.height(10.dp))
                    }
                }
            }
        }
    }
}

@Composable
fun EditProfileScreen(onBack: () -> Unit) {
    val api = rememberApi()
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    var name by remember { mutableStateOf("") }
    var phone by remember { mutableStateOf("") }
    var email by remember { mutableStateOf("") }
    var loading by remember { mutableStateOf(true) }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(Unit) {
        loading = true
        runCatching { api.me() }
            .onSuccess {
                name = it.name
                phone = it.phone.orEmpty()
                email = it.email.orEmpty()
            }
            .onFailure { error = it.message }
        loading = false
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        TextButton(onClick = onBack) { Text(tr("back", "Back")) }
        Text(tr("edit_profile", "Edit profile"), style = MaterialTheme.typography.headlineMedium, color = LaniColors.Ocean)
        Text("PATCH /api/storefront/auth/me", style = MaterialTheme.typography.bodySmall)
        when {
            loading -> CenterLoading()
            else -> {
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it },
                    label = { Text(tr("full_name", "Full name")) },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
                OutlinedTextField(
                    value = phone,
                    onValueChange = { phone = it },
                    label = { Text(tr("phone", "Phone")) },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Phone),
                    modifier = Modifier.fillMaxWidth(),
                )
                OutlinedTextField(
                    value = email,
                    onValueChange = { email = it },
                    label = { Text(tr("email", "Email")) },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email),
                    modifier = Modifier.fillMaxWidth(),
                )
                if (error != null) Text(error!!, color = MaterialTheme.colorScheme.error)
                Button(
                    onClick = {
                        scope.launch {
                            busy = true
                            error = null
                            runCatching {
                                api.updateMe(
                                    name = name.trim(),
                                    phone = phone.trim().ifBlank { null },
                                    email = email.trim().ifBlank { null },
                                )
                            }
                                .onSuccess {
                                    Toast.makeText(
                                        context,
                                        tr("profile_saved", "Profile saved"),
                                        Toast.LENGTH_SHORT,
                                    ).show()
                                    onBack()
                                }
                                .onFailure { error = it.message }
                            busy = false
                        }
                    },
                    enabled = !busy && name.trim().length >= 2,
                    colors = ButtonDefaults.buttonColors(containerColor = LaniColors.Ocean),
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Text(if (busy) tr("please_wait", "Please wait…") else tr("save_profile", "Save profile"))
                }
            }
        }
    }
}

@Composable
fun FollowingScreen(
    onBack: () -> Unit,
    onOpenSupplier: (String) -> Unit,
) {
    val api = rememberApi()
    var items by remember { mutableStateOf<List<Supplier>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(Unit) {
        loading = true
        error = null
        runCatching { api.listSavedSuppliers() }
            .onSuccess { items = it }
            .onFailure { error = it.message }
        loading = false
    }

    Column(modifier = Modifier.fillMaxSize().padding(16.dp)) {
        TextButton(onClick = onBack) { Text(tr("back", "Back")) }
        Text(
            tr("following_title", "Following"),
            style = MaterialTheme.typography.headlineMedium,
            color = LaniColors.Ocean,
        )
        Text("GET /api/storefront/suppliers/saved", style = MaterialTheme.typography.bodySmall)
        Spacer(modifier = Modifier.height(8.dp))
        when {
            loading -> CenterLoading()
            error != null -> Text(error!!, color = MaterialTheme.colorScheme.error)
            items.isEmpty() -> Text(
                tr(
                    "following_empty",
                    "No followed suppliers yet. Save a supplier from their store page.",
                ),
            )
            else -> LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                items(items, key = { it.id }) { s ->
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .background(LaniColors.OceanSoft)
                            .clickable { onOpenSupplier(s.id) }
                            .padding(12.dp),
                    ) {
                        Text(s.name.ifBlank { s.nameEn ?: s.id }, style = MaterialTheme.typography.titleMedium, color = LaniColors.Ocean)
                        s.city?.takeIf { it.isNotBlank() }?.let {
                            Text(it, style = MaterialTheme.typography.bodySmall)
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun LoyaltyScreen(onBack: () -> Unit) {
    val api = rememberApi()
    var account by remember { mutableStateOf<LoyaltyAccount?>(null) }
    var preview by remember { mutableStateOf<LoyaltyEarnPreview?>(null) }
    var loading by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf<String?>(null) }
    val needsLogin = api.accessToken.isNullOrBlank()

    LaunchedEffect(Unit) {
        if (needsLogin) {
            loading = false
            return@LaunchedEffect
        }
        loading = true
        error = null
        val cartTotal = runCatching { api.cart().subtotal }.getOrDefault(0.0)
        runCatching { api.loyalty() }
            .onSuccess { account = it }
            .onFailure { error = it.message }
        preview = runCatching { api.loyaltyEarnPreview(cartTotal) }.getOrNull()
        loading = false
    }

    fun tierLabel(raw: String): String {
        val key = "loyalty_tier_${raw.lowercase()}"
        return tr(key, raw.replaceFirstChar { it.titlecase() })
    }

    Column(modifier = Modifier.fillMaxSize().padding(16.dp).verticalScroll(rememberScrollState())) {
        TextButton(onClick = onBack) { Text(tr("back", "Back")) }
        Text(
            tr("loyalty_title", "Lani Center Rewards"),
            style = MaterialTheme.typography.headlineMedium,
            color = LaniColors.Ocean,
        )
        Spacer(Modifier.height(12.dp))
        when {
            needsLogin -> Text(tr("auth_loyalty", "Sign in to see rewards"))
            loading -> CenterLoading()
            error != null && account == null -> Text(error!!, color = MaterialTheme.colorScheme.error)
            else -> {
                val tier = account?.tier ?: "BRONZE"
                val points = account?.points ?: 0
                Text(
                    tr("loyalty_tier", "Tier: {tier}").replace("{tier}", tierLabel(tier)),
                    style = MaterialTheme.typography.titleLarge,
                    fontWeight = FontWeight.Bold,
                    color = LaniColors.Ocean,
                )
                Spacer(Modifier.height(8.dp))
                Text(
                    tr("loyalty_points", "{points} points").replace("{points}", "$points"),
                    style = MaterialTheme.typography.bodyLarge,
                )
                if (points == 0) {
                    Spacer(Modifier.height(16.dp))
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .background(LaniColors.OceanSoft)
                            .padding(14.dp),
                    ) {
                        Text(
                            tr("loyalty_how_earn_title", "How to earn points"),
                            fontWeight = FontWeight.Bold,
                        )
                        Spacer(Modifier.height(8.dp))
                        Text(
                            tr(
                                "loyalty_how_earn_body",
                                "Complete orders to earn points. Higher tiers unlock better rates. Points appear after payment succeeds.",
                            ),
                            style = MaterialTheme.typography.bodyMedium,
                        )
                    }
                }
                preview?.let { p ->
                    Spacer(Modifier.height(16.dp))
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .background(LaniColors.OceanSoft)
                            .padding(14.dp),
                    ) {
                        Text(tr("loyalty_earn_preview", "Earn on this cart"), fontWeight = FontWeight.SemiBold)
                        Text(
                            tr("loyalty_earn_points", "About {points} points")
                                .replace("{points}", "${p.pointsPreview}"),
                        )
                    }
                }
                Spacer(Modifier.height(12.dp))
                Text(
                    tr(
                        "loyalty_hint",
                        "Points earn on completed orders. Tiers unlock better rates.",
                    ),
                    style = MaterialTheme.typography.bodySmall,
                )
            }
        }
    }
}

@Composable
fun CompareScreen(
    onBack: () -> Unit,
    onProductClick: (String) -> Unit,
) {
    val api = rememberApi()
    var trayIds by remember { mutableStateOf(api.compareIds()) }
    var items by remember { mutableStateOf<List<Product>>(emptyList()) }
    var loading by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }

    fun conditionLabel(raw: String?): String = when (raw?.trim()?.uppercase()) {
        "NEW" -> tr("condition_new", "New")
        "USED" -> tr("condition_used", "Used")
        "REFURBISHED" -> tr("condition_refurbished", "Refurbished")
        else -> tr("condition_other", "Other")
    }

    LaunchedEffect(trayIds) {
        if (trayIds.size < 2) {
            items = emptyList()
            error = null
            loading = false
            return@LaunchedEffect
        }
        loading = true
        error = null
        runCatching { api.compare(trayIds) }
            .onSuccess { items = it }
            .onFailure { error = it.message }
        loading = false
    }

    Column(modifier = Modifier.fillMaxSize().padding(16.dp)) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            TextButton(onClick = onBack) { Text(tr("back", "Back")) }
            if (trayIds.isNotEmpty()) {
                TextButton(
                    onClick = {
                        api.clearCompare()
                        trayIds = emptyList()
                        items = emptyList()
                    },
                ) {
                    Text(tr("compare_clear", "Clear"), color = LaniColors.Ocean)
                }
            }
        }
        Text(
            tr("compare_title", "Compare"),
            style = MaterialTheme.typography.headlineMedium,
            color = LaniColors.Ocean,
        )
        Spacer(Modifier.height(8.dp))
        when {
            loading -> CenterLoading()
            trayIds.size < 2 -> Text(tr("compare_need_two", "Add at least two products to compare"))
            error != null -> Text(error!!, color = MaterialTheme.colorScheme.error)
            else -> LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                items(items, key = { it.id }) { p ->
                    val name = p.nameEn?.takeIf { it.isNotBlank() }
                        ?: p.nameCkb?.takeIf { it.isNotBlank() }
                        ?: p.name
                    val sub = listOfNotNull(
                        p.brand?.takeIf { it.isNotBlank() },
                        p.condition?.let { conditionLabel(it) },
                        "${formatMoney(p.price)} ${p.priceUnit}",
                    ).joinToString(" · ")
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .background(LaniColors.OceanSoft)
                            .clickable { onProductClick(p.id) }
                            .padding(12.dp),
                    ) {
                        Text(name, style = MaterialTheme.typography.titleMedium, color = LaniColors.Ocean)
                        Text(sub, style = MaterialTheme.typography.bodySmall)
                    }
                }
                item {
                    Spacer(Modifier.height(8.dp))
                    Text(
                        tr(
                            "compare_hint",
                            "Open a product and tap Compare to add it (max 4).",
                        ),
                        style = MaterialTheme.typography.bodySmall,
                    )
                }
            }
        }
    }
}

@Composable
private fun rememberApi(): ApiClient {
    val context = LocalContext.current
    return remember { ApiClient(context.applicationContext) }
}

@Composable
private fun ProductGridState(
    loading: Boolean,
    error: String?,
    products: List<Product>,
    onProductClick: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    when {
        loading -> Box(modifier, contentAlignment = Alignment.Center) { CenterLoading() }
        error != null -> Text(error, color = MaterialTheme.colorScheme.error)
        products.isEmpty() -> Text(tr("no_products_match", "No products match your filters."))
        else -> LazyVerticalGrid(
            columns = GridCells.Fixed(2),
            modifier = modifier,
            contentPadding = PaddingValues(bottom = 16.dp),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            items(products, key = { it.id }) { product ->
                ProductCard(product) { onProductClick(product.id) }
            }
        }
    }
}

@Composable
private fun ProductCard(product: Product, onClick: () -> Unit) {
    Column(
        modifier = Modifier
            .clip(RoundedCornerShape(16.dp))
            .background(LaniColors.OceanSoft)
            .clickable(onClick = onClick)
            .padding(8.dp),
    ) {
        ProductThumb(product.image, Modifier.fillMaxWidth().aspectRatio(1f))
        Spacer(Modifier.height(8.dp))
        Text(
            product.name,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            style = MaterialTheme.typography.titleSmall,
            fontWeight = FontWeight.Medium,
        )
        Text(
            "${formatMoney(product.price)} ${product.priceUnit}",
            color = LaniColors.Ocean,
            style = MaterialTheme.typography.bodyMedium,
        )
        if (product.discountPercent > 0) {
            Text(
                tr("off_percent", "{pct}% OFF").replace("{pct}", "${product.discountPercent}"),
                color = MaterialTheme.colorScheme.error,
            )
        }
    }
}

@Composable
private fun ProductThumb(url: String?, modifier: Modifier = Modifier) {
    if (!url.isNullOrBlank()) {
        AsyncImage(
            model = url,
            contentDescription = null,
            modifier = modifier.clip(RoundedCornerShape(12.dp)),
            contentScale = ContentScale.Crop,
        )
    } else {
        Box(
            modifier = modifier
                .clip(RoundedCornerShape(12.dp))
                .background(LaniColors.Ocean.copy(alpha = 0.25f)),
            contentAlignment = Alignment.Center,
        ) {
            Text(tr("vertical_shop", "Lani"), color = LaniColors.Ocean, fontWeight = FontWeight.Bold)
        }
    }
}

@Composable
private fun CenterLoading() {
    Box(modifier = Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
        CircularProgressIndicator(color = LaniColors.Ocean)
    }
}

private fun formatMoney(value: Double): String {
    val fmt = NumberFormat.getNumberInstance(Locale.US)
    fmt.maximumFractionDigits = 0
    return fmt.format(value)
}
