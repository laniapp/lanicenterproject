package com.lanicenter.lanicenter_supplier

import kotlin.math.roundToInt
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.SocketTimeoutException
import java.net.URL
import java.util.Locale

/**
 * Seller product create and delete.
 * POST /api/products
 * DELETE /api/products/:id
 *
 * Create body matches ProductEditorSheet._save and list duplicate
 * (SellerApi.createProduct). Delete matches SellerApi.deleteProduct.
 */

class ProductEditException(val key: String) : Exception(key)

data class ProductEditProduct(
    val id: String,
    val sku: String,
    val nameEn: String,
    val nameCkb: String,
    val nameAr: String,
)

data class ProductEditTier(
    val moq: Int,
    val priceIqd: Double,
)

sealed class ProductEditScalar {
    data class Text(val value: String) : ProductEditScalar()
    data class Number(val value: Double) : ProductEditScalar()
    data class Flag(val value: Boolean) : ProductEditScalar()
}

data class ProductEditAttribute(
    val id: String,
    val value: ProductEditScalar,
)

data class ProductEditVariant(
    val id: String = "",
    val titleEn: String = "",
    val titleCkb: String = "",
    val titleAr: String = "",
    val description: String = "",
    val customText: String = "",
    val color: String = "",
    val size: String = "",
    val imageUrl: String = "",
    val stock: Int = 0,
    val isAvailable: Boolean = true,
    val prices: List<Double?> = listOf(null, null, null, null, null),
)

data class ProductEditDraft(
    val nameEn: String = "",
    val nameCkb: String = "",
    val nameAr: String = "",
    val summaryEn: String = "",
    val summaryCkb: String = "",
    val summaryAr: String = "",
    val barcode: String = "",
    val category: String = "",
    val categoryId: String? = null,
    val attributes: List<ProductEditAttribute> = emptyList(),
    val brand: String = "",
    val costIqd: Double = 0.0,
    val tiers: List<ProductEditTier> = emptyList(),
    val trackInventory: Boolean = true,
    val isAvailable: Boolean = true,
    val images: List<String> = emptyList(),
    val colors: List<String> = emptyList(),
    val variants: List<ProductEditVariant> = emptyList(),
)

data class ProductEditCopy(
    val nameEn: String = "",
    val nameCkb: String = "",
    val nameAr: String = "",
    val summary: String = "",
    val summaryEn: String = "",
    val summaryCkb: String = "",
    val summaryAr: String = "",
    val sku: String = "",
    val category: String = "",
    val brand: String = "",
    val retailPriceIqd: Double = 0.0,
    val wholesalePriceIqd: Double = 0.0,
    val wholesaleMoq: Int = 1,
    val costPriceIqd: Double = 0.0,
    val colors: String = "",
    val size: String = "",
    val dividerPriceIqd: Double = 0.0,
    val image: String = "",
    val images: List<String> = emptyList(),
)

object ProductEdit {
    const val origin = "https://api.lanicenter.com"
    const val createPath = "/api/products"
    const val createMethod = "POST"
    const val deleteMethod = "DELETE"

    fun deletePath(id: String): String = "/api/products/$id"

    fun create(
        draft: ProductEditDraft,
        token: String,
        lang: String,
        deviceId: String = "",
    ): ProductEditProduct {
        val json = send(
            method = createMethod,
            path = createPath,
            body = createBody(draft),
            token = token,
            lang = lang,
            deviceId = deviceId,
        )
        return product(json)
    }

    fun duplicate(
        source: ProductEditCopy,
        token: String,
        lang: String,
        deviceId: String = "",
    ): ProductEditProduct {
        val json = send(
            method = createMethod,
            path = createPath,
            body = copyBody(source),
            token = token,
            lang = lang,
            deviceId = deviceId,
        )
        return product(json)
    }

    fun delete(
        id: String,
        token: String,
        lang: String,
        deviceId: String = "",
    ) {
        val encoded = encodeId(id)
        send(
            method = deleteMethod,
            path = "/api/products/$encoded",
            body = null,
            token = token,
            lang = lang,
            deviceId = deviceId,
        )
    }

