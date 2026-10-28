import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// ISO ID-1 aspect (85.60 × 53.98 mm).
const kIdCardAspect = 85.60 / 53.98;

/// Center-crop the camera/gallery shot to the on-screen ID-1 frame (no OCR).
class IdScanService {
  /// [frameWidthFraction] must match the live guide overlay (~0.86).
  Future<Uint8List> cropCardFile(
    String path, {
    double frameWidthFraction = 0.86,
  }) async {
    final bytes = await File(path).readAsBytes();
    return compute(
      _cropCardIsolate,
      _CropArgs(bytes, frameWidthFraction),
    );
  }
}

class _CropArgs {
  const _CropArgs(this.bytes, this.frameWidthFraction);
  final Uint8List bytes;
  final double frameWidthFraction;
}

Uint8List _cropCardIsolate(_CropArgs args) {
  final decoded = img.decodeImage(args.bytes);
  if (decoded == null) return args.bytes;

  var image = img.bakeOrientation(decoded);
  final w = image.width;
  final h = image.height;
  if (w < 40 || h < 40) return args.bytes;

  // Match cover-style preview: frame is frac of screen width, centered,
  // slight upward bias (−2% height) like the overlay.
  final frac = args.frameWidthFraction.clamp(0.55, 0.95);
  final cropW = (w * frac).round().clamp(48, w);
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

  // Mild clarity — keep natural ID colors for admin review.
  card = img.adjustColor(
    card,
    contrast: 1.06,
    brightness: 1.01,
    saturation: 1.0,
  );

  // Standardize output size for storage / admin viewer.
  const outW = 1600;
  if (card.width != outW) {
    card = img.copyResize(
      card,
      width: outW,
      height: (outW / kIdCardAspect).round(),
      interpolation: img.Interpolation.cubic,
    );
  }

  return Uint8List.fromList(img.encodeJpg(card, quality: 92));
}

bool get idScanCameraSupported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);
