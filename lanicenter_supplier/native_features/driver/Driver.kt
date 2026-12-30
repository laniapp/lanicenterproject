package com.lanicenter.supplier

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.view.HapticFeedbackConstants
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.EaseOutCubic
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.material3.Text
import androidx.compose.runtime.CompositionLocalProvider
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import org.json.JSONTokener
import kotlin.math.round

// Supplier driver screen from driver_screen.dart.
// Orders stay in the counter outbox. There is no HTTP route.

enum class DriverRole {
  owner,
  counter,
  shelf,
  driver,
  books,
}

data class DriverStaff(
  val signedIn: Boolean,
  val role: String,
  val fullAccess: Boolean,
)

data class DriverLine(
  val productId: String,
  val name: String,
  val unitIqd: Int,
  val qty: Int,
  val stock: Int,
  val note: String,
) {
  fun toJson(): JSONObject = JSONObject()
    .put("productId", productId)
    .put("name", name)
    .put("unitIqd", unitIqd)
    .put("qty", qty)
    .put("stock", stock)
    .put("note", note)
}

data class DriverOrder(
  val id: String,
  val customerName: String,
  val phone: String,
  val address: String,
  val paid: Boolean,
  val lines: List<DriverLine>,
  val status: String,
) {
  val reservesStock: Boolean get() = status != "handed"

  fun toJson(): JSONObject {
    val rows = JSONArray()
    for (line in lines) rows.put(line.toJson())
    return JSONObject()
      .put("id", id)
      .put("customerName", customerName)
      .put("phone", phone)
      .put("address", address)
      .put("paid", paid)
      .put("status", status)
      .put("lines", rows)
  }
}

object DriverCopy {
  fun normalize(raw: String?): String {
    return when (raw?.lowercase()?.trim()) {
      "en" -> "en"
      "ar" -> "ar"
      "bad", "badini", "bahdini" -> "bad"
      else -> "ckb"
    }
  }

  fun rtl(lang: String): Boolean {
    val code = normalize(lang)
    return code == "ckb" || code == "bad" || code == "ar"
  }

  fun text(key: String, lang: String): String {
    val code = normalize(lang)
    table[code]?.get(key)?.let { return it }
    if (code == "bad") table["ckb"]?.get(key)?.let { return it }
    return key
  }

  private val table: Map<String, Map<String, String>> = mapOf(
    "en" to mapOf(
      "counter_driver" to "Driver",
      "counter_driver_only" to "This screen is for the driver.",
      "counter_driver_empty" to "Nothing is ready for delivery.",
      "counter_paid" to "Paid",
      "counter_pay_on_delivery" to "Pay on delivery",
      "counter_handed" to "Handed over",
    ),
    "ckb" to mapOf(
      "counter_driver" to "شۆفێر",
      "counter_driver_only" to "ئەم پەڕەیە بۆ شۆفێرە.",
      "counter_driver_empty" to "ھیچ شتێک ئامادە نییە بۆ گەیاندن.",
      "counter_paid" to "پارە دراوە",
      "counter_pay_on_delivery" to "پارە لە کاتی گەیاندن",
      "counter_handed" to "گەیەندرا",
    ),
    "bad" to mapOf(
      "counter_driver" to "شۆفێر",
      "counter_driver_only" to "ئەڤ شاشە بو شۆفێری یە.",
      "counter_driver_empty" to "چ شت ئامادە نینە بو گەھاندنێ.",
      "counter_paid" to "پارە ھاتیە دان",
      "counter_pay_on_delivery" to "پارە ل دەمێ گەھاندنێ",
      "counter_handed" to "گەھاندرا",
    ),
    "ar" to mapOf(
      "counter_driver" to "السائق",
      "counter_driver_only" to "هذه الشاشة للسائق.",
      "counter_driver_empty" to "لا شيء جاهز للتسليم.",
      "counter_paid" to "مدفوع",
      "counter_pay_on_delivery" to "الدفع عند التسليم",
      "counter_handed" to "تم التسليم",
    ),
  )
}

