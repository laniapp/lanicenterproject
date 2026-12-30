import Foundation

/// Seller product create and delete.
/// POST /api/products
/// DELETE /api/products/:id
///
/// Create body matches `ProductEditorSheet._save` and list duplicate
/// (`SellerApi.createProduct`). Delete matches `SellerApi.deleteProduct`.

struct ProductEditError: Error {
  let key: String
}

struct ProductEditProduct {
  let id: String
  let sku: String
  let nameEn: String
  let nameCkb: String
  let nameAr: String
}

struct ProductEditTier {
  var moq: Int
  var priceIqd: Double
}

enum ProductEditScalar {
  case text(String)
  case number(Double)
  case flag(Bool)
}

struct ProductEditAttribute {
  var id: String
  var value: ProductEditScalar
}

struct ProductEditVariant {
  var id: String = ""
  var titleEn: String = ""
  var titleCkb: String = ""
  var titleAr: String = ""
  var description: String = ""
  var customText: String = ""
  var color: String = ""
  var size: String = ""
  var imageUrl: String = ""
  var stock: Int = 0
  var isAvailable: Bool = true
  var prices: [Double?] = [nil, nil, nil, nil, nil]
}

struct ProductEditDraft {
  var nameEn: String = ""
  var nameCkb: String = ""
  var nameAr: String = ""
  var summaryEn: String = ""
  var summaryCkb: String = ""
  var summaryAr: String = ""
  var barcode: String = ""
  var category: String = ""
  var categoryId: String?
  var attributes: [ProductEditAttribute] = []
  var brand: String = ""
  var costIqd: Double = 0
  var tiers: [ProductEditTier] = []
  var trackInventory: Bool = true
  var isAvailable: Bool = true
  var images: [String] = []
  var colors: [String] = []
  var variants: [ProductEditVariant] = []
}

struct ProductEditCopy {
  var nameEn: String = ""
  var nameCkb: String = ""
  var nameAr: String = ""
  var summary: String = ""
  var summaryEn: String = ""
  var summaryCkb: String = ""
  var summaryAr: String = ""
  var sku: String = ""
  var category: String = ""
  var brand: String = ""
  var retailPriceIqd: Double = 0
  var wholesalePriceIqd: Double = 0
  var wholesaleMoq: Int = 1
  var costPriceIqd: Double = 0
  var colors: String = ""
  var size: String = ""
  var dividerPriceIqd: Double = 0
  var image: String = ""
  var images: [String] = []
}

enum ProductEdit {
  static let origin = "https://api.lanicenter.com"
  static let createPath = "/api/products"
  static let createMethod = "POST"
  static let deleteMethod = "DELETE"

  static func deletePath(_ id: String) -> String {
    "/api/products/\(id)"
  }

  static func create(
    _ draft: ProductEditDraft,
    token: String,
    lang: String,
    deviceId: String = ""
  ) async throws -> ProductEditProduct {
    let body = try createBody(draft)
    let json = try await send(
      method: createMethod,
      path: createPath,
      body: body,
      token: token,
      lang: lang,
      deviceId: deviceId
    )
    return try product(from: json)
  }

  static func duplicate(
    _ source: ProductEditCopy,
    token: String,
    lang: String,
    deviceId: String = ""
  ) async throws -> ProductEditProduct {
    let json = try await send(
      method: createMethod,
      path: createPath,
      body: copyBody(source),
      token: token,
      lang: lang,
      deviceId: deviceId
    )
    return try product(from: json)
  }

  static func delete(
    id: String,
    token: String,
    lang: String,
    deviceId: String = ""
  ) async throws {
    let encoded = try encodeId(id)
    _ = try await send(
      method: deleteMethod,
      path: "/api/products/\(encoded)",
      body: nil,
      token: token,
      lang: lang,
      deviceId: deviceId
    )
  }

