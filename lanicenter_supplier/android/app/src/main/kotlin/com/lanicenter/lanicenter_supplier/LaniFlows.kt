package com.lanicenter.supplier

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

private val Page = Color(0xFFF2F2F7)
private val Ink = Color(0xFF000000)
private val Ink2 = Color(0xFF3C3C43)
private val Emerald = Color(0xFF0F766E)
private val Danger = Color(0xFFDC2626)

@Composable
internal fun LaniLoginScreen(model: LaniSupplierModel) {
    val scope = rememberCoroutineScope()
    var identifier by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var phone by remember { mutableStateOf("") }
    var code by remember { mutableStateOf("") }
    var challenge by remember { mutableStateOf("") }
    var step by remember { mutableStateOf("password") }
    var errorKey by remember { mutableStateOf("") }
    Column(
        Modifier.fillMaxSize().background(Page).verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Back(model, model.t("sign_in"))
        if (errorKey.isNotEmpty()) Text(model.t(errorKey), color = Danger, fontWeight = FontWeight.Bold)
        if (step == "password") {
            Field(model.t("identifier"), identifier, KeyboardType.Text) { identifier = it }
            Field(model.t("password"), password, KeyboardType.Password) { password = it }
            EmeraldButton(model.t("sign_in"), true) {
                scope.launch {
                    errorKey = ""
                    try {
                        val json = withContext(Dispatchers.IO) {
                            LaniApi.post(
                                "/api/auth/login-pass",
                                JSONObject()
                                    .put("identifier", identifier.trim())
                                    .put("password", password)
                                    .put("deviceId", LaniSession.deviceId(model.context())),
                                null,
                                model.lang,
                            )
                        }
                        finishLogin(model, json, phone) { next, id ->
                            step = next
                            challenge = id
                            code = ""
                        }
                    } catch (error: LaniApiException) {
                        errorKey = error.key
                    } catch (_: Exception) {
                        errorKey = "err_generic"
                    }
                }
            }
            Field(model.t("phone"), phone, KeyboardType.Phone) { phone = it }
            EmeraldButton(model.t("send_code"), true) {
                scope.launch {
                    errorKey = ""
                    try {
                        withContext(Dispatchers.IO) {
                            LaniApi.post(
                                "/api/auth/send-otp",
                                JSONObject()
                                    .put("phoneNumber", phone.trim())
                                    .put("provider", "whatsapp")
                                    .put("app", "supplier")
                                    .put("purpose", "login"),
                                null,
                                model.lang,
                            )
                        }
                        step = "otp"
                    } catch (error: LaniApiException) {
                        errorKey = error.key
                    } catch (_: Exception) {
                        errorKey = "err_generic"
                    }
                }
            }
        } else {
            Field(model.t("otp_code"), code, KeyboardType.Number) { code = it }
            EmeraldButton(model.t("sign_in"), true) {
                scope.launch {
                    errorKey = ""
                    try {
                        val json = withContext(Dispatchers.IO) {
                            val body = JSONObject().put("code", code.trim()).put("deviceId", LaniSession.deviceId(model.context()))
                            when (step) {
                                "2fa" -> LaniApi.post("/api/auth/2fa/verify", body.put("challengeId", challenge).put("method", "totp"), null, model.lang)
                                "device" -> LaniApi.post("/api/auth/device/verify", body.put("challengeId", challenge), null, model.lang)
                                else -> LaniApi.post(
                                    "/api/auth/verify-otp",
                                    body.put("phoneNumber", phone.trim()).put("app", "supplier"),
                                    null,
                                    model.lang,
                                )
                            }
                        }
                        finishLogin(model, json, phone) { next, id ->
                            step = next
                            challenge = id
                            code = ""
                        }
                    } catch (error: LaniApiException) {
                        errorKey = error.key
                    } catch (_: Exception) {
                        errorKey = "err_generic"
                    }
                }
            }
        }
    }
}

private suspend fun finishLogin(
    model: LaniSupplierModel,
    json: Any,
    phone: String,
    onChallenge: (String, String) -> Unit,
) {
    val data = json as? JSONObject ?: throw LaniApiException("err_generic")
    if (data.optBoolean("requires2FA")) {
        onChallenge("2fa", data.optString("challengeId"))
        return
    }
    if (data.optBoolean("requiresDeviceVerification")) {
        onChallenge("device", data.optString("challengeId"))
        return
    }
    val token = data.optString("token").trim()
    if (token.isEmpty()) throw LaniApiException("err_generic")
    LaniSession.saveToken(model.context(), token)
    model.flow = "hub"
    model.loadHub()
}

