package com.lanicenter.glass.liquidlab

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.unit.dp

/** Live glass parameters shared by every Lab component. */
class LiquidLabParams {
    var blurPx by mutableFloatStateOf(8f)
    var refractionHeightDp by mutableFloatStateOf(16f)
    var refractionAmountDp by mutableFloatStateOf(28f)
    var chromatic by mutableFloatStateOf(1f) // 0 = off, 1 = on (scaled)
    var noise by mutableFloatStateOf(0.08f)
    var wallpaperIndex by mutableIntStateOf(0)

    fun refractionHeightPx(density: androidx.compose.ui.unit.Density): Float =
        with(density) { refractionHeightDp.dp.toPx() }

    fun refractionAmountPx(density: androidx.compose.ui.unit.Density): Float =
        with(density) { refractionAmountDp.dp.toPx() }

    fun chromaticEnabled(): Boolean = chromatic >= 0.5f
}
