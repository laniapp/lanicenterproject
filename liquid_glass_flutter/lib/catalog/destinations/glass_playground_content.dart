import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:liquid_glass_flutter/catalog/backdrop_demo_scaffold.dart';
import 'package:liquid_glass_flutter/catalog/liquid_glass_settings.dart';
import 'package:liquid_glass_flutter/kyant/kyant_liquid_glass.dart';

/// Glass settings — Kyant `GlassPlaygroundContent` (256dp lens + settings sheet).
class GlassPlaygroundContent extends StatefulWidget {
  const GlassPlaygroundContent({super.key});

  @override
  State<GlassPlaygroundContent> createState() => _GlassPlaygroundContentState();
}

class _GlassPlaygroundContentState extends State<GlassPlaygroundContent> {
  Offset _offset = Offset.zero;
  double _zoom = 1;
  double _rotation = 0;
  double _corner = 0.5;
  bool _sheetExpanded = true;

  @override
  Widget build(BuildContext context) {
    final glass = LiquidGlassSettingsScope.of(context);

    return ListenableBuilder(
      listenable: glass,
      builder: (context, _) {
        return BackdropDemoScaffold(
          builder: (context) {
            final radius = 128 * _corner;
            return Stack(
              fit: StackFit.expand,
              children: [
                Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: 48 + MediaQuery.paddingOf(context).top,
                    ),
                    child: GestureDetector(
                      onScaleUpdate: (d) {
                        setState(() {
                          _zoom = (_zoom * d.scale).clamp(0.5, 3.0);
                          _rotation += d.rotation * 180 / math.pi;
                          _offset += d.focalPointDelta;
                        });
                      },
                      child: Transform.translate(
                        offset: _offset,
                        child: Transform.rotate(
                          angle: _rotation * math.pi / 180,
                          child: Transform.scale(
                            scale: _zoom,
                            child: KyantLiquidGlass(
                              width: 256,
                              height: 256,
                              borderRadius: BorderRadius.circular(radius),
                              baseRefractionHeightDp: 32,
                              baseRefractionAmountDp: 48,
                              depthEffect: true,
                              padding: EdgeInsets.zero,
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (_sheetExpanded)
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        0,
                        16,
                        72 + MediaQuery.paddingOf(context).bottom,
                      ),
                      child: KyantLiquidGlass(
                        borderRadius: BorderRadius.circular(32),
                        surfaceColor: Colors.white.withValues(alpha: 0.5),
                        baseBlurDp: 4,
                        baseRefractionHeightDp: 16,
                        baseRefractionAmountDp: 32,
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'Global glass settings',
                              style: TextStyle(
                                color: Colors.black,
                                fontSize: 16,
                                decoration: TextDecoration.none,
                              ),
                            ),
                            const SizedBox(height: 16),
                            _sheetSlider(
                              'Corner radius (preview)',
                              _corner,
                              0,
                              1,
                              (v) => setState(() => _corner = v),
                            ),
                            _sheetSlider(
                              'Blur',
                              glass.blurRadiusDp,
                              0,
                              32,
                              (v) => glass.update(blurRadiusDp: v),
                            ),
                            _sheetSlider(
                              'Refraction height',
                              glass.refractionHeightScale,
                              0,
                              2,
                              (v) => glass.update(refractionHeightScale: v),
                            ),
                            _sheetSlider(
                              'Refraction amount',
                              glass.refractionAmountScale,
                              0,
                              2,
                              (v) => glass.update(refractionAmountScale: v),
                            ),
                            _sheetSlider(
                              'Chromatic aberration',
                              glass.chromaticAberration,
                              0,
                              1,
                              (v) => glass.update(chromaticAberration: v),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  left: 16,
                  bottom: MediaQuery.paddingOf(context).bottom + 16,
                  child: GestureDetector(
                    onTap: () =>
                        setState(() => _sheetExpanded = !_sheetExpanded),
                    child: KyantLiquidGlass(
                      width: 48,
                      height: 48,
                      tint: const Color(0xFFFF8D28),
                      padding: EdgeInsets.zero,
                      child: Icon(
                        _sheetExpanded
                            ? Icons.keyboard_arrow_down
                            : Icons.keyboard_arrow_up,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _sheetSlider(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Colors.black87,
              fontSize: 13,
              decoration: TextDecoration.none,
            ),
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 4,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10),
            ),
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}
