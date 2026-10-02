package com.kyant.backdrop.catalog

import androidx.compose.runtime.MutableState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.painter.Painter

val LocalCustomWallpaper =
    staticCompositionLocalOf<MutableState<Painter?>> { mutableStateOf(null) }
