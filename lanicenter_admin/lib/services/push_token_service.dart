import 'dart:io' show Platform;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:lanicenter_admin/core/constants/api_constants.dart';
import 'package:lanicenter_admin/core/network/api_client.dart';

/// Registers the admin device with the platform API.
class PushTokenService {
  PushTokenService(this._api);

  final ApiClient _api;
  String? _lastToken;
  static const _timeout = Duration(seconds: 4);

  Future<void> registerToken(String token, {required String lang}) async {
    final t = token.trim();
    if (t.length < 20 || t == _lastToken) return;
    try {
      await _api.dio
          .post(
            ApiConstants.platformPushToken,
            data: {
              'token': t,
              'platform': Platform.isIOS ? 'ios' : 'android',
              'lang': lang,
            },
            options: Options(sendTimeout: _timeout, receiveTimeout: _timeout),
          )
          .timeout(_timeout);
      _lastToken = t;
    } catch (e) {
      if (kDebugMode) debugPrint('[admin-push] token sync failed: $e');
    }
  }
}