    private fun createBody(draft: ProductEditDraft): JSONObject {
        val nameEn = draft.nameEn.trim()
        val nameCkb = draft.nameCkb.trim()
        val nameAr = draft.nameAr.trim()
        val primary = when {
            nameCkb.isNotEmpty() -> nameCkb
            nameEn.isNotEmpty() -> nameEn
            else -> nameAr
        }
        if (primary.isEmpty()) throw ProductEditException("validation_name")
        val summaryEn = draft.summaryEn.trim()
        val summaryCkb = draft.summaryCkb.trim()
        val summaryAr = draft.summaryAr.trim()
        val summary = when {
            summaryCkb.isNotEmpty() -> summaryCkb
            summaryEn.isNotEmpty() -> summaryEn
            else -> summaryAr
        }
        val tiers = normalizedTiers(draft.tiers)
        val retail = tiers.firstOrNull()?.priceIqd ?: 0.0
        val wholesale = if (tiers.size > 1) tiers[1].priceIqd else 0.0
        val divider = if (tiers.size > 2) tiers[2].priceIqd else 0.0
        val wholesaleMoq = if (tiers.size > 1) maxOf(tiers[1].moq, 1) else 1
        val dividerMoq = if (tiers.size > 2) maxOf(tiers[2].moq, 1) else 1
        val items = draft.variants.ifEmpty { listOf(ProductEditVariant()) }
        val stock = if (draft.trackInventory) items.sumOf { maxOf(it.stock, 0) } else 0
        val sizes = items.map { it.size.trim() }.filter { it.isNotEmpty() }
        val imageList = draft.images.map { it.trim() }.filter { it.isNotEmpty() }.take(5)
        val categoryId = draft.categoryId?.trim().orEmpty()
        val body = JSONObject()
            .put("name", primary)
            .put("nameEn", nameEn.ifEmpty { primary })
            .put("nameCkb", nameCkb.ifEmpty { primary })
            .put("nameAr", nameAr.ifEmpty { primary })
            .put("summary", summary)
            .put("summaryEn", summaryEn)
            .put("summaryCkb", summaryCkb)
            .put("summaryAr", summaryAr)
            .put("barcode", draft.barcode.trim())
            .put("category", draft.category.trim())
            .put("attributes", attributeRows(draft.attributes))
            .put("brand", draft.brand.trim())
            .put("paidPriceUsd", money(draft.costIqd))
            .put("costPriceUsd", money(draft.costIqd))
            .put("costPrice", money(draft.costIqd))
            .put("retailPrice", money(retail))
            .put("retailPriceUsd", money(retail))
            .put("wholesalePrice", money(wholesale))
            .put("wholesalePriceUsd", money(wholesale))
            .put("wholesaleMoq", wholesaleMoq)
            .put("dividerMoq", dividerMoq)
            .put("priceTiers", tierArray(tiers))
            .put("stock", stock)
            .put("isAvailable", draft.isAvailable)
            .put("trackInventory", draft.trackInventory)
            .put("skipAiLocalize", true)
            .put("images", JSONArray(imageList))
            .put("colors", encodedColors(draft.colors))
            .put("colorOptions", colorOptions(draft.colors, items))
            .put("size", sizes.joinToString(", "))
            .put("variants", JSONArray().apply { items.forEach { put(variantJSON(it, tiers)) } })
        body.put("categoryId", if (categoryId.isEmpty()) JSONObject.NULL else categoryId)
        if (divider > 0) {
            body.put("dividerPrice", money(divider))
            body.put("dividerPriceUsd", money(divider))
        } else {
            body.put("dividerPrice", JSONObject.NULL)
            body.put("dividerPriceUsd", JSONObject.NULL)
        }
        if (imageList.isNotEmpty()) body.put("image", imageList.first())
        return body
    }