object DriverApi {
  const val OUTBOX_PREFIX = "flutter.lani_counter_v1_"

  fun sellerId(sellerId: String?, userId: String?): String {
    val raw = (sellerId ?: userId ?: "local").trim()
    return raw.ifEmpty { "local" }
  }

  fun counterRole(staff: DriverStaff?): DriverRole {
    if (staff == null || !staff.signedIn) return DriverRole.counter
    val role = staff.role
    val canAdmin = role == "SUPER_ADMIN" || role == "ADMIN"
    val fullAccess = staff.fullAccess || role == "SUPER_ADMIN"
    if (canAdmin || fullAccess) return DriverRole.owner
    val lowered = role.lowercase()
    if (lowered.contains("account")) return DriverRole.books
    if (lowered.contains("driver")) return DriverRole.driver
    if (lowered.contains("stock") || lowered.contains("shelf")) return DriverRole.shelf
    return DriverRole.counter
  }

  fun canOpen(role: DriverRole): Boolean = role == DriverRole.driver || role == DriverRole.owner

  fun visibleOrders(orders: List<DriverOrder>): List<DriverOrder> {
    return orders.filter { it.status == "ready" || it.status == "out" }
  }

  fun load(context: Context, sellerId: String): List<DriverOrder> {
    val id = storageId(sellerId)
    return when (val root = read(context, id)) {
      Root.Corrupt -> emptyList()
      Root.Missing, Root.NotObject -> {
        val demo = demoOrders()
        write(context, id, freshSnapshot(demo))
        demo
      }
      is Root.Object -> {
        if (isTrue(root.json)) {
          parseOrders(root.json.optJSONArray("onlineOrders"))
        } else {
          val demo = demoOrders()
          val rows = JSONArray()
          for (order in demo) rows.put(order.toJson())
          root.json.put("onlineOrders", rows)
          root.json.put("onlineSeeded", true)
          write(context, id, root.json)
          demo
        }
      }
    }
  }

  fun orders(context: Context, sellerId: String): List<DriverOrder> {
    val root = read(context, storageId(sellerId))
    if (root !is Root.Object || !isTrue(root.json)) return emptyList()
    return parseOrders(root.json.optJSONArray("onlineOrders"))
  }

  fun handOver(context: Context, sellerId: String, orderId: String) {
    val root = read(context, storageId(sellerId))
    if (root !is Root.Object) return
    val rows = root.json.optJSONArray("onlineOrders") ?: return
    var changed = false
    for (index in 0 until rows.length()) {
      val order = rows.optJSONObject(index) ?: continue
      if (jsonString(order.opt("id")) == orderId) {
        order.put("status", "handed")
        changed = true
      }
    }
    if (!changed) return
    write(context, storageId(sellerId), root.json)
  }

  fun dial(context: Context, phone: String) {
    val intent = Intent(Intent.ACTION_DIAL, Uri.parse("tel:$phone"))
    if (context !is Activity) intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    try {
      context.startActivity(intent)
    } catch (_: ActivityNotFoundException) {
      return
    }
  }

  fun demoOrders(): List<DriverOrder> = listOf(
    DriverOrder(
      id = "1042",
      customerName = "لانە",
      phone = "+9647501112233",
      address = "سلێمانی، سەروە",
      paid = true,
      lines = listOf(DriverLine("fav-tea", "چا", 100000, 12, 12, "")),
      status = "new",
    ),
    DriverOrder(
      id = "1043",
      customerName = "ئارام",
      phone = "+9647704445566",
      address = "ھەولێر، ئیتاڵی شاری ١",
      paid = false,
      lines = listOf(DriverLine("fav-bread", "نان", 1500, 2, 40, "")),
      status = "packing",
    ),
    DriverOrder(
      id = "1048",
      customerName = "شنیا",
      phone = "+9647509998877",
      address = "دھۆک، نۆھەدرا",
      paid = false,
      lines = listOf(DriverLine("fav-oil", "ڕۆن", 2500000, 1, 0, "")),
      status = "ready",
    ),
  )

