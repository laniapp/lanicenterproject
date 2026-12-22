// File: lib/core/theme/app_theme.dart
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lani_design/lani_design.dart';

export 'package:lani_design/lani_design.dart';

/// Buyer color aliases → Ocean / Forui.
///
/// Surface nesting (keep this everywhere):
/// - Child fill must be **lighter** than its parent background (visibility).
/// - Page → canvas grey; card/field/search → white ([fieldFill] / surface).
/// - On white parents: same white + soft shadow — never darker grey wells,
///   never hairline borders for contrast.
/// - Primary CTAs stay Ocean blue. See `.cursor/rules/lani-surface-nesting.mdc`.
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

  /// White control on a white sheet. The pack's soft shadow is too faint.
  static const List<BoxShadow> sheetLift = [
    BoxShadow(
      color: Color(0x24000000),
      blurRadius: 18,
      offset: Offset(0, 8),
    ),
    BoxShadow(
      color: Color(0x14000000),
      blurRadius: 2,
      offset: Offset(0, 1),
    ),
  ];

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
      statusBarColor: canvas,
      systemStatusBarContrastEnforced: false,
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
    return _cupertinoMatched(
      laniMaterial3Theme(
        fontFamily: fontFamily,
        fontFamilyFallback: fontFamilyFallback,
      ),
      dark: false,
    );
  }

  static ThemeData darkFor({
    bool rtl = false,
    String? fontFamily,
    List<String>? fontFamilyFallback,
  }) {
    final base = laniMaterial3Theme(
      dark: true,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
    );
    final scheme = base.colorScheme.copyWith(
      primary: const Color(0xFF3B82F6),
      onPrimary: LaniOcean.onPrimary,
      surface: LaniOcean.darkCanvas,
      surfaceDim: LaniOcean.darkCanvas,
      surfaceBright: LaniOcean.darkSurface2,
      surfaceContainerLowest: LaniOcean.darkSurface,
      surfaceContainerLow: LaniOcean.darkSurface,
      surfaceContainer: LaniOcean.darkSurface2,
      surfaceContainerHigh: LaniOcean.darkFieldFill,
      surfaceContainerHighest: LaniOcean.darkShimmer,
      onSurface: LaniOcean.darkInk,
      onSurfaceVariant: LaniOcean.darkMuted,
      outline: LaniOcean.darkLineStrong,
      outlineVariant: LaniOcean.darkLine,
      secondaryContainer: LaniOcean.darkPrimarySoft,
      onSecondaryContainer: LaniOcean.darkInk,
    );
    return _cupertinoMatched(
      base.copyWith(
        colorScheme: scheme,
        scaffoldBackgroundColor: LaniOcean.darkCanvas,
        canvasColor: LaniOcean.darkCanvas,
        cardColor: LaniOcean.darkSurface,
        dialogTheme: base.dialogTheme.copyWith(
          backgroundColor: LaniOcean.darkSurface,
        ),
        bottomSheetTheme: base.bottomSheetTheme.copyWith(
          backgroundColor: LaniOcean.darkSurface,
        ),
        appBarTheme: base.appBarTheme.copyWith(
          backgroundColor: LaniOcean.darkCanvas,
          foregroundColor: LaniOcean.darkInk,
          surfaceTintColor: const Color(0x00000000),
        ),
        dividerTheme: base.dividerTheme.copyWith(
          color: LaniOcean.darkLine,
        ),
      ),
      dark: true,
    );
  }

  /// Cupertino widgets follow the same brightness as Material. Page transitions
  /// stay the shared Lani theme on iOS and Android.
  static ThemeData _cupertinoMatched(ThemeData theme, {required bool dark}) {
    final scheme = theme.colorScheme;
    return theme.copyWith(
      cupertinoOverrideTheme: CupertinoThemeData(
        brightness: dark ? Brightness.dark : Brightness.light,
        primaryColor: scheme.primary,
        scaffoldBackgroundColor: scheme.surface,
        barBackgroundColor: scheme.surfaceContainerLowest,
        applyThemeToAll: true,
        textTheme: CupertinoTextThemeData(
          textStyle: theme.textTheme.bodyMedium,
          actionTextStyle: theme.textTheme.bodyMedium,
          navActionTextStyle: theme.textTheme.bodyMedium,
          navTitleTextStyle: theme.textTheme.titleMedium,
          navLargeTitleTextStyle: theme.textTheme.headlineSmall,
          pickerTextStyle: theme.textTheme.titleMedium,
          dateTimePickerTextStyle: theme.textTheme.titleMedium,
          tabLabelTextStyle: theme.textTheme.labelMedium,
        ),
      ),
    );
  }
}

/// LaniAppShell installs its Material and Forui defaults after MaterialApp.
/// Tune the content there, keeping the user's chosen family and fallbacks.
class BuyerContentTheme extends StatelessWidget {
  const BuyerContentTheme({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final type = theme.textTheme;
    TextStyle? heading(TextStyle? style) => style?.copyWith(
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
      height: rtl ? 1.35 : 1.25,
    );
    TextStyle? body(TextStyle? style) => style?.copyWith(
      fontWeight: FontWeight.w400,
      letterSpacing: 0,
      height: rtl ? 1.5 : 1.4,
    );
    final text = type.copyWith(
      headlineMedium: heading(type.headlineMedium),
      headlineSmall: heading(type.headlineSmall),
      titleLarge: heading(type.titleLarge),
      titleMedium: heading(type.titleMedium),
      titleSmall: heading(type.titleSmall),
      bodyLarge: body(type.bodyLarge),
      bodyMedium: body(type.bodyMedium),
      bodySmall: body(type.bodySmall)?.copyWith(fontSize: 13),
    );
    final pack = context.theme;
    return FBasicTheme(
      platform: context.platformVariant,
      data: FThemeData(
        touch: context.platformVariant == FPlatformVariant.iOS,
        colors: pack.colors.copyWith(mutedForeground: scheme.onSurfaceVariant),
        typography: pack.typography,
        icons: pack.icons,
        style: pack.style,
      ),
      child: Theme(
        data: theme.copyWith(
          textTheme: text,
          primaryTextTheme: text,
          colorScheme: scheme.copyWith(
            surfaceContainerLow: scheme.surfaceContainerLowest,
          ),
        ),
        child: child,
      ),
    );
  }
}

/// Same scroll physics on iOS and Android.
class LaniBuyerScrollBehavior extends LaniScrollBehavior {
  const LaniBuyerScrollBehavior();
}
