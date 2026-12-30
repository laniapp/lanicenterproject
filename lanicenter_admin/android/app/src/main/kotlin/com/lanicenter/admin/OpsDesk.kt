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
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextField
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.ProtocolException
import java.net.URL
import java.net.URLEncoder
import java.text.NumberFormat
import java.util.Locale

private val DeskRose = Color(0xFFE11D48)
private val DeskCanvas = Color(0xFFF2F2F7)
private val DeskInk = Color(0xFF1C1917)
private val DeskMuted = Color(0xFF57534E)
private val DeskTabular = TextStyle(fontFeatureSettings = "tnum")

private enum class DeskLang { EN, CKB, BAD, AR }

private class DeskCopy(val lang: DeskLang) {
    val rtl: Boolean = lang != DeskLang.EN
    fun t(key: String): String = (tables[lang] ?: tables.getValue(DeskLang.CKB))[key] ?: key

    companion object {
        fun current(context: Context): DeskCopy {
            val raw = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                .getString("flutter.adminSysLang", null)?.trim()?.lowercase(Locale.US) ?: "ckb"
            val lang = when (raw) {
                "en" -> DeskLang.EN
                "ar" -> DeskLang.AR
                "bad", "badini", "bahdini" -> DeskLang.BAD
                else -> DeskLang.CKB
            }
            return DeskCopy(lang)
        }

        private val tables: Map<DeskLang, Map<String, String>> = mapOf(
            DeskLang.EN to mapOf(
                "sign_in" to "Sign in", "email" to "Email", "password" to "Password", "phone" to "Phone",
                "logout" to "Sign out", "dashboard" to "Dashboard", "supporters" to "Suppliers",
                "orders" to "Orders", "finance" to "Finance", "moderation" to "Moderation",
                "ops_inbox" to "OPS inbox", "verified" to "Verified", "empty" to "Nothing here yet.",
                "hide" to "Hide", "unhide" to "Show", "search" to "Search", "status" to "Status",
                "stuck_payment" to "Stuck payment", "undelivered" to "Undelivered",
                "cod_risk" to "Cash on delivery risk", "returns" to "Returns", "all" to "All",
                "total_orgs" to "Suppliers", "active_orgs" to "Active", "new_orgs" to "New (period)",
                "suspended_orgs" to "Suspended", "orders_period" to "Orders (period)", "gmv" to "GMV",
                "fee_revenue" to "Fee revenue", "not_loaded" to "The list is not loaded.",
                "sign_in_failed" to "Sign-in failed.", "authenticator" to "Authenticator code",
                "code_not_sent" to "The code was not sent.", "not_received" to "Not received",
                "active" to "Active", "hidden" to "Hidden", "retry" to "Retry",
                "held" to "Held", "releasable" to "Ready to release", "pending_payout" to "Pending payout",
            ),
            DeskLang.CKB to mapOf(
                "sign_in" to "چوونەژوورەوە", "email" to "ئیمەیڵ", "password" to "وشەی نھێنی", "phone" to "تەلەفۆن",
                "logout" to "دەرچوون", "dashboard" to "داشبۆرد", "supporters" to "فرۆشیارەکان",
                "orders" to "داواکارییەکان", "finance" to "دارایی", "moderation" to "چاودێری",
                "ops_inbox" to "سندوقی OPS", "verified" to "پشتڕاستکراو", "empty" to "لێرە ھێشتا شتێک نییە.",
                "hide" to "شاردنەوە", "unhide" to "پیشاندان", "search" to "گەڕان", "status" to "دۆخ",
                "stuck_payment" to "پارەدانی گیریخواردوو", "undelivered" to "نەگەیشتوو",
                "cod_risk" to "مەترسی پارە لە گەیاندن", "returns" to "گەڕاوەکان", "all" to "ھەموو",
                "total_orgs" to "کۆی فرۆشیارەکان", "active_orgs" to "چالاک", "new_orgs" to "نوێ لەم ماوەیە",
                "suspended_orgs" to "ڕاگیراو", "orders_period" to "داواکارییەکان (ماوە)", "gmv" to "کۆی فرۆشتن",
                "fee_revenue" to "داھاتی کرێ", "not_loaded" to "لیستەکە بار نەکرا.",
                "sign_in_failed" to "چوونەژوورەوە سەرنەکەوت.", "authenticator" to "کۆدی پشتڕاستکردنەوە",
                "code_not_sent" to "کۆدەکە نەنێردرا.", "not_received" to "نەگەیشتووە",
                "active" to "چالاک", "hidden" to "شاراوە", "retry" to "ھەوڵبدەرەوە",
                "held" to "گیراو", "releasable" to "ئامادەی بەردان", "pending_payout" to "پارەدانی چاوەڕوان",
            ),
            DeskLang.BAD to mapOf(
                "sign_in" to "چوونە ژوورێ", "email" to "ئیمەیل", "password" to "پەسۆرد", "phone" to "تەلەفۆن",
                "logout" to "چوونە دەرێ", "dashboard" to "داشبۆرد", "supporters" to "فرۆشیار",
                "orders" to "داخوازی", "finance" to "دارایی", "moderation" to "چاودێری",
                "ops_inbox" to "سندووقا OPS", "verified" to "پشتڕاستکراو", "empty" to "ل ڤێرێ ھێشتا چ نینە.",
                "hide" to "ڤەشارتن", "unhide" to "نیشاندان", "search" to "گەڕیان", "status" to "دۆخ",
                "stuck_payment" to "پارەدانا گیریخواری", "undelivered" to "نەگەھشتی",
                "cod_risk" to "مەترسیا پارەیێ ل گەھاندنێ", "returns" to "ڤەگەڕیاو", "all" to "ھەمی",
                "total_orgs" to "کۆما فرۆشیارا", "active_orgs" to "چالاک", "new_orgs" to "نوی د ڤێ ماوەیێ دا",
                "suspended_orgs" to "ڕاگیراو", "orders_period" to "داخوازی (ماوە)", "gmv" to "کۆما فرۆتنێ",
                "fee_revenue" to "داھاتا کرێ", "not_loaded" to "لیست بار نەبوو.",
                "sign_in_failed" to "چوونە ژوورێ سەرنەکەفت.", "authenticator" to "کۆدا پشتڕاستکرنێ",
                "code_not_sent" to "کۆد نەھاتە ھنارتن.", "not_received" to "نەگەھشتی",
                "active" to "چالاک", "hidden" to "ڤەشارتی", "retry" to "ھەول بدەڤە",
                "held" to "گرتی", "releasable" to "ئامادەیە بۆ بەردان", "pending_payout" to "پارەدانا چاوەڕوان",
            ),
            DeskLang.AR to mapOf(
                "sign_in" to "تسجيل الدخول", "email" to "البريد", "password" to "كلمة المرور", "phone" to "الهاتف",
                "logout" to "تسجيل الخروج", "dashboard" to "لوحة التحكم", "supporters" to "الموردون",
                "orders" to "الطلبات", "finance" to "المالية", "moderation" to "الإشراف",
                "ops_inbox" to "صندوق OPS", "verified" to "موثّق", "empty" to "لا يوجد شيء هنا بعد.",
                "hide" to "إخفاء", "unhide" to "إظهار", "search" to "بحث", "status" to "الحالة",
                "stuck_payment" to "دفع عالق", "undelivered" to "لم يُسلّم",
                "cod_risk" to "مخاطر الدفع عند التسليم", "returns" to "المرتجعات", "all" to "الكل",
                "total_orgs" to "الموردون", "active_orgs" to "نشط", "new_orgs" to "جديد في الفترة",
                "suspended_orgs" to "موقوف", "orders_period" to "الطلبات في الفترة", "gmv" to "إجمالي المبيعات",
                "fee_revenue" to "إيراد الرسوم", "not_loaded" to "القائمة لم تُحمّل.",
                "sign_in_failed" to "فشل تسجيل الدخول.", "authenticator" to "رمز المصادقة",
                "code_not_sent" to "لم يُرسل الرمز.", "not_received" to "لم يصل",
                "active" to "نشط", "hidden" to "مخفي", "retry" to "إعادة المحاولة",
                "held" to "محجوز", "releasable" to "جاهز للإفراج", "pending_payout" to "دفعة معلّقة",
            ),
        )
    }
}

