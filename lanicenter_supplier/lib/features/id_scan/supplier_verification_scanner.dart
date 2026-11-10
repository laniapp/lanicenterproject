import 'package:flutter/material.dart';
import 'package:lanicenter_supplier/features/id_scan/id_card_scanner_screen.dart';
import 'package:lanicenter_supplier/features/id_scan/supplier_verification_bundle.dart';
import 'package:lanicenter_supplier/features/id_scan/supplier_verification_review_screen.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_ocr_service.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_selfie_capture_screen.dart';

/// CamScanner-grade KYC pack: ID front/back → guided selfie → unified review.
///
/// Returns high-res flattened images ready to attach to Add Supplier / KYC.
Future<SupplierVerificationBundle?> openSupplierVerificationScanner(
  BuildContext context, {
  IdScanCardMode mode = IdScanCardMode.nationalId,
}) async {
  final photos = await openIdCardScanner(
    context,
    mode: mode,
    skipReview: true,
    allowSkipBack: true,
    cameraOnly: true,
    strictQuality: true,
  );
  if (photos == null || !context.mounted) return null;
  if (photos.frontBytes.isEmpty) return null;

  final selfie = await openKycSelfieCapture(context);
  if (selfie == null || !context.mounted) return null;
  if (selfie.isEmpty) return null;

  final ocrHint = await KycOcrService.suggestNationalId12(photos.frontBytes);
  if (!context.mounted) return null;

  return openSupplierVerificationReview(
    context,
    mode: mode,
    initial: SupplierVerificationBundle(
      idFrontBytes: photos.frontBytes,
      idBackBytes: photos.backBytes,
      selfieBytes: selfie,
      ocrNationalIdHint: ocrHint,
      captureSource: 'camera',
      clientQuality: 'ok',
    ),
  );
}
