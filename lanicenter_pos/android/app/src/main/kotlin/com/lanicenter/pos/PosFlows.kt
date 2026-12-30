package com.lanicenter.pos

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

private val GateCanvas = Color(0xFFF2F2F7)
private val GateInk = Color(0xFF1C1C1E)
private val GateSecondary = Color(0xFF6B6B70)
private val GateIndigo = Color(0xFF4F46E5)
private val GateDanger = Color(0xFFB91C1C)

@Composable
fun PosLoginGate(state: PosTillState) {
    Cover {
        GateText(state.say(PosPhrase.Till), 28.sp, FontWeight.SemiBold, GateInk)
        GateText(state.say(PosPhrase.SignIn), 20.sp, FontWeight.SemiBold, GateInk)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            GateChip(state.say(PosPhrase.SignIn), !state.supplierMode) { state.supplierMode = false }
            GateChip(state.say(PosPhrase.Supplier), state.supplierMode) { state.supplierMode = true }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            PosLanguage.entries.forEach { language ->
                GateChip(language.title(), state.language == language) { state.language = language }
            }
        }
        GateField(state.say(PosPhrase.Username), state.username, false) { state.username = it }
        if (state.challengeId.isEmpty()) {
            GateField(state.say(PosPhrase.Password), state.password, true) { state.password = it }
        } else {
            GateField(state.say(PosPhrase.AuthCode), state.authCode, false) { state.authCode = it }
        }
        state.loginError?.let { GateText(state.say(it), 13.sp, FontWeight.Normal, GateDanger) }
        GateButton(state.say(PosPhrase.SignIn), true) { state.signIn() }
    }
}

@Composable
fun PosVariantGate(state: PosTillState) {
    val product = state.pendingProduct ?: return
    Scrim {
        GateText(state.say(PosPhrase.Photo), 18.sp, FontWeight.SemiBold, GateInk)
        GateText(
            if (product.displayName.isBlank()) state.say(PosPhrase.Unnamed) else product.displayName,
            15.sp,
            FontWeight.Normal,
            GateSecondary,
        )
        product.imagePaths.forEach { path ->
            GateChip(path, state.variantPick == path) { state.variantPick = path }
        }
        if (product.unitsPerPack > 1) {
            GateText(
                "${state.say(PosPhrase.UnitsInPack)} ${product.unitsPerPack}",
                15.sp,
                FontWeight.SemiBold,
                GateInk,
                tabular = true,
            )
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                GateChip(state.say(PosPhrase.Piece), !state.sellPack) { state.sellPack = false }
                GateChip(state.say(PosPhrase.Pack), state.sellPack) { state.sellPack = true }
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            GateButton(state.say(PosPhrase.Cancel), true) { state.pendingProduct = null }
            GateButton(state.say(PosPhrase.Add), true) { state.confirmVariant() }
        }
    }
}

@Composable
fun PosDiscountGate(state: PosTillState) {
    var draft by remember { mutableStateOf(state.discountText) }
    var percent by remember { mutableStateOf(state.discountIsPercent) }
    Scrim {
        GateText(state.say(PosPhrase.Discount), 18.sp, FontWeight.SemiBold, GateInk)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            GateChip(state.say(PosPhrase.Percent), percent) { percent = true }
            GateChip(state.say(PosPhrase.Money), !percent) { percent = false }
        }
        BasicTextField(
            value = draft,
            onValueChange = { draft = it.filter { ch -> ch.isDigit() || ch == '.' } },
            singleLine = true,
            textStyle = TextStyle(color = GateInk, fontSize = 22.sp, fontWeight = FontWeight.SemiBold, fontFeatureSettings = "tnum"),
            cursorBrush = SolidColor(GateIndigo),
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(12.dp))
                .background(Color.White)
                .padding(12.dp),
        )
        GateButton(state.say(PosPhrase.Apply), true) { state.applyDiscount(draft, percent) }
        GateButton(state.say(PosPhrase.ClearDiscount), true) { state.clearDiscount() }
        GateButton(state.say(PosPhrase.Close), true) { state.showDiscount = false }
    }
}

@Composable
fun PosTenderChoiceGate(state: PosTillState) {
    Scrim {
        GateText(state.say(PosPhrase.Payment), 18.sp, FontWeight.SemiBold, GateInk)
        GateText(state.say(PosPhrase.CashOrCredit), 15.sp, FontWeight.Normal, GateSecondary)
        GateButton(state.say(PosPhrase.Cash), true) { state.openTender() }
        GateButton(state.say(PosPhrase.Credit), state.catalog.customers.isNotEmpty()) { state.openCredit() }
        if (state.catalog.customers.isEmpty()) {
            GateText(state.say(PosPhrase.NoCustomers), 13.sp, FontWeight.Normal, GateSecondary)
        }
        GateButton(state.say(PosPhrase.Close), true) { state.showChoice = false }
    }
}

@Composable
fun PosCreditGate(state: PosTillState) {
    Scrim {
        GateText(state.say(PosPhrase.Credit), 18.sp, FontWeight.SemiBold, GateInk)
        GateText(state.say(PosPhrase.Customer), 15.sp, FontWeight.Normal, GateSecondary)
        if (state.catalog.customers.isEmpty()) {
            GateText(state.say(PosPhrase.NoCustomers), 15.sp, FontWeight.Normal, GateSecondary)
        } else {
            Column(Modifier.heightIn(max = 240.dp).verticalScroll(rememberScrollState())) {
                state.catalog.customers.forEach { customer ->
                    GateChip(customer.name, state.customerId == customer.id) { state.customerId = customer.id }
                    Spacer(Modifier.padding(4.dp))
                }
            }
        }
        GateButton(state.say(PosPhrase.CompleteSale), state.customerId != null) { state.confirmCredit() }
        state.saveError?.let { GateText(it, 13.sp, FontWeight.Normal, GateDanger) }
        GateButton(state.say(PosPhrase.Close), true) { state.showCredit = false }
    }
}

