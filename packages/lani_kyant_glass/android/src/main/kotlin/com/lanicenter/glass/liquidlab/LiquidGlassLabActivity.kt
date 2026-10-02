package com.lanicenter.glass.liquidlab

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.kyant.backdrop.Backdrop
import com.kyant.backdrop.backdrops.layerBackdrop
import com.kyant.backdrop.backdrops.rememberLayerBackdrop
import com.kyant.backdrop.drawBackdrop
import com.kyant.backdrop.effects.blur
import com.kyant.backdrop.effects.lens
import com.kyant.backdrop.effects.vibrancy
import com.kyant.backdrop.highlight.Highlight
import com.lanicenter.glass.kyantglass.LiquidBottomTab
import com.lanicenter.glass.kyantglass.LiquidBottomTabs
import java.util.Calendar
import java.util.Locale

class LiquidGlassLabActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        setContent {
            LiquidGlassCatalog(onClose = { finish() })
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
fun LiquidGlassCatalog(onClose: () -> Unit) {
    val params = remember { LiquidLabParams() }
    var destination by rememberSaveable { mutableStateOf(CatalogDestination.Home.name) }
    val dest = CatalogDestination.valueOf(destination)

    val backdrop =
        rememberLayerBackdrop {
            drawRect(Color(0xFF0B0B0F))
            drawContent()
        }

    CompositionLocalProvider(
        LocalLiquidLabParams provides params,
        LocalLabBackdrop provides backdrop,
    ) {
        Box(Modifier.fillMaxSize()) {
            Box(Modifier.fillMaxSize().layerBackdrop(backdrop)) {
                LabWallpaper(index = params.wallpaperIndex)
            }

            when (dest) {
                CatalogDestination.Home ->
                    HomeScreen(
                        onNavigate = { destination = it.name },
                        onClose = onClose,
                    )
                CatalogDestination.Buttons -> DestinationScaffold("Buttons", { destination = CatalogDestination.Home.name }) {
                    ButtonsScreen()
                }
                CatalogDestination.Toggle -> DestinationScaffold("Toggle", { destination = CatalogDestination.Home.name }) {
                    ToggleScreen()
                }
                CatalogDestination.Slider -> DestinationScaffold("Slider", { destination = CatalogDestination.Home.name }) {
                    SliderScreen()
                }
                CatalogDestination.BottomTabs -> DestinationScaffold("Bottom tabs", { destination = CatalogDestination.Home.name }) {
                    BottomTabsScreen()
                }
                CatalogDestination.Dialog -> DestinationScaffold("Dialog", { destination = CatalogDestination.Home.name }) {
                    DialogScreen()
                }
                CatalogDestination.LockScreen -> DestinationScaffold("Lock screen", { destination = CatalogDestination.Home.name }) {
                    LockScreenScreen()
                }
                CatalogDestination.ControlCenter -> DestinationScaffold("Control center", { destination = CatalogDestination.Home.name }) {
                    ControlCenterScreen()
                }
                CatalogDestination.Magnifier -> DestinationScaffold("Magnifier", { destination = CatalogDestination.Home.name }) {
                    MagnifierScreen()
                }
                CatalogDestination.Music -> DestinationScaffold("Music", { destination = CatalogDestination.Home.name }) {
                    MusicScreen()
                }
                CatalogDestination.GlassSettings -> DestinationScaffold("Glass settings", { destination = CatalogDestination.Home.name }) {
                    GlassSettingsScreen()
                }
            }

            BackHandler(enabled = dest != CatalogDestination.Home) {
                destination = CatalogDestination.Home.name
            }
        }
    }
}

@Composable
private fun DestinationScaffold(
    title: String,
    onBack: () -> Unit,
    content: @Composable () -> Unit,
) {
    Column(
        Modifier
            .fillMaxSize()
            .statusBarsPadding()
            .navigationBarsPadding(),
    ) {
        Row(
            Modifier
                .fillMaxWidth()
                .padding(horizontal = 12.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            BasicText(
                text = "← Back",
                style =
                    TextStyle(
                        color = Color(0xFF64D2FF),
                        fontSize = 16.sp,
                        fontWeight = FontWeight.SemiBold,
                    ),
                modifier = Modifier.clickable(onClick = onBack).padding(8.dp),
            )
            BasicText(
                text = title,
                style =
                    TextStyle(
                        color = Color.White,
                        fontSize = 18.sp,
                        fontWeight = FontWeight.Bold,
                    ),
                modifier = Modifier.padding(start = 4.dp),
            )
        }
        Box(Modifier.fillMaxSize().padding(horizontal = 16.dp)) {
            content()
        }
    }
}

@Composable
private fun HomeScreen(
    onNavigate: (CatalogDestination) -> Unit,
    onClose: () -> Unit,
) {
    Column(
        Modifier
            .fillMaxSize()
            .statusBarsPadding()
            .navigationBarsPadding()
            .verticalScroll(rememberScrollState()),
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Row(
            Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(Modifier.weight(1f)) {
                BasicText(
                    text = "Liquid Glass",
                    style =
                        TextStyle(
                            color = Color.White,
                            fontSize = 28.sp,
                            fontWeight = FontWeight.Bold,
                        ),
                )
                BasicText(
                    text = "Kyant Backdrop catalog",
                    style = TextStyle(color = Color.White.copy(0.5f), fontSize = 14.sp),
                    modifier = Modifier.padding(top = 4.dp),
                )
            }
            BasicText(
                text = "Done",
                style =
                    TextStyle(
                        color = Color(0xFF0A84FF),
                        fontSize = 16.sp,
                        fontWeight = FontWeight.SemiBold,
                    ),
                modifier = Modifier.clickable(onClick = onClose).padding(8.dp),
            )
        }

        SectionLabel("Liquid glass components")
        HomeItem("Buttons") { onNavigate(CatalogDestination.Buttons) }
        HomeItem("Toggle") { onNavigate(CatalogDestination.Toggle) }
        HomeItem("Slider") { onNavigate(CatalogDestination.Slider) }
        HomeItem("Bottom tabs") { onNavigate(CatalogDestination.BottomTabs) }
        HomeItem("Dialog") { onNavigate(CatalogDestination.Dialog) }

        SectionLabel("System UIs")
        HomeItem("Lock screen") { onNavigate(CatalogDestination.LockScreen) }
        HomeItem("Control center") { onNavigate(CatalogDestination.ControlCenter) }
        HomeItem("Magnifier") { onNavigate(CatalogDestination.Magnifier) }
        HomeItem("Music") { onNavigate(CatalogDestination.Music) }

        SectionLabel("Adjust")
        HomeItem("Glass settings") { onNavigate(CatalogDestination.GlassSettings) }

        Spacer(Modifier.height(32.dp))
    }
}

@Composable
private fun SectionLabel(text: String) {
    BasicText(
        text = text,
        style =
            TextStyle(
                color = Color(0xFF64D2FF),
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold,
            ),
        modifier =
            Modifier
                .padding(horizontal = 16.dp)
                .padding(top = 20.dp, bottom = 6.dp),
    )
}

@Composable
private fun HomeItem(
    label: String,
    onClick: () -> Unit,
) {
    BasicText(
        text = label,
        style = TextStyle(color = Color.White, fontSize = 17.sp),
        modifier =
            Modifier
                .fillMaxWidth()
                .clickable(onClick = onClick)
                .padding(horizontal = 16.dp, vertical = 14.dp),
    )
}

@Composable
private fun ButtonsScreen() {
    val backdrop = LocalLabBackdrop.current
    val params = LocalLiquidLabParams.current
    Column(
        Modifier.fillMaxSize(),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterVertically),
    ) {
        LiquidButton(
            onClick = {},
            backdrop = backdrop,
            params = params,
            surfaceColor = Color.White.copy(0.35f),
        ) {
            BasicText("Surface", style = TextStyle(color = Color.White, fontWeight = FontWeight.SemiBold))
        }
        LiquidButton(
            onClick = {},
            backdrop = backdrop,
            params = params,
            tint = Color(0xFF0088FF),
        ) {
            BasicText("Tinted", style = TextStyle(color = Color.White, fontWeight = FontWeight.SemiBold))
        }
        LiquidButton(
            onClick = {},
            backdrop = backdrop,
            params = params,
            tint = Color(0xFFFF9500),
        ) {
            BasicText("Accent", style = TextStyle(color = Color.White, fontWeight = FontWeight.SemiBold))
        }
    }
}

@Composable
private fun ToggleScreen() {
    val backdrop = LocalLabBackdrop.current
    val params = LocalLiquidLabParams.current
    var toggled by remember { mutableStateOf(true) }
    Row(
        Modifier.fillMaxSize(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
    ) {
        LiquidToggle(
            selected = { toggled },
            onSelect = { toggled = it },
            backdrop = backdrop,
            params = params,
        )
        Spacer(Modifier.width(16.dp))
        BasicText(
            text = if (toggled) "On" else "Off",
            style = TextStyle(color = Color.White.copy(0.85f), fontSize = 16.sp),
        )
    }
}

@Composable
private fun SliderScreen() {
    val backdrop = LocalLabBackdrop.current
    val params = LocalLiquidLabParams.current
    var value by remember { mutableStateOf(0.45f) }
    Column(
        Modifier.fillMaxSize(),
        verticalArrangement = Arrangement.Center,
    ) {
        BasicText(
            text = String.format(Locale.US, "%.2f", value),
            style = TextStyle(color = Color.White.copy(0.8f), fontSize = 15.sp),
            modifier = Modifier.padding(bottom = 12.dp),
        )
        LiquidSlider(
            value = { value },
            onValueChange = { value = it },
            valueRange = 0f..1f,
            backdrop = backdrop,
            params = params,
        )
    }
}

@Composable
private fun BottomTabsScreen() {
    val backdrop = LocalLabBackdrop.current
    var tabIndex by remember { mutableIntStateOf(0) }
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) {
        LiquidBottomTabs(
            selectedTabIndex = { tabIndex },
            onTabSelected = { tabIndex = it },
            backdrop = backdrop,
            tabsCount = 4,
            accentColor = Color(0xFF0088FF),
            isLightTheme = false,
            modifier = Modifier.fillMaxWidth().height(64.dp).padding(bottom = 24.dp),
        ) {
            listOf("Home", "Search", "Library", "Radio").forEachIndexed { i, label ->
                LiquidBottomTab(onClick = { tabIndex = i }) {
                    BasicText(
                        text = label.take(1),
                        style =
                            TextStyle(
                                color = if (i == tabIndex) Color(0xFF0088FF) else Color.White.copy(0.7f),
                                fontSize = 18.sp,
                                fontWeight = FontWeight.Bold,
                            ),
                    )
                    BasicText(
                        text = label,
                        style =
                            TextStyle(
                                color = if (i == tabIndex) Color(0xFF0088FF) else Color.White.copy(0.7f),
                                fontSize = 10.sp,
                            ),
                    )
                }
            }
        }
    }
}

@Composable
private fun DialogScreen() {
    val backdrop = LocalLabBackdrop.current
    val params = LocalLiquidLabParams.current
    var confirmed by remember { mutableStateOf<Boolean?>(null) }
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        GlassPanel(
            backdrop = backdrop,
            params = params,
            modifier = Modifier.fillMaxWidth(),
            corner = 28.dp,
            surfaceAlpha = 0.7f,
        ) {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                BasicText(
                    "Confirm action?",
                    style = TextStyle(color = Color.Black.copy(0.9f), fontSize = 20.sp, fontWeight = FontWeight.Bold),
                )
                BasicText(
                    "This is a liquid-glass confirm dialog preview.",
                    style = TextStyle(color = Color.Black.copy(0.65f), fontSize = 14.sp),
                )
                Row(
                    Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp, Alignment.End),
                ) {
                    LiquidButton(
                        onClick = { confirmed = false },
                        backdrop = backdrop,
                        params = params,
                        surfaceColor = Color.White.copy(0.4f),
                    ) {
                        BasicText("Cancel", style = TextStyle(color = Color.Black.copy(0.8f), fontWeight = FontWeight.SemiBold))
                    }
                    LiquidButton(
                        onClick = { confirmed = true },
                        backdrop = backdrop,
                        params = params,
                        tint = Color(0xFF0088FF),
                    ) {
                        BasicText("Confirm", style = TextStyle(color = Color.White, fontWeight = FontWeight.SemiBold))
                    }
                }
                confirmed?.let {
                    BasicText(
                        text = if (it) "Confirmed" else "Cancelled",
                        style = TextStyle(color = Color.Black.copy(0.55f), fontSize = 13.sp),
                    )
                }
            }
        }
    }
}

