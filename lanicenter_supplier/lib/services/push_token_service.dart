import 'dart:io' show Platform;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:lanicenter_supplier/core/network/api_client.dart';
import 'package:lanicenter_supplier/core/constants/api_constants.dart';

/// Registers device push tokens with the seller API.
class PushTokenService {
  PushTokenService(this._api);

  final ApiClient _api;
  String? _lastToken;

  ApiClient get apiClient => _api;

  /// Push register/unregister must never block logout or hang on bad networks.
  static const _pushTimeout = Duration(seconds: 3);

  Future<void> registerToken(String token, {String? platform}) async {
    final t = token.trim();
    final plat = (platform ?? _platformLabel()).toLowerCase();
    final minLen = plat == 'ntfy' || t.startsWith('lani-s-') ? 8 : 20;
    if (t.length < minLen || t == _lastToken) return;
    try {
      await _api.dio
          .post(
            ApiConstants.authPushToken,
            data: {
              'token': t,
              'platform': platform ?? _platformLabel(),
            },
            options: Options(
              sendTimeout: _pushTimeout,
              receiveTimeout: _pushTimeout,
            ),
          )
          .timeout(_pushTimeout);
      _lastToken = t;
    } catch (e) {
      if (kDebugMode) debugPrint('[push] register skipped: $e');
    }
  }

  Future<void> unregisterToken([String? token]) async {
    final t = (token ?? _lastToken ?? '').trim();
    // Drop local token immediately so logout is never blocked by network.
    if (t == _lastToken) _lastToken = null;
    if (t.isEmpty) return;
    try {
      await _api.dio
          .delete(
            ApiConstants.authPushToken,
            data: {'token': t},
            options: Options(
              sendTimeout: _pushTimeout,
              receiveTimeout: _pushTimeout,
            ),
          )
          .timeout(_pushTimeout);
    } catch (_) {
      // Best-effort: offline / timeout on logout is expected and harmless.
      if (kDebugMode) {
        debugPrint('[push] unregister skipped (offline or timeout)');
      }
    }
  }

  String _platformLabel() {
    if (kIsWeb) return 'web';
    try {
      if (Platform.isAndroid) return 'android';
      if (Platform.isIOS) return 'ios';
    } catch (_) {}
    return 'unknown';
  }
}
