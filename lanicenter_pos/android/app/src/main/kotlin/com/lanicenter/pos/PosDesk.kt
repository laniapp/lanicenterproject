package com.lanicenter.pos

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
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

enum class PosDesk {
    Till, Menu, Customers, Debt, Delivery, Report, Barcodes, Settings,
    Dashboard, Products, Inventory, Categories, Accountant, Users, Devices, Server, Labels, Expenditures, Bank,
}

@Composable
fun PosDeskScreen(state: PosTillState) {
    var name by remember { mutableStateOf("") }
    var phone by remember { mutableStateOf("") }
    var address by remember { mutableStateOf("") }
    var editingId by remember { mutableStateOf<String?>(null) }
    var amount by remember { mutableStateOf("") }
    var barcodeQuery by remember { mutableStateOf("") }
    var pushResult by remember { mutableStateOf("") }
    val deliveries = remember(state.desk) { PosShopDatabase.loadDeliveries(state.appContext) }
    val report = remember(state.desk) { PosShopDatabase.loadReport(state.appContext) }
    val barcodes = remember(state.desk) { PosShopDatabase.loadBarcodes(state.appContext) }
    Column(
        Modifier
            .fillMaxSize()
            .background(Color(0xFFF2F2F7))
            .windowInsetsPadding(WindowInsets.safeDrawing)
            .padding(16.dp)
            .verticalScroll(rememberScrollState()),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row {
            BasicText(
                state.say(PosPhrase.Back),
                modifier = Modifier.clickable {
                    state.desk = if (state.desk == PosDesk.Menu) PosDesk.Till else PosDesk.Menu
                },
                style = TextStyle(color = Color(0xFF4F46E5), fontSize = 16.sp, fontWeight = FontWeight.SemiBold),
            )
        }
        when (state.desk) {
            PosDesk.Menu -> {
                deskButton(state, PosDesk.Till, PosPhrase.Till)
                deskButton(state, PosDesk.Customers, PosPhrase.Customers)
                deskButton(state, PosDesk.Debt, PosPhrase.Credit)
                deskButton(state, PosDesk.Delivery, PosPhrase.Delivery)
                deskButton(state, PosDesk.Report, PosPhrase.Report)
                deskButton(state, PosDesk.Barcodes, PosPhrase.Barcodes)
                deskButton(state, PosDesk.Settings, PosPhrase.Settings)
                deskButton(state, PosDesk.Dashboard, PosPhrase.Report)
                deskButton(state, PosDesk.Products, PosPhrase.Catalog)
                deskButton(state, PosDesk.Inventory, PosPhrase.Stock)
                deskButton(state, PosDesk.Categories, PosPhrase.Customers)
                deskButton(state, PosDesk.Accountant, PosPhrase.Report)
                deskButton(state, PosDesk.Users, PosPhrase.Cashier)
                deskButton(state, PosDesk.Devices, PosPhrase.Settings)
                deskButton(state, PosDesk.Server, PosPhrase.Settings)
                deskButton(state, PosDesk.Labels, PosPhrase.Barcodes)
                deskButton(state, PosDesk.Expenditures, PosPhrase.Money)
                deskButton(state, PosDesk.Bank, PosPhrase.Money)
            }
            PosDesk.Customers -> {
                deskField(state.say(PosPhrase.Customers), name) { name = it }
                deskField(state.say(PosPhrase.Phone), phone) { phone = it }
                deskField(state.say(PosPhrase.Address), address) { address = it }
                if (name.isNotBlank() && phone.isNotBlank()) {
                    BasicText(
                        state.say(PosPhrase.Save),
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .background(Color(0xFF4F46E5))
                            .clickable {
                                val debt = state.catalog.customers.firstOrNull { it.id == editingId }?.totalDebt ?: 0.0
                                if (PosShopDatabase.saveCustomer(state.appContext, editingId, name, phone, address, debt)) {
                                    state.catalog = PosShopDatabase.load(state.appContext)
                                    name = ""
                                    phone = ""
                                    address = ""
                                    editingId = null
                                }
                            }
                            .padding(14.dp),
                        style = TextStyle(color = Color.White, fontWeight = FontWeight.SemiBold),
                    )
                }
                state.catalog.customers.forEach { customer ->
                    Column(
                        Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .background(Color.White)
                            .clickable {
                                editingId = customer.id
                                name = customer.name
                                phone = customer.phone
                                address = customer.address
                            }
                            .padding(12.dp),
                    ) {
                        BasicText(customer.name, style = TextStyle(fontWeight = FontWeight.SemiBold, fontSize = 16.sp))
                        BasicText(customer.phone, style = TextStyle(color = Color(0xFF6B6B70)))
                        BasicText(
                            "${PosMoney.text(customer.totalDebt)} IQD",
                            style = TextStyle(color = Color(0xFF4F46E5), fontFeatureSettings = "tnum"),
                        )
                    }
                }
            }
            PosDesk.Debt -> {
                deskField("0", amount) { amount = it.filter { ch -> ch.isDigit() } }
                state.catalog.customers.forEach { customer ->
                    Column(
                        Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(Color.White).padding(12.dp),
                    ) {
                        BasicText(customer.name, style = TextStyle(fontWeight = FontWeight.SemiBold))
                        BasicText(
                            "${PosMoney.text(customer.totalDebt)} IQD",
                            style = TextStyle(color = Color(0xFF4F46E5), fontFeatureSettings = "tnum"),
                        )
                        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            BasicText(
                                state.say(PosPhrase.PaymentReceived),
                                modifier = Modifier.clickable {
                                    val value = amount.toDoubleOrNull() ?: 0.0
                                    if (PosShopDatabase.adjustDebt(state.appContext, customer.id, value, true)) {
                                        state.catalog = PosShopDatabase.load(state.appContext)
                                        amount = ""
                                    }
                                },
                                style = TextStyle(color = Color(0xFF4F46E5), fontWeight = FontWeight.SemiBold),
                            )
                            BasicText(
                                state.say(PosPhrase.NewDebt),
                                modifier = Modifier.clickable {
                                    val value = amount.toDoubleOrNull() ?: 0.0
                                    if (PosShopDatabase.adjustDebt(state.appContext, customer.id, value, false)) {
                                        state.catalog = PosShopDatabase.load(state.appContext)
                                        amount = ""
                                    }
                                },
                                style = TextStyle(color = Color(0xFF4F46E5), fontWeight = FontWeight.SemiBold),
                            )
                        }
                    }
                }
            }
            PosDesk.Delivery -> {
                if (deliveries.isEmpty()) {
                    BasicText(state.say(PosPhrase.NoProducts), style = TextStyle(color = Color(0xFF6B6B70)))
                }
                deliveries.forEach { row ->
                    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(Color.White).padding(12.dp)) {
                        BasicText(row.customerName, style = TextStyle(fontWeight = FontWeight.SemiBold))
                        BasicText(row.status, style = TextStyle(color = Color(0xFF6B6B70)))
                        BasicText("${PosMoney.text(row.total)} IQD", style = TextStyle(color = Color(0xFF4F46E5), fontFeatureSettings = "tnum"))
                    }
                }
            }
            PosDesk.Report -> {
                BasicText("${report.count}", style = TextStyle(fontSize = 32.sp, fontWeight = FontWeight.SemiBold, fontFeatureSettings = "tnum"))
                BasicText("${state.say(PosPhrase.Cash)} ${PosMoney.text(report.cash)} IQD", style = TextStyle(fontFeatureSettings = "tnum", fontSize = 18.sp))
                BasicText("${state.say(PosPhrase.Credit)} ${PosMoney.text(report.credit)} IQD", style = TextStyle(fontFeatureSettings = "tnum", fontSize = 18.sp))
            }
            PosDesk.Barcodes -> {
                deskField(state.say(PosPhrase.Search), barcodeQuery) { barcodeQuery = it }
                val q = barcodeQuery.trim().lowercase()
                barcodes.filter { q.isEmpty() || it.name.lowercase().contains(q) || it.barcode.lowercase().contains(q) }.forEach { row ->
                    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(Color.White).padding(12.dp)) {
                        BasicText(row.name.ifBlank { state.say(PosPhrase.Unnamed) }, style = TextStyle(fontWeight = FontWeight.SemiBold))
                        BasicText(row.barcode.ifBlank { state.say(PosPhrase.NoPrice) }, style = TextStyle(color = Color(0xFF4F46E5), fontFeatureSettings = "tnum"))
                    }
                }
            }
            PosDesk.Settings -> {
                BasicText(syncText(state), style = TextStyle(color = Color(0xFF6B6B70), fontFeatureSettings = "tnum"))
                BasicText(
                    state.say(PosPhrase.PushSync),
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(12.dp))
                        .background(Color(0xFF4F46E5))
                        .clickable {
                            pushResult = PosShopDatabase.pushOutbox(state.appContext)
                            state.catalog = PosShopDatabase.load(state.appContext)
                        }
                        .padding(14.dp),
                    style = TextStyle(color = Color.White, fontWeight = FontWeight.SemiBold),
                )
                if (pushResult.isNotEmpty()) {
                    BasicText(pushResult, style = TextStyle(color = Color(0xFF6B6B70)))
                }
            }
            PosDesk.Dashboard, PosDesk.Products, PosDesk.Inventory, PosDesk.Categories,
            PosDesk.Accountant, PosDesk.Users, PosDesk.Devices, PosDesk.Server,
            PosDesk.Labels, PosDesk.Expenditures, PosDesk.Bank -> PosOfficePage(state)
            PosDesk.Till -> Unit
        }
    }
}

