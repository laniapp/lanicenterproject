import Flutter
import UIKit

/// Feature detection for real Apple Liquid Glass (iOS 26+ SDK builds).
enum GlassAvailability {
  /// True only when compiled with `LANI_LIQUID_GLASS_SDK` and running on iOS 26+.
  static var isLiquidGlassAvailable: Bool {
    #if LANI_LIQUID_GLASS_SDK
    if #available(iOS 26.0, *) {
      return true
    }
    #endif
    return false
  }

  static var sdkCompiledWithGlass: Bool {
    #if LANI_LIQUID_GLASS_SDK
    return true
    #else
    return false
    #endif
  }
}
