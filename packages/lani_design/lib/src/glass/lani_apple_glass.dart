import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lani_design/src/surfaces.dart';
import 'package:lani_design/src/tokens.dart';

/// Pack glass policy (v2): always solid Lani / M3.
///
/// Real Apple Liquid Glass lives in app SwiftUI hosts only
/// (`NativeGlassTabBar` / `NativeGlassPane` / overlay) — never Fresnel panes.
abstract final class LaniAppleGlass {
  LaniAppleGlass._();

  /// Always false — pack widgets never paint Fresnel/optical glass.
  static bool get useOpticalGlass => false;

  /// Always false — pack panes stay solid; apps use NativeGlass*.
  static bool paneAllowed(BuildContext context) => false;

  static Color fill(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return dark ? LaniOcean.darkSurface : LaniOcean.surface;
  }

  static Color fillTinted(BuildContext context, Color tint) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Color.alphaBlend(
      tint.withValues(alpha: dark ? 0.22 : 0.14),
      fill(context),
    );
  }

  /// Pack blur is always off (no milky Impeller / Fresnel fake).
  static double blur(BuildContext context) => 0;

  /// Identity filter — kept for call-site compile compatibility.
  static ImageFilter lensFilter(BuildContext context) =>
      ImageFilter.blur(sigmaX: 0, sigmaY: 0);

  static BorderRadius get capsule => BorderRadius.circular(999);
  static BorderRadius get dock => BorderRadius.circular(34);

  static const List<BoxShadow> floatShadow = LaniSurfaces.elevationSoft;
}

/// Legacy scope marker (no longer wraps optical panes). Kept for API compat.
class LaniOpticalGlassScope extends InheritedWidget {
  const LaniOpticalGlassScope({super.key, required super.child});

  static bool isInside(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<LaniOpticalGlassScope>() !=
        null;
  }

  @override
  bool updateShouldNotify(LaniOpticalGlassScope oldWidget) => false;
}

/// Solid Lani panel (v2). Real iOS Liquid Glass = app SwiftUI hosts only.
class LaniAppleGlassPane extends StatelessWidget {
  const LaniAppleGlassPane({
    super.key,
    required this.child,
    this.borderRadius,
    this.tint,
    this.padding,
    this.interactive = false,
    this.circle = false,
  });

  final Widget child;
  final BorderRadius? borderRadius;
  final Color? tint;
  final EdgeInsetsGeometry? padding;
  final bool interactive;

  /// Circle wells (category / icon).
  final bool circle;

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? LaniAppleGlass.dock;
    final fill = tint == null
        ? LaniAppleGlass.fill(context)
        : LaniAppleGlass.fillTinted(context, tint!);

    return RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          shape: circle ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: circle ? null : radius,
          boxShadow: LaniSurfaces.elevationSoft,
        ),
        child: padding == null
            ? child
            : Padding(padding: padding!, child: child),
      ),
    );
  }
}

/// Floating tab bar shell. Prefer [NativeGlassTabBar] in the buyer app
/// (real iOS UiKitView when available; solid Lani on Android).
class LaniLiquidTabBar extends StatelessWidget {
  const LaniLiquidTabBar({
    super.key,
    required this.selectedIndex,
    required this.items,
    required this.onSelect,
    this.accentColor = LaniOcean.primary,
    this.compact = false,
  });

  final int selectedIndex;
  final List<LaniLiquidTabItem> items;
  final ValueChanged<int> onSelect;
  final Color accentColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(14, 0, 14, bottom > 0 ? 8 : 12),
      child: LaniAppleGlassPane(
        interactive: true,
        borderRadius: LaniAppleGlass.dock,
        tint: accentColor,
        padding: EdgeInsets.symmetric(horizontal: 6, vertical: compact ? 4 : 8),
        child: SizedBox(
          height: compact ? 48 : 58,
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: _LiquidTabSlot(
                    item: items[i],
                    selected: i == selectedIndex,
                    accent: accentColor,
                    compact: compact,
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
    );
  }
}

class LaniLiquidTabItem {
  const LaniLiquidTabItem({
    required this.icon,
    required this.label,
    this.badge = 0,
  });

  final IconData icon;
  final String label;
  final int badge;
}

class _LiquidTabSlot extends StatelessWidget {
  const _LiquidTabSlot({
    required this.item,
    required this.selected,
    required this.accent,
    required this.onTap,
    required this.compact,
  });

  final LaniLiquidTabItem item;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? accent : LaniOcean.muted;
    return Semantics(
      button: true,
      selected: selected,
      label: item.badge > 0 ? '${item.label}, ${item.badge}' : item.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: EdgeInsets.symmetric(vertical: compact ? 4 : 6),
          decoration: BoxDecoration(
            borderRadius: LaniAppleGlass.capsule,
            color: selected
                ? accent.withValues(alpha: 0.16)
                : Colors.transparent,
            boxShadow: selected ? LaniSurfaces.elevationSoft : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Badge(
                isLabelVisible: item.badge > 0,
                backgroundColor: accent,
                label: Text(item.badge > 99 ? '99+' : '${item.badge}'),
                child: Icon(item.icon, size: compact ? 20 : 22, color: fg),
              ),
              if (!compact) ...[
                const SizedBox(height: 2),
                Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: fg,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
