package com.lanicenter.buyer.auth

import android.app.Activity
import android.content.Context
import android.content.Intent
import com.google.android.gms.auth.api.signin.GoogleSignIn
import com.google.android.gms.auth.api.signin.GoogleSignInOptions
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailability
import com.google.android.gms.common.api.ApiException
import com.lanicenter.buyer.R

/**
 * Google Sign-In → OpenID ID token for storefront `/auth/google`.
 *
 * Requires a Web OAuth client ID in [R.string.google_server_client_id] and a matching
 * Android OAuth client (package + SHA-1) in Google Cloud Console. Native package
 * `com.lanicenter.buyer` may differ from Flutter `com.lanicenter.app` — misconfig
 * surfaces as a clear error, never a fake success.
 */
object GoogleSignInHelper {

    fun serverClientId(context: Context): String =
        context.getString(R.string.google_server_client_id).trim()

    fun isConfigured(context: Context): Boolean = serverClientId(context).isNotEmpty()

    fun hasPlayServices(context: Context): Boolean {
        val code = GoogleApiAvailability.getInstance()
            .isGooglePlayServicesAvailable(context)
        return code == ConnectionResult.SUCCESS
    }

    fun signInIntent(activity: Activity): Intent {
        val clientId = serverClientId(activity)
        if (clientId.isBlank()) {
            error("Google Sign-In is not configured (missing server client ID).")
        }
        if (!hasPlayServices(activity)) {
            error("Google Play Services unavailable on this device.")
        }
        val gso = GoogleSignInOptions.Builder(GoogleSignInOptions.DEFAULT_SIGN_IN)
            .requestIdToken(clientId)
            .requestEmail()
            .build()
        return GoogleSignIn.getClient(activity, gso).signInIntent
    }

    /**
     * Extract ID token from the activity result.
     * @return token, or null if the user cancelled.
     */
    fun idTokenFromResult(data: Intent?): String? {
        if (data == null) return null
        val task = GoogleSignIn.getSignedInAccountFromIntent(data)
        return try {
            val account = task.getResult(ApiException::class.java)
            val token = account?.idToken?.trim().orEmpty()
            if (token.isBlank()) {
                error("Google Sign-In returned no ID token (check SHA-1 / OAuth client for this package).")
            }
            token
        } catch (e: ApiException) {
            when (e.statusCode) {
                // SIGN_IN_CANCELLED / RESULT_CANCELED
                12501, 12502 -> null
                10 -> error(
                    "Google Sign-In is misconfigured on this build (SHA-1 / OAuth client / package name).",
                )
                else -> error(
                    "Google Sign-In failed (code ${e.statusCode}). Check SHA-1 and OAuth client setup.",
                )
            }
        }
    }
}
