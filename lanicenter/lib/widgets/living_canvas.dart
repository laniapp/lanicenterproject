import 'package:flutter/material.dart';
import 'package:lanicenter/core/theme/app_theme.dart';

/// Soft Ocean wash behind pages. Painted once. Never catches taps.
///
/// [vivid] is the stronger wash for docks and forms so white fields
/// stay readable on the ground instead of disappearing into white.
///
/// This used to drift on a 14 second loop. That repainted a full-screen
/// layer on every frame underneath the opaque shop scaffold, and the
/// iOS simulator dropped frames while scrolling. The wash stays. The
/// ticker does not.
class LaniLivingCanvas extends StatelessWidget {
  const LaniLivingCanvas({super.key, this.vivid = false});

  final bool vivid;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final sky = LaniColors.accent;
    final a = vivid ? 0.28 : 0.10;
    final b = vivid ? 0.20 : 0.07;
    final c = vivid ? 0.16 : 0.0;
    // Resting spot of the old drift.
    const wave = 0.42;
    const t = 0.28;
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: LaniColors.canvasOf(context)),
          _blob(
            alignment: Alignment(-0.85 + wave * 0.7, -0.95 + t * 0.35),
            color: primary.withValues(alpha: a),
            size: vivid ? 340 : 280,
          ),
          _blob(
            alignment: Alignment(0.95 - wave * 0.55, 0.9 - t * 0.25),
            color: sky.withValues(alpha: b),
            size: vivid ? 380 : 320,
          ),
          if (vivid)
            _blob(
              alignment: Alignment(-0.2 + (1 - wave) * 0.4, 0.15 + t * 0.2),
              color: primary.withValues(alpha: c),
              size: 260,
            ),
        ],
      ),
    );
  }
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
        gradient: RadialGradient(
          colors: [color, color.withValues(alpha: 0)],
        ),
      ),
    ),
  );
}
