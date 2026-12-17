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
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed as gridIndexed
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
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
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.LayoutDirection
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

class PosTillState(initialCatalog: PosCatalog, val appContext: android.content.Context) {
    var catalog by mutableStateOf(initialCatalog)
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
    var language by mutableStateOf(PosLanguage.En)
    var username by mutableStateOf("")
    var password by mutableStateOf("")
    var loginError by mutableStateOf<PosPhrase?>(null)
    var sessionName by mutableStateOf<String?>(null)
    var sessionUserId by mutableStateOf<String?>(null)
    var sessionRole by mutableStateOf("")
    var saveError by mutableStateOf<String?>(null)
    var desk by mutableStateOf(PosDesk.Till)
    var supplierMode by mutableStateOf(false)
    var challengeId by mutableStateOf("")
    var authCode by mutableStateOf("")
    var showChoice by mutableStateOf(false)
    var showCredit by mutableStateOf(false)
    var showDiscount by mutableStateOf(false)
    var customerId by mutableStateOf<String?>(null)
    var pendingProduct by mutableStateOf<PosProduct?>(null)
    var variantPick by mutableStateOf("")
    var sellPack by mutableStateOf(false)
    var discountText by mutableStateOf("")
    var discountIsPercent by mutableStateOf(true)
    var receipt by mutableStateOf<PosReceipt?>(null)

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
    val discountAmount: Double
        get() {
            val raw = discountText.toDoubleOrNull() ?: 0.0
            return if (discountIsPercent) {
                (subtotal * raw.coerceAtMost(100.0) / 100.0).coerceAtMost(subtotal)
            } else {
                raw.coerceIn(0.0, subtotal)
            }
        }
    val total: Double get() = PosMoney.roundTotal((subtotal - discountAmount).coerceAtLeast(0.0))
    val received: Double get() = receivedText.filter { it.isDigit() }.toDoubleOrNull() ?: 0.0
    val change: Double get() = (received - total).coerceAtLeast(0.0)
    val canFinish: Boolean get() = lines.isNotEmpty() && received + 0.001 >= total
    val filtering: Boolean get() = categoryId != null || query.trim().isNotEmpty()

    fun say(phrase: PosPhrase): String = PosCopy.text(phrase, language)

    fun signIn() {
        if (supplierMode) {
            signInSupplier()
            return
        }
        val user = username.trim()
        if (user.isEmpty() || password.isEmpty()) {
            loginError = PosPhrase.FillFields
            return
        }
        if (!catalog.opened) {
            loginError = PosPhrase.DbClosed
            return
        }
        val match = catalog.users.firstOrNull { it.username.equals(user, ignoreCase = true) }
        if (match == null) {
            loginError = PosPhrase.BadLogin
            return
        }
        if (match.password.startsWith("\$2a\$") || match.password.startsWith("\$2b\$") || match.password.startsWith("\$2y\$")) {
            loginError = PosPhrase.HashLogin
            return
        }
        if (match.password != password) {
            loginError = PosPhrase.BadLogin
            return
        }
        sessionName = match.name.trim().ifEmpty { match.username }
        sessionUserId = match.id
        sessionRole = match.role
        password = ""
        loginError = null
    }

    fun signInSupplier() {
        val ident = username.trim()
        if (ident.isEmpty() || (challengeId.isEmpty() && password.isEmpty()) || (challengeId.isNotEmpty() && authCode.isEmpty())) {
            loginError = PosPhrase.FillFields
            return
        }
        val body = PosShopDatabase.supplierLogin(
            ident,
            password,
            if (challengeId.isEmpty()) null else authCode,
            if (challengeId.isEmpty()) null else challengeId,
        )
        if (body.optBoolean("requires2FA")) {
            challengeId = body.optString("challengeId")
            loginError = null
            return
        }
        if (!body.optBoolean("_ok") || !body.has("accessToken")) {
            loginError = PosPhrase.BadLogin
            return
        }
        val user = body.optJSONObject("user")
        val token = body.optString("accessToken")
        appContext.getSharedPreferences("FlutterSharedPreferences", android.content.Context.MODE_PRIVATE)
            .edit()
            .putString("flutter.cloudAccessToken", token)
            .putString("flutter.cloudRefreshToken", body.optString("refreshToken"))
            .apply()
        sessionName = user?.optString("name").orEmpty().ifBlank { ident }
        sessionUserId = user?.optString("id").orEmpty().ifBlank { ident }
        sessionRole = "admin"
        password = ""
        authCode = ""
        loginError = null
    }

    fun signOut() {
        desk = PosDesk.Till
        sessionName = null
        sessionUserId = null
        sessionRole = ""
        password = ""
        loginError = null
        clearTicket()
    }

    fun add(product: PosProduct) {
        if (product.unitPrice(mode) == null) {
            missingPrice = product.displayName
            return
        }
        missingPrice = null
        if (product.imagePaths.size > 1 || product.unitsPerPack > 1) {
            pendingProduct = product
            variantPick = product.imagePaths.firstOrNull().orEmpty()
            sellPack = false
            return
        }
        commit(product, product.imagePaths.firstOrNull().orEmpty(), false)
    }

