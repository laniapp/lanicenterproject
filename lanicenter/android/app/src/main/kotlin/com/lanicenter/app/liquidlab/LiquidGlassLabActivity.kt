package com.lanicenter.app.liquidlab

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.kyant.backdrop.Backdrop
import com.kyant.backdrop.backdrops.layerBackdrop
import com.kyant.backdrop.backdrops.rememberLayerBackdrop
import com.lanicenter.app.kyantglass.LiquidBottomTab
import com.lanicenter.app.kyantglass.LiquidBottomTabs

class LiquidGlassLabActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        setContent {
            LiquidGlassLabScreen(onClose = { finish() })
        }
    }
}

private val wallpapers =
    listOf(
        listOf(Color(0xFF0EA5E9), Color(0xFF6366F1), Color(0xFFEC4899), Color(0xFFF59E0B)),
        listOf(Color(0xFF14532D), Color(0xFF22C55E), Color(0xFFA3E635), Color(0xFF064E3B)),
        listOf(Color(0xFF1E1B4B), Color(0xFF7C3AED), Color(0xFFF472B6), Color(0xFF38BDF8)),
        listOf(Color(0xFF111827), Color(0xFF374151), Color(0xFF9CA3AF), Color(0xFFF3F4F6)),
    )

@Composable
fun LiquidGlassLabScreen(onClose: () -> Unit) {
    val params = remember { LiquidLabParams() }
    var tabIndex by remember { mutableIntStateOf(0) }
    var toggled by remember { mutableStateOf(true) }
    var demoSlider by remember { mutableStateOf(0.45f) }
    var showAdjust by remember { mutableStateOf(true) }

    val backdrop =
        rememberLayerBackdrop {
            drawRect(Color(0xFF0B0B0F))
            drawContent()
        }

    Box(Modifier.fillMaxSize()) {
        Box(Modifier.fillMaxSize().layerBackdrop(backdrop)) {
            LabWallpaper(index = params.wallpaperIndex)
        }

        Column(
            Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .navigationBarsPadding(),
        ) {
            Row(
                Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                BasicText(
                    text = "Liquid Glass Lab",
                    style =
                        TextStyle(
                            color = Color.White,
                            fontSize = 22.sp,
                            fontWeight = FontWeight.Bold,
                        ),
                    modifier = Modifier.weight(1f),
                )
                BasicText(
                    text = if (showAdjust) "Hide" else "Adjust",
                    style =
                        TextStyle(
                            color = Color(0xFF64D2FF),
                            fontSize = 15.sp,
                            fontWeight = FontWeight.SemiBold,
                        ),
                    modifier = Modifier.clickable { showAdjust = !showAdjust }.padding(8.dp),
                )
                BasicText(
                    text = "Done",
                    style =
                        TextStyle(
                            color = Color(0xFF0A84FF),
                            fontSize = 15.sp,
                            fontWeight = FontWeight.SemiBold,
                        ),
                    modifier = Modifier.clickable(onClick = onClose).padding(8.dp),
                )
            }

            Column(
                Modifier
                    .weight(1f)
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 16.dp),
                verticalArrangement = Arrangement.spacedBy(22.dp),
            ) {
                SectionTitle("Wallpaper")
                Row(
                    Modifier.horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    wallpapers.indices.forEach { i ->
                        Box(
                            Modifier
                                .size(56.dp)
                                .clip(RoundedCornerShape(14.dp))
                                .background(Brush.linearGradient(wallpapers[i]))
                                .clickable { params.wallpaperIndex = i },
                        )
                    }
                }

                SectionTitle("Buttons")
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    LiquidButton(
                        onClick = {},
                        backdrop = backdrop,
                        params = params,
                        surfaceColor = Color.White.copy(0.35f),
                    ) {
                        BasicText(
                            "Surface",
                            style = TextStyle(color = Color.White, fontWeight = FontWeight.SemiBold),
                        )
                    }
                    LiquidButton(
                        onClick = {},
                        backdrop = backdrop,
                        params = params,
                        tint = Color(0xFF0088FF),
                    ) {
                        BasicText(
                            "Tinted",
                            style = TextStyle(color = Color.White, fontWeight = FontWeight.SemiBold),
                        )
                    }
                    LiquidButton(
                        onClick = {},
                        backdrop = backdrop,
                        params = params,
                        tint = Color(0xFFFF9500),
                    ) {
                        BasicText(
                            "Accent",
                            style = TextStyle(color = Color.White, fontWeight = FontWeight.SemiBold),
                        )
                    }
                }

                SectionTitle("Toggle & slider")
                Row(verticalAlignment = Alignment.CenterVertically) {
                    LiquidToggle(
                        selected = { toggled },
                        onSelect = { toggled = it },
                        backdrop = backdrop,
                        params = params,
                    )
                    Spacer(Modifier.width(16.dp))
                    BasicText(
                        text = if (toggled) "On" else "Off",
                        style = TextStyle(color = Color.White.copy(0.8f), fontSize = 15.sp),
                    )
                }
                LiquidSlider(
                    value = { demoSlider },
                    onValueChange = { demoSlider = it },
                    valueRange = 0f..1f,
                    backdrop = backdrop,
                    params = params,
                )

                SectionTitle("Media controls")
                Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                    MediaControls(backdrop = backdrop, params = params)
                }

                SectionTitle("Icon grid")
                IconGrid(backdrop = backdrop, params = params)

                SectionTitle("Music sidebar")
                MusicSidebarDemo(backdrop = backdrop, params = params)

                SectionTitle("Bottom tabs")
                Box(Modifier.fillMaxWidth().height(72.dp)) {
                    LiquidBottomTabs(
                        selectedTabIndex = { tabIndex },
                        onTabSelected = { tabIndex = it },
                        backdrop = backdrop,
                        tabsCount = 4,
                        accentColor = Color(0xFF0088FF),
                        isLightTheme = false,
                        modifier = Modifier.fillMaxWidth().height(64.dp),
                    ) {
                        listOf("Home", "Search", "Library", "Radio").forEachIndexed { i, label ->
                            LiquidBottomTab(onClick = { tabIndex = i }) {
                                BasicText(
                                    text = label.take(1),
                                    style =
                                        TextStyle(
                                            color =
                                                if (i == tabIndex) {
                                                    Color(0xFF0088FF)
                                                } else {
                                                    Color.White.copy(0.7f)
                                                },
                                            fontSize = 18.sp,
                                            fontWeight = FontWeight.Bold,
                                        ),
                                )
                                BasicText(
                                    text = label,
                                    style =
                                        TextStyle(
                                            color =
                                                if (i == tabIndex) {
                                                    Color(0xFF0088FF)
                                                } else {
                                                    Color.White.copy(0.7f)
                                                },
                                            fontSize = 10.sp,
                                        ),
                                )
                            }
                        }
                    }
                }

                Spacer(Modifier.height(if (showAdjust) 280.dp else 24.dp))
            }
        }

        if (showAdjust) {
            AdjustSheet(
                params = params,
                backdrop = backdrop,
                modifier =
                    Modifier
                        .align(Alignment.BottomCenter)
                        .navigationBarsPadding()
                        .padding(12.dp),
            )
        }
    }
}

