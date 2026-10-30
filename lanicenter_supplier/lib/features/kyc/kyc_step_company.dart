import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_doc_thumb.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_fix_issues_banner.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';

class KycStepCompany extends StatelessWidget {
  const KycStepCompany({
    super.key,
    required this.strings,
    required this.tradeName,
    required this.storeAddress,
    required this.lat,
    required this.lng,
    required this.uploadedKinds,
    required this.previews,
    required this.onPickPin,
    required this.onCaptureIncorporation,
    required this.onCaptureLicense,
    required this.busy,
    this.fieldHints = const {},
    this.rejectReasons = const {},
  });

  final AsyncValue<AppStrings> strings;
  final TextEditingController tradeName;
  final TextEditingController storeAddress;
  final double? lat;
  final double? lng;
  final Set<String> uploadedKinds;
  final Map<String, Uint8List> previews;
  final VoidCallback? onPickPin;
  final VoidCallback? onCaptureIncorporation;
  final VoidCallback? onCaptureLicense;
  final bool busy;
  final Map<String, String> fieldHints;
  final Map<String, String> rejectReasons;

  @override
  Widget build(BuildContext context) {
    return LaniPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LaniPanelHeader(title: strings.tr('kyc_step_company')),
          const SizedBox(height: 8),
          LaniTextField(
            controller: tradeName,
            label: strings.tr('kyc_trade_name'),
          ),
          kycFieldHint(fieldHints['tradeName']),
          const LaniFieldGap(),
          LaniTextField(
            controller: storeAddress,
            label: strings.tr('kyc_store_address'),
            maxLines: 2,
          ),
          kycFieldHint(
            fieldHints['storeAddress'] ?? fieldHints['storeLocation'],
          ),
          const LaniFieldGap(),
          LaniOutlineButton(
            label: lat == null
                ? strings.tr('kyc_pick_pin')
                : '${strings.tr('kyc_pin_set')} (${lat!.toStringAsFixed(5)}, ${lng!.toStringAsFixed(5)})',
            onPress: busy ? null : onPickPin,
          ),
          kycFieldHint(fieldHints['storeLocation']),
          const LaniFieldGap(),
          KycDocThumbRow(
            label: strings.tr('kyc_doc_incorporation'),
            done: uploadedKinds.contains('COMPANY_INCORPORATION'),
            rejectReason: rejectReasons['COMPANY_INCORPORATION'],
            previewBytes: previews['COMPANY_INCORPORATION'],
            replaceLabel: strings.tr('kyc_replace_photo'),
            onCapture: busy ? null : onCaptureIncorporation,
          ),
          KycDocThumbRow(
            label: strings.tr('kyc_doc_license'),
            done: uploadedKinds.contains('COMMERCIAL_LICENSE'),
            rejectReason: rejectReasons['COMMERCIAL_LICENSE'],
            previewBytes: previews['COMMERCIAL_LICENSE'],
            replaceLabel: strings.tr('kyc_replace_photo'),
            onCapture: busy ? null : onCaptureLicense,
          ),
        ],
      ),
    );
  }
}
