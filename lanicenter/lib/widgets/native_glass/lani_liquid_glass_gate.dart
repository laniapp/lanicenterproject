/// Buyer chrome is the same solid Lani dock and panes on iOS and Android.
/// SwiftUI Liquid Glass and Fresnel stay off.
abstract final class LaniLiquidGlassGate {
  static bool get useRealAppleGlass => false;

  /// Always false — buyer chrome is solid on every platform.
  @Deprecated('No Liquid Glass — use solid Lani chrome')
  static bool get androidExactRecreationReady => false;

  static bool get useGlassChrome => false;

  static String get debugLabel => 'solid-lani';

  static bool get fresnelReady => false;
}
