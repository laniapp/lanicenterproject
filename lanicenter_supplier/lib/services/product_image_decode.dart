import 'dart:typed_data';

import 'package:flutter_image_compress/flutter_image_compress.dart';

/// Decode / downscale product photos before the editor (HEIC→JPEG, max edge).
class ProductImageDecode {
  ProductImageDecode._();

  static const maxWorkingEdge = 2048;
  static const exportQuality = 90;

  /// Returns JPEG bytes suitable for [ProImageEditor.memory].
  static Future<Uint8List> prepareForEditor(
    Uint8List input, {
    int maxEdge = maxWorkingEdge,
    int quality = exportQuality,
  }) async {
    if (input.isEmpty) {
      throw StateError('Empty image');
    }
    final out = await FlutterImageCompress.compressWithList(
      input,
      minWidth: maxEdge,
      minHeight: maxEdge,
      quality: quality,
      format: CompressFormat.jpeg,
      keepExif: false,
    );
    if (out.isEmpty) {
      // Fallback: return original if compressor cannot decode.
      return input;
    }
    return Uint8List.fromList(out);
  }
}
