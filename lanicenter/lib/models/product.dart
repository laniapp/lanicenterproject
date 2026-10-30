// File: lib/models/product.dart
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:lanicenter/core/utils/pricing.dart';
import 'package:lanicenter/models/category.dart';
import 'package:lanicenter/models/product_variant.dart';

class Product {
  const Product({
    required this.id,
    this.sellerId,
    required this.sku,
    required this.name,
    required this.nameEn,
    required this.nameCkb,
    this.nameAr,
    required this.category,
    this.categoryId,
    required this.brand,
    this.colors,
    this.size,
    this.summary,
    this.summaryEn,
    this.summaryCkb,
    this.summaryAr,
    this.material,
    this.model,
    required this.price,
    this.compareAtPrice,
    required this.discountPercent,
    this.wholesalePrice,
    required this.wholesaleMoq,
    this.dividerPrice,
    required this.dividerMoq,
    this.priceTiers = const [],
    required this.priceUnit,
    required this.isAvailable,
    required this.inStock,
    required this.stockTotal,
    this.trackInventory = true,
    this.image,
    required this.images,
    this.videoUrl,
    this.variants = const [],
    this.colorOptions = const [],
    this.attributeOptions = const {},
    this.attributes = const [],
    this.sponsored = false,
    this.fulfillmentMode = 'STOCK',
    this.sourceStore,
  });

  final String id;
  final String? sellerId;
  final String sku;
  final String name;
  final String nameEn;
  final String nameCkb;
  final String? nameAr;
  final String category;
  final String? categoryId;
  final String brand;
  final String? colors;
  final String? size;
  final String? summary;
  final String? summaryEn;
  final String? summaryCkb;
  final String? summaryAr;
  final String? material;
  final String? model;
  final double price;
  final double? compareAtPrice;
  final int discountPercent;
  final double? wholesalePrice;
  final int wholesaleMoq;
  final double? dividerPrice;
  final int dividerMoq;
  final List<PriceTier> priceTiers;
  final String priceUnit;
  final bool isAvailable;
  final bool inStock;
  final int stockTotal;
  /// Mode A (`true`) = enforce qty; Mode B (`false`) = status-only / unlimited.
  final bool trackInventory;
  final String? image;
  final List<String> images;
  final String? videoUrl;
  final List<ProductVariant> variants;
  final List<ProductColorOption> colorOptions;
  final Map<String, List<String>> attributeOptions;
  final List<ProductAttributeValue> attributes;
  final bool sponsored;
  final String fulfillmentMode;
  final String? sourceStore;

  bool get isDropship =>
      fulfillmentMode.toUpperCase() == 'DROPSHIP' &&
      (sourceStore?.trim().isNotEmpty ?? false);

  /// Enforce numeric stock (Mode A). False for Mode B / dropship.
  bool get tracksInventory {
    if (fulfillmentMode.toUpperCase() == 'DROPSHIP') return false;
    return trackInventory;
  }

  /// Can buy right now (status + qty when tracked).
  bool get canPurchase => isAvailable && inStock;

