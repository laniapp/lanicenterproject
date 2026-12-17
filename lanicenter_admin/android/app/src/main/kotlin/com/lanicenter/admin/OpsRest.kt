package com.lanicenter.admin

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.material3.TextField
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.ProtocolException
import java.net.URL
import java.net.URLEncoder
import java.text.NumberFormat
import java.util.Locale

private val RestRose = Color(0xFFE11D48)
private val RestInk = Color(0xFF1C1917)
private val RestMuted = Color(0xFF57534E)
private val RestTabular = TextStyle(fontFeatureSettings = "tnum")
private val hiddenKeys = setOf("token", "password", "debugcode", "otp", "secret", "mfatoken", "accesstoken", "authorization", "otpauthurl")

private data class RestAct(val label: String, val method: String, val path: String, val body: JSONObject, val needsId: Boolean)
private data class RestFact(val label: String, val value: String, val numeric: Boolean)
private data class RestRow(val id: String, val realId: String, val title: String, val subtitle: String, val trailing: String, val facts: List<RestFact>)

private fun restSend(context: Context, path: String, method: String = "GET", query: Map<String, String> = emptyMap(), body: JSONObject? = null): Pair<Int, JSONObject?> {
    val qs = if (query.isEmpty()) "" else query.entries.joinToString("&", prefix = "?") { (k, v) ->
        URLEncoder.encode(k, "UTF-8") + "=" + URLEncoder.encode(v, "UTF-8")
    }
    return try {
        val connection = URL("https://api.lanicenter.com$path$qs").openConnection() as HttpURLConnection
        try {
            try {
                connection.requestMethod = method
            } catch (_: ProtocolException) {
                val field = HttpURLConnection::class.java.getDeclaredField("method")
                field.isAccessible = true
                field.set(connection, method)
            }
            connection.connectTimeout = 45_000
            connection.readTimeout = 60_000
            connection.setRequestProperty("Accept", "application/json")
            val bearer = OpsSession.bearer(context)
            if (!bearer.isNullOrEmpty()) connection.setRequestProperty("Authorization", "Bearer $bearer")
            if (body != null) {
                connection.doOutput = true
                connection.setRequestProperty("Content-Type", "application/json")
                connection.outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }
            }
            val code = connection.responseCode
            val stream = if (code in 200..299) connection.inputStream else connection.errorStream
            val text = stream?.bufferedReader()?.use { it.readText() }.orEmpty()
            val json = if (text.isBlank()) null else try { JSONObject(text) } catch (_: Throwable) { null }
            code to json
        } finally {
            connection.disconnect()
        }
    } catch (_: Throwable) {
        0 to null
    }
}

private fun restText(value: Any?): String {
    if (value == null || value == JSONObject.NULL) return ""
    return when (value) {
        is String -> value.trim()
        is Number -> value.toString()
        is Boolean -> value.toString()
        else -> ""
    }
}

private fun restFacts(map: JSONObject, prefix: String = ""): List<RestFact> {
    val facts = ArrayList<RestFact>()
    val keys = map.keys()
    while (keys.hasNext()) {
        val key = keys.next()
        if (hiddenKeys.contains(key.lowercase(Locale.US))) continue
        val value = map.opt(key)
        val id = if (prefix.isEmpty()) key else "$prefix.$key"
        when (value) {
            is JSONObject -> facts.addAll(restFacts(value, id))
            is JSONArray -> Unit
            else -> {
                val text = restText(value)
                if (text.isNotEmpty()) facts.add(RestFact(id, text, value is Number))
            }
        }
    }
    return facts
}

private fun restRows(json: JSONObject?): Pair<List<RestFact>, List<RestRow>> {
    if (json == null) return emptyList<RestFact>() to emptyList()
    val metrics = restFacts(json)
    val rows = ArrayList<RestRow>()
    val keys = json.keys()
    while (keys.hasNext()) {
        val key = keys.next()
        val array = json.opt(key) as? JSONArray ?: continue
        for (index in 0 until array.length()) {
            val item = array.optJSONObject(index) ?: continue
            val realId = restText(item.opt("id"))
            val title = listOf("name", "businessName", "title", "contactName", "email", "action", "kind", "label", "publicId", "customerName", "target")
                .firstNotNullOfOrNull { restText(item.opt(it)).ifEmpty { null } } ?: realId.ifEmpty { key }
            val subtitle = listOf("phone", "status", "city", "role", "sellerName").map { restText(item.opt(it)) }.filter { it.isNotEmpty() }.joinToString(" · ")
            val trailing = moneyText(item.opt("balanceIqd")).ifEmpty { moneyText(item.opt("amountIqd")).ifEmpty { moneyText(item.opt("totalIqd")) } }
            val facts = restFacts(item)
            if (title.isEmpty() && subtitle.isEmpty() && facts.isEmpty()) continue
            rows.add(RestRow(if (realId.isEmpty()) "$key-$index" else "$key:$realId", realId, title, subtitle, trailing, facts))
        }
    }
    return metrics to rows
}

