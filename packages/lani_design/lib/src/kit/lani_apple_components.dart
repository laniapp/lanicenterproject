import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:lani_design/src/glass/lani_apple_materials.dart';
import 'package:lani_design/src/kit/lani_directional_icons.dart';
import 'package:lani_design/src/motion/lani_liquid_press.dart';
import 'package:lani_design/src/motion/lani_motion.dart';
import 'package:lani_design/src/spacing.dart';
import 'package:lani_design/src/surfaces.dart';
import 'package:lani_design/src/tokens.dart';

/// iOS 27 Apple button styles from Figma `_Primitives` → Button Parts.
enum LaniAppleButtonStyle { filled, tinted, plain, destructive }

/// Capsule CTA — brand hues (not system blue). Height [LaniSpace.buttonHeight].
///
/// Full-width uses a continuous pill; medium uses radius 14–16.
class LaniAppleButton extends StatelessWidget {
  const LaniAppleButton({
    super.key,
    required this.label,
    this.onPress,
    this.style = LaniAppleButtonStyle.filled,
    this.expand = true,
    this.icon,
  });

  final String label;
  final VoidCallback? onPress;
  final LaniAppleButtonStyle style;
  final bool expand;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final enabled = onPress != null;
    final brand = LaniBrandTokens.primary;
    final danger = LaniOcean.danger;

    final Color bg;
    final Color fg;
    switch (style) {
      case LaniAppleButtonStyle.filled:
        bg = enabled ? brand : LaniOcean.muted.withValues(alpha: 0.35);
        fg = LaniOcean.onPrimary;
      case LaniAppleButtonStyle.tinted:
        bg = enabled
            ? brand.withValues(alpha: 0.12)
            // Disabled: white (lighter than canvas) — never gray5 on light parents.
            : LaniOcean.fieldFill;
        fg = enabled ? brand : LaniAppleMaterials.labelSecondary;
      case LaniAppleButtonStyle.plain:
        bg = Colors.transparent;
        fg = enabled ? brand : LaniAppleMaterials.labelSecondary;
      case LaniAppleButtonStyle.destructive:
        bg = enabled ? danger : LaniOcean.muted.withValues(alpha: 0.35);
        fg = LaniOcean.onPrimary;
    }

    final radius = expand ? 999.0 : LaniSpace.radiusSm; // 14 continuous
    final child = DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: SizedBox(
        height: LaniSpace.buttonHeight,
        width: expand ? double.infinity : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, color: fg, size: 18),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  softWrap: false,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: fg,
                    fontWeight: FontWeight.w600,
                    fontSize: 17,
                    letterSpacing: -0.2,
                    height: 1.2,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final pressed = enabled
        ? LaniLiquidPress(onTap: onPress!, child: child)
        : LaniTapScale(enabled: false, child: child);

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: pressed,
    );
  }
}

/// iOS list cell — min height 44, inset 16, hairline separator.
class LaniAppleListRow extends StatelessWidget {
  const LaniAppleListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.showChevron = true,
    /// Set false on the last row inside [LaniAppleGroupedList].
    this.showSeparator = true,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool showChevron;
  final bool showSeparator;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final titleColor = dark ? scheme.onSurface : LaniAppleMaterials.label;
    final subtitleColor =
        dark ? scheme.onSurfaceVariant : LaniAppleMaterials.labelSecondary;
    final chevronColor =
        dark ? scheme.onSurfaceVariant : LaniAppleMaterials.labelTertiary;
    final lineColor = dark ? scheme.outlineVariant : LaniAppleMaterials.separator;
    final chevron = LaniDirectionalIcons.chevronForward(
      size: 18,
      color: chevronColor,
    );

    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: LaniSpace.touchTarget),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 10),
        child: Row(
          children: [
            if (leading != null) ...[
              leading!,
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w400,
                      color: titleColor,
                      height: 1.2,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w400,
                        color: subtitleColor,
                        height: 1.2,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              trailing!,
            ] else if (showChevron && onTap != null) ...[
              const SizedBox(width: 8),
              chevron,
            ],
          ],
        ),
      ),
    );

    final tappable = onTap == null
        ? row
        : LaniTapScale(
            onTap: () {
              HapticFeedback.selectionClick();
              onTap!();
            },
            child: row,
          );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tappable,
        if (showSeparator)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 16),
            child: Divider(
              height: 0.5,
              thickness: 0.5,
              color: lineColor,
            ),
          ),
      ],
    );
  }
}

/// Grouped inset list card on [LaniAppleMaterials.groupedBackground].
class LaniAppleGroupedList extends StatelessWidget {
  const LaniAppleGroupedList({
    super.key,
    required this.children,
    this.header,
    this.footer,
    this.margin = const EdgeInsets.only(bottom: 14),
  });

