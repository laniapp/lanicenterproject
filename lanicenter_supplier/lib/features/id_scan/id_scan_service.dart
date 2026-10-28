import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import 'package:lanicenter_supplier/features/id_scan/id_ocr_parser.dart';
import 'package:lanicenter_supplier/features/id_scan/id_scan_result.dart';
import 'package:path_provider/path_provider.dart';

/// ISO ID-1 aspect used for center card crop.
const kIdCardAspect = 85.60 / 53.98;

/// On-device pipeline: dual crop (card + MRZ band) → enhance → OCR → ICAO parse.
class IdScanService {
  IdScanService()
      : _latin = TextRecognizer(script: TextRecognitionScript.latin);

  final TextRecognizer _latin;

  Future<IdScanResult> recognizeFile(
    String path, {
    double frameWidthFraction = 0.86,
  }) async {
    final originalBytes = await File(path).readAsBytes();
    final prepared = await compute(
      _prepareVariantsIsolate,
      _PrepareArgs(originalBytes, frameWidthFraction),
    );

    final dir = await getTemporaryDirectory();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final paths = <String, String>{};
    try {
      for (final entry in prepared.variants.entries) {
        final p = '${dir.path}/id_${entry.key}_$stamp.jpg';
        await File(p).writeAsBytes(entry.value, flush: true);
        paths[entry.key] = p;
      }

      IdScanResult? best;
      for (final p in paths.values) {
        final recognized = await _latin.processImage(InputImage.fromFilePath(p));
        final parsed = IdOcrParser.parse(recognized.text);
        best = best == null ? parsed : IdOcrParser.mergeBest(best, parsed);
        if (best.mrzValid) break;
      }

      best ??= const IdScanResult(
        qualityNotes: ['id_scan_quality_empty'],
        confidence: 0,
      );

      Uint8List display = prepared.variants['card'] ?? originalBytes;
      try {
        final compressed = await FlutterImageCompress.compressWithList(
          display,
          quality: 88,
          minWidth: 1600,
          minHeight: 1000,
          format: CompressFormat.jpeg,
        );
        if (compressed.isNotEmpty) display = Uint8List.fromList(compressed);
      } catch (_) {}

      return best.copyWith(imageBytes: display);
    } finally {
      for (final p in paths.values) {
        try {
          await File(p).delete();
        } catch (_) {}
      }
    }
  }

  Future<void> dispose() => _latin.close();
}

class _PrepareArgs {
  const _PrepareArgs(this.bytes, this.frameWidthFraction);
  final Uint8List bytes;
  final double frameWidthFraction;
}

class _PreparedVariants {
  const _PreparedVariants(this.variants);
  final Map<String, Uint8List> variants;
}

_PreparedVariants _prepareVariantsIsolate(_PrepareArgs args) {
  final decoded = img.decodeImage(args.bytes);
  if (decoded == null) {
    return _PreparedVariants({'full': args.bytes});
  }

  var image = img.bakeOrientation(decoded);
  final w = image.width;
  final h = image.height;
  if (w < 40 || h < 40) {
    return _PreparedVariants({'full': args.bytes});
  }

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

  card = img.adjustColor(
    card,
    contrast: 1.22,
    brightness: 1.03,
    saturation: 0.85,
  );
  card = _upscaleIfSmall(card, 1400);

  // Bottom ~28% of the card — MRZ zone (passport / TD1).
  final mrzH = math.max(48, (card.height * 0.32).round());
  var mrzBand = img.copyCrop(
    card,
    x: 0,
    y: card.height - mrzH,
    width: card.width,
    height: mrzH,
  );
  mrzBand = img.grayscale(mrzBand);
  mrzBand = img.adjustColor(mrzBand, contrast: 1.45, brightness: 1.05);
  mrzBand = _upscaleIfSmall(mrzBand, 1600);

  // Full-frame mild enhance as fallback when guide crop misses.
  var full = img.adjustColor(
    image,
    contrast: 1.1,
    brightness: 1.02,
    saturation: 0.95,
  );
  if (full.width > 2000) {
    full = img.copyResize(
      full,
      width: 2000,
      height: (full.height * (2000 / full.width)).round(),
      interpolation: img.Interpolation.average,
    );
  }

  return _PreparedVariants({
    'card': Uint8List.fromList(img.encodeJpg(card, quality: 93)),
    'mrz': Uint8List.fromList(img.encodeJpg(mrzBand, quality: 95)),
    'full': Uint8List.fromList(img.encodeJpg(full, quality: 90)),
  });
}

img.Image _upscaleIfSmall(img.Image src, int minWidth) {
  if (src.width >= minWidth) return src;
  final scale = minWidth / src.width;
  return img.copyResize(
    src,
    width: minWidth,
    height: (src.height * scale).round(),
    interpolation: img.Interpolation.cubic,
  );
}

bool get idScanOcrSupported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);
