package com.lanicenter.supplier.charts

import android.provider.Settings
import android.view.HapticFeedbackConstants
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.drag
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.supervisorScope
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.SocketTimeoutException
import java.net.URL
import java.net.URLEncoder
import java.text.NumberFormat
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import kotlin.coroutines.coroutineContext
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.roundToInt

// Sales chart, top products, and low stock for Lani Supplier.
// GET /api/reports/sales
// GET /api/reports/top-products
// GET /api/products/low-stock

object SupplierCharts {
    const val host = "https://api.lanicenter.com"
    const val salesPath = "/api/reports/sales"
    const val topProductsPath = "/api/reports/top-products"
    const val lowStockPath = "/api/products/low-stock"
    const val dashboardSalesDays = 14
    const val dashboardTopDays = 30
    const val dashboardTopShown = 5
    val reportDays = listOf(7, 30, 90)
    const val reportTopShown = 10
    const val lowStockThreshold = 5
    const val lowStockLimit = 8
}

private val EaseOutCubic = CubicBezierEasing(0.215f, 0.61f, 0.355f, 1f)
private val Tabular = TextStyle(fontFeatureSettings = "tnum")
private val CardShape = RoundedCornerShape(16.dp)

private val CanvasBg = Color(0xFFF2F2F7)
private val Emerald = Color(0xFF0F766E)
private val EmeraldSoft = Color(0xFFF0FDFA)
private val Success = Color(0xFF059669)
private val Warning = Color(0xFFD97706)
private val WarningSoft = Color(0xFFFFF7ED)
private val Ink = Color(0xFF000000)
private val Ink2 = Color(0xFF3C3C43)
private val Muted = Color(0x993C3C43)
private val Shimmer = Color(0xFFD8D8DE)
private val Grid = Color(0x293C3C43)
private val Baseline = Color(0x473C3C43)

private object SupplierChartCopy {
    fun text(key: String, lang: String): String {
        val code = if (table.containsKey(lang)) lang else "ckb"
        return table[code]?.get(key) ?: table["ckb"]?.get(key) ?: table["en"]?.get(key) ?: key
    }

    fun days(count: Int, lang: String): String = text("days_n", lang).replace("{n}", count.toString())

    private val table = mapOf(
        "en" to mapOf(
            "sales_activity" to "Sales activity",
            "sales_activity_hint" to "Last 14 days",
            "top_products" to "Top products",
            "low_stock" to "Low stock",
            "low_stock_empty" to "No low-stock products",
            "orders_count" to "Orders",
            "empty" to "Nothing here yet",
            "retry" to "Retry",
            "stock" to "Stock",
            "revenue" to "Revenue (IQD)",
            "aov" to "Avg order",
            "days_n" to "{n} days",
            "reports" to "Reports",
            "err_generic" to "Something went wrong. Try again.",
            "err_network" to "Network problem. Please try again.",
            "err_timeout" to "The server took too long. Please try again.",
            "err_unauthorized" to "Please sign in again.",
        ),
        "ckb" to mapOf(
            "sales_activity" to "چالاکی فرۆشتن",
            "sales_activity_hint" to "دوایین 14 ڕۆژ",
            "top_products" to "پڕفرۆشترین بەرھەمەکان",
            "low_stock" to "کەمی کۆگا",
            "low_stock_empty" to "ھیچ بەرھەمێک لە کۆگادا کەم نییە",
            "orders_count" to "داواکارییەکان",
            "empty" to "ھیچ شتێک نییە",
            "retry" to "ھەوڵ بدەرەوە",
            "stock" to "کۆگا",
            "revenue" to "داھات (دینار)",
            "aov" to "ناوەندی داواکاری",
            "days_n" to "{n} ڕۆژ",
            "reports" to "ڕاپۆرتەکان",
            "err_generic" to "ھەڵەیەک ڕوویدا. دووبارە ھەوڵ بدە.",
            "err_network" to "کێشەی تۆڕ. دووبارە ھەوڵبدە.",
            "err_timeout" to "سێرڤەر زۆر دواکەوت. دووبارە ھەوڵبدە.",
            "err_unauthorized" to "تکایە دووبارە بچۆ ژوورەوە.",
        ),
        "bad" to mapOf(
            "sales_activity" to "چالاکی فرۆشتن",
            "sales_activity_hint" to "دوایین ١٤ ڕۆژ",
            "top_products" to "پڕفرۆشترین بەرھەم",
            "low_stock" to "کەمی کۆگا",
            "low_stock_empty" to "ھیچ بەرھەمێک ژ کۆگادا کەم نییە",
            "orders_count" to "داخوازی",
            "empty" to "ھیچ شتێک نییە",
            "retry" to "ھەوڵ بدەرەوە",
            "stock" to "کۆگا",
            "revenue" to "داھات (دینار)",
            "aov" to "ناوەندی داخوازی",
            "days_n" to "{n} ڕۆژ",
            "reports" to "ڕاپۆرتێن",
            "err_generic" to "ھەڵەیەک ڕوویدا. ژنوو ھەوڵ بدە.",
            "err_network" to "کێشەی تۆڕ. ژنوو ھەول بدە.",
            "err_timeout" to "سێرڤەر گەلەک درەنگ کەت. ژنوو ھەول بدە.",
            "err_unauthorized" to "ھیڤی دکەم ژنوو بچە ژوورێ.",
        ),
        "ar" to mapOf(
            "sales_activity" to "نشاط المبيعات",
            "sales_activity_hint" to "آخر 14 يوماً",
            "top_products" to "أفضل المنتجات",
            "low_stock" to "مخزون منخفض",
            "low_stock_empty" to "لا منتجات منخفضة المخزون",
            "orders_count" to "الطلبات",
            "empty" to "لا يوجد شيء بعد",
            "retry" to "إعادة المحاولة",
            "stock" to "المخزون",
            "revenue" to "الإيرادات (د.ع)",
            "aov" to "متوسط الطلب",
            "days_n" to "{n} أيام",
            "reports" to "التقارير",
            "err_generic" to "حدث خطأ. حاول مرة أخرى.",
            "err_network" to "مشكلة في الشبكة. حاول مرة أخرى.",
            "err_timeout" to "استغرق الخادم وقتاً طويلاً. حاول مرة أخرى.",
            "err_unauthorized" to "يرجى تسجيل الدخول مرة أخرى.",
        ),
    )
}

