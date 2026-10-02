import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import 'lani_motion.dart';
import 'lani_springs.dart';

/// iOS 26 interactive Liquid Glass press — spring scale + bounce + specular lift.
///
/// Shared by kit chrome and buyer native_glass widgets so every glass control
/// shares the same ~0.94 press feel.
class LaniLiquidPress extends StatefulWidget {
  const LaniLiquidPress({
    super.key,
    required this.child,
    required this.onTap,
    this.enabled = true,
    this.pressedScale = 0.94,
    this.haptic = true,
  });

  final Widget child;
  final VoidCallback onTap;
  final bool enabled;
  final double pressedScale;
  final bool haptic;

  @override
  State<LaniLiquidPress> createState() => _LaniLiquidPressState();
}

class _LaniLiquidPressState extends State<LaniLiquidPress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );

  bool _down = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _springTo(double target) {
    if (!mounted) return;
    if (MediaQuery.disableAnimationsOf(context) ||
        LaniMotion.reduced(context)) {
      _c.value = target;
      return;
    }
    final sim = SpringSimulation(
      LaniSprings.bouncy,
      _c.value,
      target,
      _c.velocity,
    );
    _c.animateWith(sim);
  }

  void _setDown(bool down) {
    if (!widget.enabled) return;
    _down = down;
    _springTo(down ? widget.pressedScale : 1.0);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setDown(true),
      onTapUp: (_) {
        _setDown(false);
        if (!widget.enabled) return;
        if (widget.haptic) HapticFeedback.selectionClick();
        widget.onTap();
      },
      onTapCancel: () => _setDown(false),
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          final s = _c.value.clamp(0.88, 1.08);
          final lift = _down ? 0.12 : 0.0;
          return Transform.scale(
            scale: s,
            filterQuality: FilterQuality.medium,
            child: Stack(
              alignment: Alignment.center,
              children: [
                child!,
                if (lift > 0)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Colors.white.withValues(alpha: 0.35 * lift * 8),
                              Colors.white.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
        child: widget.child,
      ),
    );
  }
}
