import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';

export 'package:lani_design/lani_design.dart';

/// POS color aliases → indigo brand + Ocean neutrals.
class LaniColors {
  LaniColors._();

  static const Color primary = LaniPos.primary;
  static const Color accent = LaniPos.accent;
  static const Color accentSoft = LaniPos.primarySoft2;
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
  static const Color primarySoft = LaniPos.primarySoft;
  static const Color secondary = LaniPos.accent;
  static const Color secondaryDeep = LaniPos.primaryDeep;
}

class PosTheme {
  PosTheme._();

  static const double radius = LaniSpace.radiusLg;
  static const double radiusSm = LaniSpace.radiusMd;
  static const double radiusLg = LaniSpace.radiusXl;

  static ThemeData lightFor({
    String? fontFamily,
    List<String>? fontFamilyFallback,
    double textScale = 1.0,
  }) {
    LaniBrandTokens.install(LaniAppBrand.pos);
    final f = LaniTheme.ofBrightness(
      Brightness.light,
      touch: true,
      fontFamily: fontFamily,
      brand: LaniAppBrand.pos,
    );
    final family = fontFamily ?? LaniUiFont.nunito.packageFamily;
    final fallback = fontFamilyFallback ?? LaniUiFont.fallbacksForFamily(family);
    var base = f.toApproximateMaterialTheme().copyWith(
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      scaffoldBackgroundColor: LaniOcean.canvas,
    );
    base = base.copyWith(
      textTheme: _scaleText(
        base.textTheme.apply(fontFamily: family, fontFamilyFallback: fallback),
        textScale,
      ),
      primaryTextTheme: _scaleText(
        base.primaryTextTheme.apply(
          fontFamily: family,
          fontFamilyFallback: fallback,
        ),
        textScale,
      ),
    );
    return laniApplyMaterialChrome(
      base,
      fontFamily: family,
      fontFamilyFallback: fallback,
      primary: LaniPos.primary,
    );
  }

  static ThemeData darkFor({
    String? fontFamily,
    List<String>? fontFamilyFallback,
    double textScale = 1.0,
  }) {
    LaniBrandTokens.install(LaniAppBrand.pos);
    final f = LaniTheme.ofBrightness(
      Brightness.dark,
      touch: true,
      fontFamily: fontFamily,
      brand: LaniAppBrand.pos,
    );
    final family = fontFamily ?? LaniUiFont.nunito.packageFamily;
    final fallback = fontFamilyFallback ?? LaniUiFont.fallbacksForFamily(family);
    var base = f.toApproximateMaterialTheme().copyWith(
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
    );
    base = base.copyWith(
      textTheme: _scaleText(
        base.textTheme.apply(fontFamily: family, fontFamilyFallback: fallback),
        textScale,
      ),
      primaryTextTheme: _scaleText(
        base.primaryTextTheme.apply(
          fontFamily: family,
          fontFamilyFallback: fallback,
        ),
        textScale,
      ),
    );
    return laniApplyMaterialChrome(
      base,
      dark: true,
      fontFamily: family,
      fontFamilyFallback: fallback,
      primary: LaniPos.darkPrimary,
    );
  }

  static TextTheme _scaleText(TextTheme theme, double scale) {
    if ((scale - 1.0).abs() < 0.01) return theme;
    TextStyle? s(TextStyle? style) =>
        style?.copyWith(fontSize: (style.fontSize ?? 14) * scale);
    return theme.copyWith(
      displayLarge: s(theme.displayLarge),
      displayMedium: s(theme.displayMedium),
      displaySmall: s(theme.displaySmall),
      headlineLarge: s(theme.headlineLarge),
      headlineMedium: s(theme.headlineMedium),
      headlineSmall: s(theme.headlineSmall),
      titleLarge: s(theme.titleLarge),
      titleMedium: s(theme.titleMedium),
      titleSmall: s(theme.titleSmall),
      bodyLarge: s(theme.bodyLarge),
      bodyMedium: s(theme.bodyMedium),
      bodySmall: s(theme.bodySmall),
      labelLarge: s(theme.labelLarge),
      labelMedium: s(theme.labelMedium),
      labelSmall: s(theme.labelSmall),
    );
  }
}
