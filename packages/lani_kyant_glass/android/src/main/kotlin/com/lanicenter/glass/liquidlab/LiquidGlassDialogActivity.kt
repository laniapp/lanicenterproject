package com.lanicenter.glass.liquidlab

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.kyant.backdrop.backdrops.layerBackdrop
import com.kyant.backdrop.backdrops.rememberLayerBackdrop
import com.kyant.backdrop.drawBackdrop
import com.kyant.backdrop.effects.blur
import com.kyant.backdrop.effects.colorControls
import com.kyant.backdrop.effects.lens
import com.kyant.backdrop.highlight.Highlight
import com.kyant.shapes.Capsule
import com.kyant.shapes.RoundedRectangle

/**
 * LiquidGlassApp [DialogContent]-style glass confirm. Returns RESULT_OK + confirmed.
 */
class LiquidGlassDialogActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        val title = intent.getStringExtra(EXTRA_TITLE) ?: "Confirm"
        val message = intent.getStringExtra(EXTRA_MESSAGE) ?: ""
        val confirmLabel = intent.getStringExtra(EXTRA_CONFIRM) ?: "Confirm"
        val cancelLabel = intent.getStringExtra(EXTRA_CANCEL) ?: "Cancel"

        setContent {
            DialogScreen(
                title = title,
                message = message,
                confirmLabel = confirmLabel,
                cancelLabel = cancelLabel,
                onConfirm = {
                    setResult(
                        Activity.RESULT_OK,
                        Intent().putExtra(EXTRA_CONFIRMED, true),
                    )
                    finish()
                },
                onCancel = {
                    setResult(
                        Activity.RESULT_OK,
                        Intent().putExtra(EXTRA_CONFIRMED, false),
                    )
                    finish()
                },
            )
        }
    }

    companion object {
        const val EXTRA_TITLE = "title"
        const val EXTRA_MESSAGE = "message"
        const val EXTRA_CONFIRM = "confirmLabel"
        const val EXTRA_CANCEL = "cancelLabel"
        const val EXTRA_CONFIRMED = "confirmed"
        const val REQUEST_CODE = 0x6C67 // 'lg'
    }
}

@Composable
private fun DialogScreen(
    title: String,
    message: String,
    confirmLabel: String,
    cancelLabel: String,
    onConfirm: () -> Unit,
    onCancel: () -> Unit,
) {
    val contentColor = Color.Black
    val accentColor = Color(0xFF0088FF)
    val containerColor = Color(0xFFFAFAFA).copy(alpha = 0.6f)
    val dimColor = Color(0xFF29293A).copy(alpha = 0.23f)

    val backdrop =
        rememberLayerBackdrop {
            drawRect(
                Brush.linearGradient(
                    listOf(Color(0xFF0EA5E9), Color(0xFF6366F1), Color(0xFFEC4899), Color(0xFFF59E0B)),
                    start = Offset.Zero,
                    end = Offset(size.width, size.height),
                ),
            )
            drawContent()
        }

    Box(
        Modifier
            .fillMaxSize()
            .layerBackdrop(backdrop)
            .drawWithContent {
                drawContent()
                drawRect(dimColor)
            },
        contentAlignment = Alignment.Center,
    ) {
        Column(
            Modifier
                .padding(40.dp)
                .drawBackdrop(
                    backdrop = backdrop,
                    shape = { RoundedRectangle(48.dp) },
                    effects = {
                        colorControls(brightness = 0.2f, saturation = 1.5f)
                        blur(16.dp.toPx())
                        lens(24.dp.toPx(), 48.dp.toPx(), depthEffect = true)
                    },
                    highlight = { Highlight.Plain },
                    onDrawSurface = { drawRect(containerColor) },
                )
                .fillMaxWidth(),
        ) {
            BasicText(
                title,
                Modifier.padding(28.dp, 24.dp, 28.dp, 12.dp),
                style = TextStyle(contentColor, 24.sp, FontWeight.Medium),
            )
            if (message.isNotBlank()) {
                BasicText(
                    message,
                    Modifier.padding(24.dp, 12.dp, 24.dp, 12.dp),
                    style = TextStyle(contentColor.copy(alpha = 0.68f), 15.sp),
                    maxLines = 8,
                )
            }
            Row(
                Modifier
                    .padding(24.dp, 12.dp, 24.dp, 24.dp)
                    .fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(16.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Row(
                    Modifier
                        .clip(Capsule())
                        .background(containerColor.copy(alpha = 0.2f))
                        .clickable(onClick = onCancel)
                        .height(48.dp)
                        .weight(1f)
                        .padding(horizontal = 16.dp),
                    horizontalArrangement = Arrangement.Center,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    BasicText(cancelLabel, style = TextStyle(contentColor, 16.sp))
                }
                Row(
                    Modifier
                        .clip(Capsule())
                        .background(accentColor)
                        .clickable(onClick = onConfirm)
                        .height(48.dp)
                        .weight(1f)
                        .padding(horizontal = 16.dp),
                    horizontalArrangement = Arrangement.Center,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    BasicText(
                        confirmLabel,
                        style = TextStyle(Color.White, 16.sp, FontWeight.SemiBold),
                    )
                }
            }
        }
    }
}