internal enum class DeskSection {
    Inbox, Dashboard, Sellers, Catalog, Orders, Finance,
    Buyers, Bank, Inquiries, Dropship, Owners, Categories, Applications, Kyc, People, Audit,
    Security, Support, InstallLinks, Settings, Monetization, Health, Account, ServiceEvents, Search,
}

private data class DeskFact(val id: String, val label: String, val value: String)
private data class DeskRow(val id: String, val title: String, val subtitle: String, val trailing: String, val facts: List<DeskFact>)
private enum class DeskPhase { Loading, Ready, NotLoaded, Failed }
private data class DeskReply(val code: Int, val json: JSONObject?)

private object DeskHttp {
    fun send(context: Context, path: String, method: String = "GET", query: Map<String, String> = emptyMap(), body: JSONObject? = null): DeskReply {
        val qs = if (query.isEmpty()) "" else query.entries.joinToString("&", prefix = "?") { (key, value) ->
            URLEncoder.encode(key, "UTF-8") + "=" + URLEncoder.encode(value, "UTF-8")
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
                connection.setRequestProperty("Accept-Language", DeskCopy.current(context).lang.name.lowercase(Locale.US))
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
                DeskReply(code, json)
            } finally {
                connection.disconnect()
            }
        } catch (_: Throwable) {
            DeskReply(0, null)
        }
    }
}

private fun jsonText(value: Any?): String {
    if (value == null || value == JSONObject.NULL) return ""
    return when (value) {
        is String -> value.trim()
        is Number -> value.toString()
        else -> ""
    }
}

private fun jsonList(value: Any?): List<JSONObject> {
    val array = value as? JSONArray ?: return emptyList()
    return buildList {
        for (index in 0 until array.length()) array.optJSONObject(index)?.let { add(it) }
    }
}

private fun grouped(value: Any?): String {
    val number = when (value) {
        is Number -> value.toDouble()
        is String -> value.toDoubleOrNull()
        else -> null
    } ?: return ""
    return NumberFormat.getIntegerInstance(Locale.US).format(number)
}

private fun money(value: Any?): String {
    val text = grouped(value)
    return if (text.isEmpty()) "" else "$text IQD"
}

private fun safeMessage(json: JSONObject?, secret: String, fallback: String): String {
    val message = jsonText(json?.opt("error"))
    if (message.isEmpty() || message.length > 160) return fallback
    if (secret.isNotEmpty() && message.contains(secret, ignoreCase = true)) return fallback
    return message
}

private sealed interface LoginOutcome {
    data object SignedIn : LoginOutcome
    data object NeedPasswordTotp : LoginOutcome
    data object OtpSent : LoginOutcome
    data class NeedMfa(val token: String) : LoginOutcome
    data class Failed(val message: String) : LoginOutcome
}

private fun finishLogin(reply: DeskReply, secret: String, fallback: String, context: Context): LoginOutcome {
    val map = reply.json ?: return LoginOutcome.Failed(fallback)
    val status = jsonText(map.opt("status"))
    val challenge = jsonText(map.opt("challenge"))
    if (status == "mfa_required" || challenge == "totp") {
        val mfa = jsonText(map.opt("mfaToken"))
        return if (mfa.isEmpty()) LoginOutcome.NeedPasswordTotp else LoginOutcome.NeedMfa(mfa)
    }
    if (reply.code !in 200..299) return LoginOutcome.Failed(safeMessage(map, secret, fallback))
    val token = jsonText(map.opt("token"))
    if (token.isEmpty()) return LoginOutcome.Failed(fallback)
    OpsSession.store(context, token)
    return LoginOutcome.SignedIn
}

@Composable
fun OpsRoot() {
    val context = LocalContext.current.applicationContext
    val copy = remember { DeskCopy.current(context) }
    var signedIn by remember { mutableStateOf(!OpsSession.bearer(context).isNullOrEmpty()) }
    CompositionLocalProvider(LocalLayoutDirection provides if (copy.rtl) LayoutDirection.Rtl else LayoutDirection.Ltr) {
        MaterialTheme(colorScheme = lightColorScheme(primary = DeskRose, onPrimary = Color.White, background = DeskCanvas, surface = Color.White, onSurface = DeskInk)) {
            if (signedIn) {
                OpsDesk(onSignedOut = { signedIn = false })
            } else {
                OpsLogin(onSignedIn = { signedIn = true })
            }
        }
    }
}

