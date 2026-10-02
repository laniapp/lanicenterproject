package com.lanicenter.app.appfunctions

import android.content.Context

/**
 * Session bridge for AppFunctions.
 *
 * Flutter writes access token + API base via [MainActivity] MethodChannel into
 * this SharedPreferences file so the AppFunction service (separate process /
 * binder path) can call the storefront API as the signed-in buyer.
 */
object AppFunctionsSession {
    const val PREFS = "lani_app_functions"
    const val KEY_ACCESS_TOKEN = "access_token"
    const val KEY_API_BASE = "api_base"
    const val KEY_BUYER_NAME = "buyer_name"
    const val KEY_BUYER_PHONE = "buyer_phone"

    const val DEFAULT_API_BASE = "https://api.lanicenter.com"

    fun sync(
        context: Context,
        accessToken: String?,
        apiBase: String?,
        buyerName: String? = null,
        buyerPhone: String? = null,
    ) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        prefs.edit().apply {
            if (accessToken.isNullOrBlank()) {
                remove(KEY_ACCESS_TOKEN)
            } else {
                putString(KEY_ACCESS_TOKEN, accessToken.trim())
            }
            val base = apiBase?.trim()?.trimEnd('/')
            if (!base.isNullOrBlank()) {
                putString(KEY_API_BASE, base)
            }
            if (buyerName != null) {
                putString(KEY_BUYER_NAME, buyerName.trim())
            }
            if (buyerPhone != null) {
                putString(KEY_BUYER_PHONE, buyerPhone.trim())
            }
            apply()
        }
    }

    fun clear(context: Context) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().clear().apply()
    }

    fun accessToken(context: Context): String? =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(KEY_ACCESS_TOKEN, null)
            ?.takeIf { it.isNotBlank() }

    fun apiBase(context: Context): String =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(KEY_API_BASE, null)
            ?.trim()
            ?.trimEnd('/')
            ?.takeIf { it.isNotBlank() }
            ?: DEFAULT_API_BASE

    fun buyerName(context: Context): String =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(KEY_BUYER_NAME, "")
            ?.trim()
            .orEmpty()

    fun buyerPhone(context: Context): String =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(KEY_BUYER_PHONE, "")
            ?.trim()
            .orEmpty()
}
