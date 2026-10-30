import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_fix_issues_banner.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';

class KycStepIdentity extends StatelessWidget {
  const KycStepIdentity({
    super.key,
    required this.strings,
    required this.accountType,
    required this.onAccountType,
    required this.legalName,
    required this.dob,
    required this.phone,
    required this.walletRail,
    required this.onWalletRail,
    required this.walletNumber,
    required this.onPickDob,
    this.fieldHints = const {},
    this.onUpdateAccountPhone,
  });

  final AsyncValue<AppStrings> strings;
  final String accountType;
  final ValueChanged<String> onAccountType;
  final TextEditingController legalName;
  final TextEditingController dob;
  final TextEditingController phone;
  final String walletRail;
  final ValueChanged<String> onWalletRail;
  final TextEditingController walletNumber;
  final VoidCallback onPickDob;
  final Map<String, String> fieldHints;
  final VoidCallback? onUpdateAccountPhone;

  @override
  Widget build(BuildContext context) {
    return LaniPanel(
      // FilterChip / taps need a Material ancestor (Forui panel alone is not enough).
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LaniPanelHeader(title: strings.tr('kyc_step_identity')),
            const SizedBox(height: 8),
            Text(
              strings.tr('kyc_account_type'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                LaniFilterChip(
                  label: strings.tr('kyc_type_individual'),
                  selected: accountType == 'INDIVIDUAL',
                  onSelected: (_) => onAccountType('INDIVIDUAL'),
                ),
                LaniFilterChip(
                  label: strings.tr('kyc_type_company'),
                  selected: accountType == 'COMPANY',
                  onSelected: (_) => onAccountType('COMPANY'),
                ),
              ],
            ),
            const LaniFieldGap(),
            LaniTextField(
              controller: legalName,
              label: strings.tr('kyc_legal_name'),
            ),
            kycFieldHint(fieldHints['legalFullName']),
            const LaniFieldGap(),
            LaniSpringTap(
              onTap: onPickDob,
              child: IgnorePointer(
                child: LaniTextField(
                  controller: dob,
                  label: strings.tr('kyc_dob'),
                  hint: strings.tr('kyc_dob_pick'),
                ),
              ),
            ),
            kycFieldHint(fieldHints['dateOfBirth']),
            const LaniFieldGap(),
            // Phone is locked to verified account number — when flagged, tap opens editor.
            if (onUpdateAccountPhone != null)
              LaniSpringTap(
                onTap: onUpdateAccountPhone,
                child: IgnorePointer(
                  child: LaniTextField(
                    controller: phone,
                    label: strings.tr('kyc_phone'),
                    enabled: false,
                    keyboardType: TextInputType.phone,
                    suffix: Icon(
                      FLucideIcons.pencil,
                      size: 18,
                      color: LaniColors.primary,
                    ),
                  ),
                ),
              )
            else
              LaniTextField(
                controller: phone,
                label: strings.tr('kyc_phone'),
                enabled: false,
                keyboardType: TextInputType.phone,
              ),
            const SizedBox(height: 6),
            Text(
              strings.tr(
                onUpdateAccountPhone != null
                    ? 'kyc_phone_tap_to_change'
                    : 'kyc_phone_locked',
              ),
              style: TextStyle(
                fontSize: 12,
                color: onUpdateAccountPhone != null
                    ? LaniColors.danger
                    : LaniColors.textSecondary,
              ),
            ),
            kycFieldHint(fieldHints['phoneE164']),
            if (onUpdateAccountPhone != null) ...[
              const SizedBox(height: 10),
              LaniPrimaryButton(
                label: strings.tr('kyc_update_account_phone'),
                onPress: onUpdateAccountPhone,
              ),
            ],
            const LaniFieldGap(),
            Text(
              strings.tr('kyc_wallet_rail'),
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final r in const ['FIB', 'FASTPAY', 'ZAINCASH'])
                  LaniFilterChip(
                    label: r,
                    selected: walletRail == r,
                    onSelected: (_) => onWalletRail(r),
                  ),
              ],
            ),
            kycFieldHint(fieldHints['walletRail'] ?? fieldHints['walletNumber']),
            const LaniFieldGap(),
            LaniTextField(
              controller: walletNumber,
              label: strings.tr('kyc_wallet_number'),
              keyboardType: TextInputType.phone,
            ),
            kycFieldHint(fieldHints['walletNumber']),
          ],
        ),
      ),
    );
  }
}
