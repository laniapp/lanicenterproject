package com.lanicenter.app.kyantglass

import android.graphics.drawable.Drawable
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.graphics.drawable.toBitmap
import com.kyant.backdrop.backdrops.layerBackdrop
import com.kyant.backdrop.backdrops.rememberLayerBackdrop

data class LaniTabItem(
    val label: String,
    val icon: Drawable,
    val badge: Int = 0,
)

/**
 * Lani dock: transparent host + isolated rich backdrop (never Flutter surface)
 * + Kyant [LiquidBottomTabs] sliding liquid indicator.
 *
 * Backdrop paint lives in [rememberLayerBackdrop]'s draw block (not a visible
 * sibling fill), so the PlatformView stays transparent around the capsule while
 * the lens still has color/structure to refract.
 */
@Composable
fun LaniKyantTabBar(
    tabs: List<LaniTabItem>,
    selectedIndex: Int,
    accentArgb: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    canvasArgb: Int = 0xFFF2F4F7.toInt(),
    isLight: Boolean = true,
) {
    val canvas = Color(canvasArgb)
    val accent = Color(accentArgb)
    val inactive =
        if (isLight) {
            Color(0xFF3C3C43).copy(alpha = 0.72f)
        } else {
            Color(0xFFEBEBF5).copy(alpha = 0.6f)
        }

    val backdrop =
        rememberLayerBackdrop {
            // Even Lani canvas — soft highlight only. Strong accent blobs caused
            // left-side bleed through the outer glass on Honor devices.
            drawRect(canvas)
            drawCircle(
                color = Color.White.copy(alpha = 0.35f),
                radius = size.minDimension * 0.8f,
                center = Offset(size.width * 0.5f, size.height * 0.5f),
            )
            drawContent()
        }

    var index by remember { mutableIntStateOf(selectedIndex) }
    var tabState by remember { mutableStateOf(tabs) }
    tabState = tabs
    index = selectedIndex.coerceIn(0, (tabs.size - 1).coerceAtLeast(0))

    val density = LocalDensity.current
    val iconPx = with(density) { 24.dp.roundToPx().coerceAtLeast(24) }

    Box(modifier.fillMaxSize()) {
        // Registers the layer without painting an opaque plate into the view.
        Spacer(Modifier.fillMaxSize().layerBackdrop(backdrop))

        LiquidBottomTabs(
            selectedTabIndex = { index },
            onTabSelected = { i ->
                index = i
                onSelect(i)
            },
            backdrop = backdrop,
            tabsCount = tabState.size.coerceAtLeast(1),
            accentColor = accent,
            isLightTheme = isLight,
            modifier = Modifier.fillMaxSize().align(Alignment.Center),
        ) {
            tabState.forEachIndexed { i, tab ->
                val selected = i == index
                val tint = if (selected) accent else inactive
                LiquidBottomTab(
                    onClick = {
                        // Drive jelly via currentIndex → animateToValue(press/release).
                        // onTabSelected fires from LiquidBottomTabs LaunchedEffect.
                        index = i
                    },
                ) {
                    val bmp =
                        remember(tab.icon, iconPx) {
                            tab.icon.toBitmap(width = iconPx, height = iconPx)
                        }
                    Box(contentAlignment = Alignment.TopEnd) {
                        Image(
                            bitmap = bmp.asImageBitmap(),
                            contentDescription = tab.label,
                            modifier = Modifier.size(24.dp),
                            colorFilter = ColorFilter.tint(tint),
                        )
                        if (tab.badge > 0) {
                            Box(
                                Modifier
                                    .offset(x = 6.dp, y = (-4).dp)
                                    .clip(CircleShape)
                                    .background(Color(0xFFFF3B30))
                                    .padding(horizontal = 4.dp, vertical = 1.dp),
                            ) {
                                BasicText(
                                    text = if (tab.badge > 99) "99+" else "${tab.badge}",
                                    style =
                                        TextStyle(
                                            color = Color.White,
                                            fontSize = 9.sp,
                                            fontWeight = FontWeight.Bold,
                                        ),
                                )
                            }
                        }
                    }
                    BasicText(
                        text = tab.label,
                        style =
                            TextStyle(
                                color = tint,
                                fontSize = 10.sp,
                                fontWeight =
                                    if (selected) FontWeight.SemiBold else FontWeight.Medium,
                            ),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
    }
}
