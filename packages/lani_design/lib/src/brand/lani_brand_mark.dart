import 'package:flutter/material.dart';
import 'package:lani_design/src/tokens.dart';

/// Square “L” mark tile — same glyph as [LaniBrandWordmark], tinted for the
/// active app (buyer Ocean / supplier green / staff rose).
///
/// Prefer this over baked PNG assets so supplier/admin never show Ocean blue.
class LaniBrandMark extends StatelessWidget {
  const LaniBrandMark({
    super.key,
    this.size = 32,
    this.brand,
    this.color,
    this.radius,
  });

  final double size;
  final LaniAppBrand? brand;
  final Color? color;

  /// Corner radius; defaults to ~22% of [size] (app-icon squircle feel).
  final double? radius;

  Color get _fill {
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
    final rx = radius ?? size * 0.22;
    final scale = size / 64;
    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _fill,
          borderRadius: BorderRadius.circular(rx),
        ),
        child: Center(
          child: SizedBox(
            width: 37.33 * scale,
            height: 48 * scale,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                _pill(0, 4, 9.333, 37.333, 4.667, scale),
                _pill(14, 32, 23.333, 9.333, 4.667, scale),
                _pill(14.667, 17.8, 8.867, 8.867, 2.483, scale),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pill(
    double x,
    double y,
    double w,
    double h,
    double rx,
    double scale,
  ) {
    return Positioned(
      left: x * scale,
      top: y * scale,
      child: Container(
        width: w * scale,
        height: h * scale,
        decoration: BoxDecoration(
          color: LaniOcean.onPrimary,
          borderRadius: BorderRadius.circular(rx * scale),
        ),
      ),
    );
  }
}