@Composable
internal fun LaniOrdersScreen(model: LaniSupplierModel) {
    val scope = rememberCoroutineScope()
    var rows by remember { mutableStateOf<List<JSONObject>>(emptyList()) }
    var detail by remember { mutableStateOf<JSONObject?>(null) }
    var loading by remember { mutableStateOf(true) }
    var errorKey by remember { mutableStateOf("") }
    LaunchedEffect(Unit) {
        loading = true
        errorKey = ""
        val token = LaniSession.token(model.context())
        if (token.isNullOrEmpty()) {
            errorKey = "err_unauthorized"
            loading = false
            return@LaunchedEffect
        }
        try {
            val json = withContext(Dispatchers.IO) {
                LaniApi.get("/api/orders", mapOf("page" to "1", "pageSize" to "20", "status" to "ALL"), token, model.lang)
            }
            rows = jsonRows(json)
            loading = false
        } catch (error: LaniApiException) {
            errorKey = error.key
            loading = false
        } catch (_: Exception) {
            errorKey = "err_generic"
            loading = false
        }
    }
    Column(Modifier.fillMaxSize().background(Page).verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Back(model, model.t("nav_orders"))
        when {
            loading -> LaniSkeleton(4)
            errorKey.isNotEmpty() -> {
                LaniMessage(model.t(errorKey))
                RetryButton(model.t("retry")) { scope.launch { model.flow = "orders" } }
            }
            detail != null -> {
                val row = detail!!
                TextButton(onClick = { detail = null }) { Text(model.t("nav_orders"), color = Emerald) }
                Text(row.optString("customerName"), fontSize = 20.sp, fontWeight = FontWeight.Bold)
                Text(row.optString("phone"), color = Ink2)
                Text(row.optString("status"), color = Emerald, fontWeight = FontWeight.Bold)
                Text(LaniMoney.iqd(row.optDouble("codAmountIqd")), fontWeight = FontWeight.Bold, fontSize = 22.sp)
                val lines = row.optJSONArray("lines") ?: row.optJSONObject("paymentMeta")?.optJSONArray("items")
                if (lines != null) {
                    for (index in 0 until lines.length()) {
                        val line = lines.optJSONObject(index) ?: continue
                        Text("${line.optString("name").ifEmpty { line.optString("productName") }} × ${line.optInt("qty")}")
                    }
                }
            }
            rows.isEmpty() -> Text(model.t("empty"))
            else -> rows.forEach { row ->
                Column(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(Color.White).clickable {
                        detail = row
                        scope.launch {
                            val token = LaniSession.token(model.context()) ?: return@launch
                            val id = row.optString("id")
                            if (id.isEmpty()) return@launch
                            try {
                                val json = withContext(Dispatchers.IO) { LaniApi.get("/api/orders/$id", emptyMap(), token, model.lang) }
                                val map = json as? JSONObject
                                detail = map?.optJSONObject("order") ?: map
                            } catch (_: Exception) {
                            }
                        }
                    }.padding(12.dp),
                ) {
                    Text(row.optString("customerName").ifEmpty { row.optString("id") }, fontWeight = FontWeight.Bold)
                    Text("${row.optString("status")} · ${LaniMoney.iqd(row.optDouble("codAmountIqd"))}", color = Emerald, fontWeight = FontWeight.SemiBold)
                }
            }
        }
    }
}

