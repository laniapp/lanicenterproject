// File: lib/services/force_update_service.dart
import 'dart:io' show Platform;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:lanicenter/core/constants/api_constants.dart';
import 'package:lanicenter/core/constants/app_info.dart';
import 'package:lanicenter/core/network/api_client.dart';
import 'package:lanicenter/services/app_version_resolver.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum UpdateSeverity { none, soft, force }

class UpdateCheckResult {
  const UpdateCheckResult({
    required this.severity,
    this.storeUrl,
    this.minVersion,
    this.currentVersion,
    this.liveVersion,
  });

  final UpdateSeverity severity;
  final String? storeUrl;
  final String? minVersion;
  final String? currentVersion;
  final String? liveVersion;
}

class ForceUpdateService {
  ForceUpdateService(this._api);

  final ApiClient _api;
  static const _softDismissKey = 'lani_soft_update_dismissed_for';

  /// Compare `1.2.3+4` style versions. Returns negative if a < b.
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

  /// Live check against API (+ static `app-version.json` fallback).
  Future<UpdateCheckResult> check({bool ignoreSoftDismiss = false}) async {
    final current = await AppVersionResolver.resolve(
      fallback: AppInfo.version,
    );
    try {
      final remote = await _fetchRemote();
      if (remote == null) {
        return UpdateCheckResult(
          severity: UpdateSeverity.none,
          currentVersion: current,
        );
      }

      final min = remote.minAppVersion;
      final soft = remote.softTarget;
      final live = remote.publishedVersion.isNotEmpty
          ? remote.publishedVersion
          : (soft.isNotEmpty ? soft : min);
      final store = remote.apkDownloadUrl;

      if (min.isNotEmpty && compareVersions(current, min) < 0) {
        return UpdateCheckResult(
          severity: UpdateSeverity.force,
          storeUrl: store,
          minVersion: min,
          currentVersion: current,
          liveVersion: live.isNotEmpty ? live : min,
        );
      }
      if (soft.isNotEmpty && compareVersions(current, soft) < 0) {
        if (!ignoreSoftDismiss) {
          final prefs = await SharedPreferences.getInstance();
          if (prefs.getString(_softDismissKey) == soft) {
            return UpdateCheckResult(
              severity: UpdateSeverity.none,
              storeUrl: store,
              currentVersion: current,
              liveVersion: live.isNotEmpty ? live : soft,
            );
          }
        }
        return UpdateCheckResult(
          severity: UpdateSeverity.soft,
          storeUrl: store,
          minVersion: soft,
          currentVersion: current,
          liveVersion: live.isNotEmpty ? live : soft,
        );
      }
      return UpdateCheckResult(
        severity: UpdateSeverity.none,
        storeUrl: store,
        currentVersion: current,
        liveVersion: live.isNotEmpty ? live : current,
      );
    } catch (_) {
      return UpdateCheckResult(
        severity: UpdateSeverity.none,
        currentVersion: current,
      );
    }
  }

  Future<_RemoteVersion?> _fetchRemote() async {
    final fromApi = await _tryApiHealth() ?? await _tryStorefrontHealth();
    if (fromApi != null) return fromApi;
    return _tryPublishedJson();
  }

