import 'package:flutter/animation.dart';
import 'package:flutter/physics.dart';

/// Cubic easing curves ported from Telegram for Android
/// (`org.telegram.ui.Components.CubicBezierInterpolator`).
///
/// Control points are the literal values from that class, so motion here reads
/// the same as Telegram rather than approximating it with Material curves.
abstract final class LaniCurves {
  /// CSS `ease`. Telegram's general-purpose default and snap-back curve.
  static const Cubic standard = Cubic(0.25, 0.1, 0.25, 1.0);

  /// Telegram's signature decelerate — sheets, settles, most "appear" motion.
  static const Cubic easeOutQuint = Cubic(0.23, 1.0, 0.32, 1.0);

  static const Cubic easeOut = Cubic(0.0, 0.0, 0.58, 1.0);
  static const Cubic easeIn = Cubic(0.42, 0.0, 1.0, 1.0);
  static const Cubic easeBoth = Cubic(0.42, 0.0, 0.58, 1.0);

  /// Overshoot cubic. Prefer [LaniSprings] for anything interruptible.
  static const Cubic easeOutBack = Cubic(0.34, 1.56, 0.64, 1.0);

  static const Cubic emphasizedDecelerate = Cubic(0.05, 0.7, 0.1, 1.0);
  static const Cubic emphasizedAccelerate = Cubic(0.3, 0.0, 0.8, 0.15);

  /// Drives Telegram's list-item translation and keyboard pan.
  static const Cubic list = Cubic(
    0.19919472913616398,
    0.010644531250000006,
    0.27920937042459737,
    0.91025390625,
  );

  /// Short ease-out for liquid presets. Same control points as `--lani-ease`.
  static const Cubic fluidEase = Cubic(0.22, 1.0, 0.36, 1.0);
}

/// Interruptible spring plus the short curve it maps onto.
///
/// [duration] stays inside 150–280ms. [spring] is critically damped and
/// settles in about that same window. When [reduced] is true, [animate]
/// writes the target immediately and [resolveDuration] is [Duration.zero].
class LaniSpringPreset {
  const LaniSpringPreset({
    required this.spring,
    required this.duration,
    required this.curve,
  });

  final SpringDescription spring;
  final Duration duration;
  final Curve curve;

  Duration resolveDuration(bool reduced) => reduced ? Duration.zero : duration;

  Curve resolveCurve(bool reduced) => reduced ? Curves.linear : curve;

  void animate(
    AnimationController controller, {
    required bool reduced,
    required double target,
  }) {
    if (reduced) {
      controller.value = target;
      return;
    }
    controller.animateWith(
      SpringSimulation(spring, controller.value, target, controller.velocity),
    );
  }
}

/// Physics springs for gesture-driven motion, ported from Telegram's
/// AndroidX `SpringForce` usages (stiffness + damping ratio, mass 1).
///
/// Use these instead of a duration+curve wherever the user can interrupt the
/// animation mid-flight — a spring absorbs the current velocity, a tween cannot.
abstract final class LaniSprings {
  static SpringDescription _spring(double stiffness, double ratio) =>
      SpringDescription.withDampingRatio(
        mass: 1.0,
        stiffness: stiffness,
        ratio: ratio,
      );

  /// Gentle settle for floating elements. Telegram: FAB auto-position.
  static final SpringDescription gentle = _spring(350, 1.0);

  /// Menus and popups appearing. Telegram: sender-select popup.
  static final SpringDescription popup = _spring(750, 1.0);

  /// Sheet finger-tracking while dragging. Telegram: attach-alert drag.
  static final SpringDescription sheetDrag = _spring(500, 0.75);

  /// Sheet settling — slightly softer (iOS glass sheet feel).
  static final SpringDescription sheetSettle = _spring(900, 0.92);

  /// Snappy menus — near-instant.
  static final SpringDescription snappy = _spring(1200, 0.95);

  /// Light bounce for glass tiles (softer settle — iOS interactive glass).
  static final SpringDescription bouncy = _spring(520, 0.82);

  /// iOS-like interruptible push.
  static final SpringDescription iosPush = _spring(480, 0.86);

  /// Glass settle, about 280ms, no overshoot. Curve: [LaniCurves.fluidEase].
  static final LaniSpringPreset liquidSpring = LaniSpringPreset(
    spring: _spring(2300, 1),
    duration: const Duration(milliseconds: 280),
    curve: LaniCurves.fluidEase,
  );

  /// Press and chip settle, about 160ms, no overshoot.
  static final LaniSpringPreset snappySpring = LaniSpringPreset(
    spring: _spring(7700, 1),
    duration: const Duration(milliseconds: 160),
    curve: Curves.easeOutCubic,
  );

  /// Sheet settle, about 260ms, no overshoot. Curve: [LaniCurves.fluidEase].
  static final LaniSpringPreset sheetSpring = LaniSpringPreset(
    spring: _spring(2700, 1),
    duration: const Duration(milliseconds: 260),
    curve: LaniCurves.fluidEase,
  );
}

/// Interaction thresholds from Telegram's gesture handlers. Distances that
/// Telegram expresses in centimetres are kept in centimetres — they are
/// physical-size targets, not logical-pixel ones.
abstract final class LaniGesture {
  /// Horizontal travel before an edge-swipe back begins (`ActionBarLayout`).
  static const double swipeStartCm = 0.4;

  /// Vertical travel before a sheet drag-dismiss commits (`BottomSheet`).
  static const double sheetDismissCm = 0.8;

  /// Fling speed that commits a gesture regardless of distance, in px/s.
  /// Telegram uses the same value for page back-swipe and sheet dismiss.
  static const double flingVelocity = 3500.0;

  /// Fraction of width a back-swipe must pass to commit without a fling.
  static const double swipeCommitFraction = 1 / 3;

  /// Distance an incoming page travels on push, in logical pixels.
  static const double pageSlideInset = 48.0;

  /// Scrim opacity behind a modal sheet (Telegram `dimBehindAlpha = 51`).
  static const double sheetScrimOpacity = 51 / 255;

  /// Scale a surface drops to while pressed (iOS 26 interactive glass ~6%).
  static const double pressScale = 0.94;
}
