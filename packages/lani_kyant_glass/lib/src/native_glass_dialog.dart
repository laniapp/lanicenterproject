import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Native glass confirm dialog via [LiquidGlassDialogActivity].
abstract final class NativeGlassDialog {
  static const MethodChannel _channel = MethodChannel('com.lanicenter.glass/dialog');

  static bool get isSupported {
    if (kIsWeb) return false;
    try {
      return Platform.isAndroid;
    } catch (_) {
      return false;
    }
  }

  /// Shows a confirm dialog. Returns `true` / `false`, or `null` if unavailable.
  static Future<bool?> showConfirm({
    String title = 'Confirm',
    String message = '',
    String confirmLabel = 'Confirm',
    String cancelLabel = 'Cancel',
  }) async {
    if (!isSupported) return null;
    try {
      final raw = await _channel.invokeMethod<dynamic>('showConfirm', {
        'title': title,
        'message': message,
        'confirmLabel': confirmLabel,
        'cancelLabel': cancelLabel,
      });
      if (raw is Map) {
        return raw['confirmed'] == true;
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}