private fun formatIqd(amount: Double): String {
    val safe = if (amount.isFinite()) amount else 0.0
    val format = NumberFormat.getIntegerInstance(Locale.US)
    format.maximumFractionDigits = 0
    format.isGroupingUsed = true
    return "\u2066${format.format(Math.round(safe))} IQD\u2069"
}

private fun compactIqd(value: Double): String {
    if (!value.isFinite()) return "0"
    val magnitude = abs(value)
    if (magnitude >= 1_000_000) {
        val scaled = value / 1_000_000.0
        val digits = if (abs(scaled) >= 10) String.format(Locale.US, "%.0f", scaled) else String.format(Locale.US, "%.1f", scaled)
        return "${digits}M"
    }
    if (magnitude >= 1_000) {
        val scaled = value / 1_000.0
        val digits = if (abs(scaled) >= 10) String.format(Locale.US, "%.0f", scaled) else String.format(Locale.US, "%.1f", scaled)
        return "${digits}K"
    }
    return Math.round(value).toString()
}

class SupplierChartsException(val key: String) : Exception()

sealed class SupplierChartLoad<out T> {
    data object Loading : SupplierChartLoad<Nothing>()
    data class Failed(val key: String) : SupplierChartLoad<Nothing>()
    data class Ready<T>(val value: T) : SupplierChartLoad<T>()
}

data class SalesPoint(
    val label: String,
    val orders: Int,
    val revenueIqd: Double?,
    val revenue: Double?,
    val ordersPlot: Double?,
    val y: Double?,
) {
    fun plot(strictRevenue: Boolean): Double {
        if (strictRevenue) return revenueIqd ?: 0.0
        revenueIqd?.let { return it }
        revenue?.let { return it }
        ordersPlot?.let { return it }
        y?.let { return it }
        return 0.0
    }
}

data class SalesTrend(val percent: Double, val up: Boolean)

data class SalesReport(
    val revenueIqd: Double,
    val totalOrders: Int,
    val aovIqd: Double,
    val series: List<SalesPoint>,
) {
    fun totalIqd(strictRevenue: Boolean): Double {
        if (revenueIqd > 0) return revenueIqd
        return series.sumOf { it.plot(strictRevenue) }
    }

    fun orderCount(): Int {
        if (totalOrders > 0) return totalOrders
        return series.sumOf { it.orders }
    }

    fun trend(strictRevenue: Boolean): SalesTrend? {
        val values = series.map { it.plot(strictRevenue) }
        if (values.size < 4) return null
        val mid = values.size / 2
        val first = values.subList(0, mid).sum()
        val second = values.subList(mid, values.size).sum()
        if (first > 0) {
            val percent = ((second - first) / first) * 100
            return SalesTrend(percent, percent >= 0)
        }
        if (second > 0) return SalesTrend(100.0, true)
        return null
    }
}

data class TopProduct(
    val id: String,
    val name: String,
    val sku: String,
    val qty: Int,
    val revenueIqd: Double,
)

data class LowStockProduct(
    val id: String,
    val nameEn: String,
    val nameCkb: String,
    val nameAr: String,
    val stock: Int,
) {
    fun name(lang: String): String {
        val picked = when (lang) {
            "en" -> firstFilled(nameEn, nameCkb, nameAr)
            "ar" -> firstFilled(nameAr, nameEn, nameCkb)
            else -> firstFilled(nameCkb, nameEn, nameAr)
        }
        return picked
    }
}

class SupplierChartsClient(private val token: String, private val lang: String) {
    fun salesReport(from: Date, to: Date, groupBy: String = "day"): SalesReport {
        val json = get(
            SupplierCharts.salesPath,
            linkedMapOf(
                "from" to isoUtc(from),
                "to" to isoUtc(to),
                "groupBy" to groupBy,
            ),
        )
        val root = json as? JSONObject ?: throw SupplierChartsException("err_generic")
        val revenue = asDouble(jsonValue(root, "revenueIqd"))
        val orders = asInt(jsonValue(root, "totalOrders"))
        val aov = jsonValue(root, "aovIqd")?.let { asDouble(it) } ?: if (orders > 0) revenue / orders else 0.0
        val raw = seriesArray(root)
        val series = ArrayList<SalesPoint>()
        for (index in 0 until raw.length()) {
            val row = raw.optJSONObject(index) ?: continue
            val orderRaw = jsonValue(row, "orders")
            series.add(
                SalesPoint(
                    label = shortDay(labelRaw(row), lang),
                    orders = asInt(orderRaw),
                    revenueIqd = jsonValue(row, "revenueIqd")?.let { asDouble(it) },
                    revenue = jsonValue(row, "revenue")?.let { asDouble(it) },
                    ordersPlot = orderRaw?.let { asDouble(it) },
                    y = jsonValue(row, "y")?.let { asDouble(it) },
                ),
            )
        }
        return SalesReport(revenue, orders, aov, series)
    }

    fun topProductsReport(from: Date, to: Date): List<TopProduct> {
        val json = get(
            SupplierCharts.topProductsPath,
            linkedMapOf("from" to isoUtc(from), "to" to isoUtc(to)),
        )
        return rows(json).mapIndexed { index, row ->
            val productId = asString(jsonValue(row, "productId"))
            val sku = asString(jsonValue(row, "sku"))
            val name = asString(jsonValue(row, "name"))
            val base = productId.ifEmpty { sku.ifEmpty { name } }
            val revenue = jsonValue(row, "revenueIqd")?.let { asDouble(it) } ?: asDouble(jsonValue(row, "revenue"))
            TopProduct("$base#$index", name, sku, asInt(jsonValue(row, "qty")), revenue)
        }
    }