@Composable
internal fun LaniCatalogScreen(model: LaniSupplierModel) {
    val scope = rememberCoroutineScope()
    var rows by remember { mutableStateOf<List<LaniProduct>>(emptyList()) }
    var search by remember { mutableStateOf("") }
    var editing by remember { mutableStateOf<String?>(null) }
    var retail by remember { mutableStateOf("") }
    var wholesale by remember { mutableStateOf("") }
    var stock by remember { mutableStateOf("") }
    var loading by remember { mutableStateOf(true) }
    var errorKey by remember { mutableStateOf("") }
    var notice by remember { mutableStateOf("") }
    suspend fun load() {
        loading = rows.isEmpty()
        errorKey = ""
        val token = LaniSession.token(model.context())
        if (token.isNullOrEmpty()) {
            errorKey = "err_unauthorized"
            loading = false
            return
        }
        try {
            val query = mutableMapOf("page" to "1", "pageSize" to "40", "sort" to "name:asc")
            if (search.isNotBlank()) query["search"] = search.trim()
            val json = withContext(Dispatchers.IO) { LaniApi.get("/api/products", query, token, model.lang) }
            rows = jsonProducts(json)
            loading = false
        } catch (error: LaniApiException) {
            errorKey = error.key
            loading = false
        } catch (_: Exception) {
            errorKey = "err_generic"
            loading = false
        }
    }
    LaunchedEffect(Unit) { load() }
    Column(Modifier.fillMaxSize().background(Page).verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Back(model, model.t("nav_products"))
        Field(model.t("counter_search"), search, KeyboardType.Text) { search = it }
        EmeraldButton(model.t("counter_search"), true) { scope.launch { load() } }
        when {
            loading -> LaniSkeleton(4)
            errorKey.isNotEmpty() && rows.isEmpty() -> LaniMessage(model.t(errorKey))
            rows.isEmpty() -> Text(model.t("empty"))
            else -> {
                if (notice.isNotEmpty()) Text(model.t(notice), color = Emerald, fontWeight = FontWeight.Bold)
                rows.forEach { product ->
                    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(Color.White).padding(12.dp)) {
                        Text(product.name(model.lang), fontWeight = FontWeight.Bold)
                        Text("${model.t("sku")} ${product.sku}", color = Ink2, fontSize = 12.sp)
                        Text(
                            "${model.t("price_retail")} ${LaniMoney.iqd(product.priceIqd.toDouble())} · ${model.t("price_wholesale")} ${LaniMoney.iqd(product.wholesaleIqd.toDouble())}",
                            color = Emerald,
                            fontWeight = FontWeight.Bold,
                        )
                        if (editing == product.id) {
                            Field(model.t("price_retail"), retail, KeyboardType.Number) { retail = it.filter { ch -> ch.isDigit() } }
                            Field(model.t("price_wholesale"), wholesale, KeyboardType.Number) { wholesale = it.filter { ch -> ch.isDigit() } }
                            Field(model.t("sku"), stock, KeyboardType.Number) { stock = it.filter { ch -> ch.isDigit() } }
                            EmeraldButton(model.t("saved"), true) {
                                scope.launch {
                                    val token = LaniSession.token(model.context()) ?: return@launch
                                    try {
                                        withContext(Dispatchers.IO) {
                                            LaniApi.put(
                                                "/api/products/${product.id}",
                                                JSONObject()
                                                    .put("name", product.name(model.lang))
                                                    .put("nameEn", product.nameEn)
                                                    .put("nameCkb", product.nameCkb.ifEmpty { product.name(model.lang) })
                                                    .put("nameAr", product.nameAr)
                                                    .put("sku", product.sku)
                                                    .put("retailPriceUsd", retail.toIntOrNull() ?: product.priceIqd)
                                                    .put("wholesalePriceUsd", wholesale.toIntOrNull() ?: product.wholesaleIqd)
                                                    .put("stock", stock.toIntOrNull() ?: product.stock)
                                                    .put("stockSuly", stock.toIntOrNull() ?: product.stock)
                                                    .put("isAvailable", true),
                                                token,
                                                model.lang,
                                            )
                                        }
                                        notice = "saved"
                                        editing = null
                                        load()
                                    } catch (error: LaniApiException) {
                                        errorKey = error.key
                                    } catch (_: Exception) {
                                        errorKey = "err_generic"
                                    }
                                }
                            }
                        } else {
                            TextButton(onClick = {
                                editing = product.id
                                retail = "${product.priceIqd}"
                                wholesale = "${product.wholesaleIqd}"
                                stock = "${product.stock}"
                            }) { Text(model.t("price_wholesale"), color = Emerald, fontWeight = FontWeight.Bold) }
                        }
                    }
                }
            }
        }
    }
}

