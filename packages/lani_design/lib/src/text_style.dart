import 'package:flutter/widgets.dart';

/// Copy ambient [DefaultTextStyle] so custom color/size never drops the UI font.
///
/// Prefer this (or `Theme.of(context).textTheme.*.copyWith`) over bare
/// `TextStyle(color: …)` / `const TextStyle(…)` when styling kit text.
TextStyle laniInheritTextStyle(
  BuildContext context, {
  Color? color,
  double? fontSize,
  FontWeight? fontWeight,
  double? height,
  TextDecoration? decoration,
  Color? decorationColor,
  FontStyle? fontStyle,
  double? letterSpacing,
}) {
  return DefaultTextStyle.of(context).style.copyWith(
        color: color,
        fontSize: fontSize,
        fontWeight: fontWeight,
        height: height,
        decoration: decoration,
        decorationColor: decorationColor,
        fontStyle: fontStyle,
        letterSpacing: letterSpacing,
      );
}
