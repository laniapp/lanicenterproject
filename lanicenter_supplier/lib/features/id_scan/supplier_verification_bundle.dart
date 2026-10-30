import 'dart:typed_data';

/// High-res flattened ID + selfie payload for Add Supplier / KYC attach.
class SupplierVerificationBundle {
  const SupplierVerificationBundle({
    required this.idFrontBytes,
    required this.idBackBytes,
    required this.selfieBytes,
  });

  final Uint8List idFrontBytes;

  /// Empty when the user skipped a single-sided document back.
  final Uint8List idBackBytes;
  final Uint8List selfieBytes;

  bool get hasBack => idBackBytes.isNotEmpty;

  bool get isComplete =>
      idFrontBytes.isNotEmpty && selfieBytes.isNotEmpty;
}
