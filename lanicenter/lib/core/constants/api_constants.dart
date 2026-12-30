// File: lib/core/constants/api_constants.dart
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Secure storefront API — never embed org API keys (sk_…) in the app.
/// Hosts / URLs from bundled `.env.example` (public config; see that file).
/// Apps talk to the public HTTPS API only — no DB / filesystem paths.
class ApiConstants {
  ApiConstants._();

  static const String productionApiBase = 'https://api.lanicenter.com';

  /// Operator config on Supabase. The publishable key is public read-only.
  static const String _remoteConfigUrl =
      'https://znccrvkitfjlupwtalqz.supabase.co/rest/v1/app_remote_config?select=key,value';
  static const String _remoteConfigKey =
      'sb_publishable_HLB2te5v42JepLtWj55yxQ_D694Vx9y';

  static String? _remoteApi;
  static String? _remoteSite;
  static String? _remoteReleases;
  static List<String> _pool = const [];
  static Map<String, String> _sections = const {};
  static int _rotateMinutes = 30;

  static String? _sectionName(String path) {
    final raw = path.startsWith('http')
        ? (Uri.tryParse(path)?.path ?? path)
        : path;
    final parts = raw.split('/').where((part) => part.isNotEmpty).toList();
    if (parts.length < 2 || parts.first != 'api') return null;
    return _sections.containsKey(parts[1]) ? parts[1] : null;
  }

  /// One address for this call. A section pin wins. Otherwise the pool
  /// rotates on the operator's timer so sessions stay on one host for a while.
  /// Public builds stay on the homeserver API. Work builds (`LANI_SIDE=work`)
  /// follow the Supabase operator list.
  static bool get isWorkSide {
    const raw = String.fromEnvironment('LANI_SIDE');
    final value = raw.trim().toLowerCase();
    return value == 'work' || value == 'test';
  }

  static bool get hasLaunchOverride {
    const fromDefine = String.fromEnvironment('API_BASE');
    return fromDefine.trim().isNotEmpty;
  }

  static String originFor(String path) {
    if (!isWorkSide) return '';
    final pinned = _sections[_sectionName(path) ?? ''];
    if (pinned != null) return pinned;
    final pool = _pool.isNotEmpty
        ? _pool
        : (_remoteApi == null ? const <String>[] : <String>[_remoteApi!]);
    if (pool.isEmpty) return '';
    final minutes = _rotateMinutes.clamp(5, 1440);
    final bucket = DateTime.now().millisecondsSinceEpoch ~/ (minutes * 60000);
    return pool[bucket.abs() % pool.length];
  }

  static String? _httpsOrigin(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
    if (uri.userInfo.isNotEmpty) return null;
    return uri.origin;
  }

  static List<String> _urlList(String raw) {
    final decoded = _jsonValue(raw);
    final List<Object?> items;
    if (decoded is List) {
      items = decoded.cast<Object?>();
    } else {
      items = raw.split(RegExp(r'[\s,]+')).where((part) => part.isNotEmpty).toList();
    }
    final out = <String>[];
    for (final item in items) {
      final url = _httpsOrigin('$item');
      if (url != null && !out.contains(url) && out.length < 8) out.add(url);
    }
    return out;
  }

  static Map<String, String> _sectionMap(String raw) {
    final decoded = _jsonValue(raw);
    if (decoded is! Map) return const {};
    final out = <String, String>{};
    for (final entry in decoded.entries) {
      final key = '${entry.key}';
      if (!RegExp(r'^[a-z][a-z0-9]{1,23}$').hasMatch(key)) continue;
      final url = _httpsOrigin('${entry.value}');
      if (url != null && out.length < 12) out[key] = url;
    }
    return out;
  }

