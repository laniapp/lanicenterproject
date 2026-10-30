import 'package:lanicenter_supplier/core/i18n/localized_name.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/models/category_models.dart';

class MoqPriceTier {
  const MoqPriceTier({required this.moq, required this.price});

  final int moq;
  final double price;

  Map<String, dynamic> toJson() => {'moq': moq, 'price': price.round()};

  factory MoqPriceTier.fromJson(Map<String, dynamic> json) {
    final moq = _i(json['moq'] ?? json['minQty'] ?? json['qty']);
    return MoqPriceTier(
      moq: moq < 1 ? 1 : moq,
      price: _d(json['price'] ?? json['unitPrice']),
    );
  }
}

List<MoqPriceTier> parseMoqPriceTiers(dynamic raw) {
  if (raw is! List) return const [];
  final out = <MoqPriceTier>[];
  final seen = <int>{};
  for (final item in raw) {
    if (item is! Map) continue;
    final row = MoqPriceTier.fromJson(Map<String, dynamic>.from(item));
    if (row.price <= 0) continue;
    if (seen.contains(row.moq)) continue;
    seen.add(row.moq);
    out.add(row);
    if (out.length >= 5) break;
  }
  out.sort((a, b) => a.moq.compareTo(b.moq));
  return out;
}

class ProductVariantItem {
  const ProductVariantItem({
    this.id = '',
    this.sku = '',
    this.titleEn = '',
    this.titleCkb = '',
    this.titleAr = '',
    this.description = '',
    this.customText = '',
    this.color = '',
    this.size = '',
    this.imageUrl,
    this.stock = 0,
    this.isAvailable = true,
    this.priceTiers,
    this.prices = const [null, null, null, null, null],
  });

  final String id;
  final String sku;
  final String titleEn;
  final String titleCkb;
  final String titleAr;
  final String description;
  final String customText;
  final String color;
  final String size;
  final String? imageUrl;
  final int stock;
  final bool isAvailable;
  /// Null = full inherit from product.
  final List<MoqPriceTier>? priceTiers;
  /// Positional override prices aligned to product MOQ slots (null = inherit cell).
  final List<double?> prices;

  String get displayTitle {
    final t = titleCkb.trim().isNotEmpty
        ? titleCkb
        : titleEn.trim().isNotEmpty
            ? titleEn
            : titleAr;
    if (t.trim().isNotEmpty) return t.trim();
    final parts = [color, size].where((s) => s.trim().isNotEmpty);
    return parts.join(' · ');
  }

  ProductVariantItem copyWith({
    String? id,
    String? sku,
    String? titleEn,
    String? titleCkb,
    String? titleAr,
    String? description,
    String? customText,
    String? color,
    String? size,
    String? imageUrl,
    int? stock,
    bool? isAvailable,
    List<MoqPriceTier>? priceTiers,
    List<double?>? prices,
    bool clearImage = false,
  }) {
    return ProductVariantItem(
      id: id ?? this.id,
      sku: sku ?? this.sku,
      titleEn: titleEn ?? this.titleEn,
      titleCkb: titleCkb ?? this.titleCkb,
      titleAr: titleAr ?? this.titleAr,
      description: description ?? this.description,
      customText: customText ?? this.customText,
      color: color ?? this.color,
      size: size ?? this.size,
      imageUrl: clearImage ? null : (imageUrl ?? this.imageUrl),
      stock: stock ?? this.stock,
      isAvailable: isAvailable ?? this.isAvailable,
      priceTiers: priceTiers ?? this.priceTiers,
      prices: prices ?? this.prices,
    );
  }

