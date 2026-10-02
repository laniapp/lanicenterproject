package com.lanicenter.glass.liquidglass

import android.content.Context
import android.view.View
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.kyant.backdrop.backdrops.layerBackdrop
import com.lanicenter.glass.GlassComposeHost
import com.lanicenter.glass.liquidlab.LiquidButton
import com.lanicenter.glass.liquidlab.LiquidLabParams
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

/**
 * Variants matching LiquidGlassApp Buttons destination:
 * - clear: transparent liquid glass, black label
 * - surface: milky white surface, black label
 * - tinted: hue tint (default brand blue), white label
 */
class GlassButtonPlatformView(
    context: Context,
    viewId: Int,
    creationParams: Map<*, *>?,
    messenger: BinaryMessenger,
) : PlatformView {
    private val channel = MethodChannel(messenger, "com.lanicenter.glass/button_$viewId")
    private var label = "Button"
    private var tintArgb: Int? = null
    private var variant = "tinted"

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
        label = params["label"]?.toString() ?: label
        tintArgb = (params["tint"] as? Number)?.toInt()
        variant = params["variant"]?.toString() ?: variant
    }

    private fun bindContent() {
        val text = label
        val tint = tintArgb
        val style = variant
        host.setContent {
            val params = remember { LiquidLabParams() }
            val backdrop = rememberGlassWallpaperBackdrop()
            val surface =
                when (style) {
                    "surface" -> Color.White.copy(alpha = 0.35f)
                    "clear" -> Color.Unspecified
                    else -> Color.Unspecified
                }
            val buttonTint =
                when (style) {
                    "tinted" -> Color(tint ?: 0xFF0088FF.toInt())
                    else -> Color.Unspecified
                }
            val labelColor =
                when (style) {
                    "tinted" -> Color.White
                    else -> Color.Black
                }
            Box(
                Modifier
                    .fillMaxSize()
                    .layerBackdrop(backdrop),
                contentAlignment = Alignment.Center,
            ) {
                LiquidButton(
                    onClick = { channel.invokeMethod("onClick", null) },
                    backdrop = backdrop,
                    params = params,
                    tint = buttonTint,
                    surfaceColor = surface,
                    modifier = Modifier.padding(horizontal = 2.dp),
                ) {
                    BasicText(
                        text,
                        style =
                            TextStyle(
                                color = labelColor,
                                fontWeight = FontWeight.SemiBold,
                                fontSize = 15.sp,
                            ),
                    )
                }
            }
        }
    }

    override fun getView(): View = host

    override fun dispose() {
        channel.setMethodCallHandler(null)
        host.dispose()
    }
}

class GlassButtonFactory(
    private val messenger: BinaryMessenger,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        @Suppress("UNCHECKED_CAST")
        return GlassButtonPlatformView(context, viewId, args as? Map<*, *>, messenger)
    }
}
