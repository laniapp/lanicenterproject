package com.lanicenter.pos

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Locale
import java.util.TimeZone
import java.util.UUID
import kotlin.math.abs
import kotlin.math.floor

data class PosCategory(
    val id: String,
    val name: String,
    val order: Int,
)

data class PosProduct(
    val id: String,
    val name: String,
    val barcode: String,
    val categoryId: String,
    val categoryName: String,
    val retail: Double,
    val wholesale: Double,
    val wholesaler: Double,
    val stock: Int,
    val imagePaths: List<String> = emptyList(),
    val unitsPerPack: Int = 1,
) {
    val displayName: String
        get() {
            val trimmed = name.trim()
            if (trimmed.isNotEmpty()) return trimmed
            val code = barcode.trim()
            if (code.isNotEmpty()) return code
            return "Unnamed"
        }

    fun unitPrice(mode: PosPriceMode): Double? {
        val value = when (mode) {
            PosPriceMode.Retail -> retail
            PosPriceMode.Wholesale -> wholesale
            PosPriceMode.Wholesaler -> wholesaler
        }
        return if (value > 0.0) value else null
    }
}

enum class PosPriceMode(val label: String) {
    Retail("Retail"),
    Wholesale("Wholesale"),
    Wholesaler("Wholesaler"),
}

data class PosStaff(
    val id: String,
    val username: String,
    val name: String,
    val role: String,
    val password: String,
)

data class PosCustomer(
    val id: String,
    val name: String,
    val phone: String = "",
    val address: String = "",
    val totalDebt: Double = 0.0,
)

data class PosDelivery(
    val id: String,
    val customerName: String,
    val status: String,
    val total: Double,
)

data class PosSaleReport(
    val count: Int,
    val cash: Double,
    val credit: Double,
)

data class PosBarcodeRow(
    val id: String,
    val name: String,
    val barcode: String,
)

data class PosSyncSnapshot(
    val opened: Boolean,
    val pending: Int,
    val lastError: String,
)

data class PosCatalog(
    val categories: List<PosCategory>,
    val products: List<PosProduct>,
    val opened: Boolean,
    val users: List<PosStaff> = emptyList(),
    val customers: List<PosCustomer> = emptyList(),
    val sync: PosSyncSnapshot = PosSyncSnapshot(false, 0, ""),
) {
    companion object {
        fun closed() = PosCatalog(emptyList(), emptyList(), opened = false)
    }
}

data class PosReceipt(
    val method: String,
    val customerName: String,
    val received: Double,
    val change: Double,
    val lines: List<TicketLine>,
    val subtotal: Double,
    val discount: Double,
    val total: Double,
)

data class TicketLine(
    val productId: String,
    val name: String,
    val unitPrice: Double,
    val quantity: Int,
    val variant: String = "",
    val unitsPerPack: Int = 1,
    val soldAsPack: Boolean = false,
) {
    val id: String get() = "$productId|$variant|$soldAsPack"
    val lineTotal: Double get() = unitPrice * quantity.toDouble()
}

object PosMoney {
    fun roundTotal(value: Double): Double = roundHalfAway(value / 250.0) * 250.0

    fun text(value: Double): String {
        val whole = roundHalfAway(value).toLong()
        val negative = whole < 0
        val digits = abs(whole).toString()
        val grouped = digits.reversed().chunked(3).joinToString(",").reversed()
        return if (negative) "-$grouped" else grouped
    }

    private fun roundHalfAway(value: Double): Double {
        val sign = if (value < 0) -1.0 else 1.0
        return sign * floor(abs(value) + 0.5)
    }
}

/** Read-only open of the cashier SQLite file. No migrations and no writes. */
data class PosSaleLineInput(
    val productId: String,
    val name: String,
    val quantity: Int,
    val unitPrice: Double,
    val variant: String,
)

data class PosSaleInput(
    val method: String,
    val customerId: String?,
    val customerName: String,
    val userId: String,
    val lines: List<PosSaleLineInput>,
    val subtotal: Double,
    val discount: Double,
    val amountPaid: Double,
    val changeDue: Double,
    val debtAmount: Double,
    val allowOversell: Boolean,
)

object PosShopDatabase {
    fun load(context: Context): PosCatalog {
        val path = existingPath(context) ?: return PosCatalog.closed()
        val db = try {
            SQLiteDatabase.openDatabase(path, null, SQLiteDatabase.OPEN_READONLY)
        } catch (_: Exception) {
            return PosCatalog.closed()
        }
        return try {
            pragma(db, "PRAGMA busy_timeout = 200")
            pragma(db, "PRAGMA query_only = ON")
            val productCols = columns(db, "products")
            if (!hasTable(db, "products") || !productCols.contains("id") || !productCols.contains("name")) {
                PosCatalog.closed()
            } else {
                val categories = if (hasTable(db, "categories")) readCategories(db) else emptyList()
                PosCatalog(
                    categories,
                    readProducts(db, productCols),
                    opened = true,
                    users = if (hasTable(db, "users")) readUsers(db) else emptyList(),
                    customers = if (hasTable(db, "customers")) readCustomers(db) else emptyList(),
                    sync = if (hasTable(db, "sync_outbox")) readSync(db) else PosSyncSnapshot(false, 0, ""),
                )
            }
        } catch (_: Exception) {
            PosCatalog.closed()
        } finally {
            db.close()
        }
    }

    private fun existingPath(context: Context): String? {
        val files = context.filesDir
        val legacy = files.parentFile?.let { File(it, "sana_center/databace/sana_center.db") }
        if (legacy != null && legacy.isFile) return legacy.absolutePath
        val current = File(files, "lanicenter_pos/databace/lanicenter_pos.db")
        if (current.isFile) return current.absolutePath
        return null
    }

