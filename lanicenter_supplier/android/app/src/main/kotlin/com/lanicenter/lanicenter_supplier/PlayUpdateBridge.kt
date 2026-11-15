package com.lanicenter.supplier

import android.app.Activity
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.appupdate.AppUpdateOptions
import com.google.android.play.core.install.model.AppUpdateType
import com.google.android.play.core.install.model.UpdateAvailability
import io.flutter.plugin.common.MethodChannel

/** Shows Google Play's own immediate-update screen when Play has a newer build. */
object PlayUpdateBridge {
    const val requestCode = 4817

    fun register(activity: Activity, channel: MethodChannel) {
        channel.setMethodCallHandler { call, result ->
            if (call.method != "startImmediate") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val manager = AppUpdateManagerFactory.create(activity)
            manager.appUpdateInfo
                .addOnSuccessListener { info ->
                    val ready = info.updateAvailability() == UpdateAvailability.UPDATE_AVAILABLE &&
                        info.isUpdateTypeAllowed(AppUpdateType.IMMEDIATE)
                    if (!ready) {
                        result.success("store")
                        return@addOnSuccessListener
                    }
                    try {
                        manager.startUpdateFlowForResult(
                            info,
                            activity,
                            AppUpdateOptions.newBuilder(AppUpdateType.IMMEDIATE).build(),
                            requestCode,
                        )
                        result.success("shown")
                    } catch (_: Exception) {
                        result.success("store")
                    }
                }
                .addOnFailureListener { result.success("store") }
        }
    }
}
