import 'package:flutter/material.dart';
import 'package:lani_design/src/tokens.dart';
import 'package:lani_design/src/ui_font.dart';

/// Canonical “Lani” lockup — matches `server/public/logo-wordmark.svg`.
///
/// Flutter's SVG renderer does not paint `<text>`, so apps render the lockup
/// natively while the server keeps using the SVG for photo watermarks.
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
    final ambient = DefaultTextStyle.of(context).style;
    final family = ambient.fontFamily ?? LaniUiFont.nunito.packageFamily;
    final fallback = ambient.fontFamilyFallback;
    final lockup = Directionality(
      textDirection: TextDirection.ltr,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _chip,
          borderRadius: BorderRadius.circular(14 * scale),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(13.333 * scale, 0, 14 * scale, 0),
          child: SizedBox(
            height: height,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _LockupLGlyph(scale: scale),
                SizedBox(width: 12 * scale),
                Text(
                  label ?? 'Lani',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontFamily: family,
                    fontFamilyFallback: fallback,
                    fontSize: 30 * scale,
                    fontWeight: FontWeight.w800,
                    color: LaniOcean.onPrimary,
                    height: 1.0,
                    letterSpacing: -0.7 * scale,
                  ),
                  maxLines: 1,
                  softWrap: false,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: height),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: lockup,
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
