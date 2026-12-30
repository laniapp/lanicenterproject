package com.lanicenter.admin

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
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
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.window.Dialog
import androidx.core.content.FileProvider
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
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
private data class KycShot(val id: String, val kind: String, val image: Bitmap?)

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
            val json = if (text.isBlank()) null else try {
                JSONObject(text)
            } catch (_: Throwable) {
                try { JSONObject().put("items", JSONArray(text)) } catch (_: Throwable) { null }
            }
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
    DeskSection.Bank -> RestSpec(listOf("/api/platform/bank" to emptyMap()), listOf(RestAct("Adjust", "POST", "/api/platform/bank/adjust", JSONObject(), false)), "kind|id|direction|amount|provider|note")
    DeskSection.Inquiries -> RestSpec(listOf("/api/platform/inquiries" to mapOf("page" to "1", "pageSize" to "40")), emptyList(), null)
    DeskSection.Dropship -> RestSpec(listOf("/api/platform/dropship/products" to mapOf("page" to "1", "pageSize" to "40"), "/api/platform/dropship/jobs" to emptyMap()), listOf(
        RestAct("Process queue", "POST", "/api/platform/dropship/process", JSONObject(), false),
        RestAct("Explore", "POST", "/api/platform/dropship/explore", JSONObject(), false),
        RestAct("Add URL", "POST", "/api/platform/dropship/add-from-url", JSONObject(), false),
        RestAct("Create", "POST", "/api/platform/dropship/products", JSONObject(), false),
        RestAct("Repair titles", "POST", "/api/platform/dropship/repair-titles-bulk", JSONObject(), false),
    ), "query|url|name|price")
    DeskSection.Owners -> RestSpec(listOf("/api/platform/owners" to emptyMap()), listOf(
        RestAct("Deactivate", "POST", "/api/platform/owners/{id}/active", JSONObject().put("isActive", false), true),
        RestAct("Create owner", "POST", "/api/platform/owners", JSONObject(), false),
    ), "name|email|password")
    DeskSection.Categories -> RestSpec(listOf("/api/platform/categories" to emptyMap()), listOf(
        RestAct("Create", "POST", "/api/platform/categories", JSONObject(), false),
        RestAct("Rename", "PUT", "/api/platform/categories/{id}", JSONObject(), true),
        RestAct("Delete", "DELETE", "/api/platform/categories/{id}", JSONObject(), true),
        RestAct("Attributes", "GET", "/api/platform/categories/{id}/attributes", JSONObject(), true),
        RestAct("Add attribute", "POST", "/api/platform/categories/{id}/attributes", JSONObject(), true),
    ), "name|type")
    DeskSection.Applications -> RestSpec(listOf("/api/platform/supplier-applications" to emptyMap()), listOf(
        RestAct("Reviewing", "PATCH", "/api/platform/supplier-applications/{id}", JSONObject().put("status", "REVIEWING"), true),
        RestAct("Approved", "PATCH", "/api/platform/supplier-applications/{id}", JSONObject().put("status", "APPROVED"), true),
        RestAct("Rejected", "PATCH", "/api/platform/supplier-applications/{id}", JSONObject().put("status", "REJECTED"), true),
        RestAct("Provision", "POST", "/api/platform/supplier-applications/{id}/provision", JSONObject(), true),
    ), "email|password|name")
    DeskSection.Kyc -> RestSpec(listOf("/api/platform/kyc/sellers" to mapOf("status" to "PENDING_REVIEW")), listOf(
        RestAct("Approve", "POST", "/api/platform/kyc/sellers/{id}/approve", JSONObject(), true),
        RestAct("Reject", "POST", "/api/platform/kyc/sellers/{id}/reject", JSONObject(), true),
        RestAct("Suspend", "POST", "/api/platform/kyc/sellers/{id}/suspend", JSONObject(), true),
        RestAct("Document", "GET", "/api/platform/kyc/sellers/{id}/documents/{doc}/file", JSONObject(), true),
    ), "doc")
    DeskSection.People -> RestSpec(emptyList(), listOf(
        RestAct("Ban device", "POST", "/api/platform/people/device-ban", JSONObject().put("active", true), true),
        RestAct("Notify", "POST", "/api/platform/people/notify", JSONObject(), true),
        RestAct("Edit profile", "POST", "/api/platform/people/profile", JSONObject(), true),
    ), "id")
    DeskSection.Audit -> RestSpec(listOf("/api/platform/audit-logs" to mapOf("page" to "1", "pageSize" to "50")), listOf(
        RestAct("CSV", "GET", "/api/platform/audit-logs/export", JSONObject(), false),
    ), null)
    DeskSection.Security -> RestSpec(listOf(
        "/api/platform/security-audit/history" to mapOf("page" to "1", "pageSize" to "30"),
        "/api/platform/security-audit/schedule" to emptyMap(),
        "/api/platform/security-audit/targets" to emptyMap(),
    ), listOf(
        RestAct("Scan self", "POST", "/api/platform/security-audit/self", JSONObject(), false),
        RestAct("Scan URL", "POST", "/api/platform/security-audit/url", JSONObject(), false),
        RestAct("PDF", "GET", "/api/platform/security-audit/{id}/pdf", JSONObject(), true),
        RestAct("Diff", "GET", "/api/platform/security-audit/{id}/diff", JSONObject(), true),
        RestAct("Delete", "DELETE", "/api/platform/security-audit/{id}", JSONObject(), true),
        RestAct("Rescan", "POST", "/api/platform/security-audit/{id}/rescan", JSONObject(), true),
    ), "url")
    DeskSection.Support -> RestSpec(listOf("/api/platform/support-desk/invites" to emptyMap()), listOf(
        RestAct("New link", "POST", "/api/platform/support-desk/invites", JSONObject().put("expiresInHours", 24).put("maxUses", 5).put("oneTime", false), false),
        RestAct("Revoke", "POST", "/api/platform/support-desk/invites/{id}/revoke", JSONObject(), true),
    ), null)
    DeskSection.InstallLinks -> RestSpec(listOf("/api/platform/install-invites" to emptyMap()), listOf(
        RestAct("Buyer link", "POST", "/api/platform/install-invites", JSONObject().put("audience", "buyer").put("artifact", "android").put("expiresInHours", 24).put("maxUses", 5).put("oneTime", false), false),
        RestAct("Revoke", "POST", "/api/platform/install-invites/{id}/revoke", JSONObject(), true),
    ), null)
    DeskSection.Settings -> RestSpec(listOf("/api/platform/settings" to emptyMap(), "/api/platform/remote-config" to emptyMap(), "/api/platform/marketplace/feature-flags" to emptyMap()), listOf(
        RestAct("Save settings", "POST", "/api/platform/settings", JSONObject(), false),
        RestAct("Save remote", "PUT", "/api/platform/remote-config", JSONObject(), false),
    ), "key|value")
    DeskSection.Monetization -> RestSpec(listOf("/api/platform/monetization/settings" to emptyMap(), "/api/platform/monetization/memberships" to emptyMap(), "/api/platform/monetization/promotions" to emptyMap()), listOf(
        RestAct("Save", "PUT", "/api/platform/monetization/settings", JSONObject(), false),
        RestAct("Coupon", "POST", "/api/platform/coupons", JSONObject(), false),
    ), "code|type|value")
    DeskSection.Health -> RestSpec(listOf("/api/platform/health-ops" to emptyMap()), emptyList(), null)
    DeskSection.Account -> RestSpec(listOf("/api/platform/me" to emptyMap()), listOf(
        RestAct("TOTP setup", "POST", "/api/platform/totp/setup", JSONObject(), false),
        RestAct("TOTP confirm", "POST", "/api/platform/totp/confirm", JSONObject(), false),
        RestAct("TOTP disable", "POST", "/api/platform/totp/disable", JSONObject(), false),
    ), "code|password")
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
    var payloads by remember(section) { mutableStateOf<Map<String, JSONObject>>(emptyMap()) }
    var kycShots by remember(section) { mutableStateOf<List<KycShot>>(emptyList()) }
    var kycZoom by remember(section) { mutableStateOf<Bitmap?>(null) }
    fun load() {
        phase = "loading"
        Thread {
            val built = HashMap<String, JSONObject>()
            val replies = if (section == DeskSection.People || section == DeskSection.Search) {
                if (query.isBlank()) emptyList() else {
                    val key = if (section == DeskSection.People) "id" else "q"
                    val value = if (section == DeskSection.People) query.trim().substringBefore("|") else query.trim()
                    listOf(restSend(context, if (section == DeskSection.People) "/api/platform/people" else "/api/platform/search", query = mapOf(key to value)))
                }
            } else if (section == DeskSection.ServiceEvents) {
                val q = mutableMapOf("page" to "1", "pageSize" to "40")
                if (query.isNotBlank()) q["phone"] = query.trim().substringBefore("|")
                listOf(restSend(context, "/api/platform/services/events", query = q))
            } else spec.loads.map { load ->
                val reply = restSend(context, load.first, query = load.second)
                val json = reply.second
                if (json != null) built[load.first] = json
                reply
            }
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
            handler.post { payloads = built; metrics = nextMetrics; rows = nextRows; phase = "ready" }
        }.start()
    }
    fun finish(code: Int, extra: String) {
        if (code == 401 || code == 403) { phase = "blocked"; return }
        if (extra.isNotEmpty()) { note = extra; return }
        note = if (code in 200..299) "" else "Sign-in failed."
        if (code in 200..299) load()
    }
    LaunchedEffect(section) { if (section != DeskSection.People && section != DeskSection.Search) load() }
    LaunchedEffect(section, selected?.id) {
        kycShots = emptyList()
        kycZoom = null
        val current = selected ?: return@LaunchedEffect
        val id = current.realId
        if (id.isEmpty() || (section != DeskSection.Buyers && section != DeskSection.Kyc)) return@LaunchedEffect
        Thread {
            val path = if (section == DeskSection.Buyers) "/api/platform/buyers/$id" else "/api/platform/kyc/sellers/$id"
            val reply = restSend(context, path)
            val root = reply.second
            val bag = if (section == DeskSection.Buyers) root?.optJSONObject("buyer") ?: root else root
            val extra = if (bag == null) emptyList() else restFacts(bag, if (section == DeskSection.Buyers) "buyer" else "kyc")
            val docs = root?.optJSONArray("documents")
            val docIds = if (docs == null) "" else (0 until docs.length()).map { restText(docs.optJSONObject(it)?.opt("id")) }.filter { it.isNotEmpty() }.joinToString(", ")
            val facts = if (docIds.isEmpty()) extra else extra + RestFact("documents", docIds, true)
            val shots = ArrayList<KycShot>()
            if (section == DeskSection.Kyc && reply.first in 200..299 && docs != null) {
                for (index in 0 until docs.length()) {
                    val item = docs.optJSONObject(index) ?: continue
                    val docId = restText(item.opt("id"))
                    if (docId.isEmpty()) continue
                    val kind = restText(item.opt("kind"))
                    val file = restBody(context, "/api/platform/kyc/sellers/$id/documents/$docId/file")
                    val bitmap = if (file.first in 200..299 && file.second.isNotEmpty()) BitmapFactory.decodeByteArray(file.second, 0, file.second.size) else null
                    shots.add(KycShot(docId, kind, bitmap))
                }
            }
            android.os.Handler(android.os.Looper.getMainLooper()).post {
                if (reply.first in 200..299 && selected?.id == current.id) {
                    selected = current.copy(facts = current.facts + facts)
                    if (section == DeskSection.Kyc) kycShots = shots
                }
            }
        }.start()
    }
    Column(Modifier.fillMaxSize()) {
        if (spec.asks != null) {
            Row(Modifier.padding(horizontal = 20.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                TextField(value = query, onValueChange = { query = it }, modifier = Modifier.weight(1f), singleLine = true)
                Button(onClick = { load() }, colors = ButtonDefaults.buttonColors(containerColor = RestRose)) { Text(restPhrase(context, "Search", "گەڕان", "بحث")) }
            }
        }
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 20.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            spec.acts.filter { !it.needsId }.forEach { act ->
                Button(onClick = {
                    if (act.path.contains("/audit-logs/export")) openAudit(context) { code, extra -> finish(code, extra) }
                    else runAct(context, section, act, null, query, payloads, ::finish)
                }, colors = ButtonDefaults.buttonColors(containerColor = RestRose)) { Text(act.label) }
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
            if (section == DeskSection.Kyc) {
                kycShots.forEach { shot ->
                    if (shot.kind.isNotEmpty()) Text(shot.kind, fontWeight = FontWeight.SemiBold, fontSize = 13.sp)
                    val image = shot.image
                    if (image != null) {
                        Button(onClick = { kycZoom = image }, colors = ButtonDefaults.buttonColors(containerColor = Color.White, contentColor = RestInk)) {
                            Image(bitmap = image.asImageBitmap(), contentDescription = shot.kind, modifier = Modifier.fillMaxWidth().height(if (shot.kind == "SELFIE_WITH_ID") 220.dp else 160.dp), contentScale = ContentScale.Crop)
                        }
                    } else {
                        Button(onClick = {
                            reloadKyc(context, row.realId, shot.id) { bitmap ->
                                if (bitmap == null) note = "Sign-in failed."
                                else {
                                    kycZoom = bitmap
                                    kycShots = kycShots.map { if (it.id == shot.id) it.copy(image = bitmap) else it }
                                }
                            }
                        }, colors = ButtonDefaults.buttonColors(containerColor = RestRose)) {
                            Text(restPhrase(context, "Open the document", "بینینی بەڵگەنامە", "فتح المستند"))
                        }
                    }
                }
            }
            spec.acts.filter { it.needsId }.forEach { act ->
                Button(onClick = {
                    if (act.path.contains("/documents/") && act.path.endsWith("/file")) {
                        val doc = query.trim().substringBefore("|")
                        if (doc.isEmpty()) note = "Sign-in failed." else reloadKyc(context, row.realId, doc) { bitmap ->
                            if (bitmap == null) note = "Sign-in failed." else kycZoom = bitmap
                        }
                    } else runAct(context, section, act, row.realId, query, payloads, ::finish)
                }, colors = ButtonDefaults.buttonColors(containerColor = RestRose)) { Text(act.label) }
            }
            if (note.isNotEmpty()) Text(note, color = RestRose)
        }
    }
    kycZoom?.let { bitmap ->
        Dialog(onDismissRequest = { kycZoom = null }) {
            Box(Modifier.fillMaxSize().background(Color.Black), contentAlignment = Alignment.Center) {
                Image(bitmap = bitmap.asImageBitmap(), contentDescription = null, modifier = Modifier.fillMaxWidth(), contentScale = ContentScale.Fit)
            }
        }
    }
}

