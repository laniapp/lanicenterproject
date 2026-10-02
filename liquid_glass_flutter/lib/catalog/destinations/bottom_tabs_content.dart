import 'package:flutter/cupertino.dart';
import 'package:liquid_glass_flutter/catalog/backdrop_demo_scaffold.dart';
import 'package:liquid_glass_flutter/catalog/liquid_glass_settings.dart';
import 'package:liquid_glass_flutter/kyant/damped_drag_animation.dart';
import 'package:liquid_glass_flutter/kyant/kyant_liquid_glass.dart';

/// Exact Bottom tabs — Kyant `LiquidBottomTabs` + damped-drag indicator.
class BottomTabsContent extends StatelessWidget {
  const BottomTabsContent({super.key});

  @override
  Widget build(BuildContext context) {
    return BackdropDemoScaffold(
      builder: (context) {
        return const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 36),
              child: _LiquidBottomTabs(count: 3),
            ),
            SizedBox(height: 32),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 36),
              child: _LiquidBottomTabs(count: 4),
            ),
          ],
        );
      },
    );
  }
}

class _LiquidBottomTabs extends StatefulWidget {
  const _LiquidBottomTabs({required this.count});
  final int count;

  @override
  State<_LiquidBottomTabs> createState() => _LiquidBottomTabsState();
}

class _LiquidBottomTabsState extends State<_LiquidBottomTabs>
    with TickerProviderStateMixin {
  late final DampedDragAnimation _drag;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = 0;
    _drag = DampedDragAnimation(
      vsync: this,
      initialValue: 0,
      min: 0,
      max: (widget.count - 1).toDouble(),
      pressedScale: 78 / 56,
    );
  }

  @override
  void dispose() {
    _drag.dispose();
    super.dispose();
  }

  void _select(int i) {
    setState(() => _index = i);
    _drag.animateToValue(i.toDouble());
  }

  @override
  Widget build(BuildContext context) {
    final isLight = catalogIsLight(context);
    final ink = catalogContentColor(context);
    final accent = isLight ? const Color(0xFF0088FF) : const Color(0xFF0091FF);
    // Kyant containerColor
    final container = isLight
        ? const Color(0xFFFAFAFA).withValues(alpha: 0.4)
        : const Color(0xFF121212).withValues(alpha: 0.4);
    final glass = LiquidGlassSettingsScope.of(context);

    return ListenableBuilder(
      listenable: _drag,
      builder: (context, _) {
        final scale = 1 + 0.08 * _drag.pressProgress;
        return Transform.scale(
          scale: scale,
          child: KyantLiquidGlass(
            height: 64,
            surfaceColor: container,
            // Kyant: blurRadiusDp.coerceAtLeast(8f), refr 24/24
            baseBlurDp: glass.blurRadiusDp.clamp(8, 32),
            baseRefractionHeightDp: 24,
            baseRefractionAmountDp: 24,
            depthEffect: true,
            padding: const EdgeInsets.all(4),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final slot = constraints.maxWidth / widget.count;
                return GestureDetector(
                  onHorizontalDragStart: (_) => _drag.press(),
                  onHorizontalDragUpdate: (d) {
                    final delta = d.delta.dx / slot;
                    _drag.updateValue(_drag.targetValue + delta);
                  },
                  onHorizontalDragEnd: (_) {
                    final snapped =
                        _drag.value.round().clamp(0, widget.count - 1);
                    _select(snapped);
                    _drag.release();
                  },
                  child: Stack(
                    children: [
                      Positioned(
                        left: slot * _drag.value,
                        top: 0,
                        bottom: 0,
                        width: slot,
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Transform.scale(
                            scaleX: _drag.scaleX,
                            scaleY: _drag.scaleY,
                            child: KyantLiquidGlass(
                              surfaceColor: accent.withValues(alpha: 0.45),
                              baseBlurDp: 2,
                              baseRefractionHeightDp:
                                  24 * _drag.pressProgress.clamp(0.15, 1),
                              baseRefractionAmountDp: 24,
                              depthEffect: true,
                              padding: EdgeInsets.zero,
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          for (var i = 0; i < widget.count; i++)
                            Expanded(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => _select(i),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      CupertinoIcons.airplane,
                                      size: 22 *
                                          (1 +
                                              0.2 *
                                                  (_index == i
                                                      ? _drag.pressProgress
                                                      : 0)),
                                      color: ink,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Tab ${i + 1}',
                                      style: TextStyle(
                                        color: ink,
                                        fontSize: 12,
                                        decoration: TextDecoration.none,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}