@Composable
private fun OpsLogin(onSignedIn: () -> Unit) {
    val context = LocalContext.current.applicationContext
    val copy = remember { DeskCopy.current(context) }
    val scope = rememberCoroutineScope()
    var email by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var phone by remember { mutableStateOf("") }
    var code by remember { mutableStateOf("") }
    var totp by remember { mutableStateOf("") }
    var phoneMode by remember { mutableStateOf(false) }
    var otpSent by remember { mutableStateOf(false) }
    var needTotp by remember { mutableStateOf(false) }
    var mfaToken by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf("") }
    Column(Modifier.fillMaxSize().background(DeskCanvas).verticalScroll(rememberScrollState()).padding(20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text("Lani OPS", color = DeskRose, fontSize = 28.sp, fontWeight = FontWeight.Bold)
        Text(copy.t("sign_in"), color = DeskInk, fontSize = 20.sp, fontWeight = FontWeight.SemiBold)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            DeskChip(copy.t("password"), !phoneMode) { phoneMode = false }
            DeskChip(copy.t("phone"), phoneMode) { phoneMode = true }
        }
        if (phoneMode) {
            DeskField(copy.t("phone"), phone, false) { phone = it }
            if (otpSent) DeskField(copy.t("authenticator"), code, false) { code = it }
        } else {
            DeskField(copy.t("email"), email, false) { email = it }
            DeskField(copy.t("password"), password, true) { password = it }
        }
        if (needTotp) DeskField(copy.t("authenticator"), totp, false) { totp = it }
        if (error.isNotEmpty()) Text(error, color = DeskRose)
        Button(
            onClick = {
                if (busy) return@Button
                busy = true
                error = ""
                scope.launch {
                    val outcome = withContext(Dispatchers.IO) {
                        if (phoneMode) {
                            if (needTotp && mfaToken.isNotEmpty()) {
                                val reply = DeskHttp.send(context, "/api/platform/auth/verify-login-mfa", "POST", body = JSONObject().put("mfaToken", mfaToken).put("code", totp))
                                finishLogin(reply, totp, copy.t("sign_in_failed"), context)
                            } else if (otpSent) {
                                val body = JSONObject().put("phone", phone).put("code", code)
                                if (totp.isNotEmpty()) body.put("totpCode", totp)
                                finishLogin(DeskHttp.send(context, "/api/platform/auth/verify-login-otp", "POST", body = body), code, copy.t("sign_in_failed"), context)
                            } else {
                                val reply = DeskHttp.send(context, "/api/platform/auth/send-login-otp", "POST", body = JSONObject().put("phoneNumber", phone).put("phone", phone).put("provider", "whatsapp").put("app", "admin"))
                                if (reply.code == 401 || reply.code == 403) LoginOutcome.Failed(copy.t("sign_in_failed"))
                                else if (reply.code !in 200..299) LoginOutcome.Failed(copy.t("code_not_sent"))
                                else LoginOutcome.OtpSent
                            }
                        } else {
                            val body = JSONObject().put("email", email.trim().lowercase(Locale.US)).put("password", password)
                            if (needTotp && totp.isNotEmpty()) body.put("totpCode", totp)
                            finishLogin(DeskHttp.send(context, "/api/platform/login", "POST", body = body), password, copy.t("sign_in_failed"), context)
                        }
                    }
                    busy = false
                    when (outcome) {
                        LoginOutcome.SignedIn -> onSignedIn()
                        LoginOutcome.NeedPasswordTotp -> needTotp = true
                        LoginOutcome.OtpSent -> otpSent = true
                        is LoginOutcome.NeedMfa -> { mfaToken = outcome.token; needTotp = true }
                        is LoginOutcome.Failed -> error = outcome.message
                    }
                }
            },
            enabled = !busy,
            colors = ButtonDefaults.buttonColors(containerColor = DeskRose, contentColor = Color.White),
            shape = RoundedCornerShape(999.dp),
        ) { Text(copy.t("sign_in")) }
    }
}

@Composable
private fun DeskField(label: String, value: String, secure: Boolean, onChange: (String) -> Unit) {
    Column {
        Text(label, color = DeskMuted, fontSize = 12.sp, fontWeight = FontWeight.Bold)
        TextField(
            value = value,
            onValueChange = onChange,
            singleLine = true,
            visualTransformation = if (secure) PasswordVisualTransformation() else androidx.compose.ui.text.input.VisualTransformation.None,
            keyboardOptions = KeyboardOptions(keyboardType = if (secure) KeyboardType.Password else KeyboardType.Text),
            modifier = Modifier.fillMaxWidth(),
        )
    }
}

@Composable
private fun OpsDesk(onSignedOut: () -> Unit) {
    val context = LocalContext.current.applicationContext
    val copy = remember { DeskCopy.current(context) }
    val scope = rememberCoroutineScope()
    var section by remember { mutableStateOf(DeskSection.Inbox) }
    Column(Modifier.fillMaxSize().background(DeskCanvas)) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(section.title(copy), modifier = Modifier.weight(1f), fontSize = 28.sp, fontWeight = FontWeight.Bold, color = DeskInk)
            Button(onClick = {
                scope.launch {
                    withContext(Dispatchers.IO) { DeskHttp.send(context, "/api/platform/logout", "POST") }
                    OpsSession.clear(context)
                    onSignedOut()
                }
            }, colors = ButtonDefaults.buttonColors(containerColor = Color.White, contentColor = DeskRose)) {
                Text(copy.t("logout"))
            }
        }
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 20.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            DeskSection.entries.forEach { item ->
                DeskChip(item.title(copy), item == section) { section = item }
            }
        }
        Box(Modifier.fillMaxSize()) {
            when (section) {
                DeskSection.Inbox -> OpsInboxPage()
                DeskSection.Dashboard -> DashboardPage()
                DeskSection.Sellers -> SellersPage()
                DeskSection.Catalog -> CatalogPage()
                DeskSection.Orders -> OrdersPage()
                DeskSection.Finance -> FinancePage()
                else -> OpsRestPage(section)
            }
        }
    }
}

