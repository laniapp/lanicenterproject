import 'package:flutter/material.dart';
import 'package:lanicenter/core/theme/app_theme.dart';

/// Slow, soft color drift behind the app. Never catches taps.
class LaniLivingCanvas extends StatefulWidget {
  const LaniLivingCanvas({super.key});

  @override
  State<LaniLivingCanvas> createState() => _LaniLivingCanvasState();
}

class _LaniLivingCanvasState extends State<LaniLivingCanvas>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = _c.value;
            return Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: LaniColors.canvasOf(context)),
                _blob(
                  alignment: Alignment(-0.8 + t * 0.6, -0.9 + (1 - t) * 0.3),
                  color: primary.withValues(alpha: 0.10),
                  size: 280,
                ),
                _blob(
                  alignment: Alignment(0.9 - t * 0.5, 0.85 - t * 0.2),
                  color: primary.withValues(alpha: 0.07),
                  size: 320,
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
    return Align(
      alignment: alignment,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color,
        ),
      ),
    );
  }
}
