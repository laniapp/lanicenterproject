// File: lib/services/cart_service.dart
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:lanicenter/core/constants/api_constants.dart';
import 'package:lanicenter/core/network/api_client.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/models/cart_models.dart';
import 'package:lanicenter/models/product.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CartService {
  CartService(this._api);

  final ApiClient _api;
  static const _guestKey = 'lani_guest_cart_v2';
  static const _guestWishKey = 'lani_guest_wish_v1';
  static const _memberWishKey = 'lani_member_wish_v1';
  static const _wishShelfKey = 'lani_wish_shelf_v1';
  static const _memberCartKey = 'lani_member_cart_v1';

  Future<CartSnapshot> fetchServerCart() async {
    final res = await _api.dio.get(ApiConstants.cart);
    final map = Map<String, dynamic>.from(res.data as Map);
    unawaited(_writeJson(_memberCartKey, map));
    return CartSnapshot.fromJson(map);
  }

  Future<CartSnapshot?> peekMemberCart() async {
    final map = await _readJsonMap(_memberCartKey);
    if (map == null) return null;
    return CartSnapshot.fromJson(map);
  }

  Future<CartSnapshot> upsertServerCart({
    required String productId,
    required int quantity,
    String? variantId,
  }) async {
    final res = await _api.dio.put(
      ApiConstants.cart,
      data: {
        'productId': productId,
        'quantity': quantity,
        if (variantId != null && variantId.isNotEmpty) 'variantId': variantId,
      },
    );
    return CartSnapshot.fromJson(Map<String, dynamic>.from(res.data));
  }

  Future<List<LocalCartItem>> loadGuestCart() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_guestKey);
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw);
    if (list is! List) return [];
    return list
        .whereType<Map>()
        .map((e) => LocalCartItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> saveGuestCart(List<LocalCartItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _guestKey,
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> clearGuestCart() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_guestKey);
  }

  Future<Set<String>> loadGuestWishlist() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_guestWishKey) ?? const [];
    return raw.toSet();
  }

  Future<void> saveGuestWishlist(Set<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_guestWishKey, ids.toList());
  }

  Future<Set<String>> loadMemberWishlist() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_memberWishKey) ?? const []).toSet();
  }

  Future<void> saveMemberWishlist(Set<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_memberWishKey, ids.toList());
  }

  Future<List<Product>> peekWishlistShelf() async {
    final raw = await _readJsonList(_wishShelfKey);
    if (raw == null) return const [];
    return raw
        .whereType<Map>()
        .map((e) => Product.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> saveWishlistShelf(List<Product> items) {
    return _writeJson(
      _wishShelfKey,
      items.map((p) => p.toLocalJson()).toList(),
    );
  }

  Future<List<Product>> fetchServerWishlist() async {
    final res = await _api.dio.get(ApiConstants.wishlist);
    final items = res.data['items'];
    if (items is! List) return const [];
    final products = items
        .whereType<Map>()
        .map((e) {
          final p = e['product'];
          if (p is Map<String, dynamic>) return Product.fromJson(p);
          if (p is Map) return Product.fromJson(Map<String, dynamic>.from(p));
          return null;
        })
        .whereType<Product>()
        .toList();
    unawaited(saveWishlistShelf(products));
    unawaited(saveMemberWishlist(products.map((p) => p.id).toSet()));
    return products;
  }

  Future<Map<String, dynamic>?> _readJsonMap(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
  }

  Future<List<dynamic>?> _readJsonList(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    return decoded is List ? decoded : null;
  }

  Future<void> _writeJson(String key, Object value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, jsonEncode(value));
  }

  Future<bool> toggleServerWishlist(String productId) async {
    final res = await _api.dio.post(
      ApiConstants.wishlistToggle,
      data: {'productId': productId},
    );
    return res.data['wished'] == true;
  }

  Future<Map<String, dynamic>> checkout({
    required String customerName,
    required String phone,
    required String governorate,
    required String district,
    required String landmark,
    double? latitude,
    double? longitude,
    bool vip = false,
    String paymentMethod = 'COD',
    String? couponCode,
    bool appChannel = false,
    bool qiNative = false,
    bool qiInAppCard = false,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.checkout,
      data: {
        'customerName': customerName,
        'phone': phone,
        'governorate': governorate,
        'district': district,
        'landmark': landmark,
        'paymentMethod': paymentMethod,
        'appChannel': appChannel,
        'qiNative': qiNative,
        'qiInAppCard': qiInAppCard,
        'clientChannel': 'app',
        'vip': vip,
        'latitude': ?latitude,
        'longitude': ?longitude,
        if (couponCode != null && couponCode.trim().isNotEmpty)
          'couponCode': couponCode.trim(),
      },
    );
    return Map<String, dynamic>.from(res.data);
  }

  Future<Map<String, dynamic>> previewCoupon(String code) async {
    final res = await _api.dio.post(
      ApiConstants.couponPreview,
      data: {'code': code},
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<List<Map<String, dynamic>>> fetchPaymentMethods({
    String? sellerId,
  }) async {
    final res = await _api.dio.get(
      ApiConstants.paymentMethods,
      queryParameters: {
        if (sellerId != null && sellerId.trim().isNotEmpty)
          'sellerId': sellerId.trim(),
      },
    );
    final methods = res.data['methods'];
    if (methods is! List) {
      return [
        {'id': 'COD', 'labelKey': 'payment_cod', 'type': 'cod'},
      ];
    }
    final list = methods
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    // Wallets before COD so ZainCash is the first option when available.
    list.sort((a, b) {
      final aCod = '${a['id']}' == 'COD';
      final bCod = '${b['id']}' == 'COD';
      if (aCod && !bCod) return 1;
      if (!aCod && bCod) return -1;
      return 0;
    });
    return list;
  }

  Future<Map<String, dynamic>> fetchPaymentStatus(String orderId) async {
    final res = await _api.dio.get(ApiConstants.orderPaymentStatus(orderId));
    return Map<String, dynamic>.from(res.data);
  }

  Future<List<Map<String, dynamic>>> fetchOrders() async {
    final res = await _api.dio.get(ApiConstants.orders);
    final items = res.data['items'];
    if (items is! List) return const [];
    return items
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>> fetchOrder(String id) async {
    final res = await _api.dio.get(ApiConstants.order(id));
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> cancelOrder(String id, {String reason = ''}) async {
    final res = await _api.dio.post(
      ApiConstants.orderCancel(id),
      data: {'reason': reason},
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  /// Charge SuperQi with card fields collected in-app. Never log the body.
  Future<Map<String, dynamic>> qiChargeCard({
    required String orderId,
    required String cardHolder,
    required String pan,
    required String expiry,
    required String cvc,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.orderQiCharge(orderId),
      data: {
        'cardHolder': cardHolder.trim(),
        'pan': pan.replaceAll(RegExp(r'\D'), ''),
        'expDate': expiry.trim(),
        'cvv': cvc.replaceAll(RegExp(r'\D'), ''),
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> requestReturn(
    String id, {
    required String reason,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.orderReturn(id),
      data: {'reason': reason},
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  /// Push guest cart lines to server after login.
  Future<void> syncGuestCartToServer(List<LocalCartItem> guest) async {
    for (final item in guest) {
      await upsertServerCart(
        productId: item.product.id,
        quantity: item.quantity,
        variantId: item.variantId ?? item.product.findVariant()?.id,
      );
    }
    await clearGuestCart();
  }

  /// Push guest wishlist product ids to server after login.
  Future<void> syncGuestWishlistToServer(Set<String> ids) async {
    final existing = await fetchServerWishlist();
    final have = existing.map((p) => p.id).toSet();
    for (final id in ids) {
      if (have.contains(id)) continue;
      try {
        await toggleServerWishlist(id);
      } catch (e) {
        debugPrint('[cart] wishlist sync item $id failed: $e');
      }
    }
    await saveGuestWishlist({});
  }

  String messageFromError(Object error, [AppStrings? s]) {
    return ApiErrors.message(error, s);
  }
}
