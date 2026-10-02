package com.lanicenter.buyer.ui.screens

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.AssistChip
import androidx.compose.material3.AssistChipDefaults
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import com.lanicenter.buyer.support.SupportCableClient
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import androidx.fragment.app.FragmentActivity
import com.lanicenter.buyer.R
import com.lanicenter.buyer.auth.GoogleSignInHelper
import com.lanicenter.buyer.l10n.LaniL10n
import com.lanicenter.buyer.network.AiBubble
import com.lanicenter.buyer.network.AiChatAction
import com.lanicenter.buyer.network.AiChatTurn
import com.lanicenter.buyer.network.ApiClient
import com.lanicenter.buyer.network.ApiException
import com.lanicenter.buyer.network.AuthTokens
import com.lanicenter.buyer.network.Buyer
import com.lanicenter.buyer.network.BuyerAddress
import com.lanicenter.buyer.network.MfaRequiredException
import com.lanicenter.buyer.network.OrderDetail
import com.lanicenter.buyer.network.OrderSummary
import com.lanicenter.buyer.network.OrderTracking
import com.lanicenter.buyer.network.SupportMessage
import com.lanicenter.buyer.network.SupportSession
import com.lanicenter.buyer.network.UpdateCheckResult
import com.lanicenter.buyer.network.UpdateSeverity
import com.lanicenter.buyer.security.BiometricLock
import com.lanicenter.buyer.ui.chrome.LaniPrimaryButton
import com.lanicenter.buyer.ui.theme.LaniColors
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import java.text.NumberFormat
import java.util.Locale
import android.app.Activity

private fun t(key: String, fallback: String) = LaniL10n.t(key, fallback)

@Composable
private fun rememberApi(): ApiClient {
    val context = LocalContext.current
    return remember { ApiClient(context.applicationContext) }
}

