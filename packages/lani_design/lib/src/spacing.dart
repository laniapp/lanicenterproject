import 'package:flutter/material.dart';
import 'package:lani_design/src/breakpoints.dart';

/// Spacing + radii — same numbers on every app.
abstract final class LaniSpace {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
  static const double huge = 48;

  static const double radiusXs = 10;
  static const double radiusSm = 14;
  static const double radiusMd = 20; // Apple material tile
  static const double radiusLg = 24;
  static const double radiusXl = 28;
  static const double radius2xl = 34; // Liquid Glass large

  /// @deprecated Prefer [radiusLg]
  static const double radius = radiusLg;

  static const double buttonHeight = 50;
  static const double inputHeight = 48;
  static const double touchTarget = 44; // Apple HIG

  /// Legacy ops aliases (old LaniTokens.space*)
  static const double space1 = xs;
  static const double space2 = sm;
  static const double space3 = md;
  static const double space4 = lg;
  static const double space5 = xl;
  static const double space6 = xxl;
  static const double space8 = xxxl;

  static EdgeInsets pageInsets(BuildContext context) {
    final pad = LaniBreakpoints.of(context).pagePadding;
    return EdgeInsets.symmetric(horizontal: pad, vertical: lg);
  }
}
