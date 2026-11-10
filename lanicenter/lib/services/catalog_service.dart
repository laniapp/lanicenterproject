// File: lib/services/catalog_service.dart
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:lanicenter/core/constants/api_constants.dart';
import 'package:lanicenter/core/network/api_client.dart';
import 'package:lanicenter/core/test_lane_gate.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/models/category.dart';
import 'package:lanicenter/models/discovery.dart';
import 'package:lanicenter/models/product.dart';
import 'package:lanicenter/models/product_filter.dart';
import 'package:lanicenter/services/demo_catalog.dart';
import 'package:lanicenter/services/offline_catalog_cache.dart';

class CatalogService {
  CatalogService(this._api, {OfflineCatalogCache? cache})
    : _cache = cache ?? OfflineCatalogCache();

  final ApiClient _api;
  final OfflineCatalogCache _cache;
  DiscoveryData? _memoryDiscovery;
  List<CategoryModel>? _memoryCategories;
  ProductPage? _memoryHome;

  /// Server lane is authoritative. Auth binds this so guests and PUBLIC
  /// buyers drop known test fixtures if a stale payload still contains them.
  /// Defaults to hiding fixtures until a session says `dataLane == TEST`.
  bool Function() hideTestFixtures = () => true;

  DiscoveryData _gateDiscovery(DiscoveryData data) =>
      hideTestFixtures() ? omitTestDiscovery(data) : data;

  List<CategoryModel> _gateCategories(List<CategoryModel> cats) =>
      hideTestFixtures() ? omitTestCategories(cats) : cats;

  ProductPage _gatePage(ProductPage page) =>
      hideTestFixtures() ? omitTestProductPage(page) : page;

  Product _gateProduct(Product product) {
    // The server already decided this id is visible. Throwing here turned a
    // successful fetch of a listed deal into the generic error screen.
    return product;
  }

  bool _isHomeCacheFilter(ProductFilter filter, int page) =>
      page == 1 &&
      filter.query.isEmpty &&
      filter.aiIds.isEmpty &&
      filter.category == null &&
      filter.brand == null;

  Future<ProductPage?> peekHomeProducts() async {
    final mem = _memoryHome;
    if (mem != null) return mem;
    final map = await _cache.loadHomeProducts();
    if (map == null) return null;
    final page = _gatePage(ProductPage.fromJson(map));
    _memoryHome = page;
    return page;
  }

  Future<void> _rememberProducts(
    Map<String, dynamic> map,
    ProductPage pageData, {
    required bool homePage,
  }) async {
    if (homePage) await _cache.saveHomeProducts(map);
    await _cache.saveProductShells([
      for (final p in pageData.items)
        {
          'id': p.id,
          'sku': p.sku,
          'name': p.name,
          'nameEn': p.nameEn,
          'nameCkb': p.nameCkb,
          'nameAr': p.nameAr,
          'category': p.category,
          'brand': p.brand,
          'colors': p.colors,
          'size': p.size,
          'summary': p.summary,
          'summaryEn': p.summaryEn,
          'summaryCkb': p.summaryCkb,
          'summaryAr': p.summaryAr,
          'material': p.material,
          'model': p.model,
          'price': p.price,
          'compareAtPrice': p.compareAtPrice,
          'discountPercent': p.discountPercent,
          'wholesalePrice': p.wholesalePrice,
          'wholesaleMoq': p.wholesaleMoq,
          'dividerPrice': p.dividerPrice,
          'dividerMoq': p.dividerMoq,
          'priceUnit': p.priceUnit,
          'isAvailable': p.isAvailable,
          'inStock': p.inStock,
          'stockTotal': p.stockTotal,
          'image': p.image,
          'images': p.images,
        },
    ]);
  }

  bool _isNetworkError(Object e) {
    if (e is! DioException) return false;
    return e.type == DioExceptionType.connectionError ||
        e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.unknown;
  }

  Future<DiscoveryData?> peekDiscovery() async {
    final mem = _memoryDiscovery;
    if (mem != null) return mem;
    final map = await _cache.loadDiscovery();
    if (map == null) return null;
    final data = _gateDiscovery(DiscoveryData.fromJson(map));
    _memoryDiscovery = data;
    return data;
  }

  Future<DiscoveryData> fetchDiscovery() async {
    try {
      final res = await _api.dio.get(ApiConstants.discovery);
      final map = Map<String, dynamic>.from(res.data as Map);
      final data = _gateDiscovery(DiscoveryData.fromJson(map));
      _memoryDiscovery = data;
      unawaited(_cache.saveDiscovery(map));
      return data;
    } catch (e) {
      final demo = await DemoCatalog.discovery();
      if (demo != null) return demo;
      if (_isNetworkError(e)) {
        final cached = await peekDiscovery();
        if (cached != null) return cached;
      }
      rethrow;
    }
  }

