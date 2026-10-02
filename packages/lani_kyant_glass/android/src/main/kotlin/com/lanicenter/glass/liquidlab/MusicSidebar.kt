package com.lanicenter.glass.liquidlab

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
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.kyant.backdrop.Backdrop
import com.kyant.backdrop.drawBackdrop
import com.kyant.backdrop.effects.blur
import com.kyant.backdrop.effects.lens
import com.kyant.backdrop.effects.vibrancy
import com.kyant.backdrop.highlight.Highlight
import com.kyant.shapes.Capsule

private data class SidebarItem(val title: String, val section: String? = null)

@Composable
fun MusicSidebarDemo(
    backdrop: Backdrop,
    params: LiquidLabParams,
    modifier: Modifier = Modifier,
) {
    val density = LocalDensity.current
    var selected by remember { mutableIntStateOf(1) }
    val items =
        remember {
            listOf(
                SidebarItem("Search"),
                SidebarItem("Home"),
                SidebarItem("New"),
                SidebarItem("Radio"),
                SidebarItem("Recently Added", "Library"),
                SidebarItem("Artists", "Library"),
                SidebarItem("Albums", "Library"),
                SidebarItem("Favourite Songs", "Playlists"),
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
            )
        }

    Row(modifier.fillMaxWidth().height(280.dp)) {
        Column(
            Modifier
                .width(148.dp)
                .fillMaxHeight()
                .drawBackdrop(
                    backdrop = backdrop,
                    shape = { RoundedCornerShape(24.dp) },
                    effects = {
                        vibrancy()
                        blur(params.blurPx.coerceAtLeast(2f))
                        val h = with(density) { params.refractionHeightDp.dp.toPx() }
                        val a = with(density) { params.refractionAmountDp.dp.toPx() }
                        lens(h * 0.6f, a * 0.6f, chromaticAberration = params.chromaticEnabled())
                    },
                    highlight = { Highlight.Default.copy(alpha = 0.45f) },
                    onDrawSurface = { drawRect(Color.Black.copy(alpha = 0.35f)) },
                )
                .padding(10.dp),
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            items.forEachIndexed { i, item ->
                if (item.section != null && (i == 0 || items[i - 1].section != item.section)) {
                    BasicText(
                        text = item.section.uppercase(),
                        style =
                            TextStyle(
                                color = Color.White.copy(0.45f),
                                fontSize = 10.sp,
                                fontWeight = FontWeight.SemiBold,
                            ),
                        modifier = Modifier.padding(top = 8.dp, start = 10.dp, bottom = 4.dp),
                    )
                }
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
                                        blur(4f)
                                        val h = with(density) { params.refractionHeightDp.dp.toPx() }
                                        val a = with(density) { params.refractionAmountDp.dp.toPx() }
                                        lens(h * 0.4f, a * 0.4f, chromaticAberration = true)
                                    },
                                    onDrawSurface = {
                                        drawRect(Color(0xFFFF2D55).copy(alpha = 0.35f))
                                    },
                                )
                            } else {
                                Modifier
                            },
                        )
                        .clickable(role = Role.Tab) { selected = i }
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                ) {
                    BasicText(
                        text = item.title,
                        style =
                            TextStyle(
                                color =
                                    if (active) {
                                        Color(0xFFFF8FAB)
                                    } else {
                                        Color.White.copy(0.85f)
                                    },
                                fontSize = 13.sp,
                                fontWeight = if (active) FontWeight.SemiBold else FontWeight.Medium,
                            ),
                    )
                }
            }
        }

        Spacer(Modifier.width(12.dp))

        Row(
            Modifier.fillMaxSize().weight(1f),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            albums.chunked(2).forEach { col ->
                Column(
                    Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    col.forEach { color ->
                        Box(
                            Modifier
                                .fillMaxWidth()
                                .weight(1f)
                                .clip(RoundedCornerShape(16.dp))
                                .background(color),
                        )
                    }
                    if (col.size == 1) Spacer(Modifier.weight(1f))
                }
            }
        }
    }
}
