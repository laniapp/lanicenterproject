import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_assist_flags.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_telemetry.dart';

enum KycFaceGateFail { none, noFace, multiFace, tooSmall, unavailable }

class KycFaceGateResult {
  const KycFaceGateResult.ok() : fail = KycFaceGateFail.none;
  const KycFaceGateResult.fail(this.fail);
  final KycFaceGateFail fail;
  bool get passed => fail == KycFaceGateFail.none;

  String get messageKey {
    switch (fail) {
      case KycFaceGateFail.noFace:
        return 'kyc_face_no_face';
      case KycFaceGateFail.multiFace:
        return 'kyc_face_multi';
      case KycFaceGateFail.tooSmall:
        return 'kyc_face_too_small';
      case KycFaceGateFail.unavailable:
        return 'kyc_face_unavailable';
      case KycFaceGateFail.none:
        return '';
    }
  }
}

/// Post-capture face presence gate (not biometric match / liveness).
class KycFaceGate {
  KycFaceGate._();

  static Future<KycFaceGateResult> assessSelfie(Uint8List jpegBytes) async {
    if (!await KycAssistFlags.faceGateEnabled()) {
      return const KycFaceGateResult.ok();
    }
    if (kIsWeb) {
      return const KycFaceGateResult.fail(KycFaceGateFail.unavailable);
    }
    if (jpegBytes.isEmpty) {
      return const KycFaceGateResult.fail(KycFaceGateFail.noFace);
    }

    FaceDetector? detector;
    Directory? tmpDir;
    try {
      detector = FaceDetector(
        options: FaceDetectorOptions(
          performanceMode: FaceDetectorMode.accurate,
          enableClassification: true,
          minFaceSize: 0.15,
        ),
      );
      tmpDir = await Directory.systemTemp.createTemp('kyc_face_');
      final file = File('${tmpDir.path}/selfie.jpg');
      await file.writeAsBytes(jpegBytes, flush: true);
      final faces = await detector.processImage(
        InputImage.fromFilePath(file.path),
      );

      if (faces.isEmpty) {
        kycLog('kyc_face_fail', extras: {'reason': 'no_face'});
        return const KycFaceGateResult.fail(KycFaceGateFail.noFace);
      }
      if (faces.length > 1) {
        kycLog('kyc_face_fail', extras: {'reason': 'multi'});
        return const KycFaceGateResult.fail(KycFaceGateFail.multiFace);
      }
      final face = faces.first;
      final box = face.boundingBox;
      final area = box.width * box.height;
      // Relative size unknown without image dims; use absolute px floor.
      if (area < 80 * 80) {
        kycLog('kyc_face_fail', extras: {'reason': 'small'});
        return const KycFaceGateResult.fail(KycFaceGateFail.tooSmall);
      }
      final eyesOpen = math.min(
        face.leftEyeOpenProbability ?? 1.0,
        face.rightEyeOpenProbability ?? 1.0,
      );
      if (eyesOpen < 0.2) {
        kycLog('kyc_face_fail', extras: {'reason': 'eyes'});
        return const KycFaceGateResult.fail(KycFaceGateFail.noFace);
      }
      kycLog('kyc_face_ok');
      return const KycFaceGateResult.ok();
    } catch (e) {
      kycLog('kyc_face_fail', extras: {'err': e.runtimeType.toString()});
      return const KycFaceGateResult.fail(KycFaceGateFail.unavailable);
    } finally {
      await detector?.close();
      try {
        if (tmpDir != null && await tmpDir.exists()) {
          await tmpDir.delete(recursive: true);
        }
      } catch (_) {}
    }
  }
}