  Product copyWith({
    String? id,
    String? sellerId,
    String? sku,
    String? name,
    String? nameEn,
    String? nameCkb,
    String? nameAr,
    String? category,
    String? categoryId,
    String? brand,
    String? colors,
    String? size,
    String? summary,
    String? summaryEn,
    String? summaryCkb,
    String? summaryAr,
    String? material,
    String? model,
    double? price,
    double? compareAtPrice,
    int? discountPercent,
    double? wholesalePrice,
    int? wholesaleMoq,
    double? dividerPrice,
    int? dividerMoq,
    List<PriceTier>? priceTiers,
    String? priceUnit,
    bool? isAvailable,
    bool? inStock,
    int? stockTotal,
    bool? trackInventory,
    String? image,
    List<String>? images,
    String? videoUrl,
    List<ProductVariant>? variants,
    List<ProductColorOption>? colorOptions,
    Map<String, List<String>>? attributeOptions,
    List<ProductAttributeValue>? attributes,
    bool? sponsored,
    String? fulfillmentMode,
    String? sourceStore,
  }) {
    return Product(
      id: id ?? this.id,
      sellerId: sellerId ?? this.sellerId,
      sku: sku ?? this.sku,
      name: name ?? this.name,
      nameEn: nameEn ?? this.nameEn,
      nameCkb: nameCkb ?? this.nameCkb,
      nameAr: nameAr ?? this.nameAr,
      category: category ?? this.category,
      categoryId: categoryId ?? this.categoryId,
      brand: brand ?? this.brand,
      colors: colors ?? this.colors,
      size: size ?? this.size,
      summary: summary ?? this.summary,
      summaryEn: summaryEn ?? this.summaryEn,
      summaryCkb: summaryCkb ?? this.summaryCkb,
      summaryAr: summaryAr ?? this.summaryAr,
      material: material ?? this.material,
      model: model ?? this.model,
      price: price ?? this.price,
      compareAtPrice: compareAtPrice ?? this.compareAtPrice,
      discountPercent: discountPercent ?? this.discountPercent,
      wholesalePrice: wholesalePrice ?? this.wholesalePrice,
      wholesaleMoq: wholesaleMoq ?? this.wholesaleMoq,
      dividerPrice: dividerPrice ?? this.dividerPrice,
      dividerMoq: dividerMoq ?? this.dividerMoq,
      priceTiers: priceTiers ?? this.priceTiers,
      priceUnit: priceUnit ?? this.priceUnit,
      isAvailable: isAvailable ?? this.isAvailable,
      inStock: inStock ?? this.inStock,
      stockTotal: stockTotal ?? this.stockTotal,
      trackInventory: trackInventory ?? this.trackInventory,
      image: image ?? this.image,
      images: images ?? this.images,
      videoUrl: videoUrl ?? this.videoUrl,
      variants: variants ?? this.variants,
      colorOptions: colorOptions ?? this.colorOptions,
      attributeOptions: attributeOptions ?? this.attributeOptions,
      attributes: attributes ?? this.attributes,
      sponsored: sponsored ?? this.sponsored,
      fulfillmentMode: fulfillmentMode ?? this.fulfillmentMode,
      sourceStore: sourceStore ?? this.sourceStore,
    );
  }

  bool get hasWholesale =>
      wholesalePrice != null && wholesalePrice! > 0 && wholesalePrice! < price;
  bool get hasDivider => dividerPrice != null && dividerPrice! > 0;

  bool get hasVariants => variants.length > 1;

  List<String> get uniqueColors {
    final out = <String>[];
    for (final c in colorOptions) {
      final label = c.nameEn.isNotEmpty ? c.nameEn : c.slug;
      if (label.isNotEmpty && !out.contains(label)) out.add(label);
    }
    for (final v in variants) {
      final c = v.color.trim();
      if (c.isNotEmpty && !out.contains(c)) out.add(c);
    }
    if (out.isEmpty && (colors ?? '').trim().isNotEmpty) {
      for (final part in colors!.split(RegExp(r'[,|/]'))) {
        final t = part.trim();
        if (t.isNotEmpty && !out.contains(t)) out.add(t);
      }
    }
    return out;
  }

  List<String> get uniqueSizes {
    final fromOpts = attributeOptions['Size'] ?? attributeOptions['size'];
    final out = <String>[...(fromOpts ?? const [])];
    for (final v in variants) {
      final s = v.size.trim();
      if (s.isNotEmpty && !out.contains(s)) out.add(s);
    }
    if (out.isEmpty && (size ?? '').trim().isNotEmpty) {
      for (final part in size!.split(RegExp(r'[,|/]'))) {
        final t = part.trim();
        if (t.isNotEmpty && !out.contains(t)) out.add(t);
      }
    }
    return out;
  }

  /// Lowest / highest unit prices across variants (for card "from" display).
  ({double min, double max}) get priceRange {
    if (variants.isEmpty) return (min: price, max: price);
    var minP = double.infinity;
    var maxP = 0.0;
    for (final v in variants) {
      if (v.isAvailable == false) continue;
      final unit = v.priceTiers.isNotEmpty
          ? v.priceTiers.first.unitPrice
          : (v.retailPrice > 0 ? v.retailPrice : price);
      if (unit <= 0) continue;
      if (unit < minP) minP = unit;
      if (unit > maxP) maxP = unit;
    }
    if (minP == double.infinity) return (min: price, max: price);
    return (min: minP, max: maxP);
  }

  int get minMoq {
    final tiers = Pricing.tiersFor(this);
    if (tiers.isEmpty) return 1;
    return tiers.first.minQty < 1 ? 1 : tiers.first.minQty;
  }

