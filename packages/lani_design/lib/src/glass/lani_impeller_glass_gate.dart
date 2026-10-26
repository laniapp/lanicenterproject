import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:fresnel/fresnel.dart';

/// Liquid Glass policy for Lani Flutter chrome.
///
/// - **iOS 26+:** real Apple `glassEffect` (fresnel / native UiKitView).
/// - **Android:** **no** Liquid Glass — Apple’s material does not exist there.
///   Use solid Lani / Material 3 surfaces instead (see docs).
/// - **Never** milky BackdropFilter / Impeller fakes as “Liquid Glass”.
abstract final class LaniImpellerGlassGate {
  /// Set from buyer `main` after probing the Runner glass channel.
  /// Lets native SwiftUI chrome (tab / icons / sheets) turn on even if Fresnel
  /// reports late or false on a fresh Simulator boot.
  static bool? nativeGlassOverride;

  /// True when the OS hosts real Apple Liquid Glass (iOS 26+).
  static bool get useRealAppleGlass {
    if (kIsWeb) return false;
    try {
      if (!Platform.isIOS) return false;
    } catch (_) {
      return false;
    }
    if (nativeGlassOverride == true) return true;
    return Fresnel.capabilities.hasNativeGlass;
  }

  /// @Deprecated — Android cannot create real Liquid Glass.
  /// Always false; kept so call sites compile until cleaned up.
  @Deprecated('Android has no real Liquid Glass — use solid Lani chrome')
  static bool get useImpellerLiquidGlass => false;

  /// Glass chrome only when real Apple Liquid Glass is available.
  static bool get useGlassChrome => useRealAppleGlass;

  /// Short debug label.
  static String get debugLabel {
    if (useRealAppleGlass) return 'ios-native-apple-glass';
    try {
      if (!kIsWeb && Platform.isAndroid) return 'android-solid-lani-design';
      if (!kIsWeb && Platform.isIOS) return 'ios-solid-until-26';
    } catch (_) {}
    return 'solid-chrome';
  }
}
