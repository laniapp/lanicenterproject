import 'package:flutter/material.dart';
import 'package:lani_design/src/tokens.dart';

/// Material 3 ColorScheme merged with Lani brand tokens.
///
/// Built from [ColorScheme.fromSeed] with [DynamicSchemeVariant.fidelity] so
/// tonal roles match https://m3.material.io/styles/color — primary stays Lani
/// Ocean (or supplier/staff/POS seed); surface containers keep M3 depth instead
/// of being flattened. Page chrome uses Lani canvas; white is reserved for
/// cards/sheets via [surfaceContainerLowest] + cardTheme.
abstract final class LaniM3 {
  LaniM3._();

  /// Soft M3 shape family — aligned with m3.material.io shape scale
  /// (extraSmall→extraLarge) + full for pills/stadium CTAs.
  static const double radiusXs = 8; // small / extraSmall
  static const double radiusSm = 12; // medium
  static const double radiusMd = 16; // large
  static const double radiusLg = 28; // extraLarge
  static const double radiusFull = 999;

  static RoundedRectangleBorder shape(double r) =>
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(r));

  /// Light scheme: Lani brand primary + M3 fidelity tonal surface containers.
  static ColorScheme light({Color? seed}) {
    final primary = seed ?? LaniBrandTokens.primary;
    final accent = LaniBrandTokens.accent;
    final soft = LaniBrandTokens.primarySoft;
    final soft2 = LaniBrandTokens.primarySoft2;
    final deep = LaniBrandTokens.primaryDeep;

    final seeded = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.light,
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
    );

    return seeded.copyWith(
      primary: primary,
      onPrimary: LaniOcean.onPrimary,
      // Brand containers when seed containers wash out; else keep tonal.
      primaryContainer: soft2,
      onPrimaryContainer: deep,
      secondary: accent,
      onSecondary: LaniOcean.onPrimary,
      // Keep seeded secondaryContainer for M3 selected pills (nav/chips/tabs).
      secondaryContainer: seeded.secondaryContainer,
      onSecondaryContainer: seeded.onSecondaryContainer,
      tertiary: accent,
      onTertiary: LaniOcean.onPrimary,
      tertiaryContainer: soft,
      onTertiaryContainer: deep,
      error: LaniOcean.danger,
      onError: LaniOcean.onPrimary,
      errorContainer: seeded.errorContainer,
      onErrorContainer: seeded.onErrorContainer,
      // Page chrome = canvas; white only on explicit cards/sheets.
      surface: LaniOcean.canvas,
      onSurface: LaniOcean.ink,
      onSurfaceVariant: LaniOcean.ink2,
      // M3 tone-based surfaces — preserve hierarchy from seed.
      surfaceDim: seeded.surfaceDim,
      surfaceBright: LaniOcean.surface,
      surfaceContainerLowest: LaniOcean.surface,
      surfaceContainerLow: seeded.surfaceContainerLow,
      surfaceContainer: seeded.surfaceContainer,
      surfaceContainerHigh: seeded.surfaceContainerHigh,
      surfaceContainerHighest: seeded.surfaceContainerHighest,
      outline: seeded.outline,
      outlineVariant: seeded.outlineVariant,
      shadow: const Color(0xFF000000),
      scrim: const Color(0xFF000000),
      inverseSurface: seeded.inverseSurface,
      onInverseSurface: seeded.onInverseSurface,
      inversePrimary: seeded.inversePrimary,
      surfaceTint: primary,
      primaryFixed: seeded.primaryFixed,
      primaryFixedDim: seeded.primaryFixedDim,
      onPrimaryFixed: seeded.onPrimaryFixed,
      onPrimaryFixedVariant: seeded.onPrimaryFixedVariant,
      secondaryFixed: seeded.secondaryFixed,
      secondaryFixedDim: seeded.secondaryFixedDim,
      onSecondaryFixed: seeded.onSecondaryFixed,
      onSecondaryFixedVariant: seeded.onSecondaryFixedVariant,
      tertiaryFixed: seeded.tertiaryFixed,
      tertiaryFixedDim: seeded.tertiaryFixedDim,
      onTertiaryFixed: seeded.onTertiaryFixed,
      onTertiaryFixedVariant: seeded.onTertiaryFixedVariant,
    );
  }

  /// Dark scheme — brand primary on M3 fidelity dark tonal canvas
  /// (matches m3.material.io dark docs feel).
  static ColorScheme dark({Color? seed}) {
    final primary = seed ?? LaniBrandTokens.darkPrimary;
    final seeded = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.dark,
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
    );
    return seeded.copyWith(
      primary: primary,
      onPrimary: LaniOcean.onPrimary,
      primaryContainer: seeded.primaryContainer,
      onPrimaryContainer: seeded.onPrimaryContainer,
      secondary: LaniBrandTokens.accent,
      secondaryContainer: seeded.secondaryContainer,
      onSecondaryContainer: seeded.onSecondaryContainer,
      error: LaniOcean.danger,
      surface: seeded.surface,
      onSurface: seeded.onSurface,
      onSurfaceVariant: seeded.onSurfaceVariant,
      surfaceDim: seeded.surfaceDim,
      surfaceBright: seeded.surfaceBright,
      surfaceContainerLowest: seeded.surfaceContainerLowest,
      surfaceContainerLow: seeded.surfaceContainerLow,
      surfaceContainer: seeded.surfaceContainer,
      surfaceContainerHigh: seeded.surfaceContainerHigh,
      surfaceContainerHighest: seeded.surfaceContainerHighest,
      outline: seeded.outline,
      outlineVariant: seeded.outlineVariant,
      inverseSurface: seeded.inverseSurface,
      onInverseSurface: seeded.onInverseSurface,
      inversePrimary: seeded.inversePrimary,
      surfaceTint: primary,
    );
  }
}
