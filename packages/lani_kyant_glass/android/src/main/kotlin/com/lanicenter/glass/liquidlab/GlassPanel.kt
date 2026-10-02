package com.lanicenter.glass.liquidlab

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.kyant.backdrop.Backdrop
import com.kyant.backdrop.drawBackdrop
import com.kyant.backdrop.effects.blur
import com.kyant.backdrop.effects.lens
import com.kyant.backdrop.effects.vibrancy
import com.kyant.backdrop.highlight.Highlight
import com.kyant.backdrop.shadow.Shadow

@Composable
fun GlassPanel(
    backdrop: Backdrop,
    params: LiquidLabParams,
    modifier: Modifier = Modifier,
    corner: Dp = 28.dp,
    surfaceAlpha: Float = 0.45f,
    content: @Composable BoxScope.() -> Unit,
) {
    val density = LocalDensity.current
    Box(
        modifier
            .drawBackdrop(
                backdrop = backdrop,
                shape = { RoundedCornerShape(corner) },
                effects = {
                    vibrancy()
                    blur(params.blurPx.coerceAtLeast(1f))
                    val h = with(density) { params.refractionHeightDp.dp.toPx() }
                    val a = with(density) { params.refractionAmountDp.dp.toPx() }
                    lens(h * 0.7f, a * 0.7f, chromaticAberration = params.chromaticEnabled())
                },
                highlight = { Highlight.Default.copy(alpha = 0.5f) },
                shadow = { Shadow(radius = 24.dp, alpha = 0.2f) },
                onDrawSurface = {
                    drawRect(Color.White.copy(alpha = surfaceAlpha))
                    if (params.noise > 0.001f) {
                        drawRect(Color.Black.copy(alpha = 0.03f * params.noise))
                    }
                },
            )
            .padding(16.dp),
        content = content,
    )
}