  /// Resolve a SKU. Prefer explicit [id], then model+color+size, then first available.
  ProductVariant? findVariant({
    String? color,
    String? size,
    String? id,
    String? model,
  }) {
    final wantId = (id ?? '').trim();
    if (wantId.isNotEmpty) {
      for (final v in variants) {
        if (v.id == wantId) return v;
      }
    }
    final c = (color ?? '').trim().toLowerCase();
    final s = (size ?? '').trim().toLowerCase();
    final m = (model ?? '').trim().toLowerCase();

    bool ok(
      ProductVariant v, {
      bool useModel = true,
      bool useColor = true,
      bool useSize = true,
    }) {
      if (v.isAvailable == false) return false;
      if (useModel && m.isNotEmpty && v.model.toLowerCase() != m) return false;
      if (useColor && c.isNotEmpty && v.color.toLowerCase() != c) return false;
      if (useSize && s.isNotEmpty && v.size.toLowerCase() != s) return false;
      return true;
    }

    ProductVariant? firstWhere(bool Function(ProductVariant v) test) {
      ProductVariant? oosFallback;
      for (final v in variants) {
        if (!test(v)) continue;
        // Prefer an in-stock match so PDP doesn't open on a red OOS
        // badge when other models of the same color are sellable.
        if (!tracksInventory || v.availableStock > 0) return v;
        oosFallback ??= v;
      }
      return oosFallback;
    }

    if (c.isNotEmpty || s.isNotEmpty || m.isNotEmpty) {
      // 1) Stay on current model when color/size exist there.
      final exact = firstWhere((v) => ok(v));
      if (exact != null) return exact;
      // 2) Color+size may belong to another model (e.g. size chip jump).
      final colorSize = firstWhere((v) => ok(v, useModel: false));
      if (colorSize != null) return colorSize;
      // 3) Soften: keep model + one axis.
      if (c.isNotEmpty) {
        final colorOnly = firstWhere((v) => ok(v, useSize: false));
        if (colorOnly != null) return colorOnly;
      }
      if (s.isNotEmpty) {
        final sizeOnly = firstWhere((v) => ok(v, useColor: false));
        if (sizeOnly != null) return sizeOnly;
      }
      // 4) Last resort without model lock.
      if (c.isNotEmpty) {
        final anyColor = firstWhere(
          (v) => ok(v, useModel: false, useSize: false),
        );
        if (anyColor != null) return anyColor;
      }
      if (s.isNotEmpty) {
        final anySize = firstWhere(
          (v) => ok(v, useModel: false, useColor: false),
        );
        if (anySize != null) return anySize;
      }
    }
    for (final v in variants) {
      if (v.isAvailable != false &&
          (!tracksInventory || v.availableStock > 0)) {
        return v;
      }
    }
    for (final v in variants) {
      if (v.isAvailable != false) return v;
    }
    return variants.isEmpty ? null : variants.first;
  }