    private fun copyBody(source: ProductEditCopy): JSONObject {
        val shown = displayName(source)
        val sku = source.sku.trim()
        val body = JSONObject()
            .put("name", "$shown (copy)")
            .put("nameEn", if (source.nameEn.isEmpty()) shown else "${source.nameEn} (copy)")
            .put("nameCkb", if (source.nameCkb.isEmpty()) shown else "${source.nameCkb} (copy)")
            .put("nameAr", if (source.nameAr.isEmpty()) shown else "${source.nameAr} (copy)")
            .put("summary", if (source.summaryCkb.isEmpty()) source.summary else source.summaryCkb)
            .put("summaryEn", source.summaryEn)
            .put("summaryCkb", if (source.summaryCkb.isEmpty()) source.summary else source.summaryCkb)
            .put("summaryAr", source.summaryAr)
            .put("sku", if (sku.isEmpty()) "" else "$sku-COPY")
            .put("barcode", "")
            .put("category", source.category)
            .put("brand", source.brand)
            .put("retailPriceUsd", money(source.retailPriceIqd))
            .put("wholesalePriceUsd", money(source.wholesalePriceIqd))
            .put("wholesaleMoq", if (source.wholesaleMoq < 1) 1 else source.wholesaleMoq)
            .put("paidPriceUsd", money(source.costPriceIqd))
            .put("costPriceUsd", money(source.costPriceIqd))
            .put("stockSuly", 0)
            .put("stockErbil", 0)
            .put("stock", 0)
            .put("isAvailable", false)
            .put("skipAiLocalize", true)
            .put("colors", source.colors)
            .put("size", source.size)
            .put("dividerPriceUsd", money(source.dividerPriceIqd))
        val image = source.image.trim()
        if (image.isNotEmpty()) body.put("image", image)
        if (source.images.isNotEmpty()) {
            body.put("images", JSONArray().apply { source.images.forEach { put(it) } })
        }
        return body
    }

    private fun displayName(source: ProductEditCopy): String {
        for (value in listOf(source.nameCkb, source.nameEn, source.nameAr)) {
            val trimmed = value.trim()
            if (trimmed.isNotEmpty()) return trimmed
        }
        return ""
    }

    private fun attributeRows(rows: List<ProductEditAttribute>): JSONArray {
        val out = JSONArray()
        for (row in rows) {
            val id = row.id.trim()
            if (id.isEmpty()) continue
            out.put(JSONObject().put("attribute_id", id).put("value", scalarJSON(row.value)))
        }
        return out
    }

    private fun scalarJSON(value: ProductEditScalar): Any {
        return when (value) {
            is ProductEditScalar.Text -> value.value
            is ProductEditScalar.Flag -> value.value
            is ProductEditScalar.Number -> {
                val number = value.value
                if (!number.isFinite()) {
                    0
                } else if (number % 1.0 == 0.0 && number <= Int.MAX_VALUE && number >= Int.MIN_VALUE) {
                    number.toInt()
                } else {
                    number
                }
            }
        }
    }

    private fun variantJSON(variant: ProductEditVariant, tiers: List<ProductEditTier>): JSONObject {
        val row = JSONObject()
        val id = variant.id.trim()
        if (id.isNotEmpty()) row.put("id", id)
        putText(row, "titleEn", variant.titleEn)
        putText(row, "titleCkb", variant.titleCkb)
        putText(row, "titleAr", variant.titleAr)
        putText(row, "description", variant.description)
        putText(row, "customText", variant.customText)
        val color = variant.color.trim()
        val size = variant.size.trim()
        if (color.isNotEmpty()) row.put("color", color)
        if (size.isNotEmpty()) row.put("size", size)
        val attrs = JSONObject()
        if (color.isNotEmpty()) attrs.put("Color", color)
        if (size.isNotEmpty()) attrs.put("Size", size)
        row.put("attributes", attrs)
        val padded = priceSlots(variant.prices)
        val any = padded.any { (it ?: 0.0) > 0 }
        if (any && tiers.isNotEmpty()) {
            val tierRows = JSONArray()
            for (index in tiers.indices) {
                val slot = padded.getOrNull(index)
                val price = if (slot != null && slot > 0) slot else tiers[index].priceIqd
                tierRows.put(
                    JSONObject()
                        .put("moq", maxOf(tiers[index].moq, 1))
                        .put("price", money(price)),
                )
            }
            row.put("priceTiers", tierRows)
        } else {
            row.put("priceTiers", JSONObject.NULL)
        }
        row.put("stock", maxOf(variant.stock, 0))
        row.put("isAvailable", variant.isAvailable)
        val imageUrl = variant.imageUrl.trim()
        if (imageUrl.isNotEmpty()) row.put("imageUrl", imageUrl)
        return row
    }

