import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:lanicenter/core/io_compat.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens the store that owns this install.
/// Android shows Play's update screen, then the Play listing.
/// iOS opens the App Store page when Apple has published the app.
class StoreUpdate {
  StoreUpdate._();

  static const _channel = MethodChannel('lani/store_update');

  static bool get isAndroid => !kIsWeb && Platform.isAndroid;
  static bool get isIos => !kIsWeb && Platform.isIOS;
  static bool get isDesktop =>
      !kIsWeb &&
      (Platform.isMacOS || Platform.isWindows || Platform.isLinux);

  static Future<bool> showPlay({required String packageId}) async {
    try {
      final status = await _channel.invokeMethod<String>('startImmediate');
      if (status == 'shown') return true;
    } catch (_) {
      /* Play services missing, or this is not an Android build. */
    }
    if (await _open(Uri.parse('market://details?id=$packageId'))) return true;
    return _open(
      Uri.parse('https://play.google.com/store/apps/details?id=$packageId'),
    );
  }

  static Future<bool> showAppStore({required String bundleId}) async {
    final id = await _appleId(bundleId);
    if (id == null) return false;
    if (await _open(Uri.parse('itms-apps://apps.apple.com/app/id$id'))) {
      return true;
    }
    return _open(Uri.parse('https://apps.apple.com/app/id$id'));
  }

  static Future<String?> _appleId(String bundleId) async {
    try {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 8),
          headers: const {'Accept': 'application/json'},
        ),
      );
      final res = await dio.get(
        'https://itunes.apple.com/lookup',
        queryParameters: {'bundleId': bundleId},
      );
      final data = res.data;
      if (data is! Map) return null;
      final results = data['results'];
      if (results is! List || results.isEmpty) return null;
      final first = results.first;
      if (first is! Map) return null;
      final id = first['trackId'];
      if (id == null) return null;
      return '$id';
    } catch (_) {
      return null;
    }
  }

  static Future<bool> _open(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
