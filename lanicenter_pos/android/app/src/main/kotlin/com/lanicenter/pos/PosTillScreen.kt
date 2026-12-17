package com.lanicenter.pos

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

private val Canvas = Color(0xFFF2F2F7)
private val Ink = Color(0xFF1C1C1E)
private val Secondary = Color(0xFF6B6B70)
private val Indigo = Color(0xFF4F46E5)
private val Danger = Color(0xFFB91C1C)
private val Good = Color(0xFF15803D)

private class PosTillState(val catalog: PosCatalog) {
    var query by mutableStateOf("")
    var categoryId by mutableStateOf<String?>(null)
    var mode by mutableStateOf(PosPriceMode.Retail)
    var lines by mutableStateOf(listOf<TicketLine>())
    var missingPrice by mutableStateOf<String?>(null)
    var pendingRemoveId by mutableStateOf<String?>(null)
    var confirmClear by mutableStateOf(false)
    var showTender by mutableStateOf(false)
    var receivedText by mutableStateOf("")
    var tenderNote by mutableStateOf<String?>(null)

    val quickCash = listOf(250.0, 500.0, 1_000.0, 5_000.0, 10_000.0, 25_000.0, 50_000.0)

    val tabs: List<PosCategory>
        get() {
            val result = mutableListOf<PosCategory>()
            val seen = mutableSetOf<String>()
            for (category in catalog.categories) {
                val name = category.name.trim()
                if (name.isEmpty()) continue
                if (seen.add(category.id)) {
                    result.add(category.copy(name = name))
                }
            }
            for (product in catalog.products) {
                val raw = product.categoryName.trim()
                if (raw.isEmpty()) continue
                val known = result.any { tab ->
                    tab.id == raw || tab.name.equals(raw, ignoreCase = true)
                }
                if (!known && seen.add("name:$raw")) {
                    result.add(PosCategory(raw, raw, Int.MAX_VALUE))
                }
            }
            return result
        }

    val filtered: List<PosProduct>
        get() {
            val tabs = this.tabs
            val needle = query.trim().lowercase()
            return catalog.products.filter { product ->
                if (!matches(product, tabs)) return@filter false
                if (needle.isEmpty()) return@filter true
                product.name.lowercase().contains(needle) || product.barcode.lowercase().contains(needle)
            }
        }

    val subtotal: Double get() = lines.sumOf { it.lineTotal }
    val total: Double get() = PosMoney.roundTotal(subtotal)
    val received: Double get() = receivedText.filter { it.isDigit() }.toDoubleOrNull() ?: 0.0
    val change: Double get() = (received - total).coerceAtLeast(0.0)
    val canFinish: Boolean get() = lines.isNotEmpty() && received + 0.001 >= total
    val filtering: Boolean get() = categoryId != null || query.trim().isNotEmpty()

    fun add(product: PosProduct) {
        val price = product.unitPrice(mode)
        if (price == null) {
            missingPrice = "No price for ${product.displayName}."
            return
        }
        missingPrice = null
        val index = lines.indexOfFirst { it.productId == product.id }
        lines = if (index >= 0) {
            lines.mapIndexed { i, line ->
                if (i == index) line.copy(quantity = line.quantity + 1) else line
            }
        } else {
            lines + TicketLine(product.id, product.displayName, price, 1)
        }
    }

    fun increase(productId: String) {
        lines = lines.map { line ->
            if (line.productId == productId) line.copy(quantity = line.quantity + 1) else line
        }
    }

    fun decrease(productId: String) {
        lines = lines.map { line ->
            if (line.productId == productId && line.quantity > 1) {
                line.copy(quantity = line.quantity - 1)
            } else {
                line
            }
        }
    }

    fun remove(productId: String) {
        lines = lines.filterNot { it.productId == productId }
        pendingRemoveId = null
    }

    fun clearTicket() {
        lines = emptyList()
        pendingRemoveId = null
        confirmClear = false
        tenderNote = null
    }

    fun showAll() {
        query = ""
        categoryId = null
    }

    fun chooseMode(next: PosPriceMode) {
        mode = next
        lines = lines.map { line ->
            val product = catalog.products.firstOrNull { it.id == line.productId } ?: return@map line
            val price = product.unitPrice(next) ?: return@map line
            line.copy(unitPrice = price)
        }
    }

    fun openTender() {
        receivedText = wholeDigits(total)
        tenderNote = null
        showTender = true
    }

    fun setReceived(text: String) {
        receivedText = text.filter { it.isDigit() }
        tenderNote = null
    }

    fun addCash(delta: Double) {
        receivedText = wholeDigits(received + delta)
        tenderNote = null
    }

