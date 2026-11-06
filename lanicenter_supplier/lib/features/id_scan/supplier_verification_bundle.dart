import 'dart:typed_data';

/// High-res flattened ID + selfie payload for Add Supplier / KYC attach.
class SupplierVerificationBundle {
  const SupplierVerificationBundle({
    required this.idFrontBytes,
    required this.idBackBytes,
    required this.selfieBytes,
    this.ocrNationalIdHint,
    this.captureSource = 'camera',
    this.clientQuality = 'ok',
  });

  final Uint8List idFrontBytes;

  /// Empty when the user skipped a single-sided document back.
  final Uint8List idBackBytes;
  final Uint8List selfieBytes;

  /// On-device OCR suggestion (12 digits) — never sole authority.
  final String? ocrNationalIdHint;

  /// Always `camera` for the verification scanner path.
  final String captureSource;

  /// Client quality gate outcome (`ok` when attached).
  final String clientQuality;

  bool get hasBack => idBackBytes.isNotEmpty;

  bool get isComplete =>
      idFrontBytes.isNotEmpty && selfieBytes.isNotEmpty;
}