private fun DeskSection.title(copy: DeskCopy): String = when (this) {
    DeskSection.Inbox -> copy.t("ops_inbox")
    DeskSection.Dashboard -> copy.t("dashboard")
    DeskSection.Sellers -> copy.t("supporters")
    DeskSection.Catalog -> copy.t("moderation")
    DeskSection.Orders -> copy.t("orders")
    DeskSection.Finance -> copy.t("finance")
    DeskSection.Buyers -> if (copy.lang == DeskLang.CKB) "کڕیاران" else if (copy.lang == DeskLang.AR) "المشترون" else "Buyers"
    DeskSection.Bank -> if (copy.lang == DeskLang.CKB) "بانک" else if (copy.lang == DeskLang.AR) "البنك" else "Bank"
    DeskSection.Inquiries -> if (copy.lang == DeskLang.CKB) "پرسیارەکان" else if (copy.lang == DeskLang.AR) "الاستفسارات" else "Inquiries"
    DeskSection.Dropship -> if (copy.lang == DeskLang.CKB) "دروپشیپ" else "Dropship"
    DeskSection.Owners -> if (copy.lang == DeskLang.CKB) "خاوەنەکان" else if (copy.lang == DeskLang.AR) "المالكون" else "Owners"
    DeskSection.Categories -> if (copy.lang == DeskLang.CKB) "پۆلەکان" else if (copy.lang == DeskLang.AR) "الفئات" else "Categories"
    DeskSection.Applications -> if (copy.lang == DeskLang.CKB) "داواکاریی فرۆشیار" else if (copy.lang == DeskLang.AR) "طلبات المورد" else "Supplier applications"
    DeskSection.Kyc -> if (copy.lang == DeskLang.CKB) "پشکنینی بەڵگە" else if (copy.lang == DeskLang.AR) "مراجعة الوثائق" else "KYC review"
    DeskSection.People -> if (copy.lang == DeskLang.CKB) "خەڵک" else if (copy.lang == DeskLang.AR) "الأشخاص" else "People"
    DeskSection.Audit -> if (copy.lang == DeskLang.CKB) "تۆماری چالاکی" else if (copy.lang == DeskLang.AR) "سجل النشاط" else "Audit log"
    DeskSection.Security -> if (copy.lang == DeskLang.CKB) "ئاسایش" else if (copy.lang == DeskLang.AR) "الأمان" else "Security"
    DeskSection.Support -> if (copy.lang == DeskLang.CKB) "بەستەری دێسک" else if (copy.lang == DeskLang.AR) "روابط الدعم" else "Support links"
    DeskSection.InstallLinks -> if (copy.lang == DeskLang.CKB) "بەستەری دامەزراندن" else if (copy.lang == DeskLang.AR) "روابط التثبيت" else "Install links"
    DeskSection.Settings -> if (copy.lang == DeskLang.CKB) "ڕێکخستنەکان" else if (copy.lang == DeskLang.AR) "الإعدادات" else "Settings"
    DeskSection.Monetization -> if (copy.lang == DeskLang.CKB) "داھات" else if (copy.lang == DeskLang.AR) "الإيراد" else "Monetization"
    DeskSection.Health -> if (copy.lang == DeskLang.CKB) "تەندروستی سیستەم" else if (copy.lang == DeskLang.AR) "صحة النظام" else "Health"
    DeskSection.Account -> if (copy.lang == DeskLang.CKB) "ھەژمار" else if (copy.lang == DeskLang.AR) "الحساب" else "Account"
    DeskSection.ServiceEvents -> if (copy.lang == DeskLang.CKB) "ڕووداوەکانی خزمەت" else if (copy.lang == DeskLang.AR) "أحداث الخدمة" else "Service events"
    DeskSection.Search -> if (copy.lang == DeskLang.CKB) "گەڕان" else if (copy.lang == DeskLang.AR) "بحث" else "Search"
}

@Composable
private fun DeskChip(label: String, selected: Boolean, onClick: () -> Unit) {
    Surface(onClick = onClick, color = if (selected) DeskRose else Color.White, contentColor = if (selected) Color.White else DeskInk, shape = RoundedCornerShape(999.dp)) {
        Text(label, modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp), fontWeight = FontWeight.SemiBold, fontSize = 13.sp)
    }
}

@Composable
private fun DashboardPage() {
    val context = LocalContext.current.applicationContext
    val copy = remember { DeskCopy.current(context) }
    var phase by remember { mutableStateOf(DeskPhase.Loading) }
    var metrics by remember { mutableStateOf<List<DeskFact>>(emptyList()) }
    var rows by remember { mutableStateOf<List<DeskRow>>(emptyList()) }
    fun load() {
        phase = DeskPhase.Loading
        Thread {
            val reply = DeskHttp.send(context, "/api/platform/dashboard", query = mapOf("days" to "30"))
            val nextPhase: DeskPhase
            var nextMetrics = emptyList<DeskFact>()
            var nextRows = emptyList<DeskRow>()
            if (reply.code == 401 || reply.code == 403) nextPhase = DeskPhase.NotLoaded
            else if (reply.code !in 200..299 || reply.json == null) nextPhase = DeskPhase.Failed
            else {
                val dash = reply.json.optJSONObject("dashboard") ?: reply.json
                val facts = ArrayList<DeskFact>()
                fun add(key: String, label: String, money: Boolean) {
                    val text = if (money) money(dash.opt(key)) else grouped(dash.opt(key))
                    if (text.isNotEmpty()) facts.add(DeskFact(key, label, text))
                }
                add("totalOrgs", copy.t("total_orgs"), false)
                add("activeOrgs", copy.t("active_orgs"), false)
                add("suspendedOrgs", copy.t("suspended_orgs"), false)
                add("newOrgs", copy.t("new_orgs"), false)
                add("ordersInPeriod", copy.t("orders_period"), false)
                add("gmvIqd", copy.t("gmv"), true)
                dash.optJSONObject("money")?.let { moneyMap ->
                    fun addMoney(key: String, label: String, money: Boolean) {
                        val text = if (money) money(moneyMap.opt(key)) else grouped(moneyMap.opt(key))
                        if (text.isNotEmpty()) facts.add(DeskFact("money.$key", label, text))
                    }
                    addMoney("heldNetIqd", copy.t("held"), true)
                    addMoney("releasableNetIqd", copy.t("releasable"), true)
                    addMoney("feeRevenueIqd", copy.t("fee_revenue"), true)
                    addMoney("pendingPayoutIqd", copy.t("pending_payout"), true)
                }
                val queues = DeskHttp.send(context, "/api/platform/queues")
                if (queues.code in 200..299 && queues.json != null) {
                    val bag = queues.json.optJSONObject("queues") ?: queues.json
                    val keys = bag.keys()
                    while (keys.hasNext()) {
                        val key = keys.next()
                        val value = bag.opt(key)
                        if (value is JSONObject || value is org.json.JSONArray) continue
                        val text = jsonText(value)
                        if (text.isNotEmpty()) facts.add(DeskFact("queues.$key", key, text))
                    }
                }
                nextMetrics = facts
                nextRows = jsonList(dash.opt("topSellers")).mapNotNull { item ->
                    val name = jsonText(item.opt("name")).ifEmpty { jsonText(item.opt("sellerName")) }
                    val id = jsonText(item.opt("id")).ifEmpty { name }
                    if (name.isEmpty() && id.isEmpty()) return@mapNotNull null
                    DeskRow(id, name.ifEmpty { id }, "", money(item.opt("gmvIqd")), emptyList())
                }
                nextPhase = DeskPhase.Ready
            }
            android.os.Handler(android.os.Looper.getMainLooper()).post {
                metrics = nextMetrics
                rows = nextRows
                phase = nextPhase
            }
        }.start()
    }
    androidx.compose.runtime.LaunchedEffect(Unit) { load() }
    MetricBody(phase, metrics, rows, copy, ::load)
}

