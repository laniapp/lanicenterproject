package com.lanicenter.app

import android.os.Build
import android.os.CancellationSignal
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.text.NumberFormat
import java.util.Locale
import java.util.concurrent.Executors

internal object DisplayMoney {
    var currency: String = "IQD"
    var usdToIqd: Double = 1475.0
    var eurToIqd: Double = 1590.0

    fun format(iqdAmount: Double): String {
        val code = currency.uppercase(Locale.US)
        val shown = when (code) {
            "USD" -> iqdAmount / (if (usdToIqd > 0) usdToIqd else 1475.0)
            "EUR" -> iqdAmount / (if (eurToIqd > 0) eurToIqd else 1590.0)
            else -> iqdAmount
        }
        val format = NumberFormat.getNumberInstance(Locale.US)
        if (code == "IQD") format.maximumFractionDigits = 0 else format.maximumFractionDigits = 2
        val suffix = when (code) {
            "USD" -> "USD"
            "EUR" -> "EUR"
            else -> "دینار"
        }
        return "${format.format(shown)} $suffix"
    }

    fun loadRates() {
        val result = getResult("$ApiBase/api/storefront/chrome")
        val exchange = (result.body as? JSONObject)?.optJSONObject("exchange") ?: return
        val usd = exchange.optDouble("usdToIqd", 0.0)
        val eur = exchange.optDouble("eurToIqd", 0.0)
        if (usd > 0) usdToIqd = usd
        if (eur > 0) eurToIqd = eur
    }
}

@Composable
internal fun ClassifiedPane(vertical: String, onShop: () -> Unit) {
    val title = when (vertical) {
        "cars" -> "ئۆتۆمبێل"
        "realEstate" -> "خانووبەرە"
        else -> "مارکێت پڵەیس"
    }
    val banner = when (vertical) {
        "cars" -> "دەست بکە بە فرۆشتن"
        "realEstate" -> "ئێستا موڵکەکەت بفرۆشە"
        else -> "باشترین ئۆفەرەکان"
    }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        TextLine(title, 18, Ocean, FontWeight.Bold)
        TextLine(banner, 14, Color(0xFF1C1C1E), FontWeight.SemiBold)
        TextLine("ئەم بەشە بەم زووانە بە تەواوی چالاک دەبێت. ئێستا دەتوانیت کاتالۆگی Lani بگەڕێیت.", 14, Color(0xFF6B7280), FontWeight.Medium)
        TextLine("گەڕانەوە بۆ بازاڕ", 16, Color.White, FontWeight.SemiBold, Modifier.background(Ocean).clickable(onClick = onShop).padding(12.dp))
    }
}

@Composable
internal fun SupportChatPage(onBack: () -> Unit) {
    var lines by remember { mutableStateOf<List<Pair<String, String>>>(emptyList()) }
    var draft by remember { mutableStateOf("") }
    var token by remember { mutableStateOf("") }
    var welcome by remember { mutableStateOf("") }
    var note by remember { mutableStateOf("") }
    var sending by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(Unit) {
        val me = withContext(Dispatchers.IO) { getResult("$ApiBase/api/storefront/auth/me") }
        val buyer = (me.body as? JSONObject)?.optJSONObject("buyer")
        val payload = JSONObject().put("source", "buyer")
        buyer?.optString("name")?.takeIf { it.isNotBlank() && it != "null" }?.let { payload.put("name", it) }
        buyer?.optString("phone")?.takeIf { it.isNotBlank() && it != "null" }?.let { payload.put("phone", it) }
        buyer?.optString("email")?.takeIf { it.isNotBlank() && it != "null" }?.let { payload.put("email", it) }
        val opened = withContext(Dispatchers.IO) { postResult("$ApiBase/api/support/chat/session", payload) }
        val obj = opened.body as? JSONObject
        token = obj?.optString("authToken").orEmpty()
        welcome = obj?.optString("welcomeTitle").orEmpty()
        val tag = obj?.optString("welcomeTagline").orEmpty()
        if (tag.isNotBlank() && tag != "null") welcome = if (welcome.isBlank()) tag else "$welcome\n$tag"
        val office = obj?.optString("outOfOfficeMessage").orEmpty()
        if (office.isNotBlank() && office != "null") note = office
        if (opened.code !in 200..299 || token.isBlank()) {
            note = "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
        } else {
            lines = loadSupportLines(token)
        }
    }
    Column(Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        TextLine("گەڕانەوە", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onBack))
        TextLine("پشتگیری", 22, Color(0xFF1C1C1E), FontWeight.Bold)
        if (welcome.isNotBlank()) TextLine(welcome, 16, Color(0xFF1C1C1E), FontWeight.SemiBold)
        if (lines.isEmpty()) TextLine("پەیامێک بنووسە بۆ پشتگیری Lani.", 16, Color(0xFF6B7280), FontWeight.Medium)
        lines.forEach { (who, text) ->
            TextLine(who, 13, Color(0xFF6B7280), FontWeight.SemiBold)
            TextLine(text, 16, Color(0xFF1C1C1E), FontWeight.Normal)
        }
        if (note.isNotBlank()) TextLine(note, 14, Color(0xFF6B7280), FontWeight.Medium)
        field(draft) { draft = it }
        TextLine(if (sending) "…" else "ناردن", 16, Color.White, FontWeight.SemiBold, Modifier.background(Ocean).clickable {
            val text = draft.trim()
            if (text.isEmpty() || token.isBlank() || sending) return@clickable
            scope.launch {
                sending = true
                val result = withContext(Dispatchers.IO) { supportSend(token, text) }
                sending = false
                if (result.code in 200..299) {
                    draft = ""
                    lines = withContext(Dispatchers.IO) { loadSupportLines(token) }
                } else {
                    note = "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
                }
            }
        }.padding(12.dp))
    }
}