@Composable
fun PosOfficePage(state: PosTillState) {
    var name by remember { mutableStateOf("") }
    var extra by remember { mutableStateOf("") }
    var amount by remember { mutableStateOf("") }
    var csv by remember { mutableStateOf("") }
    var message by remember { mutableStateOf("") }
    var tick by remember { mutableStateOf(0) }
    val kind = state.desk.name.lowercase()
    val lines = remember(state.desk, tick) {
        when (state.desk) {
            PosDesk.Devices -> PosShopDatabase.officeDevices(state.appContext)
            PosDesk.Server -> PosShopDatabase.officeServer()
            else -> PosShopDatabase.officeLines(state.appContext, kind)
        }
    }
    fun act(action: String) {
        message = PosShopDatabase.officeAct(state.appContext, action, name, extra, amount, state.sessionUserId)
        tick += 1
    }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (message.isNotEmpty()) {
            BasicText(message, modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(Color.White).padding(12.dp), style = TextStyle(color = Color(0xFF1C1C1E), fontSize = 15.sp))
        }
        val showFields = state.desk == PosDesk.Products || state.desk == PosDesk.Categories || state.desk == PosDesk.Users || state.desk == PosDesk.Bank || state.desk == PosDesk.Expenditures || state.desk == PosDesk.Inventory || state.desk == PosDesk.Devices || state.desk == PosDesk.Labels
        if (showFields) {
            val firstLabel = when (state.desk) {
                PosDesk.Expenditures -> "Amount"
                PosDesk.Inventory -> "Barcode or name"
                PosDesk.Devices -> "Device id"
                PosDesk.Labels -> "Barcode"
                PosDesk.Bank -> "Account name or id"
                else -> "Name"
            }
            deskField(firstLabel, if (state.desk == PosDesk.Expenditures) amount else name) {
                if (state.desk == PosDesk.Expenditures) amount = it else name = it
            }
            if (state.desk == PosDesk.Products || state.desk == PosDesk.Users || state.desk == PosDesk.Inventory || state.desk == PosDesk.Bank || state.desk == PosDesk.Expenditures) {
                val second = when (state.desk) {
                    PosDesk.Products -> "Barcode"
                    PosDesk.Users -> "Password"
                    PosDesk.Inventory -> "damage, loss, found, or correction"
                    PosDesk.Bank -> "Note"
                    else -> "Vendor"
                }
                deskField(second, extra) { extra = it }
            }
            if (state.desk == PosDesk.Products || state.desk == PosDesk.Bank || state.desk == PosDesk.Inventory) {
                deskField(if (state.desk == PosDesk.Inventory) "Qty change" else "0", amount) { amount = it }
            }
            if (state.desk == PosDesk.Expenditures) deskField("Expenditure id", name) { name = it }
            if (state.desk == PosDesk.Products) deskField("CSV", csv) { csv = it }
        }
        when (state.desk) {
            PosDesk.Products -> {
                officeButton(state.say(PosPhrase.Save), name.isNotBlank()) {
                    if (PosShopDatabase.officeSave(state.appContext, kind, name, extra, amount.toDoubleOrNull() ?: 0.0)) {
                        message = "Saved."
                        tick += 1
                    }
                }
                officeButton("Edit", extra.isNotBlank() && name.isNotBlank()) { act("edit") }
                officeButton("Delete", extra.isNotBlank()) { act("delete-product") }
                officeButton("Import CSV", csv.isNotBlank()) {
                    message = PosShopDatabase.officeAct(state.appContext, "csv", csv, "", "", state.sessionUserId)
                    tick += 1
                }
            }
            PosDesk.Inventory -> officeButton("Post", name.isNotBlank() && amount.trim().toIntOrNull() != null) { act("adjust") }
            PosDesk.Categories -> {
                officeButton(state.say(PosPhrase.Save), name.isNotBlank()) {
                    if (PosShopDatabase.officeSave(state.appContext, kind, name, extra, 0.0)) {
                        message = "Saved."
                        tick += 1
                    }
                }
                officeButton("Delete", name.isNotBlank()) { act("delete-category") }
                officeButton("Clear unused", true) { act("clear-categories") }
            }
            PosDesk.Users -> officeButton(state.say(PosPhrase.Save), name.isNotBlank() && extra.isNotBlank()) {
                message = PosShopDatabase.officeNotice("users") ?: "The password hash is not available."
            }
            PosDesk.Devices -> {
                officeButton("Wipe", name.isNotBlank()) { act("wipe") }
                officeButton("Resync", name.isNotBlank()) { act("resync") }
                officeButton("Block", name.isNotBlank()) { act("block") }
            }
            PosDesk.Labels -> officeButton("Print", name.isNotBlank()) { act("print") }
            PosDesk.Expenditures -> {
                officeButton(state.say(PosPhrase.Save), (amount.toDoubleOrNull() ?: 0.0) > 0) {
                    if (PosShopDatabase.officeSave(state.appContext, kind, name, extra, amount.toDoubleOrNull() ?: 0.0)) {
                        message = "Saved."
                        tick += 1
                    }
                }
                officeButton("Delete", name.isNotBlank()) { act("delete-expenditure") }
            }
            PosDesk.Bank -> {
                officeButton(state.say(PosPhrase.Save), name.isNotBlank()) {
                    if (PosShopDatabase.officeSave(state.appContext, kind, name, extra, amount.toDoubleOrNull() ?: 0.0)) {
                        message = "Saved."
                        tick += 1
                    }
                }
                officeButton("Receive", name.isNotBlank() && (amount.toDoubleOrNull() ?: 0.0) > 0) { act("receive") }
                officeButton("Send", name.isNotBlank() && (amount.toDoubleOrNull() ?: 0.0) > 0) { act("send") }
            }
            else -> Unit
        }
        lines.forEach { line ->
            BasicText(
                line,
                modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(Color.White).padding(12.dp),
                style = TextStyle(color = Color(0xFF1C1C1E), fontSize = 15.sp, fontFeatureSettings = "tnum"),
            )
        }
    }
}

