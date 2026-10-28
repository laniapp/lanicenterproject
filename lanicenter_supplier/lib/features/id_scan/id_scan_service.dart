import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import 'package:lanicenter_supplier/features/id_scan/id_ocr_parser.dart';
import 'package:lanicenter_supplier/features/id_scan/id_scan_result.dart';
import 'package:path_provider/path_provider.dart';

/// ISO ID-1 aspect used for center card crop.
const kIdCardAspect = 85.60 / 53.98;

/// On-device professional pipeline: crop → enhance → OCR → ICAO parse.
class IdScanService {
  IdScanService()
      : _latin = TextRecognizer(script: TextRecognitionScript.latin);

  final TextRecognizer _latin;

  Future<IdScanResult> recognizeFile(
    String path, {
    /// Fraction of the shorter screen side used by the guide frame width (0–1).
    double frameWidthFraction = 0.86,
  }) async {
    final originalBytes = await File(path).readAsBytes();
    final cropped = await compute(
      _prepareCardIsolate,
      _PrepareArgs(originalBytes, frameWidthFraction),
    );

    final dir = await getTemporaryDirectory();
    final cropPath =
        '${dir.path}/id_crop_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await File(cropPath).writeAsBytes(cropped, flush: true);

    try {
      final input = InputImage.fromFilePath(cropPath);
      final recognized = await _latin.processImage(input);
      final parsed = IdOcrParser.parse(recognized.text);

      // Keep a display JPEG of the cropped card (not full cluttered scene).
      Uint8List display = cropped;
      try {
        final compressed = await FlutterImageCompress.compressWithList(
          cropped,
          quality: 88,
          minWidth: 1600,
          minHeight: 1000,
          format: CompressFormat.jpeg,
        );
        if (compressed.isNotEmpty) display = Uint8List.fromList(compressed);
      } catch (_) {}

      return parsed.copyWith(imageBytes: display, rawText: recognized.text);
    } finally {
      try {
        await File(cropPath).delete();
      } catch (_) {}
    }
  }

  Future<void> dispose() => _latin.close();
}

class _PrepareArgs {
  const _PrepareArgs(this.bytes, this.frameWidthFraction);
  final Uint8List bytes;
  final double frameWidthFraction;
}

/// Runs in isolate: decode → center ID-1 crop → contrast boost → JPEG.
Uint8List _prepareCardIsolate(_PrepareArgs args) {
  final decoded = img.decodeImage(args.bytes);
  if (decoded == null) return args.bytes;

  // Normalize orientation using EXIF if present.
  var image = img.bakeOrientation(decoded);

  final w = image.width;
  final h = image.height;
  if (w < 40 || h < 40) return args.bytes;

  // Cover-style mapping of the on-screen ID frame onto the photo.
  // Guide uses ~frameWidthFraction of screen width, height = width / aspect,
  // centered with a slight upward bias matching the overlay (-24px ≈ ignore).
  final frac = args.frameWidthFraction.clamp(0.5, 0.95);
  final cropW = (w * frac).round().clamp(32, w);
  final cropH = (cropW / kIdCardAspect).round().clamp(32, h);
  final left = ((w - cropW) / 2).round().clamp(0, w - cropW);
  final top = ((h - cropH) / 2 - h * 0.02).round().clamp(0, h - cropH);

  var card = img.copyCrop(
    image,
    x: left,
    y: top,
    width: cropW,
    height: math.min(cropH, h - top),
  );

  // Mild enhance for OCR: normalize + contrast.
  card = img.adjustColor(
    card,
    contrast: 1.18,
    brightness: 1.02,
    saturation: 0.9,
  );

  // Upscale small crops for ML Kit.
  if (card.width < 1200) {
    final scale = 1200 / card.width;
    card = img.copyResize(
      card,
      width: 1200,
      height: (card.height * scale).round(),
      interpolation: img.Interpolation.cubic,
    );
  }

  return Uint8List.fromList(img.encodeJpg(card, quality: 92));
}

bool get idScanOcrSupported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);