    private fun putText(row: JSONObject, key: String, value: String) {
        val trimmed = value.trim()
        if (trimmed.isNotEmpty()) row.put(key, trimmed)
    }

    private fun priceSlots(prices: List<Double?>): List<Double?> {
        val slots = prices.take(5).toMutableList()
        while (slots.size < 5) slots.add(null)
        return slots
    }

    private fun normalizedTiers(raw: List<ProductEditTier>): List<ProductEditTier> {
        val seen = HashSet<Int>()
        val out = ArrayList<ProductEditTier>()
        for (tier in raw) {
            if (tier.moq < 1 || tier.priceIqd <= 0 || seen.contains(tier.moq)) continue
            seen.add(tier.moq)
            out.add(tier)
            if (out.size >= 5) break
        }
        out.sortBy { it.moq }
        return out
    }

    private fun tierArray(tiers: List<ProductEditTier>): JSONArray {
        val out = JSONArray()
        for (tier in tiers) {
            out.put(JSONObject().put("moq", maxOf(tier.moq, 1)).put("price", money(tier.priceIqd)))
        }
        return out
    }

    private fun encodedColors(selected: List<String>): String {
        return selected.map { it.trim() }.filter { it.isNotEmpty() }.joinToString(", ")
    }

    private fun colorOptions(selected: List<String>, variants: List<ProductEditVariant>): JSONArray {
        val extras = ArrayList<String>()
        val images = HashMap<String, String>()
        for (variant in variants) {
            val color = variant.color.trim()
            if (color.isEmpty()) continue
            extras.add(color)
            val image = variant.imageUrl.trim()
            if (image.isEmpty()) continue
            images.putIfAbsent(color, image)
            images.putIfAbsent(color.lowercase(Locale.US), image)
        }
        val seen = HashSet<String>()
        val out = JSONArray()
        for (raw in selected + extras) {
            val name = raw.trim()
            if (name.isEmpty()) continue
            val slug = colorSlug(name)
            if (!seen.add(slug)) continue
            val row = JSONObject()
                .put("slug", slug)
                .put("nameEn", name)
                .put("nameCkb", colorLabel(name, "ckb"))
                .put("nameAr", colorLabel(name, "ar"))
                .put("hex", colorHex(name))
            val image = imageFor(name, images)
            if (image != null) row.put("imageUrl", image)
            out.put(row)
            if (out.length() >= 24) break
        }
        return out
    }

    private fun imageFor(name: String, images: Map<String, String>): String? {
        val direct = images[name]?.trim()
        if (!direct.isNullOrEmpty()) return direct
        val lower = name.lowercase(Locale.US)
        for ((key, value) in images) {
            if (key.trim().lowercase(Locale.US) == lower && value.trim().isNotEmpty()) {
                return value.trim()
            }
        }
        return null
    }

    private fun colorLabel(name: String, lang: String): String {
        val pair = colorLabels[name.lowercase(Locale.US)] ?: return name
        return when (lang) {
            "ckb" -> pair.first
            "ar" -> pair.second
            else -> name
        }
    }

    private fun colorHex(name: String): String {
        return colorHexes[name.lowercase(Locale.US)] ?: "#6B7280"
    }

    private fun colorSlug(raw: String): String {
        val lowered = raw.trim().lowercase(Locale.US)
        val out = StringBuilder()
        var dash = false
        for (ch in lowered) {
            val code = ch.code
            val ascii = code in 97..122 || code in 48..57
            if (ascii) {
                out.append(ch)
                dash = false
            } else if (out.isNotEmpty() && !dash) {
                out.append('-')
                dash = true
            }
        }
        while (out.isNotEmpty() && out.last() == '-') out.deleteCharAt(out.lastIndex)
        if (out.isEmpty()) return "custom"
        return if (out.length > 48) out.substring(0, 48) else out.toString()
    }