    fun confirmVariant() {
        val product = pendingProduct ?: return
        commit(product, variantPick, sellPack && product.unitsPerPack > 1)
        pendingProduct = null
    }

    fun increase(lineId: String) {
        lines = lines.map { line ->
            if (line.id != lineId) line
            else line.copy(quantity = line.quantity + if (line.soldAsPack) line.unitsPerPack.coerceAtLeast(1) else 1)
        }
    }

    fun decrease(lineId: String) {
        lines = lines.map { line ->
            if (line.id != lineId) return@map line
            val step = if (line.soldAsPack) line.unitsPerPack.coerceAtLeast(1) else 1
            if (line.quantity > step) line.copy(quantity = line.quantity - step) else line
        }
    }

    fun remove(lineId: String) {
        lines = lines.filterNot { it.id == lineId }
        pendingRemoveId = null
    }

    fun clearTicket() {
        lines = emptyList()
        pendingRemoveId = null
        confirmClear = false
        tenderNote = null
        receipt = null
        discountText = ""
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

    fun openPayment() {
        if (lines.isEmpty()) return
        showChoice = true
    }

    fun openTender() {
        showChoice = false
        receivedText = wholeDigits(total)
        tenderNote = null
        showTender = true
    }

    fun openCredit() {
        showChoice = false
        customerId = catalog.customers.firstOrNull()?.id
        showCredit = true
    }

    fun confirmCredit() {
        val customer = catalog.customers.firstOrNull { it.id == customerId } ?: return
        if (lines.isEmpty()) return
        val saved = PosShopDatabase.saveSale(appContext, saleInput("debt", customer.id, customer.name, 0.0, 0.0))
        if (saved == null) {
            saveError = say(PosPhrase.NotRecorded)
            return
        }
        val built = snapshot("credit", customer.name, 0.0, 0.0)
        finishSavedSale(built)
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
        val saved = PosShopDatabase.saveSale(
            appContext,
            saleInput("cash", null, say(PosPhrase.CashCustomer), received, change),
        )
        if (saved == null) {
            saveError = say(PosPhrase.NotRecorded)
            return
        }
        val built = snapshot("cash", say(PosPhrase.CashCustomer), received, change)
        finishSavedSale(built)
    }

    private fun saleInput(
        method: String,
        customer: String?,
        customerName: String,
        paid: Double,
        changeDue: Double,
    ): PosSaleInput {
        return PosSaleInput(
            method = method,
            customerId = customer,
            customerName = customerName,
            userId = sessionUserId ?: "unknown",
            lines = lines.map {
                PosSaleLineInput(
                    productId = it.productId,
                    name = it.name.ifBlank { it.productId },
                    quantity = it.quantity,
                    unitPrice = it.unitPrice,
                    variant = it.variant,
                )
            },
            subtotal = subtotal,
            discount = discountAmount,
            amountPaid = paid,
            changeDue = changeDue,
            debtAmount = total,
            allowOversell = sessionRole == "admin",
        )
    }

    private fun finishSavedSale(built: PosReceipt) {
        lines = emptyList()
        discountText = ""
        pendingRemoveId = null
        confirmClear = false
        tenderNote = null
        showTender = false
        showCredit = false
        showChoice = false
        saveError = null
        catalog = PosShopDatabase.load(appContext)
        receipt = built
    }

    fun applyDiscount(text: String, percent: Boolean) {
        discountText = text.filter { it.isDigit() || it == '.' }
        discountIsPercent = percent
        showDiscount = false
    }

    fun clearDiscount() {
        discountText = ""
        showDiscount = false
    }

    private fun commit(product: PosProduct, variant: String, asPack: Boolean) {
        val price = product.unitPrice(mode) ?: return
        val qty = if (asPack) product.unitsPerPack.coerceAtLeast(1) else 1
        val key = "${product.id}|$variant|$asPack"
        val index = lines.indexOfFirst { it.id == key }
        lines = if (index >= 0) {
            lines.mapIndexed { i, line -> if (i == index) line.copy(quantity = line.quantity + qty) else line }
        } else {
            lines + TicketLine(
                productId = product.id,
                name = product.displayName,
                unitPrice = price,
                quantity = qty,
                variant = variant,
                unitsPerPack = product.unitsPerPack,
                soldAsPack = asPack,
            )
        }
    }

    private fun snapshot(method: String, customer: String, paid: Double, changeDue: Double): PosReceipt {
        return PosReceipt(method, customer, paid, changeDue, lines, subtotal, discountAmount, total)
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
    val appContext = androidx.compose.ui.platform.LocalContext.current.applicationContext
    val state = remember { PosTillState(catalog, appContext) }
    CompositionLocalProvider(
        LocalLayoutDirection provides if (state.language.rtl) LayoutDirection.Rtl else LayoutDirection.Ltr,
    ) {
    Box(
        Modifier
            .fillMaxSize()
            .background(Canvas),
    ) {
        if (state.desk != PosDesk.Till) {
            PosDeskScreen(state)
        } else Column(
            Modifier
                .fillMaxSize()
                .windowInsetsPadding(WindowInsets.safeDrawing)
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                PosTextButton(state.say(PosPhrase.Menu), true) { state.desk = PosDesk.Menu }
            }
            TextBlock(state.say(PosPhrase.Till), 22.sp, FontWeight.SemiBold, Ink)
            TextBlock("Catalog and ticket", 14.sp, FontWeight.Normal, Secondary)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                PosPriceMode.entries.forEach { mode ->
                    PosChip(mode.label, state.mode == mode) { state.chooseMode(mode) }
                }
            }
            SearchField(state.query, { state.query = it })
            state.missingPrice?.let {
                TextBlock("${state.say(PosPhrase.NoPrice)} $it", 13.sp, FontWeight.Normal, Danger)
            }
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
        if (state.sessionName == null) PosLoginGate(state)
        if (state.pendingProduct != null) PosVariantGate(state)
        if (state.showDiscount) PosDiscountGate(state)
        if (state.showChoice) PosTenderChoiceGate(state)
        if (state.showCredit) PosCreditGate(state)
        if (state.receipt != null) PosReceiptGate(state)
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
        PosChip(state.say(PosPhrase.All), state.categoryId == null) { state.categoryId = null }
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
        TextBlock(state.say(PosPhrase.Catalog), 17.sp, FontWeight.SemiBold, Ink)
        Spacer(Modifier.height(8.dp))
        when {
            !state.catalog.opened -> {
                TextBlock(state.say(PosPhrase.CatalogClosed), 15.sp, FontWeight.Normal, Secondary)
            }
            state.filtered.isEmpty() -> {
                TextBlock(state.say(PosPhrase.NoProducts), 15.sp, FontWeight.Normal, Secondary)
                if (state.filtering) {
                    Spacer(Modifier.height(8.dp))
                    PosTextButton(state.say(PosPhrase.All), true) { state.showAll() }
                }
            }
            else -> {
                LazyVerticalGrid(
                    columns = GridCells.Fixed(2),
                    modifier = Modifier.weight(1f),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    gridIndexed(state.filtered, key = { index, product -> "$index:${product.id}" }) { _, product ->
                        ProductTile(state, product) { state.add(product) }
                    }
                }
            }
        }
    }
}

@Composable
private fun ProductTile(state: PosTillState, product: PosProduct, onAdd: () -> Unit) {
    val price = product.unitPrice(state.mode)
    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(Indigo.copy(alpha = 0.06f))
            .clickable(onClick = onAdd)
            .padding(10.dp),
    ) {
        TextBlock(
            if (product.displayName.isBlank()) state.say(PosPhrase.Unnamed) else product.displayName,
            15.sp,
            FontWeight.SemiBold,
            Ink,
            maxLines = 2,
        )
        TextBlock(
            "${state.say(PosPhrase.Stock)} ${product.stock}",
            12.sp,
            FontWeight.Normal,
            if (product.stock <= 0) Danger else Secondary,
            tabular = true,
        )
        if (product.unitsPerPack > 1) {
            TextBlock(
                "${state.say(PosPhrase.UnitsInPack)} ${product.unitsPerPack}",
                12.sp,
                FontWeight.Normal,
                Secondary,
                tabular = true,
            )
        }
        TextBlock(
            if (price == null) state.say(PosPhrase.NoPrice) else "${PosMoney.text(price)} IQD",
            15.sp,
            FontWeight.SemiBold,
            if (price == null) Secondary else Indigo,
            tabular = true,
        )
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
            TextBlock(state.say(PosPhrase.TicketEmpty), 15.sp, FontWeight.Normal, Secondary)
            Spacer(Modifier.weight(1f))
        } else {
            LazyColumn(
                Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                items(state.lines, key = { it.id }) { line ->
                    LineRow(state, line)
                }
            }
        }
        AmountRow(state.say(PosPhrase.Subtotal), state.subtotal)
        if (state.discountAmount > 0) AmountRow(state.say(PosPhrase.Discount), state.discountAmount)
        PosTextButton(state.say(PosPhrase.Discount), true) { state.showDiscount = true }
        AmountRow(state.say(PosPhrase.Total), state.total)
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
                PosPrimaryButton(state.say(PosPhrase.Payment), state.lines.isNotEmpty()) { state.openPayment() }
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
            QtyButton("-") { state.decrease(line.id) }
            TextBlock(
                line.quantity.toString(),
                16.sp,
                FontWeight.SemiBold,
                Ink,
                tabular = true,
                modifier = Modifier.padding(horizontal = 8.dp),
            )
            QtyButton("+") { state.increase(line.id) }
            Spacer(Modifier.weight(1f))
            if (state.pendingRemoveId == line.id) {
                PosTextButton(state.say(PosPhrase.Cancel), true) { state.pendingRemoveId = null }
                PosTextButton(state.say(PosPhrase.Remove), true) { state.remove(line.id) }
            } else {
                PosTextButton(state.say(PosPhrase.Remove), true) { state.pendingRemoveId = line.id }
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
        state.saveError?.let { TextBlock(it, 13.sp, FontWeight.Normal, Danger) }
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