  Map<String, dynamic> toApiJson(List<MoqPriceTier> productTiers) {
    final attrs = <String, String>{};
    if (color.trim().isNotEmpty) attrs['Color'] = color.trim();
    if (size.trim().isNotEmpty) attrs['Size'] = size.trim();
    final slots = List<double?>.from(prices);
    while (slots.length < 5) {
      slots.add(null);
    }
    final any = slots.take(5).any((p) => p != null && p > 0);
    List<Map<String, dynamic>>? tiersJson;
    if (any && productTiers.isNotEmpty) {
      tiersJson = [
        for (var i = 0; i < productTiers.length; i++)
          {
            'moq': productTiers[i].moq,
            'price': ((slots[i] != null && slots[i]! > 0)
                    ? slots[i]!
                    : productTiers[i].price)
                .round(),
          },
      ];
    }
    return {
      if (id.trim().isNotEmpty) 'id': id,
      // SKU is server-allocated (LC-********) and immutable — never send edits.
      if (titleEn.trim().isNotEmpty) 'titleEn': titleEn.trim(),
      if (titleCkb.trim().isNotEmpty) 'titleCkb': titleCkb.trim(),
      if (titleAr.trim().isNotEmpty) 'titleAr': titleAr.trim(),
      if (description.trim().isNotEmpty) 'description': description.trim(),
      if (customText.trim().isNotEmpty) 'customText': customText.trim(),
      if (color.trim().isNotEmpty) 'color': color.trim(),
      if (size.trim().isNotEmpty) 'size': size.trim(),
      'attributes': attrs,
      'priceTiers': tiersJson,
      'stock': stock < 0 ? 0 : stock,
      'isAvailable': isAvailable,
      if ((imageUrl ?? '').trim().isNotEmpty) 'imageUrl': imageUrl!.trim(),
    };
  }

  factory ProductVariantItem.fromJson(
    Map<String, dynamic> json, {
    List<MoqPriceTier> productTiers = const [],
  }) {
    final attrs = json['attributes'];
    final attrMap = attrs is Map
        ? Map<String, dynamic>.from(attrs)
        : <String, dynamic>{};
    final color =
        '${json['color'] ?? attrMap['Color'] ?? attrMap['color'] ?? ''}'.trim();
    final size =
        '${json['size'] ?? attrMap['Size'] ?? attrMap['size'] ?? ''}'.trim();
    final saved = parseMoqPriceTiers(json['priceTiers']);
    final prices = List<double?>.filled(5, null);
    if (saved.isNotEmpty) {
      if (productTiers.isNotEmpty) {
        for (var i = 0; i < productTiers.length && i < 5; i++) {
          final hit = saved.where((r) => r.moq == productTiers[i].moq);
          if (hit.isNotEmpty) prices[i] = hit.first.price;
        }
      } else {
        for (var i = 0; i < saved.length && i < 5; i++) {
          prices[i] = saved[i].price;
        }
      }
    }
    return ProductVariantItem(
      id: '${json['id'] ?? ''}',
      sku: '${json['sku'] ?? ''}',
      titleEn: '${json['titleEn'] ?? ''}',
      titleCkb: '${json['titleCkb'] ?? ''}',
      titleAr: '${json['titleAr'] ?? ''}',
      description: '${json['description'] ?? ''}',
      customText: '${json['customText'] ?? ''}',
      color: color,
      size: size,
      imageUrl: json['imageUrl']?.toString(),
      stock: _i(json['stock']),
      isAvailable: json['isAvailable'] != false,
      priceTiers: saved.isEmpty ? null : saved,
      prices: prices,
    );
  }
}

class ProductItem {
  const ProductItem({
    required this.id,
    required this.nameEn,
    required this.nameCkb,
    required this.nameAr,
    required this.sku,
    this.barcode = '',
    this.category = '',
    this.categoryId,
    this.brand = '',
    this.image,
    this.images = const [],
    this.retailPriceUsd = 0,
    this.wholesalePriceUsd = 0,
    this.wholesaleMoq = 1,
    this.costPriceUsd = 0,
    this.isAvailable = true,
    this.trackInventory = true,
    this.stockSuly = 0,
    this.stockErbil = 0,
    this.summary = '',
    this.summaryEn = '',
    this.summaryCkb = '',
    this.summaryAr = '',
    this.colors = '',
    this.size = '',
    this.dividerPriceUsd = 0,
    this.dividerMoq = 1,
    this.priceTiers = const [],
    this.variants = const [],
    this.videoUrl,
    this.attributeValues = const [],
    this.fulfillmentMode = 'STOCK',
    this.sourceStore,
    this.sourceUrl,
    this.sourceExternalId,
    this.sourceCostIqd,
    this.dropshipStatus = 'READY',
  });

