import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:lani_design/src/motion/lani_motion.dart';
import 'package:lani_design/src/telegram_feel/lani_tg_feel.dart';
import 'package:lani_design/src/tokens.dart';

/// Compact header/action icon with Telegram spring press + haptic.
class LaniBarIcon extends StatelessWidget {
  const LaniBarIcon({
    super.key,
    this.icon,
    this.child,
    required this.tooltip,
    this.onTap,
    this.color,
    this.padding = const EdgeInsets.all(8),
  }) : assert(icon != null || child != null);

  final IconData? icon;
  final Widget? child;
  final String tooltip;
  final VoidCallback? onTap;
  final Color? color;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final brandPrimary = context.theme.colors.primary;
    return LaniSpringTap(
      onTap: onTap == null
          ? null
          : () {
              LaniMotion.lightHaptic();
              onTap!();
            },
      child: Tooltip(
        message: tooltip,
        child: Padding(
          padding: padding,
          child: child ??
              Icon(
                icon,
                color: onTap == null
                    ? (color ?? LaniOcean.muted)
                    : (color ?? brandPrimary),
              ),
        ),
      ),
    );
  }
}
