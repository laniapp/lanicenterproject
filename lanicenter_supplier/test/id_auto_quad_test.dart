import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:lanicenter_supplier/features/id_scan/id_auto_quad.dart';
import 'package:lanicenter_supplier/features/id_scan/id_perspective.dart';

void main() {
  test('idQuadIsPlausible accepts ID-1-ish rectangle', () {
    const q = IdQuad(
      tl: OffsetPx(40, 40),
      tr: OffsetPx(360, 40),
      br: OffsetPx(360, 240),
      bl: OffsetPx(40, 240),
    );
    expect(idQuadIsPlausible(q, w: 400, h: 300), isTrue);
  });

  test('idQuadIsPlausible rejects wild aspect', () {
    const q = IdQuad(
      tl: OffsetPx(10, 10),
      tr: OffsetPx(390, 10),
      br: OffsetPx(390, 50),
      bl: OffsetPx(10, 50),
    );
    expect(idQuadIsPlausible(q, w: 400, h: 300), isFalse);
  });

  test('flat gray image falls back to default frame', () {
    final oriented = img.Image(width: 800, height: 500);
    img.fill(oriented, color: img.ColorRgb8(128, 128, 128));
    final quad = detectIdQuadOrDefault(oriented: oriented);
    final fallback = defaultIdFrameQuad(imageWidth: 800, imageHeight: 500);
    expect(quad.tl.x, closeTo(fallback.tl.x, 1));
    expect(quad.tl.y, closeTo(fallback.tl.y, 1));
    expect(quad.br.x, closeTo(fallback.br.x, 1));
    expect(quad.br.y, closeTo(fallback.br.y, 1));
  });
}
