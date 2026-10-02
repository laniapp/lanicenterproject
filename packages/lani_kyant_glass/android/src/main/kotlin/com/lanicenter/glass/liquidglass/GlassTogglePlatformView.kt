package com.lanicenter.glass.liquidglass

import android.content.Context
import android.view.View
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import com.kyant.backdrop.backdrops.layerBackdrop
import com.lanicenter.glass.GlassComposeHost
import com.lanicenter.glass.liquidlab.LiquidLabParams
import com.lanicenter.glass.liquidlab.LiquidToggle
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

class GlassTogglePlatformView(
    context: Context,
    viewId: Int,
    creationParams: Map<*, *>?,
    messenger: BinaryMessenger,
) : PlatformView {
    private val channel = MethodChannel(messenger, "com.lanicenter.glass/toggle_$viewId")
    private var selected = true

    private val host = GlassComposeHost(context)

    init {
        applyParams(creationParams)
        bindContent()
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "update" -> {
                    applyParams(call.arguments as? Map<*, *>)
                    bindContent()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun applyParams(params: Map<*, *>?) {
        if (params == null) return
        selected = (params["selected"] as? Boolean) ?: selected
    }

    private fun bindContent() {
        val initial = selected
        host.setContent {
            val params = remember { LiquidLabParams() }
            var on by remember(initial) { mutableStateOf(initial) }
            val backdrop = rememberGlassWallpaperBackdrop()
            Box(
                Modifier
                    .fillMaxSize()
                    .layerBackdrop(backdrop),
                contentAlignment = Alignment.Center,
            ) {
                LiquidToggle(
                    selected = { on },
                    onSelect = { value ->
                        on = value
                        channel.invokeMethod("onChange", mapOf("selected" to value))
                    },
                    backdrop = backdrop,
                    params = params,
                )
            }
        }
    }

    override fun getView(): View = host

    override fun dispose() {
        channel.setMethodCallHandler(null)
        host.dispose()
    }
}

class GlassToggleFactory(
    private val messenger: BinaryMessenger,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        @Suppress("UNCHECKED_CAST")
        return GlassTogglePlatformView(context, viewId, args as? Map<*, *>, messenger)
    }
}
