import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:pdf/widgets.dart' as pw;

/// Renders Arabic-script (ckb / ar) via Flutter/Skia so joining + RTL work
/// in PDFs (the `pdf` package has no HarfBuzz shaping).
class PdfShapedText {
  PdfShapedText._();

  static const family = 'NotoNaskhArabic';
  static final _cache = <String, pw.MemoryImage>{};

  static bool needsShaping(String text) =>
      RegExp(r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF]').hasMatch(text);

  static String _key(
    String text,
    double fontSize,
    FontWeight weight,
    Color color,
    double maxWidth,
  ) =>
      '$text|$fontSize|${weight.value}|${color.r},${color.g},${color.b},${color.a}|$maxWidth';

  static Future<void> warm(
    Iterable<String> texts, {
    double fontSize = 10,
    FontWeight weight = FontWeight.w400,
    Color color = const Color(0xFF334155),
    double maxWidth = 460,
  }) async {
    for (final t in texts) {
      final s = t.trim();
      if (s.isEmpty || !needsShaping(s)) continue;
      await image(
        s,
        fontSize: fontSize,
        weight: weight,
        color: color,
        maxWidth: maxWidth,
      );
    }
  }

  static Future<pw.MemoryImage> image(
    String text, {
    double fontSize = 10,
    FontWeight weight = FontWeight.w400,
    Color color = const Color(0xFF334155),
    double maxWidth = 460,
  }) async {
    final key = _key(text, fontSize, weight, color, maxWidth);
    final hit = _cache[key];
    if (hit != null) return hit;

    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: family,
          fontSize: fontSize,
          fontWeight: weight,
          color: color,
          height: 1.35,
        ),
      ),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.right,
      maxLines: 8,
    )..layout(maxWidth: maxWidth);

    final width = painter.width.clamp(1, maxWidth).ceil();
    final height = painter.height.clamp(1, 400).ceil();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    painter.paint(canvas, Offset.zero);
    final picture = recorder.endRecording();
    final uiImage = await picture.toImage(width, height);
    final bytes = await uiImage.toByteData(format: ui.ImageByteFormat.png);
    uiImage.dispose();
    picture.dispose();
    if (bytes == null) {
      throw StateError('Failed to rasterize PDF text');
    }
    final img = pw.MemoryImage(bytes.buffer.asUint8List());
    _cache[key] = img;
    return img;
  }

  /// Sync lookup after [warm] / [image]. Falls back to empty 1×1 if missing.
  static pw.Widget widget(
    String text, {
    double fontSize = 10,
    FontWeight weight = FontWeight.w400,
    Color color = const Color(0xFF334155),
    double maxWidth = 460,
    double? height,
  }) {
    final key = _key(text, fontSize, weight, color, maxWidth);
    final img = _cache[key];
    if (img == null) {
      return pw.SizedBox(height: height ?? fontSize * 1.4);
    }
    return pw.Image(
      img,
      height: height ?? fontSize * 1.4,
      fit: pw.BoxFit.contain,
      alignment: pw.Alignment.centerRight,
    );
  }
}
