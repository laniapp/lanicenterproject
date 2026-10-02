import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Kyant DefaultHighlight specular rim (logical-px shader, no backdrop sample).
abstract final class KyantHighlightShader {
  static ui.FragmentProgram? _program;

  static Future<void> preload() async {
    if (_program != null) return;
    try {
      _program =
          await ui.FragmentProgram.fromAsset('shaders/kyant_highlight.frag');
    } catch (e) {
      debugPrint('kyant_highlight.frag load failed: $e');
    }
  }

  static ui.FragmentShader? create() => _program?.fragmentShader();
}

class KyantHighlightPainter extends CustomPainter {
  KyantHighlightPainter({
    required this.shader,
    required this.borderRadius,
    this.color = const Color(0x66FFFFFF),
    this.angle = 0.75 * 3.14159265358979, // upper-left, Apple-ish
    this.falloff = 2,
  });

  final ui.FragmentShader shader;
  final BorderRadius borderRadius;
  final Color color;
  final double angle;
  final double falloff;

  @override
  void paint(Canvas canvas, Size size) {
    final maxR = size.shortestSide / 2;
    final radii = <double>[
      borderRadius.topLeft.x.clamp(0, maxR),
      borderRadius.topRight.x.clamp(0, maxR),
      borderRadius.bottomRight.x.clamp(0, maxR),
      borderRadius.bottomLeft.x.clamp(0, maxR),
    ];
    shader.setFloat(0, size.width);
    shader.setFloat(1, size.height);
    shader.setFloat(2, radii[0]);
    shader.setFloat(3, radii[1]);
    shader.setFloat(4, radii[2]);
    shader.setFloat(5, radii[3]);
    shader.setFloat(6, color.r);
    shader.setFloat(7, color.g);
    shader.setFloat(8, color.b);
    shader.setFloat(9, color.a);
    shader.setFloat(10, angle);
    shader.setFloat(11, falloff);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = shader,
    );
  }

  @override
  bool shouldRepaint(covariant KyantHighlightPainter old) =>
      old.borderRadius != borderRadius ||
      old.color != color ||
      old.angle != angle ||
      old.falloff != falloff;
}

/// Draws the Kyant specular rim above glass, clipped to [borderRadius].
class KyantHighlightOverlay extends StatefulWidget {
  const KyantHighlightOverlay({
    super.key,
    required this.borderRadius,
    this.color = const Color(0x66FFFFFF),
    this.falloff = 2,
  });

  final BorderRadius borderRadius;
  final Color color;
  final double falloff;

  @override
  State<KyantHighlightOverlay> createState() => _KyantHighlightOverlayState();
}

class _KyantHighlightOverlayState extends State<KyantHighlightOverlay> {
  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    await KyantHighlightShader.preload();
    if (!mounted) return;
    setState(() => _shader = KyantHighlightShader.create());
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shader = _shader;
    if (shader == null) return const SizedBox.expand();
    return ClipRRect(
      borderRadius: widget.borderRadius,
      child: CustomPaint(
        painter: KyantHighlightPainter(
          shader: shader,
          borderRadius: widget.borderRadius,
          color: widget.color,
          falloff: widget.falloff,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}