@Composable
private fun MetricBody(phase: DeskPhase, metrics: List<DeskFact>, rows: List<DeskRow>, copy: DeskCopy, retry: () -> Unit) {
    when (phase) {
        DeskPhase.Loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = DeskRose) }
        DeskPhase.NotLoaded -> Text(copy.t("not_loaded"), modifier = Modifier.padding(20.dp))
        DeskPhase.Failed -> Column(Modifier.padding(20.dp)) {
            Text(copy.t("not_loaded"))
            Button(onClick = retry, colors = ButtonDefaults.buttonColors(containerColor = DeskRose)) { Text(copy.t("retry")) }
        }
        DeskPhase.Ready -> {
            if (metrics.isEmpty() && rows.isEmpty()) Text(copy.t("empty"), modifier = Modifier.padding(20.dp))
            else Column(Modifier.verticalScroll(rememberScrollState()).padding(20.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                metrics.forEach { fact ->
                    Column(Modifier.fillMaxWidth().background(Color.White, RoundedCornerShape(16.dp)).padding(12.dp)) {
                        Text(fact.label, color = DeskMuted, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                        Text(fact.value, fontSize = 20.sp, fontWeight = FontWeight.Bold, style = DeskTabular)
                    }
                }
                rows.forEach { row ->
                    Column(Modifier.fillMaxWidth().background(Color.White, RoundedCornerShape(16.dp)).padding(16.dp)) {
                        Text(row.title, fontWeight = FontWeight.Bold)
                        if (row.trailing.isNotEmpty()) Text(row.trailing, color = DeskRose, style = DeskTabular)
                    }
                }
            }
        }
    }
}

