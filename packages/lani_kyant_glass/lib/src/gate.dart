import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

/// Shared glass gate for apps that still import [lani_kyant_glass].
///
/// Kyant PlatformViews are **disabled** in product chrome (`useNativeKyant`
/// is always false). Shells should use Impeller docks from `lani_design`.
abstract final class LaniLiquidGlassGate {
  /// Always false — no Android Kyant PlatformView in product chrome.
  static bool get useNativeKyant => false;

  @Deprecated('Kyant PlatformView removed from product chrome')
  static bool get androidExactRecreationReady => false;

  /// Prefer Impeller liquid glass chrome (handled in app / lani_design).
  static bool get useGlassChrome {
    if (kIsWeb) return false;
    try {
      if (Platform.isAndroid || Platform.isIOS) return true;
    } catch (_) {}
    return false;
  }

  static String get debugLabel {
    if (useGlassChrome) return 'impeller-liquid-glass-widgets';
    return 'solid-chrome';
  }
}
