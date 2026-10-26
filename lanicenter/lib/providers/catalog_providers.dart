// File: lib/providers/catalog_providers.dart
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/models/category.dart';
import 'package:lanicenter/models/discovery.dart';
import 'package:lanicenter/models/home_shop_tab.dart';
import 'package:lanicenter/models/product.dart';
import 'package:lanicenter/models/product_filter.dart';
import 'package:lanicenter/providers/core_providers.dart';
import 'package:lanicenter/widgets/home/deals_rail.dart';
import 'package:lanicenter/widgets/home/hero_banners.dart';

class FilterNotifier extends StateNotifier<ProductFilter> {
  FilterNotifier() : super(const ProductFilter());

  void setQuery(String q) => state = state.copyWith(query: q, clearAiIds: true);
  void setAiResult({
    required String query,
    required List<String> ids,
    bool related = false,
  }) => state = state.copyWith(
    query: query,
    aiIds: ids,
    aiRelated: related,
    aiResolved: true,
  );
  void setCategory(String? c, {String? categoryId}) => state = state.copyWith(
    category: c,
    categoryId: categoryId,
    clearCategory: c == null && categoryId == null,
    clearCategoryId: categoryId == null && c == null,
    clearAttributeFilters: true,
    clearAiIds: true,
  );

  void setCategorySelection({
    String? name,
    String? id,
    bool clearAttrs = true,
  }) => state = state.copyWith(
    category: name,
    categoryId: id,
    clearCategory: name == null,
    clearCategoryId: id == null,
    clearAttributeFilters: clearAttrs,
    clearAiIds: true,
  );

  void setAttributeFilter(String attributeId, String? value) {
    final next = Map<String, String>.from(state.attributeFilters);
    if (value == null || value.isEmpty) {
      next.remove(attributeId);
    } else {
      next[attributeId] = value;
    }
    state = state.copyWith(attributeFilters: next, clearAiIds: true);
  }

  void setBrand(String? b) =>
      state = state.copyWith(brand: b, clearBrand: b == null, clearAiIds: true);
  void setSellerId(String? id) => state = state.copyWith(
    sellerId: id,
    clearSellerId: id == null,
    sellerIds: (id == null || id.isEmpty) ? const {} : {id},
    clearSellerIds: id == null || id.isEmpty,
    clearAiIds: true,
  );
  void setDiscounts(bool v) => state = state.copyWith(
    discountsOnly: v,
    sponsoredOnly: v ? false : state.sponsoredOnly,
    clearAiIds: true,
  );

  void setSponsored(bool v) => state = state.copyWith(
    sponsoredOnly: v,
    discountsOnly: v ? false : state.discountsOnly,
    clearAiIds: true,
  );

  /// Home vertical tabs: Items / Gift cards / Digital cards / Games.
  void setHomeMarketTab(HomeMarketTab tab) {
    state = state.copyWith(
      marketKind: tab.apiKind,
      sponsoredOnly: false,
      discountsOnly: false,
      clearAiIds: true,
    );
  }

  void setVip(bool v) => state = state.copyWith(vipOnly: v, clearAiIds: true);
  void setPriceRange(double? min, double? max) => state = state.copyWith(
    minPrice: min,
    maxPrice: max,
    clearMin: min == null,
    clearMax: max == null,
    clearAiIds: true,
  );
  void setMaterial(String? m) => state = state.copyWith(
    material: m,
    clearMaterial: m == null,
    clearAiIds: true,
  );
  void setSort(String sort) => state = state.copyWith(sort: sort);
  void toggleColor(String color) {
    final next = {...state.colors};
    if (next.contains(color)) {
      next.remove(color);
    } else {
      next.add(color);
    }
    state = state.copyWith(colors: next, clearAiIds: true);
  }

  void apply(ProductFilter filter) => state = filter;
  void reset() => state = const ProductFilter();
}

final filterProvider = StateNotifierProvider<FilterNotifier, ProductFilter>((
  ref,
) {
  return FilterNotifier();
});

/// Drop cached storefront payloads after login, logout, or session restore.
/// Server lane is authoritative; this only forces the next read to use it.
void invalidateStorefrontCatalog(Ref ref) {
  ref.invalidate(categoriesProvider);
  ref.invalidate(discoveryProvider);
  ref.invalidate(catalogFeedProvider);
  ref.invalidate(dealsProvider);
  ref.invalidate(chromeProvider);
}

final discoveryProvider = FutureProvider<DiscoveryData>((ref) async {
  return ref.watch(catalogServiceProvider).fetchDiscovery();
});

