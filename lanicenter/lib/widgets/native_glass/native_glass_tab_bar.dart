import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:fresnel/fresnel.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/widgets/native_glass/lani_liquid_glass_gate.dart';
import 'package:lanicenter/widgets/shell/lani_fab_nav.dart';

/// Shell bottom nav.
///
/// - **iOS 26+:** Fresnel [GlassTabBar] — Flutter counterpart of SwiftUI’s
///   liquid-glass `TabView` dock (jelly capsule that refracts feed content).
///   Native `UiKitView` glass cannot sample Flutter pixels behind it, so it
///   looked “missing”; Fresnel glass samples the scene correctly.
/// - **Android / older iOS:** solid [LaniFabNav] (Material 3 / Lani design).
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

  static const double barHeight = LaniFabNav.barHeight;
  static const double sideInset = 16;

  static double systemBottomInset(BuildContext context) =>
      LaniFabNav.systemBottomInset(context);

  static double statusTopInset(BuildContext context) =>
      LaniFabNav.statusTopInset(context);

  static double reservedHeight(BuildContext context) =>
      LaniFabNav.reservedHeight(context) + 12;

  static double contentBottomPadding(BuildContext context) =>
      LaniFabNav.contentBottomPadding(context);

  static double dockTopFromBottom(BuildContext context) =>
      reservedHeight(context);

  bool get _useJellyGlass {
    if (forceFlutterFallback || kIsWeb) return false;
    try {
      if (!Platform.isIOS) return false;
    } catch (_) {
      return false;
    }
    return LaniLiquidGlassGate.useRealAppleGlass;
  }

  @override
  Widget build(BuildContext context) {
    if (_useJellyGlass) {
      return _FresnelJellyTabBar(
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

class _FresnelJellyTabBar extends StatelessWidget {
  const _FresnelJellyTabBar({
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

  List<GlassTab> get _tabs {
    final l = labels;
    if (classified) {
      return [
        GlassTab(
          icon: const GlassSymbol('house', fallback: FLucideIcons.house),
          selectedIcon: const GlassSymbol(
            'house.fill',
            fallback: FLucideIcons.house,
          ),
          label: l.home,
        ),
        GlassTab(
          icon: const GlassSymbol('play.rectangle', fallback: FLucideIcons.play),
          selectedIcon: const GlassSymbol(
            'play.rectangle.fill',
            fallback: FLucideIcons.play,
          ),
          label: l.videos,
        ),
        GlassTab(
          icon: const GlassSymbol('plus.circle', fallback: FLucideIcons.plus),
          selectedIcon: const GlassSymbol(
            'plus.circle.fill',
            fallback: FLucideIcons.plus,
          ),
          label: l.sell,
        ),
        GlassTab(
          icon: const GlassSymbol('heart', fallback: FLucideIcons.heart),
          selectedIcon: const GlassSymbol(
            'heart.fill',
            fallback: FLucideIcons.heart,
          ),
          label: l.wishlist,
        ),
        GlassTab(
          icon: const GlassSymbol('person', fallback: FLucideIcons.user),
          selectedIcon: const GlassSymbol(
            'person.fill',
            fallback: FLucideIcons.userRound,
          ),
          label: l.profile,
        ),
      ];
    }
    return [
      GlassTab(
        icon: const GlassSymbol('house', fallback: FLucideIcons.house),
        selectedIcon: const GlassSymbol(
          'house.fill',
          fallback: FLucideIcons.house,
        ),
        label: l.home,
      ),
      GlassTab(
        icon: const GlassSymbol(
          'square.grid.2x2',
          fallback: FLucideIcons.layoutGrid,
        ),
        selectedIcon: const GlassSymbol(
          'square.grid.2x2.fill',
          fallback: FLucideIcons.layoutDashboard,
        ),
        label: l.categories,
      ),
      GlassTab(
        icon: const GlassSymbol('tag', fallback: FLucideIcons.badgePercent),
        selectedIcon: const GlassSymbol(
          'tag.fill',
          fallback: FLucideIcons.badgePercent,
        ),
        label: l.deals,
      ),
      GlassTab(
        icon: Badge(
          isLabelVisible: cartCount > 0,
          label: Text(cartCount > 99 ? '99+' : '$cartCount'),
          child: const GlassSymbol('cart', fallback: FLucideIcons.shoppingCart),
        ),
        selectedIcon: Badge(
          isLabelVisible: cartCount > 0,
          label: Text(cartCount > 99 ? '99+' : '$cartCount'),
          child: const GlassSymbol(
            'cart.fill',
            fallback: FLucideIcons.shoppingBag,
          ),
        ),
        label: l.cart,
      ),
      GlassTab(
        icon: const GlassSymbol('person', fallback: FLucideIcons.user),
        selectedIcon: const GlassSymbol(
          'person.fill',
          fallback: FLucideIcons.userRound,
        ),
        label: l.profile,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final bottom = NativeGlassTabBar.systemBottomInset(context);
    final index = selectedIndex.clamp(0, _tabs.length - 1);
    // Apple HIG: liquid glass capsule dock floating over content.
    return GlassTabBar(
      tabs: _tabs,
      currentIndex: index,
      onTabSelected: (i) {
        HapticFeedback.selectionClick();
        onSelect(i);
      },
      minimizeBehavior: GlassTabBarMinimizeBehavior.onScrollDown,
      glass: Glass.regular.interactive(),
      shape: GlassShape.capsule,
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottom + 10),
      spacing: 8,
    );
  }
}
