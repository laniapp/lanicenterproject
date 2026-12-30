package com.lanicenter.pos

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Outline
import android.graphics.Paint
import android.graphics.RenderEffect
import android.graphics.Shader
import android.os.Build
import android.view.HapticFeedbackConstants
import android.view.View
import android.view.ViewGroup
import android.view.ViewOutlineProvider
import android.widget.FrameLayout
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.util.WeakHashMap

/// Real Android view. API 31+ blurs that view with RenderEffect.
class LaniNativeGlassFactory(
    messenger: BinaryMessenger,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    private val views = WeakHashMap<LaniNativeGlassPlatformView, Boolean>()

    init {
        MethodChannel(messenger, VIEW_TYPE).setMethodCallHandler { call, result ->
            when (call.method) {
                "setBrightness" -> {
                    val brightness = numberArg(call, "brightness") ?: 1.0
                    for (view in views.keys) {
                        view.setBrightness(brightness)
                    }
                    result.success(null)
                }
                "setDirection" -> {
                    val locale = stringArg(call, "locale") ?: "en"
                    for (view in views.keys) {
                        view.setDirection(locale)
                    }
                    result.success(null)
                }
                "haptic" -> {
                    var played = false
                    for (view in views.keys) {
                        if (view.performGlassHaptic()) {
                            played = true
                            break
                        }
                    }
                    result.success(played)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val glass = LaniNativeGlassPlatformView(context, args)
        views[glass] = true
        return glass
    }

    private fun numberArg(call: MethodCall, key: String): Double? {
        val raw = call.arguments
        if (raw !is Map<*, *>) return null
        return when (val value = raw[key]) {
            is Double -> value
            is Float -> value.toDouble()
            is Int -> value.toDouble()
            is Long -> value.toDouble()
            else -> null
        }
    }

    private fun stringArg(call: MethodCall, key: String): String? {
        val raw = call.arguments
        if (raw !is Map<*, *>) return null
        val value = raw[key]
        return value as? String
    }

    companion object {
        const val VIEW_TYPE = "lani/native_glass"
    }
}

class LaniNativeGlassPlatformView(
    context: Context,
    args: Any?,
) : PlatformView {
    private val root = FrameLayout(context)
    private val blurred = GlassDrawView(context)
    private val wash = View(context)
    private var light = true

    init {
        val params = args as? Map<*, *>
        val brightness = when (val value = params?.get("brightness")) {
            is Double -> value
            is Float -> value.toDouble()
            is Int -> value.toDouble()
            else -> 1.0
        }
        val locale = params?.get("locale") as? String ?: "en"
        light = brightness >= 0.5

        val match = FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT,
            FrameLayout.LayoutParams.MATCH_PARENT,
        )
        root.addView(blurred, match)
        root.addView(wash, match)
        root.clipToOutline = true
        root.outlineProvider = object : ViewOutlineProvider() {
            override fun getOutline(view: View, outline: Outline) {
                val radius = 12f * view.resources.displayMetrics.density
                outline.setRoundRect(0, 0, view.width, view.height, radius)
            }
        }
        root.isClickable = false
        root.isFocusable = false
        root.isFocusableInTouchMode = false
        root.descendantFocusability = ViewGroup.FOCUS_BLOCK_DESCENDANTS
        root.importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
        applyBlur()
        applyWash()
        setDirection(locale)
    }

    override fun getView(): View = root

    override fun dispose() {}

    fun setBrightness(value: Double) {
        light = value >= 0.5
        blurred.light = light
        applyWash()
    }

    fun setDirection(locale: String) {
        val rtl = locale == "ckb" || locale == "ar"
        val direction = if (rtl) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR
        root.layoutDirection = direction
        blurred.layoutDirection = direction
        wash.layoutDirection = direction
    }

    fun performGlassHaptic(): Boolean {
        if (!root.isAttachedToWindow) return false
        return root.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
    }

    private fun applyBlur() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        val radius = 16f * root.resources.displayMetrics.density
        blurred.setRenderEffect(
            RenderEffect.createBlurEffect(radius, radius, Shader.TileMode.CLAMP),
        )
    }

    private fun applyWash() {
        val alpha = if (light) 0x55 else 0x22
        wash.setBackgroundColor(Color.argb(alpha, 255, 255, 255))
    }
}

private class GlassDrawView(context: Context) : View(context) {
    var light: Boolean = true
        set(value) {
            field = value
            invalidate()
        }

    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val w = width.toFloat()
        val h = height.toFloat()
        if (w <= 0f || h <= 0f) return
        canvas.drawColor(if (light) Color.WHITE else Color.rgb(28, 28, 36))
        paint.color = Color.argb(if (light) 72 else 120, 0x4F, 0x46, 0xE5)
        canvas.drawCircle(w * 0.18f, h * 0.5f, h * 1.6f, paint)
        paint.color = Color.argb(if (light) 36 else 80, 0x4F, 0x46, 0xE5)
        canvas.drawCircle(w * 0.88f, 0f, h * 1.2f, paint)
    }
}
