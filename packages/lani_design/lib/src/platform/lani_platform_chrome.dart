import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:lani_design/src/glass/lani_impeller_glass_gate.dart';

/// Platform chrome policy for Lani Design v2.
///
/// - **iOS 26+:** real SwiftUI Liquid Glass (app hosts / UiKitView).
/// - **Android / web / older iOS:** solid Material 3 — never fake glass blur.
abstract final class LaniPlatformChrome {
  LaniPlatformChrome._();

  /// True when this build may use native Apple Liquid Glass chrome.
  static bool get useNativeLiquidGlass {
    if (kIsWeb) return false;
    if (defaultTargetPlatform != TargetPlatform.iOS) return false;
    return LaniImpellerGlassGate.useRealAppleGlass;
  }

  /// Solid M3 surfaces (Android, web, iOS without glass SDK).
  static bool get useSolidM3 => !useNativeLiquidGlass;

  /// Whether a new glass pane is allowed in this [context] (no nesting).
  static bool paneAllowed(BuildContext context) {
    if (!useNativeLiquidGlass) return false;
    // Nesting guard lives on optical scope when apps use LaniAppleGlassPane.
    return true;
  }
}