    fun clearReceived() {
        receivedText = ""
        tenderNote = null
    }

    fun confirmTender() {
        if (!canFinish) return
        tenderNote = "Change ${PosMoney.text(change)} IQD. The sale was not written to the shop database."
    }

    private fun wholeDigits(value: Double): String {
        return kotlin.math.floor(kotlin.math.abs(value) + 0.5).toLong().toString()
    }

    private fun matches(product: PosProduct, tabs: List<PosCategory>): Boolean {
        val selected = categoryId ?: return true
        val tab = tabs.firstOrNull { it.id == selected } ?: return true
        val raw = product.categoryName.trim()
        if (raw == tab.id || raw.equals(tab.name, ignoreCase = true)) return true
        return product.categoryId == tab.id
    }
}

@Composable
fun PosTillScreen(catalog: PosCatalog) {
    val state = remember { PosTillState(catalog) }
    Box(
        Modifier
            .fillMaxSize()
            .background(Canvas),
    ) {
        Column(
            Modifier
                .fillMaxSize()
                .windowInsetsPadding(WindowInsets.safeDrawing)
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            TextBlock("Till", 22.sp, FontWeight.SemiBold, Ink)
            TextBlock("Catalog and ticket", 14.sp, FontWeight.Normal, Secondary)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                PosPriceMode.entries.forEach { mode ->
                    PosChip(mode.label, state.mode == mode) { state.chooseMode(mode) }
                }
            }
            SearchField(state.query, { state.query = it })
            state.missingPrice?.let { TextBlock(it, 13.sp, FontWeight.Normal, Danger) }
            CategoryRow(state)
            BoxWithConstraints(
                Modifier
                    .fillMaxWidth()
                    .weight(1f),
            ) {
                if (maxWidth < 720.dp) {
                    Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        CatalogPane(state, Modifier.weight(1f).fillMaxWidth())
                        TicketPane(state, Modifier.weight(1f).fillMaxWidth())
                    }
                } else {
                    Row(
                        Modifier.fillMaxSize(),
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        CatalogPane(state, Modifier.weight(1f).fillMaxHeight())
                        TicketPane(state, Modifier.weight(1f).fillMaxHeight())
                    }
                }
            }
        }
        AnimatedVisibility(visible = state.showTender) {
            CashTender(state)
        }
    }
}

@Composable
private fun SearchField(value: String, onChange: (String) -> Unit) {
    var focused by remember { mutableStateOf(false) }
    val scale by animateFloatAsState(
        targetValue = if (focused) 1f else 0.16f,
        animationSpec = spring(dampingRatio = 0.78f, stiffness = Spring.StiffnessMediumLow),
        label = "search",
    )
    Column {
        BasicTextField(
            value = value,
            onValueChange = onChange,
            singleLine = true,
            textStyle = TextStyle(color = Ink, fontSize = 16.sp),
            cursorBrush = SolidColor(Indigo),
            modifier = Modifier
                .fillMaxWidth()
                .height(48.dp)
                .clip(RoundedCornerShape(12.dp))
                .background(Color.White)
                .onFocusChanged { focused = it.isFocused },
            decorationBox = { inner ->
                Box(
                    Modifier
                        .fillMaxSize()
                        .padding(horizontal = 12.dp),
                    contentAlignment = Alignment.CenterStart,
                ) {
                    if (value.isEmpty()) {
                        TextBlock("Search for Product", 16.sp, FontWeight.Normal, Secondary)
                    }
                    inner()
                }
            },
        )
        Spacer(Modifier.height(6.dp))
        Box(Modifier.fillMaxWidth().height(2.dp)) {
            Box(
                Modifier
                    .fillMaxHeight()
                    .fillMaxWidth(scale)
                    .align(Alignment.CenterStart)
                    .background(Indigo),
            )
        }
    }
}

@Composable
private fun CategoryRow(state: PosTillState) {
    Row(
        Modifier.horizontalScroll(rememberScrollState()),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        PosChip("All", state.categoryId == null) { state.categoryId = null }
        state.tabs.forEach { tab ->
            PosChip(tab.name, state.categoryId == tab.id) { state.categoryId = tab.id }
        }
    }
}

