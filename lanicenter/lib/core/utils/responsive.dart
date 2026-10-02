// File: lib/core/utils/responsive.dart
import 'package:flutter/material.dart';

class Responsive {
  Responsive._();

  static int productColumns(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    if (w >= 1200) return 4;
    if (w >= 800) return 3;
    return 2;
  }

  static bool isTablet(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= 800;

  static double pagePadding(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    if (w >= 1200) return 28;
    if (w >= 800) return 20;
    return 12;
  }

  /// Dense iBazzar-style tiles (shorter cards = more visible per screen).
  static double gridAspect(BuildContext context) {
    final cols = productColumns(context);
    if (cols >= 4) return 0.80;
    if (cols == 3) return 0.78;
    return 0.76;
  }
}
