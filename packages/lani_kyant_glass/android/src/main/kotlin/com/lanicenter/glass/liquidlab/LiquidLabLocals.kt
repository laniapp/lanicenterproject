package com.lanicenter.glass.liquidlab

import androidx.compose.runtime.staticCompositionLocalOf
import com.kyant.backdrop.Backdrop

val LocalLiquidLabParams =
    staticCompositionLocalOf<LiquidLabParams> {
        error("LocalLiquidLabParams not provided")
    }

val LocalLabBackdrop =
    staticCompositionLocalOf<Backdrop> {
        error("LocalLabBackdrop not provided")
    }