  private static func createBody(_ draft: ProductEditDraft) throws -> [String: Any] {
    let nameEn = trim(draft.nameEn)
    let nameCkb = trim(draft.nameCkb)
    let nameAr = trim(draft.nameAr)
    let primary = !nameCkb.isEmpty ? nameCkb : (!nameEn.isEmpty ? nameEn : nameAr)
    if primary.isEmpty {
      throw ProductEditError(key: "validation_name")
    }
    let summaryEn = trim(draft.summaryEn)
    let summaryCkb = trim(draft.summaryCkb)
    let summaryAr = trim(draft.summaryAr)
    let summary = !summaryCkb.isEmpty ? summaryCkb : (!summaryEn.isEmpty ? summaryEn : summaryAr)
    let tiers = normalizedTiers(draft.tiers)
    let retail = tiers.first?.priceIqd ?? 0
    let wholesale = tiers.count > 1 ? tiers[1].priceIqd : 0
    let divider = tiers.count > 2 ? tiers[2].priceIqd : 0
    let wholesaleMoq = tiers.count > 1 ? max(tiers[1].moq, 1) : 1
    let dividerMoq = tiers.count > 2 ? max(tiers[2].moq, 1) : 1
    let items = draft.variants.isEmpty ? [ProductEditVariant()] : draft.variants
    let stock = draft.trackInventory
      ? items.reduce(0) { $0 + max($1.stock, 0) }
      : 0
    let sizes = items.map { trim($0.size) }.filter { !$0.isEmpty }
    let imageList = Array(
      draft.images.map { trim($0) }.filter { !$0.isEmpty }.prefix(5)
    )
    let categoryId = trim(draft.categoryId ?? "")
    var body: [String: Any] = [
      "name": primary,
      "nameEn": nameEn.isEmpty ? primary : nameEn,
      "nameCkb": nameCkb.isEmpty ? primary : nameCkb,
      "nameAr": nameAr.isEmpty ? primary : nameAr,
      "summary": summary,
      "summaryEn": summaryEn,
      "summaryCkb": summaryCkb,
      "summaryAr": summaryAr,
      "barcode": trim(draft.barcode),
      "category": trim(draft.category),
      "attributes": attributeRows(draft.attributes),
      "brand": trim(draft.brand),
      "paidPriceUsd": money(draft.costIqd),
      "costPriceUsd": money(draft.costIqd),
      "costPrice": money(draft.costIqd),
      "retailPrice": money(retail),
      "retailPriceUsd": money(retail),
      "wholesalePrice": money(wholesale),
      "wholesalePriceUsd": money(wholesale),
      "wholesaleMoq": wholesaleMoq,
      "dividerMoq": dividerMoq,
      "priceTiers": tiers.map { tier -> [String: Int] in
        ["moq": max(tier.moq, 1), "price": money(tier.priceIqd)]
      },
      "stock": stock,
      "isAvailable": draft.isAvailable,
      "trackInventory": draft.trackInventory,
      "skipAiLocalize": true,
      "images": imageList,
      "colors": encodedColors(draft.colors),
      "colorOptions": colorOptions(selected: draft.colors, variants: items),
      "size": sizes.joined(separator: ", "),
      "variants": items.map { variantJSON($0, tiers: tiers) },
    ]
    body["categoryId"] = categoryId.isEmpty ? NSNull() : categoryId
    if divider > 0 {
      body["dividerPrice"] = money(divider)
      body["dividerPriceUsd"] = money(divider)
    } else {
      body["dividerPrice"] = NSNull()
      body["dividerPriceUsd"] = NSNull()
    }
    if let first = imageList.first {
      body["image"] = first
    }
    return body
  }

