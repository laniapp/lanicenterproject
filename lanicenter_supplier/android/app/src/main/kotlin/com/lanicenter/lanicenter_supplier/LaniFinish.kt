package com.lanicenter.supplier

import android.graphics.Bitmap
import android.graphics.Matrix
import android.util.Base64
import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.time.Instant
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

private val Paper = Color(0xFFF2F2F7)
private val Emerald = Color(0xFF0F766E)

object LaniShots {
    var front: Bitmap? = null
    var back: Bitmap? = null
    var selfie: Bitmap? = null
    val photos = mutableStateListOf<Bitmap>()
    var cornerSource: Bitmap? = null
}

@Composable
internal fun LaniSplashScreen(model: LaniSupplierModel) {
    LaunchedEffect(Unit) {
        kotlinx.coroutines.delay(460)
        if (LaniSession.token(model.context()).isNullOrEmpty()) {
            model.flow = "login"
        } else {
            model.flow = "hub"
            model.loadHub()
        }
    }
    Box(Modifier.fillMaxSize().background(Color.White), contentAlignment = androidx.compose.ui.Alignment.Center) {
        Text("Lani Supplier", color = Emerald, fontSize = 34.sp, fontWeight = FontWeight.Bold)
    }
}

@Composable
internal fun CategoryCreate(model: LaniSupplierModel) {
    val scope = rememberCoroutineScope()
    var name by remember { mutableStateOf("") }
    var rows by remember { mutableStateOf(emptyList<JSONObject>()) }
    var errorKey by remember { mutableStateOf("") }
    suspend fun load() {
        val token = LaniSession.token(model.context()) ?: return
        rows = jsonObjects(withContext(Dispatchers.IO) { LaniApi.get("/api/categories", emptyMap(), token, model.lang) })
    }
    LaunchedEffect(Unit) { load() }
    Column(Modifier.fillMaxSize().background(Paper).padding(16.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Back(model, model.t("categories"))
        Field(model.t("categories"), name, KeyboardType.Text) { name = it }
        EmeraldButton(model.t("saved"), name.isNotBlank()) {
            scope.launch {
            val token = LaniSession.token(model.context()) ?: return@launch
            val trimmed = name.trim()
            try {
                withContext(Dispatchers.IO) {
                    LaniApi.post(
                        "/api/categories",
                        JSONObject().put("name", trimmed).put("nameEn", trimmed).put("nameCkb", trimmed).put("nameAr", trimmed).put("skipAiLocalize", true),
                        token,
                        model.lang,
                    )
                }
                name = ""
                load()
            } catch (error: LaniApiException) {
                errorKey = error.key
            }
            }
        }
        if (errorKey.isNotEmpty()) Text(model.t(errorKey))
        if (rows.isEmpty()) Text(model.t("empty"))
        rows.forEach { Text(it.optString("nameCkb").ifEmpty { it.optString("name") }) }
    }
}

@Composable
internal fun Security(model: LaniSupplierModel) {
    val scope = rememberCoroutineScope()
    var current by remember { mutableStateOf("") }
    var nextPassword by remember { mutableStateOf("") }
    var sessions by remember { mutableStateOf(emptyList<JSONObject>()) }
    var passkeys by remember { mutableStateOf(emptyList<JSONObject>()) }
    var secret by remember { mutableStateOf("") }
    var code by remember { mutableStateOf("") }
    var errorKey by remember { mutableStateOf("") }
    var notice by remember { mutableStateOf("") }
    suspend fun reload() {
        val token = LaniSession.token(model.context()) ?: return
        val sessionJson = withContext(Dispatchers.IO) { runCatching { LaniApi.get("/api/auth/sessions", emptyMap(), token, model.lang) as JSONObject }.getOrNull() }
        val list = jsonObjects(sessionJson?.optJSONArray("sessions") ?: org.json.JSONArray())
        val currentSession = sessionJson?.optJSONObject("current")
        sessions = if (currentSession == null) list else listOf(currentSession) + list
        val keys = withContext(Dispatchers.IO) { runCatching { LaniApi.get("/api/auth/passkeys", emptyMap(), token, model.lang) as JSONObject }.getOrNull() }
        passkeys = jsonObjects(keys?.optJSONArray("passkeys") ?: org.json.JSONArray())
    }
    LaunchedEffect(Unit) { reload() }
    Column(Modifier.fillMaxSize().background(Paper).padding(16.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Back(model, model.t("account"))
        Text(model.t("change_password"), fontWeight = FontWeight.Bold, fontSize = 18.sp)
        Field(model.t("current_password"), current, KeyboardType.Password) { current = it }
        Field(model.t("new_password"), nextPassword, KeyboardType.Password) { nextPassword = it }
        EmeraldButton(model.t("saved"), current.isNotEmpty() && nextPassword.isNotEmpty()) {
            scope.launch {
            val token = LaniSession.token(model.context()) ?: return@launch
            try {
                withContext(Dispatchers.IO) {
                    LaniApi.post("/api/auth/change-password", JSONObject().put("currentPassword", current).put("newPassword", nextPassword).put("confirmPassword", nextPassword), token, model.lang)
                }
                notice = "saved"
            } catch (error: LaniApiException) {
                errorKey = error.key
            }
            }
        }
        Text(model.t("sessions"), fontWeight = FontWeight.Bold)
        sessions.forEach { Text(it.optString("device").ifEmpty { it.optString("id") }) }
        EmeraldButton(model.t("delete"), true) {
            scope.launch {
            val token = LaniSession.token(model.context()) ?: return@launch
            try {
                withContext(Dispatchers.IO) { LaniApi.post("/api/auth/revoke-other-sessions", JSONObject(), token, model.lang) }
                reload()
            } catch (error: LaniApiException) {
                errorKey = error.key
            }
            }
        }
        Text(model.t("passkey"), fontWeight = FontWeight.Bold)
        passkeys.forEach { row ->
            Row {
                Text(row.optString("label").ifEmpty { row.optString("id") }, modifier = Modifier.weight(1f))
                Text(model.t("delete"), color = Color(0xFFDC2626), modifier = Modifier.clickable {
                    val token = LaniSession.token(model.context()) ?: return@clickable
                    kotlinx.coroutines.MainScope().launch {
                        try {
                            withContext(Dispatchers.IO) { LaniApi.delete("/api/auth/passkeys/${row.optString("id")}", token, model.lang) }
                            reload()
                        } catch (error: LaniApiException) {
                            errorKey = error.key
                        }
                    }
                })
            }
        }
        Text("TOTP", fontWeight = FontWeight.Bold)
        if (secret.isNotEmpty()) Text(secret)
        EmeraldButton(model.t("saved"), true) {
            scope.launch {
            val token = LaniSession.token(model.context()) ?: return@launch
            try {
                val json = withContext(Dispatchers.IO) { LaniApi.post("/api/auth/totp/setup", JSONObject(), token, model.lang) as JSONObject }
                secret = json.optString("secret").ifEmpty { json.optString("otpauthUrl") }
            } catch (error: LaniApiException) {
                errorKey = error.key
            }
            }
        }
        Field(model.t("otp_code"), code, KeyboardType.Number) { code = it }
        EmeraldButton(model.t("sign_in"), code.isNotEmpty()) {
            scope.launch {
            val token = LaniSession.token(model.context()) ?: return@launch
            try {
                withContext(Dispatchers.IO) { LaniApi.post("/api/auth/totp/confirm", JSONObject().put("code", code), token, model.lang) }
                notice = "saved"
            } catch (error: LaniApiException) {
                errorKey = error.key
            }
            }
        }
        EmeraldButton(model.t("delete"), code.isNotEmpty()) {
            scope.launch {
            val token = LaniSession.token(model.context()) ?: return@launch
            try {
                withContext(Dispatchers.IO) { LaniApi.post("/api/auth/totp/disable", JSONObject().put("code", code), token, model.lang) }
                notice = "saved"
            } catch (error: LaniApiException) {
                errorKey = error.key
            }
            }
        }
        if (errorKey.isNotEmpty()) Text(model.t(errorKey))
        if (notice.isNotEmpty()) Text(model.t(notice), color = Emerald)
    }
}

@Composable
internal fun StaffStatus(model: LaniSupplierModel) {
    var rows by remember { mutableStateOf(emptyList<JSONObject>()) }
    var reason by remember { mutableStateOf("") }
    var errorKey by remember { mutableStateOf("") }
    suspend fun load() {
        val token = LaniSession.token(model.context()) ?: return
        rows = jsonObjects(withContext(Dispatchers.IO) { LaniApi.get("/api/admins", emptyMap(), token, model.lang) })
    }
    LaunchedEffect(Unit) { load() }
    Column(Modifier.fillMaxSize().background(Paper).padding(16.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Back(model, model.t("staff"))
        Field(model.t("counter_note"), reason, KeyboardType.Text) { reason = it }
        if (errorKey.isNotEmpty()) Text(model.t(errorKey))
        rows.forEach { row ->
            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(Color.White).padding(12.dp)) {
                Text(row.optString("name"), fontWeight = FontWeight.Bold)
                Text(row.optString("status").ifEmpty { "ACTIVE" }, color = Emerald)
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    listOf("temp_ban" to model.t("temp_ban_staff"), "perm_ban" to model.t("ban_staff"), "reinstate" to model.t("reinstate_staff")).forEach { (action, label) ->
                        Text(label, color = Emerald, fontWeight = FontWeight.Bold, modifier = Modifier.clickable {
                            if (action != "reinstate" && reason.isBlank()) {
                                errorKey = "err_generic"
                                return@clickable
                            }
                            val token = LaniSession.token(model.context()) ?: return@clickable
                            kotlinx.coroutines.MainScope().launch {
                                val body = JSONObject().put("action", action)
                                if (action != "reinstate") body.put("reason", reason.trim())
                                if (action == "temp_ban") body.put("bannedUntil", Instant.now().plusSeconds(86400).toString())
                                try {
                                    withContext(Dispatchers.IO) { LaniApi.post("/api/admins/${row.optString("id")}/status", body, token, model.lang) }
                                    load()
                                } catch (error: LaniApiException) {
                                    errorKey = error.key
                                }
                            }
                        })
                    }
                }
            }
        }
    }
}

@Composable
internal fun ProductPhotos(model: LaniSupplierModel) {
    val scope = rememberCoroutineScope()
    var productId by remember { mutableStateOf("") }
    var errorKey by remember { mutableStateOf("") }
    var notice by remember { mutableStateOf("") }
    Column(Modifier.fillMaxSize().background(Paper).padding(16.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Back(model, model.t("nav_products"))
        Field(model.t("sku"), productId, KeyboardType.Text) { productId = it }
        EmeraldButton(model.t("counter_scan"), true) {
            LaniCamera.take { bitmap -> if (bitmap != null) LaniShots.photos.add(bitmap) }
        }
        if (LaniShots.photos.isEmpty()) Text(model.t("empty"))
        LaniShots.photos.forEachIndexed { index, bitmap ->
            Image(bitmap.asImageBitmap(), contentDescription = null, modifier = Modifier.fillMaxWidth().height(160.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Text("90°", color = Emerald, modifier = Modifier.clickable { LaniShots.photos[index] = rotate(bitmap) })
                Text(model.t("delete"), color = Color(0xFFDC2626), modifier = Modifier.clickable { LaniShots.photos.removeAt(index) })
                Text("BG", color = Emerald, modifier = Modifier.clickable {
                    kotlinx.coroutines.MainScope().launch { removeBg(model, index) { errorKey = it } }
                })
            }
        }
        EmeraldButton(model.t("saved"), productId.isNotBlank() && LaniShots.photos.isNotEmpty()) {
            scope.launch {
            val token = LaniSession.token(model.context()) ?: return@launch
            val urls = LaniShots.photos.map { "data:image/jpeg;base64,${jpegBase64(it)}" }
            try {
                withContext(Dispatchers.IO) {
                    val images = org.json.JSONArray()
                    urls.forEach { images.put(it) }
                    LaniApi.put("/api/products/$productId", JSONObject().put("images", images).put("image", urls.first()), token, model.lang)
                }
                notice = "saved"
            } catch (error: LaniApiException) {
                errorKey = error.key
            }
            }
        }
        if (errorKey.isNotEmpty()) Text(model.t(errorKey))
        if (notice.isNotEmpty()) Text(model.t(notice), color = Emerald)
    }
}

@Composable
internal fun KycCapture(model: LaniSupplierModel, kind: String, selfie: Boolean) {
    val scope = rememberCoroutineScope()
    var shot by remember { mutableStateOf(if (selfie) LaniShots.selfie else LaniShots.front) }
    var errorKey by remember { mutableStateOf("") }
    var notice by remember { mutableStateOf("") }
    Column(Modifier.fillMaxSize().background(Paper).padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Back(model, model.t("kyc_title"))
        if (shot == null) Text(model.t("empty")) else Image(shot!!.asImageBitmap(), contentDescription = null, modifier = Modifier.fillMaxWidth().height(240.dp))
        EmeraldButton(model.t("counter_scan"), true) {
            LaniCamera.take { bitmap ->
                if (bitmap == null) return@take
                if (selfie) LaniShots.selfie = bitmap else LaniShots.front = bitmap
                shot = bitmap
            }
        }
        EmeraldButton(model.t("saved"), shot != null) {
            scope.launch {
            val token = LaniSession.token(model.context()) ?: return@launch
            val bitmap = shot ?: return@launch
            try {
                withContext(Dispatchers.IO) {
                    LaniApi.post(
                        "/api/seller/kyc/documents",
                        JSONObject().put("kind", kind).put("image", "data:image/jpeg;base64,${jpegBase64(bitmap)}").put("cameraCapture", true).put("captureSource", "camera").put("clientQuality", "ok"),
                        token,
                        model.lang,
                    )
                }
                notice = "saved"
            } catch (error: LaniApiException) {
                errorKey = error.key
            }
            }
        }
        if (errorKey.isNotEmpty()) Text(model.t(errorKey))
        if (notice.isNotEmpty()) Text(model.t(notice), color = Emerald)
    }
}

@Composable
internal fun IdScan(model: LaniSupplierModel) {
    var side by remember { mutableStateOf("front") }
    Column(Modifier.fillMaxSize().background(Paper).padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Back(model, model.t("kyc_title"))
        Text(if (side == "front") "front" else "back", color = Color(0xFF3C3C43))
        Box(Modifier.fillMaxWidth().aspectRatio(85.6f / 53.98f).clip(RoundedCornerShape(12.dp)).background(Color.White)) {
            val bitmap = if (side == "front") LaniShots.front else LaniShots.back
            if (bitmap != null) Image(bitmap.asImageBitmap(), contentDescription = null, modifier = Modifier.fillMaxSize())
        }
        EmeraldButton(model.t("counter_scan"), true) {
            LaniCamera.take { bitmap ->
                if (bitmap == null) return@take
                if (side == "front") LaniShots.front = bitmap else LaniShots.back = bitmap
            }
        }
        if (LaniShots.front != null) {
            EmeraldButton("back", true) { side = "back" }
        }
        if (LaniShots.front != null && LaniShots.back != null) {
            EmeraldButton(model.t("saved"), true) {
                LaniShots.cornerSource = LaniShots.front
                model.flow = "id-corners"
            }
        }
    }
}

@Composable
internal fun CornerEdit(model: LaniSupplierModel) {
    val source = LaniShots.cornerSource ?: LaniShots.front
    var tl by remember { mutableStateOf(0.12f to 0.18f) }
    var tr by remember { mutableStateOf(0.88f to 0.18f) }
    var bl by remember { mutableStateOf(0.12f to 0.82f) }
    var br by remember { mutableStateOf(0.88f to 0.82f) }
    var width by remember { mutableStateOf(1f) }
    var height by remember { mutableStateOf(1f) }
    Column(Modifier.fillMaxSize().background(Paper).padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Back(model, model.t("kyc_title"))
        if (source == null) {
            Text(model.t("empty"))
        } else {
            Box(
                Modifier.fillMaxWidth().height(320.dp).onSizeChanged {
                    width = it.width.toFloat()
                    height = it.height.toFloat()
                },
            ) {
                Image(source.asImageBitmap(), contentDescription = null, modifier = Modifier.fillMaxSize())
                handle(tl, width, height) { tl = it }
                handle(tr, width, height) { tr = it }
                handle(bl, width, height) { bl = it }
                handle(br, width, height) { br = it }
            }
            EmeraldButton(model.t("saved"), true) {
                LaniShots.front = crop(source, tl, tr, bl, br)
                model.flow = "id-review"
            }
        }
    }
}

@Composable
internal fun IdReview(model: LaniSupplierModel) {
    val scope = rememberCoroutineScope()
    var notice by remember { mutableStateOf("") }
    var errorKey by remember { mutableStateOf("") }
    Column(Modifier.fillMaxSize().background(Paper).padding(16.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Back(model, model.t("kyc_title"))
        listOf("front" to LaniShots.front, "back" to LaniShots.back, "selfie" to LaniShots.selfie).forEach { (label, bitmap) ->
            if (bitmap != null) {
                Text(label)
                Image(bitmap.asImageBitmap(), contentDescription = label, modifier = Modifier.fillMaxWidth().height(140.dp))
            }
        }
        if (LaniShots.front == null && LaniShots.back == null && LaniShots.selfie == null) Text(model.t("empty"))
        EmeraldButton(model.t("saved"), LaniShots.front != null || LaniShots.back != null || LaniShots.selfie != null) {
            scope.launch {
            val token = LaniSession.token(model.context()) ?: return@launch
            try {
                withContext(Dispatchers.IO) {
                    listOf("id_front" to LaniShots.front, "id_back" to LaniShots.back, "selfie" to LaniShots.selfie).forEach { (kind, bitmap) ->
                        if (bitmap == null) return@forEach
                        LaniApi.post(
                            "/api/seller/kyc/documents",
                            JSONObject().put("kind", kind).put("image", "data:image/jpeg;base64,${jpegBase64(bitmap)}").put("cameraCapture", true).put("captureSource", "camera").put("clientQuality", "ok"),
                            token,
                            model.lang,
                        )
                    }
                }
                notice = "saved"
            } catch (error: LaniApiException) {
                errorKey = error.key
            }
            }
        }
        if (notice.isNotEmpty()) Text(model.t(notice), color = Emerald)
        if (errorKey.isNotEmpty()) Text(model.t(errorKey))
    }
}

@Composable
private fun handle(point: Pair<Float, Float>, width: Float, height: Float, onChange: (Pair<Float, Float>) -> Unit) {
    Box(
        Modifier
            .offset { IntOffset((point.first * width).roundToInt() - 11, (point.second * height).roundToInt() - 11) }
            .size(22.dp)
            .clip(CircleShape)
            .background(Emerald)
            .pointerInput(width, height) {
                detectDragGestures { change, drag ->
                    change.consume()
                    val x = min(1f, max(0f, point.first + drag.x / width))
                    val y = min(1f, max(0f, point.second + drag.y / height))
                    onChange(x to y)
                }
            },
    )
}

private fun rotate(bitmap: Bitmap): Bitmap {
    val matrix = Matrix().apply { postRotate(90f) }
    return Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
}

private fun crop(bitmap: Bitmap, tl: Pair<Float, Float>, tr: Pair<Float, Float>, bl: Pair<Float, Float>, br: Pair<Float, Float>): Bitmap {
    val minX = min(min(tl.first, tr.first), min(bl.first, br.first))
    val maxX = max(max(tl.first, tr.first), max(bl.first, br.first))
    val minY = min(min(tl.second, tr.second), min(bl.second, br.second))
    val maxY = max(max(tl.second, tr.second), max(bl.second, br.second))
    val x = (minX * bitmap.width).roundToInt().coerceIn(0, bitmap.width - 1)
    val y = (minY * bitmap.height).roundToInt().coerceIn(0, bitmap.height - 1)
    val w = ((maxX - minX) * bitmap.width).roundToInt().coerceAtLeast(1).coerceAtMost(bitmap.width - x)
    val h = ((maxY - minY) * bitmap.height).roundToInt().coerceAtLeast(1).coerceAtMost(bitmap.height - y)
    return Bitmap.createBitmap(bitmap, x, y, w, h)
}

private fun jpegBase64(bitmap: Bitmap): String {
    val stream = ByteArrayOutputStream()
    bitmap.compress(Bitmap.CompressFormat.JPEG, 85, stream)
    return Base64.encodeToString(stream.toByteArray(), Base64.NO_WRAP)
}

private suspend fun removeBg(model: LaniSupplierModel, index: Int, onError: (String) -> Unit) {
    val token = LaniSession.token(model.context()) ?: return
    val bitmap = LaniShots.photos.getOrNull(index) ?: return
    try {
        val json = withContext(Dispatchers.IO) {
            LaniApi.post(
                "/api/admin/ai/enhance-product-image",
                JSONObject().put("mode", "bg-remove").put("image", "data:image/jpeg;base64,${jpegBase64(bitmap)}"),
                token,
                model.lang,
            ) as JSONObject
        }
        val raw = json.optString("image")
        val payload = raw.substringAfter(",", raw)
        val bytes = Base64.decode(payload, Base64.DEFAULT)
        val decoded = android.graphics.BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
        if (decoded != null) LaniShots.photos[index] = decoded else onError("err_generic")
    } catch (error: LaniApiException) {
        onError(error.key)
    }
}
