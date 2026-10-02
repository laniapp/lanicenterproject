import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:liquid_glass_flutter/catalog/liquid_glass_settings.dart';
import 'package:liquid_glass_flutter/kyant/kyant_highlight.dart';

/// Loads and caches the Kyant refraction fragment program.
abstract final class KyantRefractionShader {
  static ui.FragmentProgram? _program;
  static Future<ui.FragmentProgram>? _loading;

  static Future<void> preload() async {
    if (_program != null) return;
    try {
      _program = await (_loading ??= ui.FragmentProgram.fromAsset(
        'shaders/kyant_refraction.frag',
      ));
    } catch (e) {
      _loading = null;
      debugPrint('kyant_refraction.frag load failed: $e');
    }
  }

  static ui.FragmentShader? create() {
    final p = _program;
    if (p == null) return null;
    return p.fragmentShader();
  }
}

/// Capsule / rounded-rect liquid glass — Kyant `applyLiquidGlass` + lens math.
///
/// Child is painted **above** glass so labels stay clean.
class KyantLiquidGlass extends StatefulWidget {
  const KyantLiquidGlass({
    super.key,
    required this.child,
    this.borderRadius,
    this.height,
    this.width,
    this.padding,
    this.tint,
    this.surfaceColor,
    this.baseBlurDp,
    this.baseRefractionHeightDp = 12,
    this.baseRefractionAmountDp = 24,
    this.depthEffect = false,
    this.showHighlight = true,
    this.chromaticAberration,
    this.onTap,
  });

  final Widget child;
  final BorderRadius? borderRadius;
  final double? height;
  final double? width;
  final EdgeInsetsGeometry? padding;
  final Color? tint;
  final Color? surfaceColor;
  final double? baseBlurDp;
  final double baseRefractionHeightDp;
  final double baseRefractionAmountDp;
  final bool depthEffect;
  final bool showHighlight;
  final double? chromaticAberration;
  final VoidCallback? onTap;

  @override
  State<KyantLiquidGlass> createState() => _KyantLiquidGlassState();
}

class _KyantLiquidGlassState extends State<KyantLiquidGlass> {
  ui.FragmentShader? _shader;
  final _key = GlobalKey();
  Offset _originPx = Offset.zero;
  Size _sizePx = Size.zero;
  bool _layoutScheduled = false;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    await Future.wait([
      KyantRefractionShader.preload(),
      KyantHighlightShader.preload(),
    ]);
    if (!mounted) return;
    setState(() => _shader = KyantRefractionShader.create());
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  BorderRadius get _radius =>
      widget.borderRadius ?? BorderRadius.circular(999);

  void _scheduleMeasure(double dpr) {
    if (_layoutScheduled) return;
    _layoutScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _layoutScheduled = false;
      if (!mounted) return;
      final box = _key.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return;
      final origin = box.localToGlobal(Offset.zero) * dpr;
      final size = box.size * dpr;
      if (origin != _originPx || size != _sizePx) {
        setState(() {
          _originPx = origin;
          _sizePx = size;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final glass = LiquidGlassSettingsScope.of(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    // Kyant: blur(baseBlurDp.dp.toPx()) — defaults blurRadiusDp = 2.
    final blurDp = widget.baseBlurDp ?? glass.blurRadiusDp;
    final refrH =
        widget.baseRefractionHeightDp * glass.refractionHeightScale * dpr;
    final refrA =
        widget.baseRefractionAmountDp * glass.refractionAmountScale * dpr;
    // Kyant lens() enables dispersion when chromaticAberration > 0.01;
    // AGSL sets uniform to 1f. We scale by settings intensity.
    final chromaticRaw =
        widget.chromaticAberration ?? glass.chromaticAberration;
    final chromatic = chromaticRaw > 0.01 ? chromaticRaw : 0.0;
    _scheduleMeasure(dpr);

    Widget glassLayer = ClipRRect(
      borderRadius: _radius,
      child: BackdropFilter(
        filter: _buildFilter(
          blurDp: blurDp,
          refrH: refrH,
          refrA: refrA,
          chromatic: chromatic,
          depth: widget.depthEffect ? 1.0 : 0.0,
          dpr: dpr,
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Color(0x00000000)),
            // Kyant onDrawSurface: Hue blend + tint@0.75, then surfaceColor.
            if (widget.tint != null) ...[
              ColorFiltered(
                colorFilter: ColorFilter.mode(widget.tint!, BlendMode.hue),
                child: const ColoredBox(color: Colors.white),
              ),
              ColoredBox(color: widget.tint!.withValues(alpha: 0.75)),
            ],
            if (widget.surfaceColor != null)
              ColoredBox(color: widget.surfaceColor!),
            // Kyant drawLiquidGlassNoise
            if (glass.noise > 0) ...[
              ColoredBox(
                color: Colors.white.withValues(alpha: glass.noise * 0.07),
              ),
              ColoredBox(
                color: Colors.black.withValues(alpha: glass.noise * 0.04),
              ),
            ],
            if (widget.showHighlight)
              KyantHighlightOverlay(borderRadius: _radius),
          ],
        ),
      ),
    );

    Widget content = KeyedSubtree(
      key: _key,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          Positioned.fill(child: glassLayer),
          Padding(
            padding:
                widget.padding ?? const EdgeInsets.symmetric(horizontal: 16),
            child: widget.child,
          ),
        ],
      ),
    );

    if (widget.height != null || widget.width != null) {
      content = SizedBox(
        height: widget.height,
        width: widget.width,
        child: content,
      );
    }

    if (widget.onTap != null) {
      content = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: content,
      );
    }

    return content;
  }

  ui.ImageFilter _buildFilter({
    required double blurDp,
    required double refrH,
    required double refrA,
    required double chromatic,
    required double depth,
    required double dpr,
  }) {
    final blur = ui.ImageFilter.blur(
      sigmaX: blurDp,
      sigmaY: blurDp,
      tileMode: TileMode.clamp,
    );

    final shader = _shader;
    if (shader == null) return blur;

    final origin = _originPx;
    final size = _sizePx == Size.zero
        ? Size(
            (widget.width ?? 200) * dpr,
            (widget.height ?? 48) * dpr,
          )
        : _sizePx;

    final r = _radius;
    final maxR = size.shortestSide / 2;
    final radii = <double>[
      (r.topLeft.x * dpr).clamp(0, maxR),
      (r.topRight.x * dpr).clamp(0, maxR),
      (r.bottomRight.x * dpr).clamp(0, maxR),
      (r.bottomLeft.x * dpr).clamp(0, maxR),
    ];

    shader.setFloat(2, origin.dx);
    shader.setFloat(3, origin.dy);
    shader.setFloat(4, size.width);
    shader.setFloat(5, size.height);
    shader.setFloat(6, radii[0]);
    shader.setFloat(7, radii[1]);
    shader.setFloat(8, radii[2]);
    shader.setFloat(9, radii[3]);
    shader.setFloat(10, refrH);
    // Kyant AGSL: setFloatUniform("refractionAmount", -refractionAmount)
    shader.setFloat(11, -refrA);
    shader.setFloat(12, depth);
    shader.setFloat(13, chromatic);

    try {
      final lens = ui.ImageFilter.shader(shader);
      // Kyant: blur then lens (lens samples already-blurred content).
      return ui.ImageFilter.compose(outer: lens, inner: blur);
    } catch (_) {
      return blur;
    }
  }
}