    private fun pragma(db: SQLiteDatabase, sql: String) {
        db.rawQuery(sql, null).close()
    }

    private fun hasTable(db: SQLiteDatabase, name: String): Boolean {
        val sql = when (name) {
            "products" -> "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'products' LIMIT 1"
            "categories" -> "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'categories' LIMIT 1"
            "users" -> "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'users' LIMIT 1"
            "customers" -> "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'customers' LIMIT 1"
            "sync_outbox" -> "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'sync_outbox' LIMIT 1"
            "deliveries" -> "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'deliveries' LIMIT 1"
            "sale_invoices" -> "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'sale_invoices' LIMIT 1"
            else -> return false
        }
        db.rawQuery(sql, null).use { cursor -> return cursor.moveToFirst() }
    }

    private fun columns(db: SQLiteDatabase, table: String): Set<String> {
        val sql = when (table) {
            "products" -> "PRAGMA table_info(products)"
            "categories" -> "PRAGMA table_info(categories)"
            "users" -> "PRAGMA table_info(users)"
            "customers" -> "PRAGMA table_info(customers)"
            "sync_outbox" -> "PRAGMA table_info(sync_outbox)"
            else -> return emptySet()
        }
        val names = mutableSetOf<String>()
        db.rawQuery(sql, null).use { cursor ->
            val nameIndex = cursor.getColumnIndex("name")
            while (cursor.moveToNext()) {
                if (nameIndex >= 0 && !cursor.isNull(nameIndex)) {
                    names.add(cursor.getString(nameIndex))
                }
            }
        }
        return names
    }

    private fun readCategories(db: SQLiteDatabase): List<PosCategory> {
        val cols = columns(db, "categories")
        if (!cols.contains("id") || !cols.contains("name")) return emptyList()
        val sql = "SELECT ${selectList(cols, listOf("id", "name", "orderIndex"))} FROM categories"
        val rows = mutableListOf<PosCategory>()
        db.rawQuery(sql, null).use { cursor ->
            while (cursor.moveToNext()) {
                val id = cursor.string("id").trim()
                val name = cursor.string("name").trim()
                if (id.isEmpty() || name.isEmpty()) continue
                rows.add(PosCategory(id, name, cursor.int("orderIndex")))
            }
        }
        return rows.sortedWith(compareBy<PosCategory> { it.order }.thenBy { it.name.lowercase() })
    }

    private fun readProducts(db: SQLiteDatabase, cols: Set<String>): List<PosProduct> {
        val fields = listOf(
            "id",
            "name",
            "barcode",
            "categoryId",
            "categoryName",
            "price",
            "wholesalePrice",
            "wholesalerPrice",
            "stock",
            "imagesJson",
            "imagePath",
            "unitsPerPack",
        )
        val sql = "SELECT ${selectList(cols, fields)} FROM products"
        val rows = mutableListOf<PosProduct>()
        db.rawQuery(sql, null).use { cursor ->
            while (cursor.moveToNext()) {
                val id = cursor.string("id").trim()
                if (id.isEmpty()) continue
                rows.add(
                    PosProduct(
                        id = id,
                        name = cursor.string("name"),
                        barcode = cursor.string("barcode"),
                        categoryId = cursor.string("categoryId"),
                        categoryName = cursor.string("categoryName"),
                        retail = cursor.number("price"),
                        wholesale = cursor.number("wholesalePrice"),
                        wholesaler = cursor.number("wholesalerPrice"),
                        stock = cursor.int("stock"),
                        imagePaths = imagePaths(cursor.string("imagesJson"), cursor.string("imagePath")),
                        unitsPerPack = cursor.int("unitsPerPack").coerceAtLeast(1),
                    ),
                )
            }
        }
        return rows.sortedBy { it.displayName.lowercase() }
    }

    private fun imagePaths(json: String, single: String): List<String> {
        val parts = json.split('|').map { it.trim() }.filter { it.isNotEmpty() }
        if (parts.isNotEmpty()) return parts
        val one = single.trim()
        return if (one.isEmpty()) emptyList() else listOf(one)
    }

    private fun readUsers(db: SQLiteDatabase): List<PosStaff> {
        val cols = columns(db, "users")
        if (!cols.contains("id") || !cols.contains("username") || !cols.contains("password")) return emptyList()
        val sql = "SELECT ${selectList(cols, listOf("id", "username", "password", "name", "role", "isHidden"))} FROM users"
        val rows = mutableListOf<PosStaff>()
        db.rawQuery(sql, null).use { cursor ->
            while (cursor.moveToNext()) {
                if (cursor.int("isHidden") == 1) continue
                val id = cursor.string("id").trim()
                val username = cursor.string("username").trim()
                if (id.isEmpty() || username.isEmpty()) continue
                rows.add(
                    PosStaff(
                        id = id,
                        username = username,
                        name = cursor.string("name"),
                        role = cursor.string("role"),
                        password = cursor.string("password"),
                    ),
                )
            }
        }
        return rows
    }

    private fun readCustomers(db: SQLiteDatabase): List<PosCustomer> {
        val cols = columns(db, "customers")
        if (!cols.contains("id") || !cols.contains("name")) return emptyList()
        val rows = mutableListOf<PosCustomer>()
        db.rawQuery("SELECT ${selectList(cols, listOf("id", "name", "phone", "address", "totalDebt"))} FROM customers", null).use { cursor ->
            while (cursor.moveToNext()) {
                val id = cursor.string("id").trim()
                val name = cursor.string("name").trim()
                if (id.isEmpty() || name.isEmpty()) continue
                rows.add(PosCustomer(id, name, cursor.string("phone"), cursor.string("address"), cursor.number("totalDebt")))
            }
        }
        return rows.sortedBy { it.name.lowercase() }
    }

