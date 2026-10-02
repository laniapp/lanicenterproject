import 'package:flutter/material.dart';
import 'package:liquid_glass_flutter/catalog/backdrop_demo_scaffold.dart';
import 'package:liquid_glass_flutter/catalog/components/liquid_button.dart';

/// Exact Buttons demo from Kyant `ButtonsContent`.
class ButtonsContent extends StatelessWidget {
  const ButtonsContent({super.key});

  @override
  Widget build(BuildContext context) {
    return BackdropDemoScaffold(
      builder: (context) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LiquidButton(
              onClick: () {},
              child: const Text(
                'Transparent Liquid Button',
                style: TextStyle(color: Colors.black, fontSize: 15),
              ),
            ),
            const SizedBox(height: 16),
            LiquidButton(
              onClick: () {},
              surfaceColor: Colors.white.withValues(alpha: 0.3),
              child: const Text(
                'Surface Liquid Button',
                style: TextStyle(color: Colors.black, fontSize: 15),
              ),
            ),
            const SizedBox(height: 16),
            LiquidButton(
              onClick: () {},
              tint: const Color(0xFF0088FF),
              child: const Text(
                'Tinted Liquid Button',
                style: TextStyle(color: Colors.white, fontSize: 15),
              ),
            ),
            const SizedBox(height: 16),
            LiquidButton(
              onClick: () {},
              tint: const Color(0xFFFF8D28),
              child: const Text(
                'Tinted Liquid Button',
                style: TextStyle(color: Colors.white, fontSize: 15),
              ),
            ),
          ],
        );
      },
    );
  }
}
