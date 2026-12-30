package com.lanicenter.app

import com.lanicenter.app.features.coupons.BuyerCouponState
import com.lanicenter.app.features.loyalty.LoyaltyScreen
import com.lanicenter.app.features.returns.ReturnsScreen
import com.lanicenter.app.features.reviews.ProductReviewsSection
import com.lanicenter.app.features.wishlist.WishlistPage

import android.graphics.BitmapFactory
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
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
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.runtime.CompositionLocalProvider
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.text.NumberFormat
import java.util.Locale

internal val Ocean = Color(0xFF2563EB)
private val Canvas = Color(0xFFF2F2F7)
internal val ApiBase = "http://127.0.0.1:3010"

private sealed interface Screen {
    data object Home : Screen
    data object Search : Screen
    data object Categories : Screen
    data class CategoryProducts(val id: String, val title: String) : Screen
    data class Product(val id: String) : Screen
    data object Bag : Screen
    data object Profile : Screen
    data object Login : Screen
    data object City : Screen
    data object Checkout : Screen
    data object Orders : Screen
    data class Order(val id: String) : Screen
    data object Deals : Screen
    data object Wishlist : Screen
    data class Supplier(val id: String) : Screen
    data object Following : Screen
    data object Loyalty : Screen
    data object Wallet : Screen
    data object Addresses : Screen
    data object EditProfile : Screen
    data object Notes : Screen
    data object Ai : Screen
    data object Settings : Screen
    data object Legal : Screen
    data object Bug : Screen
    data object Support : Screen
    data class Pay(val url: String, val orderId: String) : Screen
    data class Return(val id: String) : Screen
}

private enum class Tab { Home, Categories, Bag, Profile }

@Composable
fun LaniComposeApp() {
    val context = androidx.compose.ui.platform.LocalContext.current
    var language by remember { mutableStateOf("") }
    LaunchedEffect(Unit) {
        BuyerSession.load(context)
        language = BuyerSession.language
    }
    val rtl = buyerRtl(language)
    CompositionLocalProvider(
        LocalLayoutDirection provides if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr,
    ) {
        var stack by remember { mutableStateOf(listOf<Screen>(Screen.Home)) }
        val current = stack.last()
        val tab = when (current) {
            Screen.Home, is Screen.Search, is Screen.Product -> Tab.Home
            Screen.Categories, is Screen.CategoryProducts -> Tab.Categories
            Screen.Bag, Screen.Checkout -> Tab.Bag
            Screen.Profile, Screen.Login, Screen.City, Screen.Orders, is Screen.Order, is Screen.Return, Screen.Deals, Screen.Wishlist, is Screen.Supplier, Screen.Following, Screen.Loyalty, Screen.Wallet, Screen.Addresses, Screen.EditProfile, Screen.Notes, Screen.Ai, Screen.Settings, Screen.Legal, Screen.Bug, Screen.Support, is Screen.Pay -> Tab.Profile
        }
        var onboarded by remember {
            mutableStateOf(
                context.getSharedPreferences("lani_buyer", android.content.Context.MODE_PRIVATE).getBoolean("lani_onboarding_done_v5", false) ||
                    context.getSharedPreferences("lani_buyer", android.content.Context.MODE_PRIVATE).getBoolean("lani_onboarding_done_v3", false),
            )
        }
        LaunchedEffect(Unit) {
            DisplayMoney.currency = context.getSharedPreferences("lani_buyer", android.content.Context.MODE_PRIVATE).getString("currency", "IQD") ?: "IQD"
            withContext(Dispatchers.IO) { DisplayMoney.loadRates() }
        }
        Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize().background(Canvas)) {
            Box(Modifier.weight(1f).fillMaxWidth()) {
                when (val screen = current) {
                    Screen.Home -> HomePage(
                        onSearch = { stack = stack + Screen.Search },
                        onProduct = { stack = stack + Screen.Product(it) },
                        onSupplier = { stack = stack + Screen.Supplier(it) },
                    )
                    Screen.Search -> SearchPage(onProduct = { stack = stack + Screen.Product(it) }, onBack = { if (stack.size > 1) stack = stack.dropLast(1) })
                    Screen.Categories -> CategoriesPage(onOpen = { id, title -> stack = stack + Screen.CategoryProducts(id, title) })
                    is Screen.CategoryProducts -> ProductListPage(title = screen.title, categoryId = screen.id, onProduct = { stack = stack + Screen.Product(it) }, onBack = { stack = stack.dropLast(1) })
                    is Screen.Product -> ProductPage(id = screen.id, onBack = { stack = stack.dropLast(1) })
                    Screen.Bag -> BagPage(onCheckout = { stack = stack + Screen.Checkout })
                    Screen.Profile -> ProfilePage(
                        onLogin = { stack = stack + Screen.Login },
                        onOrders = { stack = stack + Screen.Orders },
                        onCity = { stack = stack + Screen.City },
                        onDeals = { stack = stack + Screen.Deals },
                        onWishlist = { stack = stack + Screen.Wishlist },
                        onFollowing = { stack = stack + Screen.Following },
                        onLoyalty = { stack = stack + Screen.Loyalty },
                        onWallet = { stack = stack + Screen.Wallet },
                        onAddresses = { stack = stack + Screen.Addresses },
                        onEdit = { stack = stack + Screen.EditProfile },
                        onNotes = { stack = stack + Screen.Notes },
                        onAi = { stack = stack + Screen.Ai },
                        onSettings = { stack = stack + Screen.Settings },
                        onSupport = { stack = stack + Screen.Support },
                    )
                    Screen.Deals -> DealsPage(onProduct = { stack = stack + Screen.Product(it) }, onBack = { stack = stack.dropLast(1) })
                    Screen.Wishlist -> WishlistPage(onProduct = { stack = stack + Screen.Product(it) }, onBack = { stack = stack.dropLast(1) })
                    is Screen.Supplier -> SupplierPage(id = screen.id, onProduct = { stack = stack + Screen.Product(it) }, onBack = { stack = stack.dropLast(1) })
                    Screen.Following -> FollowingPage(
                        onSupplier = { stack = stack + Screen.Supplier(it) },
                        onProduct = { stack = stack + Screen.Product(it) },
                        onBack = { stack = stack.dropLast(1) },
                    )
                    Screen.Loyalty -> LoyaltyScreen(onBack = { stack = stack.dropLast(1) }, onSignIn = { stack = stack + Screen.Login })
                    Screen.Support -> SupportChatPage(onBack = { stack = stack.dropLast(1) })
                    is Screen.Pay -> PayWebPage(url = screen.url, orderId = screen.orderId, onBack = { stack = stack.dropLast(1) })
                    is Screen.Return -> ReturnsScreen(orderId = screen.id, onBack = { stack = stack.dropLast(1) })
                    Screen.Wallet -> WalletPage(onBack = { stack = stack.dropLast(1) })
                    Screen.Addresses -> AddressesPage(onBack = { stack = stack.dropLast(1) })
                    Screen.EditProfile -> EditProfilePage(onBack = { stack = stack.dropLast(1) })
                    Screen.Notes -> NotesPage(onOrder = { stack = stack + Screen.Order(it) }, onBack = { stack = stack.dropLast(1) })
                    Screen.Ai -> AiPage(
                        onProduct = { stack = stack + Screen.Product(it) },
                        onCheckout = { stack = stack + Screen.Checkout },
                        onBack = { stack = stack.dropLast(1) },
                    )
                    Screen.Settings -> SettingsPage(
                        language = language,
                        onLanguage = { code ->
                            BuyerSession.setLanguage(context, code)
                            language = code
                        },
                        onLegal = { stack = stack + Screen.Legal },
                        onBug = { stack = stack + Screen.Bug },
                        onBack = { stack = stack.dropLast(1) },
                    )
                    Screen.Legal -> LegalPage(onBack = { stack = stack.dropLast(1) })
                    Screen.Bug -> BugPage(onBack = { stack = stack.dropLast(1) })
                    Screen.Login -> LoginPage(onBack = { stack = stack.dropLast(1) })
                    Screen.City -> CityPage(onBack = { stack = stack.dropLast(1) })
                    Screen.Checkout -> CheckoutPage(
                        onBack = { stack = stack.dropLast(1) },
                        onOrder = { stack = stack + Screen.Order(it) },
                        onPay = { url, id -> stack = stack + Screen.Pay(url, id) },
                    )
                    Screen.Orders -> OrdersPage(onOpen = { stack = stack + Screen.Order(it) }, onBack = { stack = stack.dropLast(1) })
                    is Screen.Order -> OrderPage(id = screen.id, onReturn = { stack = stack + Screen.Return(it) }, onBack = { stack = stack.dropLast(1) })
                }
            }
            TabBar(tab) { next ->
                stack = listOf(
                    when (next) {
                        Tab.Home -> Screen.Home
                        Tab.Categories -> Screen.Categories
                        Tab.Bag -> Screen.Bag
                        Tab.Profile -> Screen.Profile
                    },
                )
            }
        }
        if (!onboarded) {
            OnboardingOverlay {
                context.getSharedPreferences("lani_buyer", android.content.Context.MODE_PRIVATE).edit().putBoolean("lani_onboarding_done_v5", true).apply()
                onboarded = true
            }
        }
        }
    }
}

