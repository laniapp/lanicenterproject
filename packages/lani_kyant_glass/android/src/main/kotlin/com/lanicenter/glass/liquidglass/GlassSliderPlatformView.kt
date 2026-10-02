package com.lanicenter.glass.liquidglass

import android.content.Context
import android.view.View
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.kyant.backdrop.backdrops.layerBackdrop
import com.lanicenter.glass.GlassComposeHost
import com.lanicenter.glass.liquidlab.LiquidLabParams
import com.lanicenter.glass.liquidlab.LiquidSlider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

class GlassSliderPlatformView(
    context: Context,
    viewId: Int,
    creationParams: Map<*, *>?,
    messenger: BinaryMessenger,
) : PlatformView {
    private val channel = MethodChannel(messenger, "com.lanicenter.glass/slider_$viewId")
    private var value = 0.5f
    private var min = 0f
    private var max = 1f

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
        value = (params["value"] as? Number)?.toFloat() ?: value
        min = (params["min"] as? Number)?.toFloat() ?: min
        max = (params["max"] as? Number)?.toFloat() ?: max
    }

    private fun bindContent() {
        val initial = value
        val lo = min
        val hi = max
        host.setContent {
            val params = remember { LiquidLabParams() }
            var current by remember(initial) { mutableFloatStateOf(initial) }
            val backdrop = rememberGlassWallpaperBackdrop()
            Box(
                Modifier
                    .fillMaxSize()
                    .layerBackdrop(backdrop)
                    .padding(horizontal = 8.dp),
                contentAlignment = Alignment.Center,
            ) {
                LiquidSlider(
                    value = { current },
                    onValueChange = { v ->
                        current = v
                        channel.invokeMethod("onChange", mapOf("value" to v))
                    },
                    valueRange = lo..hi,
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

class GlassSliderFactory(
    private val messenger: BinaryMessenger,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        @Suppress("UNCHECKED_CAST")
        return GlassSliderPlatformView(context, viewId, args as? Map<*, *>, messenger)
    }
}
