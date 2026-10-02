package com.lanicenter.glass.liquidglass

import android.app.Activity
import android.content.Context
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.ComposeView
import androidx.compose.ui.platform.ViewCompositionStrategy
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.setViewTreeLifecycleOwner
import androidx.savedstate.setViewTreeSavedStateRegistryOwner
import com.kyant.backdrop.backdrops.layerBackdrop
import com.lanicenter.glass.liquidlab.LiquidButton
import com.lanicenter.glass.liquidlab.LiquidLabParams
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * LiquidGlassApp [LiquidButton] as Activity decor overlays (sibling of FlutterView).
 * Avoids Hybrid Composition PlatformViews that crash Honor RenderThread.
 */
class GlassButtonOverlayController(
    messenger: BinaryMessenger,
) {
    private val channel = MethodChannel(messenger, "com.lanicenter.glass/button_overlay")
    private var activity: Activity? = null
    private var root: PassThroughFrameLayout? = null
    private val views = LinkedHashMap<String, FrameLayout>()

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "upsert" -> {
                    val args = call.arguments as? Map<*, *>
                    val id = args?.get("id")?.toString()
                    if (id.isNullOrBlank()) {
                        result.error("bad_args", "id required", null)
                        return@setMethodCallHandler
                    }
                    upsert(id, args)
                    result.success(null)
                }
                "remove" -> {
                    val id = (call.arguments as? Map<*, *>)?.get("id")?.toString()
                    if (id != null) remove(id)
                    result.success(null)
                }
                "clear" -> {
                    clearAll()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun attach(activity: Activity) {
        this.activity = activity
    }

    fun detach() {
        clearAll()
        activity = null
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        clearAll()
        activity = null
    }

    private fun ensureRoot(): PassThroughFrameLayout? {
        val act = activity ?: return null
        root?.let { return it }
        val content = act.findViewById<ViewGroup>(android.R.id.content) ?: return null
        val frame = PassThroughFrameLayout(act)
        if (act is ComponentActivity) {
            frame.setViewTreeLifecycleOwner(act)
            frame.setViewTreeSavedStateRegistryOwner(act)
        }
        content.addView(
            frame,
            FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            ),
        )
        root = frame
        return frame
    }

    private fun upsert(id: String, args: Map<*, *>) {
        val act = activity ?: return
        val density = act.resources.displayMetrics.density
        val left = ((args["left"] as? Number)?.toFloat() ?: 0f) * density
        val top = ((args["top"] as? Number)?.toFloat() ?: 0f) * density
        val width = ((args["width"] as? Number)?.toFloat() ?: 120f) * density
        val height = ((args["height"] as? Number)?.toFloat() ?: 48f) * density
        val label = args["label"]?.toString() ?: "Button"
        val variant = args["variant"]?.toString() ?: "tinted"
        val tintArgb = (args["tint"] as? Number)?.toInt()

        val parent = ensureRoot() ?: return
        val existing = views[id]
        val host =
            existing ?: FrameLayout(act).also { h ->
                if (act is ComponentActivity) {
                    h.setViewTreeLifecycleOwner(act)
                    h.setViewTreeSavedStateRegistryOwner(act)
                }
                parent.addView(h)
                views[id] = h
            }

        val lp =
            (host.layoutParams as? FrameLayout.LayoutParams)
                ?: FrameLayout.LayoutParams(width.toInt(), height.toInt())
        lp.width = width.toInt().coerceAtLeast(1)
        lp.height = height.toInt().coerceAtLeast(1)
        lp.leftMargin = left.toInt()
        lp.topMargin = top.toInt()
        host.layoutParams = lp

        val cv =
            (host.getChildAt(0) as? ComposeView) ?: ComposeView(act).also { v ->
                v.setViewCompositionStrategy(ViewCompositionStrategy.DisposeOnDetachedFromWindow)
                v.setBackgroundColor(android.graphics.Color.TRANSPARENT)
                if (act is ComponentActivity) {
                    v.setViewTreeLifecycleOwner(act)
                    v.setViewTreeSavedStateRegistryOwner(act)
                }
                host.addView(
                    v,
                    FrameLayout.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT,
                        ViewGroup.LayoutParams.MATCH_PARENT,
                    ),
                )
            }

        cv.setContent {
            val params = remember { LiquidLabParams() }
            val backdrop = rememberGlassWallpaperBackdrop()
            val surface =
                when (variant) {
                    "surface" -> Color.White.copy(alpha = 0.35f)
                    "clear" -> Color.Unspecified
                    else -> Color.Unspecified
                }
            val tint =
                when (variant) {
                    "tinted" -> Color(tintArgb ?: 0xFF0088FF.toInt())
                    else -> Color.Unspecified
                }
            val labelColor =
                when (variant) {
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
                    onClick = { channel.invokeMethod("onClick", mapOf("id" to id)) },
                    backdrop = backdrop,
                    params = params,
                    tint = tint,
                    surfaceColor = surface,
                    modifier = Modifier.padding(horizontal = 2.dp),
                ) {
                    BasicText(
                        label,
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

    private fun remove(id: String) {
        val host = views.remove(id) ?: return
        (host.getChildAt(0) as? ComposeView)?.disposeComposition()
        (host.parent as? ViewGroup)?.removeView(host)
        if (views.isEmpty()) {
            val r = root
            (r?.parent as? ViewGroup)?.removeView(r)
            root = null
        }
    }

    private fun clearAll() {
        val ids = views.keys.toList()
        ids.forEach { remove(it) }
    }
}

/** Full-screen host that only consumes touches on child button hosts. */
private class PassThroughFrameLayout(
    context: Context,
) : FrameLayout(context) {
    init {
        isClickable = false
        isFocusable = false
        importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
    }

    override fun onInterceptTouchEvent(ev: MotionEvent): Boolean = false

    override fun dispatchTouchEvent(ev: MotionEvent): Boolean {
        for (i in childCount - 1 downTo 0) {
            val child = getChildAt(i)
            if (child.visibility != View.VISIBLE) continue
            if (ev.x >= child.left &&
                ev.x < child.right &&
                ev.y >= child.top &&
                ev.y < child.bottom
            ) {
                return super.dispatchTouchEvent(ev)
            }
        }
        return false
    }
}