  private static func copyBody(_ source: ProductEditCopy) -> [String: Any] {
    let shown = displayName(source)
    let sku = trim(source.sku)
    var body: [String: Any] = [
      "name": "\(shown) (copy)",
      "nameEn": source.nameEn.isEmpty ? shown : "\(source.nameEn) (copy)",
      "nameCkb": source.nameCkb.isEmpty ? shown : "\(source.nameCkb) (copy)",
      "nameAr": source.nameAr.isEmpty ? shown : "\(source.nameAr) (copy)",
      "summary": source.summaryCkb.isEmpty ? source.summary : source.summaryCkb,
      "summaryEn": source.summaryEn,
      "summaryCkb": source.summaryCkb.isEmpty ? source.summary : source.summaryCkb,
      "summaryAr": source.summaryAr,
      "sku": sku.isEmpty ? "" : "\(sku)-COPY",
      "barcode": "",
      "category": source.category,
      "brand": source.brand,
      "retailPriceUsd": money(source.retailPriceIqd),
      "wholesalePriceUsd": money(source.wholesalePriceIqd),
      "wholesaleMoq": source.wholesaleMoq < 1 ? 1 : source.wholesaleMoq,
      "paidPriceUsd": money(source.costPriceIqd),
      "costPriceUsd": money(source.costPriceIqd),
      "stockSuly": 0,
      "stockErbil": 0,
      "stock": 0,
      "isAvailable": false,
      "skipAiLocalize": true,
      "colors": source.colors,
      "size": source.size,
      "dividerPriceUsd": money(source.dividerPriceIqd),
    ]
    let image = trim(source.image)
    if !image.isEmpty {
      body["image"] = image
    }
    if !source.images.isEmpty {
      body["images"] = source.images
    }
    return body
  }

  private static func displayName(_ source: ProductEditCopy) -> String {
    for value in [source.nameCkb, source.nameEn, source.nameAr] {
      let trimmed = trim(value)
      if !trimmed.isEmpty { return trimmed }
    }
    return ""
  }

  private static func attributeRows(_ rows: [ProductEditAttribute]) -> [[String: Any]] {
    var out: [[String: Any]] = []
    for row in rows {
      let id = trim(row.id)
      if id.isEmpty { continue }
      out.append(["attribute_id": id, "value": scalarJSON(row.value)])
    }
    return out
  }

  private static func scalarJSON(_ value: ProductEditScalar) -> Any {
    switch value {
    case .text(let text):
      return text
    case .flag(let flag):
      return flag
    case .number(let number):
      if !number.isFinite { return 0 }
      let rounded = number.rounded()
      if rounded == number, rounded <= Double(Int.max), rounded >= Double(Int.min) {
        return Int(rounded)
      }
      return number
    }
  }

  private static func variantJSON(
    _ variant: ProductEditVariant,
    tiers: [ProductEditTier]
  ) -> [String: Any] {
    var row: [String: Any] = [:]
    let id = trim(variant.id)
    if !id.isEmpty { row["id"] = id }
    putText(row: &row, key: "titleEn", value: variant.titleEn)
    putText(row: &row, key: "titleCkb", value: variant.titleCkb)
    putText(row: &row, key: "titleAr", value: variant.titleAr)
    putText(row: &row, key: "description", value: variant.description)
    putText(row: &row, key: "customText", value: variant.customText)
    let color = trim(variant.color)
    let size = trim(variant.size)
    if !color.isEmpty { row["color"] = color }
    if !size.isEmpty { row["size"] = size }
    var attrs: [String: String] = [:]
    if !color.isEmpty { attrs["Color"] = color }
    if !size.isEmpty { attrs["Size"] = size }
    row["attributes"] = attrs
    let padded = priceSlots(variant.prices)
    let any = padded.contains { ($0 ?? 0) > 0 }
      if any, !tiers.isEmpty {
        var tierRows: [[String: Int]] = []
        for index in tiers.indices {
          let slot = index < padded.count ? padded[index] : nil
          let price: Double
          if let slot, slot > 0 {
            price = slot
          } else {
            price = tiers[index].priceIqd
          }
          tierRows.append([
            "moq": max(tiers[index].moq, 1),
            "price": money(price),
          ])
        }
        row["priceTiers"] = tierRows
      } else {
      row["priceTiers"] = NSNull()
    }
    row["stock"] = max(variant.stock, 0)
    row["isAvailable"] = variant.isAvailable
    let imageUrl = trim(variant.imageUrl)
    if !imageUrl.isEmpty { row["imageUrl"] = imageUrl }
    return row
  }

