import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:lanicenter_supplier/features/id_scan/id_ocr_parser.dart';
import 'package:lanicenter_supplier/features/id_scan/id_scan_result.dart';
import 'package:path_provider/path_provider.dart';

/// Runs on-device OCR and returns structured ID fields + compressed image.
class IdScanService {
  IdScanService({TextRecognizer? recognizer})
      : _recognizer = recognizer ??
            TextRecognizer(script: TextRecognitionScript.latin);

  final TextRecognizer _recognizer;

  Future<IdScanResult> recognizeFile(String path) async {
    final input = InputImage.fromFilePath(path);
    final recognized = await _recognizer.processImage(input);
    final parsed = IdOcrParser.parse(recognized.text);

    Uint8List? bytes;
    try {
      final compressed = await FlutterImageCompress.compressWithFile(
        path,
        quality: 85,
        minWidth: 1600,
        minHeight: 1000,
        format: CompressFormat.jpeg,
      );
      bytes = compressed != null ? Uint8List.fromList(compressed) : await File(path).readAsBytes();
    } catch (_) {
      bytes = await File(path).readAsBytes();
    }

    return parsed.copyWith(imageBytes: bytes);
  }

  Future<IdScanResult> recognizeBytes(Uint8List bytes) async {
    final dir = await getTemporaryDirectory();
    final file = File(
      '${dir.path}/id_scan_${DateTime.now().millisecondsSinceEpoch}.jpg',
    );
    await file.writeAsBytes(bytes, flush: true);
    try {
      return await recognizeFile(file.path);
    } finally {
      try {
        await file.delete();
      } catch (_) {}
    }
  }

  Future<void> dispose() => _recognizer.close();
}

/// Desktop / web: OCR packages are mobile-only — return empty with image kept.
bool get idScanOcrSupported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);
