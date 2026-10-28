import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:fresnel/fresnel.dart';
import 'package:lani_design/lani_design.dart';

/// Buyer chrome gate — real Apple Liquid Glass on **iOS 26+ only**.
///
/// - iOS 26+: SwiftUI UiKitView chrome (`NativeGlass*`).
/// - Android: always false → Material 3 / [LaniFabNav] (see `docs/ANDROID_M3.md`).
abstract final class LaniLiquidGlassGate {
  static bool get useRealAppleGlass => LaniImpellerGlassGate.useRealAppleGlass;

  /// Always false — Android cannot host Apple Liquid Glass.
  @Deprecated('No Android Liquid Glass — use solid Material 3 / Lani')
  static bool get androidExactRecreationReady => false;

  static bool get useGlassChrome => LaniImpellerGlassGate.useGlassChrome;

  static String get debugLabel => LaniImpellerGlassGate.debugLabel;

  /// Fresnel optical panes may be available on iOS 26+ (not used on Android).
  static bool get fresnelReady {
    if (kIsWeb) return false;
    try {
      if (!Platform.isIOS) return false;
    } catch (_) {
      return false;
    }
    return Fresnel.capabilities.hasNativeGlass;
  }
}
