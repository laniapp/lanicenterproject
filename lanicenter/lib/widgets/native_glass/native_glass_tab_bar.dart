import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/widgets/native_glass/wnm_liquid_glass.dart';
import 'package:lanicenter/widgets/shell/lani_fab_nav.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';

/// Shell bottom nav.
///
/// - **iOS / Impeller:** [liquid_glass_renderer] jelly capsule (iOS 27-style).
/// - **Fallback:** solid [LaniFabNav] (web / forced off).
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
      return _WnmJellyTabBar(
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

class _WnmJellyTabBar extends StatelessWidget {
  const _WnmJellyTabBar({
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

  List<_TabSpec> get _tabs {
    final l = labels;
    if (classified) {
      return [
        _TabSpec(l.home, Icons.home_rounded),
        _TabSpec(l.videos, Icons.play_circle_outline_rounded),
        _TabSpec(l.sell, Icons.add_circle_outline_rounded),
        _TabSpec(l.wishlist, Icons.favorite_border_rounded, badge: wishlistCount),
        _TabSpec(l.profile, Icons.person_outline_rounded),
      ];
    }
    return [
      _TabSpec(l.home, Icons.home_rounded),
      _TabSpec(l.categories, Icons.grid_view_rounded),
      _TabSpec(l.deals, Icons.local_offer_outlined),
      _TabSpec(l.cart, Icons.shopping_cart_outlined, badge: cartCount),
      _TabSpec(l.profile, Icons.person_outline_rounded),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final bottom = NativeGlassTabBar.systemBottomInset(context);
    final brightness = Theme.of(context).brightness;
    final tabs = _tabs;
    final index = selectedIndex.clamp(0, tabs.length - 1);

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottom + 10),
      child: LiquidGlassLayer(
        settings: WnmLiquidGlass.settings(brightness, tint: 0.4),
        defaultAppearance: WnmLiquidGlass.appearance(
          brightness,
          tint: accentColor,
        ),
        child: LiquidGlass(
          shape: const LiquidRoundedSuperellipse(borderRadius: 34),
          shadows: WnmLiquidGlass.dockShadows,
          child: SizedBox(
            height: NativeGlassTabBar.barHeight,
            child: Row(
              children: [
                for (var i = 0; i < tabs.length; i++)
                  Expanded(
                    child: _TabButton(
                      spec: tabs[i],
                      selected: i == index,
                      accent: accentColor,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onSelect(i);
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TabSpec {
  const _TabSpec(this.label, this.icon, {this.badge = 0});
  final String label;
  final IconData icon;
  final int badge;
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.spec,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final _TabSpec spec;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? accent
        : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.72);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Badge(
              isLabelVisible: spec.badge > 0,
              label: Text(spec.badge > 99 ? '99+' : '${spec.badge}'),
              child: Icon(spec.icon, size: 22, color: color),
            ),
            const SizedBox(height: 2),
            Text(
              spec.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
