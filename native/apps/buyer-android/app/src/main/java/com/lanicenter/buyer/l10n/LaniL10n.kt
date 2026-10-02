package com.lanicenter.buyer.l10n

import android.content.Context
import org.json.JSONObject

/**
 * Loads `assets/l10n/buyer-{lang}.json` (synced from `native/packages/l10n/buyer`).
 * Persists language under SharedPreferences key [KEY_LANG] in the `lani_buyer` prefs file.
 */
object LaniL10n {
    private const val PREFS = "lani_buyer"
    const val KEY_LANG = "lani_buyer_lang"

    private val RTL = setOf("ar", "ckb", "bad", "hac")
    val SUPPORTED = listOf("en", "ar", "ckb", "kmr", "bad", "hac")

    @Volatile
    private var lang: String = "en"

    @Volatile
    private var table: Map<String, String> = emptyMap()

    val language: String get() = lang

    val isRtl: Boolean get() = lang in RTL

    fun init(context: Context) {
        val prefs = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val saved = prefs.getString(KEY_LANG, null)
        val code = when {
            !saved.isNullOrBlank() -> saved
            else -> normalizeDeviceLang()
        }
        setLanguage(context, code)
    }

    fun setLanguage(context: Context, code: String) {
        lang = normalize(code)
        context.applicationContext
            .getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_LANG, lang)
            .apply()
        table = loadTable(context.applicationContext, lang)
    }

    fun t(key: String, fallback: String): String = table[key] ?: fallback

    private fun normalize(code: String): String {
        val c = code.trim().lowercase()
        return if (c in SUPPORTED) c else "en"
    }

    private fun normalizeDeviceLang(): String {
        val raw = java.util.Locale.getDefault().language.lowercase()
        return if (raw in SUPPORTED) raw else "en"
    }

    private fun loadTable(context: Context, code: String): Map<String, String> {
        val primary = readAsset(context, "l10n/buyer-$code.json")
        if (primary.isNotEmpty()) return primary
        if (code != "en") {
            val en = readAsset(context, "l10n/buyer-en.json")
            if (en.isNotEmpty()) return en
        }
        return emptyMap()
    }

    private fun readAsset(context: Context, path: String): Map<String, String> {
        return try {
            context.assets.open(path).bufferedReader().use { reader ->
                val json = JSONObject(reader.readText())
                val out = mutableMapOf<String, String>()
                flatten(json, "", out)
                out
            }
        } catch (_: Exception) {
            emptyMap()
        }
    }

    private fun flatten(any: Any?, prefix: String, into: MutableMap<String, String>) {
        when (any) {
            is JSONObject -> {
                val keys = any.keys()
                while (keys.hasNext()) {
                    val k = keys.next()
                    val next = if (prefix.isEmpty()) k else "$prefix.$k"
                    flatten(any.opt(k), next, into)
                }
            }
            is String -> if (prefix.isNotEmpty()) into[prefix] = any
        }
    }
}