  final String id;
  final String nameEn;
  final String nameCkb;
  final String nameAr;
  final String sku;
  final String barcode;
  final String category;
  final String? categoryId;
  final String brand;
  final String? image;
  final List<String> images;
  final double retailPriceUsd;
  final double wholesalePriceUsd;
  final int wholesaleMoq;
  final double costPriceUsd;
  final bool isAvailable;
  /// Mode A (`true`) = numeric qty; Mode B (`false`) = status toggle only.
  final bool trackInventory;
  final int stockSuly;
  final int stockErbil;
  final String summary;
  final String summaryEn;
  final String summaryCkb;
  final String summaryAr;
  final String colors;
  final String size;
  final double dividerPriceUsd;
  final int dividerMoq;
  final List<MoqPriceTier> priceTiers;
  final List<ProductVariantItem> variants;
  final String? videoUrl;
  final List<ProductAttributeValue> attributeValues;
  final String fulfillmentMode;
  final String? sourceStore;
  final String? sourceUrl;
  final String? sourceExternalId;
  final double? sourceCostIqd;
  final String dropshipStatus;

  bool get isDropship => fulfillmentMode.toUpperCase() == 'DROPSHIP';

  /// Sellable for list badges / filters (honors Mode A vs Mode B).
  bool get effectivelyInStock =>
      isAvailable && (!trackInventory || totalStock > 0);

  int get totalStock {
    if (variants.isNotEmpty) {
      return variants.fold<int>(0, (s, v) => s + (v.stock < 0 ? 0 : v.stock));
    }
    final combined = stockSuly + stockErbil;
    return combined > 0 ? combined : stockSuly;
  }

  String get displayName => nameFor(AppLang.ckb);

  String nameFor(AppLang lang) => localizedTriple(
        lang: lang,
        nameEn: nameEn,
        nameCkb: nameCkb,
        nameAr: nameAr,
      );

  String summaryFor(AppLang lang) => localizedTriple(
        lang: lang,
        nameEn: summaryEn,
        nameCkb: summaryCkb.isNotEmpty ? summaryCkb : summary,
        nameAr: summaryAr,
        fallback: summary,
      );

  List<String> get gallery {
    final out = <String>[];
    for (final u in images) {
      final s = u.trim();
      if (s.isNotEmpty && !out.contains(s)) out.add(s);
    }
    final primary = (image ?? '').trim();
    if (primary.isNotEmpty && !out.contains(primary)) out.insert(0, primary);
    return out.take(5).toList();
  }