  /// Overlay selected variant prices / stock / image onto this SPU for Pricing.
  Product pricedFor(ProductVariant? variant) {
    if (variant == null) return this;
    final inheritTiers = variant.priceTiers.isNotEmpty
        ? variant.priceTiers
        : priceTiers;
    var retail = 0.0;
    for (final t in inheritTiers) {
      if (t.unitPrice > 0) {
        retail = t.unitPrice;
        break;
      }
    }
    if (retail <= 0 && variant.retailPrice > 0) retail = variant.retailPrice;
    if (retail <= 0) retail = price;
    // Resolve a per-variant thumbnail: variant → matching colorOption → SPU.
    // Prevents every color falling back to the same SPU gallery image.
    String? colorOptionImage;
    if (variant.color.trim().isNotEmpty) {
      final key = variant.color.trim().toLowerCase();
      for (final c in colorOptions) {
        final matches =
            c.nameEn.toLowerCase() == key ||
            c.slug == key ||
            c.nameCkb.toLowerCase() == key ||
            c.nameAr.toLowerCase() == key;
        if (matches && (c.imageUrl ?? '').isNotEmpty) {
          colorOptionImage = c.imageUrl;
          break;
        }
      }
    }
    final images = <String>[
      if ((variant.imageUrl ?? '').isNotEmpty) variant.imageUrl!,
      if (colorOptionImage != null && colorOptionImage.isNotEmpty)
        colorOptionImage,
      ...this.images,
    ];
    final seen = <String>{};
    final gallery = <String>[];
    for (final u in images) {
      if (u.isEmpty || seen.contains(u)) continue;
      seen.add(u);
      gallery.add(u);
    }
    return Product(
      id: id,
      sellerId: sellerId,
      sku: variant.sku.isNotEmpty
          ? ProductVariant.canonicalizeSku(variant.sku)
          : ProductVariant.canonicalizeSku(sku),
      name: name,
      nameEn: nameEn,
      nameCkb: nameCkb,
      nameAr: nameAr,
      category: category,
      categoryId: categoryId,
      brand: brand,
      colors: colors,
      size: size,
      summary: variant.description?.isNotEmpty == true
          ? variant.description
          : summary,
      summaryEn: summaryEn,
      summaryCkb: summaryCkb,
      summaryAr: summaryAr,
      material: material,
      model: model,
      price: retail,
      compareAtPrice: compareAtPrice,
      discountPercent: discountPercent,
      wholesalePrice: inheritTiers.length > 1
          ? inheritTiers[1].unitPrice
          : variant.wholesalePrice ?? wholesalePrice,
      wholesaleMoq: inheritTiers.length > 1
          ? inheritTiers[1].minQty
          : wholesaleMoq,
      dividerPrice: inheritTiers.length > 2
          ? inheritTiers[2].unitPrice
          : variant.dividerPrice ?? dividerPrice,
      dividerMoq: inheritTiers.length > 2 ? inheritTiers[2].minQty : dividerMoq,
      priceTiers: inheritTiers,
      priceUnit: priceUnit,
      isAvailable: isAvailable && variant.isAvailable,
      inStock: tracksInventory
          ? (variant.availableStock > 0 && variant.isAvailable)
          : (isAvailable && variant.isAvailable),
      stockTotal: tracksInventory ? variant.availableStock : stockTotal,
      trackInventory: trackInventory,
      image: gallery.isNotEmpty ? gallery.first : image,
      images: gallery,
      videoUrl: videoUrl,
      variants: variants,
      colorOptions: colorOptions,
      attributeOptions: attributeOptions,
      attributes: attributes,
      sponsored: sponsored,
      fulfillmentMode: fulfillmentMode,
      sourceStore: sourceStore,
    );
  }

