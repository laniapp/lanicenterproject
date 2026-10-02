import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lani_design/lani_design.dart';

/// Buyer alias for [LaniTapScale] — keep call sites compiling.
class PressScale extends StatelessWidget {
  const PressScale({
    super.key,
    required this.child,
    this.onTap,
    this.enabled = true,
    this.scale = 0.96,
  });

  final Widget child;
  final VoidCallback? onTap;
  final bool enabled;
  final double scale;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: LaniTapScale(
        enabled: enabled && onTap != null,
        onTap: onTap,
        scale: scale,
        haptic: false,
        child: child,
      ),
    );
  }
}

/// Circular control — solid Ocean surface (Android) / soft fill + shadow.
/// Prefer [NativeGlassIconButton] for platform-gated real iOS glass.
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.active = false,
    this.activeColor,
    this.iconWidget,
  });

  final IconData icon;
  final Widget? iconWidget;
  final VoidCallback onTap;
  final bool active;
  final Color? activeColor;

  @override
  Widget build(BuildContext context) {
    final tint = activeColor ?? Theme.of(context).colorScheme.error;
    return PressScale(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: SizedBox(
        width: 44,
        height: 44,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Theme.of(context).colorScheme.surfaceContainerLowest,
            boxShadow: LaniSurfaces.elevationSoft,
          ),
          child: Center(
            child: iconWidget ??
                Icon(
                  icon,
                  size: 22,
                  color: active ? tint : Theme.of(context).colorScheme.onSurface,
                ),
          ),
        ),
      ),
    );
  }
}