@Composable
internal fun LaniFinanceScreen(model: LaniSupplierModel) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var summary by remember { mutableStateOf(JSONObject()) }
    var settlements by remember { mutableStateOf<List<JSONObject>>(emptyList()) }
    var ledger by remember { mutableStateOf<List<JSONObject>>(emptyList()) }
    var amount by remember { mutableStateOf("") }
    var method by remember { mutableStateOf("FIB") }
    var loading by remember { mutableStateOf(true) }
    var errorKey by remember { mutableStateOf("") }
    var notice by remember { mutableStateOf("") }
    LaunchedEffect(Unit) {
        val token = LaniSession.token(model.context())
        if (token.isNullOrEmpty()) {
            errorKey = "err_unauthorized"
            loading = false
            return@LaunchedEffect
        }
        try {
            val loaded = withContext(Dispatchers.IO) {
                Triple(
                    LaniApi.get("/api/earnings/summary", emptyMap(), token, model.lang) as JSONObject,
                    jsonRows(LaniApi.get("/api/earnings/settlements", mapOf("page" to "1", "pageSize" to "20", "status" to "OPEN"), token, model.lang)),
                    jsonRows(LaniApi.get("/api/earnings/ledger", mapOf("page" to "1", "pageSize" to "30"), token, model.lang)),
                )
            }
            summary = loaded.first
            settlements = loaded.second
            ledger = loaded.third
            loading = false
        } catch (error: LaniApiException) {
            errorKey = error.key
            loading = false
        } catch (_: Exception) {
            errorKey = "err_generic"
            loading = false
        }
    }
    Column(Modifier.fillMaxSize().background(Page).verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Back(model, model.t("earnings"))
        Text(model.t("earnings_hint"), color = Ink2, fontSize = 14.sp)
        if (loading) {
            LaniSkeleton(3)
        } else if (errorKey.isNotEmpty() && summary.length() == 0) {
            LaniMessage(model.t(errorKey))
        } else {
            val earnings = summary.optJSONObject("earnings") ?: JSONObject()
            val period = summary.optJSONObject("period") ?: JSONObject()
            MoneyLine(model.t("earnings_balance"), earnings.optDouble("balance"))
            MoneyLine(model.t("earnings_released_net"), earnings.optDouble("releasedNet"))
            MoneyLine(model.t("earnings_held_net"), earnings.optDouble("heldNet"))
            MoneyLine(model.t("earnings_paid_out"), earnings.optDouble("paidOut"))
            Text(
                "${model.t("credits")} ${LaniMoney.iqd(period.optDouble("credits"))} · ${model.t("debits")} ${LaniMoney.iqd(period.optDouble("debits"))} · ${model.t("period_net")} ${LaniMoney.iqd(period.optDouble("net"))}",
                fontWeight = FontWeight.Bold,
            )
            Text(model.t("order_settlements"), fontSize = 18.sp, fontWeight = FontWeight.Bold)
            if (settlements.isEmpty()) Text(model.t("empty"))
            settlements.forEach { row ->
                Text("${row.optString("status")} · ${row.optString("orderId")} · ${LaniMoney.iqd(row.optDouble("netSellerIqd"))}", fontWeight = FontWeight.SemiBold)
            }
            Text(model.t("ledger"), fontSize = 18.sp, fontWeight = FontWeight.Bold)
            ledger.forEach { row ->
                val amountValue = if (row.has("amountIqd")) row.optDouble("amountIqd") else row.optDouble("amount")
                Text("${row.optString("kind")} · ${LaniMoney.iqd(amountValue)}", fontWeight = FontWeight.SemiBold)
            }
            Field(model.t("wallet_amount"), amount, KeyboardType.Number) { amount = it.filter { ch -> ch.isDigit() } }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf("FIB", "FASTPAY", "ZAIN", "QI", "ASIAPAY").forEach { id ->
                    Text(
                        id,
                        modifier = Modifier
                            .clip(RoundedCornerShape(10.dp))
                            .background(if (method == id) Emerald else Color.White)
                            .clickable { method = id }
                            .padding(horizontal = 8.dp, vertical = 8.dp),
                        color = if (method == id) Color.White else Emerald,
                        fontWeight = FontWeight.Bold,
                        fontSize = 12.sp,
                    )
                }
            }
            EmeraldButton(model.t("wallet_topup"), true) {
                scope.launch {
                    val iqd = amount.toIntOrNull() ?: 0
                    if (iqd < 1000) {
                        notice = model.t("wallet_amount")
                        return@launch
                    }
                    val token = LaniSession.token(model.context()) ?: return@launch
                    try {
                        val json = withContext(Dispatchers.IO) {
                            LaniApi.post(
                                "/api/earnings/topup",
                                JSONObject().put("amountIqd", iqd).put("paymentMethod", method),
                                token,
                                model.lang,
                            ) as JSONObject
                        }
                        val payment = json.optJSONObject("topup")?.optJSONObject("payment")
                        val url = payment?.optString("payUrl").orEmpty().ifEmpty { payment?.optString("personalAppLink").orEmpty() }
                        if (url.isNotEmpty()) {
                            context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                        }
                        notice = model.t("wallet_pending")
                    } catch (error: LaniApiException) {
                        notice = model.t(error.key)
                    } catch (_: Exception) {
                        notice = model.t("err_generic")
                    }
                }
            }
            if (notice.isNotEmpty()) Text(notice, fontWeight = FontWeight.SemiBold)
        }
    }
}

