package com.lanicenter.buyer.security

import android.content.Context
import android.os.Build
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import kotlin.coroutines.resume
import kotlinx.coroutines.suspendCancellableCoroutine

/**
 * Thin parity with Flutter `services/biometric_lock.dart`.
 * Persists `lani_biometric_lock`; unlock via BiometricPrompt when API 28+.
 */
object BiometricLock {
    const val PREFS = "lani_buyer"
    const val KEY = "lani_biometric_lock"

    data class AuthResult(
        val success: Boolean,
        val canceled: Boolean = false,
        val errorKey: String? = null,
    )

    fun isEnabled(context: Context): Boolean =
        context.applicationContext
            .getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getBoolean(KEY, false)

    fun setEnabled(context: Context, value: Boolean) {
        context.applicationContext
            .getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putBoolean(KEY, value)
            .apply()
    }

    /** BiometricPrompt / device credential path requires API 28+. */
    fun isPlatformSupported(): Boolean = Build.VERSION.SDK_INT >= Build.VERSION_CODES.P

    fun isAvailable(context: Context): Boolean {
        if (!isPlatformSupported()) return false
        val manager = BiometricManager.from(context.applicationContext)
        val status = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val authenticators =
                BiometricManager.Authenticators.BIOMETRIC_WEAK or
                    BiometricManager.Authenticators.DEVICE_CREDENTIAL
            manager.canAuthenticate(authenticators)
        } else {
            @Suppress("DEPRECATION")
            manager.canAuthenticate()
        }
        return when (status) {
            BiometricManager.BIOMETRIC_SUCCESS,
            BiometricManager.BIOMETRIC_ERROR_NONE_ENROLLED,
            -> true
            else -> false
        }
    }

    fun canUse(context: Context): Boolean = isAvailable(context)

    suspend fun authenticate(
        activity: FragmentActivity,
        reason: String,
        title: String,
        subtitle: String? = null,
        force: Boolean = false,
    ): AuthResult {
        if (!force && !isEnabled(activity)) return AuthResult(success = true)
        if (!isAvailable(activity)) {
            return AuthResult(success = false, errorKey = "biometric_unavailable")
        }
        return suspendCancellableCoroutine { cont ->
            val executor = ContextCompat.getMainExecutor(activity)
            val prompt = BiometricPrompt(
                activity,
                executor,
                object : BiometricPrompt.AuthenticationCallback() {
                    override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                        if (cont.isActive) cont.resume(AuthResult(success = true))
                    }

                    override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                        if (!cont.isActive) return
                        val canceled = errorCode == BiometricPrompt.ERROR_USER_CANCELED ||
                            errorCode == BiometricPrompt.ERROR_NEGATIVE_BUTTON ||
                            errorCode == BiometricPrompt.ERROR_CANCELED
                        cont.resume(
                            AuthResult(
                                success = false,
                                canceled = canceled,
                                errorKey = if (canceled) "biometric_canceled" else "biometric_failed",
                            ),
                        )
                    }

                    override fun onAuthenticationFailed() {
                        // Keep prompt open; wait for success or error.
                    }
                },
            )
            val infoBuilder = BiometricPrompt.PromptInfo.Builder()
                .setTitle(title)
                .setSubtitle(subtitle)
                .setDescription(reason)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                infoBuilder.setAllowedAuthenticators(
                    BiometricManager.Authenticators.BIOMETRIC_WEAK or
                        BiometricManager.Authenticators.DEVICE_CREDENTIAL,
                )
            } else {
                @Suppress("DEPRECATION")
                infoBuilder.setDeviceCredentialAllowed(true)
            }
            val info = infoBuilder.build()
            cont.invokeOnCancellation {
                runCatching { prompt.cancelAuthentication() }
            }
            prompt.authenticate(info)
        }
    }

    suspend fun enableWithChallenge(
        activity: FragmentActivity,
        reason: String,
        title: String,
        subtitle: String? = null,
    ): AuthResult {
        val result = authenticate(
            activity = activity,
            reason = reason,
            title = title,
            subtitle = subtitle,
            force = true,
        )
        if (result.success) setEnabled(activity, true)
        return result
    }

    fun disable(context: Context) = setEnabled(context, false)
}
