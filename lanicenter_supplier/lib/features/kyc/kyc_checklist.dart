import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';

class KycChecklist extends StatelessWidget {
  const KycChecklist({super.key, required this.missingKeys, this.strings});

  /// l10n keys for still-needed items.
  final List<String> missingKeys;
  final AsyncValue<AppStrings>? strings;

  @override
  Widget build(BuildContext context) {
    if (missingKeys.isEmpty || strings == null) return const SizedBox.shrink();
    final s = strings!;
    return LaniPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LaniPanelHeader(title: s.tr('kyc_checklist_title')),
          const SizedBox(height: 8),
          for (final key in missingKeys)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Icon(
                    FLucideIcons.circleAlert,
                    size: 16,
                    color: LaniColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.tr(key),
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.3,
                        color: LaniColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Compute missing l10n keys from wizard local state.
List<String> kycMissingKeys({
  required String accountType,
  required String legalName,
  required String dob,
  required String phone,
  required String nationalId,
  required Set<String> uploadedKinds,
  required String governorate,
  required String city,
  required String address,
  required String tradeName,
  required String storeAddress,
  required double? lat,
  required double? lng,
  required bool docsOk,
  required bool liabilityOk,
  required int step,
  required bool isLastStep,
  bool phoneFixPending = false,
}) {
  final missing = <String>[];
  if (legalName.trim().length < 5) missing.add('kyc_missing_legal_name');
  if (dob.trim().isEmpty) missing.add('kyc_missing_dob');
  if (phone.trim().length < 10) missing.add('kyc_missing_phone');
  if (phoneFixPending) missing.add('kyc_missing_phone_update');
  if (step >= 1) {
    if (!RegExp(r'^\d{12}$').hasMatch(nationalId.trim())) {
      missing.add('kyc_missing_national_id');
    }
    if (!uploadedKinds.contains('NATIONAL_ID_FRONT')) {
      missing.add('kyc_missing_id_front');
    }
    if (!uploadedKinds.contains('NATIONAL_ID_BACK')) {
      missing.add('kyc_missing_id_back');
    }
    if (!uploadedKinds.contains('RESIDENCE_CARD_FRONT')) {
      missing.add('kyc_missing_res_front');
    }
    if (!uploadedKinds.contains('RESIDENCE_CARD_BACK')) {
      missing.add('kyc_missing_res_back');
    }
    if (!uploadedKinds.contains('SELFIE_WITH_ID')) {
      missing.add('kyc_missing_selfie');
    }
    if (governorate.trim().isEmpty ||
        city.trim().isEmpty ||
        address.trim().isEmpty) {
      missing.add('kyc_missing_address');
    }
  }
  if (accountType == 'COMPANY' && step >= 2) {
    if (tradeName.trim().isEmpty) missing.add('kyc_missing_trade');
    if (storeAddress.trim().isEmpty) missing.add('kyc_missing_store');
    if (lat == null || lng == null) missing.add('kyc_missing_pin');
    if (!uploadedKinds.contains('COMPANY_INCORPORATION') &&
        !uploadedKinds.contains('COMMERCIAL_LICENSE')) {
      missing.add('kyc_missing_company_doc');
    }
  }
  if (isLastStep && (!docsOk || !liabilityOk)) {
    missing.add('kyc_missing_terms');
  }
  return missing;
}
