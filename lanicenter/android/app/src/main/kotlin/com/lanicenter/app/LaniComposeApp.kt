package com.lanicenter.app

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

private val Ocean = Color(0xFF2563EB)
private val Canvas = Color(0xFFF2F2F7)
private val ApiBase = "http://127.0.0.1:3010"

private sealed interface Screen {
    data object Home : Screen
    data object Search : Screen
    data object Categories : Screen
    data class CategoryProducts(val id: String, val title: String) : Screen
    data class Product(val id: String) : Screen
    data object Bag : Screen
    data object Profile : Screen
}

private enum class Tab { Home, Categories, Bag, Profile }

@Composable
fun LaniComposeApp() {
    val rtl = buyerRtl()
    CompositionLocalProvider(
        LocalLayoutDirection provides if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr,
    ) {
        var stack by remember { mutableStateOf(listOf<Screen>(Screen.Home)) }
        val current = stack.last()
        val tab = when (current) {
            Screen.Home, is Screen.Search, is Screen.Product -> Tab.Home
            Screen.Categories, is Screen.CategoryProducts -> Tab.Categories
            Screen.Bag -> Tab.Bag
            Screen.Profile -> Tab.Profile
        }
        Column(Modifier.fillMaxSize().background(Canvas)) {
            Box(Modifier.weight(1f).fillMaxWidth()) {
                when (val screen = current) {
                    Screen.Home -> HomePage(onSearch = { stack = stack + Screen.Search }, onProduct = { stack = stack + Screen.Product(it) })
                    Screen.Search -> SearchPage(onProduct = { stack = stack + Screen.Product(it) }, onBack = { if (stack.size > 1) stack = stack.dropLast(1) })
                    Screen.Categories -> CategoriesPage(onOpen = { id, title -> stack = stack + Screen.CategoryProducts(id, title) })
                    is Screen.CategoryProducts -> ProductListPage(title = screen.title, categoryId = screen.id, onProduct = { stack = stack + Screen.Product(it) }, onBack = { stack = stack.dropLast(1) })
                    is Screen.Product -> ProductPage(id = screen.id, onBack = { stack = stack.dropLast(1) })
                    Screen.Bag -> BagPage()
                    Screen.Profile -> ProfilePage()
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
    }
}

private fun buyerRtl(): Boolean {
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
private fun HomePage(onSearch: () -> Unit, onProduct: (String) -> Unit) {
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
            item {
                TextLine(
                    "ئەم بەشە بەم زووانە بە تەواوی چالاک دەبێت، ئێستا دەتوانیت کاتالۆگی Lani بگەڕێیت.",
                    16,
                    Color(0xFF6B7280),
                    FontWeight.Medium,
                )
            }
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
                                        .background(Color.White),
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
    var products by remember { mutableStateOf<List<NativeProduct>>(emptyList()) }
    var phase by remember { mutableStateOf(Phase.Loading) }
    LaunchedEffect(categoryId) {
        val result = withContext(Dispatchers.IO) {
            runCatching {
                StoreJson.products(getJson("$ApiBase/api/storefront/products?categoryId=${java.net.URLEncoder.encode(categoryId, "UTF-8")}&page=1&pageSize=24"))
            }
        }
        result.onSuccess { products = it; phase = Phase.Ready }.onFailure { phase = Phase.Failed }
    }
    Column(Modifier.fillMaxSize().padding(16.dp)) {
        TextLine(title, 20, Ocean, FontWeight.Bold, Modifier.clickable(onClick = onBack))
        when (phase) {
            Phase.Loading -> TextLine("…", 16, Color(0xFF6B7280), FontWeight.Medium)
            Phase.Failed -> TextLine("نەتوانرا بەرھەمەکان باربکرێن.", 16, Color(0xFF1C1C1E), FontWeight.Medium)
            Phase.Ready -> if (products.isEmpty()) {
                TextLine("ھێشتا ھیچ کاڵایەک لێرە دانەنراوە.", 16, Color(0xFF6B7280), FontWeight.Medium)
            } else {
                LazyVerticalGrid(columns = GridCells.Fixed(2), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    items(products) { ProductRow(it) { onProduct(it.id) } }
                }
            }
        }
    }
}

@Composable
private fun ProductPage(id: String, onBack: () -> Unit) {
    var product by remember { mutableStateOf<NativeProduct?>(null) }
    var phase by remember { mutableStateOf(Phase.Loading) }
    LaunchedEffect(id) {
        val result = withContext(Dispatchers.IO) {
            runCatching { StoreJson.product(getJson("$ApiBase/api/storefront/products/${java.net.URLEncoder.encode(id, "UTF-8")}")) }
        }
        result.onSuccess { product = it; phase = if (it == null) Phase.Failed else Phase.Ready }.onFailure { phase = Phase.Failed }
    }
    Column(Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        TextLine("گەڕان", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onBack))
        when (phase) {
            Phase.Loading -> TextLine("…", 16, Color(0xFF6B7280), FontWeight.Medium)
            Phase.Failed -> TextLine("نەتوانرا بەرھەمەکان باربکرێن.", 16, Color(0xFF1C1C1E), FontWeight.Medium)
            Phase.Ready -> product?.let { item ->
                RemoteImage(item.image, item.title, Modifier.fillMaxWidth().height(220.dp).clip(RoundedCornerShape(20.dp)))
                TextLine(item.title.ifBlank { item.id }, 22, Color(0xFF1C1C1E), FontWeight.Bold)
                TextLine(iqd(item.price), 18, Ocean, FontWeight.Bold, tabular = true)
                if (item.summary.isNotBlank()) TextLine(item.summary, 16, Color(0xFF6B7280), FontWeight.Normal)
            }
        }
    }
}

@Composable
private fun BagPage() {
    var lines by remember { mutableStateOf<List<NativeCartLine>>(emptyList()) }
    var phase by remember { mutableStateOf(AuthPhase.Loading) }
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
                    items(lines) { line ->
                        Column(Modifier.padding(vertical = 8.dp)) {
                            TextLine(line.title.ifBlank { line.id }, 16, Color(0xFF1C1C1E), FontWeight.SemiBold)
                            TextLine("${line.quantity} · ${iqd(line.price)}", 14, Ocean, FontWeight.SemiBold, tabular = true)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun ProfilePage() {
    var phase by remember { mutableStateOf(AuthPhase.Loading) }
    var name by remember { mutableStateOf<String?>(null) }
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
    Box(Modifier.fillMaxSize().padding(24.dp), contentAlignment = Alignment.Center) {
        when (phase) {
            AuthPhase.Loading -> TextLine("…", 16, Color(0xFF6B7280), FontWeight.Medium)
            AuthPhase.SignedOut -> Column(horizontalAlignment = Alignment.CenterHorizontally) {
                TextLine("بەخێربێیت، میوان", 22, Color(0xFF1C1C1E), FontWeight.Bold)
                TextLine("بچۆ ژوورەوە بۆ ھاوکاتکردنی داواکاری و لیستی دڵخواز", 16, Color(0xFF6B7280), FontWeight.Medium, Modifier.fillMaxWidth(), TextAlign.Center)
            }
            AuthPhase.Failed -> TextLine("نەتوانرا بەرھەمەکان باربکرێن.", 16, Color(0xFF1C1C1E), FontWeight.Medium)
            AuthPhase.Ready -> TextLine(name ?: "Lani", 22, Color(0xFF1C1C1E), FontWeight.Bold)
        }
    }
}

@Composable
private fun ProductRow(product: NativeProduct, onClick: () -> Unit) {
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
private fun TextLine(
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

private data class NativeProduct(val id: String, val title: String, val price: Double, val image: String?, val summary: String)
private data class NativeSupplier(val id: String, val name: String, val count: Int, val image: String?)
private data class NativeCategory(val id: String, val title: String)
private data class NativeCartLine(val id: String, val title: String, val quantity: Int, val price: Double)
private data class HttpBody(val code: Int, val body: Any?)

private object StoreJson {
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
        if (id.isBlank()) return@mapNotNull null
        NativeCartLine(id, first(product, "nameCkb", "name", "title", "nameEn"), obj.optInt("quantity"), num(obj, "price", "lineTotal"))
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
        return NativeProduct(id, first(obj, "nameCkb", "name", "nameAr", "nameEn", "title"), num(obj, "price"), media(obj), first(obj, "summaryCkb", "summary", "summaryAr", "description"))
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

private fun iqd(value: Double): String {
    val format = NumberFormat.getIntegerInstance(Locale.US)
    return "${format.format(value)} دینار"
}

private fun getJson(url: String): Any? = getResult(url).body

private fun getResult(url: String): HttpBody {
    val conn = URL(url).openConnection() as HttpURLConnection
    return try {
        conn.connectTimeout = 20000
        conn.readTimeout = 20000
        conn.setRequestProperty("Accept", "application/json")
        val code = conn.responseCode
        val stream = if (code in 200..299) conn.inputStream else conn.errorStream
        val text = stream?.bufferedReader()?.use { it.readText() }.orEmpty()
        val body: Any? = if (text.isBlank()) null else runCatching { JSONObject(text) }.getOrElse { runCatching { JSONArray(text) }.getOrNull() }
        HttpBody(code, body)
    } finally {
        conn.disconnect()
    }
}