  Future<List<CategoryModel>?> peekCategories() async {
    final mem = _memoryCategories;
    if (mem != null) return mem;
    final cached = await _cache.loadCategories();
    if (cached == null) return null;
    final cats = _gateCategories(
      cached
          .whereType<Map>()
          .map((e) => CategoryModel.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
    _memoryCategories = cats;
    return cats;
  }

  Future<List<CategoryModel>> fetchCategories({bool tree = false}) async {
    try {
      final res = await _api.dio.get(
        ApiConstants.categories,
        queryParameters: tree ? {'tree': '1'} : null,
      );
      final raw = res.data;
      if (raw is! List) return const [];
      final cats = _gateCategories(
        raw
            .whereType<Map>()
            .map((e) => CategoryModel.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
      if (!tree) _memoryCategories = cats;
      unawaited(_cache.saveCategories(raw));
      return cats;
    } catch (e) {
      if (_isNetworkError(e) && !tree) {
        final cached = await peekCategories();
        if (cached != null) return cached;
      }
      rethrow;
    }
  }

  Future<List<CategoryAttributeDef>> fetchCategoryAttributes(
    String categoryId,
  ) async {
    if (categoryId.trim().isEmpty) return const [];
    final res = await _api.dio.get(ApiConstants.categoryAttributes(categoryId));
    final raw = res.data;
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => CategoryAttributeDef.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<ProductPage> fetchProducts({
    ProductFilter filter = const ProductFilter(),
    int page = 1,
    int pageSize = 24,
  }) async {
    try {
      final res = await _api.dio.get(
        ApiConstants.products,
        queryParameters: {
          ...filter.toQuery(),
          'page': page,
          'pageSize': pageSize,
        },
      );
      final map = Map<String, dynamic>.from(res.data as Map);
      final pageData = _gatePage(ProductPage.fromJson(map));
      final homePage = _isHomeCacheFilter(filter, page);
      if (homePage) _memoryHome = pageData;
      // Disk writes stay off the paint path. A page of sequential prefs
      // writes was holding the home grid, search, and price rail.
      unawaited(_rememberProducts(map, pageData, homePage: homePage));
      return pageData;
    } catch (e) {
      final demo = await DemoCatalog.products();
      if (demo != null && filter.query.trim().isEmpty && filter.category == null) {
        return demo;
      }
      // Never serve full home cache as AI/search results.
      if (_isNetworkError(e) &&
          page == 1 &&
          !filter.aiResolved &&
          filter.aiIds.isEmpty &&
          filter.query.trim().isEmpty) {
        final cached = await _cache.loadHomeProducts();
        if (cached != null) return _gatePage(ProductPage.fromJson(cached));
      }
      rethrow;
    }
  }

  Future<Product> fetchProduct(String id) async {
    try {
      final res = await _api.dio.get(ApiConstants.product(id));
      final map = Map<String, dynamic>.from(res.data as Map);
      await _cache.saveProduct(id, map);
      return _gateProduct(Product.fromJson(map));
    } catch (e) {
      final demo = await DemoCatalog.products();
      if (demo != null) {
        for (final item in demo.items) {
          if (item.id == id) return item;
        }
      }
      if (_isNetworkError(e)) {
        final cached = await _cache.loadProduct(id);
        if (cached != null) return _gateProduct(Product.fromJson(cached));
      }
      rethrow;
    }
  }

  Future<
    ({
      double? ratingAvg,
      int reviewCount,
      bool canReview,
      List<Map<String, dynamic>> items,
    })
  >
  fetchReviews(String productId) async {
    final res = await _api.dio.get(ApiConstants.productReviews(productId));
    final data = Map<String, dynamic>.from(res.data as Map);
    final items = (data['items'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final avg = data['ratingAvg'];
    return (
      ratingAvg: avg is num ? avg.toDouble() : double.tryParse('$avg'),
      reviewCount: (data['reviewCount'] is num)
          ? (data['reviewCount'] as num).toInt()
          : items.length,
      canReview: data['canReview'] == true,
      items: items,
    );
  }

  Future<void> submitReview(
    String productId, {
    required int rating,
    required String comment,
  }) async {
    await _api.dio.post(
      ApiConstants.productReviews(productId),
      data: {'rating': rating, 'comment': comment},
    );
  }

  Future<
    ({
      List<String> productIds,
      String rewrittenQuery,
      String mode,
      bool related,
      int tookMs,
      List<String> suggestions,
    })
  >
  aiSearch(String q, {CancelToken? cancelToken}) async {
    final res = await _api.dio.post(
      ApiConstants.aiSearch,
      data: {'q': q.trim()},
      cancelToken: cancelToken,
      options: Options(
        // AI path ~1s; keep outer bound for flaky networks.
        sendTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 25),
      ),
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    final ids = (data['productIds'] as List? ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList();
    final mode = (data['mode'] ?? 'ai').toString();
    final tookRaw = data['tookMs'];
    final tookMs = tookRaw is num
        ? tookRaw.toInt()
        : int.tryParse('$tookRaw') ?? 0;
    final suggestions = (data['suggestions'] as List? ?? const [])
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
    return (
      productIds: ids,
      rewrittenQuery: (data['rewrittenQuery'] ?? q).toString(),
      mode: mode,
      related: data['related'] == true || mode == 'related',
      tookMs: tookMs,
      suggestions: suggestions,
    );
  }

  /// Fire-and-forget product insight (`view`, `click`, `add_to_cart`).
  void recordInsight(String productId, String type) {
    final id = productId.trim();
    if (id.isEmpty) return;
    unawaited(() async {
      try {
        await _api.dio.post(
          ApiConstants.insights,
          data: {'productId': id, 'type': type},
          options: Options(
            sendTimeout: const Duration(seconds: 4),
            receiveTimeout: const Duration(seconds: 4),
            validateStatus: (c) => c != null && c < 500,
          ),
        );
      } catch (e) {
        debugPrint('[catalog] insight event soft-fail: $e');
      }
    }());
  }

  String messageFromError(Object error, [AppStrings? s]) {
    return ApiErrors.message(error, s);
  }
}
