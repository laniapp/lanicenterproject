import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Shared breakpoints and layout helpers for phone / tablet / desktop.
class AppResponsive {
  AppResponsive._();

  static const double phoneBreakpoint = 600;
  static const double tabletBreakpoint = 1024;

  static Size sizeOf(BuildContext context) => MediaQuery.sizeOf(context);

  static bool isPhone(BuildContext context) =>
      sizeOf(context).shortestSide < phoneBreakpoint;

  static bool isTablet(BuildContext context) {
    final s = sizeOf(context).shortestSide;
    return s >= phoneBreakpoint && s < tabletBreakpoint;
  }

  static bool isLandscape(BuildContext context) =>
      MediaQuery.orientationOf(context) == Orientation.landscape;

  static bool isPortrait(BuildContext context) =>
      MediaQuery.orientationOf(context) == Orientation.portrait;

  /// Narrow width (portrait phone, or very small landscape height/width).
  static bool isCompact(BuildContext context) =>
      sizeOf(context).width < phoneBreakpoint;

  static EdgeInsets pagePadding(BuildContext context) {
    if (isCompact(context)) {
      return const EdgeInsets.symmetric(horizontal: 12, vertical: 12);
    }
    return const EdgeInsets.all(24);
  }

  static double dialogWidth(BuildContext context, {double maxWidth = 420}) {
    final w = sizeOf(context).width;
    return math.min(maxWidth, w * 0.92);
  }

  static double dialogMaxHeight(BuildContext context, {double fraction = 0.75}) {
    return sizeOf(context).height * fraction;
  }

  static int gridColumns(
    BuildContext context, {
    int phone = 1,
    int phoneLandscape = 2,
    int tablet = 3,
    int desktop = 3,
  }) {
    final width = sizeOf(context).width;
    if (width < phoneBreakpoint) {
      return isLandscape(context) ? phoneLandscape : phone;
    }
    if (width < tabletBreakpoint) return tablet;
    return desktop;
  }

  static double logoSize(BuildContext context, {double preferred = 122}) {
    final shortest = sizeOf(context).shortestSide;
    return math.min(preferred, shortest * 0.28).clamp(72.0, preferred);
  }

  static double splashLogoSize(BuildContext context) {
    final shortest = sizeOf(context).shortestSide;
    return (shortest * 0.35).clamp(120.0, 200.0);
  }
}