@Composable
private fun CatalogPane(state: PosTillState, modifier: Modifier) {
    Column(
        modifier
            .clip(RoundedCornerShape(16.dp))
            .background(Color.White)
            .padding(12.dp),
    ) {
        TextBlock("Catalog", 17.sp, FontWeight.SemiBold, Ink)
        Spacer(Modifier.height(8.dp))
        when {
            !state.catalog.opened -> {
                TextBlock(
                    "Catalog was not opened. The shop database was not read.",
                    15.sp,
                    FontWeight.Normal,
                    Secondary,
                )
            }
            state.filtered.isEmpty() -> {
                TextBlock("No products found", 15.sp, FontWeight.Normal, Secondary)
                if (state.filtering) {
                    Spacer(Modifier.height(8.dp))
                    PosTextButton("All", true) { state.showAll() }
                }
            }
            else -> {
                LazyColumn(
                    Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    itemsIndexed(state.filtered, key = { index, product -> "$index:${product.id}" }) { _, product ->
                        ProductRow(product, state.mode) { state.add(product) }
                    }
                }
            }
        }
    }
}

@Composable
private fun ProductRow(product: PosProduct, mode: PosPriceMode, onAdd: () -> Unit) {
    val price = product.unitPrice(mode)
    Row(
        Modifier
            .fillMaxWidth()
            .clickable(onClick = onAdd)
            .padding(vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            TextBlock(product.displayName, 16.sp, FontWeight.SemiBold, Ink, maxLines = 2)
            TextBlock(
                "Stock ${product.stock}",
                13.sp,
                FontWeight.Normal,
                if (product.stock <= 0) Danger else Secondary,
                tabular = true,
            )
        }
        TextBlock(
            if (price == null) "No price" else "${PosMoney.text(price)} IQD",
            16.sp,
            FontWeight.SemiBold,
            if (price == null) Secondary else Indigo,
            tabular = true,
            align = TextAlign.End,
        )
    }
}

@Composable
private fun TicketPane(state: PosTillState, modifier: Modifier) {
    Column(
        modifier
            .clip(RoundedCornerShape(16.dp))
            .background(Color.White)
            .padding(12.dp),
    ) {
        TextBlock("Ticket", 17.sp, FontWeight.SemiBold, Ink)
        Spacer(Modifier.height(8.dp))
        if (state.lines.isEmpty()) {
            TextBlock("Ticket is empty.", 15.sp, FontWeight.Normal, Secondary)
            Spacer(Modifier.weight(1f))
        } else {
            LazyColumn(
                Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                items(state.lines, key = { it.productId }) { line ->
                    LineRow(state, line)
                }
            }
        }
        AmountRow("Subtotal", state.subtotal)
        AmountRow("Total", state.total)
        if (state.confirmClear) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                TextBlock("Clear all lines?", 13.sp, FontWeight.Normal, Ink)
                Spacer(Modifier.weight(1f))
                PosTextButton("No", true) { state.confirmClear = false }
                PosTextButton("Yes", true) { state.clearTicket() }
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Box(Modifier.weight(1f)) {
                PosTextButton("Clear ticket", state.lines.isNotEmpty()) { state.confirmClear = true }
            }
            Box(Modifier.weight(1f)) {
                PosPrimaryButton("Cash", state.lines.isNotEmpty()) { state.openTender() }
            }
        }
    }
}

@Composable
private fun LineRow(state: PosTillState, line: TicketLine) {
    Column(Modifier.fillMaxWidth().padding(vertical = 4.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            TextBlock(line.name, 16.sp, FontWeight.SemiBold, Ink, maxLines = 2, modifier = Modifier.weight(1f))
            TextBlock(
                "${PosMoney.text(line.lineTotal)} IQD",
                16.sp,
                FontWeight.SemiBold,
                Indigo,
                tabular = true,
            )
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            QtyButton("-") { state.decrease(line.productId) }
            TextBlock(
                line.quantity.toString(),
                16.sp,
                FontWeight.SemiBold,
                Ink,
                tabular = true,
                modifier = Modifier.padding(horizontal = 8.dp),
            )
            QtyButton("+") { state.increase(line.productId) }
            Spacer(Modifier.weight(1f))
            if (state.pendingRemoveId == line.productId) {
                PosTextButton("Cancel", true) { state.pendingRemoveId = null }
                PosTextButton("Remove", true) { state.remove(line.productId) }
            } else {
                PosTextButton("Remove", true) { state.pendingRemoveId = line.productId }
            }
        }
    }
}

