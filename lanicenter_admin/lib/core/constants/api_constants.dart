import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Platform Operator API â€” marketplace admin only (`/api/platform/*`).
/// Apps talk to the public HTTPS API only â€” no DB / filesystem paths.
class ApiConstants {
  ApiConstants._();

  /// Shown in User-Agent / update checks. Keep in sync with pubspec.
  static const String appVersion = '1.0.44+49';

  static const String health = '/api/health';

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
            dotenv.env['STAFF_WEB_HOST'] ??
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
    // Debug override: flutter run --dart-define=API_BASE=https://api.lanicenter.com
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

  static const String platformLogin = '/api/platform/login';
  static const String platformLogout = '/api/platform/logout';
  static const String platformMe = '/api/platform/me';
  static const String platformChangePassword = '/api/platform/change-password';
  static const String platformSendLoginOtp = '/api/platform/auth/send-login-otp';
  static const String platformVerifyLoginOtp =
      '/api/platform/auth/verify-login-otp';
  static const String platformVerifyLoginMfa =
      '/api/platform/auth/verify-login-mfa';
  static const String platformSendSignupOtp =
      '/api/platform/auth/send-signup-otp';
  static const String phoneVerifyComplete = '/api/auth/phone-verify/complete';
  static const String platformDashboard = '/api/platform/dashboard';
  static const String platformSearch = '/api/platform/search';
  static const String platformAuditLogs = '/api/platform/audit-logs';
  static const String platformOrganizations = '/api/platform/organizations';
  static String platformOrganization(String id) =>
      '/api/platform/organizations/$id';
  static String platformOrganizationActive(String id) =>
      '/api/platform/organizations/$id/active';
  static String platformOrganizationOwners(String id) =>
      '/api/platform/organizations/$id/owners';
  static String platformOrganizationFinance(String id) =>
      '/api/platform/organizations/$id/finance';
  static const String platformFinanceSummary = '/api/platform/finance/summary';
  static const String platformBank = '/api/platform/bank';
  static const String platformBankAdjust = '/api/platform/bank/adjust';
  static const String platformSettlements = '/api/platform/settlements';
  static String platformSettlementRelease(String id) =>
      '/api/platform/settlements/$id/release';
  static const String platformPayouts = '/api/platform/payouts';
  static String platformPayoutMarkPaid(String id) =>
      '/api/platform/payouts/$id/mark-paid';
  static const String platformOwners = '/api/platform/owners';
  static String platformOwner(String id) => '/api/platform/owners/$id';
  static String platformOwnerActive(String id) =>
      '/api/platform/owners/$id/active';
  static String platformOwnerResetPassword(String id) =>
      '/api/platform/owners/$id/reset-password';

  static const String platformCategories = '/api/platform/categories';
  static const String platformCategoriesSeedStandard =
      '/api/platform/categories/seed-standard';
  static const String platformCategoriesTranslate =
      '/api/platform/categories/translate';
  static String platformCategory(String id) =>
      '/api/platform/categories/$id';
  static String platformCategoryAttributes(String id) =>
      '/api/platform/categories/$id/attributes';
  static String platformCategoryAttribute(String id, String attrId) =>
      '/api/platform/categories/$id/attributes/$attrId';

  static const String platformSupplierApplications =
      '/api/platform/supplier-applications';
  static const String platformKycSellers = '/api/platform/kyc/sellers';
  static String platformKycSeller(String id) => '/api/platform/kyc/sellers/$id';
  static String platformKycDocumentFile(String sellerId, String docId) =>
      '/api/platform/kyc/sellers/$sellerId/documents/$docId/file';
  static String platformKycApprove(String id) =>
      '/api/platform/kyc/sellers/$id/approve';
  static String platformKycReject(String id) =>
      '/api/platform/kyc/sellers/$id/reject';
  static String platformKycSuspend(String id) =>
      '/api/platform/kyc/sellers/$id/suspend';

  static String platformSupplierApplication(String id) =>
      '/api/platform/supplier-applications/$id';

  static const String platformSecurityAudit = '/api/platform/security-audit';
  static const String platformSecurityUrl = '/api/platform/security-audit/url';
  static const String platformSecuritySelf = '/api/platform/security-audit/self';
  static const String platformSecurityTargets =
      '/api/platform/security-audit/targets';
  static const String platformSecuritySchedule =
      '/api/platform/security-audit/schedule';
  static const String platformSecurityHistory =
      '/api/platform/security-audit/history';
  static String platformSecurityJob(String id) =>
      '/api/platform/security-audit/jobs/$id';
  static String platformSecurityScan(String id) =>
      '/api/platform/security-audit/$id';
  static String platformSecurityRescan(String id) =>
      '/api/platform/security-audit/$id/rescan';