private fun money(value: Double): String {
    val fmt = NumberFormat.getNumberInstance(Locale.US)
    fmt.maximumFractionDigits = 0
    return fmt.format(value)
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AuthBottomSheet(
    onDismiss: () -> Unit,
    onAuthed: (Buyer?) -> Unit,
    reason: String? = null,
) {
    val api = rememberApi()
    val scope = rememberCoroutineScope()
    var tab by remember { mutableIntStateOf(0) } // 0 login, 1 register
    var phoneMode by remember { mutableStateOf(false) }
    var loginId by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var phone by remember { mutableStateOf("") }
    var otp by remember { mutableStateOf("") }
    var otpSent by remember { mutableStateOf(false) }
    var channel by remember { mutableStateOf("telegram") }
    var name by remember { mutableStateOf("") }
    var email by remember { mutableStateOf("") }
    var regPass by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var mfaToken by remember { mutableStateOf<String?>(null) }
    var mfaCode by remember { mutableStateOf("") }
    var forgotMode by remember { mutableStateOf(false) }
    var forgotSent by remember { mutableStateOf(false) }
    var resetCode by remember { mutableStateOf("") }
    var resetPass by remember { mutableStateOf("") }
    val context = LocalContext.current
    val activity = context as? Activity
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)

    fun toast(msg: String) = Toast.makeText(context, msg, Toast.LENGTH_SHORT).show()

    val googleLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.StartActivityForResult(),
    ) { result ->
        scope.launch {
            if (result.resultCode != Activity.RESULT_OK) return@launch
            busy = true
            error = null
            runCatching {
                val token = GoogleSignInHelper.idTokenFromResult(result.data)
                    ?: return@runCatching null
                api.loginWithGoogle(token)
            }.onSuccess { tokens ->
                if (tokens != null) {
                    onAuthed(tokens.buyer)
                    onDismiss()
                }
            }.onFailure {
                if (it is MfaRequiredException) {
                    mfaToken = it.mfaToken
                } else {
                    error = it.message ?: t(
                        "google_signin_failed",
                        "Google Sign-In failed. Check SHA-1 / OAuth client for this package.",
                    )
                }
            }
            busy = false
        }
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = LaniColors.surface,
        shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 20.dp)
                .padding(bottom = 28.dp)
                .verticalScroll(rememberScrollState()),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Text(
                when {
                    forgotMode -> t("forgot_password", "Forgot password")
                    mfaToken != null -> t("mfa_title", "Two-factor verification")
                    tab == 0 -> t("sign_in", "Sign in")
                    else -> t("sign_up", "Sign up")
                },
                style = MaterialTheme.typography.titleLarge,
                fontWeight = FontWeight.Bold,
                color = LaniColors.primary,
            )
            if (!reason.isNullOrBlank() && mfaToken == null && !forgotMode) {
                Text(reason, style = MaterialTheme.typography.bodyMedium, color = LaniColors.ink2.copy(alpha = 0.75f))
            }

            when {
                mfaToken != null -> {
                    Text(t("mfa_hint", "Enter the 6-digit code from your authenticator app."))
                    OutlinedTextField(
                        value = mfaCode,
                        onValueChange = { mfaCode = it.filter { c -> c.isDigit() }.take(8) },
                        label = { Text(t("mfa_code", "Verification code")) },
                        singleLine = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
                forgotMode -> {
                    OutlinedTextField(
                        value = phone,
                        onValueChange = { phone = it },
                        label = { Text(t("phone_iq", "Iraqi phone (+964)")) },
                        singleLine = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Phone),
                        modifier = Modifier.fillMaxWidth(),
                        prefix = { Text("+964 ", color = LaniColors.ink2) },
                    )
                    if (forgotSent) {
                        OutlinedTextField(
                            value = resetCode,
                            onValueChange = { resetCode = it },
                            label = { Text(t("otp_code", "OTP code")) },
                            singleLine = true,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                            modifier = Modifier.fillMaxWidth(),
                        )
                        OutlinedTextField(
                            value = resetPass,
                            onValueChange = { resetPass = it },
                            label = { Text(t("new_password", "New password")) },
                            singleLine = true,
                            visualTransformation = PasswordVisualTransformation(),
                            modifier = Modifier.fillMaxWidth(),
                        )
                    }
                }
                else -> {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        AuthSegment(
                            selected = tab == 0,
                            label = t("sign_in", "Sign in"),
                            onClick = { tab = 0; error = null; otpSent = false },
                        )
                        AuthSegment(
                            selected = tab == 1,
                            label = t("sign_up", "Sign up"),
                            onClick = { tab = 1; error = null; otpSent = false },
                        )
                    }
                    if (tab == 0) {
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            AuthSegment(
                                selected = !phoneMode,
                                label = t("password", "Password"),
                                onClick = { phoneMode = false; otpSent = false },
                            )
                            AuthSegment(
                                selected = phoneMode,
                                label = t("phone", "Phone OTP"),
                                onClick = { phoneMode = true },
                            )
                        }
                        if (!phoneMode) {
                            OutlinedTextField(
                                value = loginId,
                                onValueChange = { loginId = it },
                                label = { Text(t("email_or_phone", "Email or phone")) },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth(),
                            )
                            OutlinedTextField(
                                value = password,
                                onValueChange = { password = it },
                                label = { Text(t("password", "Password")) },
                                singleLine = true,
                                visualTransformation = PasswordVisualTransformation(),
                                modifier = Modifier.fillMaxWidth(),
                            )
                            TextButton(onClick = { forgotMode = true; error = null }) {
                                Text(t("forgot_password", "Forgot password?"), color = LaniColors.primary)
                            }
                        } else {
                            OutlinedTextField(
                                value = phone,
                                onValueChange = { phone = it },
                                label = { Text(t("phone_iq", "Iraqi phone (+964)")) },
                                singleLine = true,
                                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Phone),
                                modifier = Modifier.fillMaxWidth(),
                                prefix = { Text("+964 ", color = LaniColors.ink2) },
                            )
                            ChannelPicker(channel) { channel = it }
                            if (otpSent) {
                                OutlinedTextField(
                                    value = otp,
                                    onValueChange = { otp = it },
                                    label = { Text(t("otp_code", "OTP code")) },
                                    singleLine = true,
                                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                                    modifier = Modifier.fillMaxWidth(),
                                )
                            }
                        }
                    } else {
                        OutlinedTextField(
                            value = name,
                            onValueChange = { name = it },
                            label = { Text(t("full_name", "Full name")) },
                            singleLine = true,
                            modifier = Modifier.fillMaxWidth(),
                        )
                        OutlinedTextField(
                            value = phone,
                            onValueChange = { phone = it },
                            label = { Text(t("phone_iq", "Iraqi phone (+964)")) },
                            singleLine = true,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Phone),
                            modifier = Modifier.fillMaxWidth(),
                            prefix = { Text("+964 ", color = LaniColors.ink2) },
                        )
                        OutlinedTextField(
                            value = email,
                            onValueChange = { email = it },
                            label = { Text(t("email", "Email (optional)")) },
                            singleLine = true,
                            modifier = Modifier.fillMaxWidth(),
                        )
                        OutlinedTextField(
                            value = regPass,
                            onValueChange = { regPass = it },
                            label = { Text(t("password", "Password")) },
                            singleLine = true,
                            visualTransformation = PasswordVisualTransformation(),
                            modifier = Modifier.fillMaxWidth(),
                        )
                        ChannelPicker(channel) { channel = it }
                        if (otpSent) {
                            OutlinedTextField(
                                value = otp,
                                onValueChange = { otp = it },
                                label = { Text(t("otp_code", "OTP code")) },
                                singleLine = true,
                                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                                modifier = Modifier.fillMaxWidth(),
                            )
                        }
                    }
                    TextButton(
                        enabled = !busy,
                        onClick = {
                            val act = activity
                            if (act == null) {
                                error = t("google_signin_failed", "Google Sign-In requires an Activity context.")
                                return@TextButton
                            }
                            if (!GoogleSignInHelper.isConfigured(act)) {
                                error = t(
                                    "google_signin_not_configured",
                                    "Google Sign-In is not configured (missing server client ID).",
                                )
                                return@TextButton
                            }
                            if (!GoogleSignInHelper.hasPlayServices(act)) {
                                error = t(
                                    "google_play_services_missing",
                                    "Google Play Services unavailable on this device.",
                                )
                                return@TextButton
                            }
                            scope.launch {
                                busy = true
                                error = null
                                runCatching { GoogleSignInHelper.signInIntent(act) }
                                    .onSuccess { intent ->
                                        busy = false
                                        googleLauncher.launch(intent)
                                    }
                                    .onFailure {
                                        error = it.message ?: t(
                                            "google_signin_failed",
                                            "Google Sign-In failed. Check SHA-1 / OAuth client for this package.",
                                        )
                                        busy = false
                                    }
                            }
                        },
                    ) {
                        Text(t("continue_google", "Continue with Google"))
                    }
                }
            }

            if (error != null) Text(error!!, color = MaterialTheme.colorScheme.error)

            LaniPrimaryButton(
                label = when {
                    busy -> t("please_wait", "Please wait…")
                    mfaToken != null -> t("verify", "Verify")
                    forgotMode && !forgotSent -> t("send_otp", "Send OTP")
                    forgotMode -> t("reset_password", "Reset password")
                    tab == 0 && phoneMode && !otpSent -> t("send_otp", "Send OTP")
                    tab == 1 && !otpSent -> t("send_otp", "Send OTP")
                    tab == 1 -> t("sign_up", "Sign up")
                    else -> t("sign_in", "Sign in")
                },
                enabled = !busy,
                onClick = {
                    scope.launch {
                        busy = true
                        error = null
                        runCatching {
                            when {
                                mfaToken != null ->
                                    api.verifyLogin2fa(mfaToken!!, mfaCode)
                                forgotMode && !forgotSent -> {
                                    api.forgotPassword(normalizeIqPhone(phone))
                                    forgotSent = true
                                    toast(t("otp_sent", "OTP sent"))
                                    null
                                }
                                forgotMode -> {
                                    api.resetPassword(normalizeIqPhone(phone), resetCode, resetPass)
                                    toast(t("password_reset_ok", "Password updated. Sign in."))
                                    forgotMode = false
                                    forgotSent = false
                                    null
                                }
                                tab == 0 && !phoneMode -> api.login(loginId.trim(), password)
                                tab == 0 && phoneMode && !otpSent -> {
                                    api.sendLoginOtp(normalizeIqPhone(phone), channel)
                                    otpSent = true
                                    toast(t("otp_sent", "OTP sent"))
                                    null
                                }
                                tab == 0 && phoneMode && otpSent ->
                                    api.verifyLoginOtp(normalizeIqPhone(phone), otp.trim(), channel)
                                tab == 1 && !otpSent -> {
                                    api.sendRegisterOtp(normalizeIqPhone(phone), channel)
                                    otpSent = true
                                    toast(t("otp_sent", "OTP sent"))
                                    null
                                }
                                else -> api.register(
                                    name = name.trim(),
                                    password = regPass,
                                    code = otp.trim(),
                                    phone = normalizeIqPhone(phone).ifBlank { null },
                                    email = email.trim().ifBlank { null },
                                )
                            }
                        }.onSuccess { tokens ->
                            if (tokens is AuthTokens) {
                                onAuthed(tokens.buyer)
                                onDismiss()
                            }
                        }.onFailure {
                            if (it is MfaRequiredException) {
                                mfaToken = it.mfaToken
                            } else {
                                error = it.message ?: t("login_failed", "Login failed")
                            }
                        }
                        busy = false
                    }
                },
            )
            if (forgotMode || mfaToken != null) {
                TextButton(
                    onClick = {
                        forgotMode = false
                        forgotSent = false
                        mfaToken = null
                        mfaCode = ""
                        error = null
                    },
                ) {
                    Text(t("back", "Back"))
                }
            } else {
                TextButton(onClick = onDismiss) { Text(t("cancel", "Cancel")) }
            }
        }
    }
}

