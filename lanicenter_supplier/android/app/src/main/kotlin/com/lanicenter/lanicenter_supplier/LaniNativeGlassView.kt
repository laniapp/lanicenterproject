package com.lanicenter.supplier

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Outline
import android.graphics.Paint
import android.graphics.RenderEffect
import android.graphics.Shader
import android.os.Build
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.View
import android.view.ViewOutlineProvider
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.util.Collections
import java.util.WeakHashMap

class LaniNativeGlassFactory : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val glass = LaniNativeGlassView(context)
        glass.applyArgs(args)
        LaniNativeGlassHub.track(glass)
        return LaniNativeGlassPlatform(glass)
    }
}

private class LaniNativeGlassPlatform(
    private val glass: LaniNativeGlassView,
) : PlatformView {
    override fun getView(): View = glass

    override fun dispose() {
        LaniNativeGlassHub.untrack(glass)
    }
}

class LaniNativeGlassView(context: Context) : View(context) {
    private val veil = Paint(Paint.ANTI_ALIAS_FLAG)
    private val sheen = Paint(Paint.ANTI_ALIAS_FLAG)
    private val highlight = Paint(Paint.ANTI_ALIAS_FLAG)
    private var radiusPx = 26f * resources.displayMetrics.density
    private var brightness = 0.92f

    init {
        isClickable = false
        isFocusable = false
        isFocusableInTouchMode = false
        isHapticFeedbackEnabled = true
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
        setWillNotDraw(false)
        setBackgroundColor(Color.TRANSPARENT)
        setBrightness(brightness)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            LaniGlassBlur.apply(this)
        }
    }

    fun applyArgs(args: Any?) {
        val map = args as? Map<*, *>
        val radius = when (val raw = map?.get("radius")) {
            is Double -> raw.toFloat()
            is Float -> raw
            is Int -> raw.toFloat()
            else -> 26f
        }
        if (radius > 0f) {
            radiusPx = radius * resources.displayMetrics.density
        }
        setBrightness(laniGlassBrightness(args))
        setDirection(laniGlassRtl(args))
        invalidateOutline()
    }

    fun setBrightness(value: Float) {
        brightness = value.coerceIn(0f, 1f)
        val white = (200 + (40f * brightness)).toInt().coerceIn(0, 255)
        veil.color = Color.argb(white, 255, 255, 255)
        val emerald = (28 + (24f * (1f - brightness))).toInt().coerceIn(0, 255)
        sheen.color = Color.argb(emerald, 0x0F, 0x76, 0x6E)
        val gloss = (70 + (50f * brightness)).toInt().coerceIn(0, 255)
        highlight.color = Color.argb(gloss, 255, 255, 255)
        invalidate()
    }

    fun setDirection(rtl: Boolean) {
        layoutDirection = if (rtl) LAYOUT_DIRECTION_RTL else LAYOUT_DIRECTION_LTR
        textDirection = if (rtl) TEXT_DIRECTION_RTL else TEXT_DIRECTION_LTR
    }

    fun pulse() {
        val constant = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            HapticFeedbackConstants.CONTEXT_CLICK
        } else {
            HapticFeedbackConstants.KEYBOARD_TAP
        }
        performHapticFeedback(constant)
    }

    override fun dispatchTouchEvent(event: MotionEvent): Boolean = false

    override fun onTouchEvent(event: MotionEvent): Boolean = false

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        outlineProvider = object : ViewOutlineProvider() {
            override fun getOutline(view: View, outline: Outline) {
                val radius = radiusPx.coerceAtMost(h / 2f)
                outline.setRoundRect(0, 0, w, h, radius)
            }
        }
        clipToOutline = true
    }

    override fun onDraw(canvas: Canvas) {
        val widthPx = width.toFloat()
        val heightPx = height.toFloat()
        if (widthPx <= 1f || heightPx <= 1f) return
        val radius = radiusPx.coerceAtMost(heightPx / 2f)
        canvas.drawRoundRect(0f, 0f, widthPx, heightPx, radius, radius, veil)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            canvas.drawCircle(widthPx * 0.18f, heightPx * 0.35f, heightPx * 1.1f, sheen)
            canvas.drawCircle(widthPx * 0.82f, heightPx * 0.7f, heightPx * 0.9f, highlight)
        }
    }
}

private object LaniGlassBlur {
    fun apply(view: View) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        view.setLayerType(View.LAYER_TYPE_HARDWARE, null)
        view.setRenderEffect(
            RenderEffect.createBlurEffect(22f, 22f, Shader.TileMode.CLAMP),
        )
    }
}

internal object LaniNativeGlassHub {
    private val views = Collections.newSetFromMap(WeakHashMap<LaniNativeGlassView, Boolean>())

    fun track(view: LaniNativeGlassView) {
        views.add(view)
    }

    fun untrack(view: LaniNativeGlassView) {
        views.remove(view)
    }

    fun setBrightness(arguments: Any?) {
        val value = laniGlassBrightness(arguments)
        views.toList().forEach { it.setBrightness(value) }
    }

    fun setDirection(arguments: Any?) {
        val rtl = laniGlassRtl(arguments)
        views.toList().forEach { it.setDirection(rtl) }
    }

    fun haptic() {
        val target = views.firstOrNull { it.isAttachedToWindow } ?: return
        target.pulse()
    }
}

private fun laniGlassBrightness(arguments: Any?): Float {
    val raw = when (arguments) {
        is Map<*, *> -> arguments["brightness"]
        else -> arguments
    }
    val number = when (raw) {
        is Double -> raw
        is Float -> raw.toDouble()
        is Int -> raw.toDouble()
        is Long -> raw.toDouble()
        else -> 0.92
    }
    return number.toFloat().coerceIn(0f, 1f)
}

private fun laniGlassRtl(arguments: Any?): Boolean {
    if (arguments is String) {
        return arguments.equals("rtl", ignoreCase = true) || laniLocaleIsRtl(arguments)
    }
    val map = arguments as? Map<*, *> ?: return false
    val direction = map["direction"] as? String
    if (direction != null) {
        return direction.equals("rtl", ignoreCase = true)
    }
    return laniLocaleIsRtl(map["locale"] as? String)
}

private fun laniLocaleIsRtl(locale: String?): Boolean {
    val code = locale?.lowercase()?.trim().orEmpty()
    return code == "ckb" || code == "ar" || code.startsWith("ar-") || code.startsWith("ar_")
}