  static dynamic _jsonValue(String raw) {
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  /// Reads the operator addresses. A failure leaves the built-in hosts in place.
  static Future<void> loadRemoteConfig() async {
    if (!isWorkSide) return;
    try {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 4),
          headers: {
            'apikey': _remoteConfigKey,
            'Authorization': 'Bearer $_remoteConfigKey',
          },
        ),
      );
      final res = await dio.get<List<dynamic>>(_remoteConfigUrl);
      for (final row in res.data ?? const <dynamic>[]) {
        if (row is! Map) continue;
        final key = '${row['key']}';
        final raw = '${row['value']}';
        if (key == 'apiPool') {
          _pool = _urlList(raw);
          continue;
        }
        if (key == 'sections') {
          _sections = _sectionMap(raw);
          continue;
        }
        if (key == 'rotateMinutes') {
          final minutes = int.tryParse(raw);
          if (minutes != null) _rotateMinutes = minutes.clamp(5, 1440);
          continue;
        }
        final value = _httpsOrigin(raw);
        if (value == null) continue;
        switch (key) {
          case 'apiBase':
            _remoteApi = value;
          case 'siteBase':
            _remoteSite = value;
          case 'releasesHost':
            _remoteReleases = value;
        }
      }
    } catch (_) {}
  }

  static bool _isLoopbackOrLan(Uri uri) {
    final h = uri.host.toLowerCase();
    if (h == 'localhost' || h == '127.0.0.1' || h == '::1' || h == '0.0.0.0') {
      return true;
    }
    if (h.startsWith('10.') || h.startsWith('192.168.')) return true;
    return RegExp(r'^172\.(1[6-9]|2\d|3[0-1])\.').hasMatch(h);
  }

  static String get baseUrl {
    const fromDefine = String.fromEnvironment('API_BASE');
    if (fromDefine.trim().isNotEmpty) {
      return _checkedBase(fromDefine);
    }
    final remote = originFor('');
    if (remote.isNotEmpty) return remote;
    final fromEnv = (fromDefine.trim().isNotEmpty
            ? fromDefine
            : (dotenv.env['API_BASE'] ?? ''))
        .trim()
        .replaceAll(
      RegExp(r'/$'),
      '',
    );
    if (fromEnv.isEmpty) {
      // Prefer shipping a working production API over crashing cold starts
      // (dotenv not loaded, or empty API_BASE in `.env.example`).
      return productionApiBase;
    }
    return _checkedBase(fromEnv);
  }

  static String _checkedBase(String raw) {
    final fromEnv = raw.trim().replaceAll(RegExp(r'/$'), '');
    final uri = Uri.tryParse(fromEnv);
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty) {
      throw StateError(
        'API_BASE must be an http(s) API URL (got "$fromEnv"). '
        'Flutter apps must not use file paths or database URLs.',
      );
    }
    // Never ship LAN/loopback API hosts in release builds (common desktop misconfig).
    if (kReleaseMode && _isLoopbackOrLan(uri)) {
      return productionApiBase;
    }
    return fromEnv;
  }

  static const String storefront = '/api/storefront';
  /// Platform health (includes buyer/seller/admin published APK versions).
  static const String apiHealth = '/api/health';
  /// Storefront health (same buyer version fields; kept as fallback).
  static String get storefrontHealth => '$storefront/health';
  static String get storefrontSelfUpdateLink => '$storefront/self-update-link';
  /// @Deprecated Prefer [apiHealth] for update checks.
  static String get health => apiHealth;
  static String get telemetry => '$storefront/telemetry';
  /// Funnel ingest (Master Plan / Top-100 #1–4).
  static String get funnelEvents => '$storefront/events';

  /// Public store host (share links / web). Prefer APP_WEB_HOST.
  static String get appWebHost {
    final remote = _remoteSite;
    if (remote != null) return remote;
    final fromEnv = (dotenv.env['APP_WEB_HOST'] ?? '').trim().replaceAll(
      RegExp(r'/$'),
      '',
    );
    if (fromEnv.isNotEmpty) return fromEnv;
    return 'https://lanicenter.com';
  }

  /// Installer / updater host for APK + version JSON.
  static String get releasesHost {
    final remote = _remoteReleases;
    if (remote != null) return remote;
    final fromEnv = (dotenv.env['RELEASES_HOST'] ??
            dotenv.env['DOWNLOAD_HOST'] ??
            '')
        .trim()
        .replaceAll(RegExp(r'/$'), '');
    if (fromEnv.isNotEmpty) return fromEnv;
    return 'https://download.lanicenter.com';
  }
  static String get chrome => '$storefront/chrome';
  static String get discovery => '$storefront/discovery';
  static String get categories => '$storefront/categories';
  static String categoryAttributes(String id) =>
      '$storefront/categories/$id/attributes';
  static String get products => '$storefront/products';
  static String product(String id) => '$storefront/products/$id';
  static String productReviews(String id) => '$storefront/products/$id/reviews';
  static String get aiSearch => '$storefront/ai-search';
  static String get aiChat => '$storefront/ai-chat';
  static String get aiSpeech => '$storefront/ai-speech';
  static String get aiTranscribe => '$storefront/ai-transcribe';
  static String get opsTickets => '$storefront/ops/tickets';
  static String get opsDiagnose => '$storefront/ops/diagnose';
  static String get register => '$storefront/auth/register';
  static String get sendRegisterOtp => '$storefront/auth/send-register-otp';
  static String get completeRegisterPhone =>
      '$storefront/auth/complete-register-phone';
  static String get sendLoginOtp => '$storefront/auth/send-login-otp';
  static String get verifyLoginOtp => '$storefront/auth/verify-login-otp';
  static String get verifyLogin2fa => '$storefront/auth/2fa/verify';
  static String get totpSetup => '$storefront/auth/totp/setup';
  static String get totpConfirm => '$storefront/auth/totp/confirm';
  static String get totpDisable => '$storefront/auth/totp/disable';
  static String get login => '$storefront/auth/login';
  static String get googleLogin => '$storefront/auth/google';
  static String get cancelDeletion => '$storefront/auth/deletion/cancel';
  static String get refresh => '$storefront/auth/refresh';
  static String get logout => '$storefront/auth/logout';
  static String get forgotPassword => '$storefront/auth/forgot-password';
  static String get resetPassword => '$storefront/auth/reset-password';
  static String get me => '$storefront/auth/me';
  static String get sendProfilePhoneOtp => '$storefront/auth/send-phone-otp';
  static String get confirmProfilePhone => '$storefront/auth/confirm-phone';
  static String get cart => '$storefront/cart';
  static String get wishlist => '$storefront/wishlist';
  static String get wishlistToggle => '$storefront/wishlist/toggle';
  static String get checkout => '$storefront/checkout';
  static String get couponPreview => '$storefront/coupons/preview';
  static String get orders => '$storefront/orders';
  static String order(String id) => '$storefront/orders/$id';
  static String orderCancel(String id) => '$storefront/orders/$id/cancel';
  static String orderReturn(String id) => '$storefront/orders/$id/return';
  static String get insights => '$storefront/insights';
  static String get loyalty => '$storefront/loyalty';
  static String get loyaltyEarnPreview => '$storefront/loyalty/earn-preview';
  static String get liveSessions => '$storefront/live-sessions';
  static String get refurbishedEligibility =>
      '$storefront/refurbished/eligibility';
  static String get sampleRequest => '$storefront/sample-request';
  static String get priceAlerts => '$storefront/price-alerts';
  static String get compare => '$storefront/compare';
  static String get recoRail => '$storefront/reco-rail';
  static String get marketplaceImageSearch =>
      '$storefront/marketplace/image-search';
  static String get rfqs => '$storefront/rfqs';
  static String get paymentMethods => '$storefront/payment-methods';
  static String get qiMobileConfig => '$storefront/payments/qi/mobile-config';
  static String orderQiCharge(String id) => '$storefront/orders/$id/qi/charge';
  static String orderPaymentStatus(String id) =>
      '$storefront/orders/$id/payment-status';
  static String get addresses => '$storefront/addresses';
  static String address(String id) => '$storefront/addresses/$id';
  static String get sellerReviews => '$storefront/seller-reviews';
  static String get pushToken => '$storefront/push-token';
  static String get pushConfig => '$storefront/push-config';
  static String get monetization => '$storefront/monetization';
  static String get membershipPlus => '$storefront/membership/plus';
  static String get membershipPlusPurchases => '$storefront/membership/plus/purchases';
  static String membershipPlusPurchase(String id) =>
      '$storefront/membership/plus/purchases/$id';
  static String membershipPlusPurchaseRestore(String id) =>
      '$storefront/membership/plus/purchases/$id/restore';
  static String get shippingQuote => '$storefront/shipping-quote';
}
