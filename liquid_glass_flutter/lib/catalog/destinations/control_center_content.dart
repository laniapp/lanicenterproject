import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_flutter/catalog/backdrop_demo_scaffold.dart';
import 'package:liquid_glass_flutter/catalog/liquid_glass_settings.dart';
import 'package:liquid_glass_flutter/kyant/kyant_liquid_glass.dart';

/// Control Center — Kyant grid (2×2 block + tiles) with vertical enter drag.
class ControlCenterContent extends StatefulWidget {
  const ControlCenterContent({super.key});

  @override
  State<ControlCenterContent> createState() => _ControlCenterContentState();
}

class _ControlCenterContentState extends State<ControlCenterContent>
    with SingleTickerProviderStateMixin {
  late final AnimationController _enter = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 420),
  );

  static const _spacing = 16.0;
  static const _item = 68.0;
  static const _two = _item * 2 + _spacing;

  @override
  void dispose() {
    _enter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLight = catalogIsLight(context);
    final accent = isLight ? const Color(0xFF0088FF) : const Color(0xFF0091FF);
    final glass = LiquidGlassSettingsScope.of(context);

    return ListenableBuilder(
      listenable: Listenable.merge([_enter, glass]),
      builder: (context, _) {
        final p = _enter.value.clamp(0.0, 1.0);
        final dim = Colors.black.withValues(alpha: 0.4 * p);

        return BackdropDemoScaffold(
          dimOverlay: dim,
          builder: (context) {
            return GestureDetector(
              onVerticalDragUpdate: (d) {
                _enter.value =
                    (_enter.value + d.delta.dy / 1000).clamp(0.0, 1.2);
              },
              onVerticalDragEnd: (d) {
                final v = d.primaryVelocity ?? 0;
                final target = v < 0
                    ? 0.0
                    : v > 0
                        ? 1.0
                        : (_enter.value < 0.5 ? 0.0 : 1.0);
                _enter.animateTo(target, curve: Curves.easeOutCubic);
              },
              child: Opacity(
                opacity: Curves.easeIn.transform(p.clamp(0.0, 1.0)),
                child: Transform.translate(
                  offset: Offset(0, -48 * (1 - p)),
                  child: Transform.scale(
                    scaleX: 1 / (1 + 0.1 * (p - 1).clamp(0.0, 1.0)),
                    scaleY: 1 + 0.1 * (p - 1).clamp(0.0, 1.0),
                    child: Padding(
                      padding: EdgeInsets.only(
                        top: 80 + MediaQuery.paddingOf(context).top,
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _GlassTile(
                                width: _two,
                                height: _two,
                                progress: p,
                                child: Padding(
                                  padding: const EdgeInsets.all(_spacing),
                                  child: Stack(
                                    children: [
                                      Align(
                                        alignment: Alignment.topLeft,
                                        child: _InnerIcon(
                                          active: false,
                                          accent: accent,
                                        ),
                                      ),
                                      Align(
                                        alignment: Alignment.topRight,
                                        child: _InnerIcon(
                                          active: true,
                                          accent: accent,
                                        ),
                                      ),
                                      Align(
                                        alignment: Alignment.bottomLeft,
                                        child: _InnerIcon(
                                          active: true,
                                          accent: accent,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: _spacing),
                              _GlassTile(
                                width: _two,
                                height: _two,
                                progress: p,
                              ),
                            ],
                          ),
                          SizedBox(height: _spacing + 32 * (p - 1).clamp(0.0, 1.0)),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Column(
                                children: [
                                  Row(
                                    children: [
                                      _GlassTile(
                                        width: _item,
                                        height: _item,
                                        progress: p,
                                        child: const Icon(
                                          CupertinoIcons.airplane,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(width: _spacing),
                                      _GlassTile(
                                        width: _item,
                                        height: _item,
                                        progress: p,
                                        child: const Icon(
                                          CupertinoIcons.airplane,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                                  SizedBox(
                                    height:
                                        _spacing + 16 * (p - 1).clamp(0.0, 1.0),
                                  ),
                                  _GlassTile(
                                    width: _two,
                                    height: _item,
                                    progress: p,
                                  ),
                                ],
                              ),
                              const SizedBox(width: _spacing),
                              _GlassTile(
                                width: _item,
                                height: _two,
                                progress: p,
                                child: const Icon(
                                  CupertinoIcons.sun_max_fill,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: _spacing),
                              _GlassTile(
                                width: _item,
                                height: _two,
                                progress: p,
                                child: const Icon(
                                  CupertinoIcons.speaker_3_fill,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _GlassTile extends StatelessWidget {
  const _GlassTile({
    required this.width,
    required this.height,
    required this.progress,
    this.child,
  });

  final double width;
  final double height;
  final double progress;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final glass = LiquidGlassSettingsScope.of(context);
    return KyantLiquidGlass(
      width: width,
      height: height,
      borderRadius: BorderRadius.circular(height / 2),
      surfaceColor: Colors.black.withValues(alpha: 0.05),
      baseBlurDp: glass.blurRadiusDp * progress,
      baseRefractionHeightDp: 24 * progress * glass.refractionHeightScale,
      baseRefractionAmountDp: 48 * progress * glass.refractionAmountScale,
      depthEffect: true,
      padding: EdgeInsets.zero,
      child: child == null ? const SizedBox.expand() : Center(child: child),
    );
  }
}

class _InnerIcon extends StatelessWidget {
  const _InnerIcon({required this.active, required this.accent});
  final bool active;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: active ? accent : Colors.white.withValues(alpha: 0.2),
        shape: BoxShape.circle,
      ),
      child: const Icon(CupertinoIcons.airplane, color: Colors.white, size: 22),
    );
  }
}