    fun listLowStock(threshold: Int = 5, limit: Int = 8): List<LowStockProduct> {
        val json = get(
            SupplierCharts.lowStockPath,
            linkedMapOf("threshold" to threshold.toString(), "limit" to limit.toString()),
        )
        return rows(json).mapIndexed { index, row ->
            val sku = asString(jsonValue(row, "sku"))
            val rawId = asString(jsonValue(row, "id"))
            val publicId = sku.ifEmpty { rawId }
            LowStockProduct(
                id = "$publicId#$index",
                nameEn = asString(jsonValue(row, "nameEn")),
                nameCkb = asString(jsonValue(row, "nameCkb")),
                nameAr = asString(jsonValue(row, "nameAr")),
                stock = stockCount(row),
            )
        }
    }

    private fun get(path: String, query: Map<String, String>): Any {
        val bearer = token.trim()
        if (bearer.isEmpty()) throw SupplierChartsException("err_unauthorized")
        val connection = (url(path, query).openConnection() as HttpURLConnection).apply {
            requestMethod = "GET"
            connectTimeout = 45_000
            readTimeout = 60_000
            useCaches = false
            instanceFollowRedirects = true
            setRequestProperty("Accept", "application/json")
            setRequestProperty("Accept-Language", lang.ifBlank { "ckb" })
            setRequestProperty("X-Client", "lanicenter-supplier-flutter")
            setRequestProperty("User-Agent", "LaniSupplier/1.0.47+52 (android)")
            setRequestProperty("Authorization", "Bearer $bearer")
        }
        try {
            val code = connection.responseCode
            if (code == 401 || code == 403) throw SupplierChartsException("err_unauthorized")
            if (code == 502 || code == 503 || code == 504 || code == 520 || code == 522 || code == 523 || code == 530) {
                throw SupplierChartsException("err_network")
            }
            if (code !in 200..299) throw SupplierChartsException("err_generic")
            val text = connection.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
            return parseBody(text)
        } catch (e: SupplierChartsException) {
            throw e
        } catch (e: SocketTimeoutException) {
            throw SupplierChartsException("err_timeout")
        } catch (e: Exception) {
            throw SupplierChartsException("err_network")
        } finally {
            connection.disconnect()
        }
    }
}

@Composable
fun SupplierDashboardCharts(
    token: String,
    lang: String,
    onOpenProducts: () -> Unit = {},
) {
    val model = remember { SupplierDashboardChartsModel() }
    val scope = rememberCoroutineScope()
    val view = LocalView.current
    LaunchedEffect(token, lang) { model.load(token, lang) }
    Column(
        Modifier
            .fillMaxSize()
            .background(CanvasBg)
            .verticalScroll(rememberScrollState())
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        LoadBody(model.sales, lang, 160.dp) { scope.launch { model.retrySales() } } { report ->
            SalesCard(
                report = report,
                lang = lang,
                strictRevenue = false,
                title = SupplierChartCopy.text("sales_activity", lang),
                hint = SupplierChartCopy.text("sales_activity_hint", lang),
                badge = null,
                plotHeight = 140,
                showsDates = true,
                fullTooltip = false,
                minimumPoints = 1,
                showsTrend = true,
                showsStats = false,
            )
        }
        LoadBody(model.top, lang, 52.dp) { scope.launch { model.retryTop() } } { items ->
            TopProductsCard(
                items = items,
                lang = lang,
                limit = SupplierCharts.dashboardTopShown,
                showsRank = false,
                showsSku = false,
                onOpen = {
                    view.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
                    onOpenProducts()
                },
            )
        }
        LoadBody(model.low, lang, 52.dp) { scope.launch { model.retryLow() } } { items ->
            LowStockCard(items, lang) {
                view.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
                onOpenProducts()
            }
        }
    }
}

@Composable
fun SupplierReportCharts(token: String, lang: String) {
    val model = remember { SupplierReportChartsModel() }
    val scope = rememberCoroutineScope()
    LaunchedEffect(token, lang) { model.load(token, lang) }
    Column(
        Modifier
            .fillMaxSize()
            .background(CanvasBg)
            .verticalScroll(rememberScrollState())
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text(
            SupplierChartCopy.text("reports", lang),
            color = Ink,
            fontSize = 28.sp,
            fontWeight = FontWeight.Bold,
        )
        Row(
            Modifier
                .fillMaxWidth()
                .height(48.dp)
                .horizontalScroll(rememberScrollState()),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            SupplierCharts.reportDays.forEach { days ->
                val selected = model.range == days
                Text(
                    SupplierChartCopy.days(days, lang),
                    color = if (selected) Color.White else Emerald,
                    fontSize = 14.sp,
                    fontWeight = FontWeight.SemiBold,
                    style = Tabular,
                    modifier = Modifier
                        .shadow(if (selected) 0.dp else 2.dp, RoundedCornerShape(999.dp))
                        .clip(RoundedCornerShape(999.dp))
                        .background(if (selected) Emerald else Color.White)
                        .clickable(role = Role.Button) { scope.launch { model.setRange(days) } }
                        .padding(horizontal = 14.dp, vertical = 8.dp)
                        .heightIn(min = 20.dp),
                )
            }
        }
        LoadBody(model.sales, lang, 200.dp) { scope.launch { model.retrySales() } } { report ->
            SalesCard(
                report = report,
                lang = lang,
                strictRevenue = true,
                title = SupplierChartCopy.text("revenue", lang),
                hint = null,
                badge = SupplierChartCopy.days(model.range, lang),
                plotHeight = 200,
                showsDates = false,
                fullTooltip = true,
                minimumPoints = 2,
                showsTrend = false,
                showsStats = true,
            )
        }
        LoadBody(model.top, lang, 52.dp) { scope.launch { model.retryTop() } } { items ->
            TopProductsCard(
                items = items,
                lang = lang,
                limit = SupplierCharts.reportTopShown,
                showsRank = true,
                showsSku = true,
                onOpen = null,
            )
        }
    }
}

class SupplierDashboardChartsModel {
    var sales by mutableStateOf<SupplierChartLoad<SalesReport>>(SupplierChartLoad.Loading)
    var top by mutableStateOf<SupplierChartLoad<List<TopProduct>>>(SupplierChartLoad.Loading)
    var low by mutableStateOf<SupplierChartLoad<List<LowStockProduct>>>(SupplierChartLoad.Loading)
    private var token = ""
    private var lang = "ckb"
    private var ticket = 0

