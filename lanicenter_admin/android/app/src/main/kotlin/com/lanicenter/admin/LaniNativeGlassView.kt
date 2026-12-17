package com.lanicenter.admin

import android.content.Context
import android.graphics.Color
import android.graphics.Outline
import android.graphics.RenderEffect
import android.graphics.Shader
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.text.Editable
import android.text.TextWatcher
import android.util.TypedValue
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.KeyEvent
import android.view.View
import android.view.ViewOutlineProvider
import android.view.inputmethod.EditorInfo
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.lang.ref.WeakReference
import java.util.Locale

/**
 * Real Android view for the OPS search bar.
 * RenderEffect blur is applied to the light plate on API 31+. The field sits
 * above that plate so the typed text stays sharp.
 */
class LaniNativeGlassFactory(
    messenger: BinaryMessenger,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    private val views = LinkedHashMap<Int, LaniNativeGlassPlatformView>()
    private val channel = MethodChannel(messenger, "lani/native_glass")

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "setBrightness" -> {
                    val value = (call.arguments as? Number)?.toFloat() ?: 1f
                    views.values.forEach { it.setBrightness(value) }
                    result.success(null)
                }
                "setDirection" -> {
                    val raw = call.arguments as? String ?: "ltr"
                    views.values.forEach { it.setDirection(raw) }
                    result.success(null)
                }
                "setText" -> {
                    val text = call.arguments as? String ?: ""
                    views.values.forEach { it.setText(text) }
                    result.success(null)
                }
                "setHint" -> {
                    val text = call.arguments as? String ?: ""
                    views.values.forEach { it.setHint(text) }
                    result.success(null)
                }
                "haptic" -> {
                    val target = views.values.lastOrNull()
                    target?.playHaptic()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val params = args as? Map<*, *>
        val view = LaniNativeGlassPlatformView(context, viewId, params, this)
        views[viewId] = view
        return view
    }

    fun forget(viewId: Int) {
        views.remove(viewId)
    }

    fun emit(viewId: Int, text: String, submitted: Boolean) {
        channel.invokeMethod(
            if (submitted) "onSubmitted" else "onChanged",
            mapOf("viewId" to viewId, "text" to text),
        )
    }
}

