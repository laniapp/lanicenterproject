import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';

/// Static brand mark for splash / loading — no rotation or orbit motion.
class ElegantLogoAnimation extends StatelessWidget {
  final double size;
  const ElegantLogoAnimation({super.key, this.size = 200});

  @override
  Widget build(BuildContext context) {
    final mark = (size * 0.42).clamp(56.0, 120.0);
    return SizedBox(
      width: size,
      height: size,
      child: Center(
        child: Container(
          width: mark + 28,
          height: mark + 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: LaniPos.primarySoft.withValues(alpha: 0.9),
            boxShadow: [
              BoxShadow(
                color: LaniPos.primary.withValues(alpha: 0.18),
                blurRadius: 28,
                spreadRadius: 2,
              ),
            ],
          ),
          child: LaniBrandMark(
            size: mark,
            brand: LaniAppBrand.pos,
          ),
        ),
      ),
    );
  }
}
