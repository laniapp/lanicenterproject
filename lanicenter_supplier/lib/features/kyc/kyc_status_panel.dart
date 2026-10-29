import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_models.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_providers.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';

/// Dashboard / products gate for KYC verification state.
class KycStatusPanel extends ConsumerWidget {
  const KycStatusPanel({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(sellerKycProvider);
    return async.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (snap) {
        if (snap.isApproved) return const SizedBox.shrink();
        return LaniPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LaniPanelHeader(title: strings.tr('kyc_status_title')),
              const SizedBox(height: 8),
              LaniStatusBadge(
                label: _statusLabel(strings, snap),
                tone: _tone(snap),
              ),
              if ((snap.rejectionReason ?? '').isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  snap.rejectionReason!,
                  style: TextStyle(
                    color: LaniColors.textSecondary,
                    height: 1.35,
                    fontSize: 13,
                  ),
                ),
              ],
              if (!compact) ...[
                const SizedBox(height: 10),
                Text(
                  strings.tr('kyc_status_body'),
                  style: TextStyle(
                    color: LaniColors.textSecondary,
                    height: 1.35,
                    fontSize: 13,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              LaniPrimaryButton(
                label: snap.needsOnboarding
                    ? strings.tr('kyc_continue')
                    : strings.tr('kyc_view_status'),
                onPress: () => context.push('/kyc'),
              ),
            ],
          ),
        );
      },
    );
  }

  static String _statusLabel(dynamic strings, SellerKycSnapshot snap) {
    switch (snap.verificationStatus) {
      case 'PENDING_REVIEW':
        return strings.tr('kyc_status_pending') as String;
      case 'REJECTED':
        return strings.tr('kyc_status_rejected') as String;
      case 'SUSPENDED':
        return strings.tr('kyc_status_suspended') as String;
      case 'APPROVED':
        return strings.tr('kyc_status_approved') as String;
      default:
        return strings.tr('kyc_status_draft') as String;
    }
  }

  static LaniTone _tone(SellerKycSnapshot snap) {
    switch (snap.verificationStatus) {
      case 'APPROVED':
        return LaniTone.success;
      case 'PENDING_REVIEW':
        return LaniTone.warning;
      case 'REJECTED':
      case 'SUSPENDED':
        return LaniTone.danger;
      default:
        return LaniTone.primary;
    }
  }
}
