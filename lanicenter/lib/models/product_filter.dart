// File: lib/models/product_filter.dart
class ProductFilter {
  const ProductFilter({
    this.query = '',
    this.category,
    this.categoryId,
    this.brand,
    this.sellerId,
    this.sellerIds = const {},
    this.material,
    this.colors = const {},
    this.sizes = const {},
    this.minPrice,
    this.maxPrice,
    this.discountsOnly = false,
    this.sponsoredOnly = false,
    this.marketKind = 'items',
    this.vipOnly = false,
    this.sort = 'newest',
    this.aiIds = const [],
    this.aiRelated = false,
    this.aiResolved = false,
    this.attributeFilters = const {},
  });

  final String query;
  final String? category;
  final String? categoryId;
  final String? brand;
  final String? sellerId;
  final Set<String> sellerIds;
  final String? material;
  final Set<String> colors;
  final Set<String> sizes;
  final double? minPrice;
  final double? maxPrice;
  final bool discountsOnly;
  final bool sponsoredOnly;

  /// Home vertical: `items` | `gift_cards` | `digital_cards` | `games`.
  final String marketKind;
  final bool vipOnly;
  final String sort;
  final List<String> aiIds;

  /// Deprecated filler flag — always false after exact-only search.
  final bool aiRelated;

  /// True after AI search finished (even with zero ids) — do not fall back to loose `q`.
  final bool aiResolved;

  /// Leaf attribute facets: attributeId → selected value string.
  final Map<String, String> attributeFilters;

  Set<String> get effectiveSellerIds {
    if (sellerIds.isNotEmpty) return sellerIds;
    final one = (sellerId ?? '').trim();
    return one.isEmpty ? const {} : {one};
  }

  ProductFilter copyWith({
    String? query,
    String? category,
    String? categoryId,
    String? brand,
    String? sellerId,
    Set<String>? sellerIds,
    String? material,
    Set<String>? colors,
    Set<String>? sizes,
    double? minPrice,
    double? maxPrice,
    bool? discountsOnly,
    bool? sponsoredOnly,
    String? marketKind,
    bool? vipOnly,
    String? sort,
    List<String>? aiIds,
    bool? aiRelated,
    bool? aiResolved,
    Map<String, String>? attributeFilters,
    bool clearCategory = false,
    bool clearCategoryId = false,
    bool clearBrand = false,
    bool clearSellerId = false,
    bool clearSellerIds = false,
    bool clearMaterial = false,
    bool clearMin = false,
    bool clearMax = false,
    bool clearAiIds = false,
    bool clearAttributeFilters = false,
  }) {
    return ProductFilter(
      query: query ?? this.query,
      category: clearCategory ? null : (category ?? this.category),
      categoryId: clearCategoryId ? null : (categoryId ?? this.categoryId),
      brand: clearBrand ? null : (brand ?? this.brand),
      sellerId: clearSellerId ? null : (sellerId ?? this.sellerId),
      sellerIds: clearSellerIds ? const {} : (sellerIds ?? this.sellerIds),
      material: clearMaterial ? null : (material ?? this.material),
      colors: colors ?? this.colors,
      sizes: sizes ?? this.sizes,
      minPrice: clearMin ? null : (minPrice ?? this.minPrice),
      maxPrice: clearMax ? null : (maxPrice ?? this.maxPrice),
      discountsOnly: discountsOnly ?? this.discountsOnly,
      sponsoredOnly: sponsoredOnly ?? this.sponsoredOnly,
      marketKind: marketKind ?? this.marketKind,
      vipOnly: vipOnly ?? this.vipOnly,
      sort: sort ?? this.sort,
      aiIds: clearAiIds ? const [] : (aiIds ?? this.aiIds),
      aiRelated: clearAiIds ? false : (aiRelated ?? this.aiRelated),
      aiResolved: clearAiIds ? false : (aiResolved ?? this.aiResolved),
      attributeFilters: clearAttributeFilters
          ? const {}
          : (attributeFilters ?? this.attributeFilters),
    );
  }

