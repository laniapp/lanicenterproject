import 'package:dio/dio.dart';
import 'package:lanicenter/core/constants/api_constants.dart';

/// Marketplace storefront helpers (deals, suppliers, inquiries — no chat).
class MarketplaceApi {
  MarketplaceApi(this._dio);
  final Dio _dio;

  Future<Map<String, dynamic>> chrome() async {
    final r = await _dio.get(ApiConstants.chrome);
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  Future<Map<String, dynamic>> monetization() async {
    final r = await _dio.get(ApiConstants.monetization);
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  Future<Map<String, dynamic>> wallet() async {
    final r = await _dio.get('${ApiConstants.storefront}/wallet');
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  Future<Map<String, dynamic>> walletTopup({
    required int amountIqd,
    required String paymentMethod,
  }) async {
    final r = await _dio.post(
      '${ApiConstants.storefront}/wallet/topup',
      data: {'amountIqd': amountIqd, 'paymentMethod': paymentMethod},
    );
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  Future<Map<String, dynamic>> walletTopupStatus(String id) async {
    final r = await _dio.get('${ApiConstants.storefront}/wallet/topup/$id');
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  Future<Map<String, dynamic>> getPlus() async {
    final r = await _dio.get(ApiConstants.membershipPlus);
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  /// Starts (or completes, for COD) a Market Plus purchase.
  /// Returns `{ok, purchase, membership}` for COD or already-paid flows,
  /// or `{ok, purchase, payment}` for online methods awaiting confirmation.
  Future<Map<String, dynamic>> checkoutPlus({
    required String planId,
    required String paymentMethod,
  }) async {
    final r = await _dio.post(
      ApiConstants.membershipPlus,
      data: {'planId': planId, 'paymentMethod': paymentMethod},
    );
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  /// Do not call. Old clients posted `{cancelPendingOnly: true}` into buyPlus,
  /// which can start another checkout. Pending rows are cancelled only inside
  /// a real [checkoutPlus] with plan + method. Active membership is never cleared.
  @Deprecated('Use checkoutPlus; never reset on sheet open')
  Future<void> resetPendingPlusPayments() async {}

  Future<List<Map<String, dynamic>>> listPlusPurchases() async {
    final r = await _dio.get(ApiConstants.membershipPlusPurchases);
    return List<Map<String, dynamic>>.from(
      ((r.data as Map?)?['items'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e)),
    );
  }

  Future<Map<String, dynamic>> getPlusPurchase(String id) async {
    final r = await _dio.get(ApiConstants.membershipPlusPurchase(id));
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  Future<Map<String, dynamic>> restorePlusPurchase(String id) async {
    final r = await _dio.post(ApiConstants.membershipPlusPurchaseRestore(id));
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  Future<Map<String, dynamic>> shippingQuote({
    required String sellerId,
    required String governorate,
    required num cartTotal,
  }) async {
    final r = await _dio.post(
      ApiConstants.shippingQuote,
      data: {
        'sellerId': sellerId,
        'governorate': governorate,
        'cartTotal': cartTotal,
      },
    );
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  Future<Map<String, dynamic>> deals() async {
    final r = await _dio.get('${ApiConstants.storefront}/deals');
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  Future<Map<String, dynamic>> orderProtection() async {
    final r = await _dio.get('${ApiConstants.storefront}/order-protection');
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  Future<List<dynamic>> suppliers({String? q}) async {
    final r = await _dio.get(
      '${ApiConstants.storefront}/suppliers',
      queryParameters: q == null || q.isEmpty ? null : {'q': q},
    );
    return List<dynamic>.from(
      (r.data as Map?)?['suppliers'] as List? ?? const [],
    );
  }

  Future<Map<String, dynamic>> supplier(String id) async {
    final r = await _dio.get('${ApiConstants.storefront}/suppliers/$id');
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  Future<List<Map<String, dynamic>>> listSavedSuppliers() async {
    final r = await _dio.get('${ApiConstants.storefront}/suppliers/saved');
    return List<Map<String, dynamic>>.from(
      ((r.data as Map?)?['suppliers'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e)),
    );
  }

  Future<List<Map<String, dynamic>>> followingFeed() async {
    final r = await _dio.get('${ApiConstants.storefront}/suppliers/saved/feed');
    return List<Map<String, dynamic>>.from(
      ((r.data as Map?)?['products'] as List? ?? const []).whereType<Map>().map(
        (e) => Map<String, dynamic>.from(e),
      ),
    );
  }

  Future<void> saveSupplier(String id) async {
    await _dio.post('${ApiConstants.storefront}/suppliers/$id/save');
  }

  Future<void> unsaveSupplier(String id) async {
    await _dio.delete('${ApiConstants.storefront}/suppliers/$id/save');
  }

  Future<Map<String, dynamic>> sellerReviews(String sellerId) async {
    final r = await _dio.get(
      ApiConstants.sellerReviews,
      queryParameters: {'sellerId': sellerId},
    );
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  Future<void> upsertSellerReview({
    required String sellerId,
    required int rating,
    required String comment,
  }) async {
    await _dio.post(
      ApiConstants.sellerReviews,
      data: {'sellerId': sellerId, 'rating': rating, 'comment': comment},
    );
  }

  Future<Map<String, dynamic>> sendInquiry({
    required String sellerId,
    String? productId,
    required String message,
    int? qty,
    String? city,
  }) async {
    final r = await _dio.post(
      '${ApiConstants.storefront}/inquiries',
      data: {
        'sellerId': sellerId,
        'productId': ?productId,
        'message': message,
        'qty': ?qty,
        'city': ?city,
      },
    );
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  Future<Map<String, dynamic>> createRfq({
    required String title,
    required String details,
    int? qty,
    String? city,
  }) async {
    final r = await _dio.post(
      ApiConstants.rfqs,
      data: {'title': title, 'details': details, 'qty': ?qty, 'city': ?city},
    );
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  Future<Map<String, dynamic>> imageSearch({
    String? imageUrl,
    String? imageBase64,
  }) async {
    final r = await _dio.post(
      ApiConstants.marketplaceImageSearch,
      data: {'imageUrl': ?imageUrl, 'imageBase64': ?imageBase64},
    );
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  Future<Map<String, dynamic>> compare(List<String> productIds) async {
    final r = await _dio.post(
      ApiConstants.compare,
      data: {'productIds': productIds},
    );
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  Future<Map<String, dynamic>> recoRail({String? productId}) async {
    final r = await _dio.get(
      ApiConstants.recoRail,
      queryParameters: {'productId': ?productId},
    );
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  Future<Map<String, dynamic>> sampleRequest({
    required String productId,
    int qty = 1,
    String? city,
  }) async {
    final r = await _dio.post(
      ApiConstants.sampleRequest,
      data: {
        'productId': productId,
        'qty': qty,
        if (city != null && city.isNotEmpty) 'city': city,
      },
    );
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  Future<Map<String, dynamic>> liveSessions() async {
    final r = await _dio.get(ApiConstants.liveSessions);
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  Future<Map<String, dynamic>> refurbishedEligibility() async {
    final r = await _dio.get(ApiConstants.refurbishedEligibility);
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  Future<Map<String, dynamic>> loyalty() async {
    final r = await _dio.get(ApiConstants.loyalty);
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  Future<Map<String, dynamic>> loyaltyEarnPreview({required num cartTotal}) async {
    final r = await _dio.get(
      ApiConstants.loyaltyEarnPreview,
      queryParameters: {'cartTotal': cartTotal},
    );
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  Future<Map<String, dynamic>> priceAlert({
    required String productId,
    required num targetPrice,
  }) async {
    final r = await _dio.post(
      ApiConstants.priceAlerts,
      data: {'productId': productId, 'targetPrice': targetPrice},
    );
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  Future<Map<String, dynamic>> applyAsSupplier({
    required String contactName,
    required String businessName,
    required String phone,
    String? email,
    String? city,
    required String categories,
    String? message,
    required String businessType,
  }) async {
    final r = await _dio.post(
      '${ApiConstants.storefront}/supplier-applications',
      data: {
        'contactName': contactName,
        'businessName': businessName,
        'phone': phone,
        'email': ?email,
        'city': ?city,
        'categories': categories,
        'message': ?message,
        'businessType': businessType,
      },
    );
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }

  Future<Map<String, dynamic>> marketplaceSearch({
    String mode = 'products',
    String? q,
    String? sort,
    Map<String, dynamic>? extra,
  }) async {
    final r = await _dio.get(
      '${ApiConstants.storefront}/marketplace/search',
      queryParameters: {
        'mode': mode,
        if (q != null && q.isNotEmpty) 'q': q,
        'sort': ?sort,
        ...?extra,
      },
    );
    return Map<String, dynamic>.from(r.data as Map? ?? {});
  }
}
