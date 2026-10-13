// File: lib/core/theme/app_theme.dart
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';

export 'package:lani_design/lani_design.dart';

bool get _desktopDensity =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.macOS);

/// Supplier color aliases → emerald/teal green brand.
class LaniColors {
  LaniColors._();

  static const Color primary = LaniSupplier.primary;
  static const Color accent = LaniSupplier.accent;
  static const Color accentSoft = LaniSupplier.primarySoft2;
  static const Color background = LaniOcean.canvas;
  static const Color surface = LaniOcean.surface;
  static const Color surfaceMuted = LaniOcean.surface2;
  static const Color text = LaniOcean.ink;
  static const Color textMuted = LaniOcean.muted;
  static const Color danger = LaniOcean.danger;
  static const Color success = LaniOcean.success;
  static const Color discount = LaniOcean.warning;
  static const Color border = LaniOcean.line;
  static const Color shadow = LaniFather.shadow;
  static const Color primarySoft = LaniSupplier.primarySoft;
  static const Color secondary = LaniSupplier.accent;
  static const Color secondaryDeep = LaniSupplier.primaryDeep;

  // Supplier call-site aliases (map to buyer tokens).
  static const Color textSecondary = LaniOcean.muted;
  static const Color warning = LaniOcean.warning;
  static const Color onPrimary = LaniOcean.onPrimary;
  static const Color primaryHover = LaniSupplier.primaryDeep;
  static const Color inputBorder = LaniOcean.line;
  static Color get primaryShadow => LaniFather.primaryShadow;
  static Color get focusRing => LaniFather.focusRing;
  static const Color washTop = LaniFather.washTop;
  static Color get washMid => LaniSupplier.primarySoft;
  static const Color washBottom = LaniOcean.surface2;
  static Color get navIndicator => LaniSupplier.primary.withValues(alpha: 0.10);
}

class AppTheme {
  AppTheme._();

  static const double radius = LaniSpace.radiusLg;
  static const double radiusSm = LaniSpace.radiusMd;
  static const double radiusLg = LaniSpace.radiusXl;

  static ThemeData get light => lightFor();

  static ThemeData lightFor({bool rtl = false}) {
    LaniBrandTokens.install(LaniAppBrand.supplier);
    final base = LaniTheme.ofBrightness(
      Brightness.light,
      touch: !_desktopDensity,
      brand: LaniAppBrand.supplier,
    ).toApproximateMaterialTheme();
    return laniApplyMaterialChrome(base, primary: LaniSupplier.primary);
  }

  static ThemeData darkFor({bool rtl = false}) {
    LaniBrandTokens.install(LaniAppBrand.supplier);
    final base = LaniTheme.ofBrightness(
      Brightness.dark,
      touch: !_desktopDensity,
      brand: LaniAppBrand.supplier,
    ).toApproximateMaterialTheme();
    return laniApplyMaterialChrome(
      base,
      dark: true,
      primary: LaniSupplier.darkPrimary,
    );
  }
}
