import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';

/// Shared list / filter chrome — compact density (iBazar-like).
abstract final class LaniLayout {
  static double pageInsetOf(BuildContext context) =>
      LaniBreakpoints.of(context).pagePadding;

  static double get pageInset => LaniSpace.md;
  static const double listTop = 4;
  static const double listBottom = 20;
  static const double listBottomWithFab = 88;
  static const double rowGap = 6;
  static const double filterStripHeight = 40;
  static const double chipGap = 6;
  static const double searchTop = 8;
  static const double searchBottom = 2;

  static EdgeInsets listPadding({
    required bool hasFab,
    BuildContext? context,
  }) {
    final inset = context != null ? pageInsetOf(context) : pageInset;
    return EdgeInsets.fromLTRB(
      inset,
      listTop,
      inset,
      hasFab ? listBottomWithFab : listBottom,
    );
  }

  static EdgeInsets searchPaddingOf(BuildContext context) =>
      EdgeInsets.fromLTRB(
        pageInsetOf(context),
        searchTop,
        pageInsetOf(context),
        searchBottom,
      );

  static EdgeInsets get searchPadding =>
      EdgeInsets.fromLTRB(pageInset, searchTop, pageInset, searchBottom);

  static EdgeInsets filterStripPaddingOf(BuildContext context) =>
      EdgeInsets.symmetric(horizontal: pageInsetOf(context));

  static EdgeInsets get filterStripPadding =>
      EdgeInsets.symmetric(horizontal: pageInset);
}
