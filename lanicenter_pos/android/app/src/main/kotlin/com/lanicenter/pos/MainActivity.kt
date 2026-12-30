package com.lanicenter.pos

import android.content.Intent
import com.google.android.play.core.integrity.IntegrityManagerFactory
import com.google.android.play.core.integrity.IntegrityTokenRequest
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private var installGrant: String? = null

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        captureInstallGrant(intent)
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

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        captureInstallGrant(intent)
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
