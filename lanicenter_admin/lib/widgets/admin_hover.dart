import 'package:flutter/material.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';

/// Desktop hover: soft fill, optional lift/scale, click cursor.
/// Motion stays on [LaniMotion.fast] + [LaniMotion.easeOut] so chrome never snaps.
class AdminHover extends StatefulWidget {
  const AdminHover({
    super.key,
    required this.child,
    this.enabled = true,
    this.borderRadius,
    this.hoverColor,
    this.idleColor = Colors.transparent,
    this.scaleOnHover = 1.0,
    this.liftOnHover = 0,
    this.cursor = SystemMouseCursors.click,
    this.onHoverChanged,
  });

  final Widget child;
  final bool enabled;
  final BorderRadius? borderRadius;
  final Color? hoverColor;
  final Color idleColor;
  final double scaleOnHover;
  final double liftOnHover;
  final MouseCursor cursor;
  final ValueChanged<bool>? onHoverChanged;

  @override
  State<AdminHover> createState() => _AdminHoverState();
}

class _AdminHoverState extends State<AdminHover> {
  bool _hover = false;

  void _setHover(bool value) {
    if (!widget.enabled || _hover == value) return;
    setState(() => _hover = value);
    widget.onHoverChanged?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    final radius = widget.borderRadius ?? BorderRadius.circular(12);
    final hoverFill =
        widget.hoverColor ?? LaniStaff.primarySoft.withValues(alpha: 0.7);

    Widget child = AnimatedContainer(
      duration: LaniMotion.fast,
      curve: LaniMotion.easeOut,
      decoration: BoxDecoration(
        color: _hover ? hoverFill : widget.idleColor,
        borderRadius: radius,
        boxShadow: _hover && widget.liftOnHover > 0
            ? LaniSurfaces.elevationSoft
            : null,
      ),
      child: widget.child,
    );

    if (widget.scaleOnHover != 1.0) {
      child = AnimatedScale(
        scale: _hover ? widget.scaleOnHover : 1,
        duration: LaniMotion.fast,
        curve: LaniMotion.easeOut,
        child: child,
      );
    }

    if (widget.liftOnHover > 0) {
      child = AnimatedSlide(
        offset: _hover ? Offset(0, -widget.liftOnHover / 80) : Offset.zero,
        duration: LaniMotion.fast,
        curve: LaniMotion.easeOut,
        child: child,
      );
    }

    if (!widget.enabled) return child;

    return MouseRegion(
      cursor: widget.cursor,
      onEnter: (_) => _setHover(true),
      onExit: (_) => _setHover(false),
      child: child,
    );
  }
}
