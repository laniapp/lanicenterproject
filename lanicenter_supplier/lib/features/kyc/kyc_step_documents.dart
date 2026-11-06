import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_doc_thumb.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_fix_issues_banner.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';

class KycStepDocuments extends StatelessWidget {
  const KycStepDocuments({
    super.key,
    required this.strings,
    required this.nationalId,
    required this.governorate,
    required this.city,
    required this.district,
    required this.address,
    required this.uploadedKinds,
    required this.rejectReasons,
    required this.previews,
    required this.onScanNationalId,
    required this.onScanResidence,
    required this.onSelfie,
    required this.busy,
    this.fieldHints = const {},
  });

  final AsyncValue<AppStrings> strings;
  final TextEditingController nationalId;
  final TextEditingController governorate;
  final TextEditingController city;
  final TextEditingController district;
  final TextEditingController address;
  final Set<String> uploadedKinds;
  final Map<String, String> rejectReasons;
  final Map<String, Uint8List> previews;
  final VoidCallback? onScanNationalId;
  final VoidCallback? onScanResidence;
  final VoidCallback? onSelfie;
  final bool busy;
  final Map<String, String> fieldHints;

  @override
  Widget build(BuildContext context) {
    return LaniPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LaniPanelHeader(title: strings.tr('kyc_step_documents')),
          const SizedBox(height: 8),
          Text(
            strings.tr('kyc_assist_disclosure'),
            style: TextStyle(
              fontSize: 12,
              height: 1.35,
              color: LaniColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          LaniTextField(
            controller: nationalId,
            label: strings.tr('kyc_national_id'),
            keyboardType: TextInputType.number,
          ),
          kycFieldHint(fieldHints['nationalIdNumber']),
          const LaniFieldGap(),
          LaniPrimaryButton(
            label: strings.tr('kyc_scan_national_id'),
            onPress: busy ? null : onScanNationalId,
          ),
          const SizedBox(height: 10),
          KycDocThumbRow(
            label: strings.tr('kyc_doc_id_front'),
            done: uploadedKinds.contains('NATIONAL_ID_FRONT'),
            rejectReason: rejectReasons['NATIONAL_ID_FRONT'],
            previewBytes: previews['NATIONAL_ID_FRONT'],
            replaceLabel: strings.tr('kyc_replace_photo'),
            onCapture: busy ? null : onScanNationalId,
          ),
          KycDocThumbRow(
            label: strings.tr('kyc_doc_id_back'),
            done: uploadedKinds.contains('NATIONAL_ID_BACK'),
            rejectReason: rejectReasons['NATIONAL_ID_BACK'],
            previewBytes: previews['NATIONAL_ID_BACK'],
            replaceLabel: strings.tr('kyc_replace_photo'),
            onCapture: busy ? null : onScanNationalId,
          ),
          LaniPrimaryButton(
            label: strings.tr('kyc_residence_scan'),
            onPress: busy ? null : onScanResidence,
          ),
          const SizedBox(height: 10),
          KycDocThumbRow(
            label: strings.tr('kyc_doc_res_front'),
            done: uploadedKinds.contains('RESIDENCE_CARD_FRONT'),
            rejectReason: rejectReasons['RESIDENCE_CARD_FRONT'],
            previewBytes: previews['RESIDENCE_CARD_FRONT'],
            replaceLabel: strings.tr('kyc_replace_photo'),
            onCapture: busy ? null : onScanResidence,
          ),
          KycDocThumbRow(
            label: strings.tr('kyc_doc_res_back'),
            done: uploadedKinds.contains('RESIDENCE_CARD_BACK'),
            rejectReason: rejectReasons['RESIDENCE_CARD_BACK'],
            previewBytes: previews['RESIDENCE_CARD_BACK'],
            replaceLabel: strings.tr('kyc_replace_photo'),
            onCapture: busy ? null : onScanResidence,
          ),
          KycDocThumbRow(
            label: strings.tr('kyc_doc_selfie'),
            done: uploadedKinds.contains('SELFIE_WITH_ID'),
            rejectReason: rejectReasons['SELFIE_WITH_ID'],
            previewBytes: previews['SELFIE_WITH_ID'],
            replaceLabel: strings.tr('kyc_replace_photo'),
            onCapture: busy ? null : onSelfie,
          ),
          const LaniFieldGap(),
          LaniTextField(
            controller: governorate,
            label: strings.tr('kyc_governorate'),
          ),
          kycFieldHint(fieldHints['governorate'] ?? fieldHints['addressDetail']),
          const LaniFieldGap(),
          LaniTextField(controller: city, label: strings.tr('kyc_city')),
          kycFieldHint(fieldHints['city']),
          const LaniFieldGap(),
          LaniTextField(
            controller: district,
            label: strings.tr('kyc_district'),
          ),
          kycFieldHint(fieldHints['district']),
          const LaniFieldGap(),
          LaniTextField(
            controller: address,
            label: strings.tr('kyc_address'),
            maxLines: 3,
          ),
          kycFieldHint(fieldHints['addressDetail']),
        ],
      ),
    );
  }
}
