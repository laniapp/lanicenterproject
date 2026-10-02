import 'package:flutter/material.dart';
import 'package:liquid_glass_flutter/kyant/interactive_highlight.dart';
import 'package:liquid_glass_flutter/kyant/kyant_liquid_glass.dart';

/// Exact Flutter port of Kyant `LiquidButton`.
class LiquidButton extends StatelessWidget {
  const LiquidButton({
    super.key,
    required this.onClick,
    required this.child,
    this.isInteractive = true,
    this.tint,
    this.surfaceColor,
  });

  final VoidCallback onClick;
  final Widget child;
  final bool isInteractive;
  final Color? tint;
  final Color? surfaceColor;

  @override
  Widget build(BuildContext context) {
    return InteractiveHighlight(
      enabled: isInteractive,
      child: KyantLiquidGlass(
        height: 48,
        onTap: onClick,
        tint: tint,
        surfaceColor: surfaceColor,
        // Kyant: baseRefractionHeightDp = 12, amount = 24, blur = settings.
        baseRefractionHeightDp: 12,
        baseRefractionAmountDp: 24,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: DefaultTextStyle.merge(
          style: const TextStyle(
            fontSize: 15,
            decoration: TextDecoration.none,
            decorationThickness: 0,
          ),
          child: Center(child: child),
        ),
      ),
    );
  }
}