class LaniNativeGlassPlatformView(
    context: Context,
    private val viewId: Int,
    params: Map<*, *>?,
    factory: LaniNativeGlassFactory,
) : PlatformView {
    private val hub = WeakReference(factory)
    private val root = FrameLayout(context)
    private val plate = LaniGlassPlate(context)
    private val row = LinearLayout(context)
    private val field = EditText(context)
    private var suppress = false

    private val capsule = object : ViewOutlineProvider() {
        override fun getOutline(view: View, outline: Outline) {
            val w = view.width
            val h = view.height
            if (w <= 0 || h <= 0) return
            outline.setRoundRect(0, 0, w, h, h / 2f)
        }
    }

    private val watcher = object : TextWatcher {
        override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) = Unit

        override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) = Unit

        override fun afterTextChanged(s: Editable?) {
            if (suppress) return
            hub.get()?.emit(viewId, s?.toString().orEmpty(), false)
        }
    }

    init {
        val density = context.resources.displayMetrics.density
        root.setBackgroundColor(Color.TRANSPARENT)
        root.clipToOutline = true
        root.outlineProvider = capsule
        root.isHapticFeedbackEnabled = true
        plate.clipToOutline = true
        plate.outlineProvider = capsule
        root.addView(
            plate,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT,
            ),
        )

        row.orientation = LinearLayout.HORIZONTAL
        row.gravity = Gravity.CENTER_VERTICAL
        val pad = (12 * density).toInt()
        row.setPadding(pad, 0, pad, 0)
        val icon = ImageView(context)
        icon.setImageResource(android.R.drawable.ic_menu_search)
        icon.imageTintList = android.content.res.ColorStateList.valueOf(Color.rgb(0xE1, 0x1D, 0x48))
        icon.importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
        val iconSize = (18 * density).toInt()
        row.addView(icon, LinearLayout.LayoutParams(iconSize, iconSize))

        field.setSingleLine(true)
        field.setHorizontallyScrolling(true)
        field.background = ColorDrawable(Color.argb(0x66, 255, 255, 255))
        field.setTextColor(Color.rgb(0x1C, 0x19, 0x17))
        field.setHintTextColor(Color.rgb(0x57, 0x53, 0x4E))
        field.setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
        field.gravity = Gravity.CENTER_VERTICAL
        field.includeFontPadding = false
        field.imeOptions = EditorInfo.IME_ACTION_SEARCH
        field.inputType = android.text.InputType.TYPE_CLASS_TEXT
        field.setPadding((4 * density).toInt(), 0, 0, 0)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val cursor = GradientDrawable()
            cursor.setColor(Color.rgb(0xE1, 0x1D, 0x48))
            cursor.setSize((2 * density).toInt().coerceAtLeast(2), (20 * density).toInt())
            field.textCursorDrawable = cursor
        }
        field.setOnEditorActionListener { _, actionId, event ->
            val enter = event != null &&
                event.keyCode == KeyEvent.KEYCODE_ENTER &&
                event.action == KeyEvent.ACTION_DOWN
            if (actionId == EditorInfo.IME_ACTION_SEARCH || enter) {
                hub.get()?.emit(viewId, field.text?.toString().orEmpty(), true)
                true
            } else {
                false
            }
        }
        val fieldParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.MATCH_PARENT, 1f)
        fieldParams.marginStart = (8 * density).toInt()
        row.addView(field, fieldParams)
        root.addView(
            row,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT,
            ),
        )
        root.addOnLayoutChangeListener { _, _, _, _, _, _, _, _, _ ->
            root.invalidateOutline()
            plate.invalidateOutline()
        }

        setHint(stringArg(params, "hint"))
        setText(stringArg(params, "text"))
        setDirection(stringArg(params, "locale", "ltr"))
        setBrightness(floatArg(params, "brightness", 1f))
        field.addTextChangedListener(watcher)
    }

    override fun getView(): View = root

    override fun dispose() {
        field.removeTextChangedListener(watcher)
        hub.get()?.forget(viewId)
        hub.clear()
    }

    fun setBrightness(value: Float) {
        val level = value.coerceIn(0f, 1f)
        plate.level = level
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val radius = 14f + (8f * (1f - level))
            plate.setRenderEffect(
                RenderEffect.createBlurEffect(radius, radius, Shader.TileMode.CLAMP),
            )
        }
    }

    fun setDirection(raw: String) {
        val token = raw.trim().lowercase(Locale.US)
        val rtl = token == "rtl" || token == "ckb" || token == "ar" || token == "bad" || token == "ku"
        val dir = if (rtl) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR
        root.layoutDirection = dir
        row.layoutDirection = dir
        field.layoutDirection = dir
        field.textDirection = if (rtl) View.TEXT_DIRECTION_RTL else View.TEXT_DIRECTION_LTR
        field.textAlignment = View.TEXT_ALIGNMENT_VIEW_START
    }

    fun setText(text: String) {
        if (field.text?.toString() == text) return
        suppress = true
        field.setText(text)
        field.setSelection(field.text?.length ?: 0)
        suppress = false
    }

    fun setHint(hint: String) {
        field.hint = hint
        field.contentDescription = hint
    }

    fun playHaptic() {
        root.isHapticFeedbackEnabled = true
        root.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
    }
}

/** Light plate. A faint rose glow is blurred on API 31+; the fill stays lighter than the page. */
private class LaniGlassPlate(context: Context) : View(context) {
    var level: Float = 1f
        set(value) {
            field = value
            invalidate()
        }

    private val fill = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG)
    private val glow = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG)

    override fun onDraw(canvas: android.graphics.Canvas) {
        val w = width.toFloat()
        val h = height.toFloat()
        if (w <= 0f || h <= 0f) return
        fill.color = Color.rgb(255, 247, 248)
        canvas.drawRect(0f, 0f, w, h, fill)
        val roseAlpha = (28 + (36 * (1f - level))).toInt().coerceIn(16, 72)
        glow.color = Color.argb(roseAlpha, 0xE1, 0x1D, 0x48)
        canvas.drawCircle(w * 0.14f, h * 0.2f, h * 1.5f, glow)
        val whiteAlpha = (48 + (40 * level)).toInt().coerceIn(32, 96)
        glow.color = Color.argb(whiteAlpha, 255, 255, 255)
        canvas.drawCircle(w * 0.84f, h * 0.85f, h, glow)
    }
}

private fun stringArg(map: Map<*, *>?, key: String, fallback: String = ""): String {
    val value = map?.get(key)
    return if (value is String) value else fallback
}

private fun floatArg(map: Map<*, *>?, key: String, fallback: Float): Float {
    val value = map?.get(key)
    return if (value is Number) value.toFloat() else fallback
}
