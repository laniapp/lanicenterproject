import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/features/id_scan/id_auto_quad.dart';
import 'package:lanicenter_supplier/features/id_scan/id_perspective.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';

/// Interactive 4-corner (+ edge) crop with loupe → perspective flatten → filter.
Future<Uint8List?> openIdCornerEditor(
  BuildContext context, {
  required Uint8List rawBytes,
  String? title,
  bool strictQuality = true,
}) {
  return laniNavigatorPush<Uint8List>(
    context,
    fullscreenDialog: true,
    rootNavigator: true,
    page: IdCornerEditorScreen(
      rawBytes: rawBytes,
      title: title,
      strictQuality: strictQuality,
    ),
  );
}

class IdCornerEditorScreen extends ConsumerStatefulWidget {
  const IdCornerEditorScreen({
    super.key,
    required this.rawBytes,
    this.title,
    this.strictQuality = true,
  });

  final Uint8List rawBytes;
  final String? title;

  /// When true (KYC default), blur/low-res cannot be forced through.
  final bool strictQuality;

  @override
  ConsumerState<IdCornerEditorScreen> createState() =>
      _IdCornerEditorScreenState();
}

enum _Handle { tl, tr, br, bl, top, right, bottom, left }

class _IdCornerEditorScreenState extends ConsumerState<IdCornerEditorScreen> {
  ui.Image? _uiImage;
  int _imgW = 0;
  int _imgH = 0;
  late IdQuad _quad;
  _Handle? _drag;
  Offset? _loupeFocus; // image-space
  IdEnhanceFilter _filter = IdEnhanceFilter.magicHd;
  bool _busy = false;
  Uint8List? _previewFlat;
  late Uint8List _sourceBytes;

  @override
  void initState() {
    super.initState();
    _sourceBytes = widget.rawBytes;
    _boot();
  }

  @override
  void dispose() {
    _uiImage?.dispose();
    super.dispose();
  }

  Future<void> _boot() async {
    final decoded = img.decodeImage(_sourceBytes);
    if (decoded == null) {
      if (mounted) Navigator.of(context).maybePop();
      return;
    }
    final oriented = img.bakeOrientation(decoded);
    _imgW = oriented.width;
    _imgH = oriented.height;
    _quad = detectIdQuadOrDefault(oriented: oriented);
    final codec = await ui.instantiateImageCodec(
      Uint8List.fromList(img.encodeJpg(oriented, quality: 88)),
    );
    final frame = await codec.getNextFrame();
    if (!mounted) {
      frame.image.dispose();
      return;
    }
    setState(() {
      _uiImage?.dispose();
      _uiImage = frame.image;
      _previewFlat = null;
    });
  }

  Future<void> _rotateSource90() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final decoded = img.decodeImage(_sourceBytes);
      if (decoded == null) return;
      final rotated = img.copyRotate(img.bakeOrientation(decoded), angle: 90);
      _sourceBytes = Uint8List.fromList(img.encodeJpg(rotated, quality: 92));
      await _boot();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Rect _imageDest(Size view) {
    // Fit image in view with letterbox.
    final scale = math.min(view.width / _imgW, view.height / _imgH);
    final w = _imgW * scale;
    final h = _imgH * scale;
    return Rect.fromLTWH(
      (view.width - w) / 2,
      (view.height - h) / 2,
      w,
      h,
    );
  }

  Offset _toView(OffsetPx p, Rect dest) {
    return Offset(
      dest.left + p.x / _imgW * dest.width,
      dest.top + p.y / _imgH * dest.height,
    );
  }

  OffsetPx _toImage(Offset viewPt, Rect dest) {
    final x = ((viewPt.dx - dest.left) / dest.width * _imgW).clamp(0, _imgW - 1.0);
    final y = ((viewPt.dy - dest.top) / dest.height * _imgH).clamp(0, _imgH - 1.0);
    return OffsetPx(x.toDouble(), y.toDouble());
  }

  OffsetPx _clamp(OffsetPx p) => OffsetPx(
        p.x.clamp(0, _imgW - 1.0),
        p.y.clamp(0, _imgH - 1.0),
      );