@Composable
private fun AuthSegment(selected: Boolean, label: String, onClick: () -> Unit) {
    Text(
        label,
        modifier = Modifier
            .clip(RoundedCornerShape(20.dp))
            .background(if (selected) LaniColors.primarySoft else Color.Transparent)
            .border(
                if (selected) 2.dp else 1.dp,
                if (selected) LaniColors.primary else LaniColors.line,
                RoundedCornerShape(20.dp),
            )
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 8.dp),
        color = if (selected) LaniColors.primary else LaniColors.ink2,
        fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
    )
}

private fun normalizeIqPhone(raw: String): String {
    val digits = raw.filter { it.isDigit() }
    return when {
        digits.startsWith("964") -> digits
        digits.startsWith("0") -> "964" + digits.drop(1)
        digits.length in 9..10 -> "964$digits"
        else -> digits
    }
}

@Composable
private fun ChannelPicker(channel: String, onChange: (String) -> Unit) {
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        listOf("telegram" to "Telegram", "whatsapp" to "WhatsApp").forEach { (id, label) ->
            val selected = channel == id
            Text(
                label,
                modifier = Modifier
                    .clip(RoundedCornerShape(10.dp))
                    .background(if (selected) LaniColors.OceanSoft else Color.Transparent)
                    .border(
                        if (selected) 2.dp else 1.dp,
                        if (selected) LaniColors.Ocean else LaniColors.Ocean.copy(alpha = 0.3f),
                        RoundedCornerShape(10.dp),
                    )
                    .clickable { onChange(id) }
                    .padding(horizontal = 12.dp, vertical = 8.dp),
                color = LaniColors.Ocean,
                fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
            )
        }
    }
}

@Composable
fun OrderDetailScreen(orderId: String, onBack: () -> Unit) {
    val api = rememberApi()
    var order by remember { mutableStateOf<OrderDetail?>(null) }
    var tracking by remember { mutableStateOf<OrderTracking?>(null) }
    var loading by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf<String?>(null) }
    val context = LocalContext.current

    LaunchedEffect(orderId) {
        loading = true
        error = null
        val detail = runCatching { api.order(orderId) }
        detail.onSuccess { order = it; tracking = it.tracking }
            .onFailure { error = it.message }
        runCatching { api.orderTracking(orderId) }
            .onSuccess { tracking = it }
        loading = false
    }

    Column(modifier = Modifier.fillMaxSize().padding(16.dp)) {
        TextButton(onClick = onBack) { Text(t("back", "Back")) }
        Text(t("order_detail", "Order detail"), style = MaterialTheme.typography.headlineMedium, color = LaniColors.Ocean)
        Spacer(Modifier.height(8.dp))
        when {
            loading -> Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = LaniColors.Ocean)
            }
            error != null -> Text(error!!, color = MaterialTheme.colorScheme.error)
            order != null -> {
                val o = order!!
                Column(
                    modifier = Modifier.verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    Text(o.id, fontWeight = FontWeight.Medium)
                    Text("${o.status} · ${o.paymentMethod}")
                    Text("${money(o.total)} ${o.currency}", color = LaniColors.Ocean, style = MaterialTheme.typography.titleLarge)
                    o.createdAt?.let { Text(it, style = MaterialTheme.typography.bodySmall) }
                    listOfNotNull(o.customerName, o.phone).forEach { Text(it) }
                    val place = listOfNotNull(o.governorate, o.district, o.landmark).joinToString(" · ")
                    if (place.isNotBlank()) Text(place)
                    HorizontalDivider()
                    Text(t("order_items", "Order items"), fontWeight = FontWeight.SemiBold)
                    o.items.forEach { line ->
                        Text("${line.name} ×${line.quantity} · ${money(line.lineTotal)} IQD")
                    }
                    HorizontalDivider()
                    OrderTrackingTimeline(
                        tracking = tracking ?: OrderTracking(currentStatus = o.status),
                        onCopyCode = { code ->
                            val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                            cm.setPrimaryClip(ClipData.newPlainText("tracking", code))
                            Toast.makeText(context, t("tracking_code_copied", "Tracking code copied"), Toast.LENGTH_SHORT).show()
                        },
                    )
                }
            }
        }
    }
}

@Composable
fun OrderTrackingTimeline(
    tracking: OrderTracking,
    onCopyCode: (String) -> Unit = {},
) {
    val current = tracking.currentStatus.uppercase()
    val step = when (current) {
        "PENDING", "AWAITING_PAYMENT", "PAID", "PLACED" -> 0
        "PROCESSING", "CONFIRMED" -> 1
        "DISPATCHED", "SHIPPED", "OUT_FOR_DELIVERY" -> 2
        "DELIVERED", "COMPLETED" -> 3
        else -> 0
    }
    val delivered = current == "DELIVERED" || current == "COMPLETED"
    val steps = listOf(
        t("tracking_step_paid", "Paid") to (delivered || step > 0 || current == "PAID"),
        t("tracking_step_preparing", "Preparing") to (delivered || step > 1),
        t("tracking_step_shipping", "Shipping") to delivered,
    )

    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(t("tracking_title", "Tracking"), fontWeight = FontWeight.Bold)
        tracking.trackingCode?.takeIf { it.isNotBlank() }?.let { code ->
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(10.dp))
                    .background(LaniColors.OceanSoft)
                    .clickable { onCopyCode(code) }
                    .padding(12.dp),
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text(t("tracking_code", "Code: {code}").replace("{code}", code))
                Text(t("copy", "Copy"), color = LaniColors.Ocean)
            }
        }
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            steps.forEach { (label, done) ->
                Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.weight(1f)) {
                    Box(
                        modifier = Modifier
                            .size(14.dp)
                            .clip(CircleShape)
                            .background(if (done) LaniColors.Ocean else LaniColors.Ocean.copy(alpha = 0.25f)),
                    )
                    Spacer(Modifier.height(4.dp))
                    Text(label, style = MaterialTheme.typography.bodySmall, color = LaniColors.Ocean)
                }
            }
        }
        if (tracking.timeline.isNotEmpty()) {
            Text(t("tracking_history", "History"), fontWeight = FontWeight.Medium)
            tracking.timeline.forEach { ev ->
                val mark = if (ev.done) "✓" else "○"
                Text("$mark ${ev.label.ifBlank { ev.key }}${ev.at?.let { " · $it" }.orEmpty()}")
            }
        }
    }
}