  private fun storageId(sellerId: String): String {
    val trimmed = sellerId.trim()
    return trimmed.ifEmpty { "local" }
  }

  private fun key(sellerId: String) = OUTBOX_PREFIX + sellerId

  private sealed class Root {
    data object Missing : Root()
    data object Corrupt : Root()
    data object NotObject : Root()
    data class Object(val json: JSONObject) : Root()
  }

  private fun prefs(context: Context) =
    context.applicationContext.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

  private fun read(context: Context, sellerId: String): Root {
    val raw = prefs(context).getString(key(sellerId), null)
    if (raw.isNullOrEmpty()) return Root.Missing
    return try {
      when (val parsed = JSONTokener(raw).nextValue()) {
        is JSONObject -> Root.Object(parsed)
        else -> Root.NotObject
      }
    } catch (_: JSONException) {
      Root.Corrupt
    }
  }

  private fun write(context: Context, sellerId: String, json: JSONObject) {
    prefs(context).edit().putString(key(sellerId), json.toString()).commit()
  }

  private fun freshSnapshot(orders: List<DriverOrder>): JSONObject {
    val rows = JSONArray()
    for (order in orders) rows.put(order.toJson())
    return JSONObject()
      .put("day", JSONObject.NULL)
      .put("sales", JSONArray())
      .put("held", JSONArray())
      .put("catalog", JSONArray())
      .put("movements", JSONArray())
      .put("onlineOrders", rows)
      .put("onlineSeeded", true)
      .put("lastClosed", JSONObject.NULL)
  }

  private fun isTrue(json: JSONObject): Boolean {
    if (!json.has("onlineSeeded") || json.isNull("onlineSeeded")) return false
    return json.get("onlineSeeded") == true
  }

  private fun parseOrders(raw: JSONArray?): List<DriverOrder> {
    if (raw == null) return emptyList()
    val out = ArrayList<DriverOrder>(raw.length())
    for (index in 0 until raw.length()) {
      val row = raw.optJSONObject(index) ?: continue
      out.add(parseOrder(row))
    }
    return out
  }

  private fun parseOrder(row: JSONObject): DriverOrder {
    val status = if (!row.has("status") || row.isNull("status")) {
      "new"
    } else {
      jsonString(row.get("status"))
    }
    return DriverOrder(
      id = jsonString(if (row.has("id")) row.get("id") else null),
      customerName = jsonString(if (row.has("customerName")) row.get("customerName") else null),
      phone = jsonString(if (row.has("phone")) row.get("phone") else null),
      address = jsonString(if (row.has("address")) row.get("address") else null),
      paid = row.has("paid") && row.get("paid") == true,
      lines = parseLines(row.optJSONArray("lines")),
      status = status,
    )
  }

  private fun parseLines(raw: JSONArray?): List<DriverLine> {
    if (raw == null) return emptyList()
    val out = ArrayList<DriverLine>(raw.length())
    for (index in 0 until raw.length()) {
      val row = raw.optJSONObject(index) ?: continue
      out.add(
        DriverLine(
          productId = jsonString(if (row.has("productId")) row.get("productId") else null),
          name = jsonString(if (row.has("name")) row.get("name") else null),
          unitIqd = jsonInt(if (row.has("unitIqd")) row.get("unitIqd") else null),
          qty = jsonInt(if (row.has("qty")) row.get("qty") else null),
          stock = jsonInt(if (row.has("stock")) row.get("stock") else null),
          note = jsonString(if (row.has("note")) row.get("note") else null),
        ),
      )
    }
    return out
  }