private fun moneyText(value: Any?): String {
    val number = when (value) {
        is Number -> value.toDouble()
        is String -> value.toDoubleOrNull()
        else -> null
    } ?: return ""
    return NumberFormat.getIntegerInstance(Locale.US).format(number) + " IQD"
}

private data class RestSpec(val loads: List<Pair<String, Map<String, String>>>, val acts: List<RestAct>, val asks: String?)

private fun restSpec(section: DeskSection): RestSpec = when (section) {
    DeskSection.Buyers -> RestSpec(listOf("/api/platform/buyers" to mapOf("page" to "1", "pageSize" to "40")), listOf(RestAct("Active", "POST", "/api/platform/buyers/{id}/active", JSONObject().put("isActive", true), true)), null)
    DeskSection.Bank -> RestSpec(listOf("/api/platform/bank" to emptyMap()), emptyList(), null)
    DeskSection.Inquiries -> RestSpec(listOf("/api/platform/inquiries" to mapOf("page" to "1", "pageSize" to "40")), emptyList(), null)
    DeskSection.Dropship -> RestSpec(listOf("/api/platform/dropship/products" to mapOf("page" to "1", "pageSize" to "40"), "/api/platform/dropship/jobs" to emptyMap()), listOf(RestAct("Process queue", "POST", "/api/platform/dropship/process", JSONObject(), false)), null)
    DeskSection.Owners -> RestSpec(listOf("/api/platform/owners" to emptyMap()), listOf(RestAct("Deactivate", "POST", "/api/platform/owners/{id}/active", JSONObject().put("isActive", false), true)), null)
    DeskSection.Categories -> RestSpec(listOf("/api/platform/categories" to emptyMap()), emptyList(), null)
    DeskSection.Applications -> RestSpec(listOf("/api/platform/supplier-applications" to emptyMap()), listOf(
        RestAct("Reviewing", "PATCH", "/api/platform/supplier-applications/{id}", JSONObject().put("status", "REVIEWING"), true),
        RestAct("Approved", "PATCH", "/api/platform/supplier-applications/{id}", JSONObject().put("status", "APPROVED"), true),
        RestAct("Rejected", "PATCH", "/api/platform/supplier-applications/{id}", JSONObject().put("status", "REJECTED"), true),
    ), null)
    DeskSection.Kyc -> RestSpec(listOf("/api/platform/kyc/sellers" to mapOf("status" to "PENDING_REVIEW")), listOf(
        RestAct("Approve", "POST", "/api/platform/kyc/sellers/{id}/approve", JSONObject(), true),
        RestAct("Reject", "POST", "/api/platform/kyc/sellers/{id}/reject", JSONObject().put("rejectionReason", "incomplete"), true),
        RestAct("Suspend", "POST", "/api/platform/kyc/sellers/{id}/suspend", JSONObject(), true),
    ), null)
    DeskSection.People -> RestSpec(emptyList(), listOf(RestAct("Ban device", "POST", "/api/platform/people/device-ban", JSONObject().put("active", true), true)), "id")
    DeskSection.Audit -> RestSpec(listOf("/api/platform/audit-logs" to mapOf("page" to "1", "pageSize" to "50")), emptyList(), null)
    DeskSection.Security -> RestSpec(listOf(
        "/api/platform/security-audit/history" to mapOf("page" to "1", "pageSize" to "30"),
        "/api/platform/security-audit/schedule" to emptyMap(),
        "/api/platform/security-audit/targets" to emptyMap(),
    ), listOf(RestAct("Scan self", "POST", "/api/platform/security-audit/self", JSONObject(), false)), null)
    DeskSection.Support -> RestSpec(listOf("/api/platform/support-desk/invites" to emptyMap()), listOf(
        RestAct("New link", "POST", "/api/platform/support-desk/invites", JSONObject().put("expiresInHours", 24).put("maxUses", 5).put("oneTime", false), false),
        RestAct("Revoke", "POST", "/api/platform/support-desk/invites/{id}/revoke", JSONObject(), true),
    ), null)
    DeskSection.InstallLinks -> RestSpec(listOf("/api/platform/install-invites" to emptyMap()), listOf(
        RestAct("Buyer link", "POST", "/api/platform/install-invites", JSONObject().put("audience", "buyer").put("artifact", "android").put("expiresInHours", 24).put("maxUses", 5).put("oneTime", false), false),
        RestAct("Revoke", "POST", "/api/platform/install-invites/{id}/revoke", JSONObject(), true),
    ), null)
    DeskSection.Settings -> RestSpec(listOf("/api/platform/settings" to emptyMap(), "/api/platform/remote-config" to emptyMap(), "/api/platform/marketplace/feature-flags" to emptyMap()), emptyList(), null)
    DeskSection.Monetization -> RestSpec(listOf("/api/platform/monetization/settings" to emptyMap(), "/api/platform/monetization/memberships" to emptyMap(), "/api/platform/monetization/promotions" to emptyMap()), emptyList(), null)
    DeskSection.Health -> RestSpec(listOf("/api/platform/health-ops" to emptyMap()), emptyList(), null)
    DeskSection.Account -> RestSpec(listOf("/api/platform/me" to emptyMap()), emptyList(), null)
    DeskSection.ServiceEvents -> RestSpec(listOf("/api/platform/services/events" to mapOf("page" to "1", "pageSize" to "40")), listOf(
        RestAct("Resend code", "POST", "/api/platform/services/otp/resend", JSONObject().put("app", "buyer").put("purpose", "login").put("channel", "whatsapp"), false),
        RestAct("Reset limit", "POST", "/api/platform/services/abuse/reset", JSONObject().put("keyType", "phone").put("action", "otp_start"), false),
    ), "phone")
    DeskSection.Search -> RestSpec(emptyList(), emptyList(), "q")
    else -> RestSpec(emptyList(), emptyList(), null)
}