    private val colorLabels = mapOf(
        "black" to ("ڕەش" to "أسود"),
        "white" to ("سپی" to "أبيض"),
        "gray" to ("خۆڵەمێشی" to "رمادي"),
        "grey" to ("خۆڵەمێشی" to "رمادي"),
        "silver" to ("زیو" to "فضي"),
        "red" to ("سوور" to "أحمر"),
        "pink" to ("پەمەیی" to "وردي"),
        "orange" to ("پرتەقاڵی" to "برتقالي"),
        "yellow" to ("زەرد" to "أصفر"),
        "green" to ("سەوز" to "أخضر"),
        "teal" to ("شین-سەوز" to "أخضر مزرق"),
        "blue" to ("شین" to "أزرق"),
        "navy" to ("شینی تۆخ" to "كحلي"),
        "purple" to ("مۆر" to "بنفسجي"),
        "brown" to ("قاوەیی" to "بني"),
        "beige" to ("بێژ" to "بيج"),
        "gold" to ("زێڕین" to "ذهبي"),
        "aqua" to ("ئاوی" to "أكوا"),
        "bronze" to ("برۆنز" to "برونزي"),
        "charcoal" to ("خەڵووزی" to "فحمي"),
        "burgundy" to ("بۆرجەندی" to "بورغندي"),
        "coral" to ("مەرجانی" to "مرجاني"),
        "copper" to ("مس" to "نحاسي"),
        "chocolate" to ("شوکۆلاتە" to "شوكولاتة"),
        "forest" to ("دارستانی" to "أخضر غابي"),
        "cyan" to ("شینی کاڵ" to "سماوي"),
        "cream" to ("کرێم" to "كريمي"),
        "ivory" to ("عاجی" to "عاجي"),
        "indigo" to ("نیلەیی" to "نيلي"),
        "hot pink" to ("پەمەیی گەش" to "وردي فاقع"),
        "lime" to ("لیمۆیی" to "ليموني"),
        "lavender" to ("لاڤەندەر" to "لافندر"),
        "khaki" to ("خاکی" to "كاكي"),
        "mint" to ("نانە" to "نعناعي"),
        "maroon" to ("مەڕوون" to "كستنائي"),
        "magenta" to ("مەجێنتا" to "ماجنتا"),
        "mustard" to ("خەردەل" to "خردلي"),
        "multicolor" to ("فرەڕەنگ" to "متعدد الألوان"),
        "olive" to ("زەیتوونی" to "زيتوني"),
        "off white" to ("سپی کاڵ" to "أبيض مائل"),
    )

    private val colorHexes = mapOf(
        "aqua" to "#22D3EE",
        "beige" to "#D6C6A8",
        "black" to "#111827",
        "blue" to "#2563EB",
        "bronze" to "#CD7F32",
        "brown" to "#92400E",
        "burgundy" to "#800020",
        "charcoal" to "#36454F",
        "chocolate" to "#7B3F00",
        "copper" to "#B87333",
        "coral" to "#FF7F50",
        "cream" to "#FFFDD0",
        "cyan" to "#06B6D4",
        "forest" to "#166534",
        "gold" to "#D4A017",
        "gray" to "#6B7280",
        "green" to "#16A34A",
        "hot pink" to "#FF69B4",
        "indigo" to "#4338CA",
        "ivory" to "#FFFFF0",
        "khaki" to "#C3B091",
        "lavender" to "#C4B5FD",
        "lime" to "#84CC16",
        "magenta" to "#D946EF",
        "maroon" to "#800000",
        "mint" to "#6EE7B7",
        "multicolor" to "#6366F1",
        "mustard" to "#EAB308",
        "navy" to "#1E3A8A",
        "off white" to "#FAF9F6",
        "olive" to "#808000",
        "orange" to "#F97316",
        "pink" to "#EC4899",
        "purple" to "#7C3AED",
        "red" to "#DC2626",
        "silver" to "#C0C0C0",
        "teal" to "#0D9488",
        "white" to "#F8FAFC",
        "yellow" to "#EAB308",
    )

