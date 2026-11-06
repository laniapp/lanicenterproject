import 'dart:math' as math;

import 'package:image/image.dart' as img;
import 'package:lanicenter_supplier/features/id_scan/id_perspective.dart';

/// Best-effort ID-1 corner seed from edge energy (no ML).
/// Falls back to [defaultIdFrameQuad] when confidence is low.
IdQuad detectIdQuadOrDefault({
  required img.Image oriented,
  double frameWidthFraction = 0.86,
}) {
  final fallback = defaultIdFrameQuad(
    imageWidth: oriented.width,
    imageHeight: oriented.height,
    frameWidthFraction: frameWidthFraction,
  );
  if (oriented.width < 200 || oriented.height < 120) return fallback;

  final w = oriented.width;
  final h = oriented.height;
  final step = math.max(2, math.min(w, h) ~/ 320);
  final mag = List<double>.filled(w * h, 0);

  double lumAt(int x, int y) {
    final p = oriented.getPixel(x.clamp(0, w - 1), y.clamp(0, h - 1));
    return 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
  }

  for (var y = 1; y < h - 1; y += step) {
    for (var x = 1; x < w - 1; x += step) {
      final gx = lumAt(x + 1, y) - lumAt(x - 1, y);
      final gy = lumAt(x, y + 1) - lumAt(x, y - 1);
      mag[y * w + x] = gx.abs() + gy.abs();
    }
  }

  OffsetPx bestInWindow({
    required double cx,
    required double cy,
    required double rw,
    required double rh,
    required double preferDx,
    required double preferDy,
  }) {
    final x0 = (cx - rw).clamp(2.0, w - 3.0);
    final x1 = (cx + rw).clamp(2.0, w - 3.0);
    final y0 = (cy - rh).clamp(2.0, h - 3.0);
    final y1 = (cy + rh).clamp(2.0, h - 3.0);
    var bestScore = -1.0;
    var best = OffsetPx(cx, cy);
    for (var y = y0.round(); y <= y1.round(); y += step) {
      for (var x = x0.round(); x <= x1.round(); x += step) {
        final edge = mag[y * w + x];
        // Prefer points toward outer corners of the card.
        final bias =
            (x - cx) * preferDx + (y - cy) * preferDy;
        final score = edge + bias * 0.02;
        if (score > bestScore) {
          bestScore = score;
          best = OffsetPx(x.toDouble(), y.toDouble());
        }
      }
    }
    return best;
  }

  final base = fallback;
  final boxW = (base.tr.x - base.tl.x).abs();
  final boxH = (base.bl.y - base.tl.y).abs();
  final search = math.max(24.0, math.min(boxW, boxH) * 0.22);

  final tl = bestInWindow(
    cx: base.tl.x,
    cy: base.tl.y,
    rw: search,
    rh: search,
    preferDx: -1,
    preferDy: -1,
  );
  final tr = bestInWindow(
    cx: base.tr.x,
    cy: base.tr.y,
    rw: search,
    rh: search,
    preferDx: 1,
    preferDy: -1,
  );
  final br = bestInWindow(
    cx: base.br.x,
    cy: base.br.y,
    rw: search,
    rh: search,
    preferDx: 1,
    preferDy: 1,
  );
  final bl = bestInWindow(
    cx: base.bl.x,
    cy: base.bl.y,
    rw: search,
    rh: search,
    preferDx: -1,
    preferDy: 1,
  );

  final quad = IdQuad(tl: tl, tr: tr, br: br, bl: bl);
  if (!_quadPlausible(quad, w: w, h: h)) return fallback;
  return quad;
}

bool _quadPlausible(IdQuad q, {required int w, required int h}) {
  final pts = q.corners;
  for (final p in pts) {
    if (p.x < 1 || p.y < 1 || p.x > w - 2 || p.y > h - 2) return false;
  }
  final top = _dist(q.tl, q.tr);
  final bottom = _dist(q.bl, q.br);
  final left = _dist(q.tl, q.bl);
  final right = _dist(q.tr, q.br);
  if (top < 40 || bottom < 40 || left < 24 || right < 24) return false;
  final avgW = (top + bottom) / 2;
  final avgH = (left + right) / 2;
  if (avgH <= 1) return false;
  final aspect = avgW / avgH;
  // ID-1 ≈ 1.586; allow loose range for angled cards.
  if (aspect < 1.15 || aspect > 2.15) return false;
  // Rough convex: diagonals cross inside.
  final cross =
      _segmentsIntersect(q.tl, q.br, q.tr, q.bl);
  return cross;
}

double _dist(OffsetPx a, OffsetPx b) {
  final dx = a.x - b.x;
  final dy = a.y - b.y;
  return math.sqrt(dx * dx + dy * dy);
}

bool _segmentsIntersect(OffsetPx a, OffsetPx b, OffsetPx c, OffsetPx d) {
  double cross(OffsetPx o, OffsetPx p, OffsetPx q) =>
      (p.x - o.x) * (q.y - o.y) - (p.y - o.y) * (q.x - o.x);
  final d1 = cross(a, b, c);
  final d2 = cross(a, b, d);
  final d3 = cross(c, d, a);
  final d4 = cross(c, d, b);
  if (((d1 > 0 && d2 < 0) || (d1 < 0 && d2 > 0)) &&
      ((d3 > 0 && d4 < 0) || (d3 < 0 && d4 > 0))) {
    return true;
  }
  return false;
}
