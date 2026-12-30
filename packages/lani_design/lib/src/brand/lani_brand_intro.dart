import 'package:flutter/material.dart';
import 'package:lani_design/src/motion/lani_motion.dart';
import 'package:lani_design/src/brand/lani_brand_wordmark.dart';
import 'package:lani_design/src/tokens.dart';
import 'package:lani_design/src/ui_font.dart';

/// Opening lockup, the loading mark, and the leave.
///
/// Intro: the plate is a square, the L draws, the name arrives, the plate
/// opens. Loading: the L draws again. Outro: the same motion runs backward.
class LaniBrandIntro extends StatefulWidget {
  const LaniBrandIntro({
    super.key,
    this.brand,
    this.color,
    this.height = 72,
    this.outro = false,
    this.onReady,
  });

  final LaniAppBrand? brand;
  final Color? color;
  final double height;
  final bool outro;
  final VoidCallback? onReady;

  Color get fill {
    if (color != null) return color!;
    return switch (brand) {
      LaniAppBrand.supplier => LaniSupplier.primary,
      LaniAppBrand.staff => LaniStaff.primary,
      LaniAppBrand.pos => LaniPos.primary,
      LaniAppBrand.support => LaniSupport.primary,
      _ => LaniOcean.primary,
    };
  }

  @override
  State<LaniBrandIntro> createState() => _LaniBrandIntroState();
}

class _LaniBrandIntroState extends State<LaniBrandIntro>
    with TickerProviderStateMixin {
  static const _play = Duration(milliseconds: 1100);
  static const _leave = Duration(milliseconds: 420);

  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: _play,
    reverseDuration: _leave,
  );
  late final AnimationController _load = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    _intro.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onReady?.call();
        if (!widget.outro && !LaniMotion.reduced(context)) {
          _load.repeat();
        }
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (LaniMotion.reduced(context)) {
        _intro.value = 1;
        widget.onReady?.call();
        return;
      }
      _intro.forward();
    });
  }

  @override
  void didUpdateWidget(LaniBrandIntro oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.outro && !oldWidget.outro) {
      _load.stop();
      if (LaniMotion.reduced(context)) {
        _intro.value = 0;
      } else {
        _intro.reverse();
      }
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _load.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scale = widget.height / 64;
    final family = LaniUiFont.nunito.packageFamily;
    final fallback = LaniUiFont.fallbacksForFamily(family);
    final fullW = LaniBrandWordmark.lockupWidth(
      height: widget.height,
      label: 'Lani',
      family: family,
      fallback: fallback,
    );
    final wordLeft = LaniBrandWordmark.textLeft(scale);
    return AnimatedBuilder(
      animation: Listenable.merge([_intro, _load]),
      builder: (context, _) {
        final t = _intro.value;
        final grow = _span(t, 0.68, 1);
        final width = widget.height + (fullW - widget.height) * grow;
        final name = _span(t, 0.78, 1);
        final pulse = _load.isAnimating ? 0.45 + 0.55 * (1 - _load.value) : 1.0;
        return Center(
          child: SizedBox(
            width: width,
            height: widget.height,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: widget.fill,
                borderRadius: BorderRadius.circular(14 * scale),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14 * scale),
                child: Stack(
                  children: [
                    _bar(
                      left: 13.333 * scale,
                      top: 13.333 * scale,
                      width: 9.333 * scale,
                      height: 37.333 * scale * _span(t, 0.12, 0.42),
                      radius: 4.667 * scale,
                    ),
                    _bar(
                      left: 27.333 * scale,
                      top: 41.333 * scale,
                      width: 23.333 * scale * _span(t, 0.4, 0.62),
                      height: 9.333 * scale,
                      radius: 4.667 * scale,
                    ),
                    Positioned(
                      left: 28 * scale,
                      top: 27.133 * scale,
                      child: Opacity(
                        opacity: pulse,
                        child: Transform.scale(
                          scale: _span(t, 0.58, 0.72),
                          alignment: Alignment.center,
                          child: _pill(8.867 * scale, 8.867 * scale, 2.483 * scale),
                        ),
                      ),
                    ),
                    Positioned(
                      left: wordLeft,
                      right: 14 * scale,
                      top: 0,
                      bottom: 0,
                      child: Opacity(
                        opacity: name,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Lani',
                            textDirection: TextDirection.ltr,
                            textScaler: TextScaler.noScaling,
                            maxLines: 1,
                            softWrap: false,
                            style: LaniBrandWordmark.lockupStyle(
                              family: family,
                              fallback: fallback,
                              scale: scale,
                              color: LaniOcean.onPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  double _span(double t, double a, double b) {
    final u = ((t - a) / (b - a)).clamp(0.0, 1.0);
    return 1 - (1 - u) * (1 - u) * (1 - u);
  }

  Widget _bar({
    required double left,
    required double top,
    required double width,
    required double height,
    required double radius,
  }) {
    return Positioned(
      left: left,
      top: top,
      child: _pill(width, height, radius),
    );
  }

  Widget _pill(double width, double height, double radius) {
    return Container(
      width: width < 0.5 ? 0.5 : width,
      height: height < 0.5 ? 0.5 : height,
      decoration: BoxDecoration(
        color: LaniOcean.onPrimary,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// Small loading mark. The L draws, then draws again. No spinner.
class LaniMarkLoader extends StatefulWidget {
  const LaniMarkLoader({super.key, this.size = 36, this.brand, this.color});

  final double size;
  final LaniAppBrand? brand;
  final Color? color;

  @override
  State<LaniMarkLoader> createState() => _LaniMarkLoaderState();
}

class _LaniMarkLoaderState extends State<LaniMarkLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (LaniMotion.reduced(context)) {
        _c.value = 1;
        return;
      }
      _c.repeat();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ??
        switch (widget.brand) {
          LaniAppBrand.supplier => LaniSupplier.primary,
          LaniAppBrand.staff => LaniStaff.primary,
          LaniAppBrand.pos => LaniPos.primary,
          LaniAppBrand.support => LaniSupport.primary,
          _ => LaniOcean.primary,
        };
    final s = widget.size / 64;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value;
        final stem = ((t - 0.05) / 0.45).clamp(0.0, 1.0);
        final foot = ((t - 0.4) / 0.4).clamp(0.0, 1.0);
        return SizedBox(
          width: widget.size,
          height: widget.size,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(widget.size * 0.22),
            ),
            child: Stack(
              children: [
                Positioned(
                  left: 13.333 * s,
                  top: 13.333 * s,
                  child: Container(
                    width: 9.333 * s,
                    height: 37.333 * s * stem,
                    decoration: BoxDecoration(
                      color: LaniOcean.onPrimary,
                      borderRadius: BorderRadius.circular(4.667 * s),
                    ),
                  ),
                ),
                Positioned(
                  left: 27.333 * s,
                  top: 41.333 * s,
                  child: Container(
                    width: 23.333 * s * foot,
                    height: 9.333 * s,
                    decoration: BoxDecoration(
                      color: LaniOcean.onPrimary,
                      borderRadius: BorderRadius.circular(4.667 * s),
                    ),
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