  private static func putText(row: inout [String: Any], key: String, value: String) {
    let trimmed = trim(value)
    if !trimmed.isEmpty { row[key] = trimmed }
  }

  private static func priceSlots(_ prices: [Double?]) -> [Double?] {
    var slots = Array(prices.prefix(5))
    while slots.count < 5 { slots.append(nil) }
    return slots
  }

  private static func normalizedTiers(_ raw: [ProductEditTier]) -> [ProductEditTier] {
    var seen = Set<Int>()
    var out: [ProductEditTier] = []
    for tier in raw {
      let moq = tier.moq
      if moq < 1 || tier.priceIqd <= 0 || seen.contains(moq) { continue }
      seen.insert(moq)
      out.append(ProductEditTier(moq: moq, priceIqd: tier.priceIqd))
      if out.count >= 5 { break }
    }
    out.sort { $0.moq < $1.moq }
    return out
  }

  private static func encodedColors(_ selected: [String]) -> String {
    selected.map { trim($0) }.filter { !$0.isEmpty }.joined(separator: ", ")
  }

  private static func colorOptions(
    selected: [String],
    variants: [ProductEditVariant]
  ) -> [[String: Any]] {
    var extras: [String] = []
    var images: [String: String] = [:]
    for variant in variants {
      let color = trim(variant.color)
      if color.isEmpty { continue }
      extras.append(color)
      let image = trim(variant.imageUrl)
      if image.isEmpty { continue }
      if images[color] == nil { images[color] = image }
      let lower = color.lowercased()
      if images[lower] == nil { images[lower] = image }
    }
    var seen = Set<String>()
    var out: [[String: Any]] = []
    for raw in selected + extras {
      let name = trim(raw)
      if name.isEmpty { continue }
      let slug = colorSlug(name)
      if seen.contains(slug) { continue }
      seen.insert(slug)
      var row: [String: Any] = [
        "slug": slug,
        "nameEn": name,
        "nameCkb": colorLabel(name, lang: "ckb"),
        "nameAr": colorLabel(name, lang: "ar"),
        "hex": colorHex(name),
      ]
      if let image = imageFor(name, images: images) {
        row["imageUrl"] = image
      }
      out.append(row)
      if out.count >= 24 { break }
    }
    return out
  }

  private static func imageFor(_ name: String, images: [String: String]) -> String? {
    if let direct = images[name], !trim(direct).isEmpty { return trim(direct) }
    let lower = name.lowercased()
    for (key, value) in images {
      if trim(key).lowercased() == lower, !trim(value).isEmpty {
        return trim(value)
      }
    }
    return nil
  }

  private static func colorLabel(_ name: String, lang: String) -> String {
    let key = name.lowercased()
    guard let pair = colorLabels[key] else { return name }
    if lang == "ckb" { return pair.ckb }
    if lang == "ar" { return pair.ar }
    return name
  }

  private static func colorHex(_ name: String) -> String {
    colorHexes[name.lowercased()] ?? "#6B7280"
  }

  private static func colorSlug(_ raw: String) -> String {
    let lowered = trim(raw).lowercased()
    var out = ""
    var dash = false
    for scalar in lowered.unicodeScalars {
      let code = scalar.value
      let ascii = (code >= 97 && code <= 122) || (code >= 48 && code <= 57)
      if ascii {
        out.unicodeScalars.append(scalar)
        dash = false
      } else if !out.isEmpty && !dash {
        out.append("-")
        dash = true
      }
    }
    while out.hasSuffix("-") { out.removeLast() }
    if out.isEmpty { return "custom" }
    if out.count > 48 { return String(out.prefix(48)) }
    return out
  }