private fun reloadKyc(context: Context, sellerId: String, docId: String, onImage: (Bitmap?) -> Unit) {
    if (sellerId.isEmpty() || docId.isEmpty()) {
        onImage(null)
        return
    }
    Thread {
        val file = restBody(context, "/api/platform/kyc/sellers/$sellerId/documents/$docId/file")
        val bitmap = if (file.first in 200..299 && file.second.isNotEmpty()) BitmapFactory.decodeByteArray(file.second, 0, file.second.size) else null
        android.os.Handler(android.os.Looper.getMainLooper()).post { onImage(bitmap) }
    }.start()
}

private fun openAudit(context: Context, done: (Int, String) -> Unit) {
    Thread {
        val file = restBody(context, "/api/platform/audit-logs/export")
        val handler = android.os.Handler(android.os.Looper.getMainLooper())
        if (file.first !in 200..299) {
            handler.post { done(file.first, "") }
            return@Thread
        }
        val opened = openAuditCsv(context, file.second)
        handler.post {
            if (opened) done(file.first, restPhrase(context, "Export saved", "ھەناردن پاشەکەوت کرا", "تم حفظ التصدير"))
            else done(0, "")
        }
    }.start()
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

private fun restBits(query: String): List<String> = query.split("|").map { it.trim() }.filter { it.isNotEmpty() }

private fun restSummary(json: JSONObject?): String {
    if (json == null) return ""
    return restFacts(json).take(12).joinToString("\n") { fact -> fact.label + ": " + fact.value }
}

private fun restBody(context: Context, path: String, query: Map<String, String> = emptyMap()): Pair<Int, ByteArray> {
    val qs = if (query.isEmpty()) "" else query.entries.joinToString("&", prefix = "?") { (key, value) ->
        URLEncoder.encode(key, "UTF-8") + "=" + URLEncoder.encode(value, "UTF-8")
    }
    return try {
        val connection = URL("https://api.lanicenter.com$path$qs").openConnection() as HttpURLConnection
        try {
            connection.requestMethod = "GET"
            connection.connectTimeout = 45_000
            connection.readTimeout = 60_000
            val bearer = OpsSession.bearer(context)
            if (!bearer.isNullOrEmpty()) connection.setRequestProperty("Authorization", "Bearer $bearer")
            val code = connection.responseCode
            val stream = if (code in 200..299) connection.inputStream else connection.errorStream
            code to (stream?.readBytes() ?: ByteArray(0))
        } finally {
            connection.disconnect()
        }
    } catch (_: Throwable) {
        0 to ByteArray(0)
    }
}

private fun openAuditCsv(context: Context, bytes: ByteArray): Boolean {
    return try {
        val file = File(context.cacheDir, "platform-audit.csv")
        file.writeBytes(bytes)
        val uri = FileProvider.getUriForFile(context, context.packageName + ".ops", file)
        val view = Intent(Intent.ACTION_VIEW).setDataAndType(uri, "text/csv").addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        val send = Intent(Intent.ACTION_SEND).setType("text/csv").putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        val launch = if (view.resolveActivity(context.packageManager) != null) view else send
        context.startActivity(Intent.createChooser(launch, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (_: Throwable) {
        false
    }
}

private fun restBytes(context: Context, path: String): Pair<Int, Int> {
    return try {
        val connection = URL("https://api.lanicenter.com$path").openConnection() as HttpURLConnection
        try {
            connection.requestMethod = "GET"
            connection.connectTimeout = 45_000
            connection.readTimeout = 60_000
            val bearer = OpsSession.bearer(context)
            if (!bearer.isNullOrEmpty()) connection.setRequestProperty("Authorization", "Bearer $bearer")
            val code = connection.responseCode
            val stream = if (code in 200..299) connection.inputStream else connection.errorStream
            val count = stream?.readBytes()?.size ?: 0
            code to count
        } finally {
            connection.disconnect()
        }
    } catch (_: Throwable) {
        0 to 0
    }
}

private fun restActionBody(act: RestAct, id: String, bits: List<String>, payloads: Map<String, JSONObject>): JSONObject? {
    if (act.method == "GET" || act.method == "DELETE") return JSONObject()
    return when (act.path) {
        "/api/platform/bank/adjust" -> {
            val amount = bits.getOrNull(3)?.toIntOrNull()
            if (bits.size < 5 || amount == null) null
            else JSONObject().put("kind", bits[0]).put("id", bits[1]).put("direction", bits[2]).put("amountIqd", amount).put("provider", bits[4]).apply {
                if (bits.size >= 6) put("note", bits[5])
            }
        }
        "/api/platform/dropship/explore" -> bits.firstOrNull()?.let { JSONObject().put("query", it).put("limit", 8) }
        "/api/platform/dropship/add-from-url" -> bits.firstOrNull()?.let { JSONObject().put("url", it) }
        "/api/platform/dropship/products" -> {
            val price = bits.getOrNull(1)?.toIntOrNull()
            if (bits.size < 2 || price == null) null
            else JSONObject().put("name", bits[0]).put("retailPriceIqd", price).put("sourceStore", "manual").put("dropshipStatus", "READY").apply {
                if (bits.size >= 3) put("sourceUrl", bits[2])
            }
        }
        "/api/platform/dropship/repair-titles-bulk" -> if (bits.size < 2) null else JSONObject().put("titles", JSONObject().put(bits[0], bits[1])).put("dryRun", false)
        "/api/platform/owners" -> if (bits.size < 3) null else JSONObject().put("name", bits[0]).put("email", bits[1]).put("password", bits[2]).put("role", "STAFF")
        "/api/platform/categories" -> bits.firstOrNull()?.let { JSONObject().put("name", it).put("nameEn", it).put("nameCkb", it).put("nameAr", it).put("skipAiLocalize", true) }
        "/api/platform/categories/{id}" -> bits.firstOrNull()?.let { JSONObject().put("name", it).put("nameEn", it).put("nameCkb", it).put("nameAr", it) }
        "/api/platform/categories/{id}/attributes" -> bits.firstOrNull()?.let { JSONObject().put("attributeName", it).put("attributeType", bits.getOrNull(1) ?: "text").put("isRequired", false).put("sortOrder", 0) }
        "/api/platform/supplier-applications/{id}/provision" -> if (bits.size < 2) null else JSONObject().put("ownerEmail", bits[0]).put("ownerPassword", bits[1]).apply { if (bits.size >= 3) put("ownerName", bits[2]) }
        "/api/platform/kyc/sellers/{id}/reject" -> JSONObject().put("rejectionReason", bits.firstOrNull() ?: "incomplete")
        "/api/platform/people/notify" -> {
            val rest = if (bits.firstOrNull() == id) bits.drop(1) else bits
            if (rest.size < 2) null else JSONObject().put("audience", "buyer").put("id", id).put("kind", rest[0]).put("title", rest[1]).put("body", rest.getOrNull(2) ?: rest[1])
        }
        "/api/platform/people/profile" -> {
            val rest = if (bits.firstOrNull() == id) bits.drop(1) else bits
            if (rest.size < 2) null else JSONObject().put("id", id).put("kind", rest[0]).put("name", rest[1])
        }
        "/api/platform/security-audit/url" -> bits.firstOrNull()?.let { JSONObject().put("url", it) }
        "/api/platform/settings" -> {
            val settings = payloads["/api/platform/settings"]?.optJSONObject("settings") ?: return null
            val copy = JSONObject(settings.toString())
            if (bits.size >= 2) copy.put(bits[0], bits[1])
            JSONObject().put("settings", copy)
        }
        "/api/platform/remote-config" -> {
            val remote = payloads["/api/platform/remote-config"] ?: return null
            val copy = JSONObject(remote.toString())
            if (bits.size >= 2) copy.put(bits[0], bits[1])
            copy
        }
        "/api/platform/monetization/settings" -> payloads["/api/platform/monetization/settings"]?.let { JSONObject(it.toString()) }
        "/api/platform/coupons" -> {
            val value = bits.getOrNull(2)?.toDoubleOrNull()
            if (bits.size < 3 || value == null) null
            else JSONObject().put("code", bits[0]).put("type", bits[1]).put("value", value).put("minOrderIqd", bits.getOrNull(3)?.toIntOrNull() ?: 0)
        }
        "/api/platform/totp/confirm" -> bits.firstOrNull()?.let { JSONObject().put("code", it) }
        "/api/platform/totp/disable" -> bits.firstOrNull()?.let { JSONObject().put("password", it) }
        else -> JSONObject(act.body.toString())
    }
}

private fun runAct(context: Context, section: DeskSection, act: RestAct, id: String?, query: String, payloads: Map<String, JSONObject>, done: (Int, String) -> Unit) {
    if (act.needsId && id.isNullOrEmpty()) return
    val bits = restBits(query)
    val filled = restActionBody(act, id.orEmpty(), bits, payloads)
    if (filled == null) {
        done(0, "Sign-in failed.")
        return
    }
    if (section == DeskSection.People && !id.isNullOrEmpty() && act.path.endsWith("device-ban")) filled.put("id", id)
    if (section == DeskSection.ServiceEvents && bits.isNotEmpty()) {
        filled.put("phone", bits[0])
        filled.put("raw", bits[0])
    }
    var path = act.path.replace("{id}", id.orEmpty())
    if (path.contains("{doc}")) {
        val doc = bits.firstOrNull().orEmpty()
        if (doc.isEmpty()) { done(0, "Sign-in failed."); return }
        path = path.replace("{doc}", doc)
    }
    Thread {
        val handler = android.os.Handler(android.os.Looper.getMainLooper())
        if (act.method == "GET" && path.contains("/pdf")) {
            val counted = restBytes(context, path)
            handler.post { done(counted.first, if (counted.first in 200..299) counted.second.toString() else "") }
            return@Thread
        }
        val sent = if (act.method == "GET" || act.method == "DELETE") null else filled
        val reply = restSend(context, path, act.method, body = sent)
        val extra = when {
            path.endsWith("/setup") -> {
                val secret = restText(reply.second?.opt("secret"))
                val url = restText(reply.second?.opt("otpauthUrl"))
                listOf(url, secret).filter { it.isNotEmpty() }.joinToString("\n")
            }
            path.contains("/diff") -> restSummary(reply.second)
            path.endsWith("/attributes") -> {
                val titles = restRows(reply.second).second.take(12).joinToString("\n") { it.title }
                if (titles.isEmpty()) restSummary(reply.second) else titles
            }
            else -> ""
        }
        handler.post { done(reply.first, extra) }
    }.start()
}