  factory ProductItem.fromJson(Map<String, dynamic> json) {
    final moq = _i(json['wholesaleMoq']);
    final rawImages = json['images'];
    final list = <String>[];
    if (rawImages is List) {
      for (final item in rawImages) {
        final s = '$item'.trim();
        if (s.isNotEmpty) list.add(s);
      }
    }
    final summaryFallback = '${json['summary'] ?? ''}';
    var tiers = parseMoqPriceTiers(json['priceTiers']);
    if (tiers.isEmpty) {
      final retail = _d(json['retailPriceUsd'] ?? json['retailPrice']);
      final wholesale = _d(json['wholesalePriceUsd'] ?? json['wholesalePrice']);
      final divider = _d(json['dividerPriceUsd'] ?? json['dividerPrice']);
      if (retail > 0) tiers = [...tiers, MoqPriceTier(moq: 1, price: retail)];
      if (wholesale > 0) {
        final wm = moq < 1 ? 1 : moq;
        tiers = [...tiers, MoqPriceTier(moq: wm, price: wholesale)];
      }
      if (divider > 0) {
        final dm = _i(json['dividerMoq']);
        tiers = [
          ...tiers,
          MoqPriceTier(moq: dm < 1 ? 1 : dm, price: divider),
        ];
      }
    }
    final rawVariants = json['variants'];
    final variants = <ProductVariantItem>[];
    if (rawVariants is List) {
      for (final item in rawVariants) {
        if (item is! Map) continue;
        variants.add(
          ProductVariantItem.fromJson(
            Map<String, dynamic>.from(item),
            productTiers: tiers,
          ),
        );
      }
    }
    final sku = '${json['sku'] ?? ''}'.trim();
    final idRaw = '${json['id'] ?? ''}'.trim();
    final publicId = sku.isNotEmpty ? sku : idRaw;
    return ProductItem(
      id: publicId,
      nameEn: '${json['nameEn'] ?? ''}',
      nameCkb: '${json['nameCkb'] ?? ''}',
      nameAr: '${json['nameAr'] ?? ''}',
      sku: publicId.isNotEmpty ? publicId : sku,
      barcode: '${json['barcode'] ?? ''}',
      category: '${json['category'] ?? ''}',
      categoryId: () {
        final v = '${json['categoryId'] ?? json['category_id'] ?? ''}'.trim();
        return v.isEmpty ? null : v;
      }(),
      brand: '${json['brand'] ?? ''}',
      image: json['image']?.toString(),
      images: list,
      retailPriceUsd: tiers.isNotEmpty
          ? tiers.first.price
          : _d(json['retailPriceUsd'] ?? json['retailPrice']),
      wholesalePriceUsd: tiers.length > 1
          ? tiers[1].price
          : _d(json['wholesalePriceUsd'] ?? json['wholesalePrice']),
      wholesaleMoq: tiers.length > 1
          ? tiers[1].moq
          : (moq < 1 ? 1 : moq),
      costPriceUsd: _d(json['paidPriceUsd'] ?? json['costPriceUsd'] ?? json['costPrice']),
      isAvailable: json['isAvailable'] != false,
      trackInventory: json['trackInventory'] != false,
      stockSuly: _i(json['stockSuly'] ?? json['stock']),
      stockErbil: _i(json['stockErbil']),
      summary: summaryFallback,
      summaryEn: '${json['summaryEn'] ?? ''}'.trim().isNotEmpty
          ? '${json['summaryEn']}'
          : summaryFallback,
      summaryCkb: '${json['summaryCkb'] ?? ''}'.trim().isNotEmpty
          ? '${json['summaryCkb']}'
          : summaryFallback,
      summaryAr: '${json['summaryAr'] ?? ''}'.trim().isNotEmpty
          ? '${json['summaryAr']}'
          : summaryFallback,
      colors: '${json['colors'] ?? ''}',
      size: '${json['size'] ?? ''}',
      dividerPriceUsd: tiers.length > 2
          ? tiers[2].price
          : _d(json['dividerPriceUsd'] ?? json['dividerPrice']),
      dividerMoq: tiers.length > 2
          ? tiers[2].moq
          : () {
              final m = _i(json['dividerMoq']);
              return m < 1 ? 1 : m;
            }(),
      priceTiers: tiers,
      variants: variants,
      videoUrl: () {
        final v = '${json['videoUrl'] ?? ''}'.trim();
        return v.isEmpty ? null : v;
      }(),
      attributeValues: () {
        final raw = json['attributes'] ?? json['attributeValues'];
        if (raw is! List) return const <ProductAttributeValue>[];
        return [
          for (final item in raw)
            if (item is Map)
              ProductAttributeValue.fromJson(Map<String, dynamic>.from(item)),
        ];
      }(),
    
      fulfillmentMode: '${json['fulfillmentMode'] ?? 'STOCK'}',
      sourceStore: json['sourceStore']?.toString(),
      sourceUrl: json['sourceUrl']?.toString(),
      sourceExternalId: json['sourceExternalId']?.toString(),
      sourceCostIqd: json['sourceCostIqd'] == null ? null : _d(json['sourceCostIqd']),
      dropshipStatus: '${json['dropshipStatus'] ?? 'READY'}',
);
  }
}

class ProductsPage {
  const ProductsPage({
    required this.items,
    required this.total,
    required this.page,
    required this.pageSize,
    required this.totalPages,
  });

  final List<ProductItem> items;
  final int total;
  final int page;
  final int pageSize;
  final int totalPages;

  factory ProductsPage.fromJson(dynamic data) {
    if (data is List) {
      final items = data
          .whereType<Map>()
          .map((e) => ProductItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      return ProductsPage(
        items: items,
        total: items.length,
        page: 1,
        pageSize: items.length,
        totalPages: 1,
      );
    }
    final map = Map<String, dynamic>.from(data as Map);
    final raw = map['items'];
    final items = (raw is List)
        ? raw
            .whereType<Map>()
            .map((e) => ProductItem.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <ProductItem>[];
    final total = _i(map['total']);
    final page = _i(map['page']);
    final pageSize = _i(map['pageSize']);
    final totalPages = _i(map['totalPages']);
    return ProductsPage(
      items: items,
      total: total > 0 ? total : items.length,
      page: page > 0 ? page : 1,
      pageSize: pageSize > 0 ? pageSize : items.length,
      totalPages: totalPages > 0
          ? totalPages
          : (pageSize > 0
              ? ((total > 0 ? total : items.length) / pageSize).ceil().clamp(1, 999999)
              : 1),
    );
  }
}

double _d(dynamic v) => (v is num) ? v.toDouble() : double.tryParse('$v') ?? 0;
int _i(dynamic v) => (v is num) ? v.toInt() : int.tryParse('$v') ?? 0;
