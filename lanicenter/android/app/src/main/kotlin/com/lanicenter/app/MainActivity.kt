package com.lanicenter.app

import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.WindowManager
import com.google.android.play.core.integrity.IntegrityManagerFactory
import com.google.android.play.core.integrity.IntegrityTokenRequest
import com.lanicenter.app.appfunctions.AppFunctionsSession
import com.lanicenter.app.nativeglass.LaniNativeGlass
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// FragmentActivity is required for AndroidX BiometricPrompt (fingerprint / face / PIN).
class MainActivity : FlutterFragmentActivity() {
    private var installGrant: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        captureInstallGrant(intent)
        // Screenshots unlocked while QA captures pay-flow bugs (re-enable FLAG_SECURE later).
        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        preferHighestRefreshRate()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureInstallGrant(intent)
    }

    private fun captureInstallGrant(intent: Intent?) {
        val grant = intent?.getStringExtra("lani_install_grant")?.trim().orEmpty()
        if (!grant.isNullOrEmpty()) {
            installGrant = grant
            intent?.removeExtra("lani_install_grant")
        }
    }

    /** Match panel Hz (60/90/120) — phones are vsync-capped; this is the max “uncapped”. */
    private fun preferHighestRefreshRate() {
        try {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
            val display = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                display
            } else {
                @Suppress("DEPRECATION")
                windowManager.defaultDisplay
            } ?: return
            val best = display.supportedModes.maxByOrNull { it.refreshRate } ?: return
            val lp = window.attributes
            lp.preferredDisplayModeId = best.modeId
            window.attributes = lp
        } catch (_: Exception) {
            // OEM quirks — ignore; Flutter still vsyncs to default mode.
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lanicenter/secure_flag")
            .setMethodCallHandler { call, result ->
                if (call.method == "setSecure") {
                    val enabled = call.arguments as? Boolean ?: false
                    if (enabled) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }

        // In-app APK updater: check / request "Install unknown apps" for this package.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lanicenter/apk_install")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canRequestPackageInstalls" -> {
                        result.success(canRequestPackageInstalls())
                    }
                    "openUnknownSourcesSettings" -> {
                        openUnknownSourcesSettings()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lanicenter/install_grant")
            .setMethodCallHandler { call, result ->
                if (call.method != "consume") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val grant = installGrant
                installGrant = null
                result.success(grant)
            }

        // Detect Google Play Services so Huawei/Honor (no GMS) can skip FCM cleanly.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lanicenter/play_integrity")
            .setMethodCallHandler { call, result ->
                if (call.method != "token") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val args = call.arguments as? Map<*, *>
                val nonce = args?.get("nonce") as? String
                val project = (args?.get("projectNumber") as? String)?.toLongOrNull()
                if (nonce.isNullOrBlank() || project == null) {
                    result.success(null)
                    return@setMethodCallHandler
                }
                val request = IntegrityTokenRequest.builder()
                    .setNonce(nonce)
                    .setCloudProjectNumber(project)
                    .build()
                IntegrityManagerFactory.create(applicationContext)
                    .requestIntegrityToken(request)
                    .addOnSuccessListener { result.success(it.token()) }
                    .addOnFailureListener { result.success(null) }
            }

        PlayUpdateBridge.register(
            this,
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lani/store_update"),
        )

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lanicenter/device_compat")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasGooglePlayServices" -> result.success(hasGooglePlayServices())
                    "manufacturer" -> result.success(android.os.Build.MANUFACTURER)
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "payment_sdk")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // Native Qi AARs not linked yet — see android/app/libs/README.md
                    "ping" -> result.success(false)
                    else -> result.notImplemented()
                }
            }

        // Official Qi Flutter bridge channel (v2.0.4).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "payment_sdk_flutter")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "ping" -> result.success(false)
                    "initializeSDK", "processPayment", "getPaymentTokens",
                    "updatePaymentMethods",
                    -> result.error(
                        "SDK_NOT_LINKED",
                        "Drop payment-2.0.4.aar + emv-3ds-sdk-1.1.6.aar into android/app/libs and rebuild.",
                        null,
                    )
                    else -> result.notImplemented()
                }
            }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "lanicenter/app_functions_session",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "sync" -> {
                    val args = call.arguments as? Map<*, *>
                    AppFunctionsSession.sync(
                        context = this,
                        accessToken = args?.get("accessToken") as? String,
                        apiBase = args?.get("apiBase") as? String,
                        buyerName = args?.get("buyerName") as? String,
                        buyerPhone = args?.get("buyerPhone") as? String,
                    )
                    result.success(null)
                }
                "clear" -> {
                    AppFunctionsSession.clear(this)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        // Kyant LiquidBottomTabs PlatformView (buyer dock).
        flutterEngine
            .platformViewsController
            .registry
            .registerViewFactory(
                "com.lanicenter.app/android_liquid_tab_bar",
                com.lanicenter.app.liquidglass.LiquidGlassTabBarFactory(
                    flutterEngine.dartExecutor.binaryMessenger,
                ),
            )

        LaniNativeGlass.register(flutterEngine)
    }

    private fun hasGooglePlayServices(): Boolean {
        return try {
            packageManager.getPackageInfo("com.google.android.gms", 0)
            true
        } catch (_: PackageManager.NameNotFoundException) {
            false
        } catch (_: Exception) {
            false
        }
    }

    private fun canRequestPackageInstalls(): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                packageManager.canRequestPackageInstalls()
            } else {
                true
            }
        } catch (_: SecurityException) {
            // Manifest lacks REQUEST_INSTALL_PACKAGES — in-app install impossible.
            false
        } catch (_: Exception) {
            false
        }
    }

    private fun openUnknownSourcesSettings() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                startActivity(
                    Intent(
                        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:$packageName"),
                    ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
            } else {
                @Suppress("DEPRECATION")
                startActivity(
                    Intent(Settings.ACTION_SECURITY_SETTINGS)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
            }
        } catch (_: Exception) {
            startActivity(
                Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
        }
    }
}