private fun buyerRtl(stored: String): Boolean {
    val code = stored.lowercase(Locale.US)
    if (code == "en" || code == "kmr") return false
    if (code == "ckb" || code == "ar" || code == "bad") return true
    val lang = Locale.getDefault().language.lowercase(Locale.US)
    if (lang == "en") return false
    return lang == "ckb" || lang == "ar" || lang == "ku" || lang.isEmpty()
}

@Composable
private fun TabBar(tab: Tab, onSelect: (Tab) -> Unit) {
    Row(
        Modifier
            .padding(horizontal = 16.dp, vertical = 8.dp)
            .clip(RoundedCornerShape(28.dp))
            .background(Color.White.copy(alpha = 0.72f))
            .padding(vertical = 6.dp),
    ) {
        TabItem(Tab.Profile, "پڕۆفایل", tab, onSelect)
        TabItem(Tab.Bag, "سەبەتەکەم", tab, onSelect)
        TabItem(Tab.Categories, "جۆرەکان", tab, onSelect)
        TabItem(Tab.Home, "سەرەکی", tab, onSelect)
    }
}

@Composable
private fun androidx.compose.foundation.layout.RowScope.TabItem(
    value: Tab,
    label: String,
    selected: Tab,
    onSelect: (Tab) -> Unit,
) {
    val on = value == selected
    val scale by animateFloatAsState(
        targetValue = if (on) 1f else 0.96f,
        animationSpec = spring(dampingRatio = 0.72f, stiffness = 380f),
        label = "tab",
    )
    Column(
        Modifier
            .weight(1f)
            .scale(scale)
            .clip(RoundedCornerShape(20.dp))
            .background(if (on) Ocean.copy(alpha = 0.12f) else Color.Transparent)
            .clickable { onSelect(value) }
            .padding(vertical = 8.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        TextLine(label, 12, if (on) Ocean else Color(0xFF3C3C43), FontWeight.SemiBold)
    }
}

@Composable
private fun HomePage(onSearch: () -> Unit, onProduct: (String) -> Unit, onSupplier: (String) -> Unit) {
    var products by remember { mutableStateOf<List<NativeProduct>>(emptyList()) }
    var suppliers by remember { mutableStateOf<List<NativeSupplier>>(emptyList()) }
    var phase by remember { mutableStateOf(Phase.Loading) }
    var vertical by remember { mutableStateOf("shop") }
    LaunchedEffect(Unit) {
        phase = Phase.Loading
        val result = withContext(Dispatchers.IO) {
            runCatching {
                val page = StoreJson.products(getJson("$ApiBase/api/storefront/products?page=1&pageSize=24"))
                val shops = StoreJson.suppliers(getJson("$ApiBase/api/storefront/discovery"))
                page to shops
            }
        }
        result.onSuccess {
            products = it.first
            suppliers = it.second
            phase = Phase.Ready
        }.onFailure { phase = Phase.Failed }
    }
    LazyColumn(contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        item {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.horizontalScroll(rememberScrollState())) {
                listOf("shop" to "Lani", "cars" to "ئۆتۆمبێل", "realEstate" to "خانووبەرە", "marketplace" to "بازاڕ").forEach { (id, title) ->
                    val on = vertical == id
                    val scale by animateFloatAsState(if (on) 1f else 0.98f, spring(dampingRatio = 0.75f), label = id)
                    TextLine(
                        title,
                        15,
                        if (on) Color.White else Color(0xFF1C1C1E),
                        FontWeight.SemiBold,
                        Modifier
                            .scale(scale)
                            .clip(RoundedCornerShape(20.dp))
                            .background(if (on) Ocean else Color.White.copy(alpha = 0.72f))
                            .clickable { vertical = id }
                            .padding(horizontal = 16.dp, vertical = 10.dp),
                    )
                }
            }
        }
        item {
            TextLine(
                "بگەڕێ بۆ بەرھەم و براند",
                16,
                Color(0xFF6B7280),
                FontWeight.Medium,
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(24.dp))
                    .background(Color.White.copy(alpha = 0.62f))
                    .clickable(onClick = onSearch)
                    .padding(horizontal = 14.dp, vertical = 14.dp),
            )
        }
        item {
            TextLine("چی دەتەوێت بدۆزیتەوە؟", 16, Color(0xFF1C1C1E), FontWeight.SemiBold, Modifier.fillMaxWidth(), TextAlign.Center)
        }
        if (vertical != "shop") {
            item { ClassifiedPane(vertical) { vertical = "shop" } }
        } else when (phase) {
            Phase.Loading -> item { TextLine("…", 16, Color(0xFF6B7280), FontWeight.Medium) }
            Phase.Failed -> item { TextLine("نەتوانرا بەرھەمەکان باربکرێن.", 16, Color(0xFF1C1C1E), FontWeight.Medium) }
            Phase.Ready -> {
                if (suppliers.isNotEmpty()) {
                    item { TextLine("فرۆشیارەکان", 20, Color(0xFF1C1C1E), FontWeight.Bold) }
                    item {
                        Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            suppliers.forEach { shop ->
                                Column(
                                    Modifier
                                        .width(148.dp)
                                        .clip(RoundedCornerShape(16.dp))
                                        .background(Color.White)
                                        .clickable { onSupplier(shop.id) },
                                ) {
                                    RemoteImage(shop.image, shop.name, Modifier.fillMaxWidth().height(88.dp))
                                    Column(Modifier.padding(10.dp)) {
                                        TextLine(shop.name, 15, Color(0xFF1C1C1E), FontWeight.SemiBold)
                                        TextLine("${shop.count} بەرھەم", 13, Color(0xFF6B7280), FontWeight.Medium, tabular = true)
                                    }
                                }
                            }
                        }
                    }
                }
                if (products.isEmpty()) {
                    item { TextLine("ھێشتا ھیچ کاڵایەک لێرە دانەنراوە.", 16, Color(0xFF6B7280), FontWeight.Medium, Modifier.fillMaxWidth(), TextAlign.Center) }
                } else {
                    items(products) { product ->
                        ProductRow(product) { onProduct(product.id) }
                    }
                }
            }
        }
    }
}

