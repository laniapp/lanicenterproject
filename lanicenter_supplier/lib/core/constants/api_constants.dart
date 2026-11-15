import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Seller-staff API â€” never embed org API keys (sk_â€¦) in the app.
/// Apps talk to the public HTTPS API only â€” no DB / filesystem paths.
class ApiConstants {
  ApiConstants._();

  /// Shown in User-Agent for session device labels. Keep in sync with pubspec.
  static const String appVersion = '1.0.47+52';

  static const String productionApiBase = 'https://api.lanicenter.com';

  static const String _remoteConfigUrl =
      'https://znccrvkitfjlupwtalqz.supabase.co/rest/v1/app_remote_config?select=key,value';
  static const String _remoteConfigKey =
      'sb_publishable_HLB2te5v42JepLtWj55yxQ_D694Vx9y';

  static String? _remoteApi;
  static String? _remoteReleases;
  static List<String> _pool = const [];
  static Map<String, String> _sections = const {};
  static int _rotateMinutes = 30;

  static String? _httpsOrigin(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
    if (uri.userInfo.isNotEmpty) return null;
    return uri.origin;
  }

  static String? _sectionName(String path) {
    final raw = path.startsWith('http') ? (Uri.tryParse(path)?.path ?? path) : path;
    final parts = raw.split('/').where((part) => part.isNotEmpty).toList();
    if (parts.length < 2 || parts.first != 'api') return null;
    return _sections.containsKey(parts[1]) ? parts[1] : null;
  }