    suspend fun load(token: String, lang: String) {
        store(token, lang)
        val current = bump()
        sales = keep(sales)
        top = keep(top)
        low = keep(low)
        val client = client()
        val salesWindow = chartWindow(SupplierCharts.dashboardSalesDays)
        val topWindow = chartWindow(SupplierCharts.dashboardTopDays)
        supervisorScope {
            launch { readSales(current, client, salesWindow) }
            launch { readTop(current, client, topWindow) }
            launch { readLow(current, client) }
        }
    }

    suspend fun retrySales() {
        sales = SupplierChartLoad.Loading
        readSales(bump(), client(), chartWindow(SupplierCharts.dashboardSalesDays))
    }

    suspend fun retryTop() {
        top = SupplierChartLoad.Loading
        readTop(bump(), client(), chartWindow(SupplierCharts.dashboardTopDays))
    }

    suspend fun retryLow() {
        low = SupplierChartLoad.Loading
        readLow(bump(), client())
    }

    private suspend fun readSales(current: Int, client: SupplierChartsClient, window: Pair<Date, Date>) {
        publish(current, { ticket }, { sales = it }) {
            client.salesReport(window.first, window.second, "day")
        }
    }

    private suspend fun readTop(current: Int, client: SupplierChartsClient, window: Pair<Date, Date>) {
        publish(current, { ticket }, { top = it }) { client.topProductsReport(window.first, window.second) }
    }

    private suspend fun readLow(current: Int, client: SupplierChartsClient) {
        publish(current, { ticket }, { low = it }) {
            client.listLowStock(SupplierCharts.lowStockThreshold, SupplierCharts.lowStockLimit)
        }
    }

    private fun store(token: String, lang: String) {
        this.token = token.trim()
        this.lang = lang.trim().ifEmpty { "ckb" }
    }

    private fun client() = SupplierChartsClient(token, lang)

    private fun bump(): Int {
        ticket += 1
        return ticket
    }
}

class SupplierReportChartsModel {
    var range by mutableStateOf(30)
    var sales by mutableStateOf<SupplierChartLoad<SalesReport>>(SupplierChartLoad.Loading)
    var top by mutableStateOf<SupplierChartLoad<List<TopProduct>>>(SupplierChartLoad.Loading)
    private var token = ""
    private var lang = "ckb"
    private var ticket = 0

    suspend fun load(token: String, lang: String) {
        store(token, lang)
        val current = bump()
        sales = keep(sales)
        top = keep(top)
        fetch(current)
    }

    suspend fun setRange(days: Int) {
        if (!SupplierCharts.reportDays.contains(days) || days == range) return
        range = days
        sales = SupplierChartLoad.Loading
        top = SupplierChartLoad.Loading
        fetch(bump())
    }

    suspend fun retrySales() {
        sales = SupplierChartLoad.Loading
        val current = bump()
        publish(current, { ticket }, { sales = it }) {
            val window = chartWindow(range)
            client().salesReport(window.first, window.second, "day")
        }
    }

    suspend fun retryTop() {
        top = SupplierChartLoad.Loading
        val current = bump()
        publish(current, { ticket }, { top = it }) {
            val window = chartWindow(range)
            client().topProductsReport(window.first, window.second)
        }
    }

    private suspend fun fetch(current: Int) {
        val api = client()
        val window = chartWindow(range)
        supervisorScope {
            launch {
                publish(current, { ticket }, { sales = it }) { api.salesReport(window.first, window.second, "day") }
            }
            launch {
                publish(current, { ticket }, { top = it }) { api.topProductsReport(window.first, window.second) }
            }
        }
    }

    private fun store(token: String, lang: String) {
        this.token = token.trim()
        this.lang = lang.trim().ifEmpty { "ckb" }
    }

    private fun client() = SupplierChartsClient(token, lang)

    private fun bump(): Int {
        ticket += 1
        return ticket
    }
}

@Composable
private fun SalesCard(
    report: SalesReport,
    lang: String,
    strictRevenue: Boolean,
    title: String,
    hint: String?,
    badge: String?,
    plotHeight: Int,
    showsDates: Boolean,
    fullTooltip: Boolean,
    minimumPoints: Int,
    showsTrend: Boolean,
    showsStats: Boolean,
) {
    val values = report.series.map { it.plot(strictRevenue) }
    ChartCard(spacedBy = 14) {
        Row(verticalAlignment = Alignment.Top) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(title, color = Ink, fontSize = 17.sp, fontWeight = FontWeight.Bold, maxLines = 2)
                if (hint != null) {
                    Text(hint, color = Muted, fontSize = 12.5.sp, maxLines = 2)
                }
            }
            if (badge != null) {
                Spacer(Modifier.width(8.dp))
                Text(
                    badge,
                    color = Emerald,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold,
                    style = Tabular,
                    modifier = Modifier
                        .clip(RoundedCornerShape(999.dp))
                        .background(EmeraldSoft)
                        .padding(horizontal = 10.dp, vertical = 5.dp),
                )
            }
            if (showsTrend) {
                val trend = report.trend(strictRevenue)
                if (trend != null) {
                    Spacer(Modifier.width(8.dp))
                    TrendPill(trend)
                }
            }
        }
        if (showsStats) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Stat(Modifier.weight(1f), SupplierChartCopy.text("revenue", lang), formatIqd(report.totalIqd(true)))
                Stat(Modifier.weight(1f), SupplierChartCopy.text("orders_count", lang), report.orderCount().toString())
                Stat(Modifier.weight(1f), SupplierChartCopy.text("aov", lang), formatIqd(report.aovIqd))
            }
        } else {
            Text(
                formatIqd(report.totalIqd(strictRevenue)),
                color = Ink,
                fontSize = 22.sp,
                fontWeight = FontWeight.ExtraBold,
                letterSpacing = (-0.6).sp,
                maxLines = 1,
                style = Tabular,
            )
            Text(
                "${SupplierChartCopy.text("orders_count", lang)}: ${report.orderCount()}",
                color = Ink2,
                fontSize = 13.sp,
                fontWeight = FontWeight.Medium,
                style = Tabular,
            )
        }
        if (values.size < minimumPoints) {
            Text(
                SupplierChartCopy.text("empty", lang),
                color = Muted,
                fontSize = 15.sp,
                modifier = Modifier.heightIn(min = if (minimumPoints > 1) 80.dp else 28.dp),
            )
        } else {
            SupplierLinePlot(
                values = values,
                labels = report.series.map { it.label },
                height = plotHeight,
                showsDates = showsDates,
                tooltip = { index ->
                    val amount = values[index]
                    if (fullTooltip) {
                        formatIqd(amount)
                    } else {
                        val day = report.series.getOrNull(index)?.label.orEmpty()
                        val compact = compactIqd(amount)
                        if (day.isEmpty()) compact else "$day\n$compact"
                    }
                },
                accessibilityText = formatIqd(report.totalIqd(strictRevenue)),
            )
        }
    }
}

