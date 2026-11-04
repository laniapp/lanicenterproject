import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:lani_design/src/glass/lani_apple_glass.dart';
import 'package:lani_design/src/glass/lani_glass.dart';
import 'package:lani_design/src/glass/lani_impeller_glass_chrome.dart';
import 'package:lani_design/src/glass/lani_impeller_glass_gate.dart';
import 'package:lani_design/src/motion/lani_motion.dart';
import 'package:lani_design/src/motion/lani_springs.dart';
import 'package:lani_design/src/spacing.dart';
import 'package:lani_design/src/surfaces.dart';
import 'package:lani_design/src/text_style.dart';
import 'package:lani_design/src/telegram_feel/lani_tg_feel.dart';
import 'package:lani_design/src/tokens.dart';

// Kit rule: screens compose these widgets — never hand-roll border/shadow.

enum LaniTone { primary, success, warning, danger, muted, info }

Color laniToneFg(LaniTone tone) => switch (tone) {
  LaniTone.primary => LaniBrandTokens.primary,
  LaniTone.success => LaniOcean.success,
  LaniTone.warning => LaniOcean.warning,
  LaniTone.danger => LaniOcean.danger,
  LaniTone.muted => LaniOcean.muted,
  LaniTone.info => LaniBrandTokens.primary,
};

Color laniToneBg(LaniTone tone) => switch (tone) {
  LaniTone.primary => LaniBrandTokens.primary.withValues(alpha: 0.12),
  LaniTone.success => LaniOcean.success.withValues(alpha: 0.10),
  LaniTone.warning => LaniOcean.warning.withValues(alpha: 0.10),
  LaniTone.danger => LaniOcean.danger.withValues(alpha: 0.10),
  LaniTone.muted => LaniOcean.muted.withValues(alpha: 0.12),
  LaniTone.info => LaniBrandTokens.primary.withValues(alpha: 0.12),
};

/// Maps common order / payment status strings to a [LaniTone].
LaniTone orderStatusTone(String status) {
  switch (status.toUpperCase()) {
    case 'DELIVERED':
    case 'COMPLETED':
    case 'PAID':
      return LaniTone.success;
    case 'PENDING':
    case 'PROCESSING':
    case 'CONFIRMED':
    case 'AWAITING_PAYMENT':
    case 'DISPATCHED':
    case 'SHIPPED':
    case 'OUT_FOR_DELIVERY':
      return LaniTone.warning;
    case 'FAILED':
    case 'RETURNED':
    case 'CANCELLED':
    case 'CANCELED':
      return LaniTone.danger;
    default:
      return LaniTone.muted;
  }
}

// ── Buttons (Forui) ────────────────────────────────────────────────────────

/// Full-width primary CTA — use everywhere instead of hand-rolled Containers.
class LaniPrimaryButton extends StatelessWidget {
  const LaniPrimaryButton({
    super.key,
    required this.label,
    this.onPress,
    this.expand = true,
    this.size = FButtonSizeVariant.md,
    this.icon,
  });

  final String label;
  final VoidCallback? onPress;
  final bool expand;
  final FButtonSizeVariant size;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onPress != null,
      label: label,
      child: LaniSpringButton(
        label: label,
        onPress: onPress,
        expand: expand,
        icon: icon,
      ),
    );
  }
}

/// Compact primary icon CTA (product-card +, send, avatar camera, etc.).
class LaniPrimaryIconButton extends StatelessWidget {
  const LaniPrimaryIconButton({
    super.key,
    required this.icon,
    this.onPress,
    this.size = 38,
    this.iconSize = 20,
    this.tooltip,
    this.busy = false,
    this.borderRadius,
  });

  final IconData icon;
  final VoidCallback? onPress;
  final double size;
  final double iconSize;
  final String? tooltip;
  final bool busy;