@Composable
fun AddressesScreen(onBack: () -> Unit) {
    val api = rememberApi()
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    var items by remember { mutableStateOf<List<BuyerAddress>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var needsLogin by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var editing by remember { mutableStateOf<BuyerAddress?>(null) }
    var showEditor by remember { mutableStateOf(false) }

    fun reload() {
        scope.launch {
            loading = true
            needsLogin = false
            error = null
            runCatching { api.listAddresses() }
                .onSuccess { items = it }
                .onFailure { e ->
                    if (e is ApiException && e.code == 401) needsLogin = true else error = e.message
                }
            loading = false
        }
    }

    LaunchedEffect(Unit) { reload() }

    if (showEditor) {
        AddressEditorDialog(
            initial = editing,
            onDismiss = { showEditor = false; editing = null },
            onSave = { addr ->
                scope.launch {
                    runCatching { api.upsertAddress(addr) }
                        .onSuccess {
                            Toast.makeText(context, t("address_saved", "Address saved"), Toast.LENGTH_SHORT).show()
                            showEditor = false
                            editing = null
                            reload()
                        }
                        .onFailure {
                            Toast.makeText(context, it.message ?: t("err_generic", "Something went wrong"), Toast.LENGTH_LONG).show()
                        }
                }
            },
        )
    }

    Column(modifier = Modifier.fillMaxSize().padding(16.dp)) {
        TextButton(onClick = onBack) { Text(t("back", "Back")) }
        Text(t("saved_addresses", "Saved addresses"), style = MaterialTheme.typography.headlineMedium, color = LaniColors.Ocean)
        Spacer(Modifier.height(8.dp))
        when {
            loading -> Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = LaniColors.Ocean)
            }
            needsLogin -> Text(t("auth_checkout", "Sign in to manage addresses"))
            error != null -> Text(error!!, color = MaterialTheme.colorScheme.error)
            items.isEmpty() -> {
                Text(t("no_saved_addresses", "No saved addresses yet."))
                Spacer(Modifier.height(8.dp))
                Button(
                    onClick = { editing = null; showEditor = true },
                    colors = ButtonDefaults.buttonColors(containerColor = LaniColors.Ocean),
                ) { Text(t("add_address", "Add address")) }
            }
            else -> {
                LazyColumn(
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    items(items, key = { it.id }) { a ->
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .background(LaniColors.OceanSoft)
                                .padding(12.dp),
                            verticalArrangement = Arrangement.spacedBy(4.dp),
                        ) {
                            Text(a.fullName, fontWeight = FontWeight.Medium)
                            Text(a.phone)
                            Text("${a.governorate} · ${a.district}")
                            Text(a.landmark, maxLines = 2, overflow = TextOverflow.Ellipsis)
                            if (a.isDefault) Text(t("set_default_address", "Default address"), color = LaniColors.Ocean)
                            Row {
                                TextButton(onClick = { editing = a; showEditor = true }) {
                                    Text(t("edit_address", "Edit"))
                                }
                                TextButton(
                                    onClick = {
                                        scope.launch {
                                            runCatching { api.deleteAddress(a.id) }
                                                .onSuccess { reload() }
                                                .onFailure {
                                                    Toast.makeText(context, it.message ?: "Error", Toast.LENGTH_SHORT).show()
                                                }
                                        }
                                    },
                                ) { Text(t("delete", "Delete")) }
                            }
                        }
                    }
                }
                Button(
                    onClick = { editing = null; showEditor = true },
                    modifier = Modifier.fillMaxWidth(),
                    colors = ButtonDefaults.buttonColors(containerColor = LaniColors.Ocean),
                ) { Text(t("add_address", "Add address")) }
            }
        }
    }
}