@Composable
private fun LockScreenScreen() {
    val backdrop = LocalLabBackdrop.current
    val params = LocalLiquidLabParams.current
    val cal = remember { Calendar.getInstance() }
    val time =
        remember {
            String.format(
                Locale.US,
                "%02d:%02d",
                cal.get(Calendar.HOUR_OF_DAY),
                cal.get(Calendar.MINUTE),
            )
        }
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        GlassPanel(
            backdrop = backdrop,
            params = params,
            modifier = Modifier.fillMaxWidth(0.85f),
            corner = 32.dp,
            surfaceAlpha = 0.35f,
        ) {
            Column(
                Modifier.fillMaxWidth(),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                BasicText(
                    time,
                    style =
                        TextStyle(
                            color = Color.White,
                            fontSize = 56.sp,
                            fontWeight = FontWeight.Light,
                        ),
                )
                BasicText(
                    "Swipe up to unlock",
                    style = TextStyle(color = Color.White.copy(0.7f), fontSize = 14.sp),
                )
            }
        }
    }
}

@Composable
private fun ControlCenterScreen() {
    val backdrop = LocalLabBackdrop.current
    val params = LocalLiquidLabParams.current
    Column(
        Modifier.fillMaxSize().padding(top = 24.dp),
        verticalArrangement = Arrangement.spacedBy(20.dp),
    ) {
        IconGrid(backdrop = backdrop, params = params)
        MediaControls(backdrop = backdrop, params = params)
    }
}

