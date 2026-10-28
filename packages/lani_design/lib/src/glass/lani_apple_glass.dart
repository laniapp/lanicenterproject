import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:fresnel/fresnel.dart';
import 'package:lani_design/src/glass/lani_impeller_glass_gate.dart';
import 'package:lani_design/src/surfaces.dart';
import 'package:lani_design/src/tokens.dart';

/// Optical tokens for **real** Apple Liquid Glass (iOS 26+ only).
///
/// Android never gets optical glass — use solid Lani / M3 surfaces.
abstract final class LaniAppleGlass {
  LaniAppleGlass._();

  /// True only when real Apple Liquid Glass is available (iOS 26+).
  /// Prefer SwiftUI hosts (`NativeGlass*`) over Fresnel for production chrome.
  static bool get useOpticalGlass {
    if (kIsWeb) return false;
    if (defaultTargetPlatform != TargetPlatform.iOS) return false;
    if (LaniImpellerGlassGate.nativeGlassOverride == true) return true;
    return Fresnel.capabilities.hasNativeGlass;
  }

  /// A new pane is allowed only outside an existing pane.
  /// Prefer app `NativeGlassPane` (SwiftUI). Fresnel nesting still forbidden.
  static bool paneAllowed(BuildContext context) =>
      useOpticalGlass && !LaniOpticalGlassScope.isInside(context);

  static Color fill(BuildContext context) {
    if (!useOpticalGlass) return LaniOcean.surface;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return dark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.34);
  }

  static Color fillTinted(BuildContext context, Color tint) {
    if (!useOpticalGlass) return LaniOcean.surface;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Color.alphaBlend(
      tint.withValues(alpha: dark ? 0.20 : 0.16),
      fill(context),
    );
  }

  /// Gaussian sigma under the refraction shader / lens.
  static double blur(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return 0;
    if (!useOpticalGlass) return 0;
    // Matched to fresnel_shader’s hardware blur band for “slab” thickness.
    return 28;
  }

  /// Blur + mild contrast (lens body). Edge refraction lives in fresnel’s frag
  /// shader when using [GlassSurface]; this filter supports local panes.
  static ImageFilter lensFilter(BuildContext context) {
    final sigma = blur(context);
    final blurFilter = ImageFilter.blur(
      sigmaX: sigma,
      sigmaY: sigma,
      tileMode: TileMode.clamp,
    );
    const matrix = ColorFilter.matrix(<double>[
      1.06,
      0.00,
      0.00,
      0,
      4,
      0.00,
      1.06,
      0.00,
      0,
      4,
      0.00,
      0.00,
      1.08,
      0,
      6,
      0,
      0,
      0,
      1,
      0,
    ]);
    return ImageFilter.compose(outer: blurFilter, inner: matrix);
  }

  static BorderRadius get capsule => BorderRadius.circular(999);
  static BorderRadius get dock => BorderRadius.circular(34);

  static const List<BoxShadow> floatShadow = LaniSurfaces.elevationSoft;
}

/// Marks a subtree that already hosts a [LaniAppleGlassPane].
///
/// Descendants must stay solid — fresnel throws if a [GlassSurface] is nested.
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

/// Multi-layer panel. On iOS 26+ prefers fresnel [GlassSurface] (real Apple
/// material). On Android / older iOS → solid Lani (never fake Impeller glass).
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

  /// Use [GlassShape.circle] (SwiftUI category / icon wells).
  final bool circle;

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? LaniAppleGlass.dock;
    final optical = LaniAppleGlass.useOpticalGlass;

    // Prefer fresnel GlassSurface — real Apple material on iOS 26+.
    if (optical) {
      final r = radius.topLeft.x;
      // Capsule for pills. Circle for icon wells. Else rounded rect cards.
      final GlassShape shape = circle
          ? GlassShape.circle
          : (r >= 100 ? GlassShape.capsule : GlassShape.rounded(r));
      var glass = Glass.regular;
      if (tint != null) {
        glass = glass.tinted(tint!.withValues(alpha: 0.20));
      }
      if (interactive) glass = glass.interactive();

      return LaniOpticalGlassScope(
        child: RepaintBoundary(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: circle ? null : radius,
              shape: circle ? BoxShape.circle : BoxShape.rectangle,
              boxShadow: LaniAppleGlass.floatShadow,
            ),
            child: GlassSurface(
              glass: glass,
              shape: shape,
              child: padding == null
                  ? child
                  : Padding(padding: padding!, child: child),
            ),
          ),
        ),
      );
    }

    // Solid chrome — no fake milky blur when optical glass is unavailable.
    // Soft fill + shadow only (no rim stroke) — matches LaniSurfaces contract.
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
