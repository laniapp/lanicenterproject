import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Soft glide scroll — long, quiet flings; hard stop at content ends.
class LaniScrollPhysics extends ScrollPhysics {
  const LaniScrollPhysics({super.parent});

  @override
  LaniScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return LaniScrollPhysics(parent: buildParent(ancestor));
  }

  /// Soft settle — lower stiffness, gentle damping (Telegram / iOS-like).
  @override
  SpringDescription get spring => const SpringDescription(
        mass: 0.42,
        stiffness: 72,
        damping: 13.2,
      );

  @override
  double get dragStartDistanceMotionThreshold => 3.5;

  @override
  double get minFlingDistance => 2.0;

  @override
  double get minFlingVelocity => 40.0;

  @override
  double get maxFlingVelocity => 7000.0;

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    final tolerance = toleranceFor(position);
    if (position.outOfRange) {
      return ScrollSpringSimulation(
        spring,
        position.pixels,
        position.pixels.clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        ),
        velocity,
        tolerance: tolerance,
      );
    }
    if (velocity.abs() < tolerance.velocity) return null;
    if (velocity > 0.0 && position.pixels >= position.maxScrollExtent) {
      return null;
    }
    if (velocity < 0.0 && position.pixels <= position.minScrollExtent) {
      return null;
    }
    // Lower friction = longer, softer glide after finger lift.
    return ClampingScrollSimulation(
      position: position.pixels,
      velocity: velocity * 0.92,
      tolerance: tolerance,
      friction: 0.078,
    );
  }
}

/// App-wide [ScrollBehavior] — soft flings, hard content limits, no stretch.
class LaniScrollBehavior extends MaterialScrollBehavior {
  const LaniScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.stylus,
        PointerDeviceKind.invertedStylus,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.mouse,
      };

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    switch (getPlatform(context)) {
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return const BouncingScrollPhysics(
          decelerationRate: ScrollDecelerationRate.normal,
          parent: LaniScrollPhysics(),
        );
      default:
        // Soft clamp glide on Android — no rubber-band into empty void.
        return const LaniScrollPhysics(
          parent: ClampingScrollPhysics(),
        );
    }
  }

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }

  @override
  TargetPlatform getPlatform(BuildContext context) {
    if (kIsWeb) return TargetPlatform.android;
    return super.getPlatform(context);
  }
}
