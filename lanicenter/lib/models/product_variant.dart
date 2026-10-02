// File: lib/models/product_variant.dart
import 'dart:math' as math;

import 'package:lanicenter/core/utils/color_labels.dart';
import 'package:lanicenter/core/utils/pricing.dart';

class ProductColorOption {
  const ProductColorOption({
    required this.slug,
    required this.nameEn,
    required this.nameCkb,
    required this.nameAr,
    required this.hex,
    this.imageUrl,
  });

  final String slug;
  final String nameEn;
  final String nameCkb;
  final String nameAr;
  final String hex;
  final String? imageUrl;

  String labelFor(String langCode) {
    final en = nameEn.trim().isNotEmpty ? nameEn.trim() : slug;
    final ckb = nameCkb.trim();
    final ar = nameAr.trim();
    final enLower = en.toLowerCase();
    switch (langCode) {
      case 'ar':
        if (ar.isNotEmpty && ar.toLowerCase() != enLower) return ar;
        return localizeColorName(en, 'ar');
      case 'en':
        return en.isNotEmpty ? en : (ckb.isNotEmpty ? ckb : slug);
      default:
        if (ckb.isNotEmpty && ckb.toLowerCase() != enLower) return ckb;
        return localizeColorName(en, 'ckb');
    }
  }

  factory ProductColorOption.fromJson(Map<String, dynamic> json) {
    final nameEn = '${json['nameEn'] ?? json['name'] ?? ''}'.trim();
    final nameCkb = '${json['nameCkb'] ?? ''}'.trim();
    final nameAr = '${json['nameAr'] ?? ''}'.trim();
    return ProductColorOption(
      slug: '${json['slug'] ?? ''}'.trim().toLowerCase(),
      nameEn: nameEn,
      // Do not copy English into ckb/ar — [labelFor] falls back to i18n map.
      nameCkb: nameCkb,
      nameAr: nameAr,
      hex: _normHex(json['hex']),
      imageUrl: json['imageUrl']?.toString(),
    );
  }

  static String _normHex(dynamic raw) {
    var h = '${raw ?? ''}'.trim();
    if (h.isEmpty) return '#6B7280';
    if (!h.startsWith('#')) h = '#$h';
    if (h.length == 4) {
      h = '#${h[1]}${h[1]}${h[2]}${h[2]}${h[3]}${h[3]}';
    }
    return h.toUpperCase();
  }
}

class ProductVariant {
  const ProductVariant({
    required this.id,
    required this.sku,
    required this.attributes,
    this.titleEn,
    this.titleCkb,
    this.titleAr,
    this.description,
    this.customText,
    this.imageUrl,
    required this.retailPrice,
    this.wholesalePrice,
    this.dividerPrice,
    this.priceTiers = const [],
    required this.stock,
    this.stockReserved = 0,
    required this.isAvailable,
  });

  final String id;
  final String sku;
  final Map<String, String> attributes;
  final String? titleEn;
  final String? titleCkb;
  final String? titleAr;
  final String? description;
  final String? customText;
  final String? imageUrl;
  final double retailPrice;
  final double? wholesalePrice;
  final double? dividerPrice;
  final List<PriceTier> priceTiers;
  final int stock;
  final int stockReserved;
  final bool isAvailable;

  /// Real bookable stock after subtracting the seller-side hold.
  /// Clamped to `[0, stock]` so a bad `stockReserved` never overshoots.
  int get availableStock {
    final avail = stock - stockReserved;
    return math.max(0, math.min(stock, avail));
  }

  String get color =>
      attributes['Color'] ?? attributes['color'] ?? '';
  String get size => attributes['Size'] ?? attributes['size'] ?? '';
  String get model =>
      attributes['Model'] ?? attributes['model'] ?? '';

  static bool looksLikeSkuId(String raw) {
    final t = raw.trim().toUpperCase();
    if (t.isEmpty) return false;
    return RegExp(r'^[A-Z]{1,4}-[0-9A-F]{4,}$').hasMatch(t);
  }

  static String canonicalizeSku(String raw) {
    final t = raw.trim().toUpperCase();
    if (t.isEmpty) return t;
    final hex = RegExp(r'^[A-Z]{1,4}-([0-9A-F]{6,12})$').firstMatch(t);
    if (hex != null) {
      var tail = hex.group(1)!;
      if (tail.length > 8) tail = tail.substring(0, 8);
      if (tail.length < 8) tail = tail.padLeft(8, '0');
      return 'LC-$tail';
    }
    final num = RegExp(r'^[A-Z]{1,4}-(\d{1,8})$').firstMatch(t);
    if (num != null) {
      final tail = int.parse(num.group(1)!)
          .toRadixString(16)
          .toUpperCase()
          .padLeft(8, '0');
      return 'LC-$tail';
    }
    return t.startsWith('P-') ? t.replaceFirst('P-', 'LC-') : t;
  }