    private fun readSync(db: SQLiteDatabase): PosSyncSnapshot {
        val cols = columns(db, "sync_outbox")
        if (!cols.contains("synced")) return PosSyncSnapshot(false, 0, "")
        var pending = 0
        db.rawQuery("SELECT COUNT(*) AS c FROM sync_outbox WHERE synced = 0", null).use { cursor ->
            if (cursor.moveToFirst()) pending = cursor.int("c")
        }
        var lastError = ""
        if (cols.contains("last_error")) {
            val order = if (cols.contains("created_at")) " ORDER BY created_at DESC" else ""
            db.rawQuery(
                "SELECT last_error FROM sync_outbox WHERE last_error IS NOT NULL AND last_error != ''$order LIMIT 1",
                null,
            ).use { cursor ->
                if (cursor.moveToFirst()) lastError = cursor.string("last_error")
            }
        }
        return PosSyncSnapshot(true, pending, lastError)
    }

    private fun selectList(cols: Set<String>, fields: List<String>): String {
        return fields.joinToString(", ") { field ->
            if (cols.contains(field)) field else "NULL AS $field"
        }
    }

    private fun Cursor.string(name: String): String {
        val index = getColumnIndex(name)
        if (index < 0 || isNull(index)) return ""
        return getString(index) ?: ""
    }

    private fun Cursor.number(name: String): Double {
        val index = getColumnIndex(name)
        if (index < 0 || isNull(index)) return 0.0
        return getDouble(index)
    }

    private fun Cursor.int(name: String): Int {
        val index = getColumnIndex(name)
        if (index < 0 || isNull(index)) return 0
        return getInt(index)
    }

