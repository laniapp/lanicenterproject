import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_models.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';

class KycFixIssuesBanner extends StatelessWidget {
  const KycFixIssuesBanner({
    super.key,
    required this.issues,
    required this.strings,
  });

  final List<KycFixIssue> issues;
  final AsyncValue<AppStrings> strings;

  @override
  Widget build(BuildContext context) {
    if (issues.isEmpty) return const SizedBox.shrink();
    return LaniPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LaniPanelHeader(title: strings.tr('kyc_fix_issues_heading')),
          const SizedBox(height: 8),
          for (final issue in issues)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    FLucideIcons.circleAlert,
                    size: 16,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _line(issue),
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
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

  String _line(KycFixIssue issue) {
    final label = strings.tr(issue.l10nKey);
    final note = (issue.note ?? '').trim();
    if (note.isEmpty) return label;
    return '$label — $note';
  }
}

Widget kycFieldHint(String? hint) {
  if (hint == null || hint.trim().isEmpty) return const SizedBox.shrink();
  return Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Text(
      hint,
      style: TextStyle(
        fontSize: 12,
        height: 1.3,
        color: LaniColors.danger,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}