  /// `null` → fully circular (999). Use [LaniSpace.radiusMd] for chat send.
  final double? borderRadius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onPress != null && !busy;
    final radius = borderRadius ?? 999;
    final child = LaniSpringTap(
      enabled: enabled,
      onTap: onPress,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: enabled
              ? scheme.primary
              : scheme.primary.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(radius),
          boxShadow: enabled ? LaniSurfaces.elevationSoft : null,
        ),
        child: SizedBox(
          width: size,
          height: size,
          child: Center(
            child: busy
                ? SizedBox(
                    width: iconSize,
                    height: iconSize,
                    child: FCircularProgress(
                      size: .sm,
                      style: FCircularProgressStyle(
                        iconStyle: IconThemeData(
                          color: scheme.onPrimary,
                          size: iconSize,
                        ),
                      ),
                    ),
                  )
                : Icon(icon, size: iconSize, color: scheme.onPrimary),
          ),
        ),
      ),
    );
    final body = tooltip == null
        ? child
        : Tooltip(message: tooltip!, child: child);
    return Semantics(
      button: true,
      enabled: enabled,
      label: tooltip,
      child: body,
    );
  }
}

/// Soft secondary CTA — muted fill, brand text, **never** the same as primary.
///
/// Use for Cancel / dismiss beside [LaniPrimaryButton] / [LaniSpringButton].
class LaniSecondaryButton extends StatelessWidget {
  const LaniSecondaryButton({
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
    // m3.material.io tonal button — secondaryContainer fill, no outline.
    final scheme = Theme.of(context).colorScheme;
    final enabled = onPress != null;
    final child = LaniSpringTap(
      enabled: enabled,
      onTap: onPress,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: enabled
              ? scheme.secondaryContainer
              : scheme.surfaceContainerHighest.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(999),
          boxShadow: enabled ? LaniSurfaces.elevationSoft : null,
        ),
        child: SizedBox(
          height: LaniSpace.buttonHeight,
          width: expand ? double.infinity : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: 18,
                    color: enabled
                        ? scheme.onSecondaryContainer
                        : scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: enabled
                          ? scheme.onSecondaryContainer
                          : scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!expand) return child;
    return SizedBox(width: double.infinity, child: child);
  }
}

/// Outlined / secondary CTA — soft fill (no stroke). Prefer [LaniSecondaryButton].
class LaniOutlineButton extends StatelessWidget {
  const LaniOutlineButton({
    super.key,
    required this.label,
    this.onPress,
    this.expand = true,
    this.size = FButtonSizeVariant.md,
  });

  final String label;
  final VoidCallback? onPress;
  final bool expand;
  final FButtonSizeVariant size;

  @override
  Widget build(BuildContext context) {
    return LaniSecondaryButton(label: label, onPress: onPress, expand: expand);
  }
}

/// Destructive CTA (delete / remove) — danger fill, never same as cancel.
class LaniDestructiveButton extends StatelessWidget {
  const LaniDestructiveButton({
    super.key,
    required this.label,
    this.onPress,
    this.expand = true,
    this.size = FButtonSizeVariant.md,
    this.icon = FLucideIcons.trash2,
  });

  final String label;
  final VoidCallback? onPress;
  final bool expand;
  final FButtonSizeVariant size;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onPress != null;
    final child = LaniSpringTap(
      enabled: enabled,
      onTap: onPress,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: enabled ? scheme.error : scheme.error.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(999),
          boxShadow: enabled ? LaniSurfaces.elevationSoft : null,
        ),
        child: SizedBox(
          height: LaniSpace.buttonHeight,
          width: expand ? double.infinity : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: scheme.onError),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: scheme.onError,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!expand) return child;
    return SizedBox(width: double.infinity, child: child);
  }
}

/// Canonical cancel + primary row for sheets / dialogs (RTL-safe).
class LaniDialogActions extends StatelessWidget {
  const LaniDialogActions({
    super.key,
    required this.secondaryLabel,
    required this.primaryLabel,
    this.onSecondary,
    this.onPrimary,
    this.destructive = false,
    this.enabled = true,
  });

  final String secondaryLabel;
  final String primaryLabel;
  final VoidCallback? onSecondary;
  final VoidCallback? onPrimary;
  final bool destructive;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: LaniSecondaryButton(
            label: secondaryLabel,
            icon: FLucideIcons.x,
            onPress: enabled ? onSecondary : null,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: destructive
              ? LaniDestructiveButton(
                  label: primaryLabel,
                  onPress: enabled ? onPrimary : null,
                )
              : LaniPrimaryButton(
                  label: primaryLabel,
                  icon: FLucideIcons.check,
                  onPress: enabled ? onPrimary : null,
                ),
        ),
      ],
    );
  }
}

/// Dual action bar (e.g. product detail: secondary + primary).
class LaniDualActionBar extends StatelessWidget {
  const LaniDualActionBar({
    super.key,
    required this.secondaryLabel,
    required this.primaryLabel,
    this.onSecondary,
    this.onPrimary,
    this.enabled = true,
    this.embedded = false,
  });

