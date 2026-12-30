package com.lanicenter.supplier

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.temporal.ChronoUnit

private val Paper = Color(0xFFF2F2F7)
private val Ink = Color(0xFF000000)
private val Muted = Color(0xFF3C3C43)
private val Emerald = Color(0xFF0F766E)

@Composable
internal fun LaniDeskScreen(model: LaniSupplierModel) {
    when (model.flow) {
        "more" -> MoreMenu(model)
        "close" -> CloseDay(model)
        "shelf" -> Shelf(model)
        "online" -> Online(model)
        "driver" -> Driver(model)
        "categories" -> CategoryCreate(model)
        "security" -> Security(model)
        "photos" -> ProductPhotos(model)
        "id-scan" -> IdScan(model)
        "id-corners" -> CornerEdit(model)
        "id-review" -> IdReview(model)
        "kyc-doc" -> KycCapture(model, "id_front", false)
        "kyc-selfie" -> KycCapture(model, "selfie", true)
        "coupons" -> Coupons(model)
        "notifications" -> RemoteList(model, "notifications", "/api/notifications", mapOf("page" to "1", "pageSize" to "40"), "title", "body", mark = true)
        "staff" -> StaffStatus(model)
        "roles" -> Roles(model)
        "settings" -> Settings(model)
        "reviews" -> RemoteList(model, "reviews", "/api/seller-reviews", emptyMap(), "comment", "rating")
        "audit" -> RemoteList(model, "audit_logs", "/api/audit-logs", mapOf("page" to "1", "pageSize" to "20", "kind" to "ALL", "sort" to "timestamp:desc"), "action", "createdAt")
        "reports" -> Reports(model)
        "kyc" -> Kyc(model)
        "inquiries" -> Inquiries(model)
        "promote" -> Promote(model)
        "bug" -> Bug(model)
        "barcode" -> Barcode(model)
        "create-product" -> CreateProduct(model)
        "create-order" -> CreateOrder(model)
        else -> MoreMenu(model)
    }
}

@Composable
private fun MoreMenu(model: LaniSupplierModel) {
    val items = listOf(
        "counter_close" to "close",
        "counter_shelf" to "shelf",
        "counter_online" to "online",
        "counter_driver" to "driver",
        "categories" to "categories",
        "coupons" to "coupons",
        "notifications" to "notifications",
        "staff" to "staff",
        "roles" to "roles",
        "settings" to "settings",
        "reviews" to "reviews",
        "audit_logs" to "audit",
        "reports" to "reports",
        "kyc_title" to "kyc",
        "inquiries" to "inquiries",
        "promote" to "promote",
        "report_bug_title" to "bug",
        "sku" to "barcode",
        "nav_products" to "create-product",
        "nav_orders" to "create-order",
        "change_password" to "security",
        "nav_products" to "photos",
        "kyc_title" to "id-scan",
    )
    Column(Modifier.fillMaxSize().background(Paper).verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Back(model, model.t("more"))
        items.forEach { (key, flow) ->
            EmeraldButton(model.t(key), true) { model.flow = flow }
        }
    }
}

@Composable
private fun CloseDay(model: LaniSupplierModel) {
    var counted by remember { mutableStateOf("") }
    var reason by remember { mutableStateOf("") }
    var errorKey by remember { mutableStateOf("") }
    val expected = LaniOutbox.expectedCash(model.context(), model.sellerId)
    Column(Modifier.fillMaxSize().background(Paper).verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Back(model, model.t("counter_close"))
        if (!model.owner) {
            Text(model.t("counter_owner_only"))
        } else if (model.dayId == null) {
            Text(model.t("counter_day_closed"))
        } else {
            Text("${model.t("counter_expected")} ${LaniMoney.phrase(expected, model.lang)}", fontWeight = FontWeight.Bold, fontSize = 20.sp)
            Field(model.t("counter_cash"), counted, KeyboardType.Number) { counted = it.filter { ch -> ch.isDigit() } }
            Field(model.t("counter_note"), reason, KeyboardType.Text) { reason = it }
            if (errorKey.isNotEmpty()) Text(errorKey, color = Color(0xFFDC2626))
            EmeraldButton(model.t("counter_close"), counted.isNotEmpty()) {
                val typed = counted.toIntOrNull() ?: 0
                val words = reason.trim().split(Regex("\\s+")).count { it.isNotEmpty() }
                if (typed != expected && words < 3) {
                    errorKey = "reason"
                } else {
                    val result = LaniOutbox.closeDay(model.context(), model.sellerId, typed, reason)
                    if (result == null) {
                        model.refreshQueue()
                        model.flow = "hub"
                    } else {
                        errorKey = result
                    }
                }
            }
        }
    }
}