  String titleFor(String langCode) {
    final raw = switch (langCode) {
      'ar' => (titleAr ?? titleEn ?? titleCkb ?? '').trim(),
      'en' => (titleEn ?? titleCkb ?? titleAr ?? '').trim(),
      _ => (titleCkb ?? titleEn ?? titleAr ?? '').trim(),
    };
    if (ProductVariant.looksLikeSkuId(raw)) return '';
    return raw;
  }

  String attrsLabel({
    String langCode = 'en',
    List<ProductColorOption> colorOptions = const [],
  }) {
    final parts = <String>[];
    if (model.isNotEmpty) parts.add(model);
    if (color.isNotEmpty) {
      parts.add(colorLabelFor(color, langCode, colorOptions: colorOptions));
    }
    if (size.isNotEmpty) parts.add(size);
    if ((customText ?? '').trim().isNotEmpty) parts.add(customText!.trim());
    return parts.join(' · ');
  }

  static String colorLabelFor(
    String raw,
    String langCode, {
    List<ProductColorOption> colorOptions = const [],
  }) {
    final key = raw.trim();
    if (key.isEmpty) return key;
    for (final o in colorOptions) {
      if (o.nameEn.toLowerCase() == key.toLowerCase() ||
          o.slug == key.toLowerCase() ||
          o.nameCkb.toLowerCase() == key.toLowerCase() ||
          o.nameAr.toLowerCase() == key.toLowerCase()) {
        return o.labelFor(langCode);
      }
    }
    return localizeColorName(key, langCode);
  }

  factory ProductVariant.fromJson(Map<String, dynamic> json) {
    final attrsRaw = json['attributes'];
    final attrs = <String, String>{};
    if (attrsRaw is Map) {
      for (final e in attrsRaw.entries) {
        final k = '${e.key}'.trim();
        final v = '${e.value}'.trim();
        if (k.isNotEmpty && v.isNotEmpty) attrs[k] = v;
      }
    }
    final color = '${json['color'] ?? attrs['Color'] ?? attrs['color'] ?? ''}'
        .trim();
    final size =
        '${json['size'] ?? attrs['Size'] ?? attrs['size'] ?? ''}'.trim();
    if (color.isNotEmpty) attrs['Color'] = color;
    if (size.isNotEmpty) attrs['Size'] = size;

    final tiersRaw = json['priceTiers'];
    final tiers = <PriceTier>[];
    if (tiersRaw is List) {
      for (final t in tiersRaw) {
        if (t is Map) {
          final m = Map<String, dynamic>.from(t);
          // Support {moq, price} and {tier, minQty, unitPrice}
          if (m.containsKey('moq') || m.containsKey('price')) {
            final idx = tiers.length;
            tiers.add(
              PriceTier(
                tier: idx == 0
                    ? 'retail'
                    : idx == 1
                        ? 'wholesale'
                        : 'divider',
                minQty: _i(m['moq'] ?? m['minQty'], fallback: 1),
                unitPrice: _d(m['price'] ?? m['unitPrice']),
              ),
            );
          } else {
            tiers.add(PriceTier.fromJson(m));
          }
        }
      }
    }
    tiers.sort((a, b) => a.minQty.compareTo(b.minQty));

    return ProductVariant(
      id: '${json['id'] ?? ''}',
      sku: ProductVariant.canonicalizeSku('${json['sku'] ?? ''}'),
      attributes: attrs,
      titleEn: json['titleEn']?.toString(),
      titleCkb: json['titleCkb']?.toString(),
      titleAr: json['titleAr']?.toString(),
      description: json['description']?.toString(),
      customText: json['customText']?.toString(),
      imageUrl: json['imageUrl']?.toString(),
      retailPrice: _d(json['retailPrice'] ?? json['retailPriceUsd']),
      wholesalePrice: json['wholesalePrice'] == null
          ? null
          : _d(json['wholesalePrice']),
      dividerPrice:
          json['dividerPrice'] == null ? null : _d(json['dividerPrice']),
      priceTiers: tiers,
      stock: _i(json['stock']),
      stockReserved: _i(json['stockReserved']),
      isAvailable: json['isAvailable'] != false,
    );
  }

  static double _d(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse('$v') ?? 0;
  }

  static int _i(dynamic v, {int fallback = 0}) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('$v') ?? fallback;
  }
}