@Composable
private fun SearchPage(onProduct: (String) -> Unit, onBack: () -> Unit) {
    var query by remember { mutableStateOf("") }
    var products by remember { mutableStateOf<List<NativeProduct>>(emptyList()) }
    var phase by remember { mutableStateOf(Phase.Ready) }
    val scope = rememberCoroutineScope()
    Column(Modifier.fillMaxSize().padding(16.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            TextLine("گەڕان", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onBack).padding(end = 8.dp))
            BasicTextField(
                value = query,
                onValueChange = { query = it },
                singleLine = true,
                textStyle = TextStyle(fontSize = 16.sp, color = Color(0xFF1C1C1E)),
                cursorBrush = SolidColor(Ocean),
                modifier = Modifier
                    .weight(1f)
                    .clip(RoundedCornerShape(24.dp))
                    .background(Color.White.copy(alpha = 0.62f))
                    .padding(horizontal = 14.dp, vertical = 14.dp),
                decorationBox = { inner ->
                    if (query.isEmpty()) TextLine("بگەڕێ بۆ بەرھەم و براند", 16, Color(0xFF6B7280), FontWeight.Medium)
                    inner()
                },
            )
        }
        Spacer(Modifier.height(8.dp))
        TextLine(
            "گەڕان",
            15,
            Color.White,
            FontWeight.SemiBold,
            Modifier
                .clip(RoundedCornerShape(20.dp))
                .background(Ocean)
                .clickable {
                    scope.launch {
                        val q = query.trim()
                        if (q.isEmpty()) {
                            products = emptyList()
                            phase = Phase.Ready
                            return@launch
                        }
                        phase = Phase.Loading
                        val result = withContext(Dispatchers.IO) {
                            runCatching { StoreJson.products(getJson("$ApiBase/api/storefront/products?q=${java.net.URLEncoder.encode(q, "UTF-8")}&page=1&pageSize=24")) }
                        }
                        result.onSuccess {
                            products = it
                            phase = Phase.Ready
                        }.onFailure { phase = Phase.Failed }
                    }
                }
                .padding(horizontal = 16.dp, vertical = 10.dp),
        )
        when (phase) {
            Phase.Loading -> TextLine("…", 16, Color(0xFF6B7280), FontWeight.Medium)
            Phase.Failed -> TextLine("نەتوانرا بەرھەمەکان باربکرێن.", 16, Color(0xFF1C1C1E), FontWeight.Medium)
            Phase.Ready -> {
                if (query.isBlank()) {
                    TextLine("بگەڕێ بۆ بەرھەم و براند", 16, Color(0xFF6B7280), FontWeight.Medium)
                } else if (products.isEmpty()) {
                    TextLine("ھیچ بەرھەمێک بۆ گەڕانەکەت نەدۆزرایەوە.", 16, Color(0xFF6B7280), FontWeight.Medium)
                } else {
                    LazyColumn { items(products) { ProductRow(it) { onProduct(it.id) } } }
                }
            }
        }
    }
}

@Composable
private fun CategoriesPage(onOpen: (String, String) -> Unit) {
    var rows by remember { mutableStateOf<List<NativeCategory>>(emptyList()) }
    var phase by remember { mutableStateOf(Phase.Loading) }
    LaunchedEffect(Unit) {
        val result = withContext(Dispatchers.IO) { runCatching { StoreJson.categories(getJson("$ApiBase/api/storefront/categories")) } }
        result.onSuccess { rows = it; phase = Phase.Ready }.onFailure { phase = Phase.Failed }
    }
    when (phase) {
        Phase.Loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { TextLine("…", 16, Color(0xFF6B7280), FontWeight.Medium) }
        Phase.Failed -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { TextLine("نەتوانرا بەرھەمەکان باربکرێن.", 16, Color(0xFF1C1C1E), FontWeight.Medium) }
        Phase.Ready -> {
            if (rows.isEmpty()) {
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    TextLine("ھێشتا ھیچ کاڵایەک لێرە دانەنراوە.", 16, Color(0xFF6B7280), FontWeight.Medium)
                }
            } else {
                LazyColumn(contentPadding = PaddingValues(16.dp)) {
                    items(rows) { row ->
                        TextLine(
                            row.title,
                            17,
                            Color(0xFF1C1C1E),
                            FontWeight.SemiBold,
                            Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(16.dp))
                                .background(Color.White)
                                .clickable { onOpen(row.id, row.title) }
                                .padding(16.dp),
                        )
                        Spacer(Modifier.height(8.dp))
                    }
                }
            }
        }
    }
}

@Composable
private fun ProductListPage(title: String, categoryId: String, onProduct: (String) -> Unit, onBack: () -> Unit) {
    var activeId by remember { mutableStateOf(categoryId) }
    var sort by remember { mutableStateOf("newest") }
    var products by remember { mutableStateOf<List<NativeProduct>>(emptyList()) }
    var phase by remember { mutableStateOf(Phase.Loading) }
    var note by remember { mutableStateOf("") }
    val scope = rememberCoroutineScope()
    val sorts = listOf("newest" to "نوێترین", "price_asc" to "نرخ: کەم بۆ زۆر", "price_desc" to "نرخ: زۆر بۆ کەم", "discount" to "باشترین داشکاندن")
    LaunchedEffect(activeId, sort) {
        phase = Phase.Loading
        val result = withContext(Dispatchers.IO) {
            runCatching {
                val id = java.net.URLEncoder.encode(activeId, "UTF-8")
                StoreJson.products(getJson("$ApiBase/api/storefront/products?categoryId=$id&sort=$sort&page=1&pageSize=24"))
            }
        }
        result.onSuccess { products = it; phase = Phase.Ready }.onFailure { phase = Phase.Failed }
    }
    Column(Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        TextLine(title, 20, Ocean, FontWeight.Bold, Modifier.clickable(onClick = onBack))
        TextLine("ھەموو بەرھەمەکان", 14, if (activeId == categoryId) Ocean else Color(0xFF1C1C1E), FontWeight.SemiBold, Modifier.clickable { activeId = categoryId })
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.horizontalScroll(rememberScrollState())) {
            sorts.forEach { (id, label) ->
                TextLine(label, 13, if (sort == id) Color.White else Color(0xFF1C1C1E), FontWeight.SemiBold, Modifier.clip(RoundedCornerShape(16.dp)).background(if (sort == id) Ocean else Color.White).clickable { sort = id }.padding(horizontal = 10.dp, vertical = 8.dp))
            }
        }
        when (phase) {
            Phase.Loading -> TextLine("…", 16, Color(0xFF6B7280), FontWeight.Medium)
            Phase.Failed -> TextLine("نەتوانرا بەرھەمەکان باربکرێن.", 16, Color(0xFF1C1C1E), FontWeight.Medium)
            Phase.Ready -> if (products.isEmpty()) {
                TextLine("ھیچ بەرھەمێک لەگەڵ ئەم فلتەرانە ناگونجێت.", 16, Color(0xFF6B7280), FontWeight.Medium)
            } else {
                products.forEach { product ->
                    ProductRow(product) { onProduct(product.id) }
                    TextLine("خستنە سەبەتە", 14, Ocean, FontWeight.SemiBold, Modifier.clickable {
                        note = ""
                        scope.launch {
                            val result = withContext(Dispatchers.IO) {
                                val body = JSONObject().put("productId", product.id).put("quantity", 1)
                                requestResult("PUT", "$ApiBase/api/storefront/cart", body)
                            }
                            note = if (result.code == 401) "بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت" else if (result.code in 200..299) "خرایە سەبەتەی کڕین" else "نەتوانرا بەرھەمەکان باربکرێن."
                        }
                    })
                }
                if (note.isNotBlank()) TextLine(note, 14, Color(0xFF6B7280), FontWeight.Medium)
            }
        }
    }
}