@Composable
private fun Shelf(model: LaniSupplierModel) {
    val allowed = model.owner || model.role.lowercase().contains("stock") || model.role.lowercase().contains("shelf")
    var picked by remember { mutableStateOf<LaniProduct?>(null) }
    var counted by remember { mutableStateOf("") }
    LaunchedEffect(Unit) { if (model.products.isEmpty()) model.loadCatalog() }
    Column(Modifier.fillMaxSize().background(Paper).verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Back(model, model.t("counter_shelf"))
        if (!allowed) {
            Text(model.t("counter_not_role"))
        } else {
            model.products.take(40).forEach { product ->
                Row(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(Color.White).clickable {
                        picked = product
                        counted = "${product.stock}"
                    }.padding(12.dp),
                ) {
                    Text(product.name(model.lang), modifier = Modifier.weight(1f))
                    Text("${product.stock}", color = Emerald, fontWeight = FontWeight.Bold)
                }
            }
            picked?.let { product ->
                Field(model.t("counter_shelf"), counted, KeyboardType.Number) { counted = it.filter { ch -> ch.isDigit() } }
                EmeraldButton(model.t("saved"), true) {
                    LaniOutbox.recordCount(model.context(), model.sellerId, product.id, product.name(model.lang), product.stock, counted.toIntOrNull() ?: product.stock)
                    model.flow = "more"
                }
            }
        }
    }
}

@Composable
private fun Online(model: LaniSupplierModel) {
    var tick by remember { mutableStateOf(0) }
    val orders = remember(tick) { jsonObjects(LaniOutbox.onlineOrders(model.context(), model.sellerId)).filter { it.optString("status") != "handed" } }
    Column(Modifier.fillMaxSize().background(Paper).verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Back(model, model.t("counter_online"))
        if (orders.isEmpty()) Text(model.t("empty"))
        orders.forEach { order ->
            val status = order.optString("status")
            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(Color.White).padding(12.dp)) {
                Text(order.optString("customerName"), fontWeight = FontWeight.Bold)
                Text(status, color = Emerald)
                if (status == "new" || status == "packing") {
                    EmeraldButton(if (status == "new") "packing" else "ready", true) {
                        LaniOutbox.setOnlineStatus(model.context(), model.sellerId, order.optString("id"), if (status == "new") "packing" else "ready")
                        tick += 1
                    }
                }
            }
        }
    }
}

@Composable
private fun Driver(model: LaniSupplierModel) {
    val allowed = model.owner || model.role.lowercase().contains("driver")
    var tick by remember { mutableStateOf(0) }
    val orders = remember(tick) {
        jsonObjects(LaniOutbox.onlineOrders(model.context(), model.sellerId)).filter {
            it.optString("status") == "ready" || it.optString("status") == "out"
        }
    }
    Column(Modifier.fillMaxSize().background(Paper).verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Back(model, model.t("counter_driver"))
        if (!allowed) Text(model.t("counter_driver_only"))
        else if (orders.isEmpty()) Text(model.t("counter_driver_empty"))
        else orders.forEach { order ->
            val status = order.optString("status")
            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(Color.White).padding(12.dp)) {
                Text(order.optString("customerName"), fontWeight = FontWeight.Bold)
                Text(order.optString("address"), color = Muted)
                Text(order.optString("phone"))
                EmeraldButton(if (status == "ready") "out" else "handed", true) {
                    LaniOutbox.setOnlineStatus(model.context(), model.sellerId, order.optString("id"), if (status == "ready") "out" else "handed")
                    tick += 1
                }
            }
        }
    }
}