@Composable
internal fun OpsRestPage(section: DeskSection) {
    val context = LocalContext.current.applicationContext
    val spec = restSpec(section)
    var phase by remember(section) { mutableStateOf(if (spec.asks == "id" || spec.asks == "q") "ready" else "loading") }
    var metrics by remember(section) { mutableStateOf<List<RestFact>>(emptyList()) }
    var rows by remember(section) { mutableStateOf<List<RestRow>>(emptyList()) }
    var selected by remember(section) { mutableStateOf<RestRow?>(null) }
    var query by remember(section) { mutableStateOf("") }
    var note by remember(section) { mutableStateOf("") }
    fun load() {
        phase = "loading"
        Thread {
            val replies = if (section == DeskSection.People || section == DeskSection.Search) {
                if (query.isBlank()) emptyList() else listOf(restSend(context, if (section == DeskSection.People) "/api/platform/people" else "/api/platform/search", query = mapOf((spec.asks ?: "q") to query.trim())))
            } else if (section == DeskSection.ServiceEvents) {
                val q = mutableMapOf("page" to "1", "pageSize" to "40")
                if (query.isNotBlank()) q["phone"] = query.trim()
                listOf(restSend(context, "/api/platform/services/events", query = q))
            } else spec.loads.map { restSend(context, it.first, query = it.second) }
            val handler = android.os.Handler(android.os.Looper.getMainLooper())
            if (replies.any { it.first == 401 || it.first == 403 }) {
                handler.post { phase = "blocked"; metrics = emptyList(); rows = emptyList() }
                return@Thread
            }
            if (replies.isNotEmpty() && replies.all { it.first !in 200..299 }) {
                handler.post { phase = "failed" }
                return@Thread
            }
            val nextMetrics = ArrayList<RestFact>()
            val nextRows = ArrayList<RestRow>()
            replies.filter { it.first in 200..299 }.forEach { reply ->
                val collected = restRows(reply.second)
                nextMetrics.addAll(collected.first)
                nextRows.addAll(collected.second)
            }
            handler.post { metrics = nextMetrics; rows = nextRows; phase = "ready" }
        }.start()
    }
    LaunchedEffect(section) { if (section != DeskSection.People && section != DeskSection.Search) load() }
    Column(Modifier.fillMaxSize()) {
        if (spec.asks != null) {
            Row(Modifier.padding(horizontal = 20.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                TextField(value = query, onValueChange = { query = it }, modifier = Modifier.weight(1f), singleLine = true)
                Button(onClick = { load() }, colors = ButtonDefaults.buttonColors(containerColor = RestRose)) { Text(restPhrase(context, "Search", "گەڕان", "بحث")) }
            }
        }
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 20.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            spec.acts.filter { !it.needsId }.forEach { act ->
                Button(onClick = { runAct(context, section, act, null, query) { code -> note = if (code in 200..299) "" else "Sign-in failed."; if (code in 200..299) load() } }, colors = ButtonDefaults.buttonColors(containerColor = RestRose)) { Text(act.label) }
            }
        }
        when (phase) {
            "loading" -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = RestRose) }
            "blocked" -> Text(restPhrase(context, "The list is not loaded.", "لیستەکە بار نەکرا.", "القائمة لم تُحمّل."), modifier = Modifier.padding(20.dp), color = RestInk)
            "failed" -> Column(Modifier.padding(20.dp)) { Text(restPhrase(context, "The list is not loaded.", "لیستەکە بار نەکرا.", "القائمة لم تُحمّل.")); Button(onClick = { load() }, colors = ButtonDefaults.buttonColors(containerColor = RestRose)) { Text(restPhrase(context, "Retry", "ھەوڵبدەرەوە", "إعادة المحاولة")) } }
            else -> {
                if (metrics.isEmpty() && rows.isEmpty()) Text(restPhrase(context, "Nothing here yet.", "لێرە ھێشتا شتێک نییە.", "لا يوجد شيء هنا بعد."), modifier = Modifier.padding(20.dp))
                else Column(Modifier.verticalScroll(rememberScrollState()).padding(20.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    metrics.forEach { fact ->
                        Column(Modifier.fillMaxWidth().background(Color.White, RoundedCornerShape(16.dp)).padding(12.dp)) {
                            Text(fact.label, color = RestMuted, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                            Text(fact.value, fontWeight = FontWeight.Bold, style = if (fact.numeric) RestTabular else TextStyle.Default)
                        }
                    }
                    rows.forEach { row ->
                        Button(onClick = { selected = row }, modifier = Modifier.fillMaxWidth(), colors = ButtonDefaults.buttonColors(containerColor = Color.White, contentColor = RestInk)) {
                            Column(Modifier.fillMaxWidth()) {
                                Text(row.title, fontWeight = FontWeight.Bold)
                                if (row.subtitle.isNotEmpty()) Text(row.subtitle, color = RestMuted, fontSize = 12.sp)
                                if (row.trailing.isNotEmpty()) Text(row.trailing, color = RestRose, style = RestTabular)
                            }
                        }
                    }
                }
            }
        }
    }
    selected?.let { row ->
        Column(Modifier.fillMaxSize().background(Color.White).verticalScroll(rememberScrollState()).padding(20.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row {
                Text(row.title, modifier = Modifier.weight(1f), fontWeight = FontWeight.ExtraBold, fontSize = 18.sp)
                Button(onClick = { selected = null }, colors = ButtonDefaults.buttonColors(containerColor = Color.White, contentColor = RestRose)) { Text("×") }
            }
            row.facts.forEach { fact ->
                Text(fact.label, color = RestMuted, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                Text(fact.value, style = if (fact.numeric) RestTabular else TextStyle.Default)
            }
            spec.acts.filter { it.needsId }.forEach { act ->
                Button(onClick = { runAct(context, section, act, row.realId, query) { code -> note = if (code in 200..299) "" else "Sign-in failed."; if (code in 200..299) load() } }, colors = ButtonDefaults.buttonColors(containerColor = RestRose)) { Text(act.label) }
            }
            if (note.isNotEmpty()) Text(note, color = RestRose)
        }
    }
}

private fun restPhrase(context: Context, en: String, ckb: String, ar: String): String {
    val raw = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        .getString("flutter.adminSysLang", "ckb")?.trim()?.lowercase(Locale.US) ?: "ckb"
    return when (raw) {
        "en" -> en
        "ar" -> ar
        else -> ckb
    }
}

private fun runAct(context: Context, section: DeskSection, act: RestAct, id: String?, query: String, done: (Int) -> Unit) {
    if (act.needsId && id.isNullOrEmpty()) return
    val body = JSONObject(act.body.toString())
    if (section == DeskSection.People && !id.isNullOrEmpty()) body.put("id", id)
    if (section == DeskSection.ServiceEvents && query.isNotBlank()) {
        body.put("phone", query.trim())
        body.put("raw", query.trim())
    }
    val path = act.path.replace("{id}", id ?: "")
    Thread {
        val code = restSend(context, path, act.method, body = body).first
        android.os.Handler(android.os.Looper.getMainLooper()).post { done(code) }
    }.start()
}