  factory Product.fromJson(Map<String, dynamic> json) {
    final images = <String>[];
    void pushImage(dynamic raw) {
      final u = _mediaUrlFromJson(raw);
      if (u != null && u.isNotEmpty && !images.contains(u)) images.add(u);
    }

    for (final key in const [
      'images',
      'media',
      'photos',
      'gallery',
      'imageUrls',
    ]) {
      final raw = json[key];
      if (raw is List) {
        for (final i in raw) {
          pushImage(i);
        }
      } else {
        pushImage(raw);
      }
    }
    final image =
        _mediaUrlFromJson(json['image']) ??
        _mediaUrlFromJson(json['thumbnail']) ??
        _mediaUrlFromJson(json['thumb']) ??
        _mediaUrlFromJson(json['coverImage']) ??
        _mediaUrlFromJson(json['primaryImage']) ??
        _mediaUrlFromJson(json['mainImage']);
    if (image != null && image.isNotEmpty && !images.contains(image)) {
      images.insert(0, image);
    }

    final tiersRaw = json['priceTiers'];
    final tiers = <PriceTier>[];
    if (tiersRaw is List) {
      for (final t in tiersRaw) {
        if (t is Map) {
          final m = Map<String, dynamic>.from(t);
          if (m.containsKey('moq') ||
              (m.containsKey('price') && !m.containsKey('unitPrice'))) {
            tiers.add(
              PriceTier(
                tier: 't${tiers.length + 1}',
                minQty: _toInt(m['moq'] ?? m['minQty'], fallback: 1),
                unitPrice: _toDouble(m['price'] ?? m['unitPrice']),
              ),
            );
          } else {
            tiers.add(PriceTier.fromJson(m));
          }
        }
      }
    }
    tiers.sort((a, b) => a.minQty.compareTo(b.minQty));

    final variants = <ProductVariant>[];
    final variantsRaw = json['variants'];
    if (variantsRaw is List) {
      for (final v in variantsRaw) {
        if (v is Map) {
          variants.add(ProductVariant.fromJson(Map<String, dynamic>.from(v)));
        }
      }
    }
    // SPU gallery empty → lift variant / color thumbnails so cards aren't blank.
    if (images.isEmpty) {
      for (final v in variants) {
        pushImage(v.imageUrl);
      }
    }

    final colorOptions = <ProductColorOption>[];
    final colorsRaw = json['colorOptions'];
    if (colorsRaw is List) {
      for (final c in colorsRaw) {
        if (c is Map) {
          colorOptions.add(
            ProductColorOption.fromJson(Map<String, dynamic>.from(c)),
          );
        }
      }
    }
    if (images.isEmpty) {
      for (final c in colorOptions) {
        pushImage(c.imageUrl);
      }
    }

    final attrOpts = <String, List<String>>{};
    final attrRaw = json['attributeOptions'];
    if (attrRaw is Map) {
      for (final e in attrRaw.entries) {
        final key = '${e.key}'.trim();
        if (key.isEmpty) continue;
        final vals = <String>[];
        if (e.value is List) {
          for (final x in e.value as List) {
            final s = '$x'.trim();
            if (s.isNotEmpty) vals.add(s);
          }
        }
        if (vals.isNotEmpty) attrOpts[key] = vals;
      }
    }

    final parsed = _parseSummaryLocales(
      summary: json['summary']?.toString(),
      summaryEn: json['summaryEn']?.toString(),
      summaryCkb: json['summaryCkb']?.toString(),
      summaryAr: json['summaryAr']?.toString(),
    );

    final rawId = json['id']?.toString() ?? '';
    final skuFromJson = ProductVariant.canonicalizeSku(
      json['sku']?.toString() ?? '',
    );
    final skuFromId = ProductVariant.canonicalizeSku(rawId);
    final publicId = skuFromJson.isNotEmpty
        ? skuFromJson
        : (skuFromId.isNotEmpty ? skuFromId : rawId);

    return Product(
      id: publicId,
      sellerId: json['sellerId']?.toString(),
      sku: publicId,
      name:
          json['name']?.toString() ??
          json['nameCkb']?.toString() ??
          json['nameEn']?.toString() ??
          '',
      nameEn: json['nameEn']?.toString() ?? '',
      nameCkb: json['nameCkb']?.toString() ?? '',
      nameAr: json['nameAr']?.toString(),
      category: json['category']?.toString() ?? '',
      categoryId: () {
        final v = '${json['categoryId'] ?? json['category_id'] ?? ''}'.trim();
        return v.isEmpty ? null : v;
      }(),
      brand: () {
        final b = json['brand']?.toString() ?? 'Lani Center';
        if (b.isEmpty ||
            b.toLowerCase() == 'null' ||
            (b.toUpperCase().contains('BRAND') &&
                (b.contains('⟦') || b.contains('⟧') || b.contains('?')))) {
          return 'Lani Center';
        }
        return b;
      }(),
      colors: json['colors']?.toString(),
      size: json['size']?.toString(),
      summary: parsed.plain,
      summaryEn: parsed.en,
      summaryCkb: parsed.ckb,
      summaryAr: parsed.ar,
      material: json['material']?.toString(),
      model: json['model']?.toString(),
      price: _toDouble(json['price']),
      compareAtPrice: json['compareAtPrice'] == null
          ? null
          : _toDouble(json['compareAtPrice']),
      discountPercent: _toInt(json['discountPercent']),
      wholesalePrice: json['wholesalePrice'] == null
          ? null
          : _toDouble(json['wholesalePrice']),
      wholesaleMoq: _toInt(json['wholesaleMoq'], fallback: 1),
      dividerPrice: json['dividerPrice'] == null
          ? null
          : _toDouble(json['dividerPrice']),
      dividerMoq: _toInt(json['dividerMoq'], fallback: 1),
      priceTiers: tiers,
      priceUnit: json['priceUnit']?.toString() ?? 'IQD',
      isAvailable: json['isAvailable'] != false,
      trackInventory: _parseTracksInventory(json),
      inStock: _parseInStock(json),
      stockTotal: _toInt(json['stockTotal']),
      image: image,
      images: images,
      videoUrl: () {
        final v = json['videoUrl']?.toString().trim() ?? '';
        return v.isEmpty ? null : v;
      }(),
      variants: variants,
      colorOptions: colorOptions,
      attributeOptions: attrOpts,
      attributes: () {
        final raw = json['attributes'] ?? json['attributeValues'];
        if (raw is! List) return const <ProductAttributeValue>[];
        return [
          for (final item in raw)
            if (item is Map)
              ProductAttributeValue.fromJson(Map<String, dynamic>.from(item)),
        ];
      }(),
      sponsored: json['sponsored'] == true,
      fulfillmentMode: '${json['fulfillmentMode'] ?? 'STOCK'}',
      sourceStore: json['sourceStore']?.toString(),
    );
  }

