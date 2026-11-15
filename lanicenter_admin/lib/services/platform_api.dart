import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:lanicenter_admin/core/constants/api_constants.dart';
import 'package:lanicenter_admin/core/network/api_client.dart';
import 'package:lanicenter_admin/models/organization.dart';
import 'package:lanicenter_admin/models/platform_category.dart';
import 'package:lanicenter_admin/models/platform_dashboard.dart';
import 'package:lanicenter_admin/models/platform_operator.dart';

class PlatformApi {
  PlatformApi(this._api);

  final ApiClient _api;

  Future<PlatformDashboard> dashboard({int days = 30}) async {
    final res = await _api.dio.get(
      ApiConstants.platformDashboard,
      queryParameters: {'days': days},
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return PlatformDashboard.fromJson(
      Map<String, dynamic>.from(data['dashboard'] as Map),
    );
  }

  Future<List<Organization>> listOrganizations({
    String? q,
    String? businessType,
    bool? isActive,
    int page = 1,
    int pageSize = 50,
  }) async {
    final res = await _api.dio.get(
      ApiConstants.platformOrganizations,
      queryParameters: {
        if (q != null && q.isNotEmpty) 'q': q,
        if (businessType != null && businessType.isNotEmpty)
          'businessType': businessType,
        'isActive': ?isActive,
        'page': page,
        'pageSize': pageSize,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    final list = data['organizations'] as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => Organization.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<Organization> getOrganization(String id) async {
    final res = await _api.dio.get(ApiConstants.platformOrganization(id));
    final data = Map<String, dynamic>.from(res.data as Map);
    return Organization.fromJson(
      Map<String, dynamic>.from(data['organization'] as Map),
    );
  }

  Future<Organization> createOrganization({
    required String name,
    String? phone,
    String businessType = 'MWFRED_SELLER',
    String? ownerEmail,
    String? ownerPassword,
    String? ownerName,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.platformOrganizations,
      data: {
        'name': name,
        'phone': ?phone,
        'businessType': businessType,
        if (ownerEmail != null && ownerEmail.isNotEmpty) 'ownerEmail': ownerEmail,
        if (ownerPassword != null && ownerPassword.isNotEmpty)
          'ownerPassword': ownerPassword,
        if (ownerName != null && ownerName.isNotEmpty) 'ownerName': ownerName,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return Organization.fromJson(
      Map<String, dynamic>.from(data['organization'] as Map),
    );
  }

  Future<Organization> updateOrganization(
    String id, {
    String? name,
    String? phone,
    String? businessType,
    double? platformFeePercent,
    String? settlementMode,
    String? settlementScheduleCron,
    int? settlementDelayDays,
    int? payoutMinIqd,
  }) async {
    final res = await _api.dio.patch(
      ApiConstants.platformOrganization(id),
      data: {
        'name': ?name,
        'phone': ?phone,
        'businessType': ?businessType,
        'platformFeePercent': ?platformFeePercent,
        'settlementMode': ?settlementMode,
        'settlementScheduleCron': ?settlementScheduleCron,
        'settlementDelayDays': ?settlementDelayDays,
        'payoutMinIqd': ?payoutMinIqd,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return Organization.fromJson(
      Map<String, dynamic>.from(data['organization'] as Map),
    );
  }

  Future<Map<String, dynamic>> organizationFinance(String id) async {
    final res = await _api.dio.get(ApiConstants.platformOrganizationFinance(id));
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<void> releaseSettlement(String settlementId) async {
    await _api.dio.post(ApiConstants.platformSettlementRelease(settlementId));
  }

  Future<Map<String, dynamic>> financeSummary() async {
    final res = await _api.dio.get(ApiConstants.platformFinanceSummary);
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> bank() async {
    final res = await _api.dio.get(ApiConstants.platformBank);
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<void> bankAdjust({
    required String kind,
    required String id,
    required String direction,
    required int amountIqd,
    required String provider,
    required String note,
  }) async {
    await _api.dio.post(ApiConstants.platformBankAdjust, data: {
      'kind': kind,
      'id': id,
      'direction': direction,
      'amountIqd': amountIqd,
      'provider': provider,
      'note': note,
    });
  }

  Future<List<Map<String, dynamic>>> listPayouts({String? sellerId}) async {
    final res = await _api.dio.get(
      ApiConstants.platformPayouts,
      queryParameters: {
        if (sellerId != null && sellerId.isNotEmpty) 'sellerId': sellerId,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return (data['items'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<void> createPayout({
    required String sellerId,
    required int amountIqd,
    String provider = 'manual',
    String? note,
  }) async {
    await _api.dio.post(
      ApiConstants.platformPayouts,
      data: {
        'sellerId': sellerId,
        'amountIqd': amountIqd,
        'provider': provider,
        'note': ?note,
      },
    );
  }

  Future<void> markPayoutPaid(String id, {String? externalRef}) async {
    await _api.dio.post(
      ApiConstants.platformPayoutMarkPaid(id),
      data: {'externalRef': ?externalRef},
    );
  }

  Future<void> setOrganizationActive(
    String id, {
    required bool isActive,
    String? reason,
  }) async {
    await _api.dio.post(
      ApiConstants.platformOrganizationActive(id),
      data: {
        'isActive': isActive,
        'reason': ?reason,
      },
    );
  }

  Future<void> addStoreOwner(
    String orgId, {
    required String email,
    required String password,
    String name = 'Owner',
    String storeRole = 'OWNER',
  }) async {
    await _api.dio.post(
      ApiConstants.platformOrganizationOwners(orgId),
      data: {
        'email': email,
        'password': password,
        'name': name,
        'storeRole': storeRole,
      },
    );
  }

  Future<void> updateStoreSettings(
    String orgId, {
    required Map<String, String> settings,
    bool? verified,
  }) async {
    await _api.dio.post(
      ApiConstants.platformOrganizationStoreSettings(orgId),
      data: {
        'settings': settings,
        'verified': ?verified,
      },
    );
  }

  Future<void> updatePersonProfile({
    required String id,
    required String kind,
    String? name,
    String? phone,
    String? email,
    String? avatarUrl,
    String? password,
    String? logo,
    bool? verified,
  }) async {
    await _api.dio.post(
      ApiConstants.platformPeopleProfile,
      data: {
        'id': id,
        'kind': kind,
        'name': ?name,
        'phone': ?phone,
        'email': ?email,
        'avatarUrl': ?avatarUrl,
        'password': ?password,
        'logo': ?logo,
        'verified': ?verified,
      },
    );
  }

  Future<List<PlatformOperator>> listOwners() async {
    final res = await _api.dio.get(ApiConstants.platformOwners);
    final data = Map<String, dynamic>.from(res.data as Map);
    final list = data['owners'] as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => PlatformOperator.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<PlatformOperator> createOwner({
    required String name,
    required String email,
    required String password,
    String? phone,
    String? code,
    String role = 'STAFF',
  }) async {
    final res = await _api.dio.post(
      ApiConstants.platformOwners,
      data: {
        'name': name,
        'email': email,
        'password': password,
        'phone': ?phone,
        'code': ?code,
        'role': role,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return PlatformOperator.fromJson(
      Map<String, dynamic>.from(data['owner'] as Map),
    );
  }

  Future<PlatformOperator> updateOwner(
    String id, {
    String? name,
    String? phone,
    String? role,
    List<String>? permissions,
  }) async {
    final res = await _api.dio.patch(
      ApiConstants.platformOwner(id),
      data: {
        'name': ?name,
        'phone': ?phone,
        'role': ?role,
        'permissions': ?permissions,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return PlatformOperator.fromJson(
      Map<String, dynamic>.from(data['owner'] as Map),
    );
  }

  /// Returns a human message when reactivation is pending the other owner.
  Future<String?> setOwnerActive(String id, {required bool isActive}) async {
    final res = await _api.dio.post(
      ApiConstants.platformOwnerActive(id),
      data: {'isActive': isActive},
      // 202 = one approval recorded; still pending the other owner.
      options: Options(
        validateStatus: (code) => code != null && code >= 200 && code < 300,
      ),
    );
    final data = res.data;
    if (data is Map &&
        (data['status'] == 'pending_approval' ||
            data['errorKey'] == 'err_ops_reactivate_pending')) {
      return (data['error'] as String?) ??
          'Waiting for the other owner to approve reactivation.';
    }
    return null;
  }

  Future<void> resetOwnerPassword(String id, {required String password}) async {
    await _api.dio.post(
      ApiConstants.platformOwnerResetPassword(id),
      data: {'password': password},
    );
  }

  Future<List<PlatformCategory>> listCategories() async {
    final res = await _api.dio.get(ApiConstants.platformCategories);
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => PlatformCategory.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<PlatformCategory> createCategory({
    required String name,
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
      ApiConstants.platformCategories,
      data: {
        'name': primary,
        'nameEn': pick(nameEn),
        'nameCkb': pick(nameCkb),
        'nameAr': pick(nameAr),
        'skipAiLocalize': skipAiLocalize,
        if (parentId != null && parentId.isNotEmpty) 'parentId': parentId,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return PlatformCategory.fromJson(
      Map<String, dynamic>.from(data['category'] as Map),
    );
  }

  Future<PlatformCategory> updateCategory(
    String id, {
    required String name,
    String? parentId,
    bool clearParent = false,
    String? nameEn,
    String? nameCkb,
    String? nameAr,
  }) async {
    final primary = name.trim();
    String pick(String? v) {
      final t = (v ?? '').trim();
      return t.isEmpty ? primary : t;
    }

    final res = await _api.dio.put(
      ApiConstants.platformCategory(id),
      data: {
        'name': primary,
        'nameEn': pick(nameEn),
        'nameCkb': pick(nameCkb),
        'nameAr': pick(nameAr),
        if (clearParent) 'parentId': null,
        if (!clearParent && parentId != null) 'parentId': parentId,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return PlatformCategory.fromJson(
      Map<String, dynamic>.from(data['category'] as Map),
    );
  }

  Future<void> deleteCategory(String id) async {
    await _api.dio.delete(ApiConstants.platformCategory(id));
  }

  /// Live-translate a category label into en / ckb / ar.
  Future<({String nameEn, String nameCkb, String nameAr})> translateCategory({
    required String name,
    bool force = false,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.platformCategoriesTranslate,
      data: {
        'name': name,
        if (force) 'force': true,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return (
      nameEn: '${data['nameEn'] ?? name}',
      nameCkb: '${data['nameCkb'] ?? name}',
      nameAr: '${data['nameAr'] ?? name}',
    );
  }

  Future<({int created, int skipped, int total})> seedStandardCategories() async {
    final res = await _api.dio.post(ApiConstants.platformCategoriesSeedStandard);
    final data = Map<String, dynamic>.from(res.data as Map);
    return (
      created: (data['created'] as num?)?.toInt() ?? 0,
      skipped: (data['skipped'] as num?)?.toInt() ?? 0,
      total: (data['total'] as num?)?.toInt() ?? 0,
    );
  }

  Future<List<PlatformCategoryAttribute>> listCategoryAttributes(
    String categoryId,
  ) async {
    final res = await _api.dio.get(
      ApiConstants.platformCategoryAttributes(categoryId),
    );
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map(
          (e) =>
              PlatformCategoryAttribute.fromJson(Map<String, dynamic>.from(e)),
        )
        .toList();
  }

  Future<PlatformCategoryAttribute> createCategoryAttribute(
    String categoryId, {
    required String attributeName,
    required String attributeType,
    bool isRequired = false,
    List<String>? options,
    int sortOrder = 0,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.platformCategoryAttributes(categoryId),
      data: {
        'attributeName': attributeName,
        'attributeType': attributeType,
        'isRequired': isRequired,
        'options': ?options,
        'sortOrder': sortOrder,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return PlatformCategoryAttribute.fromJson(
      Map<String, dynamic>.from(data['attribute'] as Map),
    );
  }

  Future<PlatformCategoryAttribute> updateCategoryAttribute(
    String categoryId,
    String attrId, {
    String? attributeName,
    String? attributeType,
    bool? isRequired,
    List<String>? options,
    int? sortOrder,
  }) async {
    final res = await _api.dio.put(
      ApiConstants.platformCategoryAttribute(categoryId, attrId),
      data: {
        'attributeName': ?attributeName,
        'attributeType': ?attributeType,
        'isRequired': ?isRequired,
        'options': ?options,
        'sortOrder': ?sortOrder,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return PlatformCategoryAttribute.fromJson(
      Map<String, dynamic>.from(data['attribute'] as Map),
    );
  }

  Future<void> deleteCategoryAttribute(String categoryId, String attrId) async {
    await _api.dio.delete(
      ApiConstants.platformCategoryAttribute(categoryId, attrId),
    );
  }

  Future<List<Organization>> search(String q) async {
    final res = await _api.dio.get(
      ApiConstants.platformSearch,
      queryParameters: {'q': q},
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    final list = data['organizations'] as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => Organization.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<List<AuditLogEntry>> auditLogs({
    int page = 1,
    int pageSize = 50,
    String? action,
    String? actorId,
    String? from,
    String? to,
  }) async {
    final res = await _api.dio.get(
      ApiConstants.platformAuditLogs,
      queryParameters: {
        'page': page,
        'pageSize': pageSize,
        if (action != null && action.isNotEmpty) 'action': action,
        if (actorId != null && actorId.isNotEmpty) 'actorId': actorId,
        if (from != null && from.isNotEmpty) 'from': from,
        if (to != null && to.isNotEmpty) 'to': to,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    final list = data['logs'] as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => AuditLogEntry.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// GET `/api/platform/audit-logs/export` — CSV bytes.
  Future<List<int>> exportAuditLogs({String? action, String? actorId}) async {
    final res = await _api.dio.get(
      ApiConstants.platformAuditExport,
      queryParameters: {
        if (action != null && action.isNotEmpty) 'action': action,
        if (actorId != null && actorId.isNotEmpty) 'actorId': actorId,
      },
      options: Options(responseType: ResponseType.bytes),
    );
    final raw = res.data;
    if (raw is List<int>) return raw;
    return List<int>.from(raw as List);
  }

  Future<List<Map<String, dynamic>>> listOrders({
    String? q,
    String? status,
    String? filter,
    String? sellerId,
    String? paymentStatus,
    int page = 1,
    int pageSize = 40,
  }) async {
    final res = await _api.dio.get(
      ApiConstants.platformOrders,
      queryParameters: {
        'page': page,
        'pageSize': pageSize,
        if (q != null && q.isNotEmpty) 'q': q,
        if (status != null && status.isNotEmpty) 'status': status,
        if (filter != null && filter.isNotEmpty) 'filter': filter,
        if (sellerId != null && sellerId.isNotEmpty) 'sellerId': sellerId,
        if (paymentStatus != null && paymentStatus.isNotEmpty)
          'paymentStatus': paymentStatus,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return (data['items'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>> getOrder(String id) async {
    final res = await _api.dio.get(ApiConstants.platformOrder(id));
    final data = Map<String, dynamic>.from(res.data as Map);
    return Map<String, dynamic>.from(data['order'] as Map? ?? {});
  }

  Future<void> orderAction(
    String id, {
    required String action,
    String? note,
  }) async {
    await _api.dio.post(
      ApiConstants.platformOrderAction(id),
      data: {
        'action': action,
        'note': ?note,
      },
    );
  }

  Future<List<Map<String, dynamic>>> listBuyers({
    String? q,
    bool? isActive,
    int page = 1,
    int pageSize = 40,
  }) async {
    final res = await _api.dio.get(
      ApiConstants.platformBuyers,
      queryParameters: {
        'page': page,
        'pageSize': pageSize,
        if (q != null && q.isNotEmpty) 'q': q,
        'isActive': ?isActive,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return (data['items'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>> lookupPerson(String id) async {
    final res = await _api.dio.get(
      ApiConstants.platformPeople,
      queryParameters: {'id': id},
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return Map<String, dynamic>.from(data['dossier'] as Map? ?? {});
  }

  Future<Map<String, dynamic>> setPersonDeviceBan({
    required String id,
    required bool active,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.platformPeopleDeviceBan,
      data: {'id': id, 'active': active},
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> notifyPerson({
    required String audience,
    String? id,
    required String kind,
    String? title,
    String? body,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.platformPeopleNotify,
      data: {
        'audience': audience,
        'id': ? (id != null && id.isNotEmpty ? id : null),
        'kind': kind,
        'title': ?title,
        'body': ?body,
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<void> flagOrderNotReceived(String orderId) async {
    await _api.dio.post(ApiConstants.platformOrderNotReceived(orderId));
  }

  Future<Map<String, dynamic>> getBuyer(String id) async {
    final res = await _api.dio.get(ApiConstants.platformBuyer(id));
    final data = Map<String, dynamic>.from(res.data as Map);
    return Map<String, dynamic>.from(data['buyer'] as Map? ?? {});
  }

  Future<void> setBuyerActive(
    String id, {
    required bool isActive,
    String? reason,
  }) async {
    await _api.dio.post(
      ApiConstants.platformBuyerActive(id),
      data: {
        'isActive': isActive,
        'reason': ?reason,
      },
    );
  }

  Future<Map<String, dynamic>> queues() async {
    final res = await _api.dio.get(ApiConstants.platformQueues);
    final data = Map<String, dynamic>.from(res.data as Map);
    return Map<String, dynamic>.from(data['queues'] as Map? ?? {});
  }

  Future<Map<String, dynamic>> healthOps() async {
    final res = await _api.dio.get(ApiConstants.platformHealthOps);
    final data = Map<String, dynamic>.from(res.data as Map);
    return Map<String, dynamic>.from(data['health'] as Map? ?? data);
  }

  Future<List<Map<String, dynamic>>> listInquiries({
    String? sellerId,
    int page = 1,
    int pageSize = 40,
  }) async {
    final res = await _api.dio.get(
      ApiConstants.platformInquiries,
      queryParameters: {
        'page': page,
        'pageSize': pageSize,
        if (sellerId != null && sellerId.isNotEmpty) 'sellerId': sellerId,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return (data['items'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<List<Map<String, dynamic>>> listProducts({
    String? q,
    String? sellerId,
    int page = 1,
    int pageSize = 40,
  }) async {
    final res = await _api.dio.get(
      ApiConstants.platformProducts,
      queryParameters: {
        'page': page,
        'pageSize': pageSize,
        if (q != null && q.isNotEmpty) 'q': q,
        if (sellerId != null && sellerId.isNotEmpty) 'sellerId': sellerId,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return (data['items'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<void> hideProduct(String id, {bool hide = true}) async {
    await _api.dio.post(
      ApiConstants.platformProductHide(id),
      data: {'hide': hide},
    );
  }

  Future<List<Map<String, dynamic>>> listDropshipProducts({
    String? q,
    int page = 1,
    int pageSize = 40,
  }) async {
    final res = await _api.dio.get(
      ApiConstants.platformDropshipProducts,
      queryParameters: {
        'page': page,
        'pageSize': pageSize,
        if (q != null && q.isNotEmpty) 'q': q,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return (data['items'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>> exploreDropship({
    required String query,
    String? store,
    int limit = 8,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.platformDropshipExplore,
      data: {
        'query': query,
        if (store != null && store.isNotEmpty) 'store': store,
        'limit': limit,
      },
    );
    return Map<String, dynamic>.from(res.data as Map? ?? {});
  }

  Future<Map<String, dynamic>> addDropshipFromUrl({
    required String url,
    int? retailPriceIqd,
    String? sourceStore,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.platformDropshipAddFromUrl,
      data: {
        'url': url,
        'retailPriceIqd': ?retailPriceIqd,
        if (sourceStore != null && sourceStore.isNotEmpty)
          'sourceStore': sourceStore,
      },
    );
    return Map<String, dynamic>.from(res.data as Map? ?? {});
  }

  /// Scrape-only draft (no catalog write).
  Future<Map<String, dynamic>> importDropshipDraft({required String url}) async {
    final res = await _api.dio.post(
      ApiConstants.platformDropshipImport,
      data: {'url': url},
    );
    return Map<String, dynamic>.from(res.data as Map? ?? {});
  }

  /// Scrape + Gemini localized copy (no catalog write until [createDropshipProduct]).
  Future<Map<String, dynamic>> importDropshipAi({required String url}) async {
    final res = await _api.dio.post(
      ApiConstants.platformDropshipImportAi,
      data: {'url': url},
    );
    return Map<String, dynamic>.from(res.data as Map? ?? {});
  }

  Future<Map<String, dynamic>> createDropshipProduct(
    Map<String, dynamic> body,
  ) async {
    final res = await _api.dio.post(
      ApiConstants.platformDropshipProducts,
      data: body,
    );
    return Map<String, dynamic>.from(res.data as Map? ?? {});
  }

  Future<void> updateDropshipProduct(
    String id,
    Map<String, dynamic> body,
  ) async {
    await _api.dio.put(ApiConstants.platformDropshipProduct(id), data: body);
  }

  Future<List<Map<String, dynamic>>> listDropshipJobs({String? status}) async {
    final res = await _api.dio.get(
      ApiConstants.platformDropshipJobs,
      queryParameters: {
        if (status != null && status.isNotEmpty) 'status': status,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return (data['items'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<void> retryDropshipJob(String id) async {
    await _api.dio.post(ApiConstants.platformDropshipJobRetry(id));
  }

  Future<void> processDropshipQueue() async {
    await _api.dio.post(ApiConstants.platformDropshipProcess);
  }

  /// Bulk-set dropship titles by remirrored image ASIN (`ASIN` → title map).
  Future<Map<String, dynamic>> repairDropshipTitlesBulk({
    required Map<String, String> titles,
    bool dryRun = false,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.platformDropshipRepairTitlesBulk,
      data: {
        'titles': titles,
        'dryRun': dryRun,
      },
    );
    return Map<String, dynamic>.from(res.data as Map? ?? {});
  }

  Future<Map<String, String>> getSettings() async {
    final res = await _api.dio.get(ApiConstants.platformSettings);
    final data = Map<String, dynamic>.from(res.data as Map);
    final settings = Map<String, dynamic>.from(data['settings'] as Map? ?? {});
    return settings.map((k, v) => MapEntry(k, '$v'));
  }

  Future<void> saveSettings(Map<String, String> settings) async {
    await _api.dio.post(
      ApiConstants.platformSettings,
      data: {'settings': settings},
    );
  }

  Future<Map<String, String>> getRemoteConfig() async {
    final res = await _api.dio.get(ApiConstants.platformRemoteConfig);
    final data = Map<String, dynamic>.from(res.data as Map? ?? {});
    return data.map((k, v) => MapEntry(k, '$v'));
  }

  Future<Map<String, String>> saveRemoteConfig(Map<String, String> config) async {
    final res = await _api.dio.put(
      ApiConstants.platformRemoteConfig,
      data: config,
    );
    final data = Map<String, dynamic>.from(res.data as Map? ?? {});
    return data.map((k, v) => MapEntry(k, '$v'));
  }

  Future<List<Map<String, dynamic>>> listLedger({
    String? sellerId,
    String? accountType,
    int page = 1,
    int pageSize = 40,
  }) async {
    final res = await _api.dio.get(
      ApiConstants.platformLedger,
      queryParameters: {
        'page': page,
        'pageSize': pageSize,
        if (sellerId != null && sellerId.isNotEmpty) 'sellerId': sellerId,
        if (accountType != null && accountType.isNotEmpty)
          'accountType': accountType,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return (data['items'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<List<Map<String, dynamic>>> listSettlements({
    String? status,
    String? sellerId,
    int page = 1,
    int pageSize = 40,
  }) async {
    final res = await _api.dio.get(
      ApiConstants.platformSettlements,
      queryParameters: {
        'page': page,
        'pageSize': pageSize,
        if (status != null && status.isNotEmpty) 'status': status,
        if (sellerId != null && sellerId.isNotEmpty) 'sellerId': sellerId,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return (data['items'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>> bulkReleaseSettlements(List<String> ids) async {
    final res = await _api.dio.post(
      ApiConstants.platformSettlementsBulkRelease,
      data: {'ids': ids},
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> provisionApplication(
    String id, {
    required String ownerEmail,
    required String ownerPassword,
    String? ownerName,
    String? businessType,
    String? adminNote,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.platformSupplierApplicationProvision(id),
      data: {
        'ownerEmail': ownerEmail,
        'ownerPassword': ownerPassword,
        if (ownerName != null && ownerName.isNotEmpty) 'ownerName': ownerName,
        if (businessType != null && businessType.isNotEmpty)
          'businessType': businessType,
        'adminNote': ?adminNote,
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<void> setSupplierFlags(
    String id, {
    bool? verified,
    bool? topRated,
    bool? posEnabled,
  }) async {
    await _api.dio.post(
      ApiConstants.platformSupplierFlags(id),
      data: {
        'verified': ?verified,
        'topRated': ?topRated,
        'posEnabled': ?posEnabled,
      },
    );
  }

  Future<List<Map<String, dynamic>>> listFeatureFlags() async {
    final res = await _api.dio.get(ApiConstants.platformFeatureFlags);
    final data = Map<String, dynamic>.from(res.data as Map);
    return (data['flags'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<void> upsertFeatureFlag({
    required String key,
    required bool enabled,
    dynamic payload,
  }) async {
    await _api.dio.post(
      ApiConstants.platformFeatureFlags,
      data: {
        'key': key,
        'enabled': enabled,
        'payload': ?payload,
      },
    );
  }

  Future<Map<String, dynamic>> organizationRisk(String id) async {
    final res = await _api.dio.get(ApiConstants.platformOrganizationRisk(id));
    final data = Map<String, dynamic>.from(res.data as Map);
    return Map<String, dynamic>.from(data['risk'] as Map? ?? {});
  }

  Future<Map<String, dynamic>> organizationOpsSummary(String id) async {
    final res =
        await _api.dio.get(ApiConstants.platformOrganizationOpsSummary(id));
    final data = Map<String, dynamic>.from(res.data as Map);
    return Map<String, dynamic>.from(data['summary'] as Map? ?? {});
  }

  Future<Map<String, dynamic>> organizationStoreSettings(String id) async {
    final res =
        await _api.dio.get(ApiConstants.platformOrganizationStoreSettings(id));
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<List<Map<String, dynamic>>> organizationTenantAudit(
    String id, {
    int page = 1,
    int pageSize = 40,
  }) async {
    final res = await _api.dio.get(
      ApiConstants.platformOrganizationTenantAudit(id),
      queryParameters: {'page': page, 'pageSize': pageSize},
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return (data['items'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>> totpSetup() async {
    final res = await _api.dio.post(ApiConstants.platformTotpSetup, data: {});
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<void> totpConfirm(String code) async {
    await _api.dio.post(
      ApiConstants.platformTotpConfirm,
      data: {'code': code},
    );
  }

  Future<void> totpDisable({
    required String password,
    String? code,
  }) async {
    await _api.dio.post(
      ApiConstants.platformTotpDisable,
      data: {
        'password': password,
        if (code != null && code.isNotEmpty) 'code': code,
      },
    );
  }

  Future<String> securityScanUrl(String url) async {
    final res = await _api.dio.post(
      ApiConstants.platformSecurityUrl,
      data: {'url': url},
    );
    return '${(res.data as Map)['jobId']}';
  }

  Future<String> securityScanSelf() async {
    final res = await _api.dio.post(ApiConstants.platformSecuritySelf, data: {});
    return '${(res.data as Map)['jobId']}';
  }

  Future<String> securityRescan(String id) async {
    final res = await _api.dio.post(
      ApiConstants.platformSecurityRescan(id),
      data: {},
    );
    return '${(res.data as Map)['jobId']}';
  }

  Future<Map<String, dynamic>> securityJobStatus(String jobId) async {
    final res = await _api.dio.get(ApiConstants.platformSecurityJob(jobId));
    final data = Map<String, dynamic>.from(res.data as Map);
    return Map<String, dynamic>.from(data['job'] as Map? ?? {});
  }

  Future<Map<String, String>> securityTargets() async {
    final res = await _api.dio.get(ApiConstants.platformSecurityTargets);
    final data = Map<String, dynamic>.from(res.data as Map);
    return {
      'storefrontUrl': '${data['storefrontUrl'] ?? ''}',
    };
  }

  Future<SecuritySchedule> securitySchedule() async {
    final res = await _api.dio.get(ApiConstants.platformSecuritySchedule);
    return SecuritySchedule.fromJson(
      Map<String, dynamic>.from(res.data as Map),
    );
  }

  Future<void> saveSecuritySchedule({
    required bool enabled,
    required String targetUrl,
  }) async {
    await _api.dio.post(
      ApiConstants.platformSecuritySchedule,
      data: {'enabled': enabled, 'targetUrl': targetUrl},
    );
  }

  Future<List<SecurityScanSummary>> securityHistory({
    int page = 1,
    int pageSize = 30,
  }) async {
    final res = await _api.dio.get(
      ApiConstants.platformSecurityHistory,
      queryParameters: {'page': page, 'pageSize': pageSize},
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    final list = data['items'] as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => SecurityScanSummary.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<SecurityScanDetail> securityScan(String id) async {
    final res = await _api.dio.get(ApiConstants.platformSecurityScan(id));
    final data = Map<String, dynamic>.from(res.data as Map);
    return SecurityScanDetail.fromJson(
      Map<String, dynamic>.from(data['scan'] as Map),
    );
  }

  Future<void> deleteSecurityScan(String id) async {
    await _api.dio.delete(ApiConstants.platformSecurityScan(id));
  }

  Future<Map<String, dynamic>> securityDiff(String id) async {
    final res = await _api.dio.get('${ApiConstants.platformSecurityScan(id)}/diff');
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<List<int>> securityPdf(String id) async {
    final res = await _api.dio.get(
      '${ApiConstants.platformSecurityScan(id)}/pdf',
      options: Options(responseType: ResponseType.bytes),
    );
    final raw = res.data;
    if (raw is List<int>) return raw;
    return List<int>.from(raw as List);
  }

  Future<List<SupportDeskInvite>> listSupportDeskInvites() async {
    final res = await _api.dio.get(ApiConstants.platformSupportDeskInvites);
    final data = Map<String, dynamic>.from(res.data as Map);
    final list = data['invites'] as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => SupportDeskInvite.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<SupportDeskInvite> createSupportDeskInvite({
    int expiresInHours = 24,
    int maxUses = 5,
    bool oneTime = false,
    String? label,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.platformSupportDeskInvites,
      data: {
        'expiresInHours': expiresInHours,
        'maxUses': maxUses,
        'oneTime': oneTime,
        if (label != null && label.trim().isNotEmpty) 'label': label.trim(),
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return SupportDeskInvite.fromJson(
      Map<String, dynamic>.from(data['invite'] as Map),
    );
  }

  Future<SupportDeskInvite> revokeSupportDeskInvite(String id) async {
    final res = await _api.dio.post(
      ApiConstants.platformSupportDeskInviteRevoke(id),
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return SupportDeskInvite.fromJson(
      Map<String, dynamic>.from(data['invite'] as Map),
    );
  }

  Future<List<AppInstallInvite>> listInstallInvites({String? audience}) async {
    final res = await _api.dio.get(
      ApiConstants.platformInstallInvites,
      queryParameters: {
        if (audience != null && audience.isNotEmpty) 'audience': audience,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    final list = data['invites'] as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => AppInstallInvite.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<AppInstallInvite> createInstallInvite({
    required String audience,
    String artifact = 'android',
    int expiresInHours = 24,
    int maxUses = 5,
    bool oneTime = false,
    String? label,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.platformInstallInvites,
      data: {
        'audience': audience,
        'artifact': artifact,
        'expiresInHours': expiresInHours,
        'maxUses': maxUses,
        'oneTime': oneTime,
        if (label != null && label.trim().isNotEmpty) 'label': label.trim(),
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return AppInstallInvite.fromJson(
      Map<String, dynamic>.from(data['invite'] as Map),
    );
  }

  Future<AppInstallInvite> revokeInstallInvite(String id) async {
    final res = await _api.dio.post(
      ApiConstants.platformInstallInviteRevoke(id),
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return AppInstallInvite.fromJson(
      Map<String, dynamic>.from(data['invite'] as Map),
    );
  }

  Future<List<SupplierApplication>> listSupplierApplications({
    String? status,
  }) async {
    final res = await _api.dio.get(
      ApiConstants.platformSupplierApplications,
      queryParameters: {
        if (status != null && status.isNotEmpty) 'status': status,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    final list = data['applications'] as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => SupplierApplication.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<SupplierApplication> updateSupplierApplication(
    String id, {
    String? status,
    String? adminNote,
  }) async {
    final res = await _api.dio.patch(
      ApiConstants.platformSupplierApplication(id),
      data: {
        if (status != null && status.isNotEmpty) 'status': status,
        'adminNote': ?adminNote,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return SupplierApplication.fromJson(
      Map<String, dynamic>.from(data['application'] as Map),
    );
  }

  Future<List<Map<String, dynamic>>> listKycSellers({
    String status = 'PENDING_REVIEW',
  }) async {
    final res = await _api.dio.get(
      ApiConstants.platformKycSellers,
      queryParameters: {'status': status},
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    final list = data['items'] as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>> getKycSeller(String sellerId) async {
    final res = await _api.dio.get(ApiConstants.platformKycSeller(sellerId));
    return Map<String, dynamic>.from(res.data as Map);
  }

  /// KYC image bytes via platform Bearer — never open api.* in a browser.
  Future<Uint8List> fetchKycDocumentBytes({
    required String sellerId,
    required String docId,
  }) async {
    final res = await _api.dio.get<List<int>>(
      ApiConstants.platformKycDocumentFile(sellerId, docId),
      options: Options(responseType: ResponseType.bytes),
    );
    final data = res.data;
    if (data == null || data.isEmpty) {
      throw StateError('kyc_empty_document');
    }
    return Uint8List.fromList(data);
  }

  Future<void> approveKycSeller(String sellerId) async {
    await _api.dio.post(ApiConstants.platformKycApprove(sellerId));
  }

  Future<void> rejectKycSeller(
    String sellerId, {
    required String rejectionReason,
    List<String> faultyKinds = const [],
    List<Map<String, dynamic>> issues = const [],
  }) async {
    await _api.dio.post(
      ApiConstants.platformKycReject(sellerId),
      data: {
        'rejectionReason': rejectionReason,
        if (issues.isNotEmpty) 'issues': issues,
        if (issues.isEmpty && faultyKinds.isNotEmpty) 'faultyKinds': faultyKinds,
      },
    );
  }

  Future<void> suspendKycSeller(String sellerId, {String? reason}) async {
    await _api.dio.post(
      ApiConstants.platformKycSuspend(sellerId),
      data: {
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
      },
    );
  }

  Future<Map<String, dynamic>> getMonetizationSettings() async {
    final res = await _api.dio.get(ApiConstants.platformMonetizationSettings);
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> saveMonetizationSettings(
    Map<String, dynamic> body,
  ) async {
    final res = await _api.dio.put(
      ApiConstants.platformMonetizationSettings,
      data: body,
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<List<Map<String, dynamic>>> listMonetizationPromotions({
    bool activeOnly = false,
  }) async {
    final res = await _api.dio.get(
      ApiConstants.platformMonetizationPromotions,
      queryParameters: {
        if (activeOnly) 'active': '1',
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return (data['items'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  /// Recent Market Plus memberships (all statuses by default, capped to 100).
  Future<List<Map<String, dynamic>>> listMonetizationMemberships({
    String? status,
    int limit = 100,
  }) async {
    final res = await _api.dio.get(
      ApiConstants.platformMonetizationMemberships,
      queryParameters: {
        if (status != null && status.isNotEmpty) 'status': status,
        'limit': '$limit',
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return (data['items'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>> createPlatformCoupon({
    required String code,
    required String type,
    required num value,
    num minOrderIqd = 0,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.platformCoupons,
      data: {
        'code': code,
        'type': type,
        'value': value,
        'minOrderIqd': minOrderIqd,
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> listServiceEvents({
    int page = 1,
    int pageSize = 40,
    String? q,
    String? kind,
    String? phone,
    String? app,
  }) async {
    final res = await _api.dio.get(
      ApiConstants.platformServicesEvents,
      queryParameters: {
        'page': page,
        'pageSize': pageSize,
        if (q != null && q.isNotEmpty) 'q': q,
        if (kind != null && kind.isNotEmpty) 'kind': kind,
        if (phone != null && phone.isNotEmpty) 'phone': phone,
        if (app != null && app.isNotEmpty) 'app': app,
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> resendServiceOtp({
    required String phone,
    String app = 'buyer',
    String purpose = 'login',
    String channel = 'whatsapp',
  }) async {
    final res = await _api.dio.post(
      ApiConstants.platformServicesOtpResend,
      data: {
        'phone': phone,
        'app': app,
        'purpose': purpose,
        'channel': channel,
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> resetServiceAbuse({
    required String keyType,
    required String raw,
    String action = 'otp_start',
  }) async {
    final res = await _api.dio.post(
      ApiConstants.platformServicesAbuseReset,
      data: {
        'keyType': keyType,
        'raw': raw,
        'action': action,
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> listOpsTickets({
    int page = 1,
    int pageSize = 40,
    String? q,
    String? status,
    String? source,
    String? category,
  }) async {
    final res = await _api.dio.get(
      ApiConstants.platformOpsTickets,
      queryParameters: {
        'page': page,
        'pageSize': pageSize,
        if (q != null && q.isNotEmpty) 'q': q,
        if (status != null && status.isNotEmpty) 'status': status,
        if (source != null && source.isNotEmpty) 'source': source,
        if (category != null && category.isNotEmpty) 'category': category,
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> patchOpsTicket({
    required String id,
    String? status,
    String? assigneeId,
  }) async {
    final res = await _api.dio.patch(
      ApiConstants.platformOpsTicket(id),
      data: {
        if (status != null && status.isNotEmpty) 'status': status,
        if (assigneeId != null) 'assigneeId': assigneeId,
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }
}

class SupplierApplication {
  const SupplierApplication({
    required this.id,
    required this.contactName,
    required this.businessName,
    required this.phone,
    this.email,
    this.city,
    required this.categories,
    this.message,
    required this.status,
    this.adminNote,
    required this.createdAt,
  });

  final String id;
  final String contactName;
  final String businessName;
  final String phone;
  final String? email;
  final String? city;
  final String categories;
  final String? message;
  final String status;
  final String? adminNote;
  final DateTime createdAt;

  factory SupplierApplication.fromJson(Map<String, dynamic> json) {
    return SupplierApplication(
      id: '${json['id']}',
      contactName: '${json['contactName'] ?? ''}',
      businessName: '${json['businessName'] ?? ''}',
      phone: '${json['phone'] ?? ''}',
      email: json['email']?.toString(),
      city: json['city']?.toString(),
      categories: '${json['categories'] ?? ''}',
      message: json['message']?.toString(),
      status: '${json['status'] ?? 'PENDING'}',
      adminNote: json['adminNote']?.toString(),
      createdAt: DateTime.tryParse('${json['createdAt']}') ?? DateTime.now(),
    );
  }
}

class SecuritySchedule {
  const SecuritySchedule({
    required this.enabled,
    required this.targetUrl,
    this.cronHint,
  });

  final bool enabled;
  final String targetUrl;
  final String? cronHint;

  factory SecuritySchedule.fromJson(Map<String, dynamic> json) {
    return SecuritySchedule(
      enabled: json['enabled'] == true,
      targetUrl: '${json['targetUrl'] ?? ''}',
      cronHint: json['cronHint']?.toString(),
    );
  }
}

class SecurityScanSummary {
  const SecurityScanSummary({
    required this.id,
    required this.type,
    required this.target,
    required this.score,
    required this.createdAt,
  });

  final String id;
  final String type;
  final String target;
  final int score;
  final DateTime createdAt;

  factory SecurityScanSummary.fromJson(Map<String, dynamic> json) {
    return SecurityScanSummary(
      id: '${json['id']}',
      type: '${json['type'] ?? ''}',
      target: '${json['target'] ?? ''}',
      score: (json['score'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.tryParse('${json['createdAt']}') ?? DateTime.now(),
    );
  }
}

class SecurityFinding {
  const SecurityFinding({
    required this.severity,
    required this.category,
    required this.title,
    required this.detail,
    required this.remediation,
  });

  final String severity;
  final String category;
  final String title;
  final String detail;
  final String remediation;

  factory SecurityFinding.fromJson(Map<String, dynamic> json) {
    return SecurityFinding(
      severity: '${json['severity'] ?? 'info'}',
      category: '${json['category'] ?? ''}',
      title: '${json['title'] ?? ''}',
      detail: '${json['detail'] ?? json['description'] ?? ''}',
      remediation: '${json['remediation'] ?? json['fix'] ?? ''}',
    );
  }
}

class SecurityScanDetail {
  const SecurityScanDetail({
    required this.id,
    required this.type,
    required this.target,
    required this.score,
    required this.createdAt,
    required this.findings,
  });

  final String id;
  final String type;
  final String target;
  final int score;
  final DateTime createdAt;
  final List<SecurityFinding> findings;

  factory SecurityScanDetail.fromJson(Map<String, dynamic> json) {
    final raw = json['findings'] as List? ?? [];
    return SecurityScanDetail(
      id: '${json['id']}',
      type: '${json['type'] ?? ''}',
      target: '${json['target'] ?? ''}',
      score: (json['score'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.tryParse('${json['createdAt']}') ?? DateTime.now(),
      findings: raw
          .whereType<Map>()
          .map((e) => SecurityFinding.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

class SupportDeskInvite {
  SupportDeskInvite({
    required this.id,
    required this.status,
    required this.expiresAt,
    required this.maxUses,
    required this.useCount,
    required this.createdAt,
    this.label,
    this.revokedAt,
    this.url,
  });

  final String id;
  final String status;
  final DateTime expiresAt;
  final int maxUses;
  final int useCount;
  final DateTime createdAt;
  final String? label;
  final DateTime? revokedAt;
  final String? url;

  factory SupportDeskInvite.fromJson(Map<String, dynamic> json) {
    return SupportDeskInvite(
      id: '${json['id']}',
      status: '${json['status'] ?? ''}',
      expiresAt: DateTime.tryParse('${json['expiresAt']}') ?? DateTime.now(),
      maxUses: (json['maxUses'] as num?)?.toInt() ?? 5,
      useCount: (json['useCount'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.tryParse('${json['createdAt']}') ?? DateTime.now(),
      label: json['label']?.toString(),
      revokedAt: json['revokedAt'] != null
          ? DateTime.tryParse('${json['revokedAt']}')
          : null,
      url: json['url']?.toString(),
    );
  }
}

class AppInstallInvite {
  AppInstallInvite({
    required this.id,
    required this.audience,
    required this.artifact,
    required this.status,
    required this.expiresAt,
    required this.maxUses,
    required this.useCount,
    required this.createdAt,
    this.label,
    this.revokedAt,
    this.url,
  });

  final String id;
  final String audience;
  final String artifact;
  final String status;
  final DateTime expiresAt;
  final int maxUses;
  final int useCount;
  final DateTime createdAt;
  final String? label;
  final DateTime? revokedAt;
  final String? url;

  factory AppInstallInvite.fromJson(Map<String, dynamic> json) {
    return AppInstallInvite(
      id: '${json['id']}',
      audience: '${json['audience'] ?? 'ADMIN'}',
      artifact: '${json['artifact'] ?? 'android'}',
      status: '${json['status'] ?? ''}',
      expiresAt: DateTime.tryParse('${json['expiresAt']}') ?? DateTime.now(),
      maxUses: (json['maxUses'] as num?)?.toInt() ?? 5,
      useCount: (json['useCount'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.tryParse('${json['createdAt']}') ?? DateTime.now(),
      label: json['label']?.toString(),
      revokedAt: json['revokedAt'] != null
          ? DateTime.tryParse('${json['revokedAt']}')
          : null,
      url: json['url']?.toString(),
    );
  }
}