@Composable
private fun ProductPage(id: String, onBack: () -> Unit) {
    var product by remember { mutableStateOf<NativeProduct?>(null) }
    var phase by remember { mutableStateOf(Phase.Loading) }
    var missingProduct by remember { mutableStateOf(false) }
    LaunchedEffect(id) {
        val result = withContext(Dispatchers.IO) {
            getResult("$ApiBase/api/storefront/products/${java.net.URLEncoder.encode(id, "UTF-8")}")
        }
        if (result.code == 404) {
            phase = Phase.Failed
            product = null
            missingProduct = true
        } else if (result.code !in 200..299) {
            phase = Phase.Failed
        } else {
            product = StoreJson.product(result.body)
            phase = if (product == null) Phase.Failed else Phase.Ready
        }
    }
    Column(Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        TextLine("گەڕان", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onBack))
        if (missingProduct) {
            TextLine("ئەم بەستەرە شکاوە", 22, Color(0xFF1C1C1E), FontWeight.Bold)
            TextLine("ئەم بەستەرە دروست نییە. بگەڕێوە بۆ پەڕەی سەرەکی بۆ بەردەوامبوون لە کڕین.", 16, Color(0xFF6B7280), FontWeight.Medium)
            return@Column
        }
        when (phase) {
            Phase.Loading -> TextLine("…", 16, Color(0xFF6B7280), FontWeight.Medium)
            Phase.Failed -> TextLine("نەتوانرا بەرھەمەکان باربکرێن.", 16, Color(0xFF1C1C1E), FontWeight.Medium)
            Phase.Ready -> product?.let { item ->
                RemoteImage(item.image, item.title, Modifier.fillMaxWidth().height(220.dp).clip(RoundedCornerShape(20.dp)))
                TextLine(item.title.ifBlank { item.id }, 22, Color(0xFF1C1C1E), FontWeight.Bold)
                var wholesale by remember { mutableStateOf(false) }
                if (item.wholesale > 0) {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        TextLine("نرخی تاک", 14, if (!wholesale) Color.White else Color(0xFF1C1C1E), FontWeight.SemiBold, Modifier.clip(RoundedCornerShape(16.dp)).background(if (!wholesale) Ocean else Color.White).clickable { wholesale = false }.padding(horizontal = 12.dp, vertical = 8.dp))
                        TextLine("نرخی کۆ", 14, if (wholesale) Color.White else Color(0xFF1C1C1E), FontWeight.SemiBold, Modifier.clip(RoundedCornerShape(16.dp)).background(if (wholesale) Ocean else Color.White).clickable { wholesale = true }.padding(horizontal = 12.dp, vertical = 8.dp))
                    }
                }
                TextLine(iqd(if (wholesale && item.wholesale > 0) item.wholesale else item.price), 18, Ocean, FontWeight.Bold, tabular = true)
                TextLine("کۆگا: ${item.stock}", 14, Color(0xFF6B7280), FontWeight.SemiBold, tabular = true)
                WishButton(item.id)
                item.tiers.forEach { (qty, unit) ->
                    TextLine("لە $qty · ${iqd(unit)}", 14, Color(0xFF1C1C1E), FontWeight.Medium, tabular = true)
                }
                if (item.summary.isNotBlank()) TextLine(item.summary, 16, Color(0xFF6B7280), FontWeight.Normal)
                ProductReviewsSection(productId = item.id)
            }
        }
    }
}

@Composable
private fun BagPage(onCheckout: () -> Unit) {
    var lines by remember { mutableStateOf<List<NativeCartLine>>(emptyList()) }
    var phase by remember { mutableStateOf(AuthPhase.Loading) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(Unit) {
        val result = withContext(Dispatchers.IO) { getResult("$ApiBase/api/storefront/cart") }
        when {
            result.code == 401 || result.code == 403 -> phase = AuthPhase.SignedOut
            result.code in 200..299 -> {
                lines = StoreJson.cart(result.body)
                phase = AuthPhase.Ready
            }
            else -> phase = AuthPhase.Failed
        }
    }
    Box(Modifier.fillMaxSize().padding(24.dp), contentAlignment = Alignment.Center) {
        when (phase) {
            AuthPhase.Loading -> TextLine("…", 16, Color(0xFF6B7280), FontWeight.Medium)
            AuthPhase.SignedOut -> TextLine("بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت", 16, Color(0xFF6B7280), FontWeight.Medium, Modifier.fillMaxWidth(), TextAlign.Center)
            AuthPhase.Failed -> TextLine("نەتوانرا بەرھەمەکان باربکرێن.", 16, Color(0xFF1C1C1E), FontWeight.Medium)
            AuthPhase.Ready -> if (lines.isEmpty()) {
                TextLine("سەبەتەی کڕینەکەت بەتاڵە", 16, Color(0xFF6B7280), FontWeight.Medium)
            } else {
                LazyColumn(Modifier.fillMaxSize()) {
                    items(lines, key = { it.id }) { line ->
                        val scale by animateFloatAsState(1f, spring(dampingRatio = 0.75f), label = "qty")
                        Row(Modifier.fillMaxWidth().scale(scale).padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                TextLine(line.title.ifBlank { line.id }, 16, Color(0xFF1C1C1E), FontWeight.SemiBold)
                                TextLine(iqd(line.price), 14, Ocean, FontWeight.SemiBold, tabular = true)
                            }
                            TextLine("−", 22, Ocean, FontWeight.Bold, Modifier.clickable {
                                scope.launch { lines = setCartQuantity(line, line.quantity - 1) }
                            }.padding(8.dp))
                            TextLine("${line.quantity}", 16, Color(0xFF1C1C1E), FontWeight.Bold, tabular = true)
                            TextLine("+", 22, Ocean, FontWeight.Bold, Modifier.clickable {
                                scope.launch { lines = setCartQuantity(line, line.quantity + 1) }
                            }.padding(8.dp))
                        }
                    }
                    item {
                        TextLine("تەواوکردنی کڕین", 16, Color.White, FontWeight.SemiBold, Modifier.clip(RoundedCornerShape(24.dp)).background(Ocean).clickable(onClick = onCheckout).padding(horizontal = 16.dp, vertical = 12.dp))
                    }
                }
            }
        }
    }
}

