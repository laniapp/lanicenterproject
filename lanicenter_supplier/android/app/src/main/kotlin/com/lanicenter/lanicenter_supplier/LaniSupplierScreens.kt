package com.lanicenter.supplier

import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateIntAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch

private val Canvas = Color(0xFFF2F2F7)
private val Emerald = Color(0xFF0F766E)
private val EmeraldPressed = Color(0xFF115E59)
private val Danger = Color(0xFFDC2626)
private val Ink = Color(0xFF000000)
private val Ink2 = Color(0xFF3C3C43)
private val Shimmer = Color(0xFFD8D8DE)
private val Tabular = TextStyle(fontFeatureSettings = "tnum")

@Composable
fun LaniSupplierRoot(model: LaniSupplierModel) {
    MaterialTheme(
        colorScheme = lightColorScheme(
            primary = Emerald,
            onPrimary = Color.White,
            background = Canvas,
            surface = Color.White,
        ),
    ) {
        CompositionLocalProvider(
            LocalLayoutDirection provides if (model.rtl) LayoutDirection.Rtl else LayoutDirection.Ltr,
        ) {
            Box(Modifier.fillMaxSize().background(Canvas)) {
                when (model.flow) {
                    "splash" -> LaniSplashScreen(model)
                    "login" -> LaniLoginScreen(model)
                    "orders" -> LaniOrdersScreen(model)
                    "catalog" -> LaniCatalogScreen(model)
                    "finance" -> LaniFinanceScreen(model)
                    "profile" -> LaniProfileScreen(model)
                    "hub" -> if (model.showCounter) LaniCounterScreen(model) else LaniHubScreen(model)
                    else -> LaniDeskScreen(model)
                }
                if (model.payOpen) {
                    LaniPaySheet(model)
                }
                if (model.ticketOpen) {
                    LaniTicketSheet(model)
                }
            }
        }
    }
}

@Composable
private fun LaniHubScreen(model: LaniSupplierModel) {
    val scope = rememberCoroutineScope()
    LaunchedEffect(Unit) { model.loadHub() }
    Column(
        Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text(model.t("nav_dashboard"), fontSize = 28.sp, fontWeight = FontWeight.Bold, color = Ink)
        if (model.loadingHub && model.stats == null) {
            LaniSkeleton(4)
        } else if (model.hubError != null && model.stats == null) {
            LaniMessage(model.t(model.hubError ?: "err_generic"))
            RetryButton(model.t("retry")) { scope.launch { model.loadHub() } }
            if (model.hubError == "err_unauthorized") {
                EmeraldButton(model.t("sign_in"), enabled = true) { model.flow = "login" }
            }
        } else {
            Text(
                "${model.t("welcome")}, ${model.name}",
                fontSize = 15.sp,
                fontWeight = FontWeight.SemiBold,
                color = Ink2,
            )
            TodayCard(model)
            StatsGrid(model)
            EmeraldButton(model.t("counter_title"), enabled = true) { model.showCounter = true }
            EmeraldButton(model.t("nav_orders"), enabled = true) { model.flow = "orders" }
            EmeraldButton(model.t("nav_products"), enabled = true) { model.flow = "catalog" }
            EmeraldButton(model.t("earnings"), enabled = true) { model.flow = "finance" }
            EmeraldButton(model.t("account"), enabled = true) { model.flow = "profile" }
            EmeraldButton(model.t("more"), enabled = true) { model.flow = "more" }
            if (model.pending > 0 || model.queuedNotice) {
                SyncLine(model)
            }
        }
    }
}

@Composable
private fun TodayCard(model: LaniSupplierModel) {
    val today = model.today
    if (today != null) {
        val parts = mutableListOf(
            "${model.t("orders_count")}: ${today.orders}",
            LaniMoney.iqd(today.revenue),
        )
        if (today.pending > 0) parts.add("${model.t("status_PENDING")}: ${today.pending}")
        WhiteCard {
            Text(model.t("today_sales"), fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Ink2)
            Spacer(Modifier.height(6.dp))
            Text(
                parts.joinToString(" · "),
                style = Tabular.copy(fontSize = 16.sp, fontWeight = FontWeight.Bold, color = Ink),
            )
        }
    } else if (model.todayError != null) {
        val scope = rememberCoroutineScope()
        LaniMessage(model.t(model.todayError ?: "err_generic"))
        RetryButton(model.t("retry")) { scope.launch { model.loadHub() } }
    } else {
        LaniSkeleton(1)
    }
}