@Composable
private fun MagnifierScreen() {
    val backdrop = LocalLabBackdrop.current
    val params = LocalLiquidLabParams.current
    val density = LocalDensity.current
    var offset by remember { mutableStateOf(Offset.Zero) }
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        BasicText(
            "Drag the lens over the wallpaper",
            style = TextStyle(color = Color.White.copy(0.7f), fontSize = 14.sp),
            modifier = Modifier.align(Alignment.TopCenter).padding(top = 24.dp),
        )
        Box(
            Modifier
                .size(120.dp)
                .graphicsLayer {
                    translationX = offset.x
                    translationY = offset.y
                }
                .pointerInput(Unit) {
                    detectDragGestures { change, dragAmount ->
                        change.consume()
                        offset += dragAmount
                    }
                }
                .drawBackdrop(
                    backdrop = backdrop,
                    shape = { CircleShape },
                    effects = {
                        vibrancy()
                        blur(params.blurPx.coerceAtLeast(1f))
                        val h = with(density) { (params.refractionHeightDp * 2.5f).dp.toPx() }
                        val a = with(density) { (params.refractionAmountDp * 2.5f).dp.toPx() }
                        lens(h, a, chromaticAberration = params.chromaticEnabled())
                    },
                    highlight = { Highlight.Default.copy(alpha = 0.7f) },
                    onDrawSurface = { drawRect(Color.White.copy(alpha = 0.12f)) },
                )
                .clip(CircleShape),
        )
    }
}

