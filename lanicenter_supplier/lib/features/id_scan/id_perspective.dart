import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:lanicenter_supplier/features/id_scan/id_scan_service.dart';

/// CamScanner-style ID filters after perspective flatten.
enum IdEnhanceFilter {
  original,
  magicHd,
  grayscale,
}

/// Normalized corner points in image pixel space (TL, TR, BR, BL).
class IdQuad {
  const IdQuad({
    required this.tl,
    required this.tr,
    required this.br,
    required this.bl,
  });

  final OffsetPx tl;
  final OffsetPx tr;
  final OffsetPx br;
  final OffsetPx bl;

  List<OffsetPx> get corners => [tl, tr, br, bl];
}

class OffsetPx {
  const OffsetPx(this.x, this.y);
  final double x;
  final double y;

  OffsetPx operator +(OffsetPx o) => OffsetPx(x + o.x, y + o.y);
  OffsetPx operator -(OffsetPx o) => OffsetPx(x - o.x, y - o.y);
  OffsetPx operator *(double s) => OffsetPx(x * s, y * s);
}

class IdPerspectiveArgs {
  const IdPerspectiveArgs({
    required this.bytes,
    required this.quad,
    required this.filter,
    this.outWidth = 1600,
  });

  final Uint8List bytes;
  final IdQuad quad;
  final IdEnhanceFilter filter;
  final int outWidth;
}

class IdPerspectiveResult {
  const IdPerspectiveResult({
    required this.bytes,
    required this.sharpness,
    required this.width,
    required this.height,
  });

  final Uint8List bytes;
  final double sharpness;
  final int width;
  final int height;

  bool get isBlurry => sharpness < 12;
  bool get isLowRes => math.min(width, height) < 700;
}

/// Default ID-1 frame quad matching the live camera overlay (~86% width, −2% Y).
IdQuad defaultIdFrameQuad({
  required int imageWidth,
  required int imageHeight,
  double frameWidthFraction = 0.86,
}) {
  final frac = frameWidthFraction.clamp(0.55, 0.95);
  final cropW = (imageWidth * frac).clamp(48.0, imageWidth.toDouble());
  final cropH = (cropW / kIdCardAspect).clamp(32.0, imageHeight.toDouble());
  final left = (imageWidth - cropW) / 2;
  final top = ((imageHeight - cropH) / 2 - imageHeight * 0.02)
      .clamp(0.0, imageHeight - cropH);
  return IdQuad(
    tl: OffsetPx(left, top),
    tr: OffsetPx(left + cropW, top),
    br: OffsetPx(left + cropW, top + cropH),
    bl: OffsetPx(left, top + cropH),
  );
}

Future<IdPerspectiveResult> flattenIdCard(IdPerspectiveArgs args) {
  return compute(_flattenIsolate, args);
}

IdPerspectiveResult _flattenIsolate(IdPerspectiveArgs args) {
  final decoded = img.decodeImage(args.bytes);
  if (decoded == null) {
    return IdPerspectiveResult(
      bytes: args.bytes,
      sharpness: 0,
      width: 0,
      height: 0,
    );
  }
  var src = img.bakeOrientation(decoded);
  final outW = args.outWidth.clamp(800, 2400);
  final outH = (outW / kIdCardAspect).round().clamp(400, 1600);

  var flat = _warpBilinear(src, args.quad, outW, outH);
  flat = _applyFilter(flat, args.filter);

  final sharp = _laplacianVariance(flat);
  final jpg = Uint8List.fromList(img.encodeJpg(flat, quality: 92));
  return IdPerspectiveResult(
    bytes: jpg,
    sharpness: sharp,
    width: flat.width,
    height: flat.height,
  );
}

img.Image _warpBilinear(img.Image src, IdQuad q, int outW, int outH) {
  final out = img.Image(width: outW, height: outH);
  final tl = q.tl;
  final tr = q.tr;
  final br = q.br;
  final bl = q.bl;
  for (var y = 0; y < outH; y++) {
    final v = outH <= 1 ? 0.0 : y / (outH - 1);
    for (var x = 0; x < outW; x++) {
      final u = outW <= 1 ? 0.0 : x / (outW - 1);
      // Bilinear map dest → source quad.
      final top = OffsetPx(
        tl.x + (tr.x - tl.x) * u,
        tl.y + (tr.y - tl.y) * u,
      );
      final bottom = OffsetPx(
        bl.x + (br.x - bl.x) * u,
        bl.y + (br.y - bl.y) * u,
      );
      final sx = top.x + (bottom.x - top.x) * v;
      final sy = top.y + (bottom.y - top.y) * v;
      final rgb = _sampleBilinear(src, sx, sy);
      out.setPixelRgb(x, y, rgb.$1, rgb.$2, rgb.$3);
    }
  }
  return out;
}