private fun loadSupportLines(token: String): List<Pair<String, String>> {
    val result = supportCall(token, "GET", null)
    val body = result.body
    val list = when (body) {
        is JSONObject -> body.optJSONArray("payload")
        is JSONArray -> body
        else -> null
    } ?: return emptyList()
    val out = mutableListOf<Pair<String, String>>()
    for (i in 0 until list.length()) {
        val row = list.optJSONObject(i) ?: continue
        val content = row.optString("content").trim()
        if (content.isEmpty() || content == "null") continue
        val type = row.opt("message_type")
        val fromBuyer = type == 0 || type == "0" || type == "incoming"
        out += (if (fromBuyer) "تۆ" else "Lani") to content
    }
    return out
}

private fun supportSend(token: String, content: String) = supportCall(token, "POST", JSONObject().put("content", content))

private fun supportCall(token: String, method: String, json: JSONObject?): HttpBody {
    val conn = java.net.URL("$ApiBase/api/support/chat/messages").openConnection() as java.net.HttpURLConnection
    return try {
        conn.requestMethod = method
        conn.connectTimeout = 20000
        conn.readTimeout = 20000
        conn.setRequestProperty("Accept", "application/json")
        conn.setRequestProperty("X-Support-Token", token)
        val access = BuyerSession.token
        if (!access.isNullOrEmpty()) conn.setRequestProperty("Authorization", "Bearer $access")
        if (json != null) {
            conn.doOutput = true
            conn.setRequestProperty("Content-Type", "application/json")
            conn.outputStream.use { it.write(json.toString().toByteArray(Charsets.UTF_8)) }
        }
        val code = conn.responseCode
        val stream = if (code in 200..299) conn.inputStream else conn.errorStream
        val text = stream?.bufferedReader()?.use { it.readText() }.orEmpty()
        val parsed: Any? = if (text.isBlank()) null else runCatching { JSONObject(text) }.getOrElse { runCatching { JSONArray(text) }.getOrNull() }
        HttpBody(code, parsed)
    } finally {
        conn.disconnect()
    }
}

@Composable
internal fun PayWebPage(url: String, orderId: String, onBack: () -> Unit) {
    var note by remember { mutableStateOf("چاوەڕوانی پارەدان") }
    val scope = rememberCoroutineScope()
    Column(Modifier.fillMaxSize().padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        TextLine("گەڕانەوە", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onBack))
        TextLine(note, 14, Color(0xFF1C1C1E), FontWeight.Medium)
        AndroidView(
            factory = { context ->
                WebView(context).apply {
                    webViewClient = object : WebViewClient() {
                        override fun shouldOverrideUrlLoading(view: WebView?, request: WebResourceRequest?): Boolean {
                            val landed = request?.url?.toString().orEmpty()
                            scope.launch { note = payNote(landed, orderId) }
                            return false
                        }
                    }
                    loadUrl(url)
                }
            },
            modifier = Modifier.fillMaxWidth().weight(1f),
        )
    }
}

