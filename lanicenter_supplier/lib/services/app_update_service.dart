// File: lib/services/app_update_service.dart
import 'dart:io' show Platform;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:lanicenter_supplier/core/constants/api_constants.dart';
import 'package:lanicenter_supplier/core/network/api_client.dart';
import 'package:lanicenter_supplier/services/app_version_resolver.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum SellerUpdateSeverity { none, soft, force }

class SellerUpdateCheck {
  const SellerUpdateCheck({
    required this.severity,
    this.downloadUrl,
    this.minVersion,
    this.currentVersion,
    this.liveVersion,
  });

  final SellerUpdateSeverity severity;
  final String? downloadUrl;
  final String? minVersion;
  final String? currentVersion;
  final String? liveVersion;

  /// Backward-compatible alias used by older dialogs.
  String? get apkUrl => downloadUrl;
}

class AppUpdateService {
  AppUpdateService(this._api);

  final ApiClient _api;
  static const _softDismissKey = 'lani_seller_soft_update_dismissed_for';
  static const versionFallback = ApiConstants.appVersion;

  static int compareVersions(String a, String b) {
    final pa = _parts(a);
    final pb = _parts(b);
    final n = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < n; i++) {
      final av = i < pa.length ? pa[i] : 0;
      final bv = i < pb.length ? pb[i] : 0;
      if (av != bv) return av.compareTo(bv);
    }
    return 0;
  }

  static List<int> _parts(String v) {
    final cleaned = v.trim().replaceAll(RegExp(r'[^0-9.+]'), '');
    final bits = cleaned.split(RegExp(r'[.+]'));
    return bits
        .where((e) => e.isNotEmpty)
        .map((e) => int.tryParse(e) ?? 0)
        .toList();
  }

  static String? _newerOf(String a, String b) {
    final aa = a.trim();
    final bb = b.trim();
    if (aa.isEmpty) return bb.isEmpty ? null : bb;
    if (bb.isEmpty) return aa;
    return compareVersions(aa, bb) >= 0 ? aa : bb;
  }

  /// Public download hosts: download.* + *.lanicenter.com.
  static String? sanitizePublicDownloadUrl(String? raw) {
    final url = (raw ?? '').trim();
    if (url.isEmpty) return null;
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
    final host = uri.host.toLowerCase();
    if (host == 'localhost' ||
        host.endsWith('.localhost') ||
        host == '127.0.0.1' ||
        host.startsWith('10.') ||
        host.startsWith('192.168.') ||
        RegExp(r'^172\.(1[6-9]|2\d|3[0-1])\.').hasMatch(host)) {
      return null;
    }
    const allowedExact = {
      'lanicenter.com',
      'www.lanicenter.com',
      'download.lanicenter.com',
      'api.lanicenter.com',
    };
    if (allowedExact.contains(host) || host.endsWith('.lanicenter.com')) {
      return uri.toString();
    }
    return null;
  }

  static String? pickPlatformDownload(Map<String, dynamic> data) {
    final downloads = data['downloads'];
    Map<String, dynamic>? seller;
    if (downloads is Map && downloads['seller'] is Map) {
      seller = Map<String, dynamic>.from(downloads['seller'] as Map);
    }
    String? from(String key, [String? legacy]) {
      final v = seller?[key]?.toString() ?? data[legacy ?? '']?.toString();
      return sanitizePublicDownloadUrl(v);
    }

    if (!kIsWeb && Platform.isAndroid) {
      return from('android', 'sellerApkDownloadUrl');
    }
    if (!kIsWeb && Platform.isWindows) {
      return from('windows', 'sellerWindowsDownloadUrl') ??
          from('android', 'sellerApkDownloadUrl');
    }
    if (!kIsWeb && Platform.isLinux) {
      return from('linux', 'sellerLinuxDownloadUrl') ??
          from('android', 'sellerApkDownloadUrl');
    }
    if (!kIsWeb && Platform.isMacOS) {
      return from('macos', 'sellerMacosDownloadUrl');
    }
    return from('android', 'sellerApkDownloadUrl');
  }

  Future<SellerUpdateCheck> check({bool ignoreSoftDismiss = false}) async {
    final current = await AppVersionResolver.resolve(
      fallback: versionFallback,
    );
    try {
      final remote = await _fetchRemote();
      if (remote == null) {
        return SellerUpdateCheck(
          severity: SellerUpdateSeverity.none,
          currentVersion: current,
        );
      }

      final min = remote.minAppVersion;
      final soft = remote.softTarget;
      final live = remote.publishedVersion.isNotEmpty
          ? remote.publishedVersion
          : (soft.isNotEmpty ? soft : min);
      final store = remote.downloadUrl;

      if (min.isNotEmpty && compareVersions(current, min) < 0) {
        return SellerUpdateCheck(
          severity: SellerUpdateSeverity.force,
          downloadUrl: store,
          minVersion: min,
          currentVersion: current,
          liveVersion: live.isNotEmpty ? live : min,
        );
      }
      if (soft.isNotEmpty && compareVersions(current, soft) < 0) {
        if (!ignoreSoftDismiss) {
          final prefs = await SharedPreferences.getInstance();
          if (prefs.getString(_softDismissKey) == soft) {
            return SellerUpdateCheck(
              severity: SellerUpdateSeverity.none,
              downloadUrl: store,
              currentVersion: current,
              liveVersion: live.isNotEmpty ? live : soft,
            );
          }
        }
        return SellerUpdateCheck(
          severity: SellerUpdateSeverity.soft,
          downloadUrl: store,
          minVersion: soft,
          currentVersion: current,
          liveVersion: live.isNotEmpty ? live : soft,
        );
      }
      return SellerUpdateCheck(
        severity: SellerUpdateSeverity.none,
        downloadUrl: store,
        currentVersion: current,
        liveVersion: live.isNotEmpty ? live : current,
      );
    } catch (_) {
      return SellerUpdateCheck(
        severity: SellerUpdateSeverity.none,
        currentVersion: current,
      );
    }
  }

  Future<_RemoteVersion?> _fetchRemote() async {
    return await _tryApiHealth() ?? await _tryPublishedJson();
  }

  Future<_RemoteVersion?> _tryApiHealth() async {
    try {
      final res = await _api.dio.get(
        ApiConstants.health,
        options: Options(
          sendTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 6),
        ),
      );
      final data = _asMap(res.data);
      if (data.isEmpty) return null;
      final desktop = !kIsWeb &&
          (Platform.isWindows || Platform.isLinux || Platform.isMacOS);
      final published = (desktop
                  ? data['sellerDesktopPublishedVersion']
                  : data['sellerApkPublishedVersion'])
              ?.toString()
              .trim() ??
          data['sellerPublishedAppVersion']?.toString().trim() ??
          '';
      final softRaw = desktop
          ? (data['sellerDesktopSoftMinAppVersion']?.toString().trim() ??
              data['sellerSoftMinAppVersion']?.toString().trim() ??
              '')
          : (data['sellerApkSoftMinAppVersion']?.toString().trim() ??
              data['sellerSoftMinAppVersion']?.toString().trim() ??
              '');
      final softMerged = _newerOf(softRaw, published) ?? '';
      final softClamped = (published.isNotEmpty &&
              softMerged.isNotEmpty &&
              compareVersions(softMerged, published) > 0)
          ? published
          : softMerged;
      final minRaw = desktop
          ? (data['sellerDesktopMinAppVersion']?.toString().trim() ??
              data['sellerMinAppVersion']?.toString().trim() ??
              '')
          : (data['sellerApkMinAppVersion']?.toString().trim() ??
              data['sellerMinAppVersion']?.toString().trim() ??
              '');
      return _RemoteVersion(
        minAppVersion: minRaw,
        softTarget: softClamped,
        publishedVersion: published,
        downloadUrl: pickPlatformDownload(data),
      );
    } catch (_) {
      return null;
    }
  }

  /// Static manifests under download host (seller/releases or legacy /releases).
  Future<_RemoteVersion?> _tryPublishedJson() async {
    final base = ApiConstants.releasesHost;
    if (base.isEmpty) return null;
    final urls = <String>[];
    if (!kIsWeb &&
        (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      urls.add('$base/seller/releases/desktop-version.json');
      urls.add('$base/releases/desktop-version.json');
    }
    urls.add('$base/seller/releases/apk-version.json');
    urls.add('$base/releases/apk-version.json');
    for (final url in urls) {
      final remote = await _fetchVersionJson(url, base);
      if (remote != null) return remote;
    }
    return null;
  }

  Future<_RemoteVersion?> _fetchVersionJson(String url, String base) async {
    try {
      final dio = Dio(
        BaseOptions(
          headers: const {
            'Accept': 'application/json',
            'X-Client': 'lanicenter-supplier-flutter',
          },
          sendTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 6),
        ),
      );
      final res = await dio.get(url);
      final data = _asMap(res.data);
      final version = data['version']?.toString().trim() ?? '';
      if (version.isEmpty) return null;
      final force = data['forceUpdate'] == true;
      final download = _downloadFromManifest(data, base);
      return _RemoteVersion(
        minAppVersion: force ? version : '',
        softTarget: force ? '' : version,
        publishedVersion: version,
        downloadUrl: download,
      );
    } catch (_) {
      return null;
    }
  }

  static String? _downloadFromManifest(Map<String, dynamic> data, String base) {
    // Ops binaries require SSO mint — never use gated /download/* as an APK URL.
    return null;
  }

  static Map<String, dynamic> _asMap(dynamic raw) {
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return <String, dynamic>{};
  }

  Future<void> dismissSoft(String? forVersion) async {
    if (forVersion == null || forVersion.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_softDismissKey, forVersion);
  }

  static String _selfUpdateArtifact() {
    if (!kIsWeb && Platform.isWindows) return 'windows';
    if (!kIsWeb && Platform.isLinux) return 'linux';
    if (!kIsWeb && Platform.isMacOS) return 'macos';
    return 'android';
  }

  /// Mint a short-lived `/dl/...` SSO URL (works in browser without login).
  /// Never falls back to gated `/download/apk` — that returns HTML login pages.
  Future<String?> mintSelfUpdateUrl({String? fallback}) async {
    try {
      final res = await _api.dio.post(
        ApiConstants.authSelfUpdateLink,
        data: {'artifact': _selfUpdateArtifact()},
        options: Options(
          sendTimeout: const Duration(seconds: 12),
          receiveTimeout: const Duration(seconds: 12),
        ),
      );
      final data = _asMap(res.data);
      final url = sanitizePublicDownloadUrl(data['url']?.toString());
      if (url != null && url.isNotEmpty) return url;
    } catch (_) {
      /* fall through */
    }
    final fb = sanitizePublicDownloadUrl(fallback) ?? fallback?.trim();
    if (fb == null || fb.isEmpty) return null;
    final lower = fb.toLowerCase();
    if (lower.contains('/download/apk') ||
        lower.contains('/download/windows') ||
        lower.contains('/download/linux') ||
        lower.contains('/download/macos')) {
      return null;
    }
    if (lower.contains('/dl/') || lower.contains('/go/')) return fb;
    return null;
  }
}

class _RemoteVersion {
  const _RemoteVersion({
    required this.minAppVersion,
    required this.softTarget,
    required this.publishedVersion,
    required this.downloadUrl,
  });

  final String minAppVersion;
  final String softTarget;
  final String publishedVersion;
  final String? downloadUrl;
}