    private fun product(json: Any): ProductEditProduct {
        val root = json as? JSONObject ?: throw ProductEditException("err_generic")
        val row = root.optJSONObject("product") ?: root
        val sku = row.optString("sku").trim()
        val idRaw = row.optString("id").trim()
        val publicId = sku.ifEmpty { idRaw }
        if (publicId.isEmpty()) throw ProductEditException("err_generic")
        return ProductEditProduct(
            id = publicId,
            sku = publicId,
            nameEn = row.optString("nameEn"),
            nameCkb = row.optString("nameCkb"),
            nameAr = row.optString("nameAr"),
        )
    }

    private fun send(
        method: String,
        path: String,
        body: JSONObject?,
        token: String,
        lang: String,
        deviceId: String,
    ): Any {
        val access = token.trim()
        if (access.isEmpty()) throw ProductEditException("err_unauthorized")
        val connection = (URL("$origin$path").openConnection() as HttpURLConnection).apply {
            requestMethod = method
            connectTimeout = 45_000
            readTimeout = 60_000
            useCaches = false
            doOutput = body != null
            setRequestProperty("Accept", "application/json")
            setRequestProperty("Accept-Language", lang.trim().ifEmpty { "ckb" })
            setRequestProperty("X-Client", "lanicenter-supplier-flutter")
            setRequestProperty("User-Agent", "LaniSupplier/1.0.47+52 (android)")
            setRequestProperty("Authorization", "Bearer $access")
            val device = deviceId.trim()
            if (device.isNotEmpty()) setRequestProperty("X-Device-Id", device)
            if (body != null) setRequestProperty("Content-Type", "application/json")
        }
        try {
            if (body != null) {
                connection.outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }
            }
            val code = try {
                connection.responseCode
            } catch (_: SocketTimeoutException) {
                throw ProductEditException("err_timeout")
            } catch (error: ProductEditException) {
                throw error
            } catch (_: Exception) {
                throw ProductEditException("err_network")
            }
            val bytes = try {
                val stream = if (code in 200..299) {
                    connection.inputStream
                } else {
                    connection.errorStream ?: connection.inputStream
                }
                stream?.use { it.readBytes() } ?: ByteArray(0)
            } catch (_: Exception) {
                ByteArray(0)
            }
            if (code !in 200..299) {
                throw ProductEditException(failureKey(code, bytes))
            }
            if (bytes.isEmpty()) return JSONObject()
            val text = bytes.toString(Charsets.UTF_8).trim()
            return when {
                text.startsWith("{") -> JSONObject(text)
                else -> throw ProductEditException("err_generic")
            }
        } finally {
            connection.disconnect()
        }
    }

    private fun failureKey(status: Int, bytes: ByteArray): String {
        val text = bytes.toString(Charsets.UTF_8).trim()
        if (text.startsWith("{")) {
            val key = try {
                JSONObject(text).optString("errorKey").trim()
            } catch (_: Exception) {
                ""
            }
            if (key.isNotEmpty()) return key
        }
        return when (status) {
            401 -> "err_unauthorized"
            403 -> "err_forbidden"
            404 -> "err_not_found"
            413 -> "err_payload_too_large"
            408, 429, 502, 503, 504, 520, 522, 523, 530 -> "err_network"
            else -> "err_generic"
        }
    }

    private fun encodeId(id: String): String {
        val trimmed = id.trim()
        if (trimmed.isEmpty()) throw ProductEditException("err_not_found")
        val out = StringBuilder()
        for (byte in trimmed.toByteArray(Charsets.UTF_8)) {
            val value = byte.toInt() and 0xFF
            val safe = value in 48..57 || value in 65..90 || value in 97..122 ||
                value == 45 || value == 46 || value == 95 || value == 126
            if (safe) {
                out.append(value.toChar())
            } else {
                out.append('%')
                out.append(value.toString(16).uppercase(Locale.US).padStart(2, '0'))
            }
        }
        if (out.isEmpty()) throw ProductEditException("err_generic")
        return out.toString()
    }

    private fun money(value: Double): Int {
        if (!value.isFinite()) return 0
        return value.roundToInt()
    }
}
