import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:lanicenter_supplier/core/constants/api_constants.dart';
import 'package:lanicenter_supplier/core/network/api_client.dart';
import 'package:lanicenter_supplier/models/catalog_extra.dart';
import 'package:lanicenter_supplier/models/dashboard_stats.dart';
import 'package:lanicenter_supplier/models/order_item.dart';
import 'package:lanicenter_supplier/models/ops_extra.dart';
import 'package:lanicenter_supplier/models/product_item.dart';

class SellerApi {
  SellerApi(this._api);

  final ApiClient _api;

  Future<Uint8List> fetchMediaBytes(String url) async {
    var resolved = url.trim();
    if (resolved.startsWith('/')) {
      resolved = '${ApiConstants.baseUrl}$resolved';
    }
    final res = await _api.dio.get<List<int>>(
      resolved,
      options: Options(responseType: ResponseType.bytes),
    );
    final data = res.data;
    if (data == null || data.isEmpty) {
      throw StateError('Empty media download');
    }
    return Uint8List.fromList(data);
  }

  Future<DashboardStats> dashboard() async {
    final res = await _api.dio.get(ApiConstants.dashboard);
    return DashboardStats.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<List<Map<String, dynamic>>> listColors() async {
    final res = await _api.dio.get(ApiConstants.colors);
    final data = res.data;
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<List<ProductItem>> listProducts({bool lite = true}) async {
    final page = await listProductsPage(lite: lite, page: 1, pageSize: 500);
    return page.items;
  }

  Future<List<ProductItem>> listLowStock({
    int threshold = 5,
    int limit = 8,
  }) async {
    final res = await _api.dio.get(
      ApiConstants.productsLowStock,
      queryParameters: {
        'threshold': threshold,
        'limit': limit,
      },
    );
    final data = res.data;
    final list = data is Map
        ? (data['items'] as List? ?? [])
        : (data is List ? data : []);
    return list
        .whereType<Map>()
        .map((e) => ProductItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<ProductsPage> listProductsPage({
    bool lite = true,
    int page = 1,
    int pageSize = 20,
    String search = '',
    String availability = 'ALL',
    String sort = 'name:asc',
  }) async {
    final res = await _api.dio.get(
      ApiConstants.products,
      queryParameters: {
        if (lite) 'lite': '1',
        'page': page,
        'pageSize': pageSize,
        if (search.isNotEmpty) 'search': search,
        if (availability.isNotEmpty && availability != 'ALL')
          'availability': availability,
        if (sort.isNotEmpty) 'sort': sort,
      },
    );
    return ProductsPage.fromJson(res.data);
  }

  Future<ProductItem> createProduct(Map<String, dynamic> body) async {
    final res = await _api.dio.post(ApiConstants.products, data: body);
    return ProductItem.fromJson(_unwrapEntity(res.data, 'product'));
  }

  Future<ProductItem> updateProduct(String id, Map<String, dynamic> body) async {
    final res = await _api.dio.put(ApiConstants.product(id), data: body);
    return ProductItem.fromJson(_unwrapEntity(res.data, 'product'));
  }

  /// Multipart upload; server trims silent HEVC clip (1–10s) from [startTimeSec].
  Future<Map<String, dynamic>> uploadProductVideo(
    String productId, {
    required String filePath,
    double startTimeSec = 0,
    double durationSec = 10,
  }) async {
    final form = FormData.fromMap({
      'video': await MultipartFile.fromFile(
        filePath,
        filename: filePath.split(RegExp(r'[/\\]')).last,
      ),
      'startTime': startTimeSec.toString(),
      'duration': durationSec.toString(),
    });
    final res = await _api.dio.post(
      ApiConstants.productVideo(productId),
      data: form,
      options: Options(
        sendTimeout: const Duration(minutes: 20),
        receiveTimeout: const Duration(minutes: 20),
      ),
    );
    final data = res.data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return <String, dynamic>{'status': 'ok'};
  }

  Future<void> deleteProductVideo(String productId) async {
    await _api.dio.delete(ApiConstants.productVideo(productId));
  }

  Future<void> toggleProductVisibility(String id, {required bool isAvailable}) async {
    await _api.dio.patch(
      ApiConstants.productVisibility(id),
      data: {'isAvailable': isAvailable},
    );
  }

  Future<void> deleteProduct(String id) async {
    await _api.dio.delete(ApiConstants.product(id));
  }

  Future<OrdersPage> listOrders({
    int page = 1,
    int pageSize = 20,
    String status = 'ALL',
    String search = '',
  }) async {
    final res = await _api.dio.get(
      ApiConstants.orders,
      queryParameters: {
        'page': page,
        'pageSize': pageSize,
        if (status.isNotEmpty) 'status': status,
        if (search.isNotEmpty) 'search': search,
      },
    );
    return OrdersPage.fromJson(res.data);
  }

  /// Prefer GET /api/orders/:id; fall back to paging listOrders if needed.
  Future<OrderItem?> getOrder(String id) async {
    if (id.isEmpty) return null;
    try {
      final res = await _api.dio.get(ApiConstants.order(id));
      if (res.data is Map) {
        // Unwrap `{ order: {...} }` envelope if present; fall back to top-level.
        return OrderItem.fromJson(_unwrapEntity(res.data, 'order'));
      }
    } catch (_) {
      // Older servers may lack GET /:id — fall back to list scan.
    }
    for (var page = 1; page <= 20; page++) {
      final result = await listOrders(page: page, pageSize: 100);
      for (final o in result.items) {
        if (o.id == id) return o;
      }
      if (result.items.isEmpty || page >= result.totalPages) break;
    }
    return null;
  }

  Future<void> updateOrderStatus(
    String id,
    String status, {
    String note = '',
    String trackingCode = '',
  }) async {
    await _api.dio.patch(
      ApiConstants.orderStatus(id),
      data: {
        'status': status,
        if (note.isNotEmpty) 'note': note,
        if (trackingCode.isNotEmpty) 'trackingCode': trackingCode,
      },
    );
  }

  Future<List<CategoryItem>> listCategories({bool tree = false}) async {
    final res = await _api.dio.get(
      ApiConstants.categories,
      queryParameters: tree ? {'tree': '1'} : null,
    );
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => CategoryItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<List<CategoryAttribute>> listCategoryAttributes(
    String categoryId,
  ) async {
    final res = await _api.dio.get(ApiConstants.categoryAttributes(categoryId));
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => CategoryAttribute.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<CategoryAttribute> createCategoryAttribute(
    String categoryId, {
    required String attributeName,
    required String attributeType,
    bool isRequired = false,
    List<String>? options,
    int sortOrder = 0,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.categoryAttributes(categoryId),
      data: {
        'attributeName': attributeName,
        'attributeType': attributeType,
        'isRequired': isRequired,
        'options': ?options,
        'sortOrder': sortOrder,
      },
    );
    return CategoryAttribute.fromJson(_unwrapEntity(res.data, 'attribute'));
  }

  Future<void> deleteCategoryAttribute(
    String categoryId,
    String attrId,
  ) async {
    await _api.dio.delete(ApiConstants.categoryAttribute(categoryId, attrId));
  }

  Future<CategoryItem> createCategory(
    String name, {
    String? parentId,
    String? nameEn,
    String? nameCkb,
    String? nameAr,
    bool skipAiLocalize = true,
  }) async {
    final primary = name.trim();
    String pick(String? v) {
      final t = (v ?? '').trim();
      return t.isEmpty ? primary : t;
    }

    final res = await _api.dio.post(
      ApiConstants.categories,
      data: {
        'name': primary,
        'nameEn': pick(nameEn),
        'nameCkb': pick(nameCkb),
        'nameAr': pick(nameAr),
        'skipAiLocalize': skipAiLocalize,
        if (parentId != null && parentId.isNotEmpty) 'parentId': parentId,
      },
    );
    return CategoryItem.fromJson(_unwrapEntity(res.data, 'category'));
  }

  Future<CategoryItem> updateCategory(
    String id, {
    required String name,
    String? nameEn,
    String? nameCkb,
    String? nameAr,
    String? parentId,
    bool clearParent = false,
    bool skipAiLocalize = true,
  }) async {
    final primary = name.trim();
    String pick(String? v) {
      final t = (v ?? '').trim();
      return t.isEmpty ? primary : t;
    }

    final body = <String, dynamic>{
      'name': primary,
      'nameEn': pick(nameEn),
      'nameCkb': pick(nameCkb),
      'nameAr': pick(nameAr),
      'skipAiLocalize': skipAiLocalize,
    };
    if (clearParent) {
      body['parentId'] = null;
    } else if (parentId != null) {
      body['parentId'] = parentId;
    }
    final res = await _api.dio.put(ApiConstants.category(id), data: body);
    return CategoryItem.fromJson(_unwrapEntity(res.data, 'category'));
  }

  Future<void> deleteCategory(String id) async {
    await _api.dio.delete(ApiConstants.category(id));
  }

  /// Import the full standard taxonomy (idempotent). Empty leaves stay hidden
  /// on the customer storefront until a product is added.
  Future<({int created, int skipped, int total})> seedStandardCategories() async {
    final res = await _api.dio.post(ApiConstants.categoriesSeedStandard);
    final data = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : {};
    return (
      created: (data['created'] is num)
          ? (data['created'] as num).toInt()
          : int.tryParse('${data['created'] ?? 0}') ?? 0,
      skipped: (data['skipped'] is num)
          ? (data['skipped'] as num).toInt()
          : int.tryParse('${data['skipped'] ?? 0}') ?? 0,
      total: (data['total'] is num)
          ? (data['total'] as num).toInt()
          : int.tryParse('${data['total'] ?? 0}') ?? 0,
    );
  }

  Future<List<StaffMember>> listAdmins() async {
    final res = await _api.dio.get(ApiConstants.admins);
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => StaffMember.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<StaffMember> createAdmin(Map<String, dynamic> body) async {
    final res = await _api.dio.post(ApiConstants.admins, data: body);
    return StaffMember.fromJson(_unwrapEntity(res.data, 'user'));
  }

  Future<StaffMember> updateAdmin(String id, Map<String, dynamic> body) async {
    final res = await _api.dio.put(ApiConstants.admin(id), data: body);
    return StaffMember.fromJson(_unwrapEntity(res.data, 'user'));
  }

  Future<void> setStaffStatus(
    String id, {
    required String action,
    String reason = '',
    DateTime? bannedUntil,
  }) async {
    await _api.dio.post(
      ApiConstants.adminStatus(id),
      data: {
        'action': action,
        if (reason.isNotEmpty) 'reason': reason,
        if (bannedUntil != null) 'bannedUntil': bannedUntil.toUtc().toIso8601String(),
      },
    );
  }

  Future<void> deleteAdmin(String id) async {
    await _api.dio.delete(ApiConstants.admin(id));
  }

  Future<List<OrgRole>> listRoles() async {
    final res = await _api.dio.get(ApiConstants.roles);
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => OrgRole.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<OrgRole> createRole({
    required String name,
    bool fullAccess = false,
    List<String> permissions = const [],
  }) async {
    final res = await _api.dio.post(
      ApiConstants.roles,
      data: {
        'name': name,
        'fullAccess': fullAccess,
        if (!fullAccess) 'permissions': permissions,
      },
    );
    return OrgRole.fromJson(_unwrapEntity(res.data, 'role'));
  }

  Future<OrgRole> updateRole(
    String id, {
    String? name,
    bool? fullAccess,
    List<String>? permissions,
  }) async {
    final body = <String, dynamic>{};
    if (name != null) body['name'] = name;
    if (fullAccess != null) body['fullAccess'] = fullAccess;
    if (permissions != null) body['permissions'] = permissions;
    final res = await _api.dio.put(ApiConstants.role(id), data: body);
    return OrgRole.fromJson(_unwrapEntity(res.data, 'role'));
  }

  Future<void> deleteRole(String id) async {
    await _api.dio.delete(ApiConstants.role(id));
  }

  Future<List<String>> permissionSuggestions() async {
    final res = await _api.dio.get(ApiConstants.permissionSuggestions);
    final data = Map<String, dynamic>.from(res.data as Map);
    final list = data['suggestions'] as List? ?? [];
    return list.map((e) => '$e').where((e) => e.isNotEmpty).toList();
  }

  Future<List<CouponItem>> listCoupons() async {
    final res = await _api.dio.get(ApiConstants.coupons);
    final data = res.data;
    final list = data is Map
        ? (data['items'] as List? ?? [])
        : (data as List? ?? []);
    return list
        .whereType<Map>()
        .map((e) => CouponItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<CouponItem> createCoupon(Map<String, dynamic> body) async {
    final res = await _api.dio.post(ApiConstants.coupons, data: body);
    return CouponItem.fromJson(_unwrapEntity(res.data, 'coupon'));
  }

  Future<CouponItem> updateCoupon(String id, Map<String, dynamic> body) async {
    final res = await _api.dio.patch(ApiConstants.coupon(id), data: body);
    return CouponItem.fromJson(_unwrapEntity(res.data, 'coupon'));
  }

  Future<List<SettingRow>> getSettings() async {
    final res = await _api.dio.get(ApiConstants.settings);
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => SettingRow.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> updateSettings(Map<String, dynamic> body) async {
    await _api.dio.post(ApiConstants.settings, data: body);
  }

  Future<Map<String, dynamic>> getSellerKyc() async {
    final res = await _api.dio.get(ApiConstants.sellerKyc);
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> upsertSellerKycProfile(
    Map<String, dynamic> body,
  ) async {
    final res = await _api.dio.put(ApiConstants.sellerKycProfile, data: body);
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> uploadSellerKycDocument({
    required String kind,
    required String dataUrl,
    bool cameraCapture = false,
    String? captureSource,
    String? clientQuality,
    String? ocrNationalIdHint,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.sellerKycDocuments,
      data: {
        'kind': kind,
        'image': dataUrl,
        'cameraCapture': cameraCapture,
        if (captureSource != null) 'captureSource': captureSource,
        if (clientQuality != null) 'clientQuality': clientQuality,
        if (ocrNationalIdHint != null && ocrNationalIdHint.isNotEmpty)
          'ocrNationalIdHint': ocrNationalIdHint,
      },
      options: Options(
        headers: {
          if (cameraCapture) 'X-Kyc-Capture': 'camera',
        },
      ),
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> acceptSellerKycTerms({
    required String termsVersion,
    required String locale,
    required bool docsAuthenticOk,
    required bool liabilityOk,
    String? deviceId,
    String? deviceModel,
    String? osVersion,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.sellerKycTerms,
      data: {
        'termsVersion': termsVersion,
        'locale': locale,
        'docsAuthenticOk': docsAuthenticOk,
        'liabilityOk': liabilityOk,
        if (deviceId != null) 'deviceId': deviceId,
        if (deviceModel != null) 'deviceModel': deviceModel,
        if (osVersion != null) 'osVersion': osVersion,
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> submitSellerKyc() async {
    final res = await _api.dio.post(ApiConstants.sellerKycSubmit);
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<ExchangeRateInfo> exchangeRate() async {
    final res = await _api.dio.get(ApiConstants.exchangeRate);
    return ExchangeRateInfo.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  /// POST `/api/admin/ai/translate-copy` — optional on-demand localization.
  Future<Map<String, String>> translateProductCopy({
    required String name,
    String description = '',
    String? nameEn,
    String? nameCkb,
    String? nameAr,
    String? category,
    String? brand,
    String? colors,
    String? size,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.aiTranslateCopy,
      data: {
        'kind': 'product',
        'name': name,
        'description': description,
        'summary': description,
        if (nameEn != null && nameEn.trim().isNotEmpty) 'nameEn': nameEn.trim(),
        if (nameCkb != null && nameCkb.trim().isNotEmpty)
          'nameCkb': nameCkb.trim(),
        if (nameAr != null && nameAr.trim().isNotEmpty) 'nameAr': nameAr.trim(),
        'category': ?category,
        'brand': ?brand,
        'colors': ?colors,
        'size': ?size,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    String pick(String k) => '${data[k] ?? ''}'.trim();
    return {
      'nameEn': pick('nameEn'),
      'nameCkb': pick('nameCkb'),
      'nameAr': pick('nameAr'),
      'summaryEn': pick('summaryEn'),
      'summaryCkb': pick('summaryCkb'),
      'summaryAr': pick('summaryAr'),
      'summary': pick('summary'),
    };
  }

  /// Remove product photo background (white studio cutout). Returns JPEG bytes.
  Future<Uint8List> removeProductBackground(Uint8List jpegBytes) async {
    final b64 = base64Encode(jpegBytes);
    final res = await _api.dio.post(
      ApiConstants.aiEnhanceProductImage,
      data: {
        'mode': 'bg-remove',
        'image': 'data:image/jpeg;base64,$b64',
      },
      options: Options(
        receiveTimeout: const Duration(seconds: 180),
        sendTimeout: const Duration(seconds: 120),
      ),
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    final image = '${data['image'] ?? ''}'.trim();
    if (image.isEmpty) {
      throw StateError('Empty enhance response');
    }
    final comma = image.indexOf(',');
    final raw = comma >= 0 ? image.substring(comma + 1) : image;
    final out = base64Decode(raw);
    if (out.isEmpty) {
      throw StateError('Empty enhance image');
    }
    return Uint8List.fromList(out);
  }

  Future<NotificationsPage> listNotifications({int page = 1}) async {
    final res = await _api.dio.get(
      ApiConstants.notifications,
      queryParameters: {'page': page, 'pageSize': 40},
    );
    return NotificationsPage.fromJson(res.data);
  }

  Future<int> unreadNotifications() async {
    final res = await _api.dio.get(ApiConstants.notificationsUnread);
    final data = Map<String, dynamic>.from(res.data as Map);
    return (data['unread'] is num)
        ? (data['unread'] as num).toInt()
        : int.tryParse('${data['unread']}') ?? 0;
  }

  Future<void> markNotificationRead(String id) async {
    await _api.dio.post(ApiConstants.notificationRead(id));
  }

  Future<void> markAllNotificationsRead() async {
    await _api.dio.post(ApiConstants.notificationsReadAll);
  }

  Future<void> clearNotifications() async {
    await _api.dio.post(ApiConstants.notificationsClear);
  }

  Future<void> updateNotifPrefs(Map<String, dynamic> prefs) async {
    await _api.dio.post(ApiConstants.authNotifPrefs, data: {'prefs': prefs});
  }

  Future<Map<String, bool>> getNotifPrefs() async {
    final res = await _api.dio.get(ApiConstants.authNotifPrefs);
    final data = Map<String, dynamic>.from(res.data as Map);
    final raw = data['prefs'];
    final out = <String, bool>{'orders': true, 'chat': true, 'stock': true};
    if (raw is Map) {
      for (final e in raw.entries) {
        out['${e.key}'] = e.value != false;
      }
    }
    return out;
  }

  Future<void> registerPushToken(String token, {String? platform}) async {
    await _api.dio.post(
      ApiConstants.authPushToken,
      data: {
        'token': token,
        'platform': ?platform,
      },
    );
  }

  Future<Map<String, dynamic>> salesReport({
    DateTime? from,
    DateTime? to,
    String groupBy = 'day',
  }) async {
    final res = await _api.dio.get(
      ApiConstants.reportsSales,
      queryParameters: {
        if (from != null) 'from': from.toUtc().toIso8601String(),
        if (to != null) 'to': to.toUtc().toIso8601String(),
        'groupBy': groupBy,
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<List<Map<String, dynamic>>> topProductsReport({
    DateTime? from,
    DateTime? to,
  }) async {
    final res = await _api.dio.get(
      ApiConstants.reportsTopProducts,
      queryParameters: {
        if (from != null) 'from': from.toUtc().toIso8601String(),
        if (to != null) 'to': to.toUtc().toIso8601String(),
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return (data['items'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<List<Map<String, dynamic>>> statusBreakdown({
    DateTime? from,
    DateTime? to,
  }) async {
    final res = await _api.dio.get(
      ApiConstants.reportsStatus,
      queryParameters: {
        if (from != null) 'from': from.toUtc().toIso8601String(),
        if (to != null) 'to': to.toUtc().toIso8601String(),
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return (data['items'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>> productInsights({
    DateTime? from,
    DateTime? to,
  }) async {
    final res = await _api.dio.get(
      ApiConstants.reportsInsights,
      queryParameters: {
        if (from != null) 'from': from.toUtc().toIso8601String(),
        if (to != null) 'to': to.toUtc().toIso8601String(),
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> todayReport() async {
    final res = await _api.dio.get(ApiConstants.reportsToday);
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> walletTopup({
    required int amountIqd,
    required String paymentMethod,
  }) async {
    final res = await _api.dio.post(
      '/api/earnings/topup',
      data: {'amountIqd': amountIqd, 'paymentMethod': paymentMethod},
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> walletTopupStatus(String id) async {
    final res = await _api.dio.get('/api/earnings/topup/$id');
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> earningsSummary() async {
    final res = await _api.dio.get(ApiConstants.earningsSummary);
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<List<Map<String, dynamic>>> earningsLedger({
    int page = 1,
    int pageSize = 30,
  }) async {
    final res = await _api.dio.get(
      ApiConstants.earningsLedger,
      queryParameters: {'page': page, 'pageSize': pageSize},
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return (data['items'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<({List<Map<String, dynamic>> items, int total, int page, int pageSize})>
      earningsLedgerPage({int page = 1, int pageSize = 30}) async {
    final res = await _api.dio.get(
      ApiConstants.earningsLedger,
      queryParameters: {'page': page, 'pageSize': pageSize},
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    final items = (data['items'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    return (
      items: items,
      total: (data['total'] is num)
          ? (data['total'] as num).toInt()
          : items.length,
      page: (data['page'] is num) ? (data['page'] as num).toInt() : page,
      pageSize: (data['pageSize'] is num)
          ? (data['pageSize'] as num).toInt()
          : pageSize,
    );
  }

  Future<({List<Map<String, dynamic>> items, int total, int page, int pageSize})>
      earningsSettlementsPage({
    int page = 1,
    int pageSize = 20,
    String status = 'ALL',
  }) async {
    final res = await _api.dio.get(
      ApiConstants.earningsSettlements,
      queryParameters: {
        'page': page,
        'pageSize': pageSize,
        if (status.isNotEmpty && status != 'ALL') 'status': status,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    final items = (data['items'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    return (
      items: items,
      total: (data['total'] is num)
          ? (data['total'] as num).toInt()
          : items.length,
      page: (data['page'] is num) ? (data['page'] as num).toInt() : page,
      pageSize: (data['pageSize'] is num)
          ? (data['pageSize'] as num).toInt()
          : pageSize,
    );
  }

  Future<List<OrderChatMessage>> listOrderMessages(String orderId) async {
    final res = await _api.dio.get(ApiConstants.orderMessages(orderId));
    final data = Map<String, dynamic>.from(res.data as Map);
    final list = data['messages'] as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => OrderChatMessage.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<OrderChatMessage> postOrderMessage(String orderId, String body) async {
    final res = await _api.dio.post(
      ApiConstants.orderMessages(orderId),
      data: {'body': body},
    );
    return OrderChatMessage.fromJson(_unwrapEntity(res.data, 'message'));
  }

  Future<List<Map<String, dynamic>>> listSellerReviews() async {
    final res = await _api.dio.get(ApiConstants.sellerReviews);
    final data = Map<String, dynamic>.from(res.data as Map);
    return (data['items'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<List<Map<String, dynamic>>> listAuditLogs({
    int page = 1,
    int pageSize = 40,
    String kind = 'ALL',
    String search = '',
    String sort = 'timestamp:desc',
  }) async {
    final pageData = await listAuditLogsPage(
      page: page,
      pageSize: pageSize,
      kind: kind,
      search: search,
      sort: sort,
    );
    return pageData.items;
  }

  Future<
      ({
        List<Map<String, dynamic>> items,
        int total,
        int page,
        int pageSize,
        int totalPages,
        bool hasMore,
      })> listAuditLogsPage({
    int page = 1,
    int pageSize = 10,
    String kind = 'ALL',
    String search = '',
    String sort = 'timestamp:desc',
  }) async {
    final res = await _api.dio.get(
      ApiConstants.auditLogs,
      queryParameters: {
        'page': page,
        'pageSize': pageSize,
        'kind': kind,
        'search': search,
        'sort': sort,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    final items = (data['items'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final total = (data['total'] is num)
        ? (data['total'] as num).toInt()
        : items.length;
    final p = (data['page'] is num) ? (data['page'] as num).toInt() : page;
    final ps = (data['pageSize'] is num)
        ? (data['pageSize'] as num).toInt()
        : pageSize;
    final totalPages = (data['totalPages'] is num)
        ? (data['totalPages'] as num).toInt()
        : (ps <= 0 ? 1 : ((total + ps - 1) ~/ ps).clamp(1, 1 << 30));
    return (
      items: items,
      total: total,
      page: p,
      pageSize: ps,
      totalPages: totalPages,
      hasMore: p < totalPages,
    );
  }

  Future<OrderItem> createOrder(Map<String, dynamic> body) async {
    final res = await _api.dio.post(ApiConstants.orders, data: body);
    return OrderItem.fromJson(_unwrapEntity(res.data, 'order'));
  }

  Future<void> deleteOrder(String id) async {
    await _api.dio.delete(ApiConstants.order(id));
  }

  Future<Map<String, dynamic>> promotionsCatalog() async {
    final res = await _api.dio.get(ApiConstants.sellerPromotionsCatalog);
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<List<Map<String, dynamic>>> listPromotions() async {
    final res = await _api.dio.get(ApiConstants.sellerPromotions);
    final data = Map<String, dynamic>.from(res.data as Map);
    return (data['items'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>> quotePromotion(String kind) async {
    final res = await _api.dio.post(
      ApiConstants.sellerPromotionsQuote,
      data: {'kind': kind},
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> purchasePromotion({
    required String kind,
    String? productId,
    String? categoryId,
    Map<String, dynamic>? payload,
    String paymentMethod = 'WALLET',
    bool qiInAppCard = true,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.sellerPromotionsPurchase,
      data: {
        'kind': kind,
        'paymentMethod': paymentMethod,
        if (paymentMethod.toUpperCase() == 'QI') 'qiInAppCard': qiInAppCard,
        if (productId != null && productId.isNotEmpty) 'productId': productId,
        if (categoryId != null && categoryId.isNotEmpty)
          'categoryId': categoryId,
        'payload': ?payload,
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> purchaseBadge(
    String badge, {
    String paymentMethod = 'WALLET',
    bool qiInAppCard = true,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.sellerPromotionsBadge,
      data: {
        'badge': badge,
        'paymentMethod': paymentMethod,
        if (paymentMethod.toUpperCase() == 'QI') 'qiInAppCard': qiInAppCard,
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> promotionPurchaseStatus(String id) async {
    final res = await _api.dio.get(ApiConstants.sellerPromotionPurchase(id));
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> promotionQiCharge({
    required String purchaseId,
    required String cardHolder,
    required String pan,
    required String expiry,
    required String cvc,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.sellerPromotionQiCharge(purchaseId),
      data: {
        'cardHolder': cardHolder.trim(),
        'pan': pan.replaceAll(RegExp(r'\D'), ''),
        'expDate': expiry.trim(),
        'cvv': cvc.replaceAll(RegExp(r'\D'), ''),
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }
}
Map<String, dynamic> _unwrapEntity(dynamic data, String key) {
  final map = Map<String, dynamic>.from(data as Map);
  final nested = map[key];
  if (nested is Map) return Map<String, dynamic>.from(nested);
  return map;
}