(int, int, int) _sampleBilinear(img.Image src, double x, double y) {
  final x0 = x.floor().clamp(0, src.width - 1);
  final y0 = y.floor().clamp(0, src.height - 1);
  final x1 = (x0 + 1).clamp(0, src.width - 1);
  final y1 = (y0 + 1).clamp(0, src.height - 1);
  final fx = (x - x0).clamp(0.0, 1.0);
  final fy = (y - y0).clamp(0.0, 1.0);
  final p00 = src.getPixel(x0, y0);
  final p10 = src.getPixel(x1, y0);
  final p01 = src.getPixel(x0, y1);
  final p11 = src.getPixel(x1, y1);
  num lerp(num a, num b, double t) => a + (b - a) * t;
  final r = lerp(lerp(p00.r, p10.r, fx), lerp(p01.r, p11.r, fx), fy);
  final g = lerp(lerp(p00.g, p10.g, fx), lerp(p01.g, p11.g, fx), fy);
  final b = lerp(lerp(p00.b, p10.b, fx), lerp(p01.b, p11.b, fx), fy);
  return (r.round(), g.round(), b.round());
}

img.Image _applyFilter(img.Image card, IdEnhanceFilter filter) {
  switch (filter) {
    case IdEnhanceFilter.original:
      return card;
    case IdEnhanceFilter.magicHd:
      var out = img.adjustColor(
        card,
        contrast: 1.18,
        brightness: 1.04,
        saturation: 0.92,
      );
      // Mild unsharp via contrast on a slightly blurred residual is heavy;
      // bump contrast again for text pop without a second decode.
      out = img.adjustColor(out, contrast: 1.08, gamma: 0.96);
      return out;
    case IdEnhanceFilter.grayscale:
      return img.adjustColor(
        img.grayscale(card),
        contrast: 1.35,
        brightness: 1.02,
      );
  }
}

double _laplacianVariance(img.Image image) {
  // Downsample for speed.
  final small = img.copyResize(
    image,
    width: 320,
    interpolation: img.Interpolation.average,
  );
  var sum = 0.0;
  var sumSq = 0.0;
  var n = 0;
  for (var y = 1; y < small.height - 1; y++) {
    for (var x = 1; x < small.width - 1; x++) {
      final c = _lum(small.getPixel(x, y));
      final lap = _lum(small.getPixel(x, y - 1)) +
          _lum(small.getPixel(x - 1, y)) +
          _lum(small.getPixel(x + 1, y)) +
          _lum(small.getPixel(x, y + 1)) -
          4 * c;
      sum += lap;
      sumSq += lap * lap;
      n++;
    }
  }
  if (n < 10) return 0;
  final mean = sum / n;
  return (sumSq / n) - (mean * mean);
}

double _lum(img.Pixel p) => 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;

/// Portrait oval crop + slight brighten for selfie (non-mirrored bytes in).
Future<Uint8List> prepareSelfiePortrait(Uint8List bytes) {
  return compute(_prepareSelfieIsolate, bytes);
}

Uint8List _prepareSelfieIsolate(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return bytes;
  var image = img.bakeOrientation(decoded);
  // Center portrait crop ~3:4.
  final targetAspect = 3 / 4;
  var cropW = image.width.toDouble();
  var cropH = cropW / targetAspect;
  if (cropH > image.height) {
    cropH = image.height.toDouble();
    cropW = cropH * targetAspect;
  }
  final left = ((image.width - cropW) / 2).round().clamp(0, image.width - 1);
  final top = ((image.height - cropH) / 2 - image.height * 0.04)
      .round()
      .clamp(0, image.height - 1);
  var face = img.copyCrop(
    image,
    x: left,
    y: top,
    width: cropW.round().clamp(1, image.width - left),
    height: cropH.round().clamp(1, image.height - top),
  );
  face = img.adjustColor(face, brightness: 1.06, contrast: 1.04);
  if (face.width > 1200) {
    face = img.copyResize(face, width: 1200, interpolation: img.Interpolation.cubic);
  }
  return Uint8List.fromList(img.encodeJpg(face, quality: 90));
}
