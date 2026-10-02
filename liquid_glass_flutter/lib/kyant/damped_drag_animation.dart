import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// Flutter port of Kyant `DampedDragAnimation`.
class DampedDragAnimation extends ChangeNotifier {
  DampedDragAnimation({
    required TickerProvider vsync,
    required double initialValue,
    required this.min,
    required this.max,
    this.visibilityThreshold = 0.001,
    this.initialScale = 1,
    this.pressedScale = 1.2,
  })  : _value = initialValue,
        _target = initialValue,
        scaleX = initialScale,
        scaleY = initialScale {
    _ticker = vsync.createTicker(_tick)..start();
  }

  final double min;
  final double max;
  final double visibilityThreshold;
  final double initialScale;
  final double pressedScale;

  late final Ticker _ticker;

  double _value;
  double _target;
  double _velocity = 0;
  double pressProgress = 0;
  double scaleX;
  double scaleY;

  double _pressTarget = 0;
  double _scaleTarget = 1;
  bool _releaseAfterSettle = false;

  double get value => _value;
  double get targetValue => _target;

  void press() {
    _pressTarget = 1;
    _scaleTarget = pressedScale;
  }

  void release() {
    _pressTarget = 0;
    _scaleTarget = initialScale;
    _releaseAfterSettle = false;
  }

  void updateValue(double v) {
    _target = v.clamp(min, max);
  }

  void animateToValue(double v) {
    press();
    _target = v.clamp(min, max);
    _releaseAfterSettle = true;
  }

  void _tick(Duration _) {
    const dt = 1 / 60;
    var dirty = false;

    // Spring toward target (stiffness 1000, damping ratio ~1).
    const stiffness = 1000.0;
    final damp = 2 * math.sqrt(stiffness);
    final x = _value - _target;
    final accel = -stiffness * x - damp * _velocity;
    _velocity += accel * dt;
    _value += _velocity * dt;

    if ((_value - _target).abs() < visibilityThreshold &&
        _velocity.abs() < 0.02) {
      if (_value != _target) dirty = true;
      _value = _target;
      _velocity = 0;
      if (_releaseAfterSettle) release();
    } else {
      dirty = true;
    }

    final nextPress = _approach(pressProgress, _pressTarget, 28, dt);
    final nextSx = _approach(scaleX, _scaleTarget, 18, dt);
    final nextSy = _approach(scaleY, _scaleTarget, 20, dt);
    if (nextPress != pressProgress ||
        nextSx != scaleX ||
        nextSy != scaleY) {
      pressProgress = nextPress;
      scaleX = nextSx;
      scaleY = nextSy;
      dirty = true;
    }

    if (dirty) notifyListeners();
  }

  static double _approach(double current, double target, double rate, double dt) {
    final t = 1 - math.exp(-rate * dt);
    final next = current + (target - current) * t;
    if ((next - target).abs() < 0.001) return target;
    return next;
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}