  private static let colorLabels: [String: (ckb: String, ar: String)] = [
    "black": ("ڕەش", "أسود"),
    "white": ("سپی", "أبيض"),
    "gray": ("خۆڵەمێشی", "رمادي"),
    "grey": ("خۆڵەمێشی", "رمادي"),
    "silver": ("زیو", "فضي"),
    "red": ("سوور", "أحمر"),
    "pink": ("پەمەیی", "وردي"),
    "orange": ("پرتەقاڵی", "برتقالي"),
    "yellow": ("زەرد", "أصفر"),
    "green": ("سەوز", "أخضر"),
    "teal": ("شین-سەوز", "أخضر مزرق"),
    "blue": ("شین", "أزرق"),
    "navy": ("شینی تۆخ", "كحلي"),
    "purple": ("مۆر", "بنفسجي"),
    "brown": ("قاوەیی", "بني"),
    "beige": ("بێژ", "بيج"),
    "gold": ("زێڕین", "ذهبي"),
    "aqua": ("ئاوی", "أكوا"),
    "bronze": ("برۆنز", "برونزي"),
    "charcoal": ("خەڵووزی", "فحمي"),
    "burgundy": ("بۆرجەندی", "بورغندي"),
    "coral": ("مەرجانی", "مرجاني"),
    "copper": ("مس", "نحاسي"),
    "chocolate": ("شوکۆلاتە", "شوكولاتة"),
    "forest": ("دارستانی", "أخضر غابي"),
    "cyan": ("شینی کاڵ", "سماوي"),
    "cream": ("کرێم", "كريمي"),
    "ivory": ("عاجی", "عاجي"),
    "indigo": ("نیلەیی", "نيلي"),
    "hot pink": ("پەمەیی گەش", "وردي فاقع"),
    "lime": ("لیمۆیی", "ليموني"),
    "lavender": ("لاڤەندەر", "لافندر"),
    "khaki": ("خاکی", "كاكي"),
    "mint": ("نانە", "نعناعي"),
    "maroon": ("مەڕوون", "كستنائي"),
    "magenta": ("مەجێنتا", "ماجنتا"),
    "mustard": ("خەردەل", "خردلي"),
    "multicolor": ("فرەڕەنگ", "متعدد الألوان"),
    "olive": ("زەیتوونی", "زيتوني"),
    "off white": ("سپی کاڵ", "أبيض مائل"),
  ]

  private static let colorHexes: [String: String] = [
    "aqua": "#22D3EE",
    "beige": "#D6C6A8",
    "black": "#111827",
    "blue": "#2563EB",
    "bronze": "#CD7F32",
    "brown": "#92400E",
    "burgundy": "#800020",
    "charcoal": "#36454F",
    "chocolate": "#7B3F00",
    "copper": "#B87333",
    "coral": "#FF7F50",
    "cream": "#FFFDD0",
    "cyan": "#06B6D4",
    "forest": "#166534",
    "gold": "#D4A017",
    "gray": "#6B7280",
    "green": "#16A34A",
    "hot pink": "#FF69B4",
    "indigo": "#4338CA",
    "ivory": "#FFFFF0",
    "khaki": "#C3B091",
    "lavender": "#C4B5FD",
    "lime": "#84CC16",
    "magenta": "#D946EF",
    "maroon": "#800000",
    "mint": "#6EE7B7",
    "multicolor": "#6366F1",
    "mustard": "#EAB308",
    "navy": "#1E3A8A",
    "off white": "#FAF9F6",
    "olive": "#808000",
    "orange": "#F97316",
    "pink": "#EC4899",
    "purple": "#7C3AED",
    "red": "#DC2626",
    "silver": "#C0C0C0",
    "teal": "#0D9488",
    "white": "#F8FAFC",
    "yellow": "#EAB308",
  ]