  final String secondaryLabel;
  final String primaryLabel;
  final VoidCallback? onSecondary;
  final VoidCallback? onPrimary;
  final bool enabled;

  /// When true, no bottom-bar chrome (use inline on pages like supplier).
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final row = LaniDialogActions(
      secondaryLabel: secondaryLabel,
      primaryLabel: primaryLabel,
      onSecondary: onSecondary,
      onPrimary: onPrimary,
      enabled: enabled,
    );
    if (embedded) return row;
    return LaniGlassBar(
      topBorder: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: row,
      ),
    );
  }
}

// ── Cards / panels ─────────────────────────────────────────────────────────

/// Card panel — grouped list look (white, radius 20, soft border).
class LaniPanel extends StatelessWidget {
  const LaniPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.margin,
    this.selected = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final panel = DecoratedBox(
      decoration: LaniSurfaces.groupedSectionM3(scheme, selected: selected),
      child: Padding(padding: padding, child: child),
    );
    if (margin == null) return panel;
    return Padding(padding: margin!, child: panel);
  }
}

/// Tappable choice tile (payment method, address pick, etc.) — kit only.
class LaniChoiceCard extends StatelessWidget {
  const LaniChoiceCard({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
    this.subtitle,
    this.leading,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(16, 16, 16, 16),
  });

  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;
  final Widget? leading;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: subtitle == null ? title : '$title. $subtitle',
      child: LaniTapScale(
        onTap: onTap,
        child: AnimatedContainer(
          duration: LaniMotion.fast,
          curve: LaniMotion.easeOut,
          padding: padding,
          decoration: LaniSurfaces.cardM3(scheme, selected: selected),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 14)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        height: 1.35,
                        color: selected
                            ? scheme.onSecondaryContainer
                            : scheme.onSurface,
                      ),
                    ),
                    if ((subtitle ?? '').isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        subtitle!,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 14), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}

class LaniPanelHeader extends StatelessWidget {
  const LaniPanelHeader({
    super.key,
    required this.title,
    this.trailing,
    this.badge,
  });

  final String title;
  final Widget? trailing;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                if (badge != null) ...[const SizedBox(width: 8), badge!],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Compact group label for More / settings lists.
class LaniSectionTitle extends StatelessWidget {
  const LaniSectionTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: 0,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// Dashboard stat tile — prefer inside [LaniStatsGrid].
class LaniStatCard extends StatelessWidget {
  const LaniStatCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.tone = LaniTone.primary,
    this.wide = false,
    this.embedded = false,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final LaniTone tone;
  final bool wide;

  /// Flatter tile for use inside a [LaniPanel] (no elevation).
  final bool embedded;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = laniToneFg(tone);
    final iconBg = laniToneBg(tone);

    final content = Padding(
      padding: const EdgeInsets.all(8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurfaceVariant,
                    letterSpacing: 0,
                    fontSize: 10.5,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    value,
                    maxLines: 1,
                    softWrap: false,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: scheme.onSurface,
                      height: 1.1,
                      letterSpacing: 0,
                      fontSize: 17,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
            child: Icon(icon, color: fg, size: 16),
          ),
        ],
      ),
    );

    final card = DecoratedBox(
      decoration: LaniSurfaces.card(color: LaniSurfaces.fillOf(context)),
      child: onTap == null
          ? content
          : LaniSpringTap(onTap: onTap, child: content),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        if (!maxW.isFinite) return card;

        final tight =
            constraints.hasBoundedWidth &&
            (constraints.maxWidth - constraints.minWidth).abs() < 0.5;
        if (tight) return card;

        final width = wide || maxW < 360 ? maxW : (maxW - 12) / 2;
        return SizedBox(width: width, child: card);
      },
    );
  }
}

/// Responsive stats grid — 1 column on narrow phones, 2 otherwise.
class LaniStatsGrid extends StatelessWidget {
  const LaniStatsGrid({
    super.key,
    required this.children,
    this.spacing = 12,
    this.minTileWidth = 150,
  });

  final List<Widget> children;
  final double spacing;
  final double minTileWidth;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final cols = maxW >= (minTileWidth * 2 + spacing) ? 2 : 1;
        final tileW = cols == 1 ? maxW : (maxW - spacing * (cols - 1)) / cols;