  private fun jsonString(value: Any?): String {
    if (value == null || value == JSONObject.NULL) return ""
    if (value is String) return value
    if (value is Boolean) return if (value) "true" else "false"
    if (value is Number) {
      val number = value.toDouble()
      val rounded = round(number)
      if (!number.isNaN() && !number.isInfinite() && number == rounded) {
        return rounded.toLong().toString()
      }
      return value.toString()
    }
    return ""
  }

  private fun jsonInt(value: Any?): Int {
    if (value is Number) return round(value.toDouble()).toInt()
    if (value is String) return value.trim().toIntOrNull() ?: 0
    return 0
  }
}

private val DriverCanvas = Color(0xFFF2F2F7)
private val DriverEmerald = Color(0xFF0F766E)
private val DriverPressed = Color(0xFF115E59)
private val DriverInk = Color(0xFF000000)
private val DriverCardShape = RoundedCornerShape(20.dp)
private val Tabular = TextStyle(fontFeatureSettings = "tnum")

@Composable
fun DriverScreen(
  sellerId: String?,
  userId: String?,
  staff: DriverStaff?,
  lang: String,
  onBack: () -> Unit,
) {
  val context = androidx.compose.ui.platform.LocalContext.current
  val resolved = remember(sellerId, userId) { DriverApi.sellerId(sellerId, userId) }
  val role = remember(staff) { DriverApi.counterRole(staff) }
  val code = remember(lang) { DriverCopy.normalize(lang) }
  var ready by remember { mutableStateOf(false) }
  var orders by remember { mutableStateOf<List<DriverOrder>>(emptyList()) }
  LaunchedEffect(resolved) {
    orders = DriverApi.visibleOrders(DriverApi.load(context, resolved))
    ready = true
  }
  CompositionLocalProvider(
    LocalLayoutDirection provides if (DriverCopy.rtl(code)) LayoutDirection.Rtl else LayoutDirection.Ltr,
  ) {
    Column(Modifier.fillMaxSize().background(DriverCanvas)) {
      DriverBar(DriverCopy.text("counter_driver", code), onBack)
      when {
        !ready -> DriverSkeleton()
        !DriverApi.canOpen(role) -> DriverMessage(DriverCopy.text("counter_driver_only", code))
        orders.isEmpty() -> DriverMessage(DriverCopy.text("counter_driver_empty", code))
        else -> {
          LazyColumn(
            contentPadding = PaddingValues(start = 16.dp, top = 12.dp, end = 16.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
          ) {
            itemsIndexed(orders, key = { index, order -> "$index:${order.id}" }) { _, order ->
              DriverCard(
                order = order,
                paidLabel = DriverCopy.text(if (order.paid) "counter_paid" else "counter_pay_on_delivery", code),
                action = DriverCopy.text("counter_handed", code),
                ltr = code == "en",
                onDial = { DriverApi.dial(context, order.phone) },
                onHand = {
                  DriverApi.handOver(context, resolved, order.id)
                  orders = DriverApi.visibleOrders(DriverApi.orders(context, resolved))
                },
              )
            }
          }
        }
      }
    }
  }
}

@Composable
private fun DriverBar(title: String, onBack: () -> Unit) {
  val view = LocalView.current
  val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
  Row(
    Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 8.dp),
    verticalAlignment = Alignment.CenterVertically,
  ) {
    Box(
      Modifier
        .size(44.dp)
        .clickable {
          view.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
          onBack()
        },
      contentAlignment = Alignment.Center,
    ) {
      Canvas(Modifier.size(22.dp)) {
        val stroke = Stroke(width = 2.2.dp.toPx(), cap = StrokeCap.Round)
        val start = if (rtl) Offset(size.width * 0.38f, size.height * 0.22f) else Offset(size.width * 0.62f, size.height * 0.22f)
        val mid = if (rtl) Offset(size.width * 0.66f, size.height * 0.5f) else Offset(size.width * 0.34f, size.height * 0.5f)
        val end = if (rtl) Offset(size.width * 0.38f, size.height * 0.78f) else Offset(size.width * 0.62f, size.height * 0.78f)
        drawLine(DriverInk, start, mid, stroke.width, stroke.cap)
        drawLine(DriverInk, mid, end, stroke.width, stroke.cap)
      }
    }
    Text(
      title,
      modifier = Modifier.weight(1f),
      color = DriverInk,
      fontSize = 17.sp,
      fontWeight = FontWeight.Bold,
      maxLines = 1,
      overflow = TextOverflow.Ellipsis,
      textAlign = TextAlign.Center,
    )
    Spacer(Modifier.size(44.dp))
  }
}

