import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lani_design/src/motion/lani_motion.dart';
import 'package:lani_design/src/motion/lani_springs.dart';

/// Telegram-style edge back-swipe for pushed routes (RTL-aware).
///
/// Place as the root of a pushed page. Dragging from the leading edge
/// (right in RTL, left in LTR) pops when distance or fling velocity commits.
class LaniBackSwipe extends StatefulWidget {
  const LaniBackSwipe({
    super.key,
    required this.child,
    this.enabled = true,
  });

  final Widget child;
  final bool enabled;

  @override
  State<LaniBackSwipe> createState() => _LaniBackSwipeState();
}

class _LaniBackSwipeState extends State<LaniBackSwipe>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _tracking = false;
  double _width = 1;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController.unbounded(vsync: this, value: 0);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  double _cmToPx(BuildContext context, double cm) {
    // ~38 logical px per cm at ~160 dpi baseline; scale with devicePixelRatio lightly.
    final dpr = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0);
    return cm * 38 * (0.85 + 0.15 * dpr);
  }

  void _onDragStart(DragStartDetails d, bool rtl) {
    if (!widget.enabled || LaniMotion.reduced(context)) return;
    final edge = _cmToPx(context, LaniGesture.swipeStartCm) + 24;
    final x = d.globalPosition.dx;
    final fromLeading = rtl ? (x >= _width - edge) : (x <= edge);
    if (!fromLeading) return;
    _tracking = true;
    _ctrl.stop();
  }

  void _onDragUpdate(DragUpdateDetails d, bool rtl) {
    if (!_tracking) return;
    final dx = d.primaryDelta ?? 0;
    final signed = rtl ? -dx : dx;
    final next = (_ctrl.value + signed).clamp(0.0, _width);
    _ctrl.value = next;
  }

  Future<void> _onDragEnd(DragEndDetails d, bool rtl) async {
    if (!_tracking) return;
    _tracking = false;
    final v = d.primaryVelocity ?? 0;
    final fling = rtl ? -v : v;
    final progress = _ctrl.value / _width;
    final commit = progress >= LaniGesture.swipeCommitFraction ||
        fling >= LaniGesture.flingVelocity;

    if (commit && Navigator.of(context).canPop()) {
      LaniMotion.lightHaptic();
      Navigator.of(context).pop();
      return;
    }

    // Snap back with Telegram sheet-settle spring feel approximated as easeOutQuint.
    await _ctrl.animateTo(
      0,
      duration: LaniMotion.page,
      curve: LaniCurves.easeOutQuint,
    );
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    _width = math.max(1, MediaQuery.sizeOf(context).width);
    final canSwipe = widget.enabled && !LaniMotion.reduced(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        _width = math.max(1, constraints.maxWidth);
        return GestureDetector(
          onHorizontalDragStart:
              canSwipe ? (d) => _onDragStart(d, rtl) : null,
          onHorizontalDragUpdate:
              canSwipe ? (d) => _onDragUpdate(d, rtl) : null,
          onHorizontalDragEnd: canSwipe ? (d) => _onDragEnd(d, rtl) : null,
          behavior: HitTestBehavior.translucent,
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (context, child) {
              final t = (_ctrl.value / _width).clamp(0.0, 1.0);
              final sign = rtl ? -1.0 : 1.0;
              return Transform.translate(
                offset: Offset(_ctrl.value * sign, 0),
                child: Opacity(
                  opacity: (1.0 - t * 0.15).clamp(0.7, 1.0),
                  child: child,
                ),
              );
            },
            child: widget.child,
          ),
        );
      },
    );
  }
}