@Composable
private fun ProfilePage(
    onLogin: () -> Unit,
    onOrders: () -> Unit,
    onCity: () -> Unit,
    onDeals: () -> Unit,
    onWishlist: () -> Unit,
    onFollowing: () -> Unit,
    onLoyalty: () -> Unit,
    onWallet: () -> Unit,
    onAddresses: () -> Unit,
    onEdit: () -> Unit,
    onNotes: () -> Unit,
    onAi: () -> Unit,
    onSettings: () -> Unit,
    onSupport: () -> Unit,
) {
    var phase by remember { mutableStateOf(AuthPhase.Loading) }
    var name by remember { mutableStateOf<String?>(null) }
    val context = androidx.compose.ui.platform.LocalContext.current
    LaunchedEffect(Unit) {
        val result = withContext(Dispatchers.IO) { getResult("$ApiBase/api/storefront/auth/me") }
        when {
            result.code == 401 || result.code == 403 -> phase = AuthPhase.SignedOut
            result.code in 200..299 -> {
                name = StoreJson.profileName(result.body)
                phase = AuthPhase.Ready
            }
            else -> phase = AuthPhase.Failed
        }
    }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(24.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        when (phase) {
            AuthPhase.Loading -> TextLine("…", 16, Color(0xFF6B7280), FontWeight.Medium)
            AuthPhase.SignedOut -> Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                TextLine("بەخێربێیت، میوان", 22, Color(0xFF1C1C1E), FontWeight.Bold)
                TextLine("بچۆ ژوورەوە بۆ ھاوکاتکردنی داواکاری و لیستی دڵخواز", 16, Color(0xFF6B7280), FontWeight.Medium, Modifier.fillMaxWidth(), TextAlign.Center)
                TextLine("چوونەژوورەوە", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onLogin))
                TextLine("شار", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onCity))
                TextLine("ئۆفەرەکان", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onDeals))
                TextLine("دڵخوازەکان", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onWishlist))
                TextLine("شوێنکەوتن", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onFollowing))
                TextLine("خاڵەکان", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onLoyalty))
                TextLine("جزدان", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onWallet))
                TextLine("ناونیشانەکان", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onAddresses))
                TextLine("ئاگادارییەکان", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onNotes))
                TextLine("یاریدەدەر", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onAi))
                TextLine("ڕێکخستن", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onSettings))
                TextLine("پشتگیری", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onSupport))
            }
            AuthPhase.Failed -> TextLine("نەتوانرا بەرھەمەکان باربکرێن.", 16, Color(0xFF1C1C1E), FontWeight.Medium)
            AuthPhase.Ready -> Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                TextLine(name ?: "Lani", 22, Color(0xFF1C1C1E), FontWeight.Bold)
                TextLine("داواکارییەکان", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onOrders))
                TextLine("شار", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onCity))
                TextLine("ئۆفەرەکان", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onDeals))
                TextLine("دڵخوازەکان", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onWishlist))
                TextLine("شوێنکەوتن", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onFollowing))
                TextLine("خاڵەکان", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onLoyalty))
                TextLine("جزدان", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onWallet))
                TextLine("ناونیشانەکان", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onAddresses))
                TextLine("دەستکاری پڕۆفایل", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onEdit))
                TextLine("ئاگادارییەکان", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onNotes))
                TextLine("یاریدەدەر", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onAi))
                TextLine("ڕێکخستن", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onSettings))
                TextLine("پشتگیری", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onSupport))
                TextLine("دەرچوون", 16, Color(0xFF1C1C1E), FontWeight.SemiBold, Modifier.clickable {
                    BuyerSession.clear(context)
                    phase = AuthPhase.SignedOut
                })
            }
        }
    }
}

