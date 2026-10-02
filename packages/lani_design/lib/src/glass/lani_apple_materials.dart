import 'package:flutter/material.dart';

/// System materials from Figma `_Primitives` → Materials.
///
/// Flutter chrome uses **solid** fills (not BackdropFilter). Real Liquid Glass
/// is iOS UiKitView / `.glassEffect` only.
abstract final class LaniAppleMaterials {
  LaniAppleMaterials._();

  /// System grouped background (light).
  static const Color groupedBackground = Color(0xFFF2F2F7);

  /// Secondary grouped / inset list.
  static const Color secondaryGrouped = Color(0xFFFFFFFF);

  /// Gray 5 tile well from kit.
  static const Color gray5 = Color(0xFFE5E5EA);

  /// Label primary / secondary / tertiary (Apple).
  static const Color label = Color(0xFF000000);
  static Color get labelSecondary =>
      const Color(0xFF3C3C43).withValues(alpha: 0.60);
  static Color get labelTertiary =>
      const Color(0xFF3C3C43).withValues(alpha: 0.30);
  static Color get separator =>
      const Color(0xFF3C3C43).withValues(alpha: 0.29);
  static Color get opaqueSeparator => const Color(0xFFC6C6C8);

  // ── Material style fills (Figma systemblur tokens) ───────────────────

  /// Ultrathin — light A `rgba(255,255,255,0.07)` / dark `rgba(0,0,0,0.02)`.
  static Color ultrathinFill({bool dark = false}) => dark
      ? const Color(0x05000000)
      : const Color(0x12FFFFFF);

  /// Thin — light A `0.05` / dark `0.26`.
  static Color thinFill({bool dark = false}) => dark
      ? const Color(0x42000000)
      : const Color(0x0DFFFFFF);

  /// Regular — light A `0.25` / dark `0.41`.
  static Color regularFill({bool dark = false}) => dark
      ? const Color(0x69000000)
      : const Color(0x40FFFFFF);

  /// Thick — light A `0.34` / dark `0.60`.
  static Color thickFill({bool dark = false}) => dark
      ? const Color(0x99000000)
      : const Color(0x57FFFFFF);

  /// Chrome — toolbars / nav specifically (`rgba(255,255,255,0.75)` light).
  static Color chromeFill({bool dark = false}) => dark
      ? const Color(0xE61C1C1C)
      : const Color(0xBFFFFFFF);

  static double chromeBlurSigma({bool dark = false}) => dark ? 28 : 25;

  /// Figma Materials use ~50px backdrop blur for Ultrathin→Thick.
  static double materialBlurSigma = 28;
  static double materialBlurSigmaFull = 50;

  /// Liquid Glass regular panel fill (iOS 27 Medium/Large light ~70%).
  static Color liquidGlassFill({bool dark = false}) => dark
      ? const Color(0xB31A1A1A)
      : const Color(0xB3FFFFFF);

  /// Rim / hairline on glass (Figma `#dbdbdb` light / `#a6a6a6` dark).
  static Color glassRim({bool dark = false}) => dark
      ? const Color(0xFFA6A6A6)
      : const Color(0xFFDBDBDB);

  /// iOS 27 continuous corner for medium/large glass panels.
  static const double glassCornerLarge = 34;
  static const double glassCornerSmall = 1000; // pill
  static const double materialTileRadius = 20;

  /// Soft M3 lift — same token as [LaniSurfaces.elevationSoft] (no heavy fringe).
  static List<BoxShadow> glassElevation({bool dark = false}) => const [
        BoxShadow(
          color: Color(0x0A000000),
          blurRadius: 8,
          offset: Offset(0, 2),
        ),
      ];

  /// Solid fill layer (no BackdropFilter — not Liquid Glass).
  static Widget blurLayer({
    required Widget child,
    required BorderRadius radius,
    LaniMaterialStyle style = LaniMaterialStyle.regular,
    bool dark = false,
  }) {
    final fill = switch (style) {
      LaniMaterialStyle.ultrathin => ultrathinFill(dark: dark),
      LaniMaterialStyle.thin => thinFill(dark: dark),
      LaniMaterialStyle.regular => regularFill(dark: dark),
      LaniMaterialStyle.thick => thickFill(dark: dark),
      LaniMaterialStyle.chrome => chromeFill(dark: dark),
    };
    // Blend toward opaque surface so Android/iOS Flutter chrome stays solid.
    final solid = Color.alphaBlend(
      fill,
      dark ? const Color(0xFF1C1C1E) : const Color(0xFFF2F2F7),
    );
    return ClipRRect(
      borderRadius: radius,
      child: ColoredBox(color: solid, child: child),
    );
  }
}

/// Figma `_Materials` Style axis.
enum LaniMaterialStyle {
  ultrathin,
  thin,
  regular,
  thick,
  chrome,
}
