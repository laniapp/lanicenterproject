import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_providers.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_status_hub.dart';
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
        return KycStatusHub(
          snap: snap,
          strings: strings,
          compact: compact,
          onFix: () {
            final openFix = snap.verificationStatus == 'REJECTED' ||
                (snap.verificationStatus == 'DRAFT' && snap.hasFixIssues);
            context.push(openFix ? '/kyc?fix=1' : '/kyc');
          },
        );
      },
    );
  }
}
