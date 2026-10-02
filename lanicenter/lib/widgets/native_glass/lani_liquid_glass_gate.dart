import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:fresnel/fresnel.dart';
import 'package:lani_design/lani_design.dart';

/// Buyer glass gate — real Apple Liquid Glass on iOS 26+ only.
///
/// Android → solid Lani design (no fake liquid glass).
abstract final class LaniLiquidGlassGate {
  static bool get useRealAppleGlass => LaniImpellerGlassGate.useRealAppleGlass;

  /// Always false — Android cannot host Apple Liquid Glass.
  @Deprecated('No Android Liquid Glass — use solid Lani / M3 surfaces')
  static bool get androidExactRecreationReady => false;

  static bool get useGlassChrome => LaniImpellerGlassGate.useGlassChrome;

  static String get debugLabel => LaniImpellerGlassGate.debugLabel;

  /// Fresnel readiness (iOS 26+).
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