@Composable
private fun RemoteList(
    model: LaniSupplierModel,
    title: String,
    path: String,
    query: Map<String, String>,
    titleKey: String,
    subtitleKey: String,
    mark: Boolean = false,
) {
    val scope = rememberCoroutineScope()
    var rows by remember { mutableStateOf<List<JSONObject>>(emptyList()) }
    var errorKey by remember { mutableStateOf("") }
    var loading by remember { mutableStateOf(true) }
    suspend fun load() {
        val token = LaniSession.token(model.context())
        if (token.isNullOrEmpty()) {
            errorKey = "err_unauthorized"
            loading = false
            return
        }
        try {
            rows = jsonObjects(withContext(Dispatchers.IO) { LaniApi.get(path, query, token, model.lang) })
            loading = false
        } catch (error: LaniApiException) {
            errorKey = error.key
            loading = false
        }
    }
    LaunchedEffect(path) { load() }
    Column(Modifier.fillMaxSize().background(Paper).verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Back(model, model.t(title))
        if (mark) {
            EmeraldButton(model.t("saved"), true) {
                scope.launch {
                    val token = LaniSession.token(model.context()) ?: return@launch
                    withContext(Dispatchers.IO) { LaniApi.post("/api/notifications/read-all", JSONObject(), token, model.lang) }
                    load()
                }
            }
            EmeraldButton(model.t("delete"), true) {
                scope.launch {
                    val token = LaniSession.token(model.context()) ?: return@launch
                    withContext(Dispatchers.IO) { LaniApi.post("/api/notifications/clear", JSONObject(), token, model.lang) }
                    load()
                }
            }
        }
        if (loading) LaniSkeleton(3)
        else if (errorKey.isNotEmpty()) Text(model.t(errorKey))
        else if (rows.isEmpty()) Text(model.t("empty"))
        else rows.forEach { row ->
            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(Color.White).padding(12.dp)) {
                Text(row.optString(titleKey).ifEmpty { row.optString("name") }.ifEmpty { row.optString("message") }, fontWeight = FontWeight.Bold)
                Text(row.optString(subtitleKey).ifEmpty { row.optString("timestamp") }, color = Muted)
                if (path == "/api/orders") {
                    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        listOf("PENDING", "PROCESSING", "DISPATCHED", "DELIVERED", "RETURNED", "FAILED").forEach { status ->
                            Text(status, color = Emerald, fontWeight = FontWeight.Bold, modifier = Modifier.clickable {
                                scope.launch {
                                    val token = LaniSession.token(model.context()) ?: return@launch
                                    withContext(Dispatchers.IO) {
                                        LaniApi.patch("/api/orders/${row.optString("id")}/status", JSONObject().put("status", status), token, model.lang)
                                    }
                                    load()
                                }
                            })
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun Coupons(model: LaniSupplierModel) {
    val scope = rememberCoroutineScope()
    var code by remember { mutableStateOf("") }
    var value by remember { mutableStateOf("") }
    var rows by remember { mutableStateOf<List<JSONObject>>(emptyList()) }
    var errorKey by remember { mutableStateOf("") }
    suspend fun load() {
        val token = LaniSession.token(model.context()) ?: return
        val json = withContext(Dispatchers.IO) { LaniApi.get("/api/coupons", emptyMap(), token, model.lang) }
        rows = jsonObjects(json)
    }
    LaunchedEffect(Unit) { load() }
    Column(Modifier.fillMaxSize().background(Paper).padding(16.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Back(model, model.t("coupons"))
        Field("code", code, KeyboardType.Text) { code = it }
        Field(model.t("wallet_amount"), value, KeyboardType.Number) { value = it.filter { ch -> ch.isDigit() } }
        EmeraldButton(model.t("saved"), true) {
            scope.launch {
                val token = LaniSession.token(model.context()) ?: return@launch
                val amount = value.toIntOrNull() ?: 0
                if (code.trim().length < 2 || amount <= 0) {
                    errorKey = "err_generic"
                    return@launch
                }
                try {
                    withContext(Dispatchers.IO) {
                        LaniApi.post("/api/coupons", JSONObject().put("code", code.trim()).put("type", "FIXED").put("value", amount).put("isActive", true), token, model.lang)
                    }
                    code = ""
                    value = ""
                    load()
                } catch (error: LaniApiException) {
                    errorKey = error.key
                }
            }
        }
        if (errorKey.isNotEmpty()) Text(model.t(errorKey))
        rows.forEach { Text("${it.optString("code")} · ${it.opt("value")}", fontWeight = FontWeight.SemiBold) }
    }
}

@Composable
private fun Roles(model: LaniSupplierModel) {
    val scope = rememberCoroutineScope()
    var name by remember { mutableStateOf("") }
    var rows by remember { mutableStateOf<List<JSONObject>>(emptyList()) }
    var errorKey by remember { mutableStateOf("") }
    suspend fun load() {
        val token = LaniSession.token(model.context()) ?: return
        rows = jsonObjects(withContext(Dispatchers.IO) { LaniApi.get("/api/roles", emptyMap(), token, model.lang) })
    }
    LaunchedEffect(Unit) { load() }
    Column(Modifier.fillMaxSize().background(Paper).padding(16.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Back(model, model.t("staff"))
        Field(model.t("account"), name, KeyboardType.Text) { name = it }
        EmeraldButton(model.t("saved"), true) {
            scope.launch {
                val token = LaniSession.token(model.context()) ?: return@launch
                if (name.isBlank()) return@launch
                try {
                    withContext(Dispatchers.IO) { LaniApi.post("/api/roles", JSONObject().put("name", name.trim()), token, model.lang) }
                    name = ""
                    load()
                } catch (error: LaniApiException) {
                    errorKey = error.key
                }
            }
        }
        if (errorKey.isNotEmpty()) Text(model.t(errorKey))
        rows.forEach { Text(it.optString("name")) }
    }
}

@Composable
private fun Settings(model: LaniSupplierModel) {
    val scope = rememberCoroutineScope()
    var rows by remember { mutableStateOf<List<JSONObject>>(emptyList()) }
    var keyName by remember { mutableStateOf("") }
    var value by remember { mutableStateOf("") }
    var errorKey by remember { mutableStateOf("") }
    suspend fun load() {
        val token = LaniSession.token(model.context()) ?: return
        rows = jsonObjects(withContext(Dispatchers.IO) { LaniApi.get("/api/settings", emptyMap(), token, model.lang) })
    }
    LaunchedEffect(Unit) { load() }
    Column(Modifier.fillMaxSize().background(Paper).padding(16.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Back(model, model.t("settings"))
        rows.forEach { Text("${it.optString("key")} = ${it.opt("value")}") }
        Field("key", keyName, KeyboardType.Text) { keyName = it }
        Field(model.t("saved"), value, KeyboardType.Text) { value = it }
        EmeraldButton(model.t("saved"), keyName.isNotEmpty()) {
            scope.launch {
                val token = LaniSession.token(model.context()) ?: return@launch
                try {
                    withContext(Dispatchers.IO) { LaniApi.post("/api/settings", JSONObject().put(keyName, value), token, model.lang) }
                    load()
                } catch (error: LaniApiException) {
                    errorKey = error.key
                }
            }
        }
        if (errorKey.isNotEmpty()) Text(model.t(errorKey))
    }
}

@Composable
private fun Reports(model: LaniSupplierModel) {
    var points by remember { mutableStateOf<List<Double>>(emptyList()) }
    var errorKey by remember { mutableStateOf("") }
    LaunchedEffect(Unit) {
        val token = LaniSession.token(model.context()) ?: run {
            errorKey = "err_unauthorized"
            return@LaunchedEffect
        }
        val end = Instant.now().toString()
        val start = Instant.now().minus(14, ChronoUnit.DAYS).toString()
        try {
            val sales = withContext(Dispatchers.IO) {
                LaniApi.get("/api/reports/sales", mapOf("from" to start, "to" to end, "groupBy" to "day"), token, model.lang) as JSONObject
            }
            val series = sales.optJSONArray("series") ?: sales.optJSONArray("points") ?: sales.optJSONArray("items") ?: JSONArray()
            points = buildList {
                for (index in 0 until series.length()) {
                    val row = series.optJSONObject(index) ?: continue
                    val value = when {
                        row.has("revenueIqd") -> row.optDouble("revenueIqd")
                        row.has("revenue") -> row.optDouble("revenue")
                        else -> row.optDouble("orders")
                    }
                    add(value)
                }
            }
        } catch (error: LaniApiException) {
            errorKey = error.key
        }
    }
    val maxValue = (points.maxOrNull() ?: 1.0).coerceAtLeast(1.0)
    Column(Modifier.fillMaxSize().background(Paper).padding(16.dp).verticalScroll(rememberScrollState())) {
        Back(model, model.t("reports"))
        if (errorKey.isNotEmpty()) Text(model.t(errorKey))
        Row(Modifier.fillMaxWidth().height(160.dp), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.Bottom) {
            points.forEach { value ->
                androidx.compose.foundation.layout.Box(
                    Modifier.weight(1f).height((value / maxValue * 140).dp).clip(RoundedCornerShape(4.dp)).background(Emerald),
                )
            }
        }
    }
}

@Composable
private fun Kyc(model: LaniSupplierModel) {
    val scope = rememberCoroutineScope()
    var legal by remember { mutableStateOf("") }
    var phone by remember { mutableStateOf("") }
    var nationalId by remember { mutableStateOf("") }
    var address by remember { mutableStateOf("") }
    var status by remember { mutableStateOf("") }
    var errorKey by remember { mutableStateOf("") }
    LaunchedEffect(Unit) {
        val token = LaniSession.token(model.context()) ?: return@LaunchedEffect
        val json = withContext(Dispatchers.IO) { runCatching { LaniApi.get("/api/seller/kyc", emptyMap(), token, model.lang) as JSONObject }.getOrNull() }
        val profile = json?.optJSONObject("profile") ?: json
        legal = profile?.optString("legalFullName").orEmpty()
        phone = profile?.optString("phoneE164").orEmpty()
        nationalId = profile?.optString("nationalIdNumber").orEmpty()
        address = profile?.optString("addressDetail").orEmpty()
        status = json?.optString("status").orEmpty()
    }
    Column(Modifier.fillMaxSize().background(Paper).padding(16.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Back(model, model.t("kyc_title"))
        if (status.isNotEmpty()) Text(status, color = Emerald)
        Field(model.t("account"), legal, KeyboardType.Text) { legal = it }
        Field(model.t("phone"), phone, KeyboardType.Phone) { phone = it }
        Field(model.t("sku"), nationalId, KeyboardType.Number) { nationalId = it }
        Field(model.t("account"), address, KeyboardType.Text) { address = it }
        EmeraldButton(model.t("saved"), true) {
            scope.launch {
                val token = LaniSession.token(model.context()) ?: return@launch
                try {
                    withContext(Dispatchers.IO) {
                        LaniApi.put(
                            "/api/seller/kyc/profile",
                            JSONObject().put("accountType", "INDIVIDUAL").put("onboardingStep", 1).put("legalFullName", legal).put("phoneE164", phone).put("nationalIdNumber", nationalId).put("addressDetail", address),
                            token,
                            model.lang,
                        )
                    }
                } catch (error: LaniApiException) {
                    errorKey = error.key
                }
            }
        }
        EmeraldButton(model.t("sign_in"), true) {
            scope.launch {
                val token = LaniSession.token(model.context()) ?: return@launch
                try {
                    withContext(Dispatchers.IO) { LaniApi.post("/api/seller/kyc/submit", JSONObject(), token, model.lang) }
                } catch (error: LaniApiException) {
                    errorKey = error.key
                }
            }
        }
        if (errorKey.isNotEmpty()) Text(model.t(errorKey))
    }
}

@Composable
private fun Inquiries(model: LaniSupplierModel) {
    val scope = rememberCoroutineScope()
    var rows by remember { mutableStateOf<List<JSONObject>>(emptyList()) }
    var selected by remember { mutableStateOf("") }
    var reply by remember { mutableStateOf("") }
    var errorKey by remember { mutableStateOf("") }
    suspend fun load() {
        val token = LaniSession.token(model.context()) ?: return
        val json = withContext(Dispatchers.IO) { LaniApi.get("/api/inquiries", emptyMap(), token, model.lang) as? JSONObject }
        rows = jsonObjects(json?.optJSONArray("inquiries") ?: JSONArray())
    }
    LaunchedEffect(Unit) { load() }
    Column(Modifier.fillMaxSize().background(Paper).padding(16.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Back(model, model.t("inquiries"))
        rows.forEach { row ->
            Text(row.optString("subject").ifEmpty { row.optString("message") }, modifier = Modifier.clickable { selected = row.optString("id") }, fontWeight = FontWeight.Bold)
        }
        if (rows.isEmpty()) Text(model.t("empty"))
        Field(model.t("counter_note"), reply, KeyboardType.Text) { reply = it }
        EmeraldButton(model.t("saved"), selected.isNotEmpty() && reply.isNotBlank()) {
            scope.launch {
                val token = LaniSession.token(model.context()) ?: return@launch
                try {
                    withContext(Dispatchers.IO) { LaniApi.post("/api/inquiries/$selected/reply", JSONObject().put("body", reply), token, model.lang) }
                    reply = ""
                    load()
                } catch (error: LaniApiException) {
                    errorKey = error.key
                }
            }
        }
        if (errorKey.isNotEmpty()) Text(model.t(errorKey))
    }
}

@Composable
private fun Promote(model: LaniSupplierModel) {
    val scope = rememberCoroutineScope()
    var kinds by remember { mutableStateOf<List<String>>(emptyList()) }
    var notice by remember { mutableStateOf("") }
    LaunchedEffect(Unit) {
        val token = LaniSession.token(model.context()) ?: return@LaunchedEffect
        val json = withContext(Dispatchers.IO) { runCatching { LaniApi.get("/api/seller/promotions/catalog", emptyMap(), token, model.lang) as JSONObject }.getOrNull() }
        val items = json?.optJSONArray("items") ?: json?.optJSONArray("kinds") ?: JSONArray()
        kinds = buildList {
            for (index in 0 until items.length()) {
                val value = items.optString(index).ifEmpty { items.optJSONObject(index)?.optString("kind").orEmpty() }
                if (value.isNotEmpty()) add(value)
            }
        }
    }
    Column(Modifier.fillMaxSize().background(Paper).padding(16.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Back(model, model.t("promote"))
        if (kinds.isEmpty()) Text(model.t("empty"))
        kinds.forEach { kind ->
            EmeraldButton(kind, true) {
                scope.launch {
                    val token = LaniSession.token(model.context()) ?: return@launch
                    try {
                        withContext(Dispatchers.IO) {
                            LaniApi.post("/api/seller/promotions/quote", JSONObject().put("kind", kind), token, model.lang)
                            LaniApi.post("/api/seller/promotions/purchase", JSONObject().put("kind", kind).put("paymentMethod", "WALLET"), token, model.lang)
                        }
                        notice = model.t("saved")
                    } catch (error: LaniApiException) {
                        notice = model.t(error.key)
                    }
                }
            }
        }
        if (notice.isNotEmpty()) Text(notice)
    }
}

@Composable
private fun Bug(model: LaniSupplierModel) {
    val scope = rememberCoroutineScope()
    var message by remember { mutableStateOf("") }
    var notice by remember { mutableStateOf("") }
    Column(Modifier.fillMaxSize().background(Paper).padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Back(model, model.t("report_bug_title"))
        Field(model.t("counter_note"), message, KeyboardType.Text) { message = it }
        EmeraldButton(model.t("saved"), message.isNotBlank()) {
            scope.launch {
                val token = LaniSession.token(model.context()) ?: return@launch
                try {
                    val json = withContext(Dispatchers.IO) {
                        LaniApi.post(
                            "/api/admin/ops/tickets",
                            JSONObject().put("category", "other").put("originalText", message.trim()).put("locale", model.lang).put("appVersion", "1.0.47+52").put("platform", "android"),
                            token,
                            model.lang,
                        ) as JSONObject
                    }
                    notice = json.optString("ticketId").ifEmpty { model.t("saved") }
                    message = ""
                } catch (error: LaniApiException) {
                    notice = model.t(error.key)
                }
            }
        }
        if (notice.isNotEmpty()) Text(notice)
    }
}

@Composable
private fun Barcode(model: LaniSupplierModel) {
    var typed by remember { mutableStateOf("") }
    Column(Modifier.fillMaxSize().background(Paper).padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Back(model, model.t("sku"))
        Text(model.t("counter_search"), color = Muted)
        Field(model.t("sku"), typed, KeyboardType.Text) { typed = it }
        EmeraldButton(model.t("counter_search"), typed.isNotBlank()) {
            model.query = typed.trim()
            model.showCounter = true
            model.flow = "hub"
        }
    }
}

@Composable
private fun CreateProduct(model: LaniSupplierModel) {
    val scope = rememberCoroutineScope()
    var name by remember { mutableStateOf("") }
    var retail by remember { mutableStateOf("") }
    var wholesale by remember { mutableStateOf("") }
    var stock by remember { mutableStateOf("") }
    var errorKey by remember { mutableStateOf("") }
    Column(Modifier.fillMaxSize().background(Paper).padding(16.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Back(model, model.t("nav_products"))
        Field(model.t("account"), name, KeyboardType.Text) { name = it }
        Field(model.t("price_retail"), retail, KeyboardType.Number) { retail = it.filter { ch -> ch.isDigit() } }
        Field(model.t("price_wholesale"), wholesale, KeyboardType.Number) { wholesale = it.filter { ch -> ch.isDigit() } }
        Field(model.t("counter_shelf"), stock, KeyboardType.Number) { stock = it.filter { ch -> ch.isDigit() } }
        EmeraldButton(model.t("saved"), name.isNotBlank()) {
            scope.launch {
                val token = LaniSession.token(model.context()) ?: return@launch
                val retailIqd = retail.toIntOrNull() ?: 0
                val wholesaleIqd = wholesale.toIntOrNull() ?: 0
                val stockCount = stock.toIntOrNull() ?: 0
                try {
                    withContext(Dispatchers.IO) {
                        LaniApi.post(
                            "/api/products",
                            JSONObject()
                                .put("name", name.trim())
                                .put("nameEn", name.trim())
                                .put("nameCkb", name.trim())
                                .put("nameAr", name.trim())
                                .put("retailPriceUsd", retailIqd)
                                .put("wholesalePriceUsd", wholesaleIqd)
                                .put("wholesaleMoq", 1)
                                .put("stock", stockCount)
                                .put("stockSuly", stockCount)
                                .put("isAvailable", true)
                                .put("skipAiLocalize", true),
                            token,
                            model.lang,
                        )
                    }
                    model.flow = "catalog"
                } catch (error: LaniApiException) {
                    errorKey = error.key
                }
            }
        }
        EmeraldButton(model.t("delete"), true) { model.flow = "catalog" }
        if (errorKey.isNotEmpty()) Text(model.t(errorKey))
    }
}

@Composable
private fun CreateOrder(model: LaniSupplierModel) {
    val scope = rememberCoroutineScope()
    var customer by remember { mutableStateOf("") }
    var phone by remember { mutableStateOf("") }
    var district by remember { mutableStateOf("") }
    var sku by remember { mutableStateOf("") }
    var qty by remember { mutableStateOf("1") }
    var errorKey by remember { mutableStateOf("") }
    LaunchedEffect(Unit) { if (model.products.isEmpty()) model.loadCatalog() }
    Column(Modifier.fillMaxSize().background(Paper).padding(16.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Back(model, model.t("nav_orders"))
        Field(model.t("counter_customer"), customer, KeyboardType.Text) { customer = it }
        Field(model.t("phone"), phone, KeyboardType.Phone) { phone = it }
        Field(model.t("account"), district, KeyboardType.Text) { district = it }
        Field(model.t("sku"), sku, KeyboardType.Text) { sku = it }
        Field("qty", qty, KeyboardType.Number) { qty = it.filter { ch -> ch.isDigit() } }
        EmeraldButton(model.t("saved"), true) {
            scope.launch {
                val token = LaniSession.token(model.context()) ?: return@launch
                val match = model.products.firstOrNull { it.id == sku || it.sku == sku }
                val count = (qty.toIntOrNull() ?: 1).coerceAtLeast(1)
                if (customer.isBlank() || phone.length < 8 || district.isBlank() || match == null) {
                    errorKey = "err_generic"
                    return@launch
                }
                try {
                    withContext(Dispatchers.IO) {
                        LaniApi.post(
                            "/api/orders",
                            JSONObject()
                                .put("customerName", customer.trim())
                                .put("phone", phone.trim())
                                .put("district", district.trim())
                                .put("parcelsCount", count)
                                .put("totalIqd", match.priceIqd * count)
                                .put("displayCurrency", "IQD")
                                .put(
                                    "items",
                                    org.json.JSONArray().put(
                                        JSONObject().put("productId", match.id).put("name", match.name(model.lang)).put("qty", count).put("unitIqd", match.priceIqd),
                                    ),
                                ),
                            token,
                            model.lang,
                        )
                    }
                    model.flow = "orders"
                } catch (error: LaniApiException) {
                    errorKey = error.key
                }
            }
        }
        if (errorKey.isNotEmpty()) Text(model.t(errorKey))
    }
}

@Composable
internal fun Back(model: LaniSupplierModel, title: String) {
    Text(model.t("nav_dashboard"), color = Emerald, fontWeight = FontWeight.Bold, modifier = Modifier.clickable { model.flow = "hub" })
    Text(title, fontSize = 28.sp, fontWeight = FontWeight.Bold, color = Ink)
}

internal fun jsonObjects(json: Any): List<JSONObject> {
    val array = when (json) {
        is JSONArray -> json
        is JSONObject -> json.optJSONArray("items") ?: json.optJSONArray("inquiries") ?: JSONArray()
        else -> JSONArray()
    }
    return buildList {
        for (index in 0 until array.length()) array.optJSONObject(index)?.let { add(it) }
    }
}
