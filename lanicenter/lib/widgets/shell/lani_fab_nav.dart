// File: lib/widgets/shell/lani_fab_nav.dart — Material 3 NavigationBar + Lani.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lanicenter/core/theme/app_theme.dart';

/// Prefer [LaniBottomNav]; [LaniFabNav] kept for existing call sites.
typedef LaniBottomNav = LaniFabNav;
typedef LaniBottomNavLabels = LaniFabNavLabels;

/// Material 3 [NavigationBar] with Lani Ocean colors + system safe inset.
class LaniFabNav extends StatelessWidget {
  const LaniFabNav({
    super.key,
    required this.selectedIndex,
    required this.cartCount,
    required this.labels,
    required this.onSelect,
    this.wishlistCount = 0,
    this.accentColor = LaniOcean.primary,
    this.classified = false,
  });

  final int selectedIndex;
  final int cartCount;
  final int wishlistCount;
  final LaniFabNavLabels labels;
  final ValueChanged<int> onSelect;
  final Color accentColor;
  final bool classified;

  /// M3 NavigationBar content height (theme height). Safe inset separate.
  static const double barHeight = 80;

  static const double breath = 0;
  static const double minTopInset = 24;
  static const double minBottomInset = 16;
  static const double dockGap = 0;

  /// System chrome insets for the dock. Uses [viewPadding] only — never
  /// [MediaQueryData.padding], which grows with the keyboard and would inflate
  /// the bottom dock into a white band.
  static EdgeInsets viewInsetsOf(BuildContext context) {
    final mq = MediaQuery.of(context);
    var top = mq.viewPadding.top;
    var bottom = mq.viewPadding.bottom;
    var left = mq.viewPadding.left;
    var right = mq.viewPadding.right;

    if (top < 1 || bottom < 1) {
      final view = View.maybeOf(context);
      if (view != null) {
        final dpr = view.devicePixelRatio;
        final p = view.padding;
        if (top < 1) top = p.top / dpr;
        if (bottom < 1) bottom = p.bottom / dpr;
        if (left < 1) left = p.left / dpr;
        if (right < 1) right = p.right / dpr;
      }
    }

    if (top < 1) top = minTopInset;
    if (bottom < 1) bottom = minBottomInset;

    return EdgeInsets.only(
      left: left,
      top: top,
      right: right,
      bottom: bottom,
    );
  }

  static double systemBottomInset(BuildContext context) =>
      viewInsetsOf(context).bottom + breath;

  static double statusTopInset(BuildContext context) =>
      viewInsetsOf(context).top + breath;

  static double reservedHeight(BuildContext context) =>
      barHeight + systemBottomInset(context) + dockGap;

  static double contentBottomPadding(BuildContext context) {
    // Shell Column already owns the dock + gesture inset — only a soft gap.
    return 10;
  }

  static double dockTopFromBottom(BuildContext context) =>
      reservedHeight(context);

  static const double sideInset = 0;