@Composable
private fun AddressEditorDialog(
    initial: BuyerAddress?,
    onDismiss: () -> Unit,
    onSave: (BuyerAddress) -> Unit,
) {
    var fullName by remember { mutableStateOf(initial?.fullName.orEmpty()) }
    var phone by remember { mutableStateOf(initial?.phone.orEmpty()) }
    var governorate by remember { mutableStateOf(initial?.governorate.orEmpty()) }
    var district by remember { mutableStateOf(initial?.district.orEmpty()) }
    var landmark by remember { mutableStateOf(initial?.landmark.orEmpty()) }
    var isDefault by remember { mutableStateOf(initial?.isDefault == true) }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = {
            Text(
                if (initial == null) t("add_address", "Add address") else t("edit_address", "Edit address"),
                color = LaniColors.Ocean,
            )
        },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(fullName, { fullName = it }, label = { Text(t("full_name", "Full name")) }, singleLine = true, modifier = Modifier.fillMaxWidth())
                OutlinedTextField(phone, { phone = it }, label = { Text(t("phone", "Phone")) }, singleLine = true, modifier = Modifier.fillMaxWidth())
                OutlinedTextField(governorate, { governorate = it }, label = { Text(t("governorate", "Governorate")) }, singleLine = true, modifier = Modifier.fillMaxWidth())
                OutlinedTextField(district, { district = it }, label = { Text(t("district", "District")) }, singleLine = true, modifier = Modifier.fillMaxWidth())
                OutlinedTextField(landmark, { landmark = it }, label = { Text(t("landmark", "Landmark")) }, modifier = Modifier.fillMaxWidth())
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Checkbox(checked = isDefault, onCheckedChange = { isDefault = it })
                    Text(t("set_default_address", "Default address"))
                }
            }
        },
        confirmButton = {
            Button(
                enabled = fullName.isNotBlank() && phone.isNotBlank() && governorate.isNotBlank() &&
                    district.isNotBlank() && landmark.isNotBlank(),
                colors = ButtonDefaults.buttonColors(containerColor = LaniColors.Ocean),
                onClick = {
                    onSave(
                        BuyerAddress(
                            id = initial?.id.orEmpty(),
                            fullName = fullName.trim(),
                            phone = phone.trim(),
                            governorate = governorate.trim(),
                            district = district.trim(),
                            landmark = landmark.trim(),
                            isDefault = isDefault,
                        ),
                    )
                },
            ) { Text(t("save", "Save")) }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text(t("cancel", "Cancel")) }
        },
    )
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun AIAssistantScreen(
    onBack: () -> Unit,
    onProductClick: (String) -> Unit = {},
    onOpenSearch: (String?) -> Unit = {},
    onOpenCart: () -> Unit = {},
    onOpenOrders: () -> Unit = {},
    onOpenSupport: () -> Unit = {},
    onOpenWishlist: () -> Unit = {},
) {
    val api = rememberApi()
    val scope = rememberCoroutineScope()
    val listState = rememberLazyListState()
    var messages by remember { mutableStateOf<List<AiBubble>>(emptyList()) }
    var draft by remember { mutableStateOf("") }
    var sending by remember { mutableStateOf(false) }
    var remaining by remember { mutableStateOf<Int?>(null) }
    var limit by remember { mutableStateOf<Int?>(null) }
    var plusActive by remember { mutableStateOf(false) }
    var needsLogin by remember { mutableStateOf(false) }
    var toast by remember { mutableStateOf<String?>(null) }

    fun actionLabel(a: AiChatAction): String = when (a.type) {
        "open_search" -> t("ai_assistant_action_search", "Open search")
        "open_product" -> t("ai_assistant_action_product", "Open product")
        "open_cart" -> t("ai_assistant_action_cart", "Open cart")
        "open_orders" -> t("ai_assistant_action_orders", "My orders")
        "open_support" -> t("ai_assistant_action_support", "Human support")
        "open_wishlist" -> t("ai_assistant_action_wishlist", "Wishlist")
        "open_plus" -> t("ai_assistant_action_plus", "Get Market Plus")
        else -> a.type
    }

    fun runAction(action: AiChatAction) {
        when (action.type) {
            "open_search" -> onOpenSearch(action.query)
            "open_product" -> action.productId?.takeIf { it.isNotBlank() }?.let(onProductClick)
            "open_cart" -> onOpenCart()
            "open_orders" -> onOpenOrders()
            "open_support" -> onOpenSupport()
            "open_wishlist" -> onOpenWishlist()
            "open_plus" -> scope.launch {
                runCatching { api.buyPlus() }
                    .onSuccess {
                        plusActive = true
                        toast = t("ai_assistant_plus_started", "Market Plus activated")
                    }
                    .onFailure {
                        toast = t("ai_assistant_plus_failed", "Could not start Market Plus")
                    }
            }
        }
    }

    fun send(raw: String) {
        val text = raw.trim()
        if (text.isEmpty() || sending) return
        if (api.accessToken.isNullOrBlank()) {
            needsLogin = true
            return
        }
        val prior = messages
            .filter { it.role == "user" || it.role == "assistant" }
            .filter { it.text.isNotBlank() }
            .map { AiChatTurn(it.role, it.text) }
        messages = messages + AiBubble(role = "user", text = text)
        draft = ""
        sending = true
        toast = null
        scope.launch {
            runCatching {
                api.aiChat(message = text, locale = LaniL10n.language, history = prior)
            }.onSuccess { reply ->
                remaining = reply.remaining
                limit = reply.limit
                plusActive = reply.plusActive
                val body = reply.reply.ifBlank {
                    t("ai_assistant_empty", "I couldn't draft a reply. Try again or open search.")
                }
                messages = messages + AiBubble(
                    role = "assistant",
                    text = body,
                    productIds = reply.productIds,
                    suggestions = reply.suggestions,
                    actions = reply.actions,
                    searchQuery = reply.searchQuery,
                )
            }.onFailure { e ->
                if (e is ApiException && e.code == 401) {
                    needsLogin = true
                } else {
                    val isQuota = e is ApiException && (
                        e.code == 429 ||
                            e.errorKey == "err_ai_quota" ||
                            e.errorKey == "err_ai_plus_required"
                        )
                    if (e is ApiException) {
                        e.remaining?.let { remaining = it }
                        e.limit?.let { limit = it }
                        plusActive = e.plusActive
                    }
                    val body = when {
                        isQuota && (e as? ApiException)?.errorKey == "err_ai_plus_required" ->
                            t(
                                "ai_assistant_quota_plus",
                                "Free AI limit reached. Upgrade to Market Plus for more chats.",
                            )
                        isQuota -> t(
                            "ai_assistant_quota",
                            "Daily AI limit reached. Try again tomorrow or get Market Plus.",
                        )
                        else -> e.message ?: t(
                            "ai_assistant_unavailable",
                            "AI assistant is temporarily unavailable. Try search or human support.",
                        )
                    }
                    val actions = buildList {
                        if (isQuota && !plusActive) add(AiChatAction("open_plus"))
                        add(AiChatAction("open_support"))
                    }
                    messages = messages + AiBubble(role = "assistant", text = body, actions = actions)
                }
            }
            sending = false
        }
    }

    LaunchedEffect(Unit) {
        if (api.accessToken.isNullOrBlank()) {
            needsLogin = true
            return@LaunchedEffect
        }
        if (messages.isEmpty()) {
            messages = listOf(
                AiBubble(
                    role = "assistant",
                    text = t(
                        "ai_assistant_welcome",
                        "Hi — I can help you find products, explain COD/checkout, or guide you through orders. What do you need?",
                    ),
                    suggestions = listOf(
                        t("ai_assistant_chip_find", "Find a phone under 300,000 IQD"),
                        t("ai_assistant_chip_cod", "How does cash on delivery work?"),
                        t("ai_assistant_chip_orders", "Where are my orders?"),
                    ),
                ),
            )
        }
    }

    LaunchedEffect(messages.size, sending) {
        val target = if (sending) messages.size else (messages.lastIndex).coerceAtLeast(0)
        if (messages.isNotEmpty() || sending) {
            listState.animateScrollToItem(target)
        }
    }

    Column(modifier = Modifier.fillMaxSize().padding(16.dp)) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            TextButton(onClick = onBack) { Text(t("back", "Back")) }
            if (remaining != null && limit != null) {
                Text(
                    t("ai_assistant_remaining", "{remaining}/{limit} today")
                        .replace("{remaining}", "$remaining")
                        .replace("{limit}", "$limit"),
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
        Text(
            t("ai_assistant_title", "AI Assistant"),
            style = MaterialTheme.typography.headlineMedium,
            color = LaniColors.Ocean,
        )
        Spacer(modifier = Modifier.height(8.dp))

        when {
            needsLogin -> Text(
                t("ai_assistant_login_required", "Sign in to use AI Assistant"),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            else -> {
                LazyColumn(
                    state = listState,
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    items(messages, key = { it.id }) { bubble ->
                        val mine = bubble.role == "user"
                        Column(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalAlignment = if (mine) Alignment.End else Alignment.Start,
                        ) {
                            Column(
                                modifier = Modifier
                                    .widthIn(max = 340.dp)
                                    .clip(RoundedCornerShape(16.dp))
                                    .background(if (mine) LaniColors.Ocean else Color.White)
                                    .border(
                                        width = if (mine) 0.dp else 1.dp,
                                        color = if (mine) Color.Transparent else LaniColors.Ocean.copy(alpha = 0.15f),
                                        shape = RoundedCornerShape(16.dp),
                                    )
                                    .padding(horizontal = 14.dp, vertical = 12.dp),
                            ) {
                                Text(
                                    bubble.text,
                                    color = if (mine) Color.White else MaterialTheme.colorScheme.onSurface,
                                )
                                if (!mine && (bubble.productIds.isNotEmpty() || !bubble.searchQuery.isNullOrBlank())) {
                                    Spacer(modifier = Modifier.height(8.dp))
                                    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                        bubble.productIds.forEach { id ->
                                            AssistChip(
                                                onClick = { onProductClick(id) },
                                                label = {
                                                    Text(t("ai_assistant_action_product", "Open product"))
                                                },
                                                colors = AssistChipDefaults.assistChipColors(
                                                    labelColor = LaniColors.Ocean,
                                                ),
                                            )
                                        }
                                        if (bubble.productIds.isNotEmpty()) {
                                            AssistChip(
                                                onClick = {
                                                    onOpenSearch(bubble.searchQuery ?: "AI picks")
                                                },
                                                label = {
                                                    Text(
                                                        t("ai_assistant_show_products", "Show {count} products")
                                                            .replace("{count}", "${bubble.productIds.size}"),
                                                    )
                                                },
                                                colors = AssistChipDefaults.assistChipColors(
                                                    labelColor = LaniColors.Ocean,
                                                ),
                                            )
                                        } else if (!bubble.searchQuery.isNullOrBlank()) {
                                            AssistChip(
                                                onClick = { onOpenSearch(bubble.searchQuery) },
                                                label = {
                                                    Text(t("ai_assistant_action_search", "Open search"))
                                                },
                                                colors = AssistChipDefaults.assistChipColors(
                                                    labelColor = LaniColors.Ocean,
                                                ),
                                            )
                                        }
                                    }
                                }
                                if (!mine && bubble.actions.isNotEmpty()) {
                                    Spacer(modifier = Modifier.height(8.dp))
                                    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                        bubble.actions.forEach { action ->
                                            AssistChip(
                                                onClick = { runAction(action) },
                                                label = { Text(actionLabel(action)) },
                                                colors = AssistChipDefaults.assistChipColors(
                                                    labelColor = LaniColors.Ocean,
                                                ),
                                            )
                                        }
                                    }
                                }
                                if (!mine && bubble.suggestions.isNotEmpty()) {
                                    Spacer(modifier = Modifier.height(8.dp))
                                    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                        bubble.suggestions.forEach { chip ->
                                            AssistChip(
                                                onClick = { if (!sending) send(chip) },
                                                enabled = !sending,
                                                label = { Text(chip) },
                                                colors = AssistChipDefaults.assistChipColors(
                                                    labelColor = LaniColors.Ocean,
                                                ),
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                    if (sending) {
                        item {
                            Text(
                                t("ai_assistant_thinking", "Thinking…"),
                                modifier = Modifier
                                    .clip(RoundedCornerShape(16.dp))
                                    .background(Color.White)
                                    .border(1.dp, LaniColors.Ocean.copy(alpha = 0.15f), RoundedCornerShape(16.dp))
                                    .padding(horizontal = 14.dp, vertical = 12.dp),
                            )
                        }
                    }
                }
                toast?.let {
                    Text(it, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    OutlinedTextField(
                        value = draft,
                        onValueChange = { draft = it },
                        modifier = Modifier.weight(1f),
                        placeholder = {
                            Text(t("ai_assistant_hint", "Ask anything about shopping…"))
                        },
                        enabled = !sending,
                        maxLines = 4,
                    )
                    Button(
                        enabled = !sending && draft.isNotBlank(),
                        colors = ButtonDefaults.buttonColors(containerColor = LaniColors.Ocean),
                        onClick = { send(draft) },
                    ) { Text(t("send", "Send")) }
                }
            }
        }
    }
}

@Composable
fun SupportChatScreen(onBack: () -> Unit) {
    val api = rememberApi()
    val scope = rememberCoroutineScope()
    var session by remember { mutableStateOf<SupportSession?>(null) }
    var messages by remember { mutableStateOf<List<SupportMessage>>(emptyList()) }
    var draft by remember { mutableStateOf("") }
    var loading by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf<String?>(null) }
    var sending by remember { mutableStateOf(false) }
    var pollJob by remember { mutableStateOf<Job?>(null) }
    val listState = rememberLazyListState()

    fun startPoll(token: String) {
        pollJob?.cancel()
        pollJob = scope.launch {
            while (isActive) {
                delay(3_000)
                runCatching { api.listSupportMessages(token) }
                    .onSuccess { messages = it }
            }
        }
    }

    LaunchedEffect(Unit) {
        loading = true
        error = null
        val buyer = runCatching { if (!api.accessToken.isNullOrBlank()) api.me() else null }.getOrNull()
        runCatching {
            api.openSupportSession(
                buyerId = buyer?.id,
                name = buyer?.name,
                phone = buyer?.phone,
                email = buyer?.email,
            )
        }.onSuccess { s ->
            session = s
            runCatching { api.listSupportMessages(s.authToken) }
                .onSuccess { messages = it }
            startPoll(s.authToken)
        }.onFailure {
            error = it.message ?: t("support_unavailable", "Support chat unavailable")
        }
        loading = false
    }

    DisposableEffect(Unit) {
        onDispose { pollJob?.cancel() }
    }

    LaunchedEffect(messages.size) {
        if (messages.isNotEmpty()) {
            listState.animateScrollToItem(messages.lastIndex)
        }
    }

    Column(modifier = Modifier.fillMaxSize().padding(16.dp)) {
        TextButton(onClick = onBack) { Text(t("back", "Back")) }
        Text(
            session?.welcomeTitle ?: t("support_header_fallback", "Lani Center Support"),
            style = MaterialTheme.typography.headlineMedium,
            color = LaniColors.Ocean,
        )
        session?.welcomeTagline?.takeIf { it.isNotBlank() }?.let {
            Text(it, style = MaterialTheme.typography.bodyMedium)
        }
        Spacer(Modifier.height(8.dp))
        when {
            loading -> Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = LaniColors.Ocean)
            }
            error != null -> Text(error!!, color = MaterialTheme.colorScheme.error)
            else -> {
                LazyColumn(
                    state = listState,
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    items(messages, key = { "${it.id}-${it.createdAt}" }) { msg ->
                        val mine = msg.isFromBuyer
                        Column(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalAlignment = if (mine) Alignment.End else Alignment.Start,
                        ) {
                            Box(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(14.dp))
                                    .background(if (mine) LaniColors.Ocean else LaniColors.OceanSoft)
                                    .padding(horizontal = 12.dp, vertical = 8.dp),
                            ) {
                                Text(
                                    msg.content,
                                    color = if (mine) Color.White else MaterialTheme.colorScheme.onSurface,
                                )
                            }
                        }
                    }
                }
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    OutlinedTextField(
                        value = draft,
                        onValueChange = { draft = it },
                        modifier = Modifier.weight(1f),
                        placeholder = { Text(t("type_message", "Type a message…")) },
                        singleLine = true,
                    )
                    Button(
                        enabled = !sending && draft.isNotBlank() && session != null,
                        colors = ButtonDefaults.buttonColors(containerColor = LaniColors.Ocean),
                        onClick = {
                            val token = session?.authToken ?: return@Button
                            val text = draft.trim()
                            scope.launch {
                                sending = true
                                runCatching { api.sendSupportMessage(token, text) }
                                    .onSuccess {
                                        draft = ""
                                        runCatching { api.listSupportMessages(token) }
                                            .onSuccess { messages = it }
                                    }
                                    .onFailure { error = it.message }
                                sending = false
                            }
                        },
                    ) { Text(t("send", "Send")) }
                }
            }
        }
    }
}

@Composable
fun SettingsScreen(
    onBack: () -> Unit,
    onLanguageChanged: (String) -> Unit,
    onOpenSupport: () -> Unit = {},
) {
    val api = rememberApi()
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    var selectedLang by remember { mutableStateOf(LaniL10n.language) }
    var checking by remember { mutableStateOf(false) }
    var updateMsg by remember { mutableStateOf<String?>(null) }
    var updateUrl by remember { mutableStateOf<String?>(null) }
    var softVersion by remember { mutableStateOf<String?>(null) }
    var forceBlock by remember { mutableStateOf(false) }
    var biometricOn by remember { mutableStateOf(BiometricLock.isEnabled(context)) }
    var biometricAvailable by remember { mutableStateOf(BiometricLock.canUse(context)) }

    val langOptions = listOf(
        "en" to t("lang_en", "English"),
        "ar" to t("lang_ar", "العربية"),
        "ckb" to t("lang_ckb", "کوردی"),
        "kmr" to t("lang_kmr", "Kurmancî"),
        "bad" to t("lang_bad", "Badînî"),
        "hac" to t("lang_hac", "Hawrami"),
    )

    fun checkUpdate(notifyCurrent: Boolean = true) {
        scope.launch {
            checking = true
            updateMsg = null
            softVersion = null
            val current = api.currentAppVersion()
            runCatching { api.checkAppUpdate(current) }
                .onSuccess { result ->
                    when (result.severity) {
                        UpdateSeverity.NONE -> {
                            forceBlock = false
                            if (notifyCurrent) {
                                updateMsg = t("update_up_to_date", "You're on the latest version") +
                                    (result.liveVersion?.let { " ($it)" }.orEmpty())
                            }
                        }
                        UpdateSeverity.SOFT -> {
                            forceBlock = false
                            updateUrl = result.storeUrl
                            softVersion = result.minVersion
                            updateMsg = t("soft_update_body", "A newer version is available.") +
                                " ${result.currentVersion} → ${result.liveVersion}"
                        }
                        UpdateSeverity.FORCE -> {
                            forceBlock = true
                            updateUrl = result.storeUrl
                            updateMsg = t("force_update_body", "Please update to continue.") +
                                " ${result.currentVersion} → ${result.liveVersion}"
                        }
                    }
                }
                .onFailure { updateMsg = it.message }
            checking = false
        }
    }

    LaunchedEffect(Unit) { checkUpdate(notifyCurrent = false) }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(16.dp)
            .verticalScroll(rememberScrollState()),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        TextButton(onClick = { if (!forceBlock) onBack() }) { Text(t("back", "Back")) }
        Text(t("settings", "Settings"), style = MaterialTheme.typography.headlineMedium, color = LaniColors.Ocean)

        Text(t("language", "Language"), fontWeight = FontWeight.Medium, color = LaniColors.Ocean)
        langOptions.chunked(3).forEach { row ->
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                row.forEach { (code, label) ->
                    val selected = selectedLang == code
                    Text(
                        label,
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(10.dp))
                            .background(if (selected) LaniColors.OceanSoft else MaterialTheme.colorScheme.surface)
                            .border(
                                if (selected) 2.dp else 1.dp,
                                if (selected) LaniColors.Ocean else LaniColors.Ocean.copy(alpha = 0.25f),
                                RoundedCornerShape(10.dp),
                            )
                            .clickable {
                                selectedLang = code
                                onLanguageChanged(code)
                            }
                            .padding(vertical = 10.dp, horizontal = 6.dp),
                        color = LaniColors.Ocean,
                        fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                    )
                }
                repeat(3 - row.size) { Spacer(Modifier.weight(1f)) }
            }
        }

        HorizontalDivider()
        Text(t("biometric_lock", "Biometric lock"), fontWeight = FontWeight.Medium, color = LaniColors.Ocean)
        if (biometricAvailable || biometricOn) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Column(modifier = Modifier.weight(1f)) {
                    Text(t("biometric_lock", "Biometric lock"), color = LaniColors.Ocean)
                    Text(
                        t("biometric_system_hint", "Fingerprint, face, or device PIN"),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
                Switch(
                    checked = biometricOn,
                    onCheckedChange = { enabled ->
                        scope.launch {
                            if (enabled) {
                                val host = context as? FragmentActivity
                                if (host == null) {
                                    Toast.makeText(
                                        context,
                                        t("biometric_not_available_device", "Not available on this device"),
                                        Toast.LENGTH_SHORT,
                                    ).show()
                                    biometricAvailable = false
                                    return@launch
                                }
                                val result = BiometricLock.enableWithChallenge(
                                    activity = host,
                                    reason = t("biometric_enable_reason", "Confirm to enable app lock"),
                                    title = t("app_name", "Lani Center"),
                                    subtitle = t("biometric_system_hint", "Fingerprint, face, or device PIN"),
                                )
                                biometricOn = BiometricLock.isEnabled(context)
                                biometricAvailable = BiometricLock.canUse(context)
                                if (!result.success && !result.canceled) {
                                    Toast.makeText(
                                        context,
                                        t(result.errorKey ?: "biometric_failed", "Could not verify. Try again."),
                                        Toast.LENGTH_SHORT,
                                    ).show()
                                }
                            } else {
                                BiometricLock.disable(context)
                                biometricOn = false
                            }
                        }
                    },
                    colors = SwitchDefaults.colors(checkedTrackColor = LaniColors.Ocean),
                )
            }
        } else {
            Text(t("biometric_lock", "Biometric lock"), color = LaniColors.Ocean)
            Text(
                t("biometric_not_available_device", "Not available on this device"),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }

        HorizontalDivider()
        Text(t("app_updates", "App updates"), fontWeight = FontWeight.Medium, color = LaniColors.Ocean)
        Text(t("current_version", "Current: {v}").replace("{v}", api.currentAppVersion()))
        Button(
            enabled = !checking,
            onClick = { checkUpdate(true) },
            colors = ButtonDefaults.buttonColors(containerColor = LaniColors.Ocean),
            modifier = Modifier.fillMaxWidth(),
        ) {
            Text(if (checking) t("please_wait", "Please wait…") else t("check_for_updates", "Check for updates"))
        }
        updateMsg?.let { Text(it) }
        updateUrl?.let { url ->
            Button(
                onClick = {
                    runCatching {
                        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                    }
                },
                colors = ButtonDefaults.buttonColors(containerColor = LaniColors.Ocean),
                modifier = Modifier.fillMaxWidth(),
            ) { Text(t("update_now", "Update now")) }
            if (!forceBlock) {
                TextButton(
                    onClick = {
                        api.dismissSoftUpdate(softVersion)
                        updateMsg = null
                        updateUrl = null
                        softVersion = null
                    },
                ) { Text(t("update_later", "Later")) }
            }
        }

        HorizontalDivider()
        Text(
            t("support_header_fallback", "Lani Center Support"),
            modifier = Modifier
                .fillMaxWidth()
                .clickable(onClick = onOpenSupport)
                .padding(vertical = 12.dp),
            color = LaniColors.Ocean,
            style = MaterialTheme.typography.titleMedium,
        )

        HorizontalDivider()
        Text(t("legal_title", "Legal"), fontWeight = FontWeight.Medium, color = LaniColors.Ocean)
        Text(
            t("privacy_policy", "Privacy policy"),
            modifier = Modifier
                .fillMaxWidth()
                .clickable {
                    runCatching {
                        context.startActivity(
                            Intent(Intent.ACTION_VIEW, Uri.parse(context.getString(R.string.privacy_url))),
                        )
                    }
                }
                .padding(vertical = 12.dp),
            color = LaniColors.Ocean,
            style = MaterialTheme.typography.titleMedium,
        )
        Text(
            t("terms_of_use", "Terms of use"),
            modifier = Modifier
                .fillMaxWidth()
                .clickable {
                    runCatching {
                        context.startActivity(
                            Intent(Intent.ACTION_VIEW, Uri.parse(context.getString(R.string.terms_url))),
                        )
                    }
                }
                .padding(vertical = 12.dp),
            color = LaniColors.Ocean,
            style = MaterialTheme.typography.titleMedium,
        )
    }
}

