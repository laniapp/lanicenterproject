// File: lib/services/funnel_analytics.dart
import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:lanicenter/core/constants/api_constants.dart';
import 'package:lanicenter/core/constants/app_info.dart';
import 'package:lanicenter/core/io_compat.dart';
import 'package:lanicenter/services/telemetry.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Master Plan funnel steps — keep in sync with docs/FUNNEL_EVENT_TAXONOMY.md
class FunnelSteps {
  FunnelSteps._();
  static const landingView = 'landing_view';
  static const categoryClick = 'category_click';
  static const productView = 'product_view';
  static const addToCart = 'add_to_cart';
  static const checkoutStart = 'checkout_start';
  static const paymentMethodSelect = 'payment_method_select';
  static const orderComplete = 'order_complete';
  static const reorder30d = 'reorder_30d';
}

/// Attribution + funnel emit → POST `/api/storefront/events`.
class FunnelAnalytics {
  FunnelAnalytics._();
  static final FunnelAnalytics instance = FunnelAnalytics._();

  static const _kSession = 'funnel_session_id';
  static const _kSource = 'funnel_source';
  static const _kUtmSource = 'funnel_utm_source';
  static const _kUtmMedium = 'funnel_utm_medium';
  static const _kUtmCampaign = 'funnel_utm_campaign';
  static const _kCreator = 'funnel_creator_code';

  Dio? _dio;
  String? _sessionId;
  String? _locale;
  bool _landingSent = false;
  final _queue = <Map<String, dynamic>>[];
  bool _busy = false;

  void attachDio(Dio dio) => _dio = dio;

  void setLocale(String? locale) {
    final v = (locale ?? '').trim().toLowerCase();
    _locale = v.isEmpty ? null : v;
  }

  Future<void> ensureSession() async {
    if (_sessionId != null) return;
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString(_kSession);
    if (id == null || id.isEmpty) {
      id = _newId();
      await prefs.setString(_kSession, id);
    }
    _sessionId = id;
  }

  /// Capture UTMs / creator from deep links or web query.
  Future<void> captureAttribution(Uri uri) async {
    final q = uri.queryParameters;
    final prefs = await SharedPreferences.getInstance();
    Future<void> put(String key, String? prefKey) async {
      final v = (q[key] ?? '').trim();
      if (v.isEmpty || prefKey == null) return;
      await prefs.setString(prefKey, v.slice(0, 64));
    }

    await put('utm_source', _kUtmSource);
    await put('utm_medium', _kUtmMedium);
    await put('utm_campaign', _kUtmCampaign);
    final creator = (q['creator'] ?? q['creator_code'] ?? q['ref'] ?? '').trim();
    if (creator.isNotEmpty) {
      await prefs.setString(_kCreator, creator.slice(0, 64));
    }
    final source = (q['source'] ?? q['utm_source'] ?? '').trim();
    if (source.isNotEmpty) {
      await prefs.setString(_kSource, source.slice(0, 64));
    }
  }

  Future<Map<String, dynamic>> _baseProps() async {
    await ensureSession();
    final prefs = await SharedPreferences.getInstance();
    return {
      'session_id': _sessionId,
      if ((prefs.getString(_kSource) ?? '').isNotEmpty)
        'source': prefs.getString(_kSource),
      if ((prefs.getString(_kUtmSource) ?? '').isNotEmpty)
        'utm_source': prefs.getString(_kUtmSource),
      if ((prefs.getString(_kUtmMedium) ?? '').isNotEmpty)
        'utm_medium': prefs.getString(_kUtmMedium),
      if ((prefs.getString(_kUtmCampaign) ?? '').isNotEmpty)
        'utm_campaign': prefs.getString(_kUtmCampaign),
      if ((prefs.getString(_kCreator) ?? '').isNotEmpty)
        'creator_code': prefs.getString(_kCreator),
      if (_locale != null) 'locale': _locale,
      'platform': _platform,
      'app_version': AppInfo.version,
    };
  }

  String get _platform {
    if (kIsWeb) return 'web';
    try {
      return Platform.operatingSystem;
    } catch (_) {
      return 'unknown';
    }
  }

  Future<void> track(String name, [Map<String, dynamic>? extra]) async {
    final props = {
      ...await _baseProps(),
      if (extra != null) ...extra,
    };
    // Mirror to legacy telemetry console path.
    unawaited(Telemetry.instance.logEvent(name, props));
    _queue.add({
      'name': name,
      'props': props,
      'ts': DateTime.now().toUtc().toIso8601String(),
    });
    if (_queue.length > 40) _queue.removeAt(0);
    await _flush();
  }

  Future<void> trackLandingOnce([Map<String, dynamic>? extra]) async {
    if (_landingSent) return;
    _landingSent = true;
    await track(FunnelSteps.landingView, extra);
  }

  Future<void> categoryClick({String? categoryId}) =>
      track(FunnelSteps.categoryClick, {
        if (categoryId != null && categoryId.isNotEmpty) 'category_id': categoryId,
      });

  Future<void> productView(String productId, {String? sellerId}) =>
      track(FunnelSteps.productView, {
        'product_id': productId,
        if (sellerId != null && sellerId.isNotEmpty) 'seller_id': sellerId,
      });

  Future<void> addToCart(String productId, {String? sellerId}) =>
      track(FunnelSteps.addToCart, {
        'product_id': productId,
        if (sellerId != null && sellerId.isNotEmpty) 'seller_id': sellerId,
      });

  Future<void> checkoutStart() => track(FunnelSteps.checkoutStart);

  Future<void> paymentMethodSelect(String method) =>
      track(FunnelSteps.paymentMethodSelect, {'payment_method': method});

  Future<void> orderComplete({
    required String orderId,
    required String paymentMethod,
  }) =>
      track(FunnelSteps.orderComplete, {
        'order_id': orderId,
        'payment_method': paymentMethod,
      });

  Future<void> reorder30d({required String orderId}) =>
      track(FunnelSteps.reorder30d, {'order_id': orderId});

  Future<void> _flush() async {
    if (_busy || _dio == null || _queue.isEmpty) return;
    _busy = true;
    try {
      while (_queue.isNotEmpty) {
        final batch = List<Map<String, dynamic>>.from(_queue);
        _queue.clear();
        try {
          await _dio!.post(
            ApiConstants.funnelEvents,
            data: {'events': batch},
            options: Options(
              sendTimeout: const Duration(seconds: 4),
              receiveTimeout: const Duration(seconds: 4),
              validateStatus: (c) => c != null && c < 500,
            ),
          );
        } catch (_) {
          // Re-queue a small slice; soft-fail.
          _queue.insertAll(0, batch.take(10));
          break;
        }
      }
    } finally {
      _busy = false;
    }
  }

  static String _newId() {
    final r = Random.secure();
    final bytes = List<int>.generate(16, (_) => r.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }
}

extension on String {
  String slice(int start, int end) =>
      length <= end ? this : substring(start, end);
}