  static const String platformOrders = '/api/platform/orders';
  static String platformOrder(String id) => '/api/platform/orders/$id';
  static String platformOrderAction(String id) =>
      '/api/platform/orders/$id/action';
  static const String platformPeople = '/api/platform/people';
  static const String platformPeopleNotify = '/api/platform/people/notify';
  static const String platformPeopleDeviceBan = '/api/platform/people/device-ban';
  static const String platformPeopleProfile = '/api/platform/people/profile';
  static String platformOrderNotReceived(String id) =>
      '/api/platform/orders/$id/not-received';
  static const String platformBuyers = '/api/platform/buyers';
  static String platformBuyer(String id) => '/api/platform/buyers/$id';
  static String platformBuyerActive(String id) =>
      '/api/platform/buyers/$id/active';
  static const String platformQueues = '/api/platform/queues';
  static const String platformHealthOps = '/api/platform/health-ops';
  static const String platformInquiries = '/api/platform/inquiries';
  static const String platformProducts = '/api/platform/products';
  static String platformProductHide(String id) =>
      '/api/platform/products/$id/hide';
  static const String platformDropshipProducts =
      '/api/platform/dropship/products';
  static String platformDropshipProduct(String id) =>
      '/api/platform/dropship/products/$id';
  static const String platformDropshipImport = '/api/platform/dropship/import';
  static const String platformDropshipImportAi =
      '/api/platform/dropship/import-ai';
  static const String platformDropshipExplore = '/api/platform/dropship/explore';
  static const String platformDropshipAddFromUrl =
      '/api/platform/dropship/add-from-url';
  static const String platformDropshipJobs = '/api/platform/dropship/jobs';
  static String platformDropshipJobRetry(String id) =>
      '/api/platform/dropship/jobs/$id/retry';
  static const String platformDropshipProcess =
      '/api/platform/dropship/process';
  static const String platformDropshipRepairTitlesBulk =
      '/api/platform/dropship/repair-titles-bulk';
  static const String platformSettings = '/api/platform/settings';
  static const String platformRemoteConfig = '/api/platform/remote-config';
  static const String platformLedger = '/api/platform/ledger';
  static const String platformSettlementsBulkRelease =
      '/api/platform/settlements/bulk-release';
  static String platformSupplierApplicationProvision(String id) =>
      '/api/platform/supplier-applications/$id/provision';
  static String platformSupplierFlags(String id) =>
      '/api/platform/suppliers/$id/flags';
  static const String platformFeatureFlags =
      '/api/platform/marketplace/feature-flags';
  static const String platformAuditExport = '/api/platform/audit-logs/export';
  static const String platformTotpSetup = '/api/platform/totp/setup';
  static const String platformTotpConfirm = '/api/platform/totp/confirm';
  static const String platformTotpDisable = '/api/platform/totp/disable';
  static String platformOrganizationRisk(String id) =>
      '/api/platform/organizations/$id/risk';
  static String platformOrganizationOpsSummary(String id) =>
      '/api/platform/organizations/$id/ops-summary';
  static String platformOrganizationStoreSettings(String id) =>
      '/api/platform/organizations/$id/store-settings';
  static String platformOrganizationTenantAudit(String id) =>
      '/api/platform/organizations/$id/tenant-audit';

  static const String platformMonetizationSettings =
      '/api/platform/monetization/settings';
  static const String platformMonetizationPromotions =
      '/api/platform/monetization/promotions';
  static const String platformMonetizationMemberships =
      '/api/platform/monetization/memberships';
  static const String platformCoupons = '/api/platform/coupons';
  static const String platformSupportDeskInvites =
      '/api/platform/support-desk/invites';
  static String platformSupportDeskInviteRevoke(String id) =>
      '/api/platform/support-desk/invites/$id/revoke';
  static const String platformInstallInvites = '/api/platform/install-invites';
  static const String platformPushToken = '/api/platform/push-token';
  static const String platformSelfUpdateLink = '/api/platform/self-update-link';
  static String platformInstallInviteRevoke(String id) =>
      '/api/platform/install-invites/$id/revoke';

  static const String platformServicesEvents = '/api/platform/services/events';
  static const String platformServicesOtpResend =
      '/api/platform/services/otp/resend';
  static const String platformServicesAbuseReset =
      '/api/platform/services/abuse/reset';
  static const String platformOpsTickets = '/api/platform/ops-tickets';
  static String platformOpsTicket(String id) =>
      '/api/platform/ops-tickets/$id';
}