    /** Same local write as SaleInvoiceProvider.addSaleInvoice, then the outbox rows it queues. */
    fun saveSale(context: Context, input: PosSaleInput): String? {
        if (input.lines.isEmpty()) return null
        if (input.lines.any { it.productId.isBlank() || it.name.isBlank() || it.quantity <= 0 }) return null
        val path = existingPath(context) ?: return null
        return try {
            val writable = SQLiteDatabase.openDatabase(path, null, SQLiteDatabase.OPEN_READWRITE)
            writable.use { database ->
                database.rawQuery("PRAGMA foreign_keys = ON", null).close()
                database.rawQuery("PRAGMA busy_timeout = 2000", null).close()
                if (!hasTable(database, "sale_invoices") || !hasTable(database, "sale_invoice_items") ||
                    !hasTable(database, "products") || !hasTable(database, "counters") ||
                    !hasTable(database, "sync_outbox") || !hasTable(database, "stock_movements") ||
                    !hasTable(database, "stock_balances") || !hasTable(database, "locations")
                ) {
                    return null
                }
                if (input.method == "debt" && (!hasTable(database, "customers") || !hasTable(database, "debt_transactions") || input.customerId == null)) {
                    return null
                }
                val locationId = saleLocation(database)
                if (!input.allowOversell) {
                    val need = mutableMapOf<String, Int>()
                    for (line in input.lines) need[line.productId] = (need[line.productId] ?: 0) + line.quantity
                    for ((productId, qty) in need) {
                        if (qty > availableQty(database, productId)) return null
                    }
                }
                val invoiceId = UUID.randomUUID().toString()
                val nowLocal = isoLocal()
                val itemPayloads = mutableListOf<JSONObject>()
                val movements = mutableListOf<JSONObject>()
                val balances = mutableListOf<JSONObject>()
                database.beginTransaction()
                try {
                    val counter = queryInt(database, "SELECT value FROM counters WHERE key = ?", arrayOf("sale_invoice_id"))
                    val next = (counter ?: 0) + 1
                    if (counter == null) {
                        database.execSQL("INSERT INTO counters (key, value) VALUES (?, ?)", arrayOf<Any?>("sale_invoice_id", next))
                    } else {
                        database.execSQL("UPDATE counters SET value = ? WHERE key = ?", arrayOf<Any?>(next, "sale_invoice_id"))
                    }
                    database.execSQL(
                        """
                        INSERT INTO sale_invoices (
                          id, customerId, customerName, paymentMethod, totalAmount, totalAmountUsd,
                          discount, discountUsd, amountPaid, amountPaidUsd, changeDue, changeDueUsd,
                          date, userId, status, accountantNotes
                        ) VALUES (?, ?, ?, ?, ?, 0, ?, 0, ?, 0, ?, 0, ?, ?, 'normal', '')
                        """.trimIndent(),
                        arrayOf<Any?>(
                            invoiceId, input.customerId, input.customerName, input.method,
                            input.subtotal, input.discount, input.amountPaid, input.changeDue, nowLocal, input.userId,
                        ),
                    )
                    input.lines.forEachIndexed { index, line ->
                        val itemId = UUID.randomUUID().toString()
                        val wac = queryDouble(database, "SELECT currentWac FROM products WHERE id = ?", arrayOf(line.productId)) ?: 0.0
                        val image = line.variant.ifBlank { null }
                        database.execSQL(
                            """
                            INSERT INTO sale_invoice_items (
                              invoiceId, remoteId, productId, productName, quantity, purchasePrice, salePrice,
                              note, wacAtSale, selectedImagePath, purchasePriceUsd, purchasePriceIqd,
                              salePriceUsd, salePriceIqd
                            ) VALUES (?, ?, ?, ?, ?, 0, ?, NULL, ?, ?, 0, 0, 0, ?)
                            """.trimIndent(),
                            arrayOf<Any?>(invoiceId, itemId, line.productId, line.name, line.quantity, line.unitPrice, wac, image, line.unitPrice),
                        )
                        val moveId = "${System.currentTimeMillis() * 1000 + index}_${line.productId}"
                        val created = isoLocal()
                        database.execSQL(
                            """
                            INSERT INTO stock_movements (
                              id, productId, locationId, toLocationId, lotId, qty, type, refType, refId, userId, note, createdAt, unitCost
                            ) VALUES (?, ?, ?, NULL, NULL, ?, 'sale', 'sale', ?, ?, NULL, ?, ?)
                            """.trimIndent(),
                            arrayOf<Any?>(moveId, line.productId, locationId, -line.quantity, invoiceId, input.userId, created, wac),
                        )
                        val currentQty = queryInt(
                            database,
                            "SELECT qty FROM stock_balances WHERE productId = ? AND locationId = ?",
                            arrayOf(line.productId, locationId),
                        ) ?: 0
                        val nextQty = (currentQty - line.quantity).coerceAtLeast(0)
                        database.execSQL(
                            "INSERT OR REPLACE INTO stock_balances (productId, locationId, qty, updatedAt) VALUES (?, ?, ?, ?)",
                            arrayOf<Any?>(line.productId, locationId, nextQty, created),
                        )
                        val sellable = sellableQty(database, line.productId)
                        database.execSQL(
                            "UPDATE products SET stock = ?, currentWac = ? WHERE id = ?",
                            arrayOf<Any?>(sellable, wac, line.productId),
                        )
                        itemPayloads.add(jsonOf(
                            "invoiceId" to invoiceId, "productId" to line.productId, "productName" to line.name,
                            "quantity" to line.quantity, "purchasePrice" to 0, "salePrice" to line.unitPrice,
                            "wacAtSale" to wac, "selectedImagePath" to image, "purchasePriceUsd" to 0,
                            "purchasePriceIqd" to 0, "salePriceUsd" to 0, "salePriceIqd" to line.unitPrice,
                            "entity" to itemId,
                        ))
                        movements.add(jsonOf(
                            "id" to moveId, "productId" to line.productId, "locationId" to locationId,
                            "qty" to -line.quantity, "type" to "sale", "refType" to "sale", "refId" to invoiceId,
                            "userId" to input.userId, "createdAt" to created, "unitCost" to wac,
                        ))
                        balances.add(jsonOf(
                            "id" to "$line.productId|$locationId", "productId" to line.productId,
                            "locationId" to locationId, "qty" to nextQty, "updatedAt" to created,
                        ))
                    }
                    database.setTransactionSuccessful()
                } finally {
                    database.endTransaction()
                }
                val counterValue = queryInt(database, "SELECT value FROM counters WHERE key = ?", arrayOf("sale_invoice_id")) ?: 0
                enqueue(database, "counters", "sale_invoice_id", jsonOf("key" to "sale_invoice_id", "value" to counterValue))
                enqueue(database, "sale_invoices", invoiceId, jsonOf(
                    "customerId" to input.customerId, "customerName" to input.customerName,
                    "paymentMethod" to input.method, "totalAmount" to input.subtotal, "totalAmountUsd" to 0,
                    "discount" to input.discount, "discountUsd" to 0, "amountPaid" to input.amountPaid,
                    "amountPaidUsd" to 0, "changeDue" to input.changeDue, "changeDueUsd" to 0,
                    "date" to nowLocal, "userId" to input.userId, "status" to "normal", "accountantNotes" to "",
                ))
                for (payload in itemPayloads) {
                    val itemId = payload.getString("entity")
                    payload.remove("entity")
                    enqueue(database, "sale_invoice_items", itemId, payload)
                }
                for (row in movements) enqueue(database, "stock_movements", row.getString("id"), row)
                for (row in balances) enqueue(database, "stock_balances", row.getString("id"), row)
                if (input.method == "debt" && input.customerId != null && input.debtAmount > 0) {
                    try {
                        recordDebt(context, database, input.customerId, invoiceId, input.debtAmount)
                    } catch (_: Exception) {
                    }
                }
                invoiceId
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun recordDebt(context: Context, db: SQLiteDatabase, customerId: String, invoiceId: String, amountIqd: Double) {
        val rate = exchangeRate(context)
        val amountUsd = if (rate > 0) amountIqd / rate else amountIqd
        val debtId = isoLocal()
        val whenAt = isoLocal()
        val current = queryDouble(db, "SELECT totalDebt FROM customers WHERE id = ?", arrayOf(customerId)) ?: 0.0
        val nextDebt = (current + amountIqd).coerceAtLeast(0.0)
        db.beginTransaction()
        try {
            db.execSQL(
                """
                INSERT INTO debt_transactions (
                  id, customerId, description, amountIqd, amountUsd, exchangeRate, type, date
                ) VALUES (?, ?, ?, ?, ?, ?, 'TransactionType.debt', ?)
                """.trimIndent(),
                arrayOf<Any?>(debtId, customerId, "Sale #$invoiceId", amountIqd, amountUsd, rate, whenAt),
            )
            db.execSQL("UPDATE customers SET totalDebt = ? WHERE id = ?", arrayOf<Any?>(nextDebt, customerId))
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
        enqueue(db, "debt_transactions", debtId, jsonOf(
            "customerId" to customerId, "description" to "Sale #$invoiceId", "amountIqd" to amountIqd,
            "amountUsd" to amountUsd, "exchangeRate" to rate, "type" to "TransactionType.debt", "date" to whenAt,
        ))
        val name = queryText(db, "SELECT name FROM customers WHERE id = ?", arrayOf(customerId)).orEmpty()
        val phone = queryText(db, "SELECT phone FROM customers WHERE id = ?", arrayOf(customerId)).orEmpty()
        val address = queryText(db, "SELECT address FROM customers WHERE id = ?", arrayOf(customerId)).orEmpty()
        enqueue(db, "customers", customerId, jsonOf(
            "name" to name, "phone" to phone, "address" to address, "totalDebt" to nextDebt,
        ))
    }

    private fun saleLocation(db: SQLiteDatabase): String {
        return queryText(
            db,
            "SELECT id FROM locations WHERE isDefaultSale = 1 AND isActive = 1 ORDER BY sortOrder ASC LIMIT 1",
            emptyArray(),
        ) ?: "loc_main_store"
    }

    private fun availableQty(db: SQLiteDatabase, productId: String): Int {
        val sellable = sellableQty(db, productId)
        val reserved = if (hasTable(db, "stock_reservations")) {
            queryInt(db, "SELECT COALESCE(SUM(qty), 0) FROM stock_reservations WHERE productId = ? AND status = 'active'", arrayOf(productId)) ?: 0
        } else {
            0
        }
        return (sellable - reserved).coerceAtLeast(0)
    }

    private fun sellableQty(db: SQLiteDatabase, productId: String): Int {
        return queryInt(
            db,
            """
            SELECT COALESCE(SUM(b.qty), 0) FROM stock_balances b
            INNER JOIN locations l ON l.id = b.locationId
            WHERE b.productId = ? AND l.isSellable = 1 AND l.isActive = 1
            """.trimIndent(),
            arrayOf(productId),
        ) ?: 0
    }

    private fun enqueue(db: SQLiteDatabase, entityType: String, entityId: String, fields: JSONObject) {
        fields.put("id", entityId)
        fields.put("updatedAt", isoUtc())
        fields.put("rowVersion", 1)
        val values = ContentValues()
        values.put("id", UUID.randomUUID().toString())
        values.put("entity_type", entityType)
        values.put("entity_id", entityId)
        values.put("operation", "upsert")
        values.put("payload_json", fields.toString())
        values.put("row_version", 1)
        values.putNull("device_id")
        values.put("created_at", isoUtc())
        values.put("synced", 0)
        db.insert("sync_outbox", null, values)
    }

    private fun jsonOf(vararg pairs: Pair<String, Any?>): JSONObject {
        val objectJson = JSONObject()
        for ((key, value) in pairs) {
            if (value == null) objectJson.put(key, JSONObject.NULL) else objectJson.put(key, value)
        }
        return objectJson
    }

    private fun exchangeRate(context: Context): Double {
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val raw = prefs.all["flutter.usdToIqd"]
        val number = when (raw) {
            is Double -> raw
            is Float -> raw.toDouble()
            is Int -> raw.toDouble()
            is Long -> raw.toDouble()
            is String -> raw.substringAfter("Double.", raw).toDoubleOrNull()
                ?: raw.filter { it.isDigit() || it == '.' }.toDoubleOrNull()
            else -> null
        }
        return if (number != null && number > 0) number else 1500.0
    }

    private fun queryInt(db: SQLiteDatabase, sql: String, args: Array<String>): Int? {
        db.rawQuery(sql, args).use { cursor ->
            if (!cursor.moveToFirst() || cursor.isNull(0)) return null
            return cursor.getInt(0)
        }
    }

    private fun queryDouble(db: SQLiteDatabase, sql: String, args: Array<String>): Double? {
        db.rawQuery(sql, args).use { cursor ->
            if (!cursor.moveToFirst() || cursor.isNull(0)) return null
            return cursor.getDouble(0)
        }
    }

    private fun queryText(db: SQLiteDatabase, sql: String, args: Array<String>): String? {
        db.rawQuery(sql, args).use { cursor ->
            if (!cursor.moveToFirst() || cursor.isNull(0)) return null
            return cursor.getString(0)
        }
    }

    fun saveCustomer(context: Context, id: String?, name: String, phone: String, address: String, totalDebt: Double): Boolean {
        val path = existingPath(context) ?: return false
        val db = try {
            SQLiteDatabase.openDatabase(path, null, SQLiteDatabase.OPEN_READWRITE)
        } catch (_: Exception) {
            return false
        }
        db.use { database ->
            if (!hasTable(database, "customers")) return false
            val customerId = id ?: isoLocal()
            if (id == null) {
                database.execSQL(
                    "INSERT INTO customers (id, name, phone, address, totalDebt) VALUES (?, ?, ?, ?, ?)",
                    arrayOf<Any?>(customerId, name, phone, address, totalDebt),
                )
            } else {
                database.execSQL(
                    "UPDATE customers SET name = ?, phone = ?, address = ? WHERE id = ?",
                    arrayOf<Any?>(name, phone, address, customerId),
                )
            }
            enqueue(database, "customers", customerId, jsonOf(
                "name" to name, "phone" to phone, "address" to address, "totalDebt" to totalDebt,
            ))
        }
        return true
    }

    fun adjustDebt(context: Context, customerId: String, amount: Double, payment: Boolean): Boolean {
        if (amount <= 0) return false
        val path = existingPath(context) ?: return false
        val db = try {
            SQLiteDatabase.openDatabase(path, null, SQLiteDatabase.OPEN_READWRITE)
        } catch (_: Exception) {
            return false
        }
        db.use { database ->
            if (!hasTable(database, "customers") || !hasTable(database, "debt_transactions")) return false
            val rate = exchangeRate(context)
            val usd = if (rate > 0) amount / rate else amount
            val debtId = isoLocal()
            val whenAt = isoLocal()
            val type = if (payment) "TransactionType.payment" else "TransactionType.debt"
            val description = if (payment) "Payment received" else "New debt added"
            val current = queryDouble(database, "SELECT totalDebt FROM customers WHERE id = ?", arrayOf(customerId)) ?: 0.0
            val next = (if (payment) current - amount else current + amount).coerceAtLeast(0.0)
            database.beginTransaction()
            try {
                database.execSQL(
                    "INSERT INTO debt_transactions (id, customerId, description, amountIqd, amountUsd, exchangeRate, type, date) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
                    arrayOf<Any?>(debtId, customerId, description, amount, usd, rate, type, whenAt),
                )
                database.execSQL("UPDATE customers SET totalDebt = ? WHERE id = ?", arrayOf<Any?>(next, customerId))
                database.setTransactionSuccessful()
            } finally {
                database.endTransaction()
            }
            enqueue(database, "debt_transactions", debtId, jsonOf(
                "customerId" to customerId, "description" to description, "amountIqd" to amount,
                "amountUsd" to usd, "exchangeRate" to rate, "type" to type, "date" to whenAt,
            ))
            val name = queryText(database, "SELECT name FROM customers WHERE id = ?", arrayOf(customerId)).orEmpty()
            val phone = queryText(database, "SELECT phone FROM customers WHERE id = ?", arrayOf(customerId)).orEmpty()
            val address = queryText(database, "SELECT address FROM customers WHERE id = ?", arrayOf(customerId)).orEmpty()
            enqueue(database, "customers", customerId, jsonOf(
                "name" to name, "phone" to phone, "address" to address, "totalDebt" to next,
            ))
        }
        return true
    }

    fun loadDeliveries(context: Context): List<PosDelivery> {
        val path = existingPath(context) ?: return emptyList()
        val db = try {
            SQLiteDatabase.openDatabase(path, null, SQLiteDatabase.OPEN_READONLY)
        } catch (_: Exception) {
            return emptyList()
        }
        db.use { database ->
            if (!hasTable(database, "deliveries")) return emptyList()
            val rows = mutableListOf<PosDelivery>()
            database.rawQuery("SELECT id, customerName, status, total FROM deliveries", null).use { cursor ->
                while (cursor.moveToNext()) {
                    val id = cursor.string("id")
                    if (id.isBlank()) continue
                    rows.add(PosDelivery(id, cursor.string("customerName"), cursor.string("status"), cursor.number("total")))
                }
            }
            return rows
        }
    }

    fun loadReport(context: Context): PosSaleReport {
        val path = existingPath(context) ?: return PosSaleReport(0, 0.0, 0.0)
        val db = try {
            SQLiteDatabase.openDatabase(path, null, SQLiteDatabase.OPEN_READONLY)
        } catch (_: Exception) {
            return PosSaleReport(0, 0.0, 0.0)
        }
        db.use { database ->
            if (!hasTable(database, "sale_invoices")) return PosSaleReport(0, 0.0, 0.0)
            var count = 0
            var cash = 0.0
            var credit = 0.0
            database.rawQuery("SELECT paymentMethod, totalAmount, discount FROM sale_invoices", null).use { cursor ->
                while (cursor.moveToNext()) {
                    count += 1
                    val net = (cursor.number("totalAmount") - cursor.number("discount")).coerceAtLeast(0.0)
                    if (cursor.string("paymentMethod") == "debt") credit += net else cash += net
                }
            }
            return PosSaleReport(count, cash, credit)
        }
    }

    fun loadBarcodes(context: Context): List<PosBarcodeRow> {
        val path = existingPath(context) ?: return emptyList()
        val db = try {
            SQLiteDatabase.openDatabase(path, null, SQLiteDatabase.OPEN_READONLY)
        } catch (_: Exception) {
            return emptyList()
        }
        db.use { database ->
            if (!hasTable(database, "products")) return emptyList()
            val rows = mutableListOf<PosBarcodeRow>()
            database.rawQuery("SELECT id, name, barcode FROM products ORDER BY name", null).use { cursor ->
                while (cursor.moveToNext()) {
                    val id = cursor.string("id")
                    if (id.isBlank()) continue
                    rows.add(PosBarcodeRow(id, cursor.string("name"), cursor.string("barcode")))
                }
            }
            return rows
        }
    }

    fun pushOutbox(context: Context): String {
        val path = existingPath(context) ?: return "closed"
        val token = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .getString("flutter.cloudAccessToken", null).orEmpty()
        if (token.isEmpty()) return "no-token"
        val db = try {
            SQLiteDatabase.openDatabase(path, null, SQLiteDatabase.OPEN_READWRITE)
        } catch (_: Exception) {
            return "closed"
        }
        db.use { database ->
            if (!hasTable(database, "sync_outbox")) return "closed"
            val pending = mutableListOf<JSONObject>()
            val ids = mutableListOf<Triple<String, String, String>>()
            database.rawQuery(
                "SELECT id, entity_type, entity_id, operation, payload_json, row_version FROM sync_outbox WHERE synced = 0 ORDER BY created_at ASC LIMIT 200",
                null,
            ).use { cursor ->
                while (cursor.moveToNext()) {
                    val payload = JSONObject(cursor.string("payload_json").ifBlank { "{}" })
                    val change = JSONObject()
                    change.put("entityType", cursor.string("entity_type"))
                    change.put("entityId", cursor.string("entity_id"))
                    change.put("operation", cursor.string("operation"))
                    change.put("payload", payload)
                    change.put("rowVersion", cursor.int("row_version"))
                    if (payload.has("updatedAt")) change.put("updatedAt", payload.get("updatedAt"))
                    pending.add(change)
                    ids.add(Triple(cursor.string("id"), cursor.string("entity_type"), cursor.string("entity_id")))
                }
            }
            if (pending.isEmpty()) return "empty"
            val body = JSONObject().put("changes", org.json.JSONArray(pending))
            val url = java.net.URL("https://api.lanicenter.com/api/pos/sync/push")
            val connection = (url.openConnection() as java.net.HttpURLConnection).apply {
                requestMethod = "POST"
                setRequestProperty("Content-Type", "application/json")
                setRequestProperty("Accept", "application/json")
                setRequestProperty("X-Client", "LaniCenter-POS")
                setRequestProperty("Authorization", "Bearer $token")
                doOutput = true
            }
            connection.outputStream.use { it.write(body.toString().toByteArray()) }
            val code = connection.responseCode
            val text = (if (code in 200..299) connection.inputStream else connection.errorStream)
                ?.bufferedReader()?.use { it.readText() }.orEmpty()
            if (code !in 200..299) return "http"
            val acked = JSONObject(text.ifBlank { "{}" }).optJSONArray("acked")
            val ackedSet = mutableSetOf<String>()
            if (acked != null) {
                for (i in 0 until acked.length()) ackedSet.add(acked.getString(i))
            }
            for ((outboxId, type, entityId) in ids) {
                if (ackedSet.contains("$type:$entityId")) {
                    database.execSQL("UPDATE sync_outbox SET synced = 1, last_error = NULL WHERE id = ?", arrayOf<Any?>(outboxId))
                }
            }
            return "pushed"
        }
    }

    fun supplierLogin(identifier: String, password: String, code: String?, challengeId: String?): JSONObject {
        val path = if (code == null) "/api/auth/pos-login" else "/api/auth/2fa/verify"
        val url = java.net.URL("https://api.lanicenter.com$path")
        val payload = JSONObject()
        if (code != null && challengeId != null) {
            payload.put("challengeId", challengeId)
            payload.put("code", code)
            payload.put("method", "totp")
        } else {
            payload.put("identifier", identifier)
            payload.put("password", password)
        }
        val connection = (url.openConnection() as java.net.HttpURLConnection).apply {
            requestMethod = "POST"
            setRequestProperty("Content-Type", "application/json")
            setRequestProperty("X-Client", "lani-pos")
            doOutput = true
        }
        connection.outputStream.use { it.write(payload.toString().toByteArray()) }
        val status = connection.responseCode
        val text = (if (status in 200..299) connection.inputStream else connection.errorStream)
            ?.bufferedReader()?.use { it.readText() }.orEmpty()
        val body = if (text.startsWith("{")) JSONObject(text) else JSONObject()
        body.put("_ok", status in 200..299)
        return body
    }

    fun officeDevices(context: Context): List<String> {
        val token = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .getString("flutter.cloudAccessToken", null).orEmpty()
        if (token.isEmpty()) return listOf("No cloud token. Supplier login stores one.")
        return try {
            val connection = (java.net.URL("https://api.lanicenter.com/api/pos/devices").openConnection() as java.net.HttpURLConnection).apply {
                setRequestProperty("Authorization", "Bearer $token")
                setRequestProperty("X-Client", "LaniCenter-POS")
            }
            val code = connection.responseCode
            val text = (if (code in 200..299) connection.inputStream else connection.errorStream)?.bufferedReader()?.use { it.readText() }.orEmpty()
            if (code !in 200..299) return listOf("HTTP $code")
            val json = if (text.startsWith("[")) org.json.JSONArray(text) else org.json.JSONObject(text).optJSONArray("devices")
                ?: org.json.JSONObject(text).optJSONArray("data")
            if (json == null || json.length() == 0) return listOf("No devices were returned.")
            (0 until json.length()).map { index ->
                val row = json.getJSONObject(index)
                val label = row.optString("name").ifBlank { row.optString("label") }.ifBlank { row.optString("id") }
                "$label  ${row.optString("status")}"
            }
        } catch (_: Exception) {
            listOf("The device list was not read.")
        }
    }

    fun officeServer(): List<String> {
        fun probe(url: String): String = try {
            val connection = java.net.URL(url).openConnection() as java.net.HttpURLConnection
            connection.connectTimeout = 4000
            val code = connection.responseCode
            val text = connection.inputStream?.bufferedReader()?.use { it.readText() }.orEmpty()
            "$code ${text.take(80)}"
        } catch (_: Exception) {
            "closed"
        }
        return listOf(
            "Local ${probe("http://127.0.0.1:3000/health")}",
            "Public ${probe("https://api.lanicenter.com/api/pos/health")}",
        )
    }

    fun officeLines(context: Context, desk: String): List<String> {
        val path = existingPath(context) ?: return listOf("The shop database was not read.")
        val db = try {
            SQLiteDatabase.openDatabase(path, null, SQLiteDatabase.OPEN_READONLY)
        } catch (_: Exception) {
            return listOf("The shop database was not read.")
        }
        db.use { database ->
            fun count(sql: String): Int = queryInt(database, sql, emptyArray()) ?: 0
            fun sum(sql: String): Double = queryDouble(database, sql, emptyArray()) ?: 0.0
            return when (desk) {
                "dashboard" -> listOf(
                    "Products ${count("SELECT COUNT(*) FROM products")}",
                    "Low stock ${count("SELECT COUNT(*) FROM products WHERE stock > 0 AND stock <= COALESCE(lowStockThreshold, 5)")}",
                    "Sales ${count("SELECT COUNT(*) FROM sale_invoices")}",
                    "${PosMoney.text(sum("SELECT COALESCE(SUM(totalAmount - discount),0) FROM sale_invoices"))} IQD",
                )
                "products" -> rows(database, "SELECT name, price, stock FROM products ORDER BY name LIMIT 200") {
                    "${it.string("name")}  ${PosMoney.text(it.number("price"))} IQD  stock ${it.int("stock")}"
                }
                "inventory" -> listOf(
                    "SKUs ${count("SELECT COUNT(*) FROM products")}",
                    "Sellable ${count("SELECT COALESCE(SUM(b.qty),0) FROM stock_balances b INNER JOIN locations l ON l.id = b.locationId WHERE l.isSellable = 1")}",
                    "${PosMoney.text(sum("SELECT COALESCE(SUM(b.qty * p.currentWac),0) FROM stock_balances b INNER JOIN products p ON p.id = b.productId INNER JOIN locations l ON l.id = b.locationId WHERE l.isSellable = 1"))} IQD",
                ) + rows(database, "SELECT p.name AS name, b.qty AS qty FROM stock_balances b INNER JOIN products p ON p.id = b.productId WHERE b.qty != 0 ORDER BY p.name LIMIT 100") {
                    "${it.string("name")}  ${it.int("qty")}"
                }
                "categories" -> rows(database, "SELECT name FROM categories ORDER BY orderIndex, name") { it.string("name") }
                "accountant" -> listOf(
                    "Sales ${PosMoney.text(sum("SELECT COALESCE(SUM(totalAmount - discount),0) FROM sale_invoices"))} IQD",
                    "Debt ${PosMoney.text(sum("SELECT COALESCE(SUM(totalDebt),0) FROM customers"))} IQD",
                    "Expenditures ${PosMoney.text(sum("SELECT COALESCE(SUM(amount),0) FROM expenditures WHERE COALESCE(isDeleted,0) = 0"))} IQD",
                    "Bank ${PosMoney.text(sum("SELECT COALESCE(SUM(balance),0) FROM bank_accounts"))} IQD",
                )
                "users" -> rows(database, "SELECT username, name, role FROM users ORDER BY username") {
                    "${it.string("username")}  ${it.string("name")}  ${it.string("role")}"
                }
                "labels" -> rows(database, "SELECT name, barcode, price FROM products ORDER BY name LIMIT 100") {
                    "${it.string("name")}\n${it.string("barcode")}\n${PosMoney.text(it.number("price"))} IQD"
                }
                "expenditures" -> rows(database, "SELECT vendor, amount FROM expenditures WHERE COALESCE(isDeleted,0) = 0 ORDER BY date DESC LIMIT 100") {
                    "${it.string("vendor")}  ${PosMoney.text(it.number("amount"))} IQD"
                }
                "bank" -> rows(database, "SELECT name, balance FROM bank_accounts ORDER BY name") {
                    "${it.string("name")}  ${PosMoney.text(it.number("balance"))} IQD"
                }
                else -> emptyList()
            }
        }
    }

    fun officeSave(context: Context, desk: String, name: String, extra: String, amount: Double): Boolean {
        val path = existingPath(context) ?: return false
        val db = try {
            SQLiteDatabase.openDatabase(path, null, SQLiteDatabase.OPEN_READWRITE)
        } catch (_: Exception) {
            return false
        }
        db.use { database ->
            val id = isoLocal()
            when (desk) {
                "products" -> {
                    val code = extra.ifBlank { id }
                    database.execSQL(
                        "INSERT INTO products (id, barcode, name, price, stock, currentWac, wholesalePrice, wholesalerPrice) VALUES (?, ?, ?, ?, 0, 0, 0, 0)",
                        arrayOf<Any?>(id, code, name, amount),
                    )
                    enqueue(database, "products", id, jsonOf("barcode" to code, "name" to name, "price" to amount, "stock" to 0))
                }
                "categories" -> {
                    val order = queryInt(database, "SELECT COUNT(*) FROM categories", emptyArray()) ?: 0
                    database.execSQL(
                        "INSERT INTO categories (id, name, iconCodePoint, colorValue, description, orderIndex) VALUES (?, ?, 0, 0, '', ?)",
                        arrayOf<Any?>(id, name, order),
                    )
                    enqueue(database, "categories", id, jsonOf("name" to name, "orderIndex" to order, "description" to ""))
                }
                "expenditures" -> {
                    database.execSQL(
                        "INSERT INTO expenditures (id, date, amount, currency, vendor, note, isDeleted) VALUES (?, ?, ?, 'IQD', ?, '', 0)",
                        arrayOf<Any?>(id, id, amount, extra),
                    )
                    enqueue(database, "expenditures", id, jsonOf("date" to id, "amount" to amount, "currency" to "IQD", "vendor" to extra, "isDeleted" to 0))
                }
                "bank" -> {
                    val bankId = UUID.randomUUID().toString()
                    database.execSQL(
                        "INSERT INTO bank_accounts (id, name, balance) VALUES (?, ?, ?)",
                        arrayOf<Any?>(bankId, name, amount),
                    )
                    enqueue(database, "bank_accounts", bankId, jsonOf("name" to name, "balance" to amount))
                }
                "users" -> {
                    database.execSQL(
                        "INSERT INTO users (id, username, password, role, name, phoneNumber, idNumber, isHidden) VALUES (?, ?, ?, 'cashier', ?, '', '', 0)",
                        arrayOf<Any?>(id, name, extra, name),
                    )
                    enqueue(database, "users", id, jsonOf("username" to name, "role" to "cashier", "name" to name, "isHidden" to 0))
                }
            }
        }
        return true
    }

    private fun rows(db: SQLiteDatabase, sql: String, map: (Cursor) -> String): List<String> {
        val lines = mutableListOf<String>()
        try {
            db.rawQuery(sql, null).use { cursor ->
                while (cursor.moveToNext()) lines.add(map(cursor))
            }
        } catch (_: Exception) {
            return emptyList()
        }
        return lines
    }

    private fun isoLocal(): String {
        val format = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS", Locale.US)
        return format.format(java.util.Date())
    }

    private fun isoUtc(): String {
        val format = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US)
        format.timeZone = TimeZone.getTimeZone("UTC")
        return format.format(java.util.Date())
    }
}