  Map<_Handle, OffsetPx> get _handles => {
        _Handle.tl: _quad.tl,
        _Handle.tr: _quad.tr,
        _Handle.br: _quad.br,
        _Handle.bl: _quad.bl,
        _Handle.top: OffsetPx((_quad.tl.x + _quad.tr.x) / 2, (_quad.tl.y + _quad.tr.y) / 2),
        _Handle.right:
            OffsetPx((_quad.tr.x + _quad.br.x) / 2, (_quad.tr.y + _quad.br.y) / 2),
        _Handle.bottom:
            OffsetPx((_quad.bl.x + _quad.br.x) / 2, (_quad.bl.y + _quad.br.y) / 2),
        _Handle.left:
            OffsetPx((_quad.tl.x + _quad.bl.x) / 2, (_quad.tl.y + _quad.bl.y) / 2),
      };

  void _applyDrag(_Handle h, OffsetPx p) {
    p = _clamp(p);
    switch (h) {
      case _Handle.tl:
        _quad = IdQuad(tl: p, tr: _quad.tr, br: _quad.br, bl: _quad.bl);
      case _Handle.tr:
        _quad = IdQuad(tl: _quad.tl, tr: p, br: _quad.br, bl: _quad.bl);
      case _Handle.br:
        _quad = IdQuad(tl: _quad.tl, tr: _quad.tr, br: p, bl: _quad.bl);
      case _Handle.bl:
        _quad = IdQuad(tl: _quad.tl, tr: _quad.tr, br: _quad.br, bl: p);
      case _Handle.top:
        final dy = p.y - (_quad.tl.y + _quad.tr.y) / 2;
        _quad = IdQuad(
          tl: _clamp(OffsetPx(_quad.tl.x, _quad.tl.y + dy)),
          tr: _clamp(OffsetPx(_quad.tr.x, _quad.tr.y + dy)),
          br: _quad.br,
          bl: _quad.bl,
        );
      case _Handle.bottom:
        final dy = p.y - (_quad.bl.y + _quad.br.y) / 2;
        _quad = IdQuad(
          tl: _quad.tl,
          tr: _quad.tr,
          br: _clamp(OffsetPx(_quad.br.x, _quad.br.y + dy)),
          bl: _clamp(OffsetPx(_quad.bl.x, _quad.bl.y + dy)),
        );
      case _Handle.left:
        final dx = p.x - (_quad.tl.x + _quad.bl.x) / 2;
        _quad = IdQuad(
          tl: _clamp(OffsetPx(_quad.tl.x + dx, _quad.tl.y)),
          tr: _quad.tr,
          br: _quad.br,
          bl: _clamp(OffsetPx(_quad.bl.x + dx, _quad.bl.y)),
        );
      case _Handle.right:
        final dx = p.x - (_quad.tr.x + _quad.br.x) / 2;
        _quad = IdQuad(
          tl: _quad.tl,
          tr: _clamp(OffsetPx(_quad.tr.x + dx, _quad.tr.y)),
          br: _clamp(OffsetPx(_quad.br.x + dx, _quad.br.y)),
          bl: _quad.bl,
        );
    }
  }

