// File: lib/widgets/shell/lani_fab_nav.dart — floating Lani dock (shared iOS + Android).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lanicenter/core/theme/app_theme.dart';

/// Prefer [LaniBottomNav]; [LaniFabNav] kept for existing call sites.
typedef LaniBottomNav = LaniFabNav;
typedef LaniBottomNavLabels = LaniFabNavLabels;

/// Floating dock shared by iOS and Android. Selected tab sits in a soft brand well.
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

  /// Icon+label row only — gesture inset is applied separately (never doubled).
  static const double barHeight = 64;

  static const double breath = 0;
  static const double minTopInset = 24;
  /// Only used when the device reports no gesture inset.
  static const double minBottomInset = 0;
  static const double dockGap = 12;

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

  /// Cap OEM-inflated gesture insets. 34pt fits the iOS home indicator.
  static const double maxBottomInset = 34;

  static double systemBottomInset(BuildContext context) {
    final raw = viewInsetsOf(context).bottom;
    // Same cap on iOS and Android. Home indicator fits; OEM double-insets do not.
    return raw.clamp(0.0, maxBottomInset) + breath;
  }

  static double statusTopInset(BuildContext context) =>
      viewInsetsOf(context).top + breath;

  static double _bottomSpace(BuildContext context) {
    final inset = systemBottomInset(context);
    return inset + (inset > 0 ? LaniSpace.sm : dockGap);
  }

  static double reservedHeight(BuildContext context) =>
      barHeight + _bottomSpace(context);

  static double contentBottomPadding(BuildContext context) {
    // Floating dock overlays the body — scroll content needs this inset.
    return reservedHeight(context) + 8;
  }

  static double dockTopFromBottom(BuildContext context) =>
      reservedHeight(context);

  static const double sideInset = 0;

  List<_DockItem> _items() {
    final l = labels;
    if (classified) {
      return [
        _DockItem(FLucideIcons.house, l.home),
        _DockItem(FLucideIcons.play, l.videos),
        _DockItem(FLucideIcons.plus, l.sell),
        _DockItem(FLucideIcons.heart, l.wishlist, badge: wishlistCount),
        _DockItem(FLucideIcons.user, l.profile),
      ];
    }
    return [
      _DockItem(FLucideIcons.house, l.home),
      _DockItem(FLucideIcons.layoutGrid, l.categories),
      _DockItem(FLucideIcons.badgePercent, l.deals),
      _DockItem(FLucideIcons.shoppingBag, l.cart, badge: cartCount),
      _DockItem(FLucideIcons.userRound, l.profile),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final items = _items();
    final index = selectedIndex.clamp(0, items.length - 1);
    final scheme = Theme.of(context).colorScheme;

    final overlay = LaniColors.overlayOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay.copyWith(
        systemNavigationBarColor: LaniOcean.surface,
        systemNavigationBarDividerColor: LaniOcean.surface,
      ),
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(12, 0, 12, _bottomSpace(context)),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: LaniOcean.surface,
            borderRadius: BorderRadius.circular(LaniSpace.radius2xl),
            boxShadow: LaniSurfaces.elevationSoft,
          ),
          child: SizedBox(
            height: barHeight,
            child: Padding(
              padding: const EdgeInsets.all(LaniSpace.xs),
              child: Row(
                children: [
                  for (var i = 0; i < items.length; i++)
                    Expanded(
                      child: _DockTab(
                        item: items[i],
                        selected: i == index,
                        accent: accentColor,
                        muted: scheme.onSurfaceVariant,
                        onTap: () => onSelect(i),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DockItem {
  const _DockItem(this.icon, this.label, {this.badge = 0});

  final IconData icon;
  final String label;
  final int badge;
}

class _DockTab extends StatelessWidget {
  const _DockTab({
    required this.item,
    required this.selected,
    required this.accent,
    required this.muted,
    required this.onTap,
  });

  final _DockItem item;
  final bool selected;
  final Color accent;
  final Color muted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? accent : muted;
    final inherited = DefaultTextStyle.of(context).style;
    final reduced = LaniMotion.reduced(context);
    final icon = AnimatedScale(
      scale: selected ? 1 : 0.9,
      duration: reduced ? Duration.zero : LaniMotion.pressRelease,
      curve: LaniMotion.easeOut,
      child: Icon(item.icon, size: 22, color: color),
    );
    return Semantics(
      button: true,
      selected: selected,
      excludeSemantics: true,
      onTap: onTap,
      label: item.badge > 0 ? '${item.label}, ${item.badge}' : item.label,
      child: LaniSpringTap(
        onTap: onTap,
        child: AnimatedContainer(
          duration: reduced ? Duration.zero : LaniMotion.pressRelease,
          curve: LaniMotion.emphasized,
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: 0.08)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(LaniSpace.radiusXl),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (item.badge > 0)
                LaniCountBadge(count: item.badge, child: icon)
              else
                icon,
              const SizedBox(height: 2),
              AnimatedDefaultTextStyle(
                duration: reduced ? Duration.zero : LaniMotion.fast,
                curve: LaniMotion.easeOut,
                style: inherited.copyWith(
                  fontSize: 11,
                  height: 1.25,
                  letterSpacing: 0,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: color,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(item.label, maxLines: 1),
                  ),
                ),
              ),
            ],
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
