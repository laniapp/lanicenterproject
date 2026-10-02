package com.lanicenter.app.liquidglass

import android.content.Context
import android.view.View
import androidx.compose.ui.platform.ComposeView
import androidx.compose.ui.platform.ViewCompositionStrategy
import androidx.core.content.ContextCompat
import androidx.lifecycle.setViewTreeLifecycleOwner
import androidx.savedstate.setViewTreeSavedStateRegistryOwner
import com.lanicenter.app.R
import com.lanicenter.app.kyantglass.LaniKyantTabBar
import com.lanicenter.app.kyantglass.LaniTabItem
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

/**
 * Hosts Kyant [LaniKyantTabBar] (Compose) — sliding liquid-glass indicator.
 *
 * Backdrop is isolated inside Compose (canvas fill + layerBackdrop). Never
 * samples the Flutter Hybrid Composition surface.
 */
class LiquidGlassTabBarPlatformView(
    context: Context,
    viewId: Int,
    creationParams: Map<*, *>?,
    messenger: BinaryMessenger,
) : PlatformView {
    private val channel =
        MethodChannel(
            messenger,
            "com.lanicenter.app/android_liquid_tab_$viewId",
        )
    private var suppressCallback = false
    private var selectedIndex = 0
    private var accent = 0xFF0088FF.toInt()
    private var canvasArgb = 0xFFF2F4F7.toInt()
    private var isLight = true
    private var isRtl = false
    private var items: List<LaniTabItem> = emptyList()

    private val composeView =
        ComposeView(context).apply {
            setViewCompositionStrategy(
                ViewCompositionStrategy.DisposeOnViewTreeLifecycleDestroyed,
            )
            setBackgroundColor(android.graphics.Color.TRANSPARENT)
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
        }

    init {
        val activity = context.findActivity()
        if (activity != null) {
            composeView.setViewTreeLifecycleOwner(activity)
            composeView.setViewTreeSavedStateRegistryOwner(activity)
        }

        applyParams(creationParams)
        bindContent()

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "update" -> {
                    @Suppress("UNCHECKED_CAST")
                    applyParams(call.arguments as? Map<*, *>)
                    bindContent()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun bindContent() {
        val tabs = items
        val sel = selectedIndex
        val acc = accent
        val canvas = canvasArgb
        val light = isLight
        val rtl = isRtl
        composeView.setContent {
            val direction =
                if (rtl) {
                    androidx.compose.ui.unit.LayoutDirection.Rtl
                } else {
                    androidx.compose.ui.unit.LayoutDirection.Ltr
                }
            androidx.compose.runtime.CompositionLocalProvider(
                androidx.compose.ui.platform.LocalLayoutDirection provides direction,
            ) {
                LaniKyantTabBar(
                    tabs = tabs,
                    selectedIndex = sel,
                    accentArgb = acc,
                    canvasArgb = canvas,
                    isLight = light,
                    onSelect = { index ->
                        if (!suppressCallback) {
                            channel.invokeMethod("onSelect", mapOf("index" to index))
                        }
                    },
                )
            }
        }
    }

    private fun applyParams(params: Map<*, *>?) {
        if (params == null) return
        val labels =
            (params["labels"] as? List<*>)?.map { it?.toString().orEmpty() }
                ?: listOf("Home", "Categories", "Deals", "Cart", "Profile")
        val iconKeys =
            (params["icons"] as? List<*>)?.map { it?.toString().orEmpty() }
                ?: listOf("home", "grid", "deals", "cart", "profile")
        val badges =
            (params["badges"] as? List<*>)?.map {
                (it as? Number)?.toInt() ?: 0
            } ?: List(labels.size) { 0 }
        selectedIndex = (params["selectedIndex"] as? Number)?.toInt() ?: 0
        accent = (params["accent"] as? Number)?.toInt() ?: 0xFF0088FF.toInt()
        canvasArgb = (params["canvas"] as? Number)?.toInt() ?: 0xFFF2F4F7.toInt()
        isLight = (params["isLight"] as? Boolean) ?: true
        isRtl = (params["isRtl"] as? Boolean) ?: false

        suppressCallback = true
        items =
            labels.mapIndexed { i, title ->
                val key = iconKeys.getOrElse(i) { "home" }
                val badge = badges.getOrElse(i) { 0 }
                LaniTabItem(
                    label = title,
                    icon = drawableFor(key),
                    badge = badge,
                )
            }
        selectedIndex =
            selectedIndex.coerceIn(0, (items.size - 1).coerceAtLeast(0))
        suppressCallback = false
    }

    private fun drawableFor(key: String) =
        requireNotNull(
            ContextCompat.getDrawable(
                composeView.context,
                when (key) {
                    "grid" -> R.drawable.lg_ic_grid
                    "deals" -> R.drawable.lg_ic_deals
                    "cart" -> R.drawable.lg_ic_cart
                    "profile" -> R.drawable.lg_ic_profile
                    "play" -> R.drawable.lg_ic_play
                    "plus" -> R.drawable.lg_ic_plus
                    "heart" -> R.drawable.lg_ic_heart
                    else -> R.drawable.lg_ic_home
                },
            ),
        )

    override fun getView(): View = composeView

    override fun dispose() {
        channel.setMethodCallHandler(null)
        composeView.disposeComposition()
    }
}

class LiquidGlassTabBarFactory(
    private val messenger: BinaryMessenger,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        @Suppress("UNCHECKED_CAST")
        val params = args as? Map<*, *>
        return LiquidGlassTabBarPlatformView(context, viewId, params, messenger)
    }
}

private fun Context.findActivity(): androidx.activity.ComponentActivity? {
    var ctx: Context? = this
    while (ctx is android.content.ContextWrapper) {
        if (ctx is androidx.activity.ComponentActivity) return ctx
        ctx = ctx.baseContext
    }
    return null
}