  Future<void> _confirm() async {
    final strings = ref.read(stringsProvider);
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await flattenIdCard(
        IdPerspectiveArgs(
          bytes: _sourceBytes,
          quad: _quad,
          filter: _filter,
        ),
      );
      if (!mounted) return;
      if (result.isLowRes || result.isBlurry) {
        ApiErrors.showMessage(
          context,
          strings.tr(
            result.isBlurry
                ? (widget.strictQuality
                    ? 'id_scan_quality_blur_hard'
                    : 'id_scan_quality_blur')
                : (widget.strictQuality
                    ? 'id_scan_quality_lowres_hard'
                    : 'id_scan_quality_lowres'),
          ),
        );
        if (widget.strictQuality) {
          setState(() => _previewFlat = null);
          return;
        }
        setState(() => _previewFlat = result.bytes);
        return;
      }
      Navigator.of(context).pop(result.bytes);
    } catch (_) {
      if (mounted) {
        ApiErrors.showMessage(context, strings.tr('id_scan_capture_failed'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmForced() async {
    if (widget.strictQuality) {
      await _confirm();
      return;
    }
    if (_previewFlat != null) {
      Navigator.of(context).pop(_previewFlat);
      return;
    }
    await _confirm();
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final title = widget.title ?? strings.tr('id_scan_adjust_corners');

    return Scaffold(
      backgroundColor: const Color(0xFF0B1220),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: Text(title, style: const TextStyle(fontSize: 16)),
        actions: [
          TextButton(
            onPressed: _busy ? null : _confirmForced,
            child: Text(
              (!widget.strictQuality && _previewFlat != null)
                  ? strings.tr('id_scan_use_anyway')
                  : strings.tr('id_scan_apply_crop'),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _uiImage == null
                ? const Center(child: CircularProgressIndicator())
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final view = Size(constraints.maxWidth, constraints.maxHeight);
                      final dest = _imageDest(view);
                      return GestureDetector(
                        onPanStart: (d) {
                          final imgPt = _toImage(d.localPosition, dest);
                          _Handle? nearest;
                          var best = 48.0;
                          _handles.forEach((h, p) {
                            final v = _toView(p, dest);
                            final dist = (v - d.localPosition).distance;
                            if (dist < best) {
                              best = dist;
                              nearest = h;
                            }
                          });
                          if (nearest != null) {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _drag = nearest;
                              _loupeFocus = Offset(imgPt.x, imgPt.y);
                              _previewFlat = null;
                            });
                          }
                        },
                        onPanUpdate: (d) {
                          if (_drag == null) return;
                          final imgPt = _toImage(d.localPosition, dest);
                          setState(() {
                            _applyDrag(_drag!, imgPt);
                            _loupeFocus = Offset(imgPt.x, imgPt.y);
                          });
                        },
                        onPanEnd: (_) => setState(() {
                          _drag = null;
                          _loupeFocus = null;
                        }),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            CustomPaint(
                              painter: _QuadPainter(
                                image: _uiImage!,
                                dest: dest,
                                quad: _quad,
                                imgW: _imgW,
                                imgH: _imgH,
                                handles: _handles,
                              ),
                            ),
                            if (_loupeFocus != null)
                              Positioned(
                                top: 12,
                                right: 12,
                                child: _Loupe(
                                  image: _uiImage!,
                                  focus: _loupeFocus!,
                                  imgW: _imgW,
                                  imgH: _imgH,
                                ),
                              ),
                            if (_busy)
                              const ColoredBox(
                                color: Color(0x66000000),
                                child: Center(
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    strings.tr('id_scan_drag_corners_hint'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      _FilterChip(
                        label: strings.tr('id_scan_filter_original'),
                        selected: _filter == IdEnhanceFilter.original,
                        onTap: () => setState(() {
                          _filter = IdEnhanceFilter.original;
                          _previewFlat = null;
                        }),
                      ),
                      _FilterChip(
                        label: strings.tr('id_scan_filter_magic'),
                        selected: _filter == IdEnhanceFilter.magicHd,
                        onTap: () => setState(() {
                          _filter = IdEnhanceFilter.magicHd;
                          _previewFlat = null;
                        }),
                      ),
                      _FilterChip(
                        label: strings.tr('id_scan_filter_bw'),
                        selected: _filter == IdEnhanceFilter.grayscale,
                        onTap: () => setState(() {
                          _filter = IdEnhanceFilter.grayscale;
                          _previewFlat = null;
                        }),
                      ),
                      _FilterChip(
                        label: strings.tr('id_scan_rotate_90'),
                        selected: false,
                        onTap: _busy ? null : _rotateSource90,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  LaniPrimaryButton(
                    label: (!widget.strictQuality && _previewFlat != null)
                        ? strings.tr('id_scan_use_anyway')
                        : strings.tr('id_scan_apply_crop'),
                    onPress: _busy ? null : _confirmForced,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? LaniColors.primary : Colors.white12,
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(99),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text(
            label,
            style: TextStyle(
              color: Colors.white,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              fontSize: 12,
            ),
          ),
        ),
      ),
    );
  }
}

class _Loupe extends StatelessWidget {
  const _Loupe({
    required this.image,
    required this.focus,
    required this.imgW,
    required this.imgH,
  });

  final ui.Image image;
  final Offset focus;
  final int imgW;
  final int imgH;

  @override
  Widget build(BuildContext context) {
    const size = 112.0;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: const [
          BoxShadow(color: Colors.black54, blurRadius: 12),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        painter: _LoupePainter(
          image: image,
          focus: focus,
          imgW: imgW,
          imgH: imgH,
        ),
      ),
    );
  }
}

class _LoupePainter extends CustomPainter {
  _LoupePainter({
    required this.image,
    required this.focus,
    required this.imgW,
    required this.imgH,
  });

  final ui.Image image;
  final Offset focus;
  final int imgW;
  final int imgH;

  @override
  void paint(Canvas canvas, Size size) {
    const zoom = 2.6;
    final srcW = size.width / zoom;
    final srcH = size.height / zoom;
    final src = Rect.fromCenter(
      center: Offset(focus.dx, focus.dy),
      width: srcW,
      height: srcH,
    );
    final clamped = Rect.fromLTRB(
      src.left.clamp(0, imgW.toDouble()),
      src.top.clamp(0, imgH.toDouble()),
      src.right.clamp(0, imgW.toDouble()),
      src.bottom.clamp(0, imgH.toDouble()),
    );
    final paint = Paint()..filterQuality = FilterQuality.high;
    canvas.drawImageRect(
      image,
      clamped,
      Offset.zero & size,
      paint,
    );
    final cross = Paint()
      ..color = LaniColors.primary
      ..strokeWidth = 1.5;
    canvas.drawLine(
      Offset(size.width / 2 - 14, size.height / 2),
      Offset(size.width / 2 + 14, size.height / 2),
      cross,
    );
    canvas.drawLine(
      Offset(size.width / 2, size.height / 2 - 14),
      Offset(size.width / 2, size.height / 2 + 14),
      cross,
    );
  }

  @override
  bool shouldRepaint(covariant _LoupePainter oldDelegate) =>
      oldDelegate.focus != focus;
}

class _QuadPainter extends CustomPainter {
  _QuadPainter({
    required this.image,
    required this.dest,
    required this.quad,
    required this.imgW,
    required this.imgH,
    required this.handles,
  });

  final ui.Image image;
  final Rect dest;
  final IdQuad quad;
  final int imgW;
  final int imgH;
  final Map<_Handle, OffsetPx> handles;

  Offset _v(OffsetPx p) => Offset(
        dest.left + p.x / imgW * dest.width,
        dest.top + p.y / imgH * dest.height,
      );

  @override
  void paint(Canvas canvas, Size size) {
    paintImage(
      canvas: canvas,
      rect: dest,
      image: image,
      fit: BoxFit.fill,
      filterQuality: FilterQuality.medium,
    );

    // Dim outside polygon.
    final path = Path()
      ..moveTo(_v(quad.tl).dx, _v(quad.tl).dy)
      ..lineTo(_v(quad.tr).dx, _v(quad.tr).dy)
      ..lineTo(_v(quad.br).dx, _v(quad.br).dy)
      ..lineTo(_v(quad.bl).dx, _v(quad.bl).dy)
      ..close();
    final dim = Path()
      ..addRect(Offset.zero & size)
      ..addPath(path, Offset.zero)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(dim, Paint()..color = Colors.black.withValues(alpha: 0.55));

    final border = Paint()
      ..color = LaniColors.primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    canvas.drawPath(path, border);

    for (final e in handles.entries) {
      final c = _v(e.value);
      final isCorner = e.key.index <= _Handle.bl.index;
      canvas.drawCircle(
        c,
        isCorner ? 11 : 8,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        c,
        isCorner ? 8 : 5,
        Paint()..color = LaniColors.primary,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _QuadPainter oldDelegate) => true;
}
