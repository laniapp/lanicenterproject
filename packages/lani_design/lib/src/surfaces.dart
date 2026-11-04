import 'package:flutter/material.dart';

import 'glass/lani_apple_materials.dart';
import 'spacing.dart';
import 'tokens.dart';

/// Single surface language for the whole app.
///
/// **No outlines** — soft fill + shadow only. Selected = brand tint, never a
/// stroke. Screens compose kit widgets; never hand-roll border/shadow combos.
abstract final class LaniSurfaces {
  LaniSurfaces._();

  static BorderRadius get radius =>
      BorderRadius.circular(LaniSpace.radiusXl);

  /// Light grouped-section lift (Android M3 surfaceContainer feel).
  static const List<BoxShadow> elevationSoft = [
    BoxShadow(
      color: Color(0x0A000000),
      blurRadius: 8,
      offset: Offset(0, 2),
    ),
  ];

  /// Soft M3 elevation — alias of [elevationSoft] for uniform kit lifts.
  static const List<BoxShadow> elevation = elevationSoft;

  /// Page/sheet fill for the current brightness.
  static Color fillOf(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return dark ? LaniOcean.darkSurface : LaniOcean.surface;
  }

  /// Raised card fill. One step above [fillOf] in dark mode.
  static Color raisedOf(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return dark ? LaniOcean.darkSurface2 : LaniOcean.surface;
  }

  /// Opaque content cards (product tiles, list sections) — borderless.
  static BoxDecoration card({
    bool selected = false,
    Color? color,
  }) {
    return BoxDecoration(
      color: selected
          ? LaniBrandTokens.primarySoft
          : (color ?? LaniAppleMaterials.secondaryGrouped),
      borderRadius: BorderRadius.circular(LaniSpace.radiusMd),
      boxShadow: elevationSoft,
    );
  }

  /// M3 filled card — surfaceContainerLowest; selected = secondaryContainer.
  static BoxDecoration cardM3(
    ColorScheme scheme, {
    bool selected = false,
  }) {
    return card(
      selected: selected,
      color: selected
          ? scheme.secondaryContainer
          : scheme.surfaceContainerLowest,
    );
  }

  /// Inset grouped list section — borderless soft fill.
  static BoxDecoration groupedSection({bool selected = false}) {
    return BoxDecoration(
      color: selected
          ? LaniBrandTokens.primarySoft
          : LaniAppleMaterials.secondaryGrouped,
      borderRadius:
          BorderRadius.circular(LaniAppleMaterials.materialTileRadius),
      boxShadow: elevationSoft,
    );
  }

  /// M3 grouped section — surfaceContainerLow; selected = secondaryContainer.
  static BoxDecoration groupedSectionM3(
    ColorScheme scheme, {
    bool selected = false,
  }) {
    return BoxDecoration(
      color: selected
          ? scheme.secondaryContainer
          : scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(LaniSpace.radiusMd),
      boxShadow: elevationSoft,
    );
  }

  /// Filled primary CTA — capsule + brand glow.
  static BoxDecoration primary({
    required Color color,
    bool enabled = true,
  }) {
    return BoxDecoration(
      color: enabled ? color : LaniOcean.muted.withValues(alpha: 0.35),
      borderRadius: BorderRadius.circular(999),
      boxShadow: enabled
          ? [
              BoxShadow(
                color: color.withValues(alpha: 0.28),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ]
          : null,
    );
  }

  /// Search / pill controls — soft white fill, no rim stroke.
  /// Prefer [searchFieldM3] when a [ColorScheme] is available.
  static BoxDecoration searchField({Color? color}) {
    return BoxDecoration(
      color: color ?? LaniOcean.surface,
      borderRadius: BorderRadius.circular(999),
      boxShadow: elevationSoft,
    );
  }

  /// M3 search bar fill from [ColorScheme] (surfaceContainerLowest).
  static BoxDecoration searchFieldM3(ColorScheme scheme) {
    return searchField(color: scheme.surfaceContainerLowest);
  }

  /// Compact chip / qty stepper — capsule, borderless.
  /// Unselected = white (lighter than canvas); selected = brand soft.
  static BoxDecoration chip({
    bool selected = false,
    Color? selectedColor,
    Color? unselectedColor,
  }) {
    return BoxDecoration(
      color: selected
          ? (selectedColor ??
              LaniBrandTokens.primary.withValues(alpha: 0.14))
          : (unselectedColor ?? LaniOcean.fieldFill),
      borderRadius: BorderRadius.circular(999),
      border: selected
          ? null
          : Border.all(color: LaniOcean.slateLine),
      boxShadow: elevationSoft,
    );
  }

  /// M3 filter/assist chip fills from [ColorScheme].
  static BoxDecoration chipM3(
    ColorScheme scheme, {
    bool selected = false,
  }) {
    return chip(
      selected: selected,
      selectedColor: scheme.secondaryContainer,
      unselectedColor: scheme.surfaceContainerHighest,
    );
  }

  /// Small controls (menu chips, category icons, quick actions).
  static BoxDecoration compact({
    bool selected = false,
    Color? selectedColor,
    Color? unselectedColor,
  }) {
    return BoxDecoration(
      color: selected
          ? (selectedColor ??
              LaniBrandTokens.primary.withValues(alpha: 0.12))
          : (unselectedColor ?? LaniOcean.fieldFill),
      borderRadius: BorderRadius.circular(LaniSpace.radiusMd),
      boxShadow: elevationSoft,
    );
  }

  /// M3 compact control fills from [ColorScheme].
  static BoxDecoration compactM3(
    ColorScheme scheme, {
    bool selected = false,
  }) {
    return compact(
      selected: selected,
      selectedColor: scheme.secondaryContainer,
      unselectedColor: scheme.surfaceContainerHighest,
    );
  }

  /// Soft info / promo banner — fill + shadow only (no outline).
  static BoxDecoration banner({
    required Color color,
    @Deprecated('Unused — banners are borderless soft fills') Color? borderColor,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: radius,
      boxShadow: elevationSoft,
    );
  }

  /// Image / media tiles — elevation only; clip content inside.
  static BoxDecoration mediaShell() {
    return BoxDecoration(
      borderRadius: radius,
      boxShadow: elevationSoft,
    );
  }

  /// Soft elevated panel (store rows, rating pills) — solid surface, never glass.
  static BoxDecoration panel({bool selected = false}) {
    return BoxDecoration(
      color: selected ? LaniBrandTokens.primarySoft : LaniOcean.surface,
      borderRadius: BorderRadius.circular(LaniSpace.radiusXl),
      boxShadow: elevationSoft,
    );
  }

  /// @nodoc Compatibility alias — prefer [panel] / [card].
  @Deprecated('Use LaniSurfaces.panel or card — Android has no Liquid Glass')
  static BoxDecoration glassCard({bool selected = false}) =>
      panel(selected: selected);

  /// Sheet / modal fill — soft top lift, no stroke.
  static BoxDecoration sheet() {
    return BoxDecoration(
      color: LaniOcean.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      boxShadow: elevationSoft,
    );
  }

  /// @nodoc Compatibility alias — prefer [sheet].
  @Deprecated('Use LaniSurfaces.sheet — Android has no Liquid Glass')
  static BoxDecoration glassSheet() => sheet();
}