@Composable
private fun StatsGrid(model: LaniSupplierModel) {
    val stats = model.stats
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Stat(model.t("stat_revenue"), stats?.let { LaniMoney.iqd(it.revenue) } ?: "0 IQD", Modifier.weight(1f))
            Stat(model.t("stat_products"), "${stats?.products ?: 0}", Modifier.weight(1f))
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Stat(model.t("stat_orders"), "${stats?.orders ?: 0}", Modifier.weight(1f))
            Stat(model.t("stat_customers"), "${stats?.customers ?: 0}", Modifier.weight(1f))
        }
    }
}

@Composable
private fun Stat(label: String, value: String, modifier: Modifier) {
    WhiteCard(modifier.height(88.dp)) {
        Text(label, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Ink2, maxLines = 2)
        Spacer(Modifier.height(8.dp))
        Text(value, style = Tabular.copy(fontSize = 18.sp, fontWeight = FontWeight.Bold, color = Emerald), maxLines = 2)
    }
}

@Composable
private fun LaniCounterScreen(model: LaniSupplierModel) {
    LaunchedEffect(Unit) {
        model.refreshQueue()
        model.loadCatalog()
    }
    Column(Modifier.fillMaxSize()) {
        TextButton(onClick = { model.showCounter = false }) {
            Text(model.t("nav_dashboard"), color = Emerald, fontWeight = FontWeight.Bold)
        }
        Text(
            model.t("counter_title"),
            modifier = Modifier.padding(horizontal = 16.dp),
            fontSize = 28.sp,
            fontWeight = FontWeight.Bold,
            color = Ink,
        )
        when {
            !model.canSell -> {
                Column(Modifier.padding(16.dp)) {
                    LaniMessage(model.t("counter_not_role"))
                    RetryButton(model.t("nav_dashboard")) { model.showCounter = false }
                }
            }
            model.dayId == null -> OpenDay(model)
            else -> Till(model)
        }
    }
}

@Composable
private fun OpenDay(model: LaniSupplierModel) {
    Column(
        Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text(model.t("counter_open_body"), fontSize = 15.sp, color = Ink2)
        Field(model.t("counter_cash"), model.openCash, KeyboardType.Number) {
            model.openCash = it.filter { ch -> ch.isDigit() }
        }
        if (model.openCash.isNotEmpty()) {
            Text(
                LaniMoney.phrase(model.openCash.toIntOrNull() ?: 0, model.lang),
                style = Tabular.copy(fontSize = 16.sp, fontWeight = FontWeight.Bold, color = Emerald),
            )
        }
        Field(model.t("counter_person"), model.openPerson, KeyboardType.Text) { model.openPerson = it }
        Field(model.t("counter_note"), model.openNote, KeyboardType.Text) { model.openNote = it }
        if (model.openError == "name") {
            Text(model.t("counter_person_needed"), color = Danger, fontWeight = FontWeight.Bold)
        }
        EmeraldButton(model.t("counter_open"), enabled = true) { model.openDay() }
    }
}

