import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Opens the native Liquid Glass lab catalog Activity.
abstract final class LaniGlassLabLauncher {
  static const MethodChannel _channel = MethodChannel('com.lanicenter.glass/lab');

  static bool get isSupported {
    if (kIsWeb) return false;
    try {
      return Platform.isAndroid;
    } catch (_) {
      return false;
    }
  }

  /// Opens [LiquidGlassLabActivity] on Android. No-op elsewhere.
  static Future<void> open() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('open');
    } catch (_) {}
  }
}