@Composable
private fun LabWallpaper(index: Int) {
    val colors = wallpapers.getOrElse(index) { wallpapers[0] }
    Canvas(Modifier.fillMaxSize()) {
        drawRect(
            brush =
                Brush.linearGradient(
                    colors = colors,
                    start = Offset.Zero,
                    end = Offset(size.width, size.height),
                ),
        )
        drawCircle(
            colors[1].copy(0.55f),
            radius = size.minDimension * 0.35f,
            center = Offset(size.width * 0.2f, size.height * 0.25f),
        )
        drawCircle(
            colors[2].copy(0.5f),
            radius = size.minDimension * 0.4f,
            center = Offset(size.width * 0.8f, size.height * 0.35f),
        )
        drawCircle(
            Color.White.copy(0.25f),
            radius = size.minDimension * 0.28f,
            center = Offset(size.width * 0.55f, size.height * 0.7f),
        )
        val tile = size.minDimension * 0.12f
        for (row in 0..4) {
            for (col in 0..3) {
                val c = colors[(row + col) % colors.size]
                drawRoundRect(
                    color = c.copy(alpha = 0.85f),
                    topLeft =
                        Offset(
                            col * (tile + 24f) + 40f,
                            row * (tile + 24f) + size.height * 0.15f,
                        ),
                    size = Size(tile, tile),
                    cornerRadius = CornerRadius(tile * 0.28f),
                )
            }
        }
    }
}

@Composable
private fun SectionTitle(text: String) {
    BasicText(
        text = text.uppercase(),
        style =
            TextStyle(
                color = Color.White.copy(0.55f),
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
                letterSpacing = 1.2.sp,
            ),
    )
}

@Composable
private fun AdjustSheet(
    params: LiquidLabParams,
    backdrop: Backdrop,
    modifier: Modifier = Modifier,
) {
    GlassPanel(
        backdrop = backdrop,
        params = params,
        modifier = modifier.fillMaxWidth(),
        corner = 28.dp,
        surfaceAlpha = 0.62f,
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            BasicText(
                text = "Glass settings",
                style =
                    TextStyle(
                        color = Color.Black.copy(0.85f),
                        fontSize = 17.sp,
                        fontWeight = FontWeight.Bold,
                    ),
            )
            AdjustParam("Blur radius", params.blurPx, 0f..24f, backdrop, params) {
                params.blurPx = it
            }
            AdjustParam("Refraction height", params.refractionHeightDp, 4f..40f, backdrop, params) {
                params.refractionHeightDp = it
            }
            AdjustParam("Refraction amount", params.refractionAmountDp, 8f..56f, backdrop, params) {
                params.refractionAmountDp = it
            }
            AdjustParam("Chromatic aberration", params.chromatic, 0f..1f, backdrop, params) {
                params.chromatic = it
            }
            AdjustParam("Noise", params.noise, 0f..1f, backdrop, params) {
                params.noise = it
            }
        }
    }
}

@Composable
private fun AdjustParam(
    label: String,
    value: Float,
    range: ClosedFloatingPointRange<Float>,
    backdrop: Backdrop,
    params: LiquidLabParams,
    onChange: (Float) -> Unit,
) {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            BasicText(label, style = TextStyle(color = Color.Black.copy(0.7f), fontSize = 13.sp))
            BasicText(
                text = String.format("%.1f", value),
                style = TextStyle(color = Color.Black.copy(0.45f), fontSize = 12.sp),
            )
        }
        LiquidSlider(
            value = { value },
            onValueChange = onChange,
            valueRange = range,
            backdrop = backdrop,
            params = params,
        )
    }
}
