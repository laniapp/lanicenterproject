import 'package:flutter/material.dart';
import 'package:lanicenter/core/theme/app_theme.dart';

/// Solid status-bar scrim (not Liquid Glass). Keeps icons legible edge-to-edge.
class StatusBarBlur extends StatelessWidget {
  const StatusBarBlur({
    super.key,
    this.tint,
  });

  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.viewPaddingOf(context).top;
    if (top <= 0) return const SizedBox.shrink();
    final color = tint ?? LaniColors.canvasOf(context);
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      height: top,
      child: IgnorePointer(
        child: ColoredBox(color: color),
      ),
    );
  }
}

/// Pads children below the status bar using [viewPadding] (edge-to-edge safe).
class StatusBarSafePad extends StatelessWidget {
  const StatusBarSafePad({
    super.key,
    required this.child,
    this.bottom = false,
  });

  final Widget child;
  final bool bottom;

  @override
  Widget build(BuildContext context) {
    final vp = MediaQuery.viewPaddingOf(context);
    final top = vp.top > 0 ? vp.top : 0.0;
    final bottomPad = bottom ? (vp.bottom > 0 ? vp.bottom : 0.0) : 0.0;
    // Shell may already carve the status bar (viewPadding.top == 0).
    if (top <= 0 && bottomPad <= 0) return child;
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: bottomPad),
      child: child,
    );
  }
}
