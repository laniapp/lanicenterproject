package com.lanicenter.supplier

import android.content.Intent
import android.content.pm.PackageManager
import com.google.android.play.core.integrity.IntegrityManagerFactory
import com.google.android.play.core.integrity.IntegrityTokenRequest
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private val channelName = "com.lanicenter/qa_smoke"
    private var pendingToken: String? = null
    private var pendingDeviceId: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        captureLaunchExtras(intent)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "consumeLaunchExtras" -> {
                        val payload = mapOf(
                            "token" to pendingToken,
                            "deviceId" to pendingDeviceId,
                        )
                        pendingToken = null
                        pendingDeviceId = null
                        result.success(payload)
                    }
                    else -> result.notImplemented()
                }
            }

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

        flutterEngine.platformViewsController.registry.registerViewFactory(
            "lani/native_glass",
            LaniNativeGlassFactory(),
        )
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lani/native_glass")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setBrightness" -> {
                        LaniNativeGlassHub.setBrightness(call.arguments)
                        result.success(null)
                    }
                    "setDirection" -> {
                        LaniNativeGlassHub.setDirection(call.arguments)
                        result.success(null)
                    }
                    "haptic" -> {
                        LaniNativeGlassHub.haptic()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lanicenter/device_compat")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasGooglePlayServices" -> result.success(hasGooglePlayServices())
                    "manufacturer" -> result.success(android.os.Build.MANUFACTURER)
                    else -> result.notImplemented()
                }
            }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureLaunchExtras(intent)
    }

    private fun captureLaunchExtras(intent: Intent?) {
        val token = intent?.getStringExtra("lani_qa_token")?.trim().orEmpty()
        val deviceId = intent?.getStringExtra("lani_qa_device")?.trim().orEmpty()
        if (token.isNotEmpty()) {
            pendingToken = token
            pendingDeviceId = if (deviceId.isNotEmpty()) deviceId else null
            intent?.removeExtra("lani_qa_token")
            intent?.removeExtra("lani_qa_device")
        }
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
}
