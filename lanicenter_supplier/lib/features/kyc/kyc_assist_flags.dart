import 'package:shared_preferences/shared_preferences.dart';

/// Compile-time defaults + SharedPreferences kill switches for ML assists.
///
/// Capture / CamScanner path always works when OCR or face gate is off.
class KycAssistFlags {
  static const bool ocrEnabledDefault = true;
  static const bool faceGateEnabledDefault = true;

  static const _ocrKey = 'kyc_assist_ocr';
  static const _faceKey = 'kyc_assist_face';

  static Future<bool> ocrEnabled() async {
    if (!ocrEnabledDefault) return false;
    final p = await SharedPreferences.getInstance();
    return p.getBool(_ocrKey) ?? true;
  }

  static Future<bool> faceGateEnabled() async {
    if (!faceGateEnabledDefault) return false;
    final p = await SharedPreferences.getInstance();
    return p.getBool(_faceKey) ?? true;
  }

  /// Ops / hotfix: disable without rebuilding CamScanner.
  static Future<void> setOcrEnabled(bool on) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_ocrKey, on);
  }

  static Future<void> setFaceGateEnabled(bool on) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_faceKey, on);
  }
}