@Composable
private fun TopProductsCard(
    items: List<TopProduct>,
    lang: String,
    limit: Int,
    showsRank: Boolean,
    showsSku: Boolean,
    onOpen: (() -> Unit)?,
) {
    val shown = items.take(limit)
    ChartCard(spacedBy = 8) {
        Text(SupplierChartCopy.text("top_products", lang), color = Ink, fontSize = 17.sp, fontWeight = FontWeight.Bold)
        if (shown.isEmpty()) {
            Text(SupplierChartCopy.text("empty", lang), color = Muted, fontSize = 15.sp)
        } else {
            shown.forEachIndexed { index, item ->
                key(item.id) {
                    ProductRow(
                        title = item.name,
                        subtitle = productSubtitle(item, lang, showsSku),
                        trailing = formatIqd(item.revenueIqd),
                        leading = if (showsRank) {
                            { RankBadge(index + 1) }
                        } else {
                            null
                        },
                        last = index == shown.lastIndex,
                        onOpen = onOpen,
                    )
                }
            }
        }
    }
}

@Composable
private fun LowStockCard(items: List<LowStockProduct>, lang: String, onOpen: () -> Unit) {
    ChartCard(spacedBy = 8) {
        Text(SupplierChartCopy.text("low_stock", lang), color = Ink, fontSize = 17.sp, fontWeight = FontWeight.Bold)
        if (items.isEmpty()) {
            Text(SupplierChartCopy.text("low_stock_empty", lang), color = Muted, fontSize = 15.sp)
        } else {
            items.forEachIndexed { index, item ->
                key(item.id) {
                    ProductRow(
                        title = item.name(lang),
                        subtitle = "${SupplierChartCopy.text("stock", lang)}: ${item.stock}",
                        trailing = null,
                        leading = { WarningMark() },
                        badge = item.stock.toString(),
                        last = index == items.lastIndex,
                        onOpen = onOpen,
                    )
                }
            }
        }
    }
}

@Composable
private fun SupplierLinePlot(
    values: List<Double>,
    labels: List<String>,
    height: Int,
    showsDates: Boolean,
    tooltip: (Int) -> String,
    accessibilityText: String,
) {
    val reduceMotion = reduceMotion()
    val measurer = rememberTextMeasurer()
    val signature = values.joinToString(",") { String.format(Locale.US, "%.4f", it) }
    var target by remember(signature) { mutableStateOf(0f) }
    var selected by remember(signature) { mutableStateOf<Int?>(null) }
    LaunchedEffect(signature) { target = 1f }
    val progress by animateFloatAsState(
        targetValue = target,
        animationSpec = if (reduceMotion) snap() else tween(220, easing = EaseOutCubic),
        label = "sales-line",
    )
    val maxY = chartMaxY(values)
    val revealProgress = progress
    val pickedIndex = selected
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
        Canvas(
            Modifier
                .fillMaxWidth()
                .height(height.dp)
                .semantics { contentDescription = accessibilityText }
                .pointerInput(signature, showsDates) {
                    val frame = plotFrame(size.width.toFloat(), size.height.toFloat(), showsDates)
                    awaitEachGesture {
                        val down = awaitFirstDown(requireUnconsumed = false)
                        fun pick(x: Float) {
                            selected = chartIndex(x, values.size, frame.innerLeft, frame.innerWidth)
                        }
                        pick(down.position.x)
                        drag(down.id) { change ->
                            val dx = change.position.x - down.position.x
                            val dy = change.position.y - down.position.y
                            if (abs(dx) > abs(dy)) change.consume()
                            pick(change.position.x)
                        }
                        selected = null
                    }
                },
        ) {
            val frame = plotFrame(size.width, size.height, showsDates)
            val points = values.mapIndexed { index, value ->
                Offset(pointX(index, values.size, frame), yOf(value, maxY, frame))
            }
            for (tick in listOf(maxY / 3, maxY * 2 / 3)) {
                if (tick <= 0 || tick >= maxY * 0.98) continue
                val y = yOf(tick, maxY, frame)
                drawLine(
                    color = Grid,
                    start = Offset(frame.labelWidth, y),
                    end = Offset(size.width, y),
                    strokeWidth = 1.dp.toPx(),
                    pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 6.dp.toPx())),
                )
            }
            drawLine(
                color = Baseline,
                start = Offset(frame.labelWidth, frame.baseline),
                end = Offset(size.width, frame.baseline),
                strokeWidth = 1.dp.toPx(),
            )
            val reveal = revealProgress.coerceIn(0f, 1f)
            clipRect(right = frame.innerLeft + frame.innerWidth * reveal) {
                if (points.size >= 2) {
                    val line = curve(points)
                    val fill = Path().apply {
                        addPath(line)
                        lineTo(points.last().x, frame.baseline)
                        lineTo(points.first().x, frame.baseline)
                        close()
                    }
                    drawPath(
                        fill,
                        brush = Brush.verticalGradient(
                            listOf(Emerald.copy(alpha = 0.22f), Emerald.copy(alpha = 0f)),
                            startY = frame.innerTop,
                            endY = frame.baseline,
                        ),
                    )
                    drawPath(
                        line,
                        color = Emerald,
                        style = Stroke(width = 2.5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
                    )
                }
                points.forEachIndexed { index, point ->
                    if (index == 0 || index == points.lastIndex || points.size <= 3) {
                        dot(point, 3.5.dp.toPx(), 2.dp.toPx())
                    }
                }
            }
            val axisStyle = TextStyle(color = Muted, fontSize = 9.5.sp, fontWeight = FontWeight.Medium, fontFeatureSettings = "tnum")
            for (tick in listOf(maxY / 3, maxY * 2 / 3)) {
                if (tick <= 0 || tick >= maxY * 0.98) continue
                val layout = measurer.measure(AnnotatedString(compactIqd(tick)), style = axisStyle)
                val x = (frame.labelWidth - layout.size.width - 4.dp.toPx()).coerceAtLeast(0f)
                val y = (yOf(tick, maxY, frame) - layout.size.height / 2f).coerceAtLeast(0f)
                drawText(layout, topLeft = Offset(x, y))
            }
            if (showsDates) {
                val dateStyle = TextStyle(color = Muted, fontSize = 10.5.sp, fontWeight = FontWeight.Medium)
                for (index in labelIndexes(values.size)) {
                    val label = labels.getOrNull(index).orEmpty()
                    if (label.isEmpty()) continue
                    val layout = measurer.measure(AnnotatedString(label), style = dateStyle)
                    val center = pointX(index, values.size, frame)
                    val x = (center - layout.size.width / 2f).coerceIn(0f, (size.width - layout.size.width).coerceAtLeast(0f))
                    drawText(layout, topLeft = Offset(x, frame.plotBottom + 8.dp.toPx()))
                }
            }
            val picked = pickedIndex
            if (picked != null && picked in points.indices) {
                val point = points[picked]
                drawLine(
                    color = Emerald.copy(alpha = 0.35f),
                    start = Offset(point.x, 0f),
                    end = Offset(point.x, frame.plotBottom),
                    strokeWidth = 1.5.dp.toPx(),
                    pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 4.dp.toPx())),
                )
                dot(point, 5.dp.toPx(), 2.5.dp.toPx())
                val tip = measurer.measure(
                    AnnotatedString(tooltip(picked)),
                    style = TextStyle(
                        color = Color.White,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.SemiBold,
                        fontFeatureSettings = "tnum",
                        textAlign = TextAlign.Center,
                        lineHeight = 16.sp,
                    ),
                )
                val padX = 12.dp.toPx()
                val padY = 8.dp.toPx()
                val boxW = tip.size.width + padX * 2
                val boxH = tip.size.height + padY * 2
                val left = (point.x - boxW / 2f).coerceIn(0f, (size.width - boxW).coerceAtLeast(0f))
                val top = (point.y - boxH - 8.dp.toPx()).coerceAtLeast(0f)
                drawRoundRect(
                    color = Color.Black,
                    topLeft = Offset(left, top),
                    size = Size(boxW, boxH),
                    cornerRadius = CornerRadius(12.dp.toPx(), 12.dp.toPx()),
                )
                drawText(tip, topLeft = Offset(left + padX, top + padY))
            }
        }
    }
}

