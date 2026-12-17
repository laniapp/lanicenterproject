package com.lanicenter.admin

import android.content.Intent
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private val channelName = "com.lanicenter/qa_smoke"
    private var pendingToken: String? = null
    private var pendingDeviceId: String? = null
    private var pendingRoute: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        captureLaunchExtras(intent)
        PlayUpdateBridge.register(
            this,
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lani/store_update"),
        )
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "lani/native_glass",
            LaniNativeGlassFactory(flutterEngine.dartExecutor.binaryMessenger),
        )
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "consumeLaunchExtras" -> {
                        val payload = mapOf(
                            "token" to pendingToken,
                            "deviceId" to pendingDeviceId,
                            "route" to pendingRoute,
                        )
                        pendingToken = null
                        pendingDeviceId = null
                        pendingRoute = null
                        result.success(payload)
                    }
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
        val route = intent?.getStringExtra("lani_qa_route")?.trim().orEmpty()
        if (token.isNotEmpty()) {
            pendingToken = token
            pendingDeviceId = if (deviceId.isNotEmpty()) deviceId else null
            pendingRoute = if (route.isNotEmpty() && route.startsWith("/")) route else null
            intent?.removeExtra("lani_qa_token")
            intent?.removeExtra("lani_qa_device")
            intent?.removeExtra("lani_qa_route")
        }
    }
}
