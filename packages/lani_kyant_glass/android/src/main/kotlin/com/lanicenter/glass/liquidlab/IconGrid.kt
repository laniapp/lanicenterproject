package com.lanicenter.glass.liquidlab

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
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

private data class LabIcon(val emoji: String, val tint: Color)

@Composable
fun IconGrid(
    backdrop: Backdrop,
    params: LiquidLabParams,
    modifier: Modifier = Modifier,
) {
    val density = LocalDensity.current
    val icons =
        remember {
            listOf(
                LabIcon("✈", Color(0xFF0088FF)),
                LabIcon("☀", Color(0xFFFF9500)),
                LabIcon("♫", Color(0xFFFF2D55)),
                LabIcon("⌂", Color(0xFF34C759)),
                LabIcon("✉", Color(0xFF5856D6)),
                LabIcon("⚙", Color(0xFF8E8E93)),
                LabIcon("★", Color(0xFFFFCC00)),
                LabIcon("◉", Color(0xFF64D2FF)),
            )
        }
    var selected by remember { mutableIntStateOf(0) }

    Column(modifier, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        icons.chunked(4).forEachIndexed { rowIndex, row ->
            Row(
                Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceEvenly,
            ) {
                row.forEachIndexed { col, icon ->
                    val index = rowIndex * 4 + col
                    val active = index == selected
                    Box(
                        Modifier
                            .size(64.dp)
                            .drawBackdrop(
                                backdrop = backdrop,
                                shape = { if (active) RoundedCornerShape(20.dp) else CircleShape },
                                effects = {
                                    vibrancy()
                                    blur(params.blurPx.coerceAtLeast(1f))
                                    val h = with(density) { params.refractionHeightDp.dp.toPx() }
                                    val a = with(density) { params.refractionAmountDp.dp.toPx() }
                                    lens(
                                        h * if (active) 1f else 0.7f,
                                        a * if (active) 1f else 0.7f,
                                        chromaticAberration = params.chromaticEnabled(),
                                    )
                                },
                                highlight = {
                                    Highlight.Default.copy(alpha = if (active) 0.7f else 0.4f)
                                },
                                onDrawSurface = {
                                    drawRect(icon.tint.copy(alpha = if (active) 0.55f else 0.28f))
                                },
                            )
                            .clickable(role = Role.Button) { selected = index }
                            .padding(4.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        BasicText(
                            text = icon.emoji,
                            style = TextStyle(fontSize = 22.sp, color = Color.White),
                        )
                    }
                }
            }
        }
    }
}