@Composable
internal fun LaniProfileScreen(model: LaniSupplierModel) {
    val scope = rememberCoroutineScope()
    var name by remember { mutableStateOf(model.name) }
    var username by remember { mutableStateOf(model.username) }
    var notice by remember { mutableStateOf("") }
    Column(Modifier.fillMaxSize().background(Page).verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Back(model, model.t("account"))
        Text(model.t("phone"), color = Ink2)
        Text(model.phone.ifEmpty { "—" }, fontSize = 18.sp, fontWeight = FontWeight.Bold)
        Text(model.email, color = Ink2)
        Field(model.t("account"), name, KeyboardType.Text) { name = it }
        Field(model.t("identifier"), username, KeyboardType.Text) { username = it }
        EmeraldButton(model.t("saved"), true) {
            scope.launch {
                val token = LaniSession.token(model.context())
                if (token.isNullOrEmpty()) {
                    notice = model.t("err_unauthorized")
                    return@launch
                }
                try {
                    withContext(Dispatchers.IO) {
                        LaniApi.post(
                            "/api/auth/update-account",
                            JSONObject()
                                .put("name", name.trim())
                                .put("username", username.trim())
                                .put("email", model.email)
                                .put("phoneNumber", model.phone),
                            token,
                            model.lang,
                        )
                    }
                    notice = model.t("saved")
                    model.loadHub()
                } catch (error: LaniApiException) {
                    notice = model.t(error.key)
                } catch (_: Exception) {
                    notice = model.t("err_generic")
                }
            }
        }
        if (notice.isNotEmpty()) Text(notice, color = Emerald, fontWeight = FontWeight.Bold)
    }
}

@Composable
private fun Back(model: LaniSupplierModel, title: String) {
    TextButton(onClick = { model.flow = "hub" }) { Text(model.t("nav_dashboard"), color = Emerald, fontWeight = FontWeight.Bold) }
    Text(title, fontSize = 28.sp, fontWeight = FontWeight.Bold, color = Ink)
}

@Composable
private fun MoneyLine(label: String, value: Double) {
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(Color.White).padding(12.dp)) {
        Text(label, modifier = Modifier.weight(1f), fontWeight = FontWeight.SemiBold)
        Text(LaniMoney.iqd(value), color = Emerald, fontWeight = FontWeight.Bold)
    }
}

private fun jsonRows(json: Any): List<JSONObject> {
    val array = when (json) {
        is JSONArray -> json
        is JSONObject -> json.optJSONArray("items") ?: JSONArray()
        else -> JSONArray()
    }
    return buildList {
        for (index in 0 until array.length()) {
            array.optJSONObject(index)?.let { add(it) }
        }
    }
}

private fun jsonProducts(json: Any): List<LaniProduct> {
    return jsonRows(json).mapNotNull { row ->
        val sku = row.optString("sku").trim()
        val id = sku.ifEmpty { row.optString("id").trim() }
        if (id.isEmpty()) return@mapNotNull null
        val tiers = row.optJSONArray("priceTiers")
        val prices = buildList {
            if (tiers != null) {
                for (index in 0 until tiers.length()) {
                    val price = tiers.optJSONObject(index)?.optDouble("price") ?: 0.0
                    if (price > 0) add(price)
                }
            }
        }
        val retail = prices.firstOrNull() ?: row.optDouble("retailPriceUsd")
        val wholesale = if (prices.size > 1) prices[1] else row.optDouble("wholesalePriceUsd")
        LaniProduct(
            id = id,
            nameCkb = row.optString("nameCkb"),
            nameEn = row.optString("nameEn"),
            nameAr = row.optString("nameAr"),
            priceIqd = kotlin.math.round(retail).toInt().coerceAtLeast(0),
            stock = row.optInt("stock").coerceAtLeast(0),
            sku = sku,
            barcode = row.optString("barcode"),
            wholesaleIqd = kotlin.math.round(wholesale).toInt().coerceAtLeast(0),
        )
    }
}