@Composable
internal fun ProductRow(product: NativeProduct, onClick: () -> Unit) {
    Row(
        Modifier
            .fillMaxWidth()
            .padding(vertical = 6.dp)
            .clip(RoundedCornerShape(16.dp))
            .background(Color.White)
            .clickable(onClick = onClick)
            .padding(10.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        RemoteImage(product.image, product.title, Modifier.size(72.dp).clip(RoundedCornerShape(12.dp)))
        Column {
            TextLine(product.title.ifBlank { product.id }, 15, Color(0xFF1C1C1E), FontWeight.SemiBold)
            TextLine(iqd(product.price), 14, Ocean, FontWeight.Bold, tabular = true)
        }
    }
}

@Composable
private fun RemoteImage(url: String?, letter: String, modifier: Modifier) {
    var bitmap by remember(url) { mutableStateOf<androidx.compose.ui.graphics.ImageBitmap?>(null) }
    LaunchedEffect(url) {
        val raw = url ?: return@LaunchedEffect
        bitmap = withContext(Dispatchers.IO) {
            runCatching {
                val conn = URL(raw).openConnection() as HttpURLConnection
                conn.connectTimeout = 8000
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

@Composable
internal fun TextLine(
    text: String,
    size: Int,
    color: Color,
    weight: FontWeight,
    modifier: Modifier = Modifier,
    align: TextAlign? = null,
    tabular: Boolean = false,
) {
    androidx.compose.foundation.text.BasicText(
        text = text,
        modifier = modifier,
        style = TextStyle(
            color = color,
            fontSize = size.sp,
            fontWeight = weight,
            textAlign = align ?: TextAlign.Start,
            fontFeatureSettings = if (tabular) "tnum" else null,
        ),
    )
}

private enum class Phase { Loading, Ready, Failed }
private enum class AuthPhase { Loading, Ready, SignedOut, Failed }

internal data class NativeProduct(
    val id: String,
    val title: String,
    val price: Double,
    val image: String?,
    val summary: String,
    val wholesale: Double = 0.0,
    val stock: Int = 0,
    val tiers: List<Pair<Int, Double>> = emptyList(),
)
internal data class NativeSupplier(val id: String, val name: String, val count: Int, val image: String?)
internal data class NativeCategory(val id: String, val title: String)
internal data class NativeCartLine(
    val id: String,
    val productId: String,
    val variantId: String,
    val title: String,
    val quantity: Int,
    val price: Double,
)
internal data class HttpBody(val code: Int, val body: Any?)

internal object StoreJson {
    fun products(body: Any?): List<NativeProduct> = array(body, "items", "products").mapNotNull { parseProduct(it) }
    fun product(body: Any?): NativeProduct? {
        val obj = body as? JSONObject ?: return null
        return parseProduct(obj.optJSONObject("product") ?: obj)
    }
    fun suppliers(body: Any?): List<NativeSupplier> {
        val obj = body as? JSONObject ?: return emptyList()
        return array(obj, "suppliers").mapNotNull { row ->
            val item = row as? JSONObject ?: return@mapNotNull null
            val id = item.optString("id")
            if (id.isBlank()) return@mapNotNull null
            NativeSupplier(id, first(item, "nameCkb", "name", "nameAr", "nameEn").ifBlank { "Lani" }, item.optInt("productCount"), media(item))
        }
    }
    fun categories(body: Any?): List<NativeCategory> {
        val rows = when (body) {
            is JSONArray -> (0 until body.length()).map { body.opt(it) }
            is JSONObject -> array(body, "items", "categories")
            else -> emptyList()
        }
        val out = mutableListOf<NativeCategory>()
        fun walk(node: Any?) {
            val obj = node as? JSONObject ?: return
            val kids = obj.optJSONArray("children")
            if (kids != null && kids.length() > 0) {
                for (i in 0 until kids.length()) walk(kids.opt(i))
                return
            }
            val slug = obj.optString("slug").lowercase()
            val en = obj.optString("nameEn").lowercase()
            if (slug == "general" || en == "general") return
            val id = obj.optString("id")
            val title = first(obj, "nameCkb", "name", "nameAr", "nameEn")
            if (id.isBlank() || title.isBlank() || out.any { it.id == id }) return
            out += NativeCategory(id, title)
        }
        rows.forEach(::walk)
        return out
    }
    fun cart(body: Any?): List<NativeCartLine> = array(body, "items").mapNotNull { row ->
        val obj = row as? JSONObject ?: return@mapNotNull null
        val product = obj.optJSONObject("product") ?: obj
        val id = obj.optString("id").ifBlank { product.optString("id") }
        val productId = obj.optString("productId").ifBlank { product.optString("id") }
        if (id.isBlank() || productId.isBlank()) return@mapNotNull null
        NativeCartLine(
            id,
            productId,
            obj.optString("variantId"),
            first(product, "nameCkb", "name", "title", "nameEn"),
            obj.optInt("quantity"),
            num(obj, "price", "lineTotal"),
        )
    }
    fun profileName(body: Any?): String? {
        val obj = body as? JSONObject ?: return null
        val user = obj.optJSONObject("user") ?: obj.optJSONObject("buyer") ?: obj
        return first(user, "name", "fullName", "displayName").ifBlank { null }
    }
    private fun parseProduct(row: Any?): NativeProduct? {
        val obj = row as? JSONObject ?: return null
        val id = obj.optString("id")
        if (id.isBlank()) return null
        val tiers = mutableListOf<Pair<Int, Double>>()
        val rawTiers = obj.optJSONArray("priceTiers")
        if (rawTiers != null) {
            for (i in 0 until rawTiers.length()) {
                val tier = rawTiers.optJSONObject(i) ?: continue
                val qty = tier.optInt("minQty", tier.optInt("moq", 1)).coerceAtLeast(1)
                val unit = if (tier.has("unitPrice")) tier.optDouble("unitPrice") else tier.optDouble("price")
                if (unit > 0) tiers += qty to unit
            }
        }
        return NativeProduct(
            id,
            first(obj, "nameCkb", "name", "nameAr", "nameEn", "title"),
            num(obj, "price"),
            media(obj),
            first(obj, "summaryCkb", "summary", "summaryAr", "description"),
            obj.optDouble("wholesalePrice", 0.0),
            obj.optInt("stockTotal", obj.optInt("stock", 0)),
            tiers,
        )
    }
    private fun array(body: Any?, vararg keys: String): List<Any> {
        if (body is JSONArray) return (0 until body.length()).map { body.opt(it) }
        val obj = body as? JSONObject ?: return emptyList()
        for (key in keys) {
            val list = obj.optJSONArray(key) ?: continue
            return (0 until list.length()).map { list.opt(it) }
        }
        return emptyList()
    }
    private fun first(obj: JSONObject, vararg keys: String): String {
        for (key in keys) {
            val value = obj.optString(key).trim()
            if (value.isNotEmpty() && value != "null") return value
        }
        return ""
    }
    private fun media(obj: JSONObject): String? = first(obj, "image", "logo", "thumbnail", "coverImage").ifBlank { null }
    private fun num(obj: JSONObject, vararg keys: String): Double {
        for (key in keys) if (obj.has(key)) return obj.optDouble(key, 0.0)
        return 0.0
    }
}

internal fun iqd(value: Double): String = DisplayMoney.format(value)

private fun getJson(url: String): Any? = getResult(url).body

internal fun getResult(url: String): HttpBody {
    val conn = URL(url).openConnection() as HttpURLConnection
    return try {
        conn.connectTimeout = 20000
        conn.readTimeout = 20000
        conn.setRequestProperty("Accept", "application/json")
        val token = BuyerSession.token
        if (!token.isNullOrEmpty()) conn.setRequestProperty("Authorization", "Bearer $token")
        val code = conn.responseCode
        val stream = if (code in 200..299) conn.inputStream else conn.errorStream
        val text = stream?.bufferedReader()?.use { it.readText() }.orEmpty()
        val body: Any? = if (text.isBlank()) null else runCatching { JSONObject(text) }.getOrElse { runCatching { JSONArray(text) }.getOrNull() }
        HttpBody(code, body)
    } finally {
        conn.disconnect()
    }
}

internal fun postResult(url: String, json: JSONObject): HttpBody {
    val conn = URL(url).openConnection() as HttpURLConnection
    return try {
        conn.requestMethod = "POST"
        conn.connectTimeout = 20000
        conn.readTimeout = 20000
        conn.doOutput = true
        conn.setRequestProperty("Accept", "application/json")
        conn.setRequestProperty("Content-Type", "application/json")
        val token = BuyerSession.token
        if (!token.isNullOrEmpty()) conn.setRequestProperty("Authorization", "Bearer $token")
        conn.outputStream.use { it.write(json.toString().toByteArray(Charsets.UTF_8)) }
        val code = conn.responseCode
        val stream = if (code in 200..299) conn.inputStream else conn.errorStream
        val text = stream?.bufferedReader()?.use { it.readText() }.orEmpty()
        val body: Any? = if (text.isBlank()) null else runCatching { JSONObject(text) }.getOrNull()
        HttpBody(code, body)
    } finally {
        conn.disconnect()
    }
}

private fun putCart(line: NativeCartLine, quantity: Int): HttpBody {
    val body = JSONObject().put("productId", line.productId).put("quantity", quantity)
    if (line.variantId.isNotBlank()) body.put("variantId", line.variantId)
    val conn = URL("$ApiBase/api/storefront/cart").openConnection() as HttpURLConnection
    return try {
        conn.requestMethod = "PUT"
        conn.connectTimeout = 20000
        conn.readTimeout = 20000
        conn.doOutput = true
        conn.setRequestProperty("Accept", "application/json")
        conn.setRequestProperty("Content-Type", "application/json")
        val token = BuyerSession.token
        if (!token.isNullOrEmpty()) conn.setRequestProperty("Authorization", "Bearer $token")
        conn.outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }
        val code = conn.responseCode
        val stream = if (code in 200..299) conn.inputStream else conn.errorStream
        val text = stream?.bufferedReader()?.use { it.readText() }.orEmpty()
        val parsed: Any? = if (text.isBlank()) null else runCatching { JSONObject(text) }.getOrNull()
        HttpBody(code, parsed)
    } finally {
        conn.disconnect()
    }
}

private suspend fun setCartQuantity(line: NativeCartLine, quantity: Int): List<NativeCartLine> {
    val result = withContext(Dispatchers.IO) { putCart(line, quantity.coerceAtLeast(0)) }
    return if (result.code in 200..299) StoreJson.cart(result.body) else listOf(line)
}

internal object BuyerSession {
    var token: String? = null
        private set
    var language: String = ""
        private set
    fun load(context: android.content.Context) {
        val prefs = context.getSharedPreferences("lani_buyer", android.content.Context.MODE_PRIVATE)
        token = prefs.getString("access", null)
        language = prefs.getString("lang", "") ?: ""
    }
    fun setLanguage(context: android.content.Context, code: String) {
        language = code
        context.getSharedPreferences("lani_buyer", android.content.Context.MODE_PRIVATE).edit().putString("lang", code).apply()
    }
    fun save(context: android.content.Context, value: String) {
        token = value
        context.getSharedPreferences("lani_buyer", android.content.Context.MODE_PRIVATE).edit().putString("access", value).apply()
    }
    fun clear(context: android.content.Context) {
        token = null
        context.getSharedPreferences("lani_buyer", android.content.Context.MODE_PRIVATE).edit().remove("access").apply()
    }
    fun city(context: android.content.Context): String =
        context.getSharedPreferences("lani_buyer", android.content.Context.MODE_PRIVATE).getString("city", "Sulaymaniyah") ?: "Sulaymaniyah"
    fun setCity(context: android.content.Context, value: String) {
        context.getSharedPreferences("lani_buyer", android.content.Context.MODE_PRIVATE).edit().putString("city", value).apply()
    }
}

internal val cities = listOf(
    "Erbil" to "ھەولێر",
    "Sulaymaniyah" to "سلێمانی",
    "Duhok" to "دھۆک",
    "Halabja" to "ھەڵەبجە",
    "Baghdad" to "بەغدا",
    "Basra" to "بەسرە",
    "Najaf" to "نەجەف",
    "Karbala" to "کەربەلا",
    "Kirkuk" to "کەرکووک",
    "Mosul" to "مووسڵ",
)

@Composable
private fun LoginPage(onBack: () -> Unit) {
    val context = androidx.compose.ui.platform.LocalContext.current
    var phone by remember { mutableStateOf("") }
    var code by remember { mutableStateOf("") }
    var sent by remember { mutableStateOf(false) }
    var mfa by remember { mutableStateOf("") }
    var note by remember { mutableStateOf("") }
    val scope = rememberCoroutineScope()
    Column(Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        TextLine("گەڕانەوە", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onBack))
        TextLine("چوونەژوورەوە", 22, Color(0xFF1C1C1E), FontWeight.Bold)
        BasicTextField(value = phone, onValueChange = { phone = it }, textStyle = TextStyle(fontSize = 16.sp), modifier = Modifier.fillMaxWidth().background(Color.White, RoundedCornerShape(12.dp)).padding(12.dp))
        if (sent) {
            BasicTextField(value = code, onValueChange = { code = it }, textStyle = TextStyle(fontSize = 16.sp), modifier = Modifier.fillMaxWidth().background(Color.White, RoundedCornerShape(12.dp)).padding(12.dp))
        }
        if (note.isNotBlank()) TextLine(note, 14, Color(0xFF6B7280), FontWeight.Medium)
        TextLine(if (sent) "پشتڕاستکردنەوە" else "ناردنی کۆد", 16, Color.White, FontWeight.SemiBold, Modifier.clip(RoundedCornerShape(24.dp)).background(Ocean).clickable {
            scope.launch {
                val result = withContext(Dispatchers.IO) {
                    if (mfa.isNotEmpty()) {
                        postResult("$ApiBase/api/storefront/auth/2fa/verify", JSONObject().put("mfaToken", mfa).put("code", code))
                    } else if (!sent) {
                        postResult("$ApiBase/api/storefront/auth/send-login-otp", JSONObject().put("phone", phone.trim()).put("provider", "telegram").put("app", "buyer"))
                    } else {
                        postResult("$ApiBase/api/storefront/auth/verify-login-otp", JSONObject().put("phone", phone.trim()).put("code", code))
                    }
                }
                val obj = result.body as? JSONObject
                val nextMfa = obj?.optString("mfaToken").orEmpty()
                val access = obj?.optString("accessToken").orEmpty()
                when {
                    result.code !in 200..299 -> note = "نەتوانرا بچیتە ژوورەوە"
                    access.isNotEmpty() -> { BuyerSession.save(context, access); onBack() }
                    nextMfa.isNotEmpty() -> { mfa = nextMfa; code = ""; note = "کۆدی دووەم پێویستە" }
                    !sent -> { sent = true; note = "کۆدەکە نێردرا" }
                    else -> note = "چوونەژوورەوە تەواو نەبوو"
                }
            }
        }.padding(horizontal = 16.dp, vertical = 12.dp))
    }
}

@Composable
private fun CityPage(onBack: () -> Unit) {
    val context = androidx.compose.ui.platform.LocalContext.current
    var chosen by remember { mutableStateOf(BuyerSession.city(context)) }
    Column(Modifier.fillMaxSize().padding(16.dp)) {
        TextLine("گەڕانەوە", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onBack))
        TextLine("شار", 22, Color(0xFF1C1C1E), FontWeight.Bold)
        LazyColumn {
            items(cities) { (en, ckb) ->
                TextLine(ckb, 18, if (chosen == en) Ocean else Color(0xFF1C1C1E), FontWeight.SemiBold, Modifier.fillMaxWidth().clickable {
                    chosen = en
                    BuyerSession.setCity(context, en)
                }.padding(vertical = 12.dp))
            }
        }
    }
}

@Composable
private fun CheckoutPage(onBack: () -> Unit, onOrder: (String) -> Unit, onPay: (String, String) -> Unit) {
    val context = androidx.compose.ui.platform.LocalContext.current
    var name by remember { mutableStateOf("") }
    var phone by remember { mutableStateOf("") }
    var district by remember { mutableStateOf("") }
    var landmark by remember { mutableStateOf("") }
    var methods by remember { mutableStateOf<List<String>>(emptyList()) }
    var method by remember { mutableStateOf("") }
    var note by remember { mutableStateOf("") }
    var orderId by remember { mutableStateOf("") }
    var payUrl by remember { mutableStateOf("") }
    var holder by remember { mutableStateOf("") }
    var pan by remember { mutableStateOf("") }
    var expiry by remember { mutableStateOf("") }
    var cvc by remember { mutableStateOf("") }
    val scope = rememberCoroutineScope()
    LaunchedEffect(Unit) {
        val result = withContext(Dispatchers.IO) { getResult("$ApiBase/api/storefront/payment-methods") }
        val obj = result.body as? JSONObject
        val rows = obj?.optJSONArray("methods")
        val ids = mutableListOf<String>()
        if (rows != null) for (i in 0 until rows.length()) rows.optJSONObject(i)?.optString("id")?.takeIf { it.isNotBlank() }?.let { ids += it }
        methods = ids
        if (method.isEmpty()) method = ids.firstOrNull().orEmpty()
        if (ids.isEmpty()) note = "شێوازەکانی پارەدان نەھاتنەوە"
    }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        TextLine("گەڕانەوە", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onBack))
        TextLine("تەواوکردنی کڕین", 22, Color(0xFF1C1C1E), FontWeight.Bold)
        field(name) { name = it }
        field(phone) { phone = it }
        TextLine("شار: ${cities.firstOrNull { it.first == BuyerSession.city(context) }?.second ?: BuyerSession.city(context)}", 16, Ocean, FontWeight.SemiBold)
        field(district) { district = it }
        field(landmark) { landmark = it }
        val coupon = remember { BuyerCouponState() }
        TextLine("کۆدی کۆپۆن", 15, Color(0xFF1C1C1E), FontWeight.SemiBold)
        field(coupon.code) { coupon.edit(it) }
        TextLine(if (coupon.busy) "…" else "جێبەجێکردن", 16, Ocean, FontWeight.SemiBold, Modifier.clickable {
            scope.launch { coupon.apply() }
        })
        coupon.errorMessage?.let { TextLine(it, 14, Color(0xFF6B7280), FontWeight.Medium) }
        coupon.quote?.let { TextLine("کۆی نوێ: ${iqd(it.totalIqd.toDouble())}", 15, Color(0xFF1C1C1E), FontWeight.SemiBold, tabular = true) }
        methods.forEach { id ->
            TextLine(payLabel(id), 16, if (method == id) Color.White else Color(0xFF1C1C1E), FontWeight.SemiBold, Modifier.clip(RoundedCornerShape(16.dp)).background(if (method == id) Ocean else Color.White).clickable { method = id }.padding(12.dp))
        }
        if (note.isNotBlank()) TextLine(note, 14, Color(0xFF6B7280), FontWeight.Medium)
        if (orderId.isNotBlank()) TextLine("ژمارەی داواکاری: $orderId", 14, Color(0xFF1C1C1E), FontWeight.Medium, tabular = true)
        if (payUrl.isNotBlank()) TextLine("کردنەوەی پارەدان", 16, Ocean, FontWeight.SemiBold, Modifier.clickable {
            context.startActivity(android.content.Intent(android.content.Intent.ACTION_VIEW, android.net.Uri.parse(payUrl)))
        })
        if (method == "QI" && orderId.isNotBlank()) {
            field(holder) { holder = it }
            field(pan) { pan = it }
            field(expiry) { expiry = it }
            field(cvc) { cvc = it }
            TextLine("ناردنی کارت", 16, Color.White, FontWeight.SemiBold, Modifier.clip(RoundedCornerShape(24.dp)).background(Ocean).clickable {
                scope.launch {
                    val result = withContext(Dispatchers.IO) {
                        postResult("$ApiBase/api/storefront/orders/$orderId/qi/charge", JSONObject().put("cardHolder", holder.trim()).put("pan", pan.filter { it.isDigit() }).put("expDate", expiry.trim()).put("cvv", cvc.filter { it.isDigit() }))
                    }
                    val obj = result.body as? JSONObject
                    note = obj?.optString("status").orEmpty().ifBlank { obj?.optString("message").orEmpty() }.ifBlank { "دۆخی پارەدان نەگەڕایەوە" }
                }
            }.padding(horizontal = 16.dp, vertical = 12.dp))
        }
        TextLine("تۆمارکردنی داواکاری", 16, Color.White, FontWeight.SemiBold, Modifier.clip(RoundedCornerShape(24.dp)).background(Ocean).clickable {
            scope.launch {
                val payload = JSONObject()
                    .put("customerName", name.trim())
                    .put("phone", phone.trim())
                    .put("governorate", BuyerSession.city(context))
                    .put("district", district.trim())
                    .put("landmark", landmark.trim())
                    .put("paymentMethod", method)
                    .put("appChannel", true)
                    .put("clientChannel", "app")
                    .put("vip", false)
                    .put("qiNative", false)
                    .put("qiInAppCard", method == "QI")
                coupon.checkoutCode?.let { payload.put("couponCode", it) }
                val result = withContext(Dispatchers.IO) { postResult("$ApiBase/api/storefront/checkout", payload) }
                val obj = result.body as? JSONObject
                val order = obj?.optJSONObject("order")
                val id = order?.optString("id").orEmpty()
                if (result.code !in 200..299 || id.isBlank()) {
                    note = if (result.code == 401) "بچۆ ژوورەوە بۆ تەواوکردنی کڕین" else "تۆمارکردنی داواکاری سەرنەکەوت"
                    return@launch
                }
                orderId = id
                val payment = obj?.optJSONObject("payment")
                val web = payment?.optString("payUrl").orEmpty().ifBlank { payment?.optString("personalAppLink").orEmpty() }
                val appLink = payment?.optString("appLink").orEmpty().ifBlank { payment?.optString("deepLink").orEmpty() }
                val open = appLink.takeIf { it.isNotBlank() && !it.startsWith("http") } ?: web
                if (open.isNotBlank()) {
                    payUrl = open
                    if (open.startsWith("http")) onPay(open, id) else context.startActivity(android.content.Intent(android.content.Intent.ACTION_VIEW, android.net.Uri.parse(open)))
                    note = "بەستەری پارەدان کرایەوە. پارەدان تەواو نەبووە تا دۆخەکە بگەڕێتەوە."
                } else if (method == "COD") {
                    note = "داواکاری تۆمار کرا"
                    onOrder(id)
                } else if (method == "QI") {
                    note = "زانیاری کارت بنێرە. پارەدان خۆکار سەرکەوتوو نییە."
                } else {
                    note = "بەستەری پارەدان لە وەڵامەکەدا نەبوو"
                }
            }
        }.padding(horizontal = 16.dp, vertical = 12.dp))
    }
}