@Composable
private fun SellersPage() {
    val context = LocalContext.current.applicationContext
    val copy = remember { DeskCopy.current(context) }
    var phase by remember { mutableStateOf(DeskPhase.Loading) }
    var rows by remember { mutableStateOf<List<DeskRow>>(emptyList()) }
    var query by remember { mutableStateOf("") }
    var verifiedOnly by remember { mutableStateOf(false) }
    var selected by remember { mutableStateOf<DeskRow?>(null) }
    var note by remember { mutableStateOf("") }
    var draft by remember { mutableStateOf("") }
    fun load() {
        phase = DeskPhase.Loading
        Thread {
            val queryMap = mutableMapOf("page" to "1", "pageSize" to "50")
            if (query.isNotBlank()) queryMap["q"] = query.trim()
            val reply = DeskHttp.send(context, "/api/platform/organizations", query = queryMap)
            val parsed = parseRows(reply) { item ->
                val id = jsonText(item.opt("id"))
                if (id.isEmpty()) return@parseRows null
                val verified = item.optBoolean("verified", false)
                val name = jsonText(item.opt("name")).ifEmpty { id }
                DeskRow(id, name, listOf(jsonText(item.opt("publicId")), jsonText(item.opt("businessType"))).filter { it.isNotEmpty() }.joinToString(" · "), if (item.opt("isActive") == false) copy.t("suspended_orgs") else copy.t("active"), listOf(
                    DeskFact("verified", copy.t("verified"), if (verified) "true" else "false"),
                    DeskFact("phone", copy.t("phone"), jsonText(item.opt("phone"))),
                    DeskFact("products", copy.t("moderation"), grouped(item.opt("products"))),
                    DeskFact("orders", copy.t("orders"), grouped(item.opt("orders"))),
                ).filter { it.value.isNotEmpty() })
            }
            android.os.Handler(android.os.Looper.getMainLooper()).post {
                phase = parsed.first
                rows = parsed.second
            }
        }.start()
    }
    fun post(path: String, body: JSONObject?) {
        Thread {
            val reply = DeskHttp.send(context, path, "POST", body = body)
            android.os.Handler(android.os.Looper.getMainLooper()).post {
                if (reply.code == 401 || reply.code == 403) phase = DeskPhase.NotLoaded
                else if (reply.code !in 200..299) note = copy.t("sign_in_failed")
                else { note = ""; load() }
            }
        }.start()
    }
    androidx.compose.runtime.LaunchedEffect(Unit) { load() }
    Column(Modifier.fillMaxSize()) {
        Row(Modifier.padding(horizontal = 20.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(copy.t("verified"), modifier = Modifier.weight(1f))
            Switch(checked = verifiedOnly, onCheckedChange = { verifiedOnly = it })
        }
        TextField(value = draft, onValueChange = { draft = it }, modifier = Modifier.padding(horizontal = 20.dp).fillMaxWidth(), singleLine = true)
        ListBody(copy, query, { query = it }, ::load, phase, if (verifiedOnly) rows.filter { it.facts.any { fact -> fact.id == "verified" && fact.value == "true" } } else rows, selected, { selected = it }, note) { row ->
            val bits = draft.split("|").map { it.trim() }.filter { it.isNotEmpty() }
            Button(onClick = {
                val current = row.facts.any { it.id == "verified" && it.value == "true" }
                post("/api/platform/suppliers/${row.id}/flags", JSONObject().put("verified", !current))
            }, colors = ButtonDefaults.buttonColors(containerColor = DeskRose)) { Text(copy.t("verified")) }
            Button(onClick = {
                if (bits.size < 2) note = copy.t("sign_in_failed")
                else post("/api/platform/organizations/${row.id}/owners", JSONObject().put("email", bits[0]).put("password", bits[1]).put("name", if (bits.size > 2) bits[2] else "Owner").put("storeRole", "OWNER"))
            }, colors = ButtonDefaults.buttonColors(containerColor = DeskRose)) { Text("Team") }
            Button(onClick = {
                val amount = bits.firstOrNull()?.toIntOrNull()
                if (amount == null || amount <= 0) note = copy.t("sign_in_failed")
                else post("/api/platform/payouts", JSONObject().put("sellerId", row.id).put("amountIqd", amount).put("provider", "manual"))
            }, colors = ButtonDefaults.buttonColors(containerColor = DeskRose)) { Text("Payout") }
            Button(onClick = {
                val id = if (bits.size == 1) bits[0] else ""
                if (id.isEmpty()) note = copy.t("sign_in_failed")
                else post("/api/platform/settlements/$id/release", null)
            }, colors = ButtonDefaults.buttonColors(containerColor = DeskRose)) { Text("Release") }
            Button(onClick = {
                if (bits.size < 2) note = copy.t("sign_in_failed")
                else post("/api/platform/organizations/${row.id}/store-settings", JSONObject().put("settings", JSONObject().put("companyName", bits[0]).put("sysSupportPhone", bits[1]).put("publicVerified", "true")).put("verified", true))
            }, colors = ButtonDefaults.buttonColors(containerColor = DeskRose)) { Text("Store") }
        }
    }
}

@Composable
private fun CatalogPage() {
    val context = LocalContext.current.applicationContext
    val copy = remember { DeskCopy.current(context) }
    var phase by remember { mutableStateOf(DeskPhase.Loading) }
    var rows by remember { mutableStateOf<List<DeskRow>>(emptyList()) }
    var query by remember { mutableStateOf("") }
    var selected by remember { mutableStateOf<DeskRow?>(null) }
    var note by remember { mutableStateOf("") }
    fun load() {
        phase = DeskPhase.Loading
        Thread {
            val queryMap = mutableMapOf("page" to "1", "pageSize" to "40")
            if (query.isNotBlank()) queryMap["q"] = query.trim()
            val reply = DeskHttp.send(context, "/api/platform/products", query = queryMap)
            val parsed = parseRows(reply) { item ->
                val id = jsonText(item.opt("id"))
                if (id.isEmpty()) return@parseRows null
                val name = listOf("nameCkb", "nameEn", "brand").firstNotNullOfOrNull { key -> jsonText(item.opt(key)).ifEmpty { null } } ?: id
                val seller = jsonText(item.opt("sellerName")).ifEmpty { jsonText(item.opt("sellerId")) }
                val available = item.opt("isAvailable") != false
                val price = money(item.opt("priceIqd")).ifEmpty { money(item.opt("minPriceIqd")) }
                DeskRow(id, name, seller, if (available) copy.t("active") else copy.t("hidden"), listOf(
                    DeskFact("seller", copy.t("supporters"), seller),
                    DeskFact("price", "IQD", price),
                ).filter { it.value.isNotEmpty() })
            }
            android.os.Handler(android.os.Looper.getMainLooper()).post { phase = parsed.first; rows = parsed.second }
        }.start()
    }
    androidx.compose.runtime.LaunchedEffect(Unit) { load() }
    ListBody(copy, query, { query = it }, ::load, phase, rows, selected, { selected = it }, note) { row ->
        val hide = row.trailing != copy.t("hidden")
        Button(onClick = {
            Thread {
                val reply = DeskHttp.send(context, "/api/platform/products/${row.id}/hide", "POST", body = JSONObject().put("hide", hide))
                android.os.Handler(android.os.Looper.getMainLooper()).post {
                    if (reply.code == 401 || reply.code == 403) phase = DeskPhase.NotLoaded
                    else if (reply.code !in 200..299) note = copy.t("sign_in_failed")
                    else load()
                }
            }.start()
        }, colors = ButtonDefaults.buttonColors(containerColor = DeskRose)) { Text(if (hide) copy.t("hide") else copy.t("unhide")) }
    }
}

@Composable
private fun OrdersPage() {
    val context = LocalContext.current.applicationContext
    val copy = remember { DeskCopy.current(context) }
    var phase by remember { mutableStateOf(DeskPhase.Loading) }
    var rows by remember { mutableStateOf<List<DeskRow>>(emptyList()) }
    var query by remember { mutableStateOf("") }
    var queue by remember { mutableStateOf("") }
    var selected by remember { mutableStateOf<DeskRow?>(null) }
    var note by remember { mutableStateOf("") }
    var draft by remember { mutableStateOf("") }
    val queues = listOf("" to copy.t("all"), "stuck_payment" to copy.t("stuck_payment"), "undelivered" to copy.t("undelivered"), "cod_risk" to copy.t("cod_risk"), "returns" to copy.t("returns"))
    fun load() {
        phase = DeskPhase.Loading
        Thread {
            val queryMap = mutableMapOf("page" to "1", "pageSize" to "40")
            if (query.isNotBlank()) queryMap["q"] = query.trim()
            if (queue.isNotEmpty()) queryMap["filter"] = queue
            val reply = DeskHttp.send(context, "/api/platform/orders", query = queryMap)
            val parsed = parseRows(reply) { item ->
                val id = jsonText(item.opt("id"))
                if (id.isEmpty()) return@parseRows null
                val customer = jsonText(item.opt("customerName")).ifEmpty { id }
                val seller = jsonText(item.opt("sellerName"))
                val status = jsonText(item.opt("status"))
                val total = money(item.opt("totalIqd"))
                DeskRow(id, customer, listOf(seller, status).filter { it.isNotEmpty() }.joinToString(" · "), total, listOf(
                    DeskFact("seller", copy.t("supporters"), seller),
                    DeskFact("status", copy.t("status"), status),
                    DeskFact("pay", copy.t("orders"), listOf(jsonText(item.opt("paymentMethod")), jsonText(item.opt("paymentStatus"))).filter { it.isNotEmpty() }.joinToString(" · ")),
                    DeskFact("total", "IQD", total),
                ).filter { it.value.isNotEmpty() })
            }
            android.os.Handler(android.os.Looper.getMainLooper()).post { phase = parsed.first; rows = parsed.second }
        }.start()
    }
    androidx.compose.runtime.LaunchedEffect(queue) { load() }
    androidx.compose.runtime.LaunchedEffect(selected?.id) {
        val id = selected?.id ?: return@LaunchedEffect
        val current = selected ?: return@LaunchedEffect
        Thread {
            val reply = DeskHttp.send(context, "/api/platform/orders/$id")
            val order = reply.json?.optJSONObject("order") ?: reply.json
            val buyerId = jsonText(order?.optJSONObject("buyer")?.opt("id"))
            val sellerId = jsonText(order?.optJSONObject("seller")?.opt("id"))
            val lines = order?.optJSONArray("lines")
            var productId = ""
            if (lines != null) {
                for (index in 0 until lines.length()) {
                    val line = lines.optJSONObject(index) ?: continue
                    val direct = jsonText(line.opt("productId"))
                    val nested = jsonText(line.optJSONObject("product")?.opt("id"))
                    productId = direct.ifEmpty { nested }
                    if (productId.isNotEmpty()) break
                }
            }
            val extra = listOf(
                DeskFact("buyerId", "buyerId", buyerId),
                DeskFact("sellerId", "sellerId", sellerId),
                DeskFact("productId", "productId", productId),
            ).filter { it.value.isNotEmpty() }
            android.os.Handler(android.os.Looper.getMainLooper()).post {
                if (reply.code in 200..299 && selected?.id == id) selected = current.copy(facts = current.facts + extra)
            }
        }.start()
    }
    Column(Modifier.fillMaxSize()) {
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 20.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            queues.forEach { (value, label) -> DeskChip(label, queue == value) { queue = value } }
        }
        TextField(value = draft, onValueChange = { draft = it }, modifier = Modifier.padding(horizontal = 20.dp).fillMaxWidth(), singleLine = true)
        ListBody(copy, query, { query = it }, ::load, phase, rows, selected, { selected = it }, note) { row ->
            fun act(path: String, body: JSONObject?) {
                Thread {
                    val reply = DeskHttp.send(context, path, "POST", body = body)
                    android.os.Handler(android.os.Looper.getMainLooper()).post {
                        if (reply.code == 401 || reply.code == 403) phase = DeskPhase.NotLoaded
                        else note = if (reply.code in 200..299) "" else copy.t("sign_in_failed")
                    }
                }.start()
            }
            Button(onClick = { act("/api/platform/orders/${row.id}/not-received", null) }, colors = ButtonDefaults.buttonColors(containerColor = DeskRose)) { Text(copy.t("not_received")) }
            listOf("note", "payment_exception", "mark_return", "force_cancel", "delete").forEach { name ->
                Button(onClick = { act("/api/platform/orders/${row.id}/action", JSONObject().put("action", name)) }, colors = ButtonDefaults.buttonColors(containerColor = DeskRose)) { Text(name) }
            }
            Button(onClick = {
                val buyer = row.facts.firstOrNull { it.id == "buyerId" }?.value.orEmpty()
                val reason = draft.trim()
                if (buyer.isEmpty() || reason.isEmpty()) note = copy.t("sign_in_failed")
                else act("/api/platform/buyers/$buyer/active", JSONObject().put("isActive", false).put("reason", reason))
            }, colors = ButtonDefaults.buttonColors(containerColor = DeskRose)) { Text("Ban buyer") }
            Button(onClick = {
                val seller = row.facts.firstOrNull { it.id == "sellerId" }?.value.orEmpty()
                val reason = draft.trim()
                if (seller.isEmpty() || reason.isEmpty()) note = copy.t("sign_in_failed")
                else act("/api/platform/organizations/$seller/active", JSONObject().put("isActive", false).put("reason", reason))
            }, colors = ButtonDefaults.buttonColors(containerColor = DeskRose)) { Text("Block supplier") }
            Button(onClick = {
                val product = row.facts.firstOrNull { it.id == "productId" }?.value.orEmpty()
                if (product.isEmpty()) note = copy.t("sign_in_failed")
                else act("/api/platform/products/$product/hide", JSONObject().put("hide", true))
            }, colors = ButtonDefaults.buttonColors(containerColor = DeskRose)) { Text("Hide line") }
        }
    }
}

