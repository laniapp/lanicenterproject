import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_models.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';

/// Full-status layouts for pending / rejected / suspended / approved.
class KycStatusHub extends StatelessWidget {
  const KycStatusHub({
    super.key,
    required this.snap,
    required this.strings,
    this.compact = false,
    this.onFix,
  });

  final SellerKycSnapshot snap;
  final AsyncValue<AppStrings> strings;
  final bool compact;
  final VoidCallback? onFix;

  @override
  Widget build(BuildContext context) {
    final status = snap.verificationStatus;
    if (status == 'APPROVED') {
      return LaniPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LaniStatusBadge(
              label: strings.tr('kyc_status_approved'),
              tone: LaniTone.success,
            ),
            const SizedBox(height: 10),
            Text(
              strings.tr('kyc_approved_title'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
            ),
          ],
        ),
      );
    }

    final isPending = status == 'PENDING_REVIEW';
    final isRejected = status == 'REJECTED';
    final isSuspended = status == 'SUSPENDED';

    final titleKey = isPending
        ? 'kyc_pending_title'
        : isRejected
            ? 'kyc_rejected_title'
            : isSuspended
                ? 'kyc_suspended_title'
                : 'kyc_status_title';
    final bodyKey = isPending
        ? 'kyc_pending_body'
        : isRejected
            ? 'kyc_status_body'
            : isSuspended
                ? 'kyc_contact_support'
                : 'kyc_status_body';
    final tone = isPending
        ? LaniTone.warning
        : (isRejected || isSuspended)
            ? LaniTone.danger
            : LaniTone.primary;

    return LaniPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LaniStatusBadge(
            label: _badge(status),
            tone: tone,
          ),
          const SizedBox(height: 12),
          Text(
            strings.tr(titleKey),
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
          ),
          const SizedBox(height: 8),
          Text(
            strings.tr(bodyKey),
            style: TextStyle(
              color: LaniColors.textSecondary,
              height: 1.4,
              fontSize: 13,
            ),
          ),
          if ((snap.rejectionReason ?? '').isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              snap.rejectionReason!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                height: 1.35,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (snap.hasFixIssues) ...[
            const SizedBox(height: 12),
            Text(
              strings.tr('kyc_fix_issues_heading'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            const SizedBox(height: 8),
            for (final issue in snap.fixIssues)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  _issueLine(issue),
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.35,
                    color: LaniColors.textSecondary,
                  ),
                ),
              ),
          ] else if (isRejected && snap.rejectedDocs.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final d in snap.rejectedDocs)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '• ${d.kind}${d.rejectReason != null ? ': ${d.rejectReason}' : ''}',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.3,
                    color: LaniColors.textSecondary,
                  ),
                ),
              ),
          ],
          if (!compact) ...[
            const SizedBox(height: 16),
            if (isRejected || (snap.verificationStatus == 'DRAFT' && snap.hasFixIssues))
              LaniPrimaryButton(
                label: strings.tr('kyc_fix_cta'),
                onPress: onFix,
              )
            else if (isPending || isSuspended)
              LaniOutlineButton(
                label: strings.tr('kyc_back_dashboard'),
                onPress: () => context.go('/'),
              )
            else
              LaniPrimaryButton(
                label: strings.tr('kyc_continue'),
                onPress: onFix,
              ),
          ],
        ],
      ),
    );
  }

  String _issueLine(KycFixIssue issue) {
    final label = strings.tr(issue.l10nKey);
    final note = (issue.note ?? '').trim();
    if (note.isEmpty) return '• $label';
    return '• $label — $note';
  }

  String _badge(String status) {
    switch (status) {
      case 'PENDING_REVIEW':
        return strings.tr('kyc_status_pending');
      case 'REJECTED':
        return strings.tr('kyc_status_rejected');
      case 'SUSPENDED':
        return strings.tr('kyc_status_suspended');
      case 'APPROVED':
        return strings.tr('kyc_status_approved');
      default:
        return strings.tr('kyc_status_draft');
    }
  }
}
