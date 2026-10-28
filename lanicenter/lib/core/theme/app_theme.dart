// File: lib/core/theme/app_theme.dart
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

  /// Theme-aware page canvas (light Ocean / dark Ocean).
  static Color canvasOf(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Theme.of(context).brightness == Brightness.dark
        ? (scheme.surface)
        : LaniOcean.canvas;
  }

  static Color surfaceOf(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Theme.of(context).brightness == Brightness.dark
        ? scheme.surfaceContainerLowest
        : LaniOcean.surface;
  }

  static Color inkOf(BuildContext context) =>
      Theme.of(context).colorScheme.onSurface;

  static Color mutedOf(BuildContext context) =>
      Theme.of(context).colorScheme.onSurfaceVariant;

  static Color lineOf(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return dark ? LaniOcean.darkLine : LaniOcean.line;
  }

  /// Status / nav bar overlay matching current Material brightness.
  static SystemUiOverlayStyle overlayOf(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final canvas = canvasOf(context);
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      statusBarBrightness: dark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: canvas,
      systemNavigationBarDividerColor: canvas,
      systemNavigationBarIconBrightness:
          dark ? Brightness.light : Brightness.dark,
      systemNavigationBarContrastEnforced: false,
    );
  }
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
    final base = _iosCupertinoTransitions(
      laniMaterial3Theme(
        dark: true,
        fontFamily: fontFamily,
        fontFamilyFallback: fontFamilyFallback,
      ),
    );
    final scheme = base.colorScheme.copyWith(
      surface: LaniOcean.darkCanvas,
      surfaceContainerLowest: LaniOcean.darkSurface,
      surfaceContainerLow: LaniOcean.darkSurface,
      outlineVariant: LaniOcean.darkLine,
    );
    return base.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: LaniOcean.darkCanvas,
      canvasColor: LaniOcean.darkCanvas,
      cardColor: LaniOcean.darkSurface,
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