@Composable
private fun AmountRow(label: String, value: Double) {
    Row(
        Modifier.fillMaxWidth().padding(vertical = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        TextBlock(label, 15.sp, FontWeight.Normal, Secondary)
        Spacer(Modifier.weight(1f))
        TextBlock("${PosMoney.text(value)} IQD", 20.sp, FontWeight.SemiBold, Ink, tabular = true)
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun CashTender(state: PosTillState) {
    Column(
        Modifier
            .fillMaxSize()
            .background(Canvas)
            .windowInsetsPadding(WindowInsets.safeDrawing)
            .imePadding()
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        TextBlock("Cash", 22.sp, FontWeight.SemiBold, Ink)
        TextBlock("${PosMoney.text(state.total)} IQD", 34.sp, FontWeight.SemiBold, Ink, tabular = true)
        TextBlock("Total", 14.sp, FontWeight.Normal, Secondary)
        TextBlock("Amount received (IQD)", 14.sp, FontWeight.SemiBold, Ink)
        BasicTextField(
            value = state.receivedText,
            onValueChange = { state.setReceived(it) },
            singleLine = true,
            textStyle = tabularStyle(22.sp, FontWeight.SemiBold, Ink),
            cursorBrush = SolidColor(Indigo),
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(12.dp))
                .background(Color.White)
                .padding(12.dp),
        )
        TextBlock(
            "Change ${PosMoney.text(state.change)} IQD",
            20.sp,
            FontWeight.SemiBold,
            if (state.canFinish) Good else Secondary,
            tabular = true,
        )
        TextBlock("Quick cash", 14.sp, FontWeight.SemiBold, Ink)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            state.quickCash.forEach { amount ->
                Box(
                    Modifier
                        .clip(RoundedCornerShape(12.dp))
                        .background(Color.White)
                        .clickable { state.addCash(amount) }
                        .padding(horizontal = 12.dp, vertical = 10.dp),
                ) {
                    TextBlock(PosMoney.text(amount), 16.sp, FontWeight.SemiBold, Ink, tabular = true)
                }
            }
        }
        state.tenderNote?.let { TextBlock(it, 16.sp, FontWeight.Normal, Ink) }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Box(Modifier.weight(1f)) { PosTextButton("Clear", true) { state.clearReceived() } }
            Box(Modifier.weight(1f)) { PosTextButton("Close", true) { state.showTender = false } }
        }
        PosPrimaryButton("Complete sale", state.canFinish) { state.confirmTender() }
        TextBlock(
            "Recording a sale is not available from this till.",
            13.sp,
            FontWeight.Normal,
            Secondary,
        )
    }
}

@Composable
private fun PosChip(title: String, selected: Boolean, onClick: () -> Unit) {
    Box(
        Modifier
            .clip(RoundedCornerShape(12.dp))
            .background(if (selected) Indigo else Indigo.copy(alpha = 0.1f))
            .clickable(onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 8.dp),
    ) {
        TextBlock(title, 14.sp, FontWeight.SemiBold, if (selected) Color.White else Ink, maxLines = 1)
    }
}

@Composable
private fun PosPrimaryButton(title: String, enabled: Boolean, onClick: () -> Unit) {
    Box(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(Indigo.copy(alpha = if (enabled) 1f else 0.35f))
            .clickable(enabled = enabled, onClick = onClick)
            .padding(vertical = 14.dp),
        contentAlignment = Alignment.Center,
    ) {
        TextBlock(title, 16.sp, FontWeight.SemiBold, Color.White)
    }
}

@Composable
private fun PosTextButton(title: String, enabled: Boolean, onClick: () -> Unit) {
    Box(
        Modifier
            .clickable(enabled = enabled, onClick = onClick)
            .padding(vertical = 12.dp, horizontal = 8.dp),
        contentAlignment = Alignment.Center,
    ) {
        TextBlock(title, 16.sp, FontWeight.SemiBold, if (enabled) Indigo else Secondary)
    }
}

@Composable
private fun QtyButton(title: String, onClick: () -> Unit) {
    Box(
        Modifier
            .clip(RoundedCornerShape(10.dp))
            .background(Indigo.copy(alpha = 0.1f))
            .clickable(onClick = onClick)
            .width(36.dp)
            .height(36.dp),
        contentAlignment = Alignment.Center,
    ) {
        TextBlock(title, 18.sp, FontWeight.Bold, Indigo)
    }
}

@Composable
private fun TextBlock(
    text: String,
    size: androidx.compose.ui.unit.TextUnit,
    weight: FontWeight,
    color: Color,
    tabular: Boolean = false,
    maxLines: Int = Int.MAX_VALUE,
    align: TextAlign = TextAlign.Start,
    modifier: Modifier = Modifier,
) {
    androidx.compose.foundation.text.BasicText(
        text = text,
        modifier = modifier,
        style = if (tabular) tabularStyle(size, weight, color).copy(textAlign = align) else TextStyle(
            color = color,
            fontSize = size,
            fontWeight = weight,
            textAlign = align,
        ),
        maxLines = maxLines,
        overflow = TextOverflow.Ellipsis,
    )
}

private fun tabularStyle(size: androidx.compose.ui.unit.TextUnit, weight: FontWeight, color: Color): TextStyle {
    return TextStyle(
        color = color,
        fontSize = size,
        fontWeight = weight,
        fontFeatureSettings = "tnum",
    )
}
