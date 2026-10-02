package com.lanicenter.glass.kyantglass

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.EaseOut
import androidx.compose.animation.core.spring
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.util.fastCoerceIn
import androidx.compose.ui.util.fastRoundToInt
import androidx.compose.ui.util.lerp
import com.kyant.backdrop.Backdrop
import com.kyant.backdrop.backdrops.layerBackdrop
import com.kyant.backdrop.backdrops.rememberCombinedBackdrop
import com.kyant.backdrop.backdrops.rememberLayerBackdrop
import com.kyant.backdrop.drawBackdrop
import com.kyant.backdrop.effects.blur
import com.kyant.backdrop.effects.lens
import com.kyant.backdrop.effects.vibrancy
import com.kyant.backdrop.highlight.Highlight
import com.kyant.backdrop.shadow.InnerShadow
import com.kyant.backdrop.shadow.Shadow
import com.kyant.shapes.Capsule
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.launch
import kotlin.math.abs
import kotlin.math.sign

/**
 * Kyant LiquidBottomTabs — outer glass capsule + sliding liquid-glass jelly indicator.
 *
 * Tuned toward the catalog reference: strong refractive lens, chromatic aberration,
 * velocity squash/stretch, and press-driven scale so taps/drags look like viscous glass.
 */
@Composable
fun LiquidBottomTabs(
    selectedTabIndex: () -> Int,
    onTabSelected: (index: Int) -> Unit,
    backdrop: Backdrop,
    tabsCount: Int,
    modifier: Modifier = Modifier,
    accentColor: Color = Color(0xFF0088FF),
    isLightTheme: Boolean = true,
    content: @Composable RowScope.() -> Unit,
) {
    // Soft white frost like the reference capsule (not a dark plate).
    val containerColor =
        if (isLightTheme) {
            Color(0xFFFAFAFA).copy(0.55f)
        } else {
            Color(0xFF121212).copy(0.45f)
        }

    val tabsBackdrop = rememberLayerBackdrop()

    BoxWithConstraints(
        modifier,
        contentAlignment = Alignment.CenterStart,
    ) {
        val density = LocalDensity.current
        val tabWidth =
            with(density) {
                (constraints.maxWidth.toFloat() - 8f.dp.toPx()) / tabsCount
            }

        val offsetAnimation = remember { Animatable(0f) }
        val panelOffset by remember(density) {
            derivedStateOf {
                val fraction =
                    (offsetAnimation.value / constraints.maxWidth).fastCoerceIn(-1f, 1f)
                with(density) {
                    4f.dp.toPx() * fraction.sign * EaseOut.transform(abs(fraction))
                }
            }
        }

        val isLtr = LocalLayoutDirection.current == LayoutDirection.Ltr
        val animationScope = rememberCoroutineScope()
        var currentIndex by remember(selectedTabIndex) {
            mutableIntStateOf(selectedTabIndex())
        }

        // Larger press scale → more “jelly bulge” while moving (reference look).
        val dampedDragAnimation =
            remember(animationScope) {
                DampedDragAnimation(
                    animationScope = animationScope,
                    initialValue = selectedTabIndex().toFloat(),
                    valueRange = 0f..(tabsCount - 1).toFloat(),
                    visibilityThreshold = 0.001f,
                    initialScale = 1f,
                    pressedScale = 1.55f,
                    onDragStarted = {},
                    onDragStopped = {
                        val targetIndex =
                            targetValue.fastRoundToInt().fastCoerceIn(0, tabsCount - 1)
                        currentIndex = targetIndex
                        animateToValue(targetIndex.toFloat())
                        animationScope.launch {
                            offsetAnimation.animateTo(0f, spring(1f, 300f, 0.5f))
                        }
                    },
                    onDrag = { _, dragAmount ->
                        updateValue(
                            (
                                targetValue + dragAmount.x / tabWidth *
                                    if (isLtr) 1f else -1f
                                )
                                .fastCoerceIn(0f, (tabsCount - 1).toFloat()),
                        )
                        animationScope.launch {
                            offsetAnimation.snapTo(offsetAnimation.value + dragAmount.x)
                        }
                    },
                )
            }

        // External selection → update index only; animation LaunchedEffect owns press/jelly.
        LaunchedEffect(selectedTabIndex) {
            snapshotFlow { selectedTabIndex() }.collectLatest { index ->
                currentIndex = index
            }
        }
        LaunchedEffect(dampedDragAnimation) {
            snapshotFlow { currentIndex }
                .drop(1)
                .collectLatest { index ->
                    dampedDragAnimation.animateToValue(index.toFloat())
                    onTabSelected(index)
                }
        }

        val interactiveHighlight =
            remember(animationScope) {
                InteractiveHighlight(
                    animationScope = animationScope,
                    position = { size, _ ->
                        Offset(
                            if (isLtr) {
                                (dampedDragAnimation.value + 0.5f) * tabWidth + panelOffset
                            } else {
                                size.width -
                                    (dampedDragAnimation.value + 0.5f) * tabWidth + panelOffset
                            },
                            size.height / 2f,
                        )
                    },
                )
            }

        // Outer glass capsule.
        Row(
            Modifier
                .graphicsLayer { translationX = panelOffset }
                .drawBackdrop(
                    backdrop = backdrop,
                    shape = { Capsule() },
                    effects = {
                        vibrancy()
                        blur(10f.dp.toPx())
                        lens(28f.dp.toPx(), 28f.dp.toPx())
                    },
                    highlight = {
                        Highlight.Default.copy(alpha = 0.55f)
                    },
                    shadow = {
                        Shadow(radius = 16f.dp, alpha = 0.18f)
                    },
                    layerBlock = {
                        val progress = dampedDragAnimation.pressProgress
                        val scale = lerp(1f, 1f + 16f.dp.toPx() / size.width, progress)
                        scaleX = scale
                        scaleY = scale
                    },
                    onDrawSurface = { drawRect(containerColor) },
                )
                .then(interactiveHighlight.modifier)
                .height(64f.dp)
                .fillMaxWidth()
                .padding(4f.dp),
            verticalAlignment = Alignment.CenterVertically,
            content = content,
        )

        // Hidden accent-tinted row — feeds warped blue icons into the jelly.
        CompositionLocalProvider(
            LocalLiquidBottomTabScale provides {
                lerp(1f, 1.25f, dampedDragAnimation.pressProgress)
            },
        ) {
            Row(
                Modifier
                    .clearAndSetSemantics {}
                    .alpha(0f)
                    .layerBackdrop(tabsBackdrop)
                    .graphicsLayer { translationX = panelOffset }
                    .drawBackdrop(
                        backdrop = backdrop,
                        shape = { Capsule() },
                        effects = {
                            val progress = dampedDragAnimation.pressProgress
                            vibrancy()
                            blur(8f.dp.toPx())
                            lens(28f.dp.toPx() * progress, 28f.dp.toPx() * progress)
                        },
                        highlight = {
                            Highlight.Default.copy(
                                alpha = dampedDragAnimation.pressProgress,
                            )
                        },
                        onDrawSurface = { drawRect(containerColor) },
                    )
                    .then(interactiveHighlight.modifier)
                    .height(56f.dp)
                    .fillMaxWidth()
                    .padding(horizontal = 4f.dp)
                    .graphicsLayer(colorFilter = ColorFilter.tint(accentColor)),
                verticalAlignment = Alignment.CenterVertically,
                content = content,
            )
        }

        // ★ Sliding liquid-glass jelly indicator.
        Box(
            Modifier
                .padding(horizontal = 4f.dp)
                .graphicsLayer {
                    translationX =
                        if (isLtr) {
                            dampedDragAnimation.value * tabWidth + panelOffset
                        } else {
                            size.width -
                                (dampedDragAnimation.value + 1f) * tabWidth + panelOffset
                        }
                }
                .then(interactiveHighlight.gestureModifier)
                .then(dampedDragAnimation.modifier)
                .drawBackdrop(
                    backdrop = rememberCombinedBackdrop(backdrop, tabsBackdrop),
                    shape = { Capsule() },
                    effects = {
                        val progress = dampedDragAnimation.pressProgress
                        // Resting floor so the blob still reads as a lens when idle;
                        // press ramps into the heavy warp from the reference clip.
                        val amount = progress.coerceAtLeast(0.65f)
                        vibrancy()
                        lens(
                            22f.dp.toPx() * amount,
                            36f.dp.toPx() * amount,
                            chromaticAberration = true,
                        )
                    },
                    highlight = {
                        // Bright rim highlights = molded glass edge in the reference.
                        Highlight.Default.copy(
                            alpha = dampedDragAnimation.pressProgress.coerceAtLeast(0.7f),
                        )
                    },
                    shadow = {
                        Shadow(
                            radius = 12f.dp,
                            alpha = dampedDragAnimation.pressProgress.coerceAtLeast(0.35f),
                        )
                    },
                    innerShadow = {
                        val progress = dampedDragAnimation.pressProgress.coerceAtLeast(0.45f)
                        InnerShadow(
                            radius = 10f.dp * progress,
                            alpha = progress,
                        )
                    },
                    layerBlock = {
                        // Squash/stretch with velocity → viscous blob while sliding.
                        scaleX = dampedDragAnimation.scaleX
                        scaleY = dampedDragAnimation.scaleY
                        val velocity = dampedDragAnimation.velocity / 6f
                        scaleX /= 1f - (velocity * 0.9f).fastCoerceIn(-0.35f, 0.35f)
                        scaleY *= 1f - (velocity * 0.35f).fastCoerceIn(-0.28f, 0.28f)
                    },
                    onDrawSurface = {
                        val progress = dampedDragAnimation.pressProgress
                        // Clearer when pressed (more glass), slight frost at rest.
                        drawRect(
                            if (isLightTheme) {
                                Color.Black.copy(0.06f)
                            } else {
                                Color.White.copy(0.08f)
                            },
                            alpha = (1f - progress).coerceAtLeast(0.15f),
                        )
                        drawRect(Color.White.copy(alpha = 0.12f * progress.coerceAtLeast(0.4f)))
                        drawRect(Color.Black.copy(alpha = 0.025f * progress))
                    },
                )
                .height(56f.dp)
                .fillMaxWidth(1f / tabsCount),
        )
    }
}