@Composable
internal fun field(value: String, onChange: (String) -> Unit) {
    BasicTextField(value = value, onValueChange = onChange, textStyle = TextStyle(fontSize = 16.sp, color = Color(0xFF1C1C1E)), modifier = Modifier.fillMaxWidth().background(Color.White, RoundedCornerShape(12.dp)).padding(12.dp))
}

private fun payLabel(id: String) = when (id) {
    "COD" -> "پارەدان لە گەیاندن"
    "FIB" -> "FIB"
    "FASTPAY" -> "FastPay"
    "ZAIN" -> "ZainCash"
    "QI" -> "SuperQi"
    else -> id
}

@Composable
private fun OrdersPage(onOpen: (String) -> Unit, onBack: () -> Unit) {
    var rows by remember { mutableStateOf<List<Pair<String, String>>>(emptyList()) }
    var failed by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        val result = withContext(Dispatchers.IO) { getResult("$ApiBase/api/storefront/orders") }
        val obj = result.body as? JSONObject
        val list = obj?.optJSONArray("items") ?: obj?.optJSONArray("orders")
        if (result.code !in 200..299 || list == null) failed = true
        else {
            val out = mutableListOf<Pair<String, String>>()
            for (i in 0 until list.length()) {
                val row = list.optJSONObject(i) ?: continue
                val id = row.optString("id").ifBlank { row.optString("orderId") }
                if (id.isBlank()) continue
                out += id to row.optString("status")
            }
            rows = out
        }
    }
    Column(Modifier.fillMaxSize().padding(16.dp)) {
        TextLine("گەڕانەوە", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onBack))
        TextLine("داواکارییەکان", 22, Color(0xFF1C1C1E), FontWeight.Bold)
        if (failed) TextLine("داواکارییەکان نەھاتنەوە.", 16, Color(0xFF1C1C1E), FontWeight.Medium)
        else if (rows.isEmpty()) TextLine("ھیچ داواکارییەک نییە", 16, Color(0xFF6B7280), FontWeight.Medium)
        else LazyColumn {
            items(rows) { (id, status) ->
                Column(Modifier.clickable { onOpen(id) }.padding(vertical = 10.dp)) {
                    TextLine(id, 14, Color(0xFF1C1C1E), FontWeight.Medium, tabular = true)
                    TextLine(status, 16, Ocean, FontWeight.SemiBold)
                }
            }
        }
    }
}