@Composable
private fun Till(model: LaniSupplierModel) {
    val scope = rememberCoroutineScope()
    Column(Modifier.fillMaxSize()) {
        SearchField(model)
        Column(
            Modifier
                .weight(1f)
                .verticalScroll(rememberScrollState())
                .padding(16.dp)
                .animateContentSize(animationSpec = spring(dampingRatio = 0.78f, stiffness = Spring.StiffnessMediumLow)),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            when {
                model.loadingCatalog && model.products.isEmpty() -> LaniSkeleton(3)
                model.catalogError != null && model.products.isEmpty() -> {
                    LaniMessage(model.t(model.catalogError ?: "counter_load_failed"))
                    RetryButton(model.t("retry")) { scope.launch { model.loadCatalog() } }
                }
                model.query.trim().isNotEmpty() && model.matches.isEmpty() -> {
                    Text(model.t("counter_search_empty"), fontWeight = FontWeight.SemiBold, color = Ink2)
                }
                else -> {
                    model.matches.forEach { product ->
                        Row(
                            Modifier
                                .fillMaxWidth()
                                .clickable { model.add(product) }
                                .padding(vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Column(Modifier.weight(1f)) {
                                Text(
                                    product.name(model.lang),
                                    fontWeight = FontWeight.Bold,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    color = Ink,
                                )
                                if (product.sku.isNotEmpty()) {
                                    Text(product.sku, fontSize = 12.sp, color = Ink2, fontWeight = FontWeight.SemiBold)
                                }
                            }
                            Text("+", color = Emerald, fontWeight = FontWeight.Bold, fontSize = 22.sp)
                            Text(
                                if (product.stock <= 0) model.t("counter_out") else LaniMoney.phrase(product.priceIqd, model.lang),
                                style = Tabular.copy(
                                    fontWeight = FontWeight.Bold,
                                    color = if (product.stock <= 0) Danger else Emerald,
                                ),
                            )
                        }
                    }
                }
            }
            if (model.lines.isEmpty() && model.catalogError == null) {
                Text(model.t("counter_empty"), fontWeight = FontWeight.SemiBold, color = Ink2)
            }
        }
        Column(Modifier.fillMaxWidth().background(Color.White).padding(16.dp)) {
            if (model.pending > 0 || model.queuedNotice) SyncLine(model)
            Text(
                LaniMoney.phrase(model.totalIqd, model.lang),
                modifier = Modifier.fillMaxWidth(),
                style = Tabular.copy(fontSize = 32.sp, fontWeight = FontWeight.Bold, color = Ink),
            )
            Spacer(Modifier.height(8.dp))
            EmeraldButton(model.t("counter_title"), enabled = true) { model.ticketOpen = true }
        }
    }
}

@Composable
private fun SearchField(model: LaniSupplierModel) {
    BasicTextField(
        value = model.query,
        onValueChange = { model.query = it },
        textStyle = TextStyle(color = Ink, fontSize = 16.sp),
        singleLine = true,
        modifier = Modifier
            .padding(horizontal = 16.dp, vertical = 12.dp)
            .fillMaxWidth()
            .height(48.dp)
            .shadow(2.dp, RoundedCornerShape(24.dp), clip = false)
            .clip(RoundedCornerShape(24.dp))
            .background(Color.White.copy(alpha = 0.92f)),
        decorationBox = { inner ->
            Box(Modifier.padding(horizontal = 16.dp), contentAlignment = Alignment.CenterStart) {
                if (model.query.isEmpty()) {
                    Text(model.t("counter_search"), color = Ink2)
                }
                inner()
            }
        },
    )
}

@Composable
internal fun LaniTicketSheet(model: LaniSupplierModel) {
    Box(
        Modifier
            .fillMaxSize()
            .background(Color.Black.copy(alpha = 0.28f))
            .clickable { model.ticketOpen = false },
    ) {
        Column(
            Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .clip(RoundedCornerShape(topStart = 20.dp, topEnd = 20.dp))
                .background(Canvas)
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                    onClick = {},
                )
                .verticalScroll(rememberScrollState())
                .padding(16.dp)
                .animateContentSize(animationSpec = spring(dampingRatio = 0.78f, stiffness = Spring.StiffnessMediumLow)),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(model.t("counter_title"), fontSize = 22.sp, fontWeight = FontWeight.Bold)
            if (model.pending > 0 || model.queuedNotice) SyncLine(model)
            if (model.lines.isEmpty()) {
                Text(model.t("counter_empty"), color = Ink2, fontWeight = FontWeight.SemiBold)
            }
            model.lines.forEach { line ->
                WhiteCard {
                    Text(line.name, fontWeight = FontWeight.Bold, maxLines = 2)
                    Text(
                        if (line.outOfStock) model.t("counter_out") else LaniMoney.phrase(line.lineIqd, model.lang),
                        style = Tabular.copy(fontWeight = FontWeight.Bold, color = if (line.outOfStock) Danger else Ink2),
                    )
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        QtyButton("−") { model.setQty(line.productId, line.qty - 1) }
                        Text("${line.qty}", modifier = Modifier.padding(horizontal = 12.dp), style = Tabular.copy(fontSize = 18.sp, fontWeight = FontWeight.Bold))
                        QtyButton("+", enabled = !line.outOfStock) { model.setQty(line.productId, line.qty + 1) }
                    }
                }
            }
            Text(LaniMoney.phrase(model.totalIqd, model.lang), style = Tabular.copy(fontSize = 32.sp, fontWeight = FontWeight.Bold))
            EmeraldButton(model.t("counter_pay"), enabled = !model.payBlocked) { model.payOpen = true }
        }
    }
}

@Composable
private fun LaniPaySheet(model: LaniSupplierModel) {
    Box(
        Modifier
            .fillMaxSize()
            .background(Color.Black.copy(alpha = 0.28f))
            .clickable { model.payOpen = false },
    ) {
        Column(
            Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .clip(RoundedCornerShape(topStart = 20.dp, topEnd = 20.dp))
                .background(Color.White)
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                    onClick = {},
                )
                .padding(16.dp)
                .verticalScroll(rememberScrollState()),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(model.t("counter_pay"), fontSize = 22.sp, fontWeight = FontWeight.Bold)
            Text(
                LaniMoney.phrase(model.totalIqd, model.lang),
                modifier = Modifier.fillMaxWidth(),
                style = Tabular.copy(fontSize = 32.sp, fontWeight = FontWeight.Bold),
            )
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                MethodChip(model, "cash", model.t("counter_method_cash"), Modifier.weight(1f))
                MethodChip(model, "card", model.t("counter_method_card"), Modifier.weight(1f))
                MethodChip(model, "debt", model.t("counter_method_debt"), Modifier.weight(1f))
            }
            if (model.payMethod == "debt") {
                Text(model.t("counter_customer"), fontWeight = FontWeight.Bold)
                if (model.customerName.trim().isEmpty()) {
                    Text(model.t("counter_customer_needed"), color = Danger, fontWeight = FontWeight.Bold)
                }
                Field(model.t("counter_customer"), model.customerName, KeyboardType.Text) {
                    model.customerName = it
                }
            }
            EmeraldButton(model.t("counter_confirm_pay"), enabled = model.canConfirmPay) {
                model.confirmPay()
            }
        }
    }
}

