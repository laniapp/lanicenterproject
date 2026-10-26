import 'package:flutter/widgets.dart';
import 'package:lani_design/src/glass/lani_apple_glass.dart';
import 'package:lani_design/src/motion/lani_liquid_press.dart';
import 'package:lani_design/src/surfaces.dart';
import 'package:lani_design/src/tokens.dart';

/// Grouped card for profile / settings tiles — solid Ocean surface, no rim.
///
/// Name kept for call-site stability; Android never uses Impeller blur here
/// (own-layer glass was a mid-range jank source). Soft fill + shadow only.
class LaniImpellerGlassSurface extends StatelessWidget {
  const LaniImpellerGlassSurface({
    super.key,
    required this.child,
    this.height,
    this.padding,
    this.borderRadius = 28,
    this.onTap,
  });

  final Widget child;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final double borderRadius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Widget card;
    if (LaniAppleGlass.paneAllowed(context)) {
      card = LaniAppleGlassPane(
        borderRadius: BorderRadius.circular(borderRadius),
        padding: padding,
        child: height == null ? child : SizedBox(height: height, child: child),
      );
    } else {
      card = Container(
        height: height,
        padding: padding,
        decoration: LaniSurfaces.card(
          color: LaniOcean.surface,
        ).copyWith(borderRadius: BorderRadius.circular(borderRadius)),
        child: child,
      );
    }

    if (onTap == null) return card;
    return LaniLiquidPress(onTap: onTap!, child: card);
  }
}
