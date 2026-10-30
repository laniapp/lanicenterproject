import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';

/// Soft lock banner when signed-in buyer has not OTP-verified a phone.
class PhoneVerifyBanner extends ConsumerWidget {
  const PhoneVerifyBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    if (!auth.isAuthenticated) return const SizedBox.shrink();
    final buyer = auth.buyer;
    if (buyer == null || buyer.phoneVerified) return const SizedBox.shrink();
    final path = GoRouterState.of(context).uri.path;
    if (path.startsWith('/profile/edit')) return const SizedBox.shrink();
    final s = ref.watch(stringsProvider);
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.primary.withValues(alpha: 0.95),
      child: SafeArea(
        bottom: false,
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              Icon(FLucideIcons.smartphone, color: scheme.onPrimary, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.tr('phone_verify_banner'),
                  style: TextStyle(
                    color: scheme.onPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
              LaniSpringTap(
                onTap: () {
                  LaniMotion.lightHaptic();
                  context.push('/profile/edit');
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Text(
                    s.tr('phone_verify_cta'),
                    style: TextStyle(
                      color: scheme.onPrimary,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      decoration: TextDecoration.underline,
                      decorationColor: scheme.onPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