@Composable
private fun DriverSkeleton() {
  Column(
    Modifier.fillMaxSize().padding(16.dp),
    verticalArrangement = Arrangement.spacedBy(8.dp),
  ) {
    repeat(3) {
      Box(
        Modifier
          .fillMaxWidth()
          .height(180.dp)
          .shadow(8.dp, DriverCardShape, ambientColor = Color(0x0A000000), spotColor = Color(0x0A000000))
          .clip(DriverCardShape)
          .background(Color.White),
      )
    }
  }
}

@Composable
private fun DriverMessage(text: String) {
  Box(Modifier.fillMaxSize().padding(horizontal = 32.dp), contentAlignment = Alignment.Center) {
    Text(
      text,
      color = DriverInk,
      fontSize = 16.sp,
      textAlign = TextAlign.Center,
    )
  }
}

@Composable
private fun DriverCard(
  order: DriverOrder,
  paidLabel: String,
  action: String,
  ltr: Boolean,
  onDial: () -> Unit,
  onHand: () -> Unit,
) {
  Column(
    Modifier
      .fillMaxWidth()
      .shadow(8.dp, DriverCardShape, ambientColor = Color(0x0A000000), spotColor = Color(0x0A000000))
      .clip(DriverCardShape)
      .background(Color.White)
      .padding(14.dp),
  ) {
    Text(
      "#${order.id}",
      color = DriverInk,
      fontSize = 20.sp,
      fontWeight = FontWeight.ExtraBold,
      style = Tabular,
    )
    Spacer(Modifier.height(6.dp))
    Text(order.customerName, color = DriverInk, fontSize = 18.sp, fontWeight = FontWeight.Bold)
    Spacer(Modifier.height(4.dp))
    Text(
      order.phone,
      color = DriverEmerald,
      fontSize = 18.sp,
      fontWeight = FontWeight.ExtraBold,
      style = Tabular,
      modifier = Modifier.clickable(onClick = onDial),
    )
    Spacer(Modifier.height(4.dp))
    Text(order.address, color = DriverInk, fontSize = 16.sp)
    Spacer(Modifier.height(4.dp))
    Text(paidLabel, color = DriverInk, fontSize = 16.sp, fontWeight = FontWeight.Bold)
    Spacer(Modifier.height(16.dp))
    HandButton(action, ltr, onHand)
  }
}

@Composable
private fun HandButton(label: String, ltr: Boolean, onClick: () -> Unit) {
  val view = LocalView.current
  val interaction = remember { MutableInteractionSource() }
  val pressed by interaction.collectIsPressedAsState()
  val fill by animateColorAsState(
    if (pressed) DriverPressed else DriverEmerald,
    tween(durationMillis = 180, easing = EaseOutCubic),
    label = "hand",
  )
  Box(
    Modifier
      .fillMaxWidth()
      .height(50.dp)
      .clip(RoundedCornerShape(999.dp))
      .background(fill)
      .clickable(interactionSource = interaction, indication = null) {
        view.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
        onClick()
      },
    contentAlignment = Alignment.Center,
  ) {
    Text(
      label,
      color = Color.White,
      fontSize = 17.sp,
      fontWeight = FontWeight.SemiBold,
      letterSpacing = if (ltr) (-0.2).sp else 0.sp,
      maxLines = 1,
      overflow = TextOverflow.Ellipsis,
    )
  }
}
