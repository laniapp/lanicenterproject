package com.kyant.backdrop.catalog

import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.unit.dp
import com.kyant.backdrop.BackdropEffectScope
import com.kyant.backdrop.effects.blur
import com.kyant.backdrop.effects.colorControls
import com.kyant.backdrop.effects.lens
import com.kyant.backdrop.effects.vibrancy

@Stable
class LiquidGlassSettingsState(
    blurRadiusDp: Float = 2f,
    refractionHeightScale: Float = 1f,
    refractionAmountScale: Float = 1f,
    chromaticAberration: Float = 0.35f,
    noise: Float = 0.08f,
) {
    var blurRadiusDp by mutableFloatStateOf(blurRadiusDp)
    var refractionHeightScale by mutableFloatStateOf(refractionHeightScale)
    var refractionAmountScale by mutableFloatStateOf(refractionAmountScale)
    var chromaticAberration by mutableFloatStateOf(chromaticAberration)
    var noise by mutableFloatStateOf(noise)

    fun reset() {
        blurRadiusDp = 2f
        refractionHeightScale = 1f
        refractionAmountScale = 1f
        chromaticAberration = 0.35f
        noise = 0.08f
    }
}

val LocalLiquidGlassSettings =
    staticCompositionLocalOf { LiquidGlassSettingsState() }

fun BackdropEffectScope.applyLiquidGlass(
    settings: LiquidGlassSettingsState,
    baseBlurDp: Float = settings.blurRadiusDp,
    baseRefractionHeightDp: Float = 12f,
    baseRefractionAmountDp: Float = 24f,
    depthEffect: Boolean = false,
    useVibrancy: Boolean = true,
) {
    if (useVibrancy) {
        vibrancy()
    }
    if (settings.noise > 0f) {
        colorControls(
            brightness = settings.noise * 0.03f,
            contrast = 1f + settings.noise * 0.22f,
            saturation = 1f + settings.noise * 0.12f,
        )
    }
    blur(baseBlurDp.dp.toPx().coerceAtLeast(0f))
    lens(
        refractionHeight = (baseRefractionHeightDp * settings.refractionHeightScale).dp.toPx(),
        refractionAmount = (baseRefractionAmountDp * settings.refractionAmountScale).dp.toPx(),
        depthEffect = depthEffect,
        chromaticAberration = settings.chromaticAberration > 0.01f,
    )
}

fun DrawScope.drawLiquidGlassNoise(settings: LiquidGlassSettingsState) {
    if (settings.noise <= 0f) return
    drawRect(Color.White.copy(alpha = settings.noise * 0.07f))
    drawRect(Color.Black.copy(alpha = settings.noise * 0.04f))
}

@Composable
fun rememberLiquidGlassSettings(): LiquidGlassSettingsState = LocalLiquidGlassSettings.current