@Composable
private fun ChartCard(spacedBy: Int, content: @Composable ColumnScope.() -> Unit) {
    Column(
        Modifier
            .fillMaxWidth()
            .shadow(2.dp, CardShape)
            .clip(CardShape)
            .background(Color.White)
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(spacedBy.dp),
        content = content,
    )
}

@Composable
private fun Stat(modifier: Modifier, label: String, value: String) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(label, color = Muted, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, maxLines = 2)
        Text(value, color = Ink, fontSize = 15.sp, fontWeight = FontWeight.Bold, maxLines = 1, style = Tabular)
    }
}

@Composable
private fun TrendPill(trend: SalesTrend) {
    val shown = Math.round(trend.percent).toInt()
    val text = if (trend.up && shown >= 0) "+$shown%" else "$shown%"
    val color = if (trend.up) Success else Color(0xFFDC2626)
    Text(
        "\u2066$text\u2069",
        color = color,
        fontSize = 12.sp,
        fontWeight = FontWeight.Bold,
        style = Tabular,
        modifier = Modifier
            .clip(RoundedCornerShape(999.dp))
            .background(color.copy(alpha = 0.12f))
            .padding(horizontal = 10.dp, vertical = 5.dp),
    )
}

@Composable
private fun ProductRow(
    title: String,
    subtitle: String,
    trailing: String?,
    leading: (@Composable () -> Unit)?,
    badge: String? = null,
    last: Boolean,
    onOpen: (() -> Unit)?,
) {
    Column(Modifier.fillMaxWidth()) {
        Row(
            Modifier
                .fillMaxWidth()
                .heightIn(min = 48.dp)
                .then(if (onOpen != null) Modifier.clickable(role = Role.Button, onClick = onOpen) else Modifier)
                .padding(vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (leading != null) {
                leading()
                Spacer(Modifier.width(12.dp))
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(title, color = Ink, fontSize = 16.sp, fontWeight = FontWeight.SemiBold, maxLines = 2)
                Text(subtitle, color = Muted, fontSize = 13.sp, fontWeight = FontWeight.Medium, maxLines = 1, style = Tabular)
            }
            Spacer(Modifier.width(8.dp))
            if (trailing != null) {
                Text(trailing, color = Ink, fontSize = 15.sp, fontWeight = FontWeight.Bold, maxLines = 1, style = Tabular)
            }
            if (badge != null) {
                Text(
                    badge,
                    color = Warning,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Bold,
                    style = Tabular,
                    modifier = Modifier
                        .clip(RoundedCornerShape(999.dp))
                        .background(WarningSoft)
                        .padding(horizontal = 8.dp, vertical = 4.dp),
                )
            }
        }
        if (!last) {
            Box(
                Modifier
                    .fillMaxWidth()
                    .padding(top = 8.dp)
                    .height(1.dp)
                    .background(Ink2.copy(alpha = 0.12f)),
            )
        }
    }
}

@Composable
private fun RankBadge(rank: Int) {
    Box(Modifier.size(32.dp).clip(CircleShape).background(EmeraldSoft), contentAlignment = Alignment.Center) {
        Text(rank.toString(), color = Emerald, fontSize = 12.sp, fontWeight = FontWeight.ExtraBold, style = Tabular)
    }
}

@Composable
private fun WarningMark() {
    Canvas(Modifier.size(22.dp).clearAndSetSemantics {}) {
        val path = Path().apply {
            moveTo(size.width / 2f, 1.dp.toPx())
            lineTo(size.width - 1.dp.toPx(), size.height - 1.dp.toPx())
            lineTo(1.dp.toPx(), size.height - 1.dp.toPx())
            close()
        }
        drawPath(path, Warning)
    }
}

@Composable
private fun <T> LoadBody(
    load: SupplierChartLoad<T>,
    lang: String,
    skeleton: androidx.compose.ui.unit.Dp,
    onRetry: () -> Unit,
    content: @Composable (T) -> Unit,
) {
    when (load) {
        SupplierChartLoad.Loading -> Box(
            Modifier
                .fillMaxWidth()
                .height(skeleton)
                .clip(CardShape)
                .background(Shimmer),
        )
        is SupplierChartLoad.Failed -> ChartMessage(SupplierChartCopy.text(load.key, lang), SupplierChartCopy.text("retry", lang), onRetry)
        is SupplierChartLoad.Ready -> content(load.value)
    }
}

@Composable
private fun ChartMessage(text: String, retry: String, onRetry: () -> Unit) {
    ChartCard(spacedBy = 12) {
        Text(text, color = Ink, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
        Text(
            retry,
            color = Emerald,
            fontSize = 15.sp,
            fontWeight = FontWeight.Bold,
            modifier = Modifier.clickable(role = Role.Button, onClick = onRetry),
        )
    }
}

@Composable
private fun reduceMotion(): Boolean {
    val context = LocalContext.current
    return remember(context) {
        runCatching {
            Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f
        }.getOrDefault(false)
    }
}

private data class PlotFrame(
    val labelWidth: Float,
    val plotBottom: Float,
    val innerLeft: Float,
    val innerWidth: Float,
    val innerTop: Float,
    val innerHeight: Float,
    val baseline: Float,
)

private fun Density.plotFrame(width: Float, height: Float, showsDates: Boolean): PlotFrame {
    val labelWidth = 36.dp.toPx()
    val dateHeight = if (showsDates) 26.dp.toPx() else 0f
    val plotBottom = (height - dateHeight).coerceAtLeast(1f)
    val innerTop = 4.dp.toPx()
    val innerHeight = (plotBottom - innerTop - 4.dp.toPx()).coerceAtLeast(1f)
    val innerLeft = labelWidth + 6.dp.toPx()
    val innerWidth = (width - innerLeft - 6.dp.toPx()).coerceAtLeast(1f)
    return PlotFrame(labelWidth, plotBottom, innerLeft, innerWidth, innerTop, innerHeight, innerTop + innerHeight)
}

private fun pointX(index: Int, count: Int, frame: PlotFrame): Float {
    if (count <= 1) return frame.innerLeft
    return frame.innerLeft + index.toFloat() / (count - 1) * frame.innerWidth
}

private fun yOf(value: Double, maxY: Double, frame: PlotFrame): Float {
    val safe = if (value.isFinite()) value.coerceAtLeast(0.0) else 0.0
    val fraction = if (maxY <= 0) 0f else (safe / maxY).toFloat().coerceIn(0f, 1f)
    return frame.innerTop + frame.innerHeight * (1f - fraction)
}

private fun chartIndex(x: Float, count: Int, innerLeft: Float, innerWidth: Float): Int {
    if (count <= 1) return 0
    val ratio = ((x - innerLeft) / innerWidth).coerceIn(0f, 1f)
    return (ratio * (count - 1)).roundToInt().coerceIn(0, count - 1)
}

private fun chartMaxY(values: List<Double>): Double {
    val peak = values.maxOrNull() ?: 0.0
    return if (peak <= 0.0) 1.0 else peak * 1.15
}

private fun labelIndexes(count: Int): List<Int> {
    if (count <= 0) return emptyList()
    val indexes = linkedSetOf(0, count - 1)
    val steps = if (count <= 7) 1 else ceil(count / 5.0).toInt().coerceIn(1, 4)
    var index = 0
    while (index < count) {
        indexes.add(index)
        index += steps
    }
    return indexes.sorted()
}

private fun curve(points: List<Offset>): Path {
    val path = Path()
    if (points.isEmpty()) return path
    path.moveTo(points[0].x, points[0].y)
    if (points.size == 1) return path
    if (points.size <= 2) {
        for (index in 1 until points.size) path.lineTo(points[index].x, points[index].y)
        return path
    }
    for (index in 0 until points.lastIndex) {
        val p0 = points[(index - 1).coerceAtLeast(0)]
        val p1 = points[index]
        val p2 = points[index + 1]
        val p3 = points[(index + 2).coerceAtMost(points.lastIndex)]
        val c1 = clampOffset(Offset(p1.x + (p2.x - p0.x) * 0.32f, p1.y + (p2.y - p0.y) * 0.32f), p1, p2)
        val c2 = clampOffset(Offset(p2.x - (p3.x - p1.x) * 0.32f, p2.y - (p3.y - p1.y) * 0.32f), p1, p2)
        path.cubicTo(c1.x, c1.y, c2.x, c2.y, p2.x, p2.y)
    }
    return path
}

private fun clampOffset(point: Offset, a: Offset, b: Offset): Offset {
    return Offset(
        point.x.coerceIn(minOf(a.x, b.x), maxOf(a.x, b.x)),
        point.y.coerceIn(minOf(a.y, b.y), maxOf(a.y, b.y)),
    )
}

private fun androidx.compose.ui.graphics.drawscope.DrawScope.dot(point: Offset, radius: Float, ring: Float) {
    drawCircle(Color.White, radius + ring, point)
    drawCircle(Emerald, radius, point)
}

private suspend fun <T> publish(current: Int, ticket: () -> Int, assign: (SupplierChartLoad<T>) -> Unit, block: () -> T) {
    try {
        val value = withContext(Dispatchers.IO) {
            try {
                block()
            } catch (e: CancellationException) {
                throw e
            } catch (e: SupplierChartsException) {
                if (!isActive) throw CancellationException()
                throw e
            } catch (e: Exception) {
                if (!isActive) throw CancellationException()
                throw SupplierChartsException("err_generic")
            }
        }
        if (current == ticket() && coroutineContext.isActive) assign(SupplierChartLoad.Ready(value))
    } catch (e: CancellationException) {
        throw e
    } catch (e: SupplierChartsException) {
        if (current == ticket() && coroutineContext.isActive) assign(SupplierChartLoad.Failed(e.key))
    } catch (e: Exception) {
        if (current == ticket() && coroutineContext.isActive) assign(SupplierChartLoad.Failed("err_generic"))
    }
}

private fun <T> keep(load: SupplierChartLoad<T>): SupplierChartLoad<T> {
    return if (load is SupplierChartLoad.Ready) load else SupplierChartLoad.Loading
}

private fun chartWindow(days: Int, now: Date = Date()): Pair<Date, Date> {
    return Date(now.time - days * 86_400_000L) to now
}

private fun isoUtc(date: Date): String {
    val format = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US)
    format.timeZone = TimeZone.getTimeZone("UTC")
    return format.format(date)
}

private fun shortDay(raw: String, lang: String): String {
    val text = raw.trim()
    if (text.isEmpty()) return ""
    val parsed = parseDay(text)
    if (parsed != null) {
        val locale = when (lang) {
            "en" -> Locale.ENGLISH
            "ar" -> Locale("ar")
            else -> Locale.forLanguageTag("ckb")
        }
        val format = SimpleDateFormat("EEE", locale)
        format.timeZone = TimeZone.getDefault()
        return format.format(parsed)
    }
    if (text.length >= 10 && text.contains("-")) {
        return "${text.substring(5, 7)}/${text.substring(8, 10)}"
    }
    return if (text.length > 6) text.substring(0, 6) else text
}

private fun parseDay(text: String): Date? {
    if (text.length < 10) return null
    val head = text.substring(0, 10)
    if (head.length != 10 || head[4] != '-' || head[7] != '-') return null
    val format = SimpleDateFormat("yyyy-MM-dd", Locale.US)
    format.isLenient = false
    format.timeZone = TimeZone.getDefault()
    return try {
        format.parse(head)
    } catch (e: Exception) {
        null
    }
}

private fun url(path: String, query: Map<String, String>): URL {
    if (query.isEmpty()) return URL("${SupplierCharts.host}$path")
    val joined = query.entries.joinToString("&") { (key, value) ->
        "${URLEncoder.encode(key, Charsets.UTF_8.name())}=${URLEncoder.encode(value, Charsets.UTF_8.name())}"
    }
    return URL("${SupplierCharts.host}$path?$joined")
}

private fun parseBody(text: String): Any {
    val trimmed = text.trim()
    if (trimmed.isEmpty()) throw SupplierChartsException("err_generic")
    return try {
        when {
            trimmed.startsWith("[") -> JSONArray(trimmed)
            trimmed.startsWith("{") -> JSONObject(trimmed)
            else -> throw SupplierChartsException("err_generic")
        }
    } catch (e: SupplierChartsException) {
        throw e
    } catch (e: Exception) {
        throw SupplierChartsException("err_generic")
    }
}

private fun seriesArray(root: JSONObject): JSONArray {
    for (key in listOf("series", "points", "items")) {
        val value = root.opt(key)
        if (value is JSONArray) return value
    }
    return JSONArray()
}

private fun rows(json: Any): List<JSONObject> {
    val array = when (json) {
        is JSONArray -> json
        is JSONObject -> json.optJSONArray("items") ?: JSONArray()
        else -> JSONArray()
    }
    val out = ArrayList<JSONObject>()
    for (index in 0 until array.length()) {
        array.optJSONObject(index)?.let { out.add(it) }
    }
    return out
}

private fun jsonValue(json: JSONObject, key: String): Any? {
    if (!json.has(key) || json.isNull(key)) return null
    return json.opt(key)
}

private fun asDouble(value: Any?): Double {
    val number = when (value) {
        null -> 0.0
        is Double -> value
        is Float -> value.toDouble()
        is Int -> value.toDouble()
        is Long -> value.toDouble()
        is Number -> value.toDouble()
        is String -> value.trim().replace(",", "").toDoubleOrNull() ?: 0.0
        else -> 0.0
    }
    return if (number.isFinite()) number else 0.0
}

private fun asInt(value: Any?): Int {
    val number = asDouble(value)
    return number.coerceIn(-9_007_199_254_740_991.0, 9_007_199_254_740_991.0).toInt()
}

private fun asString(value: Any?): String {
    return when (value) {
        null -> ""
        is String -> value.trim()
        is Number -> value.toString()
        else -> ""
    }
}

private fun labelRaw(json: JSONObject): String {
    for (key in listOf("date", "day", "label", "x", "period")) {
        val value = jsonValue(json, key) ?: continue
        val text = asString(value)
        if (text.isNotEmpty()) return text
    }
    return ""
}

private fun stockCount(json: JSONObject): Int {
    val variants = json.optJSONArray("variants")
    if (variants != null && variants.length() > 0) {
        var sum = 0
        for (index in 0 until variants.length()) {
            val row = variants.optJSONObject(index) ?: continue
            val count = asInt(jsonValue(row, "stock"))
            if (count > 0) sum += count
        }
        return sum
    }
    val suly = if (jsonValue(json, "stockSuly") != null) asInt(jsonValue(json, "stockSuly")) else asInt(jsonValue(json, "stock"))
    val erbil = asInt(jsonValue(json, "stockErbil"))
    val combined = suly + erbil
    val total = if (combined > 0) combined else suly
    return total.coerceAtLeast(0)
}

private fun firstFilled(primary: String, second: String, third: String): String {
    for (value in listOf(primary, second, third)) {
        val trimmed = value.trim()
        if (trimmed.isNotEmpty()) return trimmed
    }
    return ""
}

private fun productSubtitle(item: TopProduct, lang: String, showsSku: Boolean): String {
    val orders = "${SupplierChartCopy.text("orders_count", lang)}: ${item.qty}"
    if (!showsSku) return orders
    val sku = item.sku.ifEmpty { "-" }
    return "SKU $sku · $orders"
}