  /// Compact cards from reco / image-search / compare mini payloads.
  factory Product.fromMini(Map<String, dynamic> json) {
    final m = Map<String, dynamic>.from(json);
    m['compareAtPrice'] ??= m['listPrice'];
    m['isAvailable'] ??= true;
    m['trackInventory'] ??= true;
    // Prefer explicit stock flags from API; only invent zeros when absent.
    if (m['inStock'] == null) {
      final tracks = _parseTracksInventory(m);
      if (!tracks) {
        m['inStock'] = m['isAvailable'] != false;
        m['stockTotal'] ??= 0;
      } else {
        final stock = m['stockTotal'] ?? m['stock'] ?? m['availableStock'];
        if (stock is num) {
          m['inStock'] = stock > 0 && m['isAvailable'] != false;
          m['stockTotal'] ??= stock.toInt();
        } else if (m['isAvailable'] == false) {
          m['inStock'] = false;
          m['stockTotal'] ??= 0;
        } else {
          // Unknown — don't paint every reco card as sold out.
          m['inStock'] = true;
          m['stockTotal'] ??= 1;
        }
      }
    }
    m['stockTotal'] ??= 0;
    m['discountPercent'] ??= 0;
    m['wholesaleMoq'] ??= 1;
    m['dividerMoq'] ??= 1;
    m['sku'] ??= m['id'] ?? '';
    return Product.fromJson(m);
  }

  /// Never show packed JSON (`{"en":...}`) in the UI.
  static ({String? plain, String? en, String? ckb, String? ar})
  _parseSummaryLocales({
    String? summary,
    String? summaryEn,
    String? summaryCkb,
    String? summaryAr,
  }) {
    String? clean(String? v) {
      final t = v?.trim();
      if (t == null || t.isEmpty) return null;
      if (t.startsWith('{') && t.contains('"ckb"')) return null;
      return t;
    }

    var en = clean(summaryEn);
    var ckb = clean(summaryCkb);
    var ar = clean(summaryAr);
    final raw = summary?.trim() ?? '';

    if (raw.startsWith('{') && raw.contains('"ckb"')) {
      try {
        final map = jsonDecode(raw);
        if (map is Map) {
          en ??= clean(map['en']?.toString());
          ckb ??= clean(map['ckb']?.toString());
          ar ??= clean(map['ar']?.toString());
        }
      } catch (e) {
        debugPrint('[product] summary json parse failed: $e');
      }
    } else {
      final plain = clean(summary);
      en ??= plain;
      ckb ??= plain;
      ar ??= plain;
    }
    return (plain: ckb ?? en ?? ar, en: en, ckb: ckb, ar: ar);
  }

  Map<String, dynamic> toLocalJson() => {
    'id': id,
    'sku': sku,
    'name': name,
    'nameEn': nameEn,
    'nameCkb': nameCkb,
    'nameAr': nameAr,
    'category': category,
    'brand': brand,
    'colors': colors,
    'size': size,
    'summary': summary,
    'summaryEn': summaryEn,
    'summaryCkb': summaryCkb,
    'summaryAr': summaryAr,
    'material': material,
    'model': model,
    'price': price,
    'compareAtPrice': compareAtPrice,
    'discountPercent': discountPercent,
    'wholesalePrice': wholesalePrice,
    'wholesaleMoq': wholesaleMoq,
    'dividerPrice': dividerPrice,
    'dividerMoq': dividerMoq,
    'priceTiers': priceTiers
        .map(
          (t) => {'tier': t.tier, 'minQty': t.minQty, 'unitPrice': t.unitPrice},
        )
        .toList(),
    'priceUnit': priceUnit,
    'isAvailable': isAvailable,
    'inStock': inStock,
    'stockTotal': stockTotal,
    'trackInventory': trackInventory,
    'image': image,
    'images': images,
    'videoUrl': videoUrl,
    'variants': variants
        .map(
          (v) => {
            'id': v.id,
            'sku': v.sku,
            'attributes': v.attributes,
            'titleEn': v.titleEn,
            'titleCkb': v.titleCkb,
            'titleAr': v.titleAr,
            'description': v.description,
            'customText': v.customText,
            'imageUrl': v.imageUrl,
            'retailPrice': v.retailPrice,
            'wholesalePrice': v.wholesalePrice,
            'dividerPrice': v.dividerPrice,
            'priceTiers': v.priceTiers
                .map(
                  (t) => {
                    'tier': t.tier,
                    'minQty': t.minQty,
                    'unitPrice': t.unitPrice,
                  },
                )
                .toList(),
            'stock': v.stock,
            'stockReserved': v.stockReserved,
            'isAvailable': v.isAvailable,
          },
        )
        .toList(),
    'colorOptions': colorOptions
        .map(
          (c) => {
            'slug': c.slug,
            'nameEn': c.nameEn,
            'nameCkb': c.nameCkb,
            'nameAr': c.nameAr,
            'hex': c.hex,
            'imageUrl': c.imageUrl,
          },
        )
        .toList(),
    'attributeOptions': attributeOptions,
    'sponsored': sponsored,
    'fulfillmentMode': fulfillmentMode,
    'sourceStore': sourceStore,
  };