  /// Public builds stay on the homeserver API. Work builds follow Supabase.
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
          case 'releasesHost':
            _remoteReleases = value;
        }
      }
    } catch (_) {}
  }

  static List<String> _urlList(String raw) {
    dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      decoded = null;
    }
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
    dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      decoded = null;
    }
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

  /// Public installer host for APK / version JSON (no trailing slash).
  /// Prefer [RELEASES_HOST] / [DOWNLOAD_HOST]; falls back to download.lanicenter.com.
  static String get releasesHost {
    final remote = _remoteReleases;
    if (remote != null) return remote;
    final fromEnv = (dotenv.env['RELEASES_HOST'] ??
            dotenv.env['DOWNLOAD_HOST'] ??
            dotenv.env['SELLERS_WEB_HOST'] ??
            '')
        .trim()
        .replaceAll(RegExp(r'/$'), '');
    if (fromEnv.isNotEmpty) return fromEnv;
    return 'https://download.lanicenter.com';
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
    // Debug USB / CI override: flutter run --dart-define=API_BASE=http://127.0.0.1:3010
    // (use with `adb reverse tcp:3010 tcp:3010` when LAN :3010 is firewalled).
    const fromDefine = String.fromEnvironment('API_BASE');
    final fromEnv = (fromDefine.trim().isNotEmpty
            ? fromDefine
            : (originFor('').isNotEmpty ? originFor('') : (dotenv.env['API_BASE'] ?? '')))
        .trim()
        .replaceAll(
      RegExp(r'/$'),
      '',
    );
    if (fromEnv.isEmpty) {
      throw StateError(
        'API_BASE missing. Create a `.env` in the project root (see .env.example).',
      );
    }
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

  static const String health = '/api/health';
  static const String authLogin = '/api/auth/login-pass';
  static const String authSendOtp = '/api/auth/send-otp';
  static const String authVerifyOtp = '/api/auth/verify-otp';
  static const String authPhoneVerifyComplete = '/api/auth/phone-verify/complete';
  static const String authVerify2fa = '/api/auth/2fa/verify';
  static const String authDeviceVerify = '/api/auth/device/verify';
  static const String authDeviceResend = '/api/auth/device/resend';
  static const String authMe = '/api/auth/me';
  static const String authSwitchStore = '/api/auth/stores/switch';
  static const String authSelfUpdateLink = '/api/auth/self-update-link';
  static const String authLogout = '/api/auth/logout';
  static const String authUpdateAccount = '/api/auth/update-account';
  static const String authChangePassword = '/api/auth/change-password';
  static const String authTotpSetup = '/api/auth/totp/setup';
  static const String authTotpConfirm = '/api/auth/totp/confirm';
  static const String authTotpDisable = '/api/auth/totp/disable';
  static const String authRequestPhoneChange = '/api/auth/request-phone-change';
  static const String authRequestStaffPhoneVerify =
      '/api/auth/request-staff-phone-verify';
  static const String authSessions = '/api/auth/sessions';
  static const String authRevokeOtherSessions = '/api/auth/revoke-other-sessions';
  static const String authPasskeys = '/api/auth/passkeys';
  static String authPasskey(String id) => '/api/auth/passkeys/$id';
  static const String authPasskeyRegisterOptions =
      '/api/auth/passkey/register/options';
  static const String authPasskeyRegisterVerify =
      '/api/auth/passkey/register/verify';
  static const String authPasskeyLoginOptions =
      '/api/auth/passkey/login/options';
  static const String authPasskeyLoginVerify =
      '/api/auth/passkey/login/verify';
  static const String authPushToken = '/api/auth/push-token';
  static const String authPushConfig = '/api/auth/push-config';
  static const String authNotifPrefs = '/api/auth/notif-prefs';

  static const String dashboard = '/api/dashboard';
  static const String live = '/api/live';
  static const String products = '/api/products';
  static const String colors = '/api/colors';
  static const String productsLowStock = '/api/products/low-stock';
  static String product(String id) => '/api/products/$id';
  static String productVisibility(String id) => '/api/products/$id/visibility';
  static String productVideo(String id) => '/api/products/$id/video';
  static const String categories = '/api/categories';
  static String category(String id) => '/api/categories/$id';
  static const String categoriesSeedStandard = '/api/categories/seed-standard';
  static String categoryAttributes(String id) =>
      '/api/categories/$id/attributes';
  static String categoryAttribute(String id, String attrId) =>
      '/api/categories/$id/attributes/$attrId';
  static const String orders = '/api/orders';
  static String order(String id) => '/api/orders/$id';
  static String orderStatus(String id) => '/api/orders/$id/status';
  static String orderMessages(String id) => '/api/orders/$id/messages';
  static const String admins = '/api/admins';
  static String admin(String id) => '/api/admins/$id';
  static String adminStatus(String id) => '/api/admins/$id/status';
  static const String roles = '/api/roles';
  static String role(String id) => '/api/roles/$id';
  static const String permissionSuggestions = '/api/permissions/suggestions';
  static const String coupons = '/api/coupons';
  static String coupon(String id) => '/api/coupons/$id';
  static const String settings = '/api/settings';
  static const String exchangeRate = '/api/exchange-rate';
  static const String aiTranslateCopy = '/api/admin/ai/translate-copy';
  static const String aiEnhanceProductImage =
      '/api/admin/ai/enhance-product-image';
  static const String opsTickets = '/api/admin/ops/tickets';
  static const String opsDiagnose = '/api/admin/ops/diagnose';

  static const String notifications = '/api/notifications';
  static const String notificationsUnread = '/api/notifications/unread-count';
  static String notificationRead(String id) => '/api/notifications/$id/read';
  static const String notificationsReadAll = '/api/notifications/read-all';
  static const String notificationsClear = '/api/notifications/clear';

  static const String reportsSales = '/api/reports/sales';
  static const String reportsTopProducts = '/api/reports/top-products';
  static const String reportsStatus = '/api/reports/status-breakdown';
  static const String reportsInsights = '/api/reports/product-insights';
  static const String reportsToday = '/api/reports/today';

  static const String earningsSummary = '/api/earnings/summary';
  static const String earningsLedger = '/api/earnings/ledger';
  static const String earningsSettlements = '/api/earnings/settlements';

  static const String sellerReviews = '/api/seller-reviews';
  static const String auditLogs = '/api/audit-logs';

  static const String sellerKyc = '/api/seller/kyc';
  static const String sellerKycProfile = '/api/seller/kyc/profile';
  static const String sellerKycDocuments = '/api/seller/kyc/documents';
  static const String sellerKycTerms = '/api/seller/kyc/terms';
  static const String sellerKycSubmit = '/api/seller/kyc/submit';

  static const String sellerPromotionsCatalog = '/api/seller/promotions/catalog';
  static const String sellerPromotions = '/api/seller/promotions';
  static const String sellerPromotionsQuote = '/api/seller/promotions/quote';
  static const String sellerPromotionsPurchase =
      '/api/seller/promotions/purchase';
  static const String sellerPromotionsBadge = '/api/seller/promotions/badge';
  static String sellerPromotionPurchase(String id) =>
      '/api/seller/promotions/purchases/$id';
  static String sellerPromotionQiCharge(String id) =>
      '/api/seller/promotions/purchases/$id/qi/charge';
}
