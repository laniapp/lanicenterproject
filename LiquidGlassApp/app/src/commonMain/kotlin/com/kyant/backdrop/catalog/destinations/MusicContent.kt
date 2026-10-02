package com.kyant.backdrop.catalog.destinations

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.kyant.backdrop.catalog.BackdropDemoScaffold
import com.kyant.backdrop.catalog.LocalLiquidGlassSettings
import com.kyant.backdrop.catalog.applyLiquidGlass
import com.kyant.backdrop.catalog.drawLiquidGlassNoise
import com.kyant.backdrop.drawBackdrop
import com.kyant.backdrop.effects.blur
import com.kyant.backdrop.effects.lens
import com.kyant.backdrop.highlight.Highlight
import com.kyant.shapes.Capsule

@Composable
fun MusicContent() {
    val glass = LocalLiquidGlassSettings.current
    val items =
        remember {
            listOf(
                "Search",
                "Home",
                "New",
                "Radio",
                "Recently Added",
                "Artists",
                "Albums",
                "Favourite Songs",
            )
        }
    val albums =
        remember {
            listOf(
                Color(0xFF7C3AED),
                Color(0xFF06B6D4),
                Color(0xFFEC4899),
                Color(0xFF22C55E),
                Color(0xFFF59E0B),
                Color(0xFF3B82F6),
                Color(0xFFF43F5E),
                Color(0xFF14B8A6),
            )
        }

    BackdropDemoScaffold { backdrop ->
        var selected by remember { mutableIntStateOf(1) }

        Row(
            Modifier
                .fillMaxWidth()
                .height(420.dp)
                .padding(horizontal = 16.dp),
        ) {
            Column(
                Modifier
                    .width(160.dp)
                    .fillMaxHeight()
                    .drawBackdrop(
                        backdrop = backdrop,
                        shape = { RoundedCornerShape(28.dp) },
                        effects = {
                            applyLiquidGlass(
                                settings = glass,
                                baseBlurDp = glass.blurRadiusDp.coerceAtLeast(8f),
                                baseRefractionHeightDp = 14f,
                                baseRefractionAmountDp = 24f,
                            )
                        },
                        highlight = { Highlight.Default.copy(alpha = 0.45f) },
                        onDrawSurface = {
                            drawRect(Color.Black.copy(alpha = 0.38f))
                            drawLiquidGlassNoise(glass)
                        },
                    )
                    .padding(10.dp),
                verticalArrangement = Arrangement.spacedBy(2.dp),
            ) {
                BasicText(
                    "Library",
                    Modifier.padding(start = 10.dp, top = 6.dp, bottom = 8.dp),
                    style = TextStyle(Color.White.copy(0.5f), 11.sp, FontWeight.SemiBold),
                )
                items.forEachIndexed { i, title ->
                    val active = i == selected
                    Box(
                        Modifier
                            .fillMaxWidth()
                            .clip(Capsule())
                            .then(
                                if (active) {
                                    Modifier.drawBackdrop(
                                        backdrop = backdrop,
                                        shape = { Capsule() },
                                        effects = {
                                            blur(4f.dp.toPx())
                                            lens(
                                                8f.dp.toPx() * glass.refractionHeightScale,
                                                12f.dp.toPx() * glass.refractionAmountScale,
                                                chromaticAberration = glass.chromaticAberration > 0.01f,
                                            )
                                        },
                                        onDrawSurface = {
                                            drawRect(Color(0xFFFF2D55).copy(alpha = 0.4f))
                                        },
                                    )
                                } else {
                                    Modifier
                                },
                            )
                            .clickable { selected = i }
                            .padding(horizontal = 12.dp, vertical = 10.dp),
                    ) {
                        BasicText(
                            title,
                            style =
                                TextStyle(
                                    if (active) Color(0xFFFF8FAB) else Color.White.copy(0.88f),
                                    14.sp,
                                    if (active) FontWeight.SemiBold else FontWeight.Medium,
                                ),
                        )
                    }
                }
            }

            Spacer(Modifier.width(12.dp))

            Column(
                Modifier
                    .weight(1f)
                    .fillMaxHeight(),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                BasicText(
                    "Listen Now",
                    style = TextStyle(Color.White, 22.sp, FontWeight.Bold),
                )
                Row(
                    Modifier.fillMaxSize(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    albums.chunked(4).forEach { col ->
                        Column(
                            Modifier.weight(1f),
                            verticalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            col.forEach { color ->
                                Box(
                                    Modifier
                                        .fillMaxWidth()
                                        .weight(1f)
                                        .clip(RoundedCornerShape(18.dp))
                                        .background(color),
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}
