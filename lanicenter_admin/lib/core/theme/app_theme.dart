import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';

export 'package:lani_design/lani_design.dart';

bool get _desktopDensity =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.macOS);

/// Admin color aliases → dynamic rose brand (not Ocean, not purple).
class LaniColors {
  LaniColors._();

  static const Color primary = LaniStaff.primary;
  static const Color accent = LaniStaff.accent;
  static const Color ink = LaniOcean.ink;
  static const Color ink2 = LaniOcean.ink2;
  static const Color ink3 = LaniFather.ink3;
  static const Color muted = LaniOcean.muted;
  static const Color text = LaniOcean.ink;
  static const Color textMuted = LaniOcean.muted;
  static const Color line = LaniOcean.line;
  static const Color border = LaniOcean.line;
  static const Color canvas = LaniOcean.canvas;
  static const Color background = LaniOcean.canvas;
  static const Color surface = LaniOcean.surface;
  static const Color danger = LaniOcean.danger;
  static const Color success = LaniOcean.success;
  static const Color warning = LaniOcean.warning;
  static const Color primarySoft = LaniStaff.primarySoft;
  static const Color railBg = LaniOcean.railBg;
  static const Color railHover = LaniOcean.railHover;
  static const Color railActive = LaniStaff.railActive;
  static const Color railText = LaniOcean.railText;
  static const Color railTextMuted = LaniOcean.railTextMuted;

  static const double radiusSm = LaniSpace.radiusSm;
  static const double radiusMd = LaniSpace.radiusMd;
  static const double radiusLg = LaniSpace.radiusLg;
  static const double space1 = LaniSpace.space1;
  static const double space2 = LaniSpace.space2;
  static const double space3 = LaniSpace.space3;
  static const double space4 = LaniSpace.space4;
  static const double space5 = LaniSpace.space5;
  static const double space6 = LaniSpace.space6;
  static const double space8 = LaniSpace.space8;
}

/// @Deprecated — use [LaniColors].
typedef LaniTokens = LaniColors;

class AppTheme {
  static const Color seed = LaniStaff.primary;
  static const Color accent = LaniStaff.accent;

  static ThemeData light({bool rtl = false}) {
    LaniBrandTokens.install(LaniAppBrand.staff);
    return laniApplyMaterialChrome(
      LaniTheme.ofBrightness(
        Brightness.light,
        // Match Forui desktop density on Windows/Linux/macOS.
        touch: !_desktopDensity,
        brand: LaniAppBrand.staff,
      ).toApproximateMaterialTheme().copyWith(
        dataTableTheme: const DataTableThemeData(
          headingRowHeight: 44,
          dataRowMinHeight: 44,
          dataRowMaxHeight: 56,
          horizontalMargin: 12,
          columnSpacing: 20,
        ),
      ),
      primary: LaniStaff.primary,
    );
  }

  static ThemeData dark({bool rtl = false}) {
    LaniBrandTokens.install(LaniAppBrand.staff);
    return laniApplyMaterialChrome(
      LaniTheme.ofBrightness(
        Brightness.dark,
        touch: !_desktopDensity,
        brand: LaniAppBrand.staff,
      ).toApproximateMaterialTheme(),
      dark: true,
      primary: LaniStaff.darkPrimary,
    );
  }
}