  final List<Widget> children;
  final String? header;
  final String? footer;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margin,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (header != null) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                header!,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  color: LaniAppleMaterials.labelSecondary,
                  letterSpacing: -0.08,
                ),
              ),
            ),
          ],
          DecoratedBox(
            decoration: BoxDecoration(
              color: LaniSurfaces.fillOf(context),
              borderRadius: BorderRadius.circular(
                LaniAppleMaterials.materialTileRadius,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(
                LaniAppleMaterials.materialTileRadius,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
          if (footer != null) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                footer!,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  color: LaniAppleMaterials.labelTertiary,
                  letterSpacing: -0.08,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Pill search field — height 44, white 70% / gray5, rim `#DBDBDB` 0.5.
class LaniAppleSearchField extends StatelessWidget {
  const LaniAppleSearchField({
    super.key,
    this.controller,
    this.focusNode,
    this.hintText = 'Search',
    this.onChanged,
    this.onSubmitted,
    this.trailing,
    this.enabled = true,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final Widget? trailing;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final iconColor =
        dark ? scheme.onSurfaceVariant : LaniAppleMaterials.labelSecondary;
    final textColor = dark ? scheme.onSurface : LaniAppleMaterials.label;
    final hintColor =
        dark ? scheme.onSurfaceVariant : LaniAppleMaterials.labelTertiary;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: dark
            ? LaniOcean.darkFieldFill
            : LaniOcean.surface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(999),
        boxShadow: LaniSurfaces.elevationSoft,
      ),
      child: SizedBox(
        height: LaniSpace.touchTarget,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Icon(
                FLucideIcons.search,
                size: 18,
                color: iconColor,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  onChanged: onChanged,
                  onSubmitted: onSubmitted,
                  enabled: enabled,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w400,
                    color: textColor,
                    height: 1.2,
                  ),
                  cursorColor: LaniBrandTokens.primary,
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    hintText: hintText,
                    hintStyle: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w400,
                      color: hintColor,
                    ),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 4),
                trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Simple 2–4 segment control — soft Ocean track, sliding white thumb.
///
/// Geometry is always LTR (index 0 = left) so [PageView] + thumb never invert
/// under RTL app direction. Pass [pageController] to track page drag.
class LaniAppleSegmented extends StatelessWidget {
  const LaniAppleSegmented({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.height = 40,
    this.pageController,
  }) : assert(labels.length >= 2 && labels.length <= 4);

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  /// Touch-friendly height — 40 fits long Kurdish labels without crush.
  final double height;
  /// When set, thumb follows continuous page offset (same control as discrete).
  final PageController? pageController;

  static const _thumbDuration = Duration(milliseconds: 220);

  @override
  Widget build(BuildContext context) {
    final brand = LaniBrandTokens.primary;
    final count = labels.length;
    final page = pageController;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;

    // Solid thumb only — never Fresnel/PlatformView inside a moving segment
    // (nested optical glass stole taps on auth password ↔ phone).
    final thumbFill = dark ? LaniOcean.darkSurface2 : LaniOcean.surface;
    final trackFill = dark
        ? LaniOcean.darkFieldFill
        : LaniBrandTokens.primary.withValues(alpha: 0.08);
    final idleLabel =
        dark ? scheme.onSurfaceVariant : LaniAppleMaterials.label;

    Widget buildTrack(double pageValue, {required bool dragging}) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final cellW = constraints.maxWidth / count;
          final clamped = pageValue.clamp(0.0, (count - 1).toDouble());
          final active = clamped.round().clamp(0, count - 1);
          return Stack(
            fit: StackFit.expand,
            children: [
              // Physical left — never Directional (avoids RTL invert).
              AnimatedPositioned(
                duration: dragging ? Duration.zero : _thumbDuration,
                curve: Curves.easeOutCubic,
                left: clamped * cellW,
                top: 0,
                bottom: 0,
                width: cellW,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: thumbFill,
                      borderRadius: BorderRadius.circular(9),
                      boxShadow: LaniSurfaces.elevationSoft,
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < count; i++)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          // Compare to live page thumb, not a stale prop — the
                          // password/phone segment's selectedIndex lagged the
                          // PageController and blocked the return tap.
                          if (i == active) return;
                          HapticFeedback.selectionClick();
                          onChanged(i);
                        },
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Text(
                              labels[i],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                height: 1.1,
                                color: i == active ? brand : idleLabel,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      );
    }

    // Force LTR geometry so both auth sliders match PageView indices.
    final track = SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: page == null
            ? buildTrack(selectedIndex.toDouble(), dragging: false)
            : AnimatedBuilder(
                animation: page,
                builder: (context, _) {
                  final has = page.hasClients;
                  final p = has
                      ? (page.page ?? page.initialPage.toDouble())
                      : selectedIndex.toDouble();
                  final dragging = has && (p - p.round()).abs() > 0.001;
                  return buildTrack(p, dragging: dragging);
                },
              ),
      ),
    );
    final radius = BorderRadius.circular(12);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: trackFill,
          borderRadius: radius,
        ),
        child: track,
      ),
    );
  }
}

/// Sheet grabber — 36×5, radius 2.5, `#3C3C43` @ 0.3.
class LaniAppleGrabber extends StatelessWidget {
  const LaniAppleGrabber({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 36,
        height: 5,
        decoration: BoxDecoration(
          color: LaniOcean.ink2.withValues(alpha: 0.30),
          borderRadius: BorderRadius.circular(2.5),
        ),
      ),
    );
  }
}
