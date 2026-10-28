import 'dart:typed_data';

/// Cropped front + back ID card photos for supplier verification.
class IdCardPhotos {
  const IdCardPhotos({
    required this.frontBytes,
    required this.backBytes,
  });

  final Uint8List frontBytes;
  final Uint8List backBytes;

  bool get isComplete => frontBytes.isNotEmpty && backBytes.isNotEmpty;
}
