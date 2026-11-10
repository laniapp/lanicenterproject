import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:lanicenter/core/theme/app_theme.dart';

/// Slow Ocean drift behind pages and sheets. Never catches taps.
///
/// [vivid] is the stronger wash for docks and forms so white fields
/// stay readable on a moving ground instead of disappearing into white.
class LaniLivingCanvas extends StatefulWidget {
  const LaniLivingCanvas({super.key, this.vivid = false});

  final bool vivid;

  @override
  State<LaniLivingCanvas> createState() => _LaniLivingCanvasState();
}

class _LaniLivingCanvasState extends State<LaniLivingCanvas>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(seconds: widget.vivid ? 18 : 14),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return IgnorePointer(
        child: ColoredBox(color: LaniColors.canvasOf(context)),
      );
    }
    final primary = Theme.of(context).colorScheme.primary;
    final sky = LaniColors.accent;
    final a = widget.vivid ? 0.28 : 0.10;
    final b = widget.vivid ? 0.20 : 0.07;
    final c = widget.vivid ? 0.16 : 0.0;
    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = _c.value;
            final wave = (t < 0.5 ? t * 2 : (1 - t) * 2);
            return Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: LaniColors.canvasOf(context)),
                _blob(
                  alignment: Alignment(-0.85 + wave * 0.7, -0.95 + t * 0.35),
                  color: primary.withValues(alpha: a),
                  size: widget.vivid ? 340 : 280,
                ),
                _blob(
                  alignment: Alignment(0.95 - wave * 0.55, 0.9 - t * 0.25),
                  color: sky.withValues(alpha: b),
                  size: widget.vivid ? 380 : 320,
                ),
                if (widget.vivid)
                  _blob(
                    alignment: Alignment(-0.2 + (1 - wave) * 0.4, 0.15 + t * 0.2),
                    color: primary.withValues(alpha: c),
                    size: 260,
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _blob({
    required Alignment alignment,
    required Color color,
    required double size,
  }) {
    final orb = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color, color.withValues(alpha: 0)],
        ),
      ),
    );
    return Align(
      alignment: alignment,
      child: widget.vivid
          ? ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
              child: orb,
            )
          : orb,
    );
  }
}