  /// Accept string URLs or `{url|src|path|image|imageUrl: ...}` maps from API.
  static String? _mediaUrlFromJson(dynamic v) {
    if (v == null) return null;
    if (v is String) {
      final s = v.trim();
      if (s.isEmpty || s == 'null' || s == 'undefined') return null;
      // Accidental Map.toString() from older clients — recover the url=… bit.
      if (s.startsWith('{') && s.contains(':')) {
        final m = RegExp(
          r'(?:url|src|path|imageUrl|image|href)\s*[:=]\s*([^,}\s]+)',
          caseSensitive: false,
        ).firstMatch(s);
        if (m != null) {
          final recovered = m
              .group(1)
              ?.trim()
              .replaceAll(RegExp(r'''["']'''), '');
          if (recovered != null && recovered.isNotEmpty) return recovered;
        }
      }
      return s;
    }
    if (v is Map) {
      for (final key in const [
        'url',
        'src',
        'path',
        'image',
        'imageUrl',
        'href',
        'secure_url',
        'publicUrl',
        'thumbnail',
        'thumb',
        'original',
      ]) {
        final raw = v[key];
        if (raw is String && raw.trim().isNotEmpty) return raw.trim();
        if (raw is Map) {
          final nested = _mediaUrlFromJson(raw);
          if (nested != null) return nested;
        }
      }
    }
    final s = v.toString().trim();
    if (s.startsWith('http') ||
        s.startsWith('/') ||
        s.startsWith('uploads') ||
        s.startsWith('media')) {
      return s;
    }
    return null;
  }

  static bool _parseTracksInventory(Map<String, dynamic> json) {
    if ('${json['fulfillmentMode'] ?? ''}'.toUpperCase() == 'DROPSHIP') {
      return false;
    }
    return json['trackInventory'] != false;
  }

  static bool _parseInStock(Map<String, dynamic> json) {
    if (json['isAvailable'] == false) return false;
    if (!_parseTracksInventory(json)) {
      // Mode B / dropship: status only — never treat null/0 qty as OOS.
      if (json['inStock'] == false) return false;
      return true;
    }
    if (json['inStock'] == true) return true;
    if (json['inStock'] == false) return false;
    return _toInt(json['stockTotal']) > 0;
  }

  static double _toDouble(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '') ?? 0;
  }

  static int _toInt(dynamic v, {int fallback = 0}) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '') ?? fallback;
  }
}

class ProductPage {
  const ProductPage({
    required this.items,
    required this.total,
    required this.page,
    required this.pageSize,
    required this.totalPages,
  });

  final List<Product> items;
  final int total;
  final int page;
  final int pageSize;
  final int totalPages;

  factory ProductPage.fromJson(Map<String, dynamic> json) {
    final raw = json['items'];
    final items = <Product>[];
    if (raw is List) {
      for (final e in raw) {
        if (e is Map<String, dynamic>) items.add(Product.fromJson(e));
      }
    }
    return ProductPage(
      items: items,
      total: Product._toInt(json['total']),
      page: Product._toInt(json['page'], fallback: 1),
      pageSize: Product._toInt(json['pageSize'], fallback: 24),
      totalPages: Product._toInt(json['totalPages'], fallback: 1),
    );
  }
}
