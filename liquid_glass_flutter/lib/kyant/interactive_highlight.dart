import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Port of Kyant `InteractiveHighlight` — press scale + drag offset.
class InteractiveHighlightController extends ChangeNotifier {
  InteractiveHighlightController();

  double pressProgress = 0;
  Offset offset = Offset.zero;
  bool _pressed = false;
  Ticker? _ticker;
  double _pressTarget = 0;

  void attachTicker(TickerProvider vsync) {
    _ticker ??= vsync.createTicker(_onTick)..start();
  }

  void _onTick(Duration _) {
    final d = _pressTarget - pressProgress;
    if (d.abs() < 0.008) {
      if (pressProgress != _pressTarget) {
        pressProgress = _pressTarget;
        notifyListeners();
      }
      return;
    }
    pressProgress += d * 0.28;
    notifyListeners();
  }

  void onPointerDown(Offset local) {
    _pressed = true;
    offset = Offset.zero;
    _pressTarget = 1;
    notifyListeners();
  }

  void onPointerMove(Offset delta) {
    if (!_pressed) return;
    offset += delta;
    notifyListeners();
  }

  void onPointerUp() {
    _pressed = false;
    offset = Offset.zero;
    _pressTarget = 0;
    notifyListeners();
  }

  Matrix4 transformFor(Size size) {
    final progress = pressProgress;
    final scale = _lerp(1, 1 + 4 / math.max(size.height, 1), progress);
    final maxOffset = size.shortestSide;
    const initialDerivative = 0.05;
    final tx =
        maxOffset * _tanh(initialDerivative * offset.dx / maxOffset);
    final ty =
        maxOffset * _tanh(initialDerivative * offset.dy / maxOffset);
    final maxDragScale = 4 / math.max(size.height, 1);
    final angle = math.atan2(offset.dy, offset.dx);
    final sx = scale +
        maxDragScale *
            (math.cos(angle) * offset.dx / math.max(size.longestSide, 1)).abs() *
            math.min(size.width / math.max(size.height, 1), 1);
    final sy = scale +
        maxDragScale *
            (math.sin(angle) * offset.dy / math.max(size.longestSide, 1)).abs() *
            math.min(size.height / math.max(size.width, 1), 1);
    return Matrix4.translationValues(tx, ty, 0)
      ..scaleByDouble(sx, sy, 1, 1);
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  static double _tanh(double x) {
    final e2 = math.exp(2 * x.clamp(-20.0, 20.0));
    return (e2 - 1) / (e2 + 1);
  }

  @override
  void dispose() {
    _ticker?.dispose();
    super.dispose();
  }
}

class InteractiveHighlight extends StatefulWidget {
  const InteractiveHighlight({
    super.key,
    required this.child,
    this.enabled = true,
  });

  final Widget child;
  final bool enabled;

  @override
  State<InteractiveHighlight> createState() => _InteractiveHighlightState();
}

class _InteractiveHighlightState extends State<InteractiveHighlight>
    with SingleTickerProviderStateMixin {
  late final InteractiveHighlightController _ctrl =
      InteractiveHighlightController();

  @override
  void initState() {
    super.initState();
    _ctrl.attachTicker(this);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return ListenableBuilder(
      listenable: _ctrl,
      builder: (context, _) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final size = Size(
              constraints.maxWidth.isFinite ? constraints.maxWidth : 120,
              constraints.maxHeight.isFinite ? constraints.maxHeight : 48,
            );
            return Listener(
              onPointerDown: (e) => _ctrl.onPointerDown(e.localPosition),
              onPointerMove: (e) => _ctrl.onPointerMove(e.delta),
              onPointerUp: (_) => _ctrl.onPointerUp(),
              onPointerCancel: (_) => _ctrl.onPointerUp(),
              child: Transform(
                alignment: Alignment.center,
                transform: _ctrl.transformFor(size),
                child: widget.child,
              ),
            );
          },
        );
      },
    );
  }
}
