import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:lanicenter_admin/core/network/token_storage.dart';
import 'package:lanicenter_admin/models/platform_operator.dart';
import 'package:lanicenter_admin/services/platform_auth_service.dart';

/// Android-only QA smoke session from `adb am start --es lani_qa_token …`.
class QaSmokeLaunch {
  QaSmokeLaunch._();

  static const _channel = MethodChannel('com.lanicenter/qa_smoke');
  static bool _active = false;
  static String? _pendingRoute;

  /// True after a valid QA smoke adb session was adopted this launch.
  static bool get isActive => _active;

  /// Optional deep path from `--es lani_qa_route /dropship` (consumed once).
  static String? takePendingRoute() {
    final r = _pendingRoute;
    _pendingRoute = null;
    return r;
  }

  static bool _isQaSmokeEmail(String? email) {
    final e = (email ?? '').trim().toLowerCase();
    if (!e.endsWith('@lanicenter.local')) return false;
    return e.contains('qa-') && e.contains('-smoke');
  }

  static bool _isSafeRoute(String route) {
    if (!route.startsWith('/')) return false;
    // Deny auth surfaces and path tricks.
    if (route.startsWith('/login') || route.startsWith('/splash')) return false;
    if (route.contains('..')) return false;
    return true;
  }

  static Future<PlatformOperator?> tryAdoptSession({
    required PlatformAuthService auth,
    required TokenStorage tokens,
  }) async {
    if (!Platform.isAndroid) return null;
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'consumeLaunchExtras',
      );
      if (raw == null) return null;
      final token = '${raw['token'] ?? ''}'.trim();
      if (token.isEmpty) return null;

      final deviceId = '${raw['deviceId'] ?? ''}'.trim();
      if (deviceId.isNotEmpty) {
        await tokens.seedDeviceId(deviceId);
      }
      await tokens.saveToken(token);

      // Dio may race secure-storage reads; small delay keeps QA inject reliable.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final user = await auth.me();
      if (user == null || !_isQaSmokeEmail(user.email)) {
        await tokens.clear();
        return null;
      }
      final route = '${raw['route'] ?? ''}'.trim();
      if (route.isNotEmpty && _isSafeRoute(route)) {
        _pendingRoute = route;
      }
      _active = true;
      return user;
    } catch (e, st) {
      debugPrint('[QaSmokeLaunch] adopt failed: $e\n$st');
      return null;
    }
  }
}