@Composable
fun NotificationsScreen(
    onBack: () -> Unit,
    onOpenOrder: (String) -> Unit = {},
    onOpenProfile: () -> Unit = {},
) {
    val api = rememberApi()
    var orders by remember { mutableStateOf<List<OrderSummary>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var needsLogin by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var refreshKey by remember { mutableIntStateOf(0) }

    LaunchedEffect(refreshKey) {
        loading = true
        needsLogin = false
        error = null
        if (api.accessToken.isNullOrBlank()) {
            needsLogin = true
            loading = false
            return@LaunchedEffect
        }
        runCatching { api.listOrders() }
            .onSuccess { orders = it }
            .onFailure { e ->
                if (e is ApiException && e.code == 401) needsLogin = true else error = e.message
            }
        loading = false
    }

    Column(modifier = Modifier.fillMaxSize().padding(16.dp)) {
        TextButton(onClick = onBack) { Text(t("back", "Back")) }
        Text(
            t("notifications", "Notifications"),
            style = MaterialTheme.typography.headlineMedium,
            color = LaniColors.Ocean,
        )
        Spacer(Modifier.height(12.dp))
        when {
            loading -> Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = LaniColors.Ocean)
            }
            needsLogin -> {
                Text(t("auth_profile", "Sign in to view your profile"))
                Spacer(Modifier.height(8.dp))
                Button(
                    onClick = onOpenProfile,
                    colors = ButtonDefaults.buttonColors(containerColor = LaniColors.Ocean),
                ) { Text(t("sign_in_register", "Sign in / Register")) }
            }
            error != null -> {
                Text(error!!, color = MaterialTheme.colorScheme.error)
                TextButton(onClick = { refreshKey++ }) { Text(t("retry", "Retry")) }
            }
            orders.isEmpty() -> Text(
                t(
                    "notifications_empty",
                    "No notifications yet. Order updates will show up here.",
                ),
            )
            else -> LazyColumn(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                items(orders.take(40), key = { it.id }) { order ->
                    val shortId = if (order.id.length > 8) order.id.take(8) else order.id
                    val subtitle = "#$shortId · ${money(order.total)} ${order.currency}"
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .background(LaniColors.OceanSoft)
                            .clickable { onOpenOrder(order.id) }
                            .padding(12.dp),
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(
                            modifier = Modifier
                                .size(42.dp)
                                .clip(RoundedCornerShape(12.dp))
                                .background(LaniColors.Ocean.copy(alpha = 0.12f)),
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(
                                Icons.Filled.Notifications,
                                contentDescription = null,
                                tint = LaniColors.Ocean,
                            )
                        }
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                orderStatusLabel(order.status),
                                fontWeight = FontWeight.SemiBold,
                                color = LaniColors.Ocean,
                            )
                            Text(subtitle, style = MaterialTheme.typography.bodyMedium)
                            order.createdAt?.let {
                                Text(it, style = MaterialTheme.typography.bodySmall)
                            }
                        }
                    }
                }
            }
        }
    }
}

