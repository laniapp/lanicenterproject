import 'package:flutter/material.dart';
import 'package:liquid_glass_flutter/catalog/backdrop_demo_scaffold.dart';
import 'package:liquid_glass_flutter/catalog/liquid_glass_settings.dart';
import 'package:liquid_glass_flutter/kyant/kyant_liquid_glass.dart';

const _lorem =
    'Lorem ipsum dolor sit amet, consectetur adipiscing elit. Sed do eiusmod '
    'tempor incididunt ut labore et dolore magna aliqua. Ut enim ad minim '
    'veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea '
    'commodo consequat. Duis aute irure dolor in reprehenderit in voluptate '
    'velit esse cillum dolore eu fugiat nulla pariatur.';

/// Magnifier — Kyant text card + draggable lens over content.
class MagnifierContent extends StatefulWidget {
  const MagnifierContent({super.key});

  @override
  State<MagnifierContent> createState() => _MagnifierContentState();
}

class _MagnifierContentState extends State<MagnifierContent> {
  Offset _offset = Offset.zero;

  @override
  Widget build(BuildContext context) {
    final isLight = catalogIsLight(context);
    final ink = catalogContentColor(context);
    final accent = isLight ? const Color(0xFF0088FF) : const Color(0xFF0091FF);
    final bg = isLight ? Colors.white : const Color(0xFF121212);

    return BackdropDemoScaffold(
      builder: (context) {
        return Stack(
          alignment: Alignment.center,
          children: [
            Container(
              margin: const EdgeInsets.all(24),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: bg.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(32),
              ),
              child: Text(
                _lorem,
                style: TextStyle(color: ink, fontSize: 16, height: 1.35),
              ),
            ),
            Transform.translate(
              offset: _offset,
              child: GestureDetector(
                onPanUpdate: (d) => setState(() => _offset += d.delta),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 4,
                      height: 24,
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    const SizedBox(height: 8),
                    KyantLiquidGlass(
                      width: 120,
                      height: 80,
                      borderRadius: BorderRadius.circular(40),
                      baseRefractionHeightDp: 32,
                      baseRefractionAmountDp: 48,
                      depthEffect: true,
                      padding: EdgeInsets.zero,
                      child: const SizedBox.expand(),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
