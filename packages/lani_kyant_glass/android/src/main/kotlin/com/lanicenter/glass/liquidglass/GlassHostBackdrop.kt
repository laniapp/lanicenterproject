package com.lanicenter.glass.liquidglass

import androidx.compose.runtime.Composable
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import com.kyant.backdrop.backdrops.LayerBackdrop
import com.kyant.backdrop.backdrops.rememberLayerBackdrop

/**
 * LiquidGlassApp-style colorful wallpaper baked into PlatformView hosts so
 * Kyant lens/jelly has real structure to refract (never samples Flutter HC).
 */
fun DrawScope.drawLiquidGlassWallpaper() {
    drawRect(
        Brush.linearGradient(
            colors =
                listOf(
                    Color(0xFF0EA5E9),
                    Color(0xFF6366F1),
                    Color(0xFF22D3EE),
                    Color(0xFF1E3A8A),
                ),
            start = Offset.Zero,
            end = Offset(size.width, size.height),
        ),
    )
    drawCircle(
        color = Color(0xFF67E8F9).copy(alpha = 0.55f),
        radius = size.minDimension * 0.55f,
        center = Offset(size.width * 0.18f, size.height * 0.35f),
    )
    drawCircle(
        color = Color(0xFF3B82F6).copy(alpha = 0.5f),
        radius = size.minDimension * 0.7f,
        center = Offset(size.width * 0.85f, size.height * 0.7f),
    )
    drawCircle(
        color = Color(0xFFA5F3FC).copy(alpha = 0.35f),
        radius = size.minDimension * 0.4f,
        center = Offset(size.width * 0.55f, size.height * 0.15f),
    )
}

@Composable
fun rememberGlassWallpaperBackdrop(): LayerBackdrop =
    rememberLayerBackdrop {
        drawLiquidGlassWallpaper()
        drawContent()
    }
