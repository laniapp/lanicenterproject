package com.lanicenter.pos

import com.google.android.play.core.integrity.IntegrityManagerFactory
import com.google.android.play.core.integrity.IntegrityTokenRequest
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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
    }
}