  Future<_RemoteVersion?> _tryApiHealth() async {
    try {
      final res = await _api.dio.get(
        ApiConstants.apiHealth,
        options: Options(
          sendTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 6),
        ),
      );
      final data = _asMap(res.data);
      if (data.isEmpty) return null;
      final published = data['publishedAppVersion']?.toString().trim() ?? '';
      final softRaw = data['softMinAppVersion']?.toString().trim() ?? '';
      // Never soft-nudge above the APK we actually host (prevents update loops).
      final softMerged = _newerOf(softRaw, published) ?? '';
      final softClamped = (published.isNotEmpty &&
              softMerged.isNotEmpty &&
              compareVersions(softMerged, published) > 0)
          ? published
          : softMerged;
      return _RemoteVersion(
        minAppVersion: data['minAppVersion']?.toString().trim() ?? '',
        softTarget: softClamped,
        publishedVersion: published,
        apkDownloadUrl: _pickPlatformDownload(data),
      );
    } catch (_) {
      return null;
    }
  }

  Future<_RemoteVersion?> _tryStorefrontHealth() async {
    try {
      final res = await _api.dio.get(
        ApiConstants.storefrontHealth,
        options: Options(
          sendTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 6),
        ),
      );
      final data = _asMap(res.data);
      if (data.isEmpty) return null;
      final published = data['publishedAppVersion']?.toString().trim() ?? '';
      final softRaw = data['softMinAppVersion']?.toString().trim() ?? '';
      // Never soft-nudge above the APK we actually host (prevents update loops).
      final softMerged = _newerOf(softRaw, published) ?? '';
      final softClamped = (published.isNotEmpty &&
              softMerged.isNotEmpty &&
              compareVersions(softMerged, published) > 0)
          ? published
          : softMerged;
      return _RemoteVersion(
        minAppVersion: data['minAppVersion']?.toString().trim() ?? '',
        softTarget: softClamped,
        publishedVersion: published,
        apkDownloadUrl: _pickPlatformDownload(data),
      );
    } catch (_) {
      return null;
    }
  }

  /// Static file written by `scripts/publish-apk.sh` — works even if API is down.
  Future<_RemoteVersion?> _tryPublishedJson() async {
    final bases = <String>{
      ApiConstants.releasesHost,
      ApiConstants.appWebHost,
    }.where((b) => b.trim().isNotEmpty).toList();
    for (final base in bases) {
      try {
        final dio = Dio(
          BaseOptions(
            headers: const {
              'Accept': 'application/json',
              'X-Client': 'lanicenter-flutter',
            },
            sendTimeout: const Duration(seconds: 6),
            receiveTimeout: const Duration(seconds: 6),
          ),
        );
        final res = await dio.get('$base/releases/app-version.json');
        final data = _asMap(res.data);
        final version = data['version']?.toString().trim() ?? '';
        if (version.isEmpty) continue;
        final force = data['forceUpdate'] == true;
        final file = data['file']?.toString().trim() ?? '';
        final apkUrl = sanitizePublicDownloadUrl(
          file.isNotEmpty
              ? '$base/releases/$file'
              : '$base/download/apk?app=buyer',
        );
        return _RemoteVersion(
          minAppVersion: force ? version : '',
          softTarget: force ? '' : version,
          publishedVersion: version,
          apkDownloadUrl: apkUrl,
        );
      } catch (_) {
        continue;
      }
    }
    return null;
  }

  static Map<String, dynamic> _asMap(dynamic raw) {
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return <String, dynamic>{};
  }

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
    if (!host.endsWith('lanicenter.com')) return null;
    return uri.toString();
  }

  static String? _pickPlatformDownload(Map<String, dynamic> data) {
    final downloads = data['downloads'];
    Map<String, dynamic>? buyer;
    if (downloads is Map && downloads['buyer'] is Map) {
      buyer = Map<String, dynamic>.from(downloads['buyer'] as Map);
    }
    String? from(String key, [String? legacyA, String? legacyB]) {
      final v = buyer?[key]?.toString() ??
          data[legacyA ?? '']?.toString() ??
          data[legacyB ?? '']?.toString();
      return sanitizePublicDownloadUrl(v);
    }

    if (!kIsWeb && Platform.isAndroid) {
      return from('android', 'apkDownloadUrl', 'playStoreUrl');
    }
    if (!kIsWeb && Platform.isWindows) {
      return from('windows', 'windowsDownloadUrl') ??
          from('android', 'apkDownloadUrl', 'playStoreUrl');
    }
    if (!kIsWeb && Platform.isLinux) {
      return from('linux', 'linuxDownloadUrl') ??
          from('android', 'apkDownloadUrl', 'playStoreUrl');
    }
    return from('android', 'apkDownloadUrl', 'playStoreUrl');
  }

  static String? _newerOf(String a, String b) {
    final aa = a.trim();
    final bb = b.trim();
    if (aa.isEmpty) return bb.isEmpty ? null : bb;
    if (bb.isEmpty) return aa;
    return compareVersions(aa, bb) >= 0 ? aa : bb;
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

  /// Mint a short-lived `/dl/...` SSO URL for in-app / browser install.
  Future<String?> mintSelfUpdateUrl({String? fallback}) async {
    try {
      final res = await _api.dio.post(
        ApiConstants.storefrontSelfUpdateLink,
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
    return sanitizePublicDownloadUrl(fallback) ?? fallback?.trim();
  }
}

class _RemoteVersion {
  const _RemoteVersion({
    required this.minAppVersion,
    required this.softTarget,
    required this.publishedVersion,
    required this.apkDownloadUrl,
  });

  final String minAppVersion;
  final String softTarget;
  final String publishedVersion;
  final String? apkDownloadUrl;
}