private fun orderStatusLabel(status: String): String = when (status.uppercase()) {
    "PENDING", "PLACED", "AWAITING_PAYMENT" -> t("order_status_pending", "Order placed")
    "PAID", "CONFIRMED" -> t("order_status_confirmed", "Order confirmed")
    "PROCESSING" -> t("order_status_processing", "Preparing")
    "DISPATCHED", "SHIPPED", "OUT_FOR_DELIVERY" -> t("order_status_shipped", "On the way")
    "DELIVERED", "COMPLETED" -> t("order_status_delivered", "Delivered")
    "CANCELLED", "CANCELED" -> t("order_status_cancelled", "Cancelled")
    else -> status.ifBlank { t("orders_title", "My orders") }
}

/**
 * Startup / first-composition force & soft update gate (mirrors Flutter ForceUpdateGate).
 */
@Composable
fun ForceUpdateGate(enabled: Boolean = true) {
    val api = rememberApi()
    val context = LocalContext.current
    var pending by remember { mutableStateOf<UpdateCheckResult?>(null) }

    LaunchedEffect(enabled) {
        if (!enabled) return@LaunchedEffect
        val current = api.currentAppVersion()
        runCatching { api.checkAppUpdate(current) }
            .onSuccess { result ->
                if (result.severity != UpdateSeverity.NONE) {
                    pending = result
                }
            }
    }

    val result = pending
    if (!enabled || result == null) return
    val force = result.severity == UpdateSeverity.FORCE
    val versionLine = buildString {
        val cur = result.currentVersion.orEmpty()
        val live = result.liveVersion.orEmpty()
        if (cur.isNotBlank() && live.isNotBlank()) {
            append("\n\n")
            append(t("update_version_line", "{current} → {live}")
                .replace("{current}", cur)
                .replace("{live}", live))
        }
    }

    AlertDialog(
        onDismissRequest = {
            if (!force) {
                api.dismissSoftUpdate(result.minVersion)
                pending = null
            }
        },
        properties = DialogProperties(
            dismissOnBackPress = !force,
            dismissOnClickOutside = !force,
        ),
        title = {
            Text(
                if (force) t("force_update_title", "Update required")
                else t("soft_update_title", "Update available"),
                color = LaniColors.Ocean,
            )
        },
        text = {
            Text(
                (if (force) t("force_update_body", "Please update to continue.")
                else t("soft_update_body", "A newer version is available.")) + versionLine,
            )
        },
        confirmButton = {
            Button(
                colors = ButtonDefaults.buttonColors(containerColor = LaniColors.Ocean),
                onClick = {
                    val url = result.storeUrl?.takeIf { it.isNotBlank() }
                        ?: "https://lanicenter.com/download/apk"
                    runCatching {
                        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                    }
                    if (!force) pending = null
                },
            ) { Text(t("update_now", "Update now")) }
        },
        dismissButton = if (force) {
            null
        } else {
            {
                TextButton(
                    onClick = {
                        api.dismissSoftUpdate(result.minVersion)
                        pending = null
                    },
                ) { Text(t("update_later", "Later")) }
            }
        },
    )
}