@Composable
fun PosReceiptGate(state: PosTillState) {
    val receipt = state.receipt ?: return
    Cover {
        GateText(state.say(PosPhrase.Receipt), 22.sp, FontWeight.SemiBold, GateInk)
        state.sessionName?.let { GateText("${state.say(PosPhrase.Cashier)} $it", 15.sp, FontWeight.Normal, GateSecondary) }
        GateText(
            if (receipt.method == "credit") state.say(PosPhrase.Credit) else state.say(PosPhrase.Cash),
            16.sp,
            FontWeight.SemiBold,
            GateIndigo,
        )
        if (receipt.customerName.isNotEmpty()) {
            GateText("${state.say(PosPhrase.Customer)} ${receipt.customerName}", 15.sp, FontWeight.Normal, GateInk)
        }
        receipt.lines.forEach { line ->
            Row(Modifier.fillMaxWidth()) {
                GateText(
                    if (line.name.isBlank()) state.say(PosPhrase.Unnamed) else line.name,
                    15.sp,
                    FontWeight.Normal,
                    GateInk,
                    modifier = Modifier.weight(1f),
                )
                GateText(
                    "${line.quantity}  ${PosMoney.text(line.lineTotal)} IQD",
                    15.sp,
                    FontWeight.SemiBold,
                    GateInk,
                    tabular = true,
                )
            }
        }
        GateAmount(state.say(PosPhrase.Subtotal), receipt.subtotal)
        if (receipt.discount > 0) GateAmount(state.say(PosPhrase.Discount), receipt.discount)
        GateAmount(state.say(PosPhrase.Total), receipt.total)
        if (receipt.method == "cash") {
            GateAmount(state.say(PosPhrase.AmountReceived), receipt.received)
            GateAmount(state.say(PosPhrase.Change), receipt.change)
        }
        GateText(state.say(PosPhrase.SaleSaved), 15.sp, FontWeight.Normal, GateInk)
        GateText(syncLine(state), 13.sp, FontWeight.Normal, GateSecondary, tabular = true)
        GateButton(state.say(PosPhrase.Close), true) { state.receipt = null }
        GateButton(state.say(PosPhrase.NewTicket), true) { state.clearTicket() }
    }
}

private fun syncLine(state: PosTillState): String {
    val sync = state.catalog.sync
    if (!sync.opened) return state.say(PosPhrase.SyncClosed)
    if (sync.pending == 0) return state.say(PosPhrase.SyncEmpty)
    return "${state.say(PosPhrase.SyncWaiting)} ${sync.pending}"
}

@Composable
private fun Cover(content: @Composable () -> Unit) {
    Column(
        Modifier
            .fillMaxSize()
            .background(GateCanvas)
            .windowInsetsPadding(WindowInsets.safeDrawing)
            .verticalScroll(rememberScrollState())
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) { content() }
}

@Composable
private fun Scrim(content: @Composable () -> Unit) {
    Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.28f)).padding(16.dp)) {
        Column(
            Modifier
                .clip(RoundedCornerShape(16.dp))
                .background(GateCanvas)
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) { content() }
    }
}

@Composable
private fun GateText(
    text: String,
    size: androidx.compose.ui.unit.TextUnit,
    weight: FontWeight,
    color: Color,
    tabular: Boolean = false,
    modifier: Modifier = Modifier,
) {
    BasicText(
        text = text,
        modifier = modifier,
        style = TextStyle(
            color = color,
            fontSize = size,
            fontWeight = weight,
            fontFeatureSettings = if (tabular) "tnum" else null,
        ),
    )
}

@Composable
private fun GateAmount(label: String, value: Double) {
    Row(Modifier.fillMaxWidth()) {
        GateText(label, 15.sp, FontWeight.Normal, GateSecondary, modifier = Modifier.weight(1f))
        GateText("${PosMoney.text(value)} IQD", 18.sp, FontWeight.SemiBold, GateInk, tabular = true)
    }
}

@Composable
private fun GateChip(title: String, selected: Boolean, onClick: () -> Unit) {
    Box(
        Modifier
            .clip(RoundedCornerShape(12.dp))
            .background(if (selected) GateIndigo else GateIndigo.copy(alpha = 0.1f))
            .clickable(onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 8.dp),
    ) {
        GateText(title, 14.sp, FontWeight.SemiBold, if (selected) Color.White else GateInk)
    }
}

@Composable
private fun GateButton(title: String, enabled: Boolean, onClick: () -> Unit) {
    Box(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(GateIndigo.copy(alpha = if (enabled) 1f else 0.35f))
            .clickable(enabled = enabled, onClick = onClick)
            .padding(vertical = 14.dp),
    ) {
        GateText(title, 16.sp, FontWeight.SemiBold, Color.White)
    }
}

@Composable
private fun GateField(label: String, value: String, mask: Boolean, onChange: (String) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        GateText(label, 14.sp, FontWeight.SemiBold, GateInk)
        BasicTextField(
            value = value,
            onValueChange = onChange,
            singleLine = true,
            textStyle = TextStyle(color = GateInk, fontSize = 16.sp),
            cursorBrush = SolidColor(GateIndigo),
            visualTransformation = if (mask) {
                androidx.compose.ui.text.input.PasswordVisualTransformation()
            } else {
                androidx.compose.ui.text.input.VisualTransformation.None
            },
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(12.dp))
                .background(Color.White)
                .padding(12.dp),
        )
    }
}
