// File: lib/core/theme/app_theme.dart
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';

export 'package:lani_design/lani_design.dart';

/// Buyer color aliases → Ocean / Forui.
class LaniColors {
  LaniColors._();

  static const Color primary = LaniOcean.primary;
  static const Color primaryMid = LaniOcean.primaryMid;
  static const Color accent = LaniOcean.sky;
  static const Color accentSoft = LaniOcean.primarySoft2;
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
  static const Color primarySoft = LaniOcean.primarySoft;
  static const Color secondary = LaniOcean.sky;
  static const Color secondaryDeep = LaniOcean.primaryDeep;
  static const Color star = LaniOcean.star;
  static const Color online = LaniOcean.online;
  static const Color slate = LaniOcean.slate;
  static const Color slateLine = LaniOcean.slateLine;
  static const Color fieldFill = LaniOcean.fieldFill;
}

class AppTheme {
  AppTheme._();

  static const double radius = LaniSpace.radiusLg;
  static const double radiusSm = LaniSpace.radiusMd;
  static const double radiusLg = LaniSpace.radiusXl;

  static ThemeData get light => lightFor();

  /// 100% Material 3 + Lani Ocean seed (not Forui approximate).
  static ThemeData lightFor({
    bool rtl = false,
    String? fontFamily,
    List<String>? fontFamilyFallback,
  }) {
    return _iosCupertinoTransitions(
      laniMaterial3Theme(
        fontFamily: fontFamily,
        fontFamilyFallback: fontFamilyFallback,
      ),
    );
  }

  static ThemeData darkFor({
    bool rtl = false,
    String? fontFamily,
    List<String>? fontFamilyFallback,
  }) {
    return _iosCupertinoTransitions(
      laniMaterial3Theme(
        dark: true,
        fontFamily: fontFamily,
        fontFamilyFallback: fontFamilyFallback,
      ),
    );
  }

  /// iOS keeps MaterialApp + LaniTheme, with Cupertino pushes on every target.
  static ThemeData _iosCupertinoTransitions(ThemeData theme) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return theme;
    const cupertino = CupertinoPageTransitionsBuilder();
    return theme.copyWith(
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: cupertino,
          TargetPlatform.iOS: cupertino,
          TargetPlatform.macOS: cupertino,
          TargetPlatform.linux: cupertino,
          TargetPlatform.windows: cupertino,
          TargetPlatform.fuchsia: cupertino,
        },
      ),
    );
  }
}

/// Buyer scroll: Cupertino bounce on iOS, existing Lani glide elsewhere.
class LaniBuyerScrollBehavior extends LaniScrollBehavior {
  const LaniBuyerScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    if (!kIsWeb && getPlatform(context) == TargetPlatform.iOS) {
      return const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      );
    }
    return super.getScrollPhysics(context);
  }
}
