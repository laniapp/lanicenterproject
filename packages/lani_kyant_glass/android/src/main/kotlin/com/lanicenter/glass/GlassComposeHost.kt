package com.lanicenter.glass

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.view.View
import android.widget.FrameLayout
import androidx.activity.ComponentActivity
import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.ComposeView
import androidx.compose.ui.platform.ViewCompositionStrategy
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.setViewTreeLifecycleOwner
import androidx.savedstate.SavedStateRegistryOwner
import androidx.savedstate.setViewTreeSavedStateRegistryOwner

/**
 * Holder so PlatformView factories can use the Activity from [ActivityAware]
 * even when Flutter passes a non-Activity context into [PlatformViewFactory.create].
 */
object GlassActivityHolder {
    @Volatile
    var activity: Activity? = null
}

/**
 * Resolve a [ComponentActivity] for Compose ViewTree owners.
 * Prefer [GlassActivityHolder], then unwrap [Context].
 */
fun resolveGlassActivity(context: Context): ComponentActivity? {
    GlassActivityHolder.activity?.let { act ->
        if (act is ComponentActivity) return act
    }
    var ctx: Context? = context
    while (ctx is ContextWrapper) {
        if (ctx is ComponentActivity) return ctx
        ctx = ctx.baseContext
    }
    return null
}

/**
 * FrameLayout host that reliably wires Compose lifecycle for Flutter Hybrid
 * Composition PlatformViews (FlutterActivity / FlutterFragmentActivity).
 */
class GlassComposeHost(
    context: Context,
) : FrameLayout(context) {
    val composeView: ComposeView =
        ComposeView(context).apply {
            // Detach-based disposal — does not require ViewTreeLifecycleOwner
            // at construction time (Flutter often measures before attach).
            setViewCompositionStrategy(ViewCompositionStrategy.DisposeOnDetachedFromWindow)
            setBackgroundColor(android.graphics.Color.TRANSPARENT)
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
            // SOFTWARE avoids Honor RenderThread prepareTree stack-overflow when
            // Kyant Compose sits inside Flutter Hybrid Composition PlatformViews.
            setLayerType(View.LAYER_TYPE_SOFTWARE, null)
        }

    init {
        addView(
            composeView,
            LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT),
        )
        clipChildren = true
        clipToPadding = true
        importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
        wireLifecycleOwners()
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        wireLifecycleOwners()
    }

    fun wireLifecycleOwners() {
        val owner = resolveGlassActivity(context) ?: return
        setViewTreeLifecycleOwner(owner)
        setViewTreeSavedStateRegistryOwner(owner)
        composeView.setViewTreeLifecycleOwner(owner)
        composeView.setViewTreeSavedStateRegistryOwner(owner)
    }

    fun setContent(content: @Composable () -> Unit) {
        wireLifecycleOwners()
        composeView.setContent(content)
    }

    fun dispose() {
        composeView.disposeComposition()
    }
}

/** Convenience when the Activity implements both owner interfaces. */
fun View.bindGlassOwners(owner: LifecycleOwner) {
    setViewTreeLifecycleOwner(owner)
    if (owner is SavedStateRegistryOwner) {
        setViewTreeSavedStateRegistryOwner(owner)
    }
}