@Composable
private fun MethodChip(model: LaniSupplierModel, id: String, label: String, modifier: Modifier) {
    val selected = model.payMethod == id
    Box(
        modifier
            .height(40.dp)
            .clip(RoundedCornerShape(12.dp))
            .background(if (selected) Emerald else Canvas)
            .clickable { model.payMethod = id },
        contentAlignment = Alignment.Center,
    ) {
        Text(label, color = if (selected) Color.White else Emerald, fontWeight = FontWeight.Bold, fontSize = 14.sp)
    }
}

@Composable
private fun SyncLine(model: LaniSupplierModel) {
    val count by animateIntAsState(
        targetValue = model.pending,
        animationSpec = spring(dampingRatio = 0.68f, stiffness = Spring.StiffnessMediumLow),
        label = "queued",
    )
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(
            "$count",
            style = Tabular.copy(fontWeight = FontWeight.Bold, color = Emerald, fontSize = 22.sp),
        )
        Spacer(Modifier.width(8.dp))
        Text(model.t("counter_queued"), fontWeight = FontWeight.SemiBold, color = Ink2, fontSize = 14.sp)
    }
}

@Composable
internal fun Field(label: String, value: String, keyboard: KeyboardType, onChange: (String) -> Unit) {
    Column {
        Text(label, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Ink2)
        Spacer(Modifier.height(6.dp))
        BasicTextField(
            value = value,
            onValueChange = onChange,
            singleLine = true,
            keyboardOptions = KeyboardOptions(keyboardType = keyboard),
            textStyle = TextStyle(color = Ink, fontSize = 16.sp),
            modifier = Modifier
                .fillMaxWidth()
                .height(48.dp)
                .clip(RoundedCornerShape(14.dp))
                .background(Color.White),
            decorationBox = { inner ->
                Box(Modifier.padding(horizontal = 12.dp), contentAlignment = Alignment.CenterStart) { inner() }
            },
        )
    }
}

@Composable
private fun WhiteCard(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    Column(
        modifier
            .fillMaxWidth()
            .shadow(2.dp, RoundedCornerShape(16.dp))
            .clip(RoundedCornerShape(16.dp))
            .background(Color.White)
            .padding(12.dp),
    ) { content() }
}

@Composable
internal fun LaniSkeleton(rows: Int) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        repeat(rows) {
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(72.dp)
                    .clip(RoundedCornerShape(16.dp))
                    .background(Shimmer),
            )
        }
    }
}

@Composable
internal fun LaniMessage(text: String) {
    WhiteCard {
        Text(text, fontWeight = FontWeight.SemiBold, color = Ink)
    }
}

@Composable
internal fun RetryButton(label: String, onClick: () -> Unit) {
    TextButton(onClick = onClick) {
        Text(label, color = Emerald, fontWeight = FontWeight.Bold)
    }
}

@Composable
internal fun EmeraldButton(label: String, enabled: Boolean, onClick: () -> Unit) {
    Button(
        onClick = onClick,
        enabled = enabled,
        modifier = Modifier.fillMaxWidth().height(48.dp),
        shape = RoundedCornerShape(14.dp),
        colors = ButtonDefaults.buttonColors(
            containerColor = Emerald,
            contentColor = Color.White,
            disabledContainerColor = Emerald.copy(alpha = 0.4f),
            disabledContentColor = Color.White,
        ),
    ) {
        Text(label, fontWeight = FontWeight.Bold)
    }
}

@Composable
private fun QtyButton(label: String, enabled: Boolean = true, onClick: () -> Unit) {
    Box(
        Modifier
            .width(36.dp)
            .height(36.dp)
            .clip(RoundedCornerShape(10.dp))
            .background(if (enabled) Emerald else Emerald.copy(alpha = 0.4f))
            .clickable(enabled = enabled, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Text(label, color = Color.White, fontWeight = FontWeight.Bold, fontSize = 18.sp)
    }
}