private suspend fun payNote(landed: String, orderId: String): String {
    val raw = landed.lowercase(Locale.US)
    val returned = raw.contains("/pay/return") || raw.contains("status=paid") || raw.contains("status=success") || raw.contains("/success") || raw.contains("payment-success")
    if (!returned || orderId.isBlank()) return "چاوەڕوانی پارەدان"
    val result = withContext(Dispatchers.IO) { getResult("$ApiBase/api/storefront/orders/$orderId") }
    val order = (result.body as? JSONObject)?.optJSONObject("order") ?: result.body as? JSONObject
    val status = order?.optString("status").orEmpty()
    return if (status == "PAID") "پارەکە گەیشت" else status.ifBlank { "چاوەڕوانی پارەدان" }
}

@Composable
internal fun OnboardingOverlay(onDone: () -> Unit) {
    var page by remember { mutableStateOf(0) }
    var lang by remember { mutableStateOf("ckb") }
    var currency by remember { mutableStateOf("IQD") }
    val context = androidx.compose.ui.platform.LocalContext.current
    Column(Modifier.fillMaxSize().background(Color(0xFFF2F2F7)).padding(24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        TextLine("تێپەڕاندن", 16, Ocean, FontWeight.SemiBold, Modifier.clickable(onClick = onDone))
        TextLine("Lani", 28, Ocean, FontWeight.Bold)
        when (page) {
            0 -> {
                TextLine("زمان ھەڵبژێرە", 22, Color(0xFF1C1C1E), FontWeight.Bold)
                TextLine("دەتوانیت ھەر کاتێک لە ڕێکخستنەکان بیگۆڕیت.", 16, Color(0xFF6B7280), FontWeight.Medium)
                listOf("ckb" to "کوردی", "bad" to "بادینی", "ar" to "العربية", "en" to "English").forEach { (code, title) ->
                    TextLine(title, 17, if (lang == code) Ocean else Color(0xFF1C1C1E), FontWeight.SemiBold, Modifier.clickable {
                        lang = code
                        BuyerSession.setLanguage(context, code)
                    })
                }
            }
            1 -> {
                TextLine("دراوەکەت ھەڵبژێرە", 22, Color(0xFF1C1C1E), FontWeight.Bold)
                TextLine("نرخەکان لە IQD دەگۆڕدرێن. دەتوانیت لە ڕێکخستنەکان بیگۆڕیت.", 16, Color(0xFF6B7280), FontWeight.Medium)
                listOf("IQD" to "دینار", "USD" to "USD", "EUR" to "EUR").forEach { (code, title) ->
                    TextLine(title, 17, if (currency == code) Ocean else Color(0xFF1C1C1E), FontWeight.SemiBold, Modifier.clickable {
                        currency = code
                        DisplayMoney.currency = code
                        context.getSharedPreferences("lani_buyer", android.content.Context.MODE_PRIVATE).edit().putString("currency", code).apply()
                    })
                }
            }
            2 -> info("ھەموو شتێک لە یەک شوێندا بکڕە", "تاکفرۆشی یان کۆفرۆشی، تێکڕای جۆری بەرھەمەکان لە فرۆشیاران و کارگەکانەوە ببینە، وەک بازاڕێکی گشتگیر.")
            3 -> info("ڕاستەوخۆ لە کارگە و فرۆشیارەکان بکڕە", "بەراوردی فرۆشیاران بکە، نرخی کۆفرۆشی بە کەمترین بڕی داواکاری (MOQ) بەدەستبھێنە و بە دڵنیاییەوە بۆ کارەکەت داوابکە.")
            else -> info("لە Lani بەرھەمەکانت بفرۆشە", "کارگە، بازرگانی کۆفرۆشی، یان فرۆشگات ھەیە؟ داواکاری پێشکەش بکە بۆ بوون بە فرۆشیار و بگە بە کڕیارانی تاک و کۆ.")
        }
        TextLine(if (page == 4) "دەستپێکردنی کڕین" else "دواتر", 16, Color.White, FontWeight.SemiBold, Modifier.background(Ocean).clickable {
            if (page == 4) onDone() else page += 1
        }.padding(12.dp))
    }
}

@Composable
private fun info(title: String, body: String) {
    TextLine(title, 22, Color(0xFF1C1C1E), FontWeight.Bold)
    TextLine(body, 16, Color(0xFF6B7280), FontWeight.Medium)
}

@Composable
internal fun SettingsExtras(language: String) {
    val context = androidx.compose.ui.platform.LocalContext.current
    var currency by remember { mutableStateOf(context.getSharedPreferences("lani_buyer", android.content.Context.MODE_PRIVATE).getString("currency", "IQD") ?: "IQD") }
    var bio by remember { mutableStateOf(context.getSharedPreferences("lani_buyer", android.content.Context.MODE_PRIVATE).getBoolean("biometric", false)) }
    var versionNote by remember { mutableStateOf(context.packageManager.getPackageInfo(context.packageName, 0).versionName ?: "") }
    val scope = rememberCoroutineScope()
    TextLine("دراو", 15, Color(0xFF1C1C1E), FontWeight.Bold)
    listOf("IQD" to "دینار", "USD" to "USD", "EUR" to "EUR").forEach { (code, title) ->
        TextLine(title, 16, if (currency == code) Ocean else Color(0xFF1C1C1E), FontWeight.SemiBold, Modifier.clickable {
            currency = code
            DisplayMoney.currency = code
            context.getSharedPreferences("lani_buyer", android.content.Context.MODE_PRIVATE).edit().putString("currency", code).apply()
            scope.launch { withContext(Dispatchers.IO) { DisplayMoney.loadRates() } }
        })
    }
    TextLine("قوفڵی بایۆمەتری", 16, if (bio) Ocean else Color(0xFF1C1C1E), FontWeight.SemiBold, Modifier.clickable {
        if (Build.VERSION.SDK_INT < 30) return@clickable
        val executor = Executors.newSingleThreadExecutor()
        val prompt = android.hardware.biometrics.BiometricPrompt.Builder(context)
            .setTitle("پشتڕاستی بکەرەوە بۆ چالاککردنی قوفڵی ئەپەکە")
            .setAllowedAuthenticators(android.hardware.biometrics.BiometricManager.Authenticators.BIOMETRIC_STRONG or android.hardware.biometrics.BiometricManager.Authenticators.DEVICE_CREDENTIAL)
            .build()
        prompt.authenticate(CancellationSignal(), executor, object : android.hardware.biometrics.BiometricPrompt.AuthenticationCallback() {
            override fun onAuthenticationSucceeded(result: android.hardware.biometrics.BiometricPrompt.AuthenticationResult?) {
                bio = !bio
                context.getSharedPreferences("lani_buyer", android.content.Context.MODE_PRIVATE).edit().putBoolean("biometric", bio).apply()
            }
        })
    })
    TextLine("سڕینەوەی کاش", 16, Ocean, FontWeight.SemiBold, Modifier.clickable {
        val prefs = context.getSharedPreferences("lani_buyer", android.content.Context.MODE_PRIVATE)
        val editor = prefs.edit()
        prefs.all.keys.filter { it.startsWith("lani_cache_") || it.startsWith("dio_cache_") }.forEach { editor.remove(it) }
        editor.apply()
    })
    TextLine(versionNote, 14, Color(0xFF6B7280), FontWeight.Medium, tabular = true)
    TextLine("پشکنینی وەشان", 16, Ocean, FontWeight.SemiBold, Modifier.clickable {
        scope.launch {
            val remote = withContext(Dispatchers.IO) { publishedVersion() }
            versionNote = if (remote.isBlank()) versionNote else "$versionNote · $remote"
        }
    })
    if (language.isBlank()) Unit
}

private fun publishedVersion(): String {
    val urls = listOf("$ApiBase/api/storefront/health", "https://download.lanicenter.com/releases/app-version.json")
    for (url in urls) {
        val result = runCatching { getResult(url) }.getOrNull() ?: continue
        val obj = result.body as? JSONObject ?: continue
        val version = obj.optString("publishedAppVersion").ifBlank { obj.optString("version") }
        if (version.isNotBlank() && version != "null") return version
    }
    return ""
}
