import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Renders Arabic-script (ckb / ar) via Flutter/Skia so joining + RTL work
/// in PDFs (the `pdf` package has no HarfBuzz shaping).
class PdfShapedText {
  PdfShapedText._();

  static const family = 'NotoNaskhArabic';

  /// Rasterize once at a wide width; display may scale via [widget] height.
  static const _rasterMaxWidth = 520.0;

  static final _cache = <String, pw.MemoryImage>{};

  static bool needsShaping(String text) =>
      RegExp(r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF]').hasMatch(text);

  static String _key(
    String text,
    double fontSize,
    FontWeight weight,
    Color color,
  ) {
    // Do NOT key on display maxWidth — warm() and widget() must share the same
    // raster. Color channels rounded to avoid float key mismatches.
    String c(double v) => v.toStringAsFixed(4);
    return '$text|$fontSize|${weight.value}|${c(color.r)},${c(color.g)},${c(color.b)},${c(color.a)}';
  }

  static Future<void> warm(
    Iterable<String> texts, {
    double fontSize = 10,
    FontWeight weight = FontWeight.w400,
    Color color = const Color(0xFF334155),
  }) async {
    for (final t in texts) {
      final s = t.trim();
      if (s.isEmpty || !needsShaping(s)) continue;
      await image(
        s,
        fontSize: fontSize,
        weight: weight,
        color: color,
      );
    }
  }

  static Future<pw.MemoryImage> image(
    String text, {
    double fontSize = 10,
    FontWeight weight = FontWeight.w400,
    Color color = const Color(0xFF334155),
  }) async {
    final key = _key(text, fontSize, weight, color);
    final hit = _cache[key];
    if (hit != null) return hit;

    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: family,
          fontSize: fontSize * 2, // 2× for sharper PDF embed
          fontWeight: weight,
          color: color,
          height: 1.35,
        ),
      ),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.right,
      maxLines: 8,
    )..layout(maxWidth: _rasterMaxWidth * 2);

    final width = painter.width.clamp(1, _rasterMaxWidth * 2).ceil();
    final height = painter.height.clamp(1, 800).ceil();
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

  /// Sync lookup after [warm] / [image].
  static pw.Widget widget(
    String text, {
    double fontSize = 10,
    FontWeight weight = FontWeight.w400,
    Color color = const Color(0xFF334155),
    double? height,
    double? width,
  }) {
    final key = _key(text, fontSize, weight, color);
    final img = _cache[key];
    if (img == null) {
      // Visible fallback so missing ckb is never silent blank.
      return pw.Text(
        text,
        textDirection: pw.TextDirection.rtl,
        style: pw.TextStyle(fontSize: fontSize, color: PdfColor.fromInt(0xFFB91C1C)),
      );
    }
    return pw.Image(
      img,
      height: height ?? fontSize * 1.45,
      width: width,
      fit: pw.BoxFit.contain,
      alignment: pw.Alignment.centerRight,
    );
  }
}