@Composable
private fun officeButton(title: String, enabled: Boolean, onClick: () -> Unit) {
    BasicText(
        title,
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(Color(0xFF4F46E5).copy(alpha = if (enabled) 1f else 0.35f))
            .clickable(enabled = enabled, onClick = onClick)
            .padding(14.dp),
        style = TextStyle(color = Color.White, fontWeight = FontWeight.SemiBold),
    )
}

@Composable
private fun deskButton(state: PosTillState, desk: PosDesk, phrase: PosPhrase) {
    BasicText(
        state.say(phrase),
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(Color.White)
            .clickable { state.desk = desk }
            .padding(14.dp),
        style = TextStyle(fontWeight = FontWeight.SemiBold, fontSize = 16.sp, color = Color(0xFF1C1C1E)),
    )
}

@Composable
private fun deskField(label: String, value: String, onChange: (String) -> Unit) {
    BasicTextField(
        value = value,
        onValueChange = onChange,
        singleLine = true,
        textStyle = TextStyle(fontSize = 16.sp, color = Color(0xFF1C1C1E)),
        cursorBrush = SolidColor(Color(0xFF4F46E5)),
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(Color.White)
            .padding(12.dp),
        decorationBox = { inner ->
            if (value.isEmpty()) BasicText(label, style = TextStyle(color = Color(0xFF6B6B70)))
            inner()
        },
    )
}

private fun syncText(state: PosTillState): String {
    val sync = state.catalog.sync
    if (!sync.opened) return state.say(PosPhrase.SyncClosed)
    if (sync.pending == 0) return state.say(PosPhrase.SyncEmpty)
    return "${state.say(PosPhrase.SyncWaiting)} ${sync.pending}"
}