@Composable
private fun OrderPage(id: String, onReturn: (String) -> Unit, onBack: () -> Unit) {
    var status by remember { mutableStateOf("") }
    var steps by remember { mutableStateOf<List<String>>(emptyList()) }
    var failed by remember { mutableStateOf(false) }
    LaunchedEffect(id) {
        val result = withContext(Dispatchers.IO) { getResult("$ApiBase/api/storefront/orders/$id") }
        val obj = result.body as? JSONObject
        if (result.code !in 200..299 || obj == null) { failed = true; return@LaunchedEffect }
        val order = obj.optJSONObject("order") ?: obj
        status = order.optString("status")
        val tracking = order.optJSONObject("tracking") ?: obj.optJSONObject("tracking")
        val timeline = tracking?.optJSONArray("timeline") ?: tracking?.optJSONArray("events") ?: order.optJSONArray("timeline")
        val out = mutableListOf<String>()
        if (timeline != null) {
            for (i in 0 until timeline.length()) {
                val row = timeline.opt(i)
                when (row) {
                    is String -> out += row
                    is JSONObject -> {
                        val name = row.optString("status").ifBlank { row.optString("label") }
                        val note = row.optString("note")
                        if (name.isNotBlank() || note.isNotBlank()) out += if (note.isBlank()) name else "$name · $note"
                    }
                }
            }
        }
        if (out.isEmpty()) {
            val pipeline = tracking?.optJSONArray("pipeline")
            if (pipeline != null) for (i in 0 until pipeline.length()) pipeline.optString(i).takeIf { it.isNotBlank() }?.let { out += it }
        }
        steps = out
    }
    Column(Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        TextLine("گەڕانەوە", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onBack))
        if (failed) TextLine("داواکارییەکە نەھاتەوە", 16, Color(0xFF1C1C1E), FontWeight.Medium)
        else {
            TextLine(status.ifBlank { id }, 20, Color(0xFF1C1C1E), FontWeight.Bold)
            TextLine("داوای گەڕاندنەوە", 16, Ocean, FontWeight.SemiBold, Modifier.clickable { onReturn(id) })
            if (steps.isEmpty()) TextLine("ھێڵی دۆخ لە وەڵامەکەدا نەبوو", 16, Color(0xFF6B7280), FontWeight.Medium)
            steps.forEach { TextLine(it, 16, Color(0xFF1C1C1E), FontWeight.Medium) }
        }
    }
}
