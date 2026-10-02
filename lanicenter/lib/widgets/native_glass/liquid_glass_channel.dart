import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Channel to the iOS Runner [GlassChromePlugin].
abstract final class LiquidGlassChannel {
  static const MethodChannel _channel =
      MethodChannel('com.lanicenter.app/liquid_glass');

  static bool? _cachedAvailable;
  static bool? _cachedSdk;

  static bool get isIos => !kIsWeb && Platform.isIOS;

  /// Real Apple Liquid Glass is available (iOS 26+ and Xcode 26 SDK build).
  static Future<bool> isLiquidGlassAvailable() async {
    if (!isIos) return false;
    if (_cachedAvailable != null) return _cachedAvailable!;
    try {
      final v = await _channel.invokeMethod<bool>('isLiquidGlassAvailable');
      _cachedAvailable = v ?? false;
    } catch (_) {
      _cachedAvailable = false;
    }
    return _cachedAvailable!;
  }

  /// Binary was compiled with `LANI_LIQUID_GLASS_SDK` (may still run on older OS).
  static Future<bool> sdkCompiledWithGlass() async {
    if (!isIos) return false;
    if (_cachedSdk != null) return _cachedSdk!;
    try {
      final v = await _channel.invokeMethod<bool>('sdkCompiledWithGlass');
      _cachedSdk = v ?? false;
    } catch (_) {
      _cachedSdk = false;
    }
    return _cachedSdk!;
  }

  /// Hint the next Flutter modal sheet should use system Liquid Glass chrome
  /// when available (iOS 26+ / Xcode 26 SDK). No-op on Android / older iOS.
  static Future<void> preferGlassSheetChrome() async {
    if (!isIos) return;
    try {
      await _channel.invokeMethod<void>('preferGlassSheetChrome');
    } catch (_) {}
  }

  /// Present a native sheet with liquid-glass chrome.
  /// Returns selected index, or `null` if unavailable / cancelled.
  /// Sets [cancelled] when the user dismissed without picking.
  static Future<({int? index, bool cancelled, bool available})> presentSheetResult({
    required String title,
    required List<String> items,
    int selectedIndex = 0,
  }) async {
    if (!isIos) {
      return (index: null, cancelled: false, available: false);
    }
    try {
      final raw = await _channel.invokeMethod<dynamic>('presentSheet', {
        'title': title,
        'items': items,
        'selectedIndex': selectedIndex,
      });
      if (raw is Map) {
        final cancelled = raw['cancelled'] == true;
        final idx = raw['index'];
        if (idx is int) {
          return (index: idx, cancelled: false, available: true);
        }
        if (idx is num) {
          return (index: idx.toInt(), cancelled: false, available: true);
        }
        return (index: null, cancelled: cancelled, available: true);
      }
      return (index: null, cancelled: false, available: false);
    } catch (_) {
      return (index: null, cancelled: false, available: false);
    }
  }

  /// Present a native sheet with liquid-glass chrome. Returns selected index.
  static Future<int?> presentSheet({
    required String title,
    required List<String> items,
    int selectedIndex = 0,
  }) async {
    final r = await presentSheetResult(
      title: title,
      items: items,
      selectedIndex: selectedIndex,
    );
    return r.index;
  }
}
