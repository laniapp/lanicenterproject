import 'package:flutter/material.dart';
import 'package:liquid_glass_flutter/catalog/backdrop_demo_scaffold.dart';
import 'package:liquid_glass_flutter/catalog/liquid_glass_settings.dart';
import 'package:liquid_glass_flutter/kyant/kyant_liquid_glass.dart';

/// Slider demo — Kyant `SliderContent` layout with Kyant lens track.
class SliderContent extends StatefulWidget {
  const SliderContent({super.key});

  @override
  State<SliderContent> createState() => _SliderContentState();
}

class _SliderContentState extends State<SliderContent> {
  double _value = 50;

  @override
  Widget build(BuildContext context) {
    final isLight = catalogIsLight(context);
    final bg = isLight ? Colors.white : const Color(0xFF121212);

    return BackdropDemoScaffold(
      builder: (context) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: _LiquidSlider(
                value: _value,
                onChanged: (v) => setState(() => _value = v),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              margin: const EdgeInsets.all(24),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(32),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: _LiquidSlider(
                  value: _value,
                  onChanged: (v) => setState(() => _value = v),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _LiquidSlider extends StatelessWidget {
  const _LiquidSlider({required this.value, required this.onChanged});

  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final t = (value / 100).clamp(0.0, 1.0);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragUpdate: (d) {
            final next = ((value + d.delta.dx / w * 100).clamp(0.0, 100.0));
            onChanged(next);
          },
          onTapDown: (d) {
            onChanged((d.localPosition.dx / w * 100).clamp(0.0, 100.0));
          },
          child: SizedBox(
            height: 44,
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                KyantLiquidGlass(
                  height: 28,
                  width: w,
                  surfaceColor: Colors.white.withValues(alpha: 0.2),
                  baseRefractionHeightDp: 10,
                  baseRefractionAmountDp: 20,
                  padding: EdgeInsets.zero,
                  child: const SizedBox.expand(),
                ),
                Positioned(
                  left: (w - 36) * t,
                  child: KyantLiquidGlass(
                    width: 36,
                    height: 36,
                    surfaceColor: Colors.white.withValues(alpha: 0.9),
                    baseBlurDp: 1,
                    baseRefractionHeightDp: 8,
                    baseRefractionAmountDp: 14,
                    padding: EdgeInsets.zero,
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
