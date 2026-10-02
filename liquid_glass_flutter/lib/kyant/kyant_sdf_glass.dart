import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Kyant SDF lock-screen clock lens.
class KyantSdfGlass extends StatefulWidget {
  const KyantSdfGlass({
    super.key,
    required this.sdfAsset,
    this.refractionHeightDp = 48,
    this.lightAngleDeg = 45,
    this.child,
  });

  final String sdfAsset;
  final double refractionHeightDp;
  final double lightAngleDeg;
  final Widget? child;

  @override
  State<KyantSdfGlass> createState() => _KyantSdfGlassState();
}

class _KyantSdfGlassState extends State<KyantSdfGlass> {
  static ui.FragmentProgram? _program;
  ui.FragmentShader? _shader;
  ui.Image? _sdf;
  final _key = GlobalKey();
  Offset _originPx = Offset.zero;
  Size _sizePx = Size.zero;
  bool _scheduled = false;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    _program ??= await ui.FragmentProgram.fromAsset('shaders/kyant_sdf.frag');
    final data = await rootBundle.load(widget.sdfAsset);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    if (!mounted) {
      frame.image.dispose();
      return;
    }
    setState(() {
      _sdf = frame.image;
      _shader = _program!.fragmentShader();
    });
  }

  @override
  void dispose() {
    _shader?.dispose();
    _sdf?.dispose();
    super.dispose();
  }

  void _measure(double dpr) {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted) return;
      final box = _key.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return;
      final o = box.localToGlobal(Offset.zero) * dpr;
      final s = box.size * dpr;
      if (o != _originPx || s != _sizePx) {
        setState(() {
          _originPx = o;
          _sizePx = s;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    _measure(dpr);
    final shader = _shader;
    final sdf = _sdf;

    ui.ImageFilter filter = ui.ImageFilter.blur(sigmaX: 2, sigmaY: 2);
    if (shader != null && sdf != null && _sizePx != Size.zero) {
      shader.setFloat(2, _originPx.dx);
      shader.setFloat(3, _originPx.dy);
      shader.setFloat(4, _sizePx.width);
      shader.setFloat(5, _sizePx.height);
      shader.setFloat(6, widget.refractionHeightDp * dpr);
      shader.setFloat(7, widget.lightAngleDeg);
      shader.setImageSampler(1, sdf);
      try {
        filter = ui.ImageFilter.compose(
          outer: ui.ImageFilter.shader(shader),
          inner: ui.ImageFilter.blur(sigmaX: 2, sigmaY: 2),
        );
      } catch (_) {}
    }

    return KeyedSubtree(
      key: _key,
      child: ClipRect(
        child: BackdropFilter(
          filter: filter,
          child: ColoredBox(
            color: Colors.white.withValues(alpha: 0.25),
            child: widget.child ?? const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}
