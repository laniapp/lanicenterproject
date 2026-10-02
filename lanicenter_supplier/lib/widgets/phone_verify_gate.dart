import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';

/// Soft gate matching seller-web `requirePhoneVerifiedOrToast`.
/// Returns true if the user may proceed; otherwise shows a toast and optionally
/// offers to open Account.
bool ensurePhoneVerified(
  BuildContext context,
  WidgetRef ref, {
  bool offerAccount = true,
}) {
  final user = ref.read(authProvider).user;
  if (user == null) return false;
  if (user.phoneVerified) return true;

  final strings = ref.read(stringsProvider);
  final msg = strings.tr('phone_verify_required');
  final text = msg == 'phone_verify_required'
      ? 'Verify your phone in Account before this action.'
      : msg;
  showLaniToast(
    context,
    title: text,
    icon: const Icon(FLucideIcons.smartphone),
  );
  if (offerAccount) {
    // Defer navigation so toast can paint.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted) context.push('/account');
    });
  }
  return false;
}

/// Banner shown on shell/home when phone is not verified.
class PhoneVerifyBanner extends ConsumerWidget {
  const PhoneVerifyBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    if (user == null || user.phoneVerified) return const SizedBox.shrink();
    final strings = ref.watch(stringsProvider);
    final msg = strings.tr('phone_verify_banner');
    return Material(
      color: laniToneBg(LaniTone.warning),
      child: SafeArea(
        bottom: false,
        minimum: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: LaniSpringTap(
          onTap: () => context.push('/account'),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Row(
              children: [
                Icon(
                  FLucideIcons.smartphone,
                  size: 18,
                  color: laniToneFg(LaniTone.warning),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    msg == 'phone_verify_banner'
                        ? 'Verify your phone to create products and orders.'
                        : msg,
                    style: TextStyle(
                      color: laniToneFg(LaniTone.warning),
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  strings.tr('phone_verify_cta'),
                  style: TextStyle(
                    color: laniToneFg(LaniTone.warning),
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
                LaniDirectionalIcons.chevronForward(
                  size: 18,
                  color: LaniColors.warning,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