@Composable
private fun FinancePage() {
    val context = LocalContext.current.applicationContext
    val copy = remember { DeskCopy.current(context) }
    var phase by remember { mutableStateOf(DeskPhase.Loading) }
    var metrics by remember { mutableStateOf<List<DeskFact>>(emptyList()) }
    var rows by remember { mutableStateOf<List<DeskRow>>(emptyList()) }
    var selected by remember { mutableStateOf<DeskRow?>(null) }
    var draft by remember { mutableStateOf("") }
    var note by remember { mutableStateOf("") }
    fun load() {
        phase = DeskPhase.Loading
        Thread {
            val summary = DeskHttp.send(context, "/api/platform/finance/summary")
            val settlements = DeskHttp.send(context, "/api/platform/settlements", query = mapOf("page" to "1", "pageSize" to "40", "status" to "OPEN"))
            val ready = DeskHttp.send(context, "/api/platform/settlements", query = mapOf("page" to "1", "pageSize" to "40", "status" to "RELEASABLE"))
            val payouts = DeskHttp.send(context, "/api/platform/payouts")
            val ledger = DeskHttp.send(context, "/api/platform/ledger", query = mapOf("page" to "1", "pageSize" to "40"))
            val handler = android.os.Handler(android.os.Looper.getMainLooper())
            if (summary.code == 401 || summary.code == 403) {
                handler.post { phase = DeskPhase.NotLoaded }
                return@Thread
            }
            val sum = summary.json
            if (summary.code !in 200..299 || sum == null) {
                handler.post { phase = DeskPhase.Failed }
                return@Thread
            }
            val facts = ArrayList<DeskFact>()
            fun add(key: String, label: String, money: Boolean) {
                val text = if (money) money(sum.opt(key)) else grouped(sum.opt(key))
                if (text.isNotEmpty()) facts.add(DeskFact(key, label, text))
            }
            add("heldNetIqd", copy.t("held"), true)
            add("heldCount", copy.t("held"), false)
            add("releasableNetIqd", copy.t("releasable"), true)
            add("feeRevenueIqd", copy.t("fee_revenue"), true)
            add("pendingPayoutIqd", copy.t("pending_payout"), true)
            val list = ArrayList<DeskRow>()
            settlements.json?.let { root ->
                jsonList(root.opt("items")).forEach { item ->
                    val id = jsonText(item.opt("id"))
                    if (id.isEmpty()) return@forEach
                    val net = money(item.opt("netIqd")).ifEmpty { money(item.opt("amountIqd")) }
                    list.add(DeskRow("s-$id", jsonText(item.opt("sellerName")).ifEmpty { id }, jsonText(item.opt("status")), net, listOf(DeskFact("net", "IQD", net)).filter { it.value.isNotEmpty() }))
                }
            }
            ready.json?.let { root ->
                jsonList(root.opt("items")).forEach { item ->
                    val id = jsonText(item.opt("id"))
                    if (id.isEmpty() || list.any { it.id == "s-$id" }) return@forEach
                    val net = money(item.opt("netIqd")).ifEmpty { money(item.opt("amountIqd")) }
                    list.add(DeskRow("s-$id", jsonText(item.opt("sellerName")).ifEmpty { id }, "RELEASABLE", net, listOf(DeskFact("net", "IQD", net)).filter { it.value.isNotEmpty() }))
                }
            }
            payouts.json?.let { root ->
                jsonList(root.opt("items")).forEach { item ->
                    val status = jsonText(item.opt("status"))
                    if (status != "PENDING" && status != "PROCESSING") return@forEach
                    val id = jsonText(item.opt("id"))
                    if (id.isEmpty()) return@forEach
                    val amount = money(item.opt("amountIqd"))
                    list.add(DeskRow("p-$id", id, status, amount, listOf(DeskFact("amount", "IQD", amount), DeskFact("status", copy.t("status"), status)).filter { it.value.isNotEmpty() }))
                }
            }
            ledger.json?.let { root ->
                jsonList(root.opt("items")).forEach { item ->
                    val id = jsonText(item.opt("id"))
                    if (id.isEmpty()) return@forEach
                    val amount = money(item.opt("amountIqd"))
                    list.add(DeskRow("l-$id", jsonText(item.opt("accountType")).ifEmpty { id }, jsonText(item.opt("sellerId")), amount, emptyList()))
                }
            }
            handler.post { metrics = facts; rows = list; phase = DeskPhase.Ready }
        }.start()
    }
    androidx.compose.runtime.LaunchedEffect(Unit) { load() }
    fun moneyAct(path: String, body: JSONObject?) {
        Thread {
            val reply = DeskHttp.send(context, path, "POST", body = body)
            android.os.Handler(android.os.Looper.getMainLooper()).post {
                if (reply.code == 401 || reply.code == 403) phase = DeskPhase.NotLoaded
                else if (reply.code !in 200..299) note = copy.t("sign_in_failed")
                else { note = ""; load() }
            }
        }.start()
    }
    Column(Modifier.fillMaxSize()) {
        TextField(value = draft, onValueChange = { draft = it }, modifier = Modifier.padding(horizontal = 20.dp).fillMaxWidth(), singleLine = true)
        Row(Modifier.padding(horizontal = 20.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Button(onClick = {
                val ids = org.json.JSONArray()
                rows.filter { it.id.startsWith("s-") && it.subtitle == "RELEASABLE" }.forEach { ids.put(it.id.removePrefix("s-")) }
                if (ids.length() == 0) note = copy.t("empty")
                else moneyAct("/api/platform/settlements/bulk-release", JSONObject().put("ids", ids))
            }, colors = ButtonDefaults.buttonColors(containerColor = DeskRose)) { Text("Release ready") }
            Button(onClick = {
                val bits = draft.split("|").map { it.trim() }.filter { it.isNotEmpty() }
                val amount = bits.getOrNull(1)?.toIntOrNull()
                if (bits.size < 2 || amount == null || amount <= 0) note = copy.t("sign_in_failed")
                else {
                    val body = JSONObject().put("sellerId", bits[0]).put("amountIqd", amount).put("provider", "manual")
                    if (bits.size >= 3) body.put("note", bits[2])
                    moneyAct("/api/platform/payouts", body)
                }
            }, colors = ButtonDefaults.buttonColors(containerColor = DeskRose)) { Text("Create payout") }
        }
        if (note.isNotEmpty()) Text(note, color = DeskRose, modifier = Modifier.padding(horizontal = 20.dp))
        MetricBody(phase, metrics, emptyList(), copy, ::load)
        if (phase == DeskPhase.Ready) {
            rows.forEach { row ->
                Surface(onClick = { selected = row }, modifier = Modifier.padding(horizontal = 20.dp, vertical = 4.dp).fillMaxWidth(), color = Color.White, shape = RoundedCornerShape(16.dp)) {
                    Column(Modifier.padding(16.dp)) {
                        Text(row.title, fontWeight = FontWeight.Bold)
                        Text(row.subtitle, color = DeskMuted, fontSize = 12.sp)
                        if (row.trailing.isNotEmpty()) Text(row.trailing, style = DeskTabular, color = DeskRose)
                    }
                }
            }
        }
    }
    selected?.let { row ->
        InspectorSheet(row, { selected = null }, note) {
            if (row.id.startsWith("s-")) {
                Button(onClick = { moneyAct("/api/platform/settlements/${row.id.removePrefix("s-")}/release", JSONObject()) }, colors = ButtonDefaults.buttonColors(containerColor = DeskRose)) { Text("Release") }
            }
            if (row.id.startsWith("p-")) {
                Button(onClick = { moneyAct("/api/platform/payouts/${row.id.removePrefix("p-")}/mark-paid", JSONObject()) }, colors = ButtonDefaults.buttonColors(containerColor = DeskRose)) { Text("Mark paid") }
            }
        }
    }
}

private fun parseRows(reply: DeskReply, map: (JSONObject) -> DeskRow?): Pair<DeskPhase, List<DeskRow>> {
    if (reply.code == 401 || reply.code == 403) return DeskPhase.NotLoaded to emptyList()
    val root = reply.json ?: return DeskPhase.Failed to emptyList()
    if (reply.code !in 200..299) return DeskPhase.Failed to emptyList()
    val raw = jsonList(root.opt("items")).ifEmpty { jsonList(root.opt("organizations")) }
    return DeskPhase.Ready to raw.mapNotNull(map)
}

@Composable
private fun ListBody(copy: DeskCopy, query: String, onQuery: (String) -> Unit, onSearch: () -> Unit, phase: DeskPhase, rows: List<DeskRow>, selected: DeskRow?, onSelect: (DeskRow?) -> Unit, note: String, actions: @Composable (DeskRow) -> Unit) {
    Column(Modifier.fillMaxSize()) {
        Row(Modifier.padding(horizontal = 20.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            BasicTextField(value = query, onValueChange = onQuery, singleLine = true, textStyle = TextStyle(color = DeskInk, fontSize = 16.sp), cursorBrush = SolidColor(DeskRose), keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search), keyboardActions = KeyboardActions(onSearch = { onSearch() }), modifier = Modifier.weight(1f).background(Color.White, RoundedCornerShape(24.dp)).padding(12.dp), decorationBox = { inner ->
                Box { if (query.isEmpty()) Text(copy.t("search"), color = DeskMuted); inner() }
            })
            Button(onClick = onSearch, colors = ButtonDefaults.buttonColors(containerColor = DeskRose), shape = RoundedCornerShape(999.dp)) { Text(copy.t("search")) }
        }
        when (phase) {
            DeskPhase.Loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = DeskRose) }
            DeskPhase.NotLoaded -> Text(copy.t("not_loaded"), modifier = Modifier.padding(20.dp))
            DeskPhase.Failed -> Column(Modifier.padding(20.dp)) { Text(copy.t("not_loaded")); Button(onClick = onSearch, colors = ButtonDefaults.buttonColors(containerColor = DeskRose)) { Text(copy.t("retry")) } }
            DeskPhase.Ready -> {
                if (rows.isEmpty()) Text(copy.t("empty"), modifier = Modifier.padding(20.dp))
                else Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 20.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    rows.forEach { row ->
                        Surface(onClick = { onSelect(row) }, color = Color.White, shape = RoundedCornerShape(16.dp), modifier = Modifier.fillMaxWidth()) {
                            Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                                Column(Modifier.weight(1f)) {
                                    Text(row.title, fontWeight = FontWeight.Bold, color = DeskInk)
                                    if (row.subtitle.isNotEmpty()) Text(row.subtitle, color = DeskMuted, fontSize = 12.sp)
                                }
                                if (row.trailing.isNotEmpty()) Text(row.trailing, color = DeskRose, style = DeskTabular, textAlign = TextAlign.End)
                            }
                        }
                    }
                }
            }
        }
    }
    selected?.let { row -> InspectorSheet(row, { onSelect(null) }, note, actions) }
}

@Composable
private fun InspectorSheet(row: DeskRow, onClose: () -> Unit, note: String = "", actions: @Composable (DeskRow) -> Unit) {
    Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.12f))) {
        Column(Modifier.align(Alignment.CenterEnd).fillMaxWidth(0.92f).fillMaxSize().background(Color.White).verticalScroll(rememberScrollState()).padding(20.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(row.title, modifier = Modifier.weight(1f), fontWeight = FontWeight.ExtraBold, fontSize = 18.sp)
                Button(onClick = onClose, colors = ButtonDefaults.buttonColors(containerColor = Color.White, contentColor = DeskRose)) { Text("×") }
            }
            if (row.subtitle.isNotEmpty()) Text(row.subtitle, color = DeskMuted)
            row.facts.forEach { fact ->
                Text(fact.label, color = DeskMuted, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                Text(fact.value, fontWeight = FontWeight.SemiBold, style = DeskTabular)
            }
            actions(row)
            if (note.isNotEmpty()) Text(note, color = DeskRose)
        }
    }
}