        final rows = <Widget>[];
        for (var i = 0; i < children.length; i += cols) {
          final slice = children.skip(i).take(cols).toList();
          final orphan = slice.length == 1 && cols == 2;
          rows.add(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var j = 0; j < slice.length; j++) ...[
                  if (j > 0) SizedBox(width: spacing),
                  SizedBox(width: orphan ? maxW : tileW, child: slice[j]),
                ],
              ],
            ),
          );
          if (i + cols < children.length) {
            rows.add(SizedBox(height: spacing));
          }
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        );
      },
    );
  }
}

// ── Badge ──────────────────────────────────────────────────────────────────

class LaniStatusBadge extends StatelessWidget {
  const LaniStatusBadge({
    super.key,
    required this.label,
    this.tone = LaniTone.muted,
  });

  final String label;
  final LaniTone tone;

  FBadgeVariant get _variant => switch (tone) {
    LaniTone.danger => .destructive,
    LaniTone.primary || LaniTone.info => .primary,
    LaniTone.success || LaniTone.warning || LaniTone.muted => .secondary,
  };

  @override
  Widget build(BuildContext context) {
    return FBadge(variant: _variant, child: Text(label));
  }
}

/// Soft count / dot overlay for icons (nav, cart, filter) — no Material [Badge].
class LaniCountBadge extends StatelessWidget {
  const LaniCountBadge({
    super.key,
    required this.child,
    this.count = 0,
    this.max = 99,
    this.dot = false,
    this.color = LaniOcean.danger,
  });

  final Widget child;
  final int count;
  final int max;
  final bool dot;
  final Color color;

  bool get _visible => dot || count > 0;

  @override
  Widget build(BuildContext context) {
    if (!_visible) return child;
    final label = count > max ? '$max+' : '$count';
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        child,
        PositionedDirectional(
          top: -4,
          end: -6,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(999),
              boxShadow: LaniSurfaces.elevationSoft,
            ),
            child: dot
                ? const SizedBox(width: 9, height: 9)
                : Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    child: Text(
                      label,
                      style: const TextStyle(
                        color: LaniOcean.onPrimary,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

/// Soft hairline separator — muted fill, no Material theme drift.
class LaniDivider extends StatelessWidget {
  const LaniDivider({
    super.key,
    this.height = 1,
    this.indent = 0,
    this.endIndent = 0,
    this.color = LaniOcean.mutedSoft,
  });

  final double height;
  final double indent;
  final double endIndent;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: height < 1 ? 1 : height,
      thickness: 1,
      indent: indent,
      endIndent: endIndent,
      color: color.withValues(alpha: 0.35),
    );
  }
}

// ── Chips / select ─────────────────────────────────────────────────────────

class LaniFilterChip extends StatelessWidget {
  const LaniFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.avatar,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool> onSelected;
  final Widget? avatar;

  @override
  Widget build(BuildContext context) {
    return LaniSelectChip(
      label: label,
      selected: selected,
      leading: avatar,
      compact: true,
      onTap: () => onSelected(!selected),
    );
  }
}

/// Shared layout for exclusive / multi option picks ([LaniFilterChip] children).
class LaniChoiceGroup extends StatelessWidget {
  const LaniChoiceGroup({
    super.key,
    required this.children,
    this.spacing = 8,
    this.runSpacing = 8,
  });

  final List<Widget> children;
  final double spacing;
  final double runSpacing;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return Wrap(spacing: spacing, runSpacing: runSpacing, children: children);
  }
}

/// Sort / page-size trigger that matches [LaniSelectChip] chrome (PopupMenus).
class LaniMenuChip extends StatelessWidget {
  const LaniMenuChip({super.key, required this.label, this.leading});

