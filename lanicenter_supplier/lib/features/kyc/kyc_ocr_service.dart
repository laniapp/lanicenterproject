import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_assist_flags.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_telemetry.dart';

/// On-device national ID digit assist. Suggest only — never sole authority.
class KycOcrService {
  KycOcrService._();

  /// Returns a 12-digit hint when confident, else null.
  static Future<String?> suggestNationalId12(Uint8List jpegBytes) async {
    if (kIsWeb) return null;
    if (!await KycAssistFlags.ocrEnabled()) return null;
    if (jpegBytes.isEmpty) return null;

    TextRecognizer? recognizer;
    Directory? tmpDir;
    try {
      recognizer = TextRecognizer(script: TextRecognitionScript.latin);
      tmpDir = await Directory.systemTemp.createTemp('kyc_ocr_');
      final file = File('${tmpDir.path}/id.jpg');
      await file.writeAsBytes(jpegBytes, flush: true);

      final text = await recognizer.processImage(
        InputImage.fromFilePath(file.path),
      );
      final hint = extractNationalId12(text.text);
      if (hint != null) {
        kycLog('kyc_ocr_hit', extras: {'len': '${hint.length}'});
      } else {
        kycLog('kyc_ocr_miss');
      }
      return hint;
    } catch (e) {
      kycLog('kyc_ocr_fail', extras: {'err': e.runtimeType.toString()});
      return null;
    } finally {
      await recognizer?.close();
      try {
        if (tmpDir != null && await tmpDir.exists()) {
          await tmpDir.delete(recursive: true);
        }
      } catch (_) {}
    }
  }

  /// Exposed for unit tests.
  static String? extractNationalId12(String raw) {
    final mapped = StringBuffer();
    for (final r in raw.runes) {
      if (r >= 0x0660 && r <= 0x0669) {
        mapped.writeCharCode(0x30 + (r - 0x0660));
      } else if (r >= 0x06F0 && r <= 0x06F9) {
        mapped.writeCharCode(0x30 + (r - 0x06F0));
      } else {
        mapped.writeCharCode(r);
      }
    }
    final digitsOnly = mapped.toString().replaceAll(RegExp(r'\D'), ' ');
    final match = RegExp(r'\d{12}').firstMatch(digitsOnly.replaceAll(' ', ''));
    if (match != null) return match.group(0);
    final compact = digitsOnly.replaceAll(RegExp(r'\s+'), '');
    if (compact.length >= 12) return compact.substring(0, 12);
    return null;
  }
}