@Composable
private fun MusicScreen() {
    val backdrop = LocalLabBackdrop.current
    val params = LocalLiquidLabParams.current
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        MusicSidebarDemo(backdrop = backdrop, params = params)
    }
}

@Composable
private fun GlassSettingsScreen() {
    val backdrop = LocalLabBackdrop.current
    val params = LocalLiquidLabParams.current
    Column(
        Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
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
        BasicText(
            "Wallpaper",
            style = TextStyle(color = Color.White.copy(0.7f), fontSize = 13.sp),
        )
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            wallpapers.indices.forEach { i ->
                Box(
                    Modifier
                        .size(52.dp)
                        .clip(androidx.compose.foundation.shape.RoundedCornerShape(14.dp))
                        .then(
                            Modifier.clickable { params.wallpaperIndex = i },
                        ),
                ) {
                    Canvas(Modifier.fillMaxSize()) {
                        drawRect(Brush.linearGradient(wallpapers[i]))
                    }
                }
            }
        }
        Spacer(Modifier.height(40.dp))
        LiquidButton(
            onClick = {},
            backdrop = backdrop,
            params = params,
            tint = Color(0xFF0088FF),
        ) {
            BasicText("Preview button", style = TextStyle(color = Color.White, fontWeight = FontWeight.SemiBold))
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
            BasicText(label, style = TextStyle(color = Color.White.copy(0.85f), fontSize = 13.sp))
            BasicText(
                text = String.format(Locale.US, "%.1f", value),
                style = TextStyle(color = Color.White.copy(0.45f), fontSize = 12.sp),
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