  final String label;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: LaniMotion.fast,
      curve: LaniMotion.easeOut,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: LaniSurfaces.compactM3(scheme),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leading != null) ...[
            IconTheme(
              data: IconThemeData(size: 16, color: scheme.onSurfaceVariant),
              child: leading!,
            ),
            const SizedBox(width: 8),
          ],
          Text(
            label,
            style: laniInheritTextStyle(
              context,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Fields ─────────────────────────────────────────────────────────────────

/// Search field with prefix icon — shared placeholder pattern.
class LaniSearchField extends StatelessWidget {
  const LaniSearchField({
    super.key,
    required this.hint,
    required this.onChanged,
    this.controller,
    this.focusNode,
    this.onSubmitted,
    this.autofocus = false,
    this.suffixIcon,
  });

  final String hint;
  final ValueChanged<String> onChanged;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  final Widget? suffixIcon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget field({required bool focused}) {
      final inner = Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(999),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              Icon(
                FLucideIcons.search,
                size: 20,
                color: focused ? scheme.primary : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  autofocus: autofocus,
                  textInputAction: TextInputAction.search,
                  onChanged: onChanged,
                  onSubmitted: onSubmitted,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                    height: 1.25,
                  ),
                  cursorColor: scheme.primary,
                  decoration: InputDecoration(
                    isDense: true,
                    filled: false,
                    fillColor: Colors.transparent,
                    hintText: hint,
                    hintStyle: TextStyle(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.9),
                      fontWeight: FontWeight.w500,
                      fontSize: 14.5,
                    ),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    focusedErrorBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              if (suffixIcon != null) ...[
                const SizedBox(width: 4),
                suffixIcon!,
              ],
            ],
          ),
        ),
      );
      if (LaniAppleGlass.paneAllowed(context)) {
        return LaniAppleGlassPane(
          borderRadius: LaniAppleGlass.capsule,
          tint: focused ? scheme.primary : null,
          child: SizedBox(height: 48, child: inner),
        );
      }
      return AnimatedContainer(
        duration: LaniMotion.fast,
        curve: LaniCurves.easeOutQuint,
        height: 48,
        decoration: LaniSurfaces.searchFieldM3(
          scheme,
        ).copyWith(boxShadow: LaniSurfaces.elevationSoft),
        child: inner,
      );
    }

    final node = focusNode;
    if (node == null) return field(focused: false);
    return ListenableBuilder(
      listenable: node,
      builder: (context, _) => field(focused: node.hasFocus),
    );
  }
}

/// Labeled text field — same [LaniSurfaces.card] chrome as panels/buttons.
class LaniTextField extends StatelessWidget {
  const LaniTextField({
    super.key,
    this.label,
    this.hint,
    this.controller,
    this.onChanged,
    this.onSubmitted,
    this.obscure = false,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.inputFormatters,
    this.focusNode,
    this.maxLines = 1,
    this.enabled = true,
    this.enableSuggestions,
    this.autocorrect,
    this.textCapitalization = TextCapitalization.none,
    this.prefix,
    this.suffix,
  });

  final String? label;
  final String? hint;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool obscure;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;
  final FocusNode? focusNode;
  final int maxLines;
  final bool enabled;
  final bool? enableSuggestions;
  final bool? autocorrect;
  final TextCapitalization textCapitalization;
  final Widget? prefix;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) {
    // m3.material.io text fields — filled tonal, no outline ring.
    final scheme = Theme.of(context).colorScheme;
    final field = TextField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      obscureText: obscure,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      autofillHints: enabled ? autofillHints : null,
      inputFormatters: inputFormatters,
      maxLines: maxLines,
      enabled: enabled,
      enableSuggestions: enableSuggestions ?? !obscure,
      autocorrect: autocorrect ?? !obscure,
      textCapitalization: textCapitalization,
      style: TextStyle(
        fontWeight: FontWeight.w600,
        fontSize: 15,
        color: scheme.onSurface,
        height: 1.35,
      ),
      cursorColor: scheme.primary,
      decoration: InputDecoration(
        hintText: hint ?? label,
        hintStyle: TextStyle(
          color: scheme.onSurfaceVariant.withValues(alpha: 0.9),
          fontWeight: FontWeight.w500,
          fontSize: 14.5,
        ),
        // Kill theme filled/fillColor — nested white-in-gray caused red-box
        // edge artifacts on auth capsules.
        filled: false,
        fillColor: Colors.transparent,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
        errorBorder: InputBorder.none,
        focusedErrorBorder: InputBorder.none,
        isDense: true,
        contentPadding: EdgeInsets.symmetric(vertical: maxLines > 1 ? 12 : 14),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (label != null) ...[
          Text(
            label!,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 14,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
        ],
        _LaniFieldChrome(
          enabled: enabled,
          multiline: maxLines > 1,
          child: Row(
            crossAxisAlignment: maxLines > 1
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              if (prefix != null) ...[
                IconTheme(
                  data: const IconThemeData(
                    size: 20,
                    color: LaniOcean.muted,
                  ),
                  child: Padding(
                    padding: EdgeInsets.only(top: maxLines > 1 ? 12 : 0),
                    child: prefix!,
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(child: field),
              if (suffix != null) ...[const SizedBox(width: 8), suffix!],
            ],
          ),
        ),
      ],
    );
  }
}

/// iOS 26+: Liquid Glass field capsule. Android / older iOS: solid Ocean fill.
class _LaniFieldChrome extends StatelessWidget {
  const _LaniFieldChrome({
    required this.child,
    required this.enabled,
    required this.multiline,
  });

  final Widget child;
  final bool enabled;
  final bool multiline;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(multiline ? 16 : 999);
    final padded = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      child: child,
    );
    if (LaniAppleGlass.paneAllowed(context) && enabled) {
      return LaniAppleGlassPane(
        borderRadius: radius,
        child: Material(
          type: MaterialType.transparency,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: padded,
        ),
      );
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final fill = !enabled
        ? (dark ? LaniOcean.darkFieldFillDisabled : LaniOcean.fieldFillDisabled)
        : (dark ? LaniOcean.darkFieldFill : LaniOcean.fieldFill);
    // White fields on white cards need a soft edge; on grey canvas the
    // shadow alone is enough, but the hairline keeps both cases crisp.
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: radius,
        border: Border.all(
          color: dark
              ? scheme.outlineVariant.withValues(alpha: 0.55)
              : LaniOcean.slateLine,
        ),
        boxShadow: LaniSurfaces.elevationSoft,
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: padded,
      ),
    );
  }
}