  Map<String, dynamic> toQuery() {
    final q = <String, dynamic>{
      'sort': aiResolved && (sort == 'newest' || sort.isEmpty)
          ? 'relevance'
          : sort,
    };
    if (aiResolved) {
      if (aiIds.isEmpty) {
        q['empty'] = 1;
      } else {
        q['ids'] = aiIds.join(',');
      }
    } else if (aiIds.isNotEmpty) {
      q['ids'] = aiIds.join(',');
    } else if (query.trim().isNotEmpty) {
      q['q'] = query.trim();
    }
    if (categoryId != null && categoryId!.isNotEmpty) {
      q['categoryId'] = categoryId;
    } else if (category != null && category!.isNotEmpty) {
      q['category'] = category;
    }
    if (brand != null && brand!.isNotEmpty) q['brand'] = brand;
    final sellers = effectiveSellerIds;
    if (sellers.isNotEmpty) q['sellerId'] = sellers.join(',');
    if (material != null && material!.isNotEmpty) q['material'] = material;
    if (colors.isNotEmpty) q['color'] = colors.join(',');
    if (sizes.isNotEmpty) q['size'] = sizes.join(',');
    if (minPrice != null) q['minPrice'] = minPrice;
    if (maxPrice != null) q['maxPrice'] = maxPrice;
    if (discountsOnly) q['discounts'] = 1;
    if (sponsoredOnly) q['sponsored'] = 1;
    final kind = marketKind.trim().toLowerCase();
    if (kind.isNotEmpty && kind != 'items') q['kind'] = kind;
    if (vipOnly) q['vip'] = 1;
    if (attributeFilters.isNotEmpty) {
      q['attrs'] = attributeFilters.entries
          .where((e) => e.key.isNotEmpty && e.value.isNotEmpty)
          .map((e) => '${e.key}:${e.value}')
          .join(',');
    }
    return q;
  }

  bool get hasActiveFilters =>
      query.trim().isNotEmpty ||
      aiIds.isNotEmpty ||
      aiResolved ||
      (category?.isNotEmpty ?? false) ||
      (categoryId?.isNotEmpty ?? false) ||
      (brand?.isNotEmpty ?? false) ||
      (sellerId?.isNotEmpty ?? false) ||
      sellerIds.isNotEmpty ||
      (material?.isNotEmpty ?? false) ||
      colors.isNotEmpty ||
      sizes.isNotEmpty ||
      minPrice != null ||
      maxPrice != null ||
      discountsOnly ||
      sponsoredOnly ||
      vipOnly ||
      attributeFilters.isNotEmpty;

  bool get searchActive =>
      query.trim().length >= 2 || aiResolved || aiIds.isNotEmpty;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ProductFilter &&
        other.query == query &&
        other.category == category &&
        other.categoryId == categoryId &&
        other.brand == brand &&
        other.sellerId == sellerId &&
        _setEq(other.sellerIds, sellerIds) &&
        other.material == material &&
        _setEq(other.colors, colors) &&
        _setEq(other.sizes, sizes) &&
        other.minPrice == minPrice &&
        other.maxPrice == maxPrice &&
        other.discountsOnly == discountsOnly &&
        other.sponsoredOnly == sponsoredOnly &&
        other.marketKind == marketKind &&
        other.vipOnly == vipOnly &&
        other.sort == sort &&
        _listEq(other.aiIds, aiIds) &&
        other.aiRelated == aiRelated &&
        other.aiResolved == aiResolved &&
        _mapEq(other.attributeFilters, attributeFilters);
  }

  @override
  int get hashCode => Object.hash(
        query,
        category,
        categoryId,
        brand,
        sellerId,
        Object.hashAll(sellerIds),
        material,
        Object.hashAll(colors),
        Object.hashAll(sizes),
        minPrice,
        maxPrice,
        discountsOnly,
        sponsoredOnly,
        marketKind,
        vipOnly,
        sort,
        Object.hashAll(aiIds),
        aiRelated,
        aiResolved,
        Object.hashAll(
          attributeFilters.entries.map((e) => Object.hash(e.key, e.value)),
        ),
      );
}

bool _listEq(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _setEq(Set<String> a, Set<String> b) {
  if (a.length != b.length) return false;
  return a.containsAll(b);
}

bool _mapEq(Map<String, String> a, Map<String, String> b) {
  if (a.length != b.length) return false;
  for (final e in a.entries) {
    if (b[e.key] != e.value) return false;
  }
  return true;
}
