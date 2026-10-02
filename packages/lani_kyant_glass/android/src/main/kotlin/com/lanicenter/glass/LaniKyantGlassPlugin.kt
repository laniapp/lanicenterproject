package com.lanicenter.glass

import android.app.Activity
import android.content.Intent
import com.lanicenter.glass.liquidglass.GlassButtonFactory
import com.lanicenter.glass.liquidglass.GlassButtonOverlayController
import com.lanicenter.glass.liquidglass.GlassSliderFactory
import com.lanicenter.glass.liquidglass.GlassToggleFactory
import com.lanicenter.glass.liquidglass.LiquidGlassTabBarFactory
import com.lanicenter.glass.liquidlab.LiquidGlassDialogActivity
import com.lanicenter.glass.liquidlab.LiquidGlassLabActivity
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry

/** Registers Kyant liquid-glass PlatformViews + lab/dialog MethodChannels. */
class LaniKyantGlassPlugin :
    FlutterPlugin,
    ActivityAware,
    PluginRegistry.ActivityResultListener {
    private var activity: Activity? = null
    private var activityBinding: ActivityPluginBinding? = null
    private var labChannel: MethodChannel? = null
    private var dialogChannel: MethodChannel? = null
    private var pendingDialogResult: MethodChannel.Result? = null
    private var buttonOverlay: GlassButtonOverlayController? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val messenger = binding.binaryMessenger
        val registry = binding.platformViewRegistry

        buttonOverlay = GlassButtonOverlayController(messenger)

        registry.registerViewFactory(
            "com.lanicenter.glass/button",
            GlassButtonFactory(messenger),
        )
        registry.registerViewFactory(
            "com.lanicenter.glass/toggle",
            GlassToggleFactory(messenger),
        )
        registry.registerViewFactory(
            "com.lanicenter.glass/slider",
            GlassSliderFactory(messenger),
        )
        registry.registerViewFactory(
            "com.lanicenter.glass/tab_bar",
            LiquidGlassTabBarFactory(messenger),
        )

        labChannel =
            MethodChannel(messenger, "com.lanicenter.glass/lab").also { ch ->
                ch.setMethodCallHandler { call, result ->
                    when (call.method) {
                        "open" -> {
                            val act = activity
                            if (act == null) {
                                result.error("no_activity", "Activity not attached", null)
                                return@setMethodCallHandler
                            }
                            act.startActivity(Intent(act, LiquidGlassLabActivity::class.java))
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                }
            }

        dialogChannel =
            MethodChannel(messenger, "com.lanicenter.glass/dialog").also { ch ->
                ch.setMethodCallHandler { call, result -> handleDialog(call, result) }
            }
    }

    private fun handleDialog(
        call: MethodCall,
        result: MethodChannel.Result,
    ) {
        when (call.method) {
            "showConfirm" -> {
                val act = activity
                if (act == null) {
                    result.error("no_activity", "Activity not attached", null)
                    return
                }
                if (pendingDialogResult != null) {
                    result.error("busy", "Dialog already showing", null)
                    return
                }
                val args = call.arguments as? Map<*, *>
                pendingDialogResult = result
                val intent =
                    Intent(act, LiquidGlassDialogActivity::class.java).apply {
                        putExtra(
                            LiquidGlassDialogActivity.EXTRA_TITLE,
                            args?.get("title")?.toString() ?: "Confirm",
                        )
                        putExtra(
                            LiquidGlassDialogActivity.EXTRA_MESSAGE,
                            args?.get("message")?.toString() ?: "",
                        )
                        putExtra(
                            LiquidGlassDialogActivity.EXTRA_CONFIRM,
                            args?.get("confirmLabel")?.toString() ?: "Confirm",
                        )
                        putExtra(
                            LiquidGlassDialogActivity.EXTRA_CANCEL,
                            args?.get("cancelLabel")?.toString() ?: "Cancel",
                        )
                    }
                act.startActivityForResult(intent, LiquidGlassDialogActivity.REQUEST_CODE)
            }
            else -> result.notImplemented()
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        labChannel?.setMethodCallHandler(null)
        labChannel = null
        dialogChannel?.setMethodCallHandler(null)
        dialogChannel = null
        pendingDialogResult = null
        buttonOverlay?.dispose()
        buttonOverlay = null
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        GlassActivityHolder.activity = binding.activity
        buttonOverlay?.attach(binding.activity)
        activityBinding = binding
        binding.addActivityResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activityBinding?.removeActivityResultListener(this)
        activityBinding = null
        buttonOverlay?.detach()
        activity = null
        GlassActivityHolder.activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        onAttachedToActivity(binding)
    }

    override fun onDetachedFromActivity() {
        activityBinding?.removeActivityResultListener(this)
        activityBinding = null
        buttonOverlay?.detach()
        activity = null
        GlassActivityHolder.activity = null
    }

    override fun onActivityResult(
        requestCode: Int,
        resultCode: Int,
        data: Intent?,
    ): Boolean {
        if (requestCode != LiquidGlassDialogActivity.REQUEST_CODE) return false
        val pending = pendingDialogResult ?: return false
        pendingDialogResult = null
        val confirmed =
            resultCode == Activity.RESULT_OK &&
                data?.getBooleanExtra(LiquidGlassDialogActivity.EXTRA_CONFIRMED, false) == true
        pending.success(mapOf("confirmed" to confirmed))
        return true
    }
}