  private static func product(from json: Any) throws -> ProductEditProduct {
    guard let root = json as? [String: Any] else {
      throw ProductEditError(key: "err_generic")
    }
    let row = root["product"] as? [String: Any] ?? root
    let sku = trim(text(row["sku"]))
    let idRaw = trim(text(row["id"]))
    let publicId = sku.isEmpty ? idRaw : sku
    if publicId.isEmpty {
      throw ProductEditError(key: "err_generic")
    }
    return ProductEditProduct(
      id: publicId,
      sku: publicId,
      nameEn: text(row["nameEn"]),
      nameCkb: text(row["nameCkb"]),
      nameAr: text(row["nameAr"])
    )
  }

  private static func send(
    method: String,
    path: String,
    body: [String: Any]?,
    token: String,
    lang: String,
    deviceId: String
  ) async throws -> Any {
    let access = trim(token)
    if access.isEmpty {
      throw ProductEditError(key: "err_unauthorized")
    }
    guard let url = URL(string: origin + path) else {
      throw ProductEditError(key: "err_generic")
    }
    var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
    request.httpMethod = method
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue(trim(lang).isEmpty ? "ckb" : trim(lang), forHTTPHeaderField: "Accept-Language")
    request.setValue("lanicenter-supplier-flutter", forHTTPHeaderField: "X-Client")
    request.setValue("LaniSupplier/1.0.47+52 (ios)", forHTTPHeaderField: "User-Agent")
    request.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization")
    let device = trim(deviceId)
    if !device.isEmpty {
      request.setValue(device, forHTTPHeaderField: "X-Device-Id")
    }
    if let body {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      do {
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
      } catch {
        throw ProductEditError(key: "err_generic")
      }
    }
    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await URLSession.shared.data(for: request)
    } catch let error as URLError {
      if error.code == .timedOut { throw ProductEditError(key: "err_timeout") }
      throw ProductEditError(key: "err_network")
    } catch let error as ProductEditError {
      throw error
    } catch {
      throw ProductEditError(key: "err_network")
    }
    guard let http = response as? HTTPURLResponse else {
      throw ProductEditError(key: "err_network")
    }
    if !(200..<300).contains(http.statusCode) {
      throw ProductEditError(key: failureKey(status: http.statusCode, data: data))
    }
    if data.isEmpty { return [String: Any]() }
    guard let json = try? JSONSerialization.jsonObject(with: data) else {
      throw ProductEditError(key: "err_generic")
    }
    return json
  }

  private static func failureKey(status: Int, data: Data) -> String {
    if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
      let key = trim(text(json["errorKey"]))
      if !key.isEmpty { return key }
    }
    switch status {
    case 401:
      return "err_unauthorized"
    case 403:
      return "err_forbidden"
    case 404:
      return "err_not_found"
    case 413:
      return "err_payload_too_large"
    case 408, 429, 502, 503, 504, 520, 522, 523, 530:
      return "err_network"
    default:
      return "err_generic"
    }
  }

  private static func encodeId(_ id: String) throws -> String {
    let trimmed = trim(id)
    if trimmed.isEmpty {
      throw ProductEditError(key: "err_not_found")
    }
    var allowed = CharacterSet()
    allowed.insert(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
    guard let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: allowed), !encoded.isEmpty else {
      throw ProductEditError(key: "err_generic")
    }
    return encoded
  }

  private static func money(_ value: Double) -> Int {
    if !value.isFinite { return 0 }
    return Int(value.rounded())
  }

  private static func trim(_ value: String) -> String {
    value.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private static func text(_ value: Any?) -> String {
    switch value {
    case let string as String:
      return string
    case let number as NSNumber:
      return number.stringValue
    default:
      return ""
    }
  }
}
