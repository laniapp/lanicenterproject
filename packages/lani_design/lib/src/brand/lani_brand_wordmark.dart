import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lani_design/src/tokens.dart';
import 'package:lani_design/src/ui_font.dart';

/// Canonical “Lani” lockup.
///
/// Flutter's SVG renderer does not paint `<text>`, so apps render the lockup
/// natively. The chip hugs the word. The old 248×64 box was drawn for
/// “Lani Center” and left an empty stretch after the name became “Lani”.
///
/// Color follows [brand] when set, else [color], else [LaniBrandTokens.primary]
/// for the active app (buyer Ocean / supplier green / staff rose).
///
/// Layout is **always physical LTR** (L mark on the left, Latin text after).
/// Never uses [Row]/ [AlignmentDirectional], or ambient RTL Directionality.
class LaniBrandWordmark extends StatelessWidget {
  const LaniBrandWordmark({
    super.key,
    this.height = 40,
    this.maxWidth = 220,
    this.brand,
    this.color,
    this.label,
  });

  /// Buyer Ocean — kept for call sites that still reference the constant.
  static const Color ocean = Color(0xFF2563EB);

  /// Geometry in a 64-tall lockup. The gap is the space after the L, not the
  /// leftover from the longer name.
  static const double _padL = 13.333;
  static const double _padR = 14;
  static const double _glyphW = 37.333;
  static const double _gap = 12;
  static const double _font = 30;
  static const double _track = -0.7;

  static double textLeft(double scale) => (_padL + _glyphW + _gap) * scale;

  static TextStyle lockupStyle({
    required String? family,
    required List<String> fallback,
    required double scale,
    required Color color,
  }) {
    return TextStyle(
      fontFamily: family,
      fontFamilyFallback: fallback,
      fontSize: _font * scale,
      fontWeight: FontWeight.w800,
      color: color,
      height: 1,
      letterSpacing: _track * scale,
    );
  }

  /// Width of the chip for [label] at [height], including the mark and pads.
  static double lockupWidth({
    required double height,
    required String label,
    required String? family,
    required List<String> fallback,
  }) {
    final scale = height / 64;
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: lockupStyle(
          family: family,
          fallback: fallback,
          scale: scale,
          color: const Color(0xFFFFFFFF),
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
      maxLines: 1,
    )..layout();
    final width = textLeft(scale) + painter.width + (_padR * scale);
    painter.dispose();
    return width;
  }

  final double height;
  final double maxWidth;
  final LaniAppBrand? brand;
  final Color? color;

  /// Optional label override (defaults to “Lani”).
  final String? label;

  Color get _chip {
    if (color != null) return color!;
    if (brand != null) {
      return switch (brand!) {
        LaniAppBrand.buyer => LaniOcean.primary,
        LaniAppBrand.supplier => LaniSupplier.primary,
        LaniAppBrand.staff => LaniStaff.primary,
        LaniAppBrand.pos => LaniPos.primary,
        LaniAppBrand.support => LaniSupport.primary,
      };
    }
    return LaniBrandTokens.primary;
  }

  @override
  Widget build(BuildContext context) {
    final scale = height / 64;
    final chipRx = 14 * scale;
    final family = LaniUiFont.nunito.packageFamily;
    final fallback = LaniUiFont.fallbacksForFamily(family);
    final word = label ?? 'Lani';
    final style = lockupStyle(
      family: family,
      fallback: fallback,
      scale: scale,
      color: LaniOcean.onPrimary,
    );
    final natural = lockupWidth(
      height: height,
      label: word,
      family: family,
      fallback: fallback,
    );
    final width = math.min(maxWidth, natural);
    final padL = _padL * scale;
    final padR = _padR * scale;
    final glyphW = _glyphW * scale;
    final wordLeft = textLeft(scale);

    return SizedBox(
      height: height,
      width: width,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _chip,
          borderRadius: BorderRadius.circular(chipRx),
        ),
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned(
              left: padL,
              top: 0,
              bottom: 0,
              width: glyphW,
              child: _LockupLGlyph(scale: scale),
            ),
            Positioned(
              left: wordLeft,
              right: padR,
              top: 0,
              bottom: 0,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  word,
                  textDirection: TextDirection.ltr,
                  textScaler: TextScaler.noScaling,
                  style: style,
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LockupLGlyph extends StatelessWidget {
  const _LockupLGlyph({required this.scale});

  final double scale;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 37.33 * scale,
      height: 64 * scale,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          _pill(0, 13.333, 9.333, 37.333, 4.667),
          _pill(14, 41.333, 23.333, 9.333, 4.667),
          _pill(14.667, 27.133, 8.867, 8.867, 2.483),
        ],
      ),
    );
  }

  Widget _pill(double x, double y, double w, double h, double rx) {
    final s = scale;
    return Positioned(
      left: x * s,
      top: y * s,
      child: Container(
        width: w * s,
        height: h * s,
        decoration: BoxDecoration(
          color: LaniOcean.onPrimary,
          borderRadius: BorderRadius.circular(rx * s),
        ),
      ),
    );
  }
}
