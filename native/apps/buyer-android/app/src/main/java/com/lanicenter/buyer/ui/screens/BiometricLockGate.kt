package com.lanicenter.buyer.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Fingerprint
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.lanicenter.buyer.l10n.LaniL10n
import com.lanicenter.buyer.security.BiometricLock
import com.lanicenter.buyer.ui.theme.LaniColors
import kotlinx.coroutines.launch

private fun t(key: String, fallback: String) = LaniL10n.t(key, fallback)

/**
 * Lock overlay when returning from background if `lani_biometric_lock` is enabled.
 * Mirrors Flutter shell biometric gate (thin stub).
 */
@Composable
fun BiometricLockGate() {
    val context = LocalContext.current
    val activity = context as? FragmentActivity
    val lifecycleOwner = LocalLifecycleOwner.current
    val scope = rememberCoroutineScope()

    var locked by remember { mutableStateOf(false) }
    var sessionUnlocked by remember { mutableStateOf(false) }
    var prompting by remember { mutableStateOf(false) }
    var lockError by remember { mutableStateOf<String?>(null) }

    suspend fun promptUnlock() {
        if (prompting || sessionUnlocked || !BiometricLock.isEnabled(context)) return
        val host = activity
        if (host == null) {
            lockError = t("biometric_unavailable", "Device unsupported or no screen lock set.")
            locked = true
            return
        }
        prompting = true
        lockError = null
        val result = BiometricLock.authenticate(
            activity = host,
            reason = t("biometric_unlock", "Unlock Lani Center"),
            title = t("app_name", "Lani Center"),
            subtitle = t("biometric_system_hint", "Fingerprint, face, or device PIN"),
            force = true,
        )
        prompting = false
        if (result.success) {
            sessionUnlocked = true
            locked = false
            lockError = null
        } else {
            locked = true
            sessionUnlocked = false
            if (!result.canceled) {
                lockError = t(result.errorKey ?: "biometric_failed", "Could not verify. Try again.")
            }
        }
    }

    fun ensureSecureSession(autoPrompt: Boolean) {
        if (!BiometricLock.isEnabled(context)) {
            locked = false
            sessionUnlocked = true
            lockError = null
            return
        }
        if (sessionUnlocked) {
            locked = false
            return
        }
        locked = true
        lockError = null
        if (autoPrompt) {
            scope.launch { promptUnlock() }
        }
    }

    LaunchedEffect(Unit) {
        ensureSecureSession(autoPrompt = true)
    }

    DisposableEffect(lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_STOP -> {
                    if (!prompting && BiometricLock.isEnabled(context)) {
                        sessionUnlocked = false
                        locked = true
                        lockError = null
                    }
                }
                Lifecycle.Event.ON_START -> {
                    if (!prompting) {
                        ensureSecureSession(autoPrompt = true)
                    }
                }
                else -> Unit
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }

    if (!locked) return

    Box(
        modifier = Modifier
            .fillMaxSize()
            .zIndex(100f)
            .background(MaterialTheme.colorScheme.background),
        contentAlignment = Alignment.Center,
    ) {
        Column(
            modifier = Modifier.padding(28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Icon(
                Icons.Filled.Lock,
                contentDescription = null,
                tint = LaniColors.Ocean,
                modifier = Modifier.padding(bottom = 4.dp),
            )
            Text(
                t("app_name", "Lani Center"),
                style = MaterialTheme.typography.titleLarge,
                fontWeight = FontWeight.Bold,
                color = LaniColors.Ocean,
            )
            Text(
                t(
                    "biometric_gate_hint",
                    "To protect your account, unlock with fingerprint, face, or your phone screen lock.",
                ),
                textAlign = TextAlign.Center,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            lockError?.let {
                Text(it, textAlign = TextAlign.Center, color = MaterialTheme.colorScheme.error)
            }
            Button(
                onClick = { scope.launch { promptUnlock() } },
                colors = ButtonDefaults.buttonColors(containerColor = LaniColors.Ocean),
                shape = RoundedCornerShape(14.dp),
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 8.dp),
            ) {
                Icon(Icons.Filled.Fingerprint, contentDescription = null)
                Text(
                    "  " + t("biometric_unlock_cta", "Unlock with fingerprint / PIN"),
                )
            }
            Text(
                t("biometric_use_device_pin", "Use device PIN"),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}
