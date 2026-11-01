import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:lani_design/src/glass/lani_apple_glass.dart';
import 'package:lani_design/src/glass/lani_glass.dart';
import 'package:lani_design/src/kit/lani_apple_components.dart';
import 'package:lani_design/src/kit/lani_directional_icons.dart';
import 'package:lani_design/src/motion/lani_motion.dart';
import 'package:lani_design/src/motion/lani_springs.dart';
import 'package:lani_design/src/surfaces.dart';
import 'package:lani_design/src/tokens.dart';

/// Telegram-feel interaction defaults (Ocean brand preserved).
///
/// Inspired by Telegram Android ActionBar / BottomSheet / cell press springs —
/// reimplemented in Flutter; not a port of GPL Java sources.
///
/// Press timings and scale are aliases of [LaniMotion] / [LaniGesture] so every
/// app stays on one Telegram-calibrated token set.
abstract final class LaniTgFeel {
  static const Duration press = LaniMotion.press;
  static const Duration release = LaniMotion.pressRelease;
  static const Curve spring = LaniCurves.easeOutBack;
  static const double pressScale = LaniGesture.pressScale;
  static const double sheetRadius = LaniGlass.sheetRadius; // 34 Liquid Glass
  static const double cellMinHeight = 44;
  static const double cellMinHeightDense = 40;
}

/// Spring press — Telegram-like overshoot on release (alias of [LaniTapScale]).
class LaniSpringTap extends StatelessWidget {
  const LaniSpringTap({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.enabled = true,
    this.scale = LaniTgFeel.pressScale,
    this.haptic = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool enabled;
  final double scale;
  final bool haptic;

  @override
  Widget build(BuildContext context) {
    return LaniTapScale(
      onTap: onTap,
      onLongPress: onLongPress,
      enabled: enabled,
      scale: scale,
      haptic: haptic,
      child: child,
    );
  }
}

/// Full-width pill CTA — delegates to [LaniAppleButton] filled capsule.
class LaniSpringButton extends StatelessWidget {
  const LaniSpringButton({
    super.key,
    required this.label,
    this.onPress,
    this.expand = true,
    this.icon,
  });

  final String label;
  final VoidCallback? onPress;
  final bool expand;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return LaniAppleButton(
      label: label,
      onPress: onPress,
      expand: expand,
      icon: icon,
      style: LaniAppleButtonStyle.filled,
    );
  }
}

/// Sheet chrome: grabber + rounded top (Telegram BottomSheet silhouette).
class LaniSheetFrame extends StatelessWidget {
  const LaniSheetFrame({
    super.key,
    required this.child,
    this.title,
    this.onClose,
    this.padding = const EdgeInsets.fromLTRB(16, 0, 16, 16),

    /// When false, sheet height follows content (capped by parent max).
    /// Use for short pickers so they are not stretched to [mainAxisMaxRatio].
    this.expandBody = true,
  });

  final Widget child;
  final String? title;
  final VoidCallback? onClose;
  final EdgeInsetsGeometry padding;
  final bool expandBody;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final header = <Widget>[
      const SizedBox(height: 8),
      const LaniAppleGrabber(),
      if (title != null) ...[
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 8, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title!,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                    // Negative tracking breaks Arabic/Kurdish glyph joining.
                    letterSpacing: rtl ? 0 : -0.3,
                    color: LaniBrandTokens.primary,
                  ),
                ),
              ),
              if (onClose != null)
                LaniSpringTap(
                  onTap: onClose,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Icon(
                      FLucideIcons.x,
                      size: 20,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ] else
        const SizedBox(height: 4),
    ];