final categoriesProvider = FutureProvider<List<CategoryModel>>((ref) async {
  return ref.watch(catalogServiceProvider).fetchCategories();
});

final categoryAttributesProvider = FutureProvider.autoDispose
    .family<List<CategoryAttributeDef>, String>((ref, categoryId) async {
      if (categoryId.trim().isEmpty) return const [];
      return ref
          .watch(catalogServiceProvider)
          .fetchCategoryAttributes(categoryId);
    });

class CatalogFeed {
  const CatalogFeed({
    required this.items,
    required this.page,
    required this.totalPages,
    required this.total,
    this.loadingMore = false,
  });

  final List<Product> items;
  final int page;
  final int totalPages;
  final int total;
  final bool loadingMore;

  bool get hasMore => page < totalPages;
}

class CatalogNotifier extends StateNotifier<AsyncValue<CatalogFeed>> {
  CatalogNotifier(this._ref) : super(const AsyncLoading()) {
    _filterSub = _ref.listen<ProductFilter>(filterProvider, (prev, next) {
      if (prev != next) {
        refresh();
      }
    });
    refresh();
  }

  final Ref _ref;
  ProviderSubscription<ProductFilter>? _filterSub;
  bool _disposed = false;
  bool _loadingMore = false;

  @override
  void dispose() {
    _disposed = true;
    _filterSub?.close();
    super.dispose();
  }

  Future<void> refresh() async {
    final previous = state.valueOrNull;
    // Soft refresh: keep showing prior items while loading (no full-page wipe).
    if (previous != null) {
      state = AsyncData(
        CatalogFeed(
          items: previous.items,
          page: previous.page,
          totalPages: previous.totalPages,
          total: previous.total,
          loadingMore: true,
        ),
      );
    } else {
      state = const AsyncLoading();
    }
    try {
      final filter = _ref.read(filterProvider);
      final page = await _ref
          .read(catalogServiceProvider)
          .fetchProducts(filter: filter, page: 1);
      if (_disposed) return;
      state = AsyncData(
        CatalogFeed(
          items: page.items,
          page: page.page,
          totalPages: page.totalPages,
          total: page.total,
        ),
      );
    } catch (e, st) {
      if (_disposed) return;
      // Stuck AI / facet / kind filters can 400 the storefront on phone.
      // Clear aggressively and retry a bare first page once.
      final filter = _ref.read(filterProvider);
      final looksBad =
          filter.aiResolved ||
          filter.aiIds.isNotEmpty ||
          filter.hasActiveFilters ||
          (e is DioException && e.response?.statusCode == 400);
      if (looksBad) {
        _ref.read(filterProvider.notifier).reset();
        try {
          final page = await _ref
              .read(catalogServiceProvider)
              .fetchProducts(filter: const ProductFilter(), page: 1);
          if (_disposed) return;
          state = AsyncData(
            CatalogFeed(
              items: page.items,
              page: page.page,
              totalPages: page.totalPages,
              total: page.total,
            ),
          );
          return;
        } catch (_) {
          /* fall through */
        }
      }
      if (previous != null) {
        state = AsyncData(previous);
      } else {
        state = AsyncError(e, st);
      }
    }
  }

  Future<void> loadMore() async {
    final current = state.valueOrNull;
    if (current == null || !current.hasMore || _loadingMore) return;
    _loadingMore = true;
    state = AsyncData(
      CatalogFeed(
        items: current.items,
        page: current.page,
        totalPages: current.totalPages,
        total: current.total,
        loadingMore: true,
      ),
    );
    try {
      final filter = _ref.read(filterProvider);
      final page = await _ref
          .read(catalogServiceProvider)
          .fetchProducts(filter: filter, page: current.page + 1);
      if (_disposed) return;
      state = AsyncData(
        CatalogFeed(
          items: [...current.items, ...page.items],
          page: page.page,
          totalPages: page.totalPages,
          total: page.total,
        ),
      );
    } catch (_) {
      if (_disposed) return;
      state = AsyncData(
        CatalogFeed(
          items: current.items,
          page: current.page,
          totalPages: current.totalPages,
          total: current.total,
        ),
      );
    } finally {
      _loadingMore = false;
    }
  }
}

final catalogFeedProvider =
    StateNotifierProvider.autoDispose<CatalogNotifier, AsyncValue<CatalogFeed>>(
      (ref) {
        return CatalogNotifier(ref);
      },
    );

final productDetailProvider = FutureProvider.autoDispose
    .family<Product, String>((ref, id) async {
      return ref.watch(catalogServiceProvider).fetchProduct(id);
    });
