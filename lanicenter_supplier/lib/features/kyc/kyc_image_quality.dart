import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

enum KycCaptureKind { idCard, selfie, companyDoc }

enum KycQualityFail { blur, dark, glare, small }

class KycQualityResult {
  const KycQualityResult.ok() : fail = null;
  const KycQualityResult.fail(this.fail);
  final KycQualityFail? fail;
  bool get passed => fail == null;

  String get messageKey {
    switch (fail) {
      case KycQualityFail.blur:
        return 'kyc_quality_blur';
      case KycQualityFail.dark:
        return 'kyc_quality_dark';
      case KycQualityFail.glare:
        return 'kyc_quality_glare';
      case KycQualityFail.small:
        return 'kyc_quality_small';
      case null:
        return '';
    }
  }
}

/// Client-side capture quality gate (no OCR).
KycQualityResult assessKycImage(
  Uint8List bytes, {
  required KycCaptureKind kind,
}) {
  if (bytes.length > 5 * 1024 * 1024) {
    return const KycQualityResult.fail(KycQualityFail.small);
  }
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    return const KycQualityResult.fail(KycQualityFail.small);
  }
  final image = img.bakeOrientation(decoded);
  final minEdge = kind == KycCaptureKind.companyDoc ? 1200 : 900;
  if (math.min(image.width, image.height) < minEdge) {
    return const KycQualityResult.fail(KycQualityFail.small);
  }

  // Sample luminance + local contrast for blur / dark / glare.
  const step = 8;
  var sum = 0.0;
  var sumSq = 0.0;
  var n = 0;
  var bright = 0;
  var dark = 0;
  for (var y = 0; y < image.height; y += step) {
    for (var x = 0; x < image.width; x += step) {
      final p = image.getPixel(x, y);
      final lum = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
      sum += lum;
      sumSq += lum * lum;
      n++;
      if (lum > 245) bright++;
      if (lum < 25) dark++;
    }
  }
  if (n < 50) return const KycQualityResult.fail(KycQualityFail.small);
  final mean = sum / n;
  final variance = (sumSq / n) - (mean * mean);
  final brightRatio = bright / n;
  final darkRatio = dark / n;

  if (mean < 55 || darkRatio > 0.35) {
    return const KycQualityResult.fail(KycQualityFail.dark);
  }
  if (mean > 210 || brightRatio > 0.28) {
    return const KycQualityResult.fail(KycQualityFail.glare);
  }
  // Low variance ≈ blur / flat image.
  final blurFloor = kind == KycCaptureKind.selfie ? 180.0 : 220.0;
  if (variance < blurFloor) {
    return const KycQualityResult.fail(KycQualityFail.blur);
  }
  return const KycQualityResult.ok();
}
