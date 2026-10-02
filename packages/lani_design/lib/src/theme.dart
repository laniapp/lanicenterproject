import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:lani_design/src/forui_theme/theme.dart' as forui_theme;
import 'package:lani_design/src/material_chrome.dart';
import 'package:lani_design/src/tokens.dart';
import 'package:lani_design/src/ui_font.dart';

/// Shared Forui themes — Ocean + create.forui.dev preset `aaddbc` structure.
abstract final class LaniTheme {
  static FThemeData get lightTouch => forui_theme.laniForuiTheme(
        brightness: Brightness.light,
        touch: true,
      );

  static FThemeData get lightDesktop => forui_theme.laniForuiTheme(
        brightness: Brightness.light,
        touch: false,
      );

  static FThemeData get darkTouch => forui_theme.laniForuiTheme(
        brightness: Brightness.dark,
        touch: true,
      );

  static FThemeData get darkDesktop => forui_theme.laniForuiTheme(
        brightness: Brightness.dark,
        touch: false,
      );

  /// Pick touch vs desktop from platform.
  static FThemeData ofBrightness(
    Brightness brightness, {
    required bool touch,
    String? fontFamily,
    LaniAppBrand brand = LaniAppBrand.buyer,
  }) =>
      forui_theme.laniForuiTheme(
        brightness: brightness,
        touch: touch,
        fontFamily: fontFamily,
        brand: brand,
      );

  static bool isTouchPlatform(TargetPlatform platform) =>
      platform == TargetPlatform.iOS ||
      platform == TargetPlatform.android ||
      platform == TargetPlatform.fuchsia;
}

/// Material [ThemeData] derived from Forui Ocean (for remaining Material widgets mid-migration).
abstract final class LaniFatherTheme {
  static ThemeData light({bool rtl = false}) {
    final family = LaniUiFont.nunito.packageFamily;
    final fallback = LaniUiFont.nunito.fallbackFamilies();
    return laniMaterial3Theme(
      fontFamily: family,
      fontFamilyFallback: fallback,
    );
  }

  static ThemeData dark({bool rtl = false}) {
    final family = LaniUiFont.nunito.packageFamily;
    final fallback = LaniUiFont.nunito.fallbackFamilies();
    return laniMaterial3Theme(
      dark: true,
      fontFamily: family,
      fontFamilyFallback: fallback,
    );
  }
}

/// Prefer [LaniTheme] / Forui; kept for call sites that read FColors directly.
abstract final class LaniForuiColors {
  static FColors get light => forui_theme.lightColors;
  static FColors get dark => forui_theme.darkColors;
}
