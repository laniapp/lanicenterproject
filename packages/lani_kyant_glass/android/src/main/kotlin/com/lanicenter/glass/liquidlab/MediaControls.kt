package com.lanicenter.glass.liquidlab

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.kyant.backdrop.Backdrop
import com.kyant.backdrop.drawBackdrop
import com.kyant.backdrop.effects.blur
import com.kyant.backdrop.effects.lens
import com.kyant.backdrop.effects.vibrancy
import com.kyant.backdrop.highlight.Highlight
import com.kyant.backdrop.shadow.Shadow

@Composable
fun MediaControls(
    backdrop: Backdrop,
    params: LiquidLabParams,
    modifier: Modifier = Modifier,
    onRewind: () -> Unit = {},
    onPlay: () -> Unit = {},
    onForward: () -> Unit = {},
) {
    Row(
        modifier,
        horizontalArrangement = Arrangement.spacedBy(16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        GlassCircleButton(
            backdrop = backdrop,
            params = params,
            size = 56.dp,
            tint = Color(0xFF7F1D1D).copy(alpha = 0.35f),
            onClick = onRewind,
            label = "−10",
        )
        GlassCircleButton(
            backdrop = backdrop,
            params = params,
            size = 72.dp,
            tint = Color.Unspecified,
            onClick = onPlay,
            label = "▶",
        )
        GlassCircleButton(
            backdrop = backdrop,
            params = params,
            size = 56.dp,
            tint = Color(0xFF1E3A5F).copy(alpha = 0.3f),
            onClick = onForward,
            label = "+10",
        )
    }
}

@Composable
fun GlassCircleButton(
    backdrop: Backdrop,
    params: LiquidLabParams,
    size: Dp,
    onClick: () -> Unit,
    label: String,
    tint: Color = Color.Unspecified,
) {
    val density = LocalDensity.current
    Box(
        Modifier
            .size(size)
            .drawBackdrop(
                backdrop = backdrop,
                shape = { CircleShape },
                effects = {
                    vibrancy()
                    blur(params.blurPx.coerceAtLeast(1f))
                    val h = with(density) { params.refractionHeightDp.dp.toPx() }
                    val a = with(density) { params.refractionAmountDp.dp.toPx() }
                    lens(h, a, chromaticAberration = params.chromaticEnabled())
                },
                highlight = { Highlight.Default.copy(alpha = 0.65f) },
                shadow = { Shadow(radius = 12.dp, alpha = 0.18f) },
                onDrawSurface = {
                    if (tint != Color.Unspecified) {
                        drawRect(tint)
                    } else {
                        drawRect(Color.White.copy(alpha = 0.28f))
                    }
                },
            )
            .clickable(role = Role.Button, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        BasicText(
            text = label,
            style =
                TextStyle(
                    color = Color.White,
                    fontSize = if (size >= 70.dp) 22.sp else 13.sp,
                    fontWeight = FontWeight.SemiBold,
                ),
        )
    }
}
