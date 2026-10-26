import 'dart:io' show Platform;
import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/widgets/native_glass/wnm_liquid_glass.dart';
import 'package:lanicenter/widgets/native_glass/wnm_tab/loupe_tab_bar.dart';
import 'package:lanicenter/widgets/shell/lani_fab_nav.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';

/// Shell bottom nav.
///
/// Real jelly: vendored [LoupeTabBar] inside one [LiquidGlassLayer] +
/// [LiquidGlassBlendGroup] (liquid_glass_renderer example). Forced LTR layout
/// math with RTL-reversed tabs so the loupe tracks the visible icons.
class NativeGlassTabBar extends StatelessWidget {
  const NativeGlassTabBar({
    super.key,
    required this.selectedIndex,
    required this.cartCount,
    required this.labels,
    required this.onSelect,
    this.wishlistCount = 0,
    this.accentColor = LaniOcean.primary,
    this.classified = false,
    this.forceFlutterFallback = false,
  });

  final int selectedIndex;
  final int cartCount;
  final int wishlistCount;
  final LaniFabNavLabels labels;
  final ValueChanged<int> onSelect;
  final Color accentColor;
  final bool classified;
  final bool forceFlutterFallback;

  static const double barHeight = 62;
  static const double sideInset = 16;

  static double systemBottomInset(BuildContext context) =>
      LaniFabNav.systemBottomInset(context);

  static double statusTopInset(BuildContext context) =>
      LaniFabNav.statusTopInset(context);

  static double reservedHeight(BuildContext context) =>
      barHeight + systemBottomInset(context) + 22;

  static double contentBottomPadding(BuildContext context) =>
      reservedHeight(context) + 8;

  static double dockTopFromBottom(BuildContext context) =>
      reservedHeight(context);

  bool get _useJellyGlass {
    if (forceFlutterFallback || kIsWeb) return false;
    try {
      if (!(Platform.isIOS || Platform.isAndroid || Platform.isMacOS)) {
        return false;
      }
    } catch (_) {
      return false;
    }
    return WnmLiquidGlass.enabled;
  }

  @override
  Widget build(BuildContext context) {
    if (_useJellyGlass) {
      return _WnmLoupeDock(
        selectedIndex: selectedIndex,
        cartCount: cartCount,
        wishlistCount: wishlistCount,
        labels: labels,
        onSelect: onSelect,
        accentColor: accentColor,
        classified: classified,
      );
    }
    return LaniFabNav(
      selectedIndex: selectedIndex,
      cartCount: cartCount,
      wishlistCount: wishlistCount,
      labels: labels,
      onSelect: onSelect,
      accentColor: accentColor,
      classified: classified,
    );
  }
}

class _WnmLoupeDock extends StatelessWidget {
  const _WnmLoupeDock({
    required this.selectedIndex,
    required this.cartCount,
    required this.wishlistCount,
    required this.labels,
    required this.onSelect,
    required this.accentColor,
    required this.classified,
  });

  final int selectedIndex;
  final int cartCount;
  final int wishlistCount;
  final LaniFabNavLabels labels;
  final ValueChanged<int> onSelect;
  final Color accentColor;
  final bool classified;

  List<BottomBarTab> _logicalTabs() {
    final l = labels;
    if (classified) {
      return [
        BottomBarTab(icon: CupertinoIcons.house_fill, label: l.home),
        BottomBarTab(icon: CupertinoIcons.play_rectangle_fill, label: l.videos),
        BottomBarTab(icon: CupertinoIcons.plus_circle_fill, label: l.sell),
        BottomBarTab(icon: CupertinoIcons.heart_fill, label: l.wishlist),
        BottomBarTab(icon: CupertinoIcons.person_fill, label: l.profile),
      ];
    }
    return [
      BottomBarTab(icon: CupertinoIcons.house_fill, label: l.home),
      BottomBarTab(
        icon: CupertinoIcons.square_grid_2x2_fill,
        label: l.categories,
      ),
      BottomBarTab(icon: CupertinoIcons.tag_fill, label: l.deals),
      BottomBarTab(icon: CupertinoIcons.cart_fill, label: l.cart),
      BottomBarTab(icon: CupertinoIcons.person_fill, label: l.profile),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final bottom = NativeGlassTabBar.systemBottomInset(context);
    final brightness = Theme.of(context).brightness;
    final logical = _logicalTabs();
    final index = selectedIndex.clamp(0, logical.length - 1);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    // LoupeTabBar slot math is LTR-only. Keep Home on the trailing edge in RTL
    // by reversing the tab list under an LTR Directionality.
    final tabs = rtl ? logical.reversed.toList() : logical;
    final visualIndex = rtl ? (logical.length - 1 - index) : index;
    final fake = !ImageFilter.isShaderFilterSupported;

    if (kDebugMode) {
      // ignore: avoid_print
      print(
        '[Lani] wnm-dock fake=$fake shaderFilters='
        '${ImageFilter.isShaderFilterSupported} rtl=$rtl',
      );
    }

    return CupertinoTheme(
      data: CupertinoThemeData(
        brightness: brightness,
        primaryColor: accentColor,
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, 0, 12, bottom + 8),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: LiquidGlassLayer(
            // Clear-leaning regular glass so the feed refracts through the rim
            // (milky tintAmount washed out the jelly in the CleanShot).
            settings: LiquidGlassSettings.ios27Regular(
              brightness: brightness,
              tintAmount: 0.12,
            ),
            defaultAppearance: LiquidGlassAppearance.ios27Regular(
              brightness: brightness,
            ),
            fake: fake,
            child: LiquidGlassBlendGroup(
              blend: 5,
              child: LoupeTabBar(
                tabs: tabs,
                selectedIndex: visualIndex,
                onSelected: (i) {
                  onSelect(rtl ? logical.length - 1 - i : i);
                },
                tint: accentColor,
                tintBrightness: brightness,
                fake: fake,
                shadows: WnmLiquidGlass.dockShadows,
                height: NativeGlassTabBar.barHeight,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