  List<NavigationDestination> _destinations(BuildContext context) {
    final l = labels;
    Widget icon(IconData data, {int badge = 0}) {
      final child = Icon(data);
      if (badge <= 0) return child;
      return LaniCountBadge(
        count: badge,
        child: child,
      );
    }

    if (classified) {
      return [
        NavigationDestination(
          icon: icon(FLucideIcons.house),
          selectedIcon: icon(FLucideIcons.house),
          label: l.home,
        ),
        NavigationDestination(
          icon: icon(FLucideIcons.play),
          selectedIcon: icon(FLucideIcons.play),
          label: l.videos,
        ),
        NavigationDestination(
          icon: icon(FLucideIcons.plus),
          selectedIcon: icon(FLucideIcons.plus),
          label: l.sell,
        ),
        NavigationDestination(
          icon: icon(FLucideIcons.heart, badge: wishlistCount),
          selectedIcon: icon(FLucideIcons.heart, badge: wishlistCount),
          label: l.wishlist,
        ),
        NavigationDestination(
          icon: icon(FLucideIcons.user),
          selectedIcon: icon(FLucideIcons.user),
          label: l.profile,
        ),
      ];
    }
    return [
      NavigationDestination(
        icon: icon(FLucideIcons.house),
        selectedIcon: icon(FLucideIcons.house),
        label: l.home,
      ),
      NavigationDestination(
        icon: icon(FLucideIcons.layoutGrid),
        selectedIcon: icon(FLucideIcons.layoutDashboard),
        label: l.categories,
      ),
      NavigationDestination(
        icon: icon(FLucideIcons.badgePercent),
        selectedIcon: icon(FLucideIcons.badgePercent),
        label: l.deals,
      ),
      NavigationDestination(
        icon: icon(FLucideIcons.shoppingCart, badge: cartCount),
        selectedIcon: icon(FLucideIcons.shoppingBag, badge: cartCount),
        label: l.cart,
      ),
      NavigationDestination(
        icon: icon(FLucideIcons.user),
        selectedIcon: icon(FLucideIcons.userRound),
        label: l.profile,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final destinations = _destinations(context);
    final index = selectedIndex.clamp(0, destinations.length - 1);
    final bottom = LaniFabNav.systemBottomInset(context);
    final scheme = Theme.of(context).colorScheme;
    // Canvas (not stark white surface) — soft Lani page chrome.
    final barColor = LaniOcean.canvas;
    // m3.material.io NavigationBar — secondaryContainer selected pill.
    final pill = accentColor == LaniOcean.primary
        ? scheme.secondaryContainer
        : Color.alphaBlend(
            accentColor.withValues(alpha: 0.18),
            barColor,
          );
    final onPill = accentColor == LaniOcean.primary
        ? scheme.onSecondaryContainer
        : accentColor;
    final mq = MediaQuery.of(context);
    // NavigationBar wraps itself in SafeArea — zero bottom media so we own
    // the gesture inset once via outer Padding (kills Honor double white band).
    final bareMedia = mq.copyWith(
      padding: mq.padding.copyWith(bottom: 0),
      viewPadding: mq.viewPadding.copyWith(bottom: 0),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        systemNavigationBarColor: barColor,
        systemNavigationBarDividerColor: barColor,
        systemNavigationBarIconBrightness: Brightness.dark,
        systemNavigationBarContrastEnforced: false,
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
      ),
      child: NavigationBarTheme(
        data: NavigationBarTheme.of(context).copyWith(
          indicatorColor: pill,
          indicatorShape: const StadiumBorder(),
          backgroundColor: barColor,
          iconTheme: WidgetStateProperty.resolveWith((states) {
            final selected = states.contains(WidgetState.selected);
            return IconThemeData(
              color: selected ? onPill : scheme.onSurfaceVariant,
              size: 24,
            );
          }),
          labelTextStyle: WidgetStateProperty.resolveWith((states) {
            final selected = states.contains(WidgetState.selected);
            return TextStyle(
              color: selected ? onPill : scheme.onSurfaceVariant,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              fontSize: 12,
            );
          }),
        ),
        child: Material(
          color: barColor,
          elevation: 0,
          shadowColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          child: Padding(
            padding: EdgeInsets.only(bottom: bottom),
            child: MediaQuery(
              data: bareMedia,
              child: NavigationBar(
                selectedIndex: index,
                destinations: destinations,
                onDestinationSelected: (i) {
                  HapticFeedback.selectionClick();
                  onSelect(i);
                },
                backgroundColor: barColor,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                height: barHeight,
                labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class LaniFabNavLabels {
  const LaniFabNavLabels({
    required this.home,
    required this.categories,
    required this.cart,
    required this.wishlist,
    required this.profile,
    this.deals = 'Deals',
    this.videos = 'Videos',
    this.sell = 'Sell',
  });

  final String home;
  final String categories;
  final String cart;
  final String wishlist;
  final String profile;
  final String deals;
  final String videos;
  final String sell;
}