class LaniFormRow extends StatelessWidget {
  const LaniFormRow({super.key, required this.left, required this.right});

  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: left),
        const SizedBox(width: 12),
        Expanded(child: right),
      ],
    );
  }
}

class LaniFieldGap extends StatelessWidget {
  const LaniFieldGap({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox(height: 10);
}

// ── Lists / menu ───────────────────────────────────────────────────────────

class LaniQuickAction extends StatelessWidget {
  const LaniQuickAction({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final brandPrimary = context.theme.colors.primary;
    return LaniTapScale(
      onTap: onTap,
      child: Material(
        color: LaniSurfaces.fillOf(context),
        borderRadius: BorderRadius.circular(LaniSpace.radiusSm),
        child: Container(
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: LaniSurfaces.compact(),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: brandPrimary),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: LaniOcean.ink,
                    letterSpacing: 0,
                    fontSize: 13,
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

class LaniListRow extends StatelessWidget {
  const LaniListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.showDivider = true,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    // Telegram cell density — shared with settings/profile.
    // Omit trailing when tappable so [LaniTgCell] supplies an RTL-aware chevron.
    return LaniTgCell(
      title: title,
      subtitle: subtitle,
      leading: leading,
      trailing: trailing ?? (onTap == null ? const SizedBox.shrink() : null),
      onTap: onTap,
      showDivider: showDivider,
    );
  }
}

class LaniMenuTile extends StatelessWidget {
  const LaniMenuTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.tone = LaniTone.primary,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final LaniTone tone;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final fg = laniToneFg(tone);
    return LaniTgCell(
      title: title,
      subtitle: subtitle,
      onTap: onTap,
      showDivider: true,
      leading: AnimatedContainer(
        duration: LaniMotion.fast,
        curve: LaniMotion.easeOut,
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: laniToneBg(tone),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: fg, size: 20),
      ),
      trailing: trailing,
    );
  }
}

class LaniDropzone extends StatelessWidget {
  const LaniDropzone({
    super.key,
    required this.onTap,
    this.width = 96,
    this.height = 96,
  });

  final VoidCallback? onTap;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brandPrimary = scheme.primary;
    return LaniSpringTap(
      onTap: onTap,
      child: SizedBox(
        width: width,
        height: height,
        child: DecoratedBox(
          decoration: LaniSurfaces.cardM3(scheme).copyWith(
            borderRadius: BorderRadius.circular(LaniSpace.radius),
            color: scheme.surfaceContainerHighest,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(FLucideIcons.camera, color: brandPrimary, size: 26),
              const SizedBox(height: 4),
              Text(
                '+',
                style: laniInheritTextStyle(
                  context,
                  color: brandPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Canonical Ocean switch — always use this instead of Material [Switch].
class LaniSwitch extends StatelessWidget {
  const LaniSwitch({
    super.key,
    required this.value,
    required this.onChange,
    this.enabled = true,
  });

  final bool value;
  final ValueChanged<bool>? onChange;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    // NativeGlassToggle PlatformViews crash Honor HC the same way as buttons.
    // Prefer Flutter switch in product chrome; Lab still shows exact Kyant toggle.
    return FSwitch(
      value: value,
      enabled: enabled && onChange != null,
      onChange: onChange == null
          ? null
          : (v) {
              LaniMotion.lightHaptic();
              onChange!(v);
            },
    );
  }
}

/// Settings-style row with title + [LaniSwitch] (buyer pattern).
class LaniSwitchTile extends StatelessWidget {
  const LaniSwitchTile({
    super.key,
    required this.title,
    required this.value,
    required this.onChange,
    this.subtitle,
    this.leading,
    this.enabled = true,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final bool value;
  final ValueChanged<bool>? onChange;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 12)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
                if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.3,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          LaniSwitch(value: value, enabled: enabled, onChange: onChange),
        ],
      ),
    );
  }
}

/// Soft linear progress — M3 Expressive styled fill + track (no Material
/// [LinearProgressIndicator] widget; matches m3.material.io track + gap feel).
class LaniSoftProgress extends StatelessWidget {
  const LaniSoftProgress({
    super.key,
    this.value,
    this.height = 4,
    this.color,
    this.trackColor,
    this.trackGap = 4,
  });

  /// `null` → indeterminate (soft pulse via primary soft fill).
  final double? value;
  final double height;
  final Color? color;
  final Color? trackColor;

  /// Gap between active fill and inactive track (M3 Expressive stop).
  final double trackGap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brand = color ?? scheme.primary;
    final track = trackColor ?? scheme.secondaryContainer;
    final v = value;
    final r = BorderRadius.circular(999);
    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          if (v == null) {
            return ClipRRect(
              borderRadius: r,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: track),
                  FractionallySizedBox(
                    widthFactor: 0.35,
                    alignment: AlignmentDirectional.centerStart,
                    child: ColoredBox(color: brand.withValues(alpha: 0.55)),
                  ),
                ],
              ),
            );
          }
          final t = v.clamp(0.0, 1.0);
          final activeW = (w * t).clamp(0.0, w);
          final gap = t > 0 && t < 1 ? trackGap : 0.0;
          final trackStart = (activeW + gap).clamp(0.0, w);
          return Stack(
            fit: StackFit.expand,
            children: [
              if (trackStart < w)
                PositionedDirectional(
                  start: trackStart,
                  end: 0,
                  top: 0,
                  bottom: 0,
                  child: ClipRRect(
                    borderRadius: r,
                    child: ColoredBox(color: track),
                  ),
                ),
              if (activeW > 0)
                PositionedDirectional(
                  start: 0,
                  width: activeW,
                  top: 0,
                  bottom: 0,
                  child: ClipRRect(
                    borderRadius: r,
                    child: ColoredBox(color: brand),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Page-level progress steps (checkout / onboarding) — soft fills, no outlines.
class LaniProgressSteps extends StatelessWidget {
  const LaniProgressSteps({
    super.key,
    required this.labels,
    required this.currentIndex,
    this.padding = const EdgeInsets.fromLTRB(16, 0, 16, 10),
  });

  final List<String> labels;
  final int currentIndex;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brand = scheme.primary;
    return Padding(
      padding: padding,
      child: Row(
        children: List.generate(labels.length, (i) {
          final done = i < currentIndex;
          final current = i == currentIndex;
          final on = done || current;
          return Expanded(
            child: Column(
              children: [
                AnimatedContainer(
                  duration: LaniMotion.fast,
                  curve: LaniCurves.easeOutQuint,
                  height: 4,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: on
                        ? (current ? brand : brand.withValues(alpha: 0.45))
                        : scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  labels[i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: current ? FontWeight.w800 : FontWeight.w500,
                    color: current
                        ? brand
                        : (done ? scheme.onSurface : scheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

/// M3 Expressive single-value slider (volume, filters, etc.).
///
/// Matches [m3.material.io/components/sliders] — thick gapped track +
/// vertical handle thumb (`year2023: false`). Theme colors from
/// [SliderTheme] / Lani Ocean via [laniApplyMaterialChrome].
class LaniSlider extends StatelessWidget {
  const LaniSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 1,
    this.divisions,
    this.label,
    this.height = 48,
    this.leading,
    this.trailing,
  });

  final double value;
  final ValueChanged<double> onChanged;
  final double min;
  final double max;
  final int? divisions;
  final String? label;
  final double height;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brand = scheme.primary;
    final base = SliderTheme.of(context);
    final slider = SizedBox(
      height: height,
      child: SliderTheme(
        data: base.copyWith(
          year2023: false,
          trackHeight: 16,
          trackGap: 6,
          activeTrackColor: brand,
          inactiveTrackColor: scheme.secondaryContainer,
          thumbColor: brand,
          overlayColor: brand.withValues(alpha: 0.12),
          thumbShape: const HandleThumbShape(),
          trackShape: const GappedSliderTrackShape(),
          overlayShape: const RoundSliderOverlayShape(),
          tickMarkShape: const RoundSliderTickMarkShape(tickMarkRadius: 2),
          valueIndicatorShape: const RoundedRectSliderValueIndicatorShape(),
          showValueIndicator: ShowValueIndicator.onDrag,
          valueIndicatorColor: scheme.inverseSurface,
          valueIndicatorTextStyle: TextStyle(
            color: scheme.onInverseSurface,
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
          thumbSize: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.pressed) ||
                states.contains(WidgetState.focused)) {
              return const Size(2, 44);
            }
            return const Size(4, 44);
          }),
          padding: EdgeInsets.zero,
        ),
        child: Slider(
          value: value,
          min: min,
          max: max,
          divisions: divisions,
          label: label,
          onChanged: onChanged,
        ),
      ),
    );
    if (leading == null && trailing == null) return slider;
    return Row(
      children: [
        if (leading != null) ...[
          IconTheme(
            data: IconThemeData(color: brand, size: 24),
            child: leading!,
          ),
          const SizedBox(width: 8),
        ],
        Expanded(child: slider),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          IconTheme(
            data: IconThemeData(color: brand, size: 24),
            child: trailing!,
          ),
        ],
      ],
    );
  }
}

/// M3 Expressive dual-thumb range slider (price filters, etc.).
///
/// Matches [m3.material.io/components/sliders] — thick gapped track +
/// vertical handle thumbs (`year2023: false`). Theme colors come from
/// [SliderTheme] / Lani Ocean via [laniApplyMaterialChrome].
///
/// Thumb geometry is LTR — wrap callers in [Directionality] if the parent is RTL.
class LaniRangeSlider extends StatelessWidget {
  const LaniRangeSlider({
    super.key,
    required this.values,
    required this.onChanged,
    this.min = 0,
    this.max = 1,
    this.divisions,
    this.labels,
    this.height = 48,
  });

  final RangeValues values;
  final ValueChanged<RangeValues> onChanged;
  final double min;
  final double max;
  final int? divisions;
  final RangeLabels? labels;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brand = scheme.primary;
    final base = SliderTheme.of(context);
    return SizedBox(
      height: height,
      child: SliderTheme(
        data: base.copyWith(
          year2023: false,
          trackHeight: 16,
          trackGap: 6,
          activeTrackColor: brand,
          inactiveTrackColor: scheme.secondaryContainer,
          thumbColor: brand,
          overlayColor: brand.withValues(alpha: 0.12),
          rangeThumbShape: const HandleRangeSliderThumbShape(),
          rangeTrackShape: const GappedRangeSliderTrackShape(),
          rangeTickMarkShape: const RoundRangeSliderTickMarkShape(
            tickMarkRadius: 2,
          ),
          rangeValueIndicatorShape:
              const RoundedRectRangeSliderValueIndicatorShape(),
          showValueIndicator: ShowValueIndicator.onDrag,
          valueIndicatorColor: scheme.inverseSurface,
          valueIndicatorTextStyle: TextStyle(
            color: scheme.onInverseSurface,
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
          thumbSize: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.pressed) ||
                states.contains(WidgetState.focused)) {
              return const Size(2, 44);
            }
            return const Size(4, 44);
          }),
          padding: EdgeInsets.zero,
        ),
        child: RangeSlider(
          values: values,
          min: min,
          max: max,
          divisions: divisions,
          labels: labels,
          onChanged: onChanged,
        ),
      ),
    );
  }
}
