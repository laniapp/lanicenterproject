package com.lanicenter.buyer.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp

/** Ocean tokens matching Flutter [LaniOcean] / lani_design — same Buyer brand. */
object LaniColors {
    val primary = Color(0xFF2563EB)
    val primaryDeep = Color(0xFF1D4ED8)
    val primaryPressed = Color(0xFF1E40AF)
    val primarySoft = Color(0xFFEFF6FF)
    val primarySoft2 = Color(0xFFDBEAFE)
    val onPrimary = Color(0xFFFFFFFF)
    val ink = Color(0xFF000000)
    val ink2 = Color(0xFF3C3C43)
    val muted = Color(0x993C3C43)
    val line = Color(0x4A3C3C43)
    val canvas = Color(0xFFF2F2F7)
    val surface = Color(0xFFFFFFFF)
    val danger = Color(0xFFDC2626)
    val success = Color(0xFF059669)

    @Deprecated("Use primary", ReplaceWith("primary"))
    val Ocean = primary

    @Deprecated("Use primarySoft", ReplaceWith("primarySoft"))
    val OceanSoft = primarySoft
}

private val LaniColorScheme =
    lightColorScheme(
        primary = LaniColors.primary,
        onPrimary = LaniColors.onPrimary,
        secondary = LaniColors.primaryDeep,
        background = LaniColors.canvas,
        surface = LaniColors.surface,
        onBackground = LaniColors.ink,
        onSurface = LaniColors.ink,
        error = LaniColors.danger,
    )

private val LaniTypography =
    Typography(
        titleLarge = TextStyle(fontWeight = FontWeight.Bold, fontSize = 22.sp, color = LaniColors.ink),
        titleMedium = TextStyle(fontWeight = FontWeight.SemiBold, fontSize = 17.sp, color = LaniColors.ink),
        bodyLarge = TextStyle(fontWeight = FontWeight.Normal, fontSize = 16.sp, color = LaniColors.ink),
        bodyMedium = TextStyle(fontWeight = FontWeight.Normal, fontSize = 14.sp, color = LaniColors.ink2),
        labelLarge = TextStyle(fontWeight = FontWeight.SemiBold, fontSize = 15.sp, color = LaniColors.ink),
    )

@Composable
fun LaniBuyerTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = LaniColorScheme,
        typography = LaniTypography,
        content = content,
    )
}
