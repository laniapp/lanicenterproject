package com.lanicenter.pos

import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import java.io.File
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
        db.rawQuery("SELECT ${selectList(cols, listOf("id", "name"))} FROM customers", null).use { cursor ->
            while (cursor.moveToNext()) {
                val id = cursor.string("id").trim()
                val name = cursor.string("name").trim()
                if (id.isEmpty() || name.isEmpty()) continue
                rows.add(PosCustomer(id, name))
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
}
