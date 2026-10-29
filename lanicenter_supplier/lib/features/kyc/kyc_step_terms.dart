import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';

class KycStepTerms extends StatelessWidget {
  const KycStepTerms({
    super.key,
    required this.strings,
    required this.termsVersion,
    required this.docsOk,
    required this.liabilityOk,
    required this.onDocsOk,
    required this.onLiabilityOk,
    required this.busy,
  });

  final AsyncValue<AppStrings> strings;
  final String termsVersion;
  final bool docsOk;
  final bool liabilityOk;
  final ValueChanged<bool> onDocsOk;
  final ValueChanged<bool> onLiabilityOk;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return LaniPanel(
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LaniPanelHeader(title: strings.tr('kyc_step_terms')),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: LaniStatusBadge(
                label: '${strings.tr('kyc_terms_version')}: $termsVersion',
                tone: LaniTone.primary,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              constraints: const BoxConstraints(maxHeight: 220),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(color: LaniColors.border),
                borderRadius: BorderRadius.circular(12),
              ),
              child: SingleChildScrollView(
                child: Text(
                  strings.tr('kyc_terms_body'),
                  style: TextStyle(
                    color: LaniColors.textSecondary,
                    height: 1.45,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              strings.tr('kyc_record_notice'),
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                color: LaniColors.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              strings.tr('kyc_selfie_trust'),
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                color: LaniColors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            CheckboxListTile(
              value: docsOk,
              onChanged: busy ? null : (v) => onDocsOk(v ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: Text(
                strings.tr('kyc_check_docs'),
                style: const TextStyle(fontSize: 13, height: 1.35),
              ),
            ),
            CheckboxListTile(
              value: liabilityOk,
              onChanged: busy ? null : (v) => onLiabilityOk(v ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: Text(
                strings.tr('kyc_check_liability'),
                style: const TextStyle(fontSize: 13, height: 1.35),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
