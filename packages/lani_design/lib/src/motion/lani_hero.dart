import 'package:flutter/material.dart';
import 'package:lani_design/src/motion/lani_motion.dart';

/// Shared-element style Hero for catalog → detail transitions.
///
/// Under reduced motion the tag is omitted so Flutter skips the flight.
class LaniHero extends StatelessWidget {
  const LaniHero({
    super.key,
    required this.tag,
    required this.child,
    this.enabled = true,
  });

  final Object tag;
  final Widget child;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (!enabled || LaniMotion.reduced(context)) return child;
    return Hero(
      tag: tag,
      createRectTween: (begin, end) =>
          MaterialRectArcTween(begin: begin, end: end),
      flightShuttleBuilder:
          (flightContext, animation, direction, fromContext, toContext) {
        final fromHero = fromContext.widget as Hero;
        return FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          ),
          child: fromHero.child,
        );
      },
      child: child,
    );
  }
}

/// Stable Hero tag for a product image (list ↔ PDP).
Object laniProductHeroTag(String productId, {String? variantId}) {
  final v = (variantId ?? '').trim();
  return v.isEmpty ? 'lani-product-$productId' : 'lani-product-$productId-$v';
}
