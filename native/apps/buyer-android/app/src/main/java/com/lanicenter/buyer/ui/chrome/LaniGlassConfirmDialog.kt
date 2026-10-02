package com.lanicenter.buyer.ui.chrome

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.lanicenter.buyer.ui.theme.LaniColors

/** Lani confirm dialog — same labels/flow as Flutter showLaniGlassConfirm. */
@Composable
fun LaniGlassConfirmDialog(
    title: String,
    message: String,
    confirmLabel: String,
    cancelLabel: String,
    onConfirm: () -> Unit,
    onDismiss: () -> Unit,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        shape = RoundedCornerShape(28.dp),
        containerColor = LaniColors.surface,
        title = {
            Text(title, fontWeight = FontWeight.Bold, fontSize = 20.sp, color = LaniColors.ink)
        },
        text = {
            if (message.isNotBlank()) {
                Text(message, fontSize = 14.sp, color = LaniColors.ink2.copy(alpha = 0.75f))
            }
        },
        confirmButton = {
            TextButton(onClick = onConfirm) {
                Text(confirmLabel, color = LaniColors.primary, fontWeight = FontWeight.SemiBold)
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text(cancelLabel, color = LaniColors.ink2)
            }
        },
        modifier = Modifier.fillMaxWidth(),
    )
}