    // Opaque from the first frame. A fade-in left the seller form
    // see-through over the profile menu.
    return _LaniSheetSurface(
      child: ClipRRect(
        borderRadius: LaniGlass.sheetBorderRadius,
        child: SafeArea(
          top: false,
          bottom: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final bounded =
                  constraints.hasBoundedHeight &&
                  constraints.maxHeight.isFinite &&
                  constraints.maxHeight < double.infinity;
              final body = Padding(padding: padding, child: child);
              if (!bounded || !expandBody) {
                if (!bounded) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [...header, body],
                  );
                }
                // Title and close stay pinned. Only the sheet body scrolls.
                final headerExtent = title != null ? 73.0 : 17.0;
                return ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: constraints.maxHeight),
                  child: CustomScrollView(
                    shrinkWrap: true,
                    physics: const ClampingScrollPhysics(),
                    slivers: [
                      SliverPersistentHeader(
                        pinned: true,
                        delegate: _PinnedSheetHeader(
                          extent: headerExtent,
                          color: LaniSurfaces.fillOf(context),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: header,
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(child: body),
                    ],
                  ),
                );
              }
              return SizedBox(
                height: constraints.maxHeight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...header,
                    Expanded(child: body),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Keeps the sheet title and close control fixed while the body scrolls.
class _PinnedSheetHeader extends SliverPersistentHeaderDelegate {
  _PinnedSheetHeader({
    required this.extent,
    required this.color,
    required this.child,
  });

  final double extent;
  final Color color;
  final Widget child;

  @override
  double get minExtent => extent;

  @override
  double get maxExtent => extent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return ColoredBox(
      color: color,
      child: SizedBox(
        height: extent,
        width: double.infinity,
        child: child,
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _PinnedSheetHeader oldDelegate) {
    return extent != oldDelegate.extent || color != oldDelegate.color;
  }
}

/// Sheet fill — solid grouped surface (v2). Real iOS jelly = app NativeGlass*.
class _LaniSheetSurface extends StatelessWidget {
  const _LaniSheetSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: LaniSurfaces.fillOf(context),
        borderRadius: LaniGlass.sheetBorderRadius,
        boxShadow: LaniSurfaces.elevationSoft,
      ),
      child: child,
    );
  }
}

/// Grouped list card — glass on iOS 26+ when not already inside a pane.
Widget _laniGroupedSurface(BuildContext context, {required Widget child}) {
  final radius = BorderRadius.circular(20);
  final clipped = ClipRRect(
    borderRadius: radius,
    clipBehavior: Clip.antiAlias,
    child: child,
  );
  if (LaniAppleGlass.paneAllowed(context)) {
    return LaniAppleGlassPane(borderRadius: radius, child: clipped);
  }
  return DecoratedBox(
    decoration: LaniSurfaces.card(color: LaniSurfaces.raisedOf(context)),
    child: clipped,
  );
}

/// Dense settings/profile cell — Telegram profile cell density.
class LaniTgCell extends StatelessWidget {
  const LaniTgCell({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.showDivider = true,
    this.destructive = false,
    this.dense = false,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool showDivider;
  final bool destructive;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    // m3.material.io lists — onSurface / onSurfaceVariant, soft divider.
    final scheme = Theme.of(context).colorScheme;
    final titleColor = destructive ? scheme.error : scheme.onSurface;
    final minH = dense
        ? LaniTgFeel.cellMinHeightDense
        : LaniTgFeel.cellMinHeight;
    final vPad = dense ? 6.0 : 8.0;
    final titleSize = dense ? 14.5 : 15.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LaniSpringTap(
          enabled: onTap != null,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minH),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: vPad),
              child: Row(
                children: [
                  if (leading != null) ...[leading!, const SizedBox(width: 10)],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: titleSize,
                            letterSpacing: -0.2,
                            color: titleColor,
                          ),
                        ),
                        if ((subtitle ?? '').isNotEmpty) ...[
                          SizedBox(height: dense ? 2 : 3),
                          Text(
                            subtitle!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: dense ? 12 : 12.5,
                              color: scheme.onSurfaceVariant,
                              height: 1.2,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  trailing ??
                      LaniDirectionalIcons.chevronForward(
                        size: 16,
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                      ),
                ],
              ),
            ),
          ),
        ),
        if (showDivider)
          Divider(
            height: 1,
            indent: dense ? 48 : 52,
            color: scheme.outlineVariant.withValues(alpha: 0.35),
          ),
      ],
    );
  }
}

/// Grouped cell card (Telegram settings sections).
class LaniTgSection extends StatelessWidget {
  const LaniTgSection({
    super.key,
    required this.children,
    this.header,
    this.margin = const EdgeInsets.only(bottom: 14),
  });

  final List<Widget> children;
  final String? header;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margin,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if ((header ?? '').isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                header!,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: LaniOcean.muted,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ],
          _laniGroupedSurface(
            context,
            child: LaniStagger(
              step: const Duration(milliseconds: 28),
              children: children,
            ),
          ),
        ],
      ),
    );
  }
}

/// Rounded Telegram list surface for [ListView.builder] / slivers — no stagger
/// so pull-to-refresh does not re-animate every row.
class LaniTgListSurface extends StatelessWidget {
  const LaniTgListSurface({
    super.key,
    required this.child,
    this.margin = const EdgeInsets.only(bottom: 14),
  });

  final Widget child;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margin,
      child: _laniGroupedSurface(context, child: child),
    );
  }
}

/// Compact sticky title row for nested pages (ActionBar-ish).
class LaniCompactBar extends StatelessWidget implements PreferredSizeWidget {
  const LaniCompactBar({
    super.key,
    required this.title,
    this.onBack,
    this.actions = const [],
    this.topInset = 0,
  });

  /// PreferredSize-aware bar that clears the status bar on push routes.
  /// Shell tab screens zero [MediaQuery.viewPadding] so [topInset] stays 0
  /// (shell already carved the status limit).
  static PreferredSizeWidget of(
    BuildContext context, {
    Key? key,
    required String title,
    VoidCallback? onBack,
    List<Widget> actions = const [],
  }) {
    final top = MediaQuery.viewPaddingOf(context).top;
    return LaniCompactBar(
      key: key,
      title: title,
      onBack: onBack,
      actions: actions,
      topInset: top,
    );
  }

  final String title;
  final VoidCallback? onBack;
  final List<Widget> actions;
  final double topInset;

  @override
  Size get preferredSize => Size.fromHeight(56 + topInset);

  @override
  Widget build(BuildContext context) {
    final brand = LaniBrandTokens.primary;
    return LaniGlassBar(
      bottomBorder: false,
      child: Padding(
        padding: EdgeInsets.only(top: topInset),
        child: SizedBox(
          height: 56,
          child: Row(
            children: [
              if (onBack != null || Navigator.of(context).canPop())
                LaniSpringTap(
                  onTap: onBack ?? () => Navigator.of(context).maybePop(),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: LaniDirectionalIcons.arrowBack(
                      color: brand,
                      size: 22,
                    ),
                  ),
                )
              else
                const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 18,
                    letterSpacing: -0.3,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
              ...actions,
              const SizedBox(width: 4),
            ],
          ),
        ),
      ),
    );
  }
}
