// File: lib/services/app_functions_session.dart
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:lanicenter/core/constants/api_constants.dart';
import 'package:lanicenter/models/buyer.dart';

/// Syncs buyer auth into Android SharedPreferences for Jetpack AppFunctions.
///
/// No-op on non-Android platforms. On-device assistants (Gemini / system agents)
/// call storefront APIs using this mirrored session.
class AppFunctionsSession {
  AppFunctionsSession._();

  static const _channel = MethodChannel('lanicenter/app_functions_session');

  static Future<void> sync({
    required String? accessToken,
    Buyer? buyer,
    String? apiBase,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>('sync', <String, dynamic>{
        'accessToken': accessToken,
        'apiBase': (apiBase ?? ApiConstants.baseUrl).trim(),
        'buyerName': buyer?.name,
        'buyerPhone': buyer?.phone,
      });
    } catch (e) {
      debugPrint('[app_functions] sync failed: $e');
    }
  }

  static Future<void> clear() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>('clear');
    } catch (e) {
      debugPrint('[app_functions] clear failed: $e');
    }
  }
}
