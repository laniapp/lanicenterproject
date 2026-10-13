import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';
import 'app_paths.dart';

/// Compresses / resizes product photos for phone + PC (same folder layout).
class ImageOptimizer {
  ImageOptimizer._();

  /// Longest side after resize.
  static const int maxDimension = 1280;

  /// JPEG quality (0–100).
  static const int jpegQuality = 75;

  /// Max output size hint; if larger, quality is stepped down.
  static const int maxBytes = 450 * 1024;

  /// Optimize [sourcePath] into `product_images/` and return the **basename**
  /// stored in the DB (portable across phone and PC).
  static Future<String?> optimizeToProductImages(String sourcePath) async {
    final source = File(sourcePath);
    if (!await source.exists()) return null;

    try {
      final bytes = await source.readAsBytes();
      return await optimizeBytesToProductImages(
        bytes,
        debugLabel: p.basename(sourcePath),
        fallbackSource: source,
      );
    } catch (e) {
      debugPrint('ImageOptimizer failed: $e');
      return _copyFallback(File(sourcePath));
    }
  }

  /// Same as [optimizeToProductImages] but from in-memory bytes (Android SAF).
  static Future<String?> optimizeBytesToProductImages(
    List<int> bytes, {
    String? debugLabel,
    File? fallbackSource,
  }) async {
    try {
      final input = Uint8List.fromList(bytes);
      final optimized = await compute(_optimizeIsolate, input);
      if (optimized == null || optimized.isEmpty) {
        if (fallbackSource != null) return await _copyFallback(fallbackSource);
        return await _writeRawJpeg(input);
      }

      final dir = await AppPaths.productImagesDir();
      final name = 'img_${const Uuid().v4().replaceAll('-', '')}.jpg';
      final dest = File(p.join(dir, name));
      await dest.writeAsBytes(optimized, flush: true);
      debugPrint(
        'ImageOptimizer: ${debugLabel ?? 'bytes'} '
        '${input.length}→${optimized.length} bytes → $name',
      );
      return name;
    } catch (e) {
      debugPrint('ImageOptimizer bytes failed: $e');
      if (fallbackSource != null) return await _copyFallback(fallbackSource);
      return null;
    }
  }

  static Future<String?> _writeRawJpeg(Uint8List bytes) async {
    try {
      final dir = await AppPaths.productImagesDir();
      final name = 'img_${const Uuid().v4().replaceAll('-', '')}.jpg';
      await File(p.join(dir, name)).writeAsBytes(bytes, flush: true);
      return name;
    } catch (e) {
      debugPrint('ImageOptimizer raw write failed: $e');
      return null;
    }
  }

  static Future<String?> _copyFallback(File source) async {
    try {
      final dir = await AppPaths.productImagesDir();
      final name = 'img_${const Uuid().v4().replaceAll('-', '')}.jpg';
      final dest = p.join(dir, name);
      await source.copy(dest);
      return name;
    } catch (e) {
      debugPrint('ImageOptimizer fallback copy failed: $e');
      return null;
    }
  }
}

Uint8List? _optimizeIsolate(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;

  img.Image framed = decoded;
  if (decoded.width > ImageOptimizer.maxDimension ||
      decoded.height > ImageOptimizer.maxDimension) {
    framed = img.copyResize(
      decoded,
      width: decoded.width >= decoded.height ? ImageOptimizer.maxDimension : null,
      height: decoded.height > decoded.width ? ImageOptimizer.maxDimension : null,
      interpolation: img.Interpolation.average,
    );
  }

  var quality = ImageOptimizer.jpegQuality;
  Uint8List encoded = Uint8List.fromList(img.encodeJpg(framed, quality: quality));
  while (encoded.lengthInBytes > ImageOptimizer.maxBytes && quality > 45) {
    quality -= 10;
    encoded = Uint8List.fromList(img.encodeJpg(framed, quality: quality));
  }
  return encoded;
}
