package com.lanicenter.app.nativeglass

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Outline
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.RenderEffect
import android.graphics.Shader
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.view.HapticFeedbackConstants
import android.view.View
import android.view.ViewOutlineProvider
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

private const val VIEW_TYPE = "lani/native_glass"
private const val CHANNEL = "lani/native_glass"

object LaniNativeGlass {
    private val views = mutableMapOf<Int, LaniNativeGlassView>()

    fun register(engine: FlutterEngine) {
        engine.platformViewsController.registry.registerViewFactory(
            VIEW_TYPE,
            LaniNativeGlassFactory(views),
        )
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setBrightness" -> {
                        val value = stringArg(call.arguments, "light")
                        views.values.forEach { it.setBrightness(value) }
                        result.success(null)
                    }
                    "setDirection" -> {
                        val value = stringArg(call.arguments, "ltr")
                        views.values.forEach { it.setDirection(value) }
                        result.success(null)
                    }
                    "haptic" -> {
                        val id = intArg(call.arguments)
                        val view = id?.let { views[it] } ?: views.values.lastOrNull()
                        val performed = view?.haptic() ?: false
                        result.success(performed)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun stringArg(args: Any?, fallback: String): String {
        if (args is String && args.isNotEmpty()) return args
        val map = args as? Map<*, *> ?: return fallback
        val brightness = map["brightness"] as? String
        if (!brightness.isNullOrEmpty()) return brightness
        val direction = map["direction"] as? String
        if (!direction.isNullOrEmpty()) return direction
        return fallback
    }

    private fun intArg(args: Any?): Int? {
        return when (args) {
            is Int -> args
            is Number -> args.toInt()
            is Map<*, *> -> (args["viewId"] as? Number)?.toInt()
            else -> null
        }
    }
}

private class LaniNativeGlassFactory(
    private val views: MutableMap<Int, LaniNativeGlassView>,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val params = args as? Map<*, *>
        return LaniNativeGlassPlatformView(context, viewId, params, views)
    }
}

private class LaniNativeGlassPlatformView(
    context: Context,
    private val viewId: Int,
    params: Map<*, *>?,
    private val views: MutableMap<Int, LaniNativeGlassView>,
) : PlatformView {
    private val glass = LaniNativeGlassView(context)

    init {
        glass.applyParams(params)
        views[viewId] = glass
    }

    override fun getView(): View = glass

    override fun dispose() {
        views.remove(viewId)
    }
}

/**
 * Translucent native surface. API 31+ blurs the painted glass with
 * [RenderEffect.createBlurEffect]. Older APIs use a translucent rounded
 * [GradientDrawable] background.
 */
class LaniNativeGlassView(context: Context) : View(context) {
    private var cornerRadiusPx = dp(24f)
    private var dark = false
    private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private val sheen = Paint(Paint.ANTI_ALIAS_FLAG)
    private val rect = RectF()

    init {
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
        isClickable = false
        isFocusable = false
        applyChrome(dark = false)
    }

    fun applyParams(params: Map<*, *>?) {
        val radius = numberArg(params, "cornerRadius", 24.0)
        cornerRadiusPx = dp(radius.toFloat())
        setBrightness(params?.get("brightness") as? String ?: "light")
        setDirection(params?.get("direction") as? String ?: "ltr")
    }

    fun setBrightness(value: String) {
        dark = value == "dark"
        applyChrome(dark)
        invalidate()
    }

    fun setDirection(value: String) {
        layoutDirection = if (value == "rtl") {
            LAYOUT_DIRECTION_RTL
        } else {
            LAYOUT_DIRECTION_LTR
        }
    }

    fun haptic(): Boolean {
        val constant = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            HapticFeedbackConstants.CONTEXT_CLICK
        } else {
            HapticFeedbackConstants.KEYBOARD_TAP
        }
        return performHapticFeedback(constant)
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        outlineProvider = object : ViewOutlineProvider() {
            override fun getOutline(view: View, outline: Outline) {
                outline.setRoundRect(0, 0, w, h, cornerRadiusPx)
            }
        }
        clipToOutline = true
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            background = legacyBackground()
        }
    }

    override fun onDraw(canvas: Canvas) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        rect.set(0f, 0f, width.toFloat(), height.toFloat())
        canvas.drawRoundRect(rect, cornerRadiusPx, cornerRadiusPx, fill)
        val sheenRect = RectF(rect.left, rect.top, rect.right, rect.top + rect.height() * 0.46f)
        canvas.drawRoundRect(sheenRect, cornerRadiusPx, cornerRadiusPx, sheen)
    }

    private fun applyChrome(dark: Boolean) {
        val fillColor = if (dark) Color.argb(0xC4, 0x1C, 0x1C, 0x1E) else Color.argb(0xD6, 0xFF, 0xFF, 0xFF)
        val sheenColor = if (dark) Color.argb(0x28, 0xFF, 0xFF, 0xFF) else Color.argb(0x8C, 0xFF, 0xFF, 0xFF)
        fill.color = fillColor
        sheen.color = sheenColor
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            background = null
            setWillNotDraw(false)
            val blurPx = dp(18f)
            setRenderEffect(
                RenderEffect.createBlurEffect(blurPx, blurPx, Shader.TileMode.CLAMP),
            )
        } else {
            setWillNotDraw(true)
            background = legacyBackground()
        }
    }

    private fun legacyBackground(): GradientDrawable {
        return GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            cornerRadius = cornerRadiusPx
            setColor(if (dark) Color.argb(0xE6, 0x1C, 0x1C, 0x1E) else Color.argb(0xF2, 0xFF, 0xFF, 0xFF))
        }
    }

    private fun dp(value: Float): Float = value * resources.displayMetrics.density

    private fun numberArg(params: Map<*, *>?, key: String, fallback: Double): Double {
        return when (val raw = params?.get(key)) {
            is Double -> raw
            is Float -> raw.toDouble()
            is Int -> raw.toDouble()
            is Number -> raw.toDouble()
            else -> fallback
        }
    }
}
