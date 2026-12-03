// File: lib/screens/legal_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';

class LegalScreen extends ConsumerWidget {
  const LegalScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final colors = context.theme.colors;

    return LaniPage(
      nested: true,
      title: Text(s.tr('legal_title')),
      onBack: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/settings');
        }
      },
      child: LaniPageBody(
        child: LaniStagger(
          step: const Duration(milliseconds: 50),
          children: [
            Text(
              s.tr('privacy_policy'),
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 18,
                color: colors.primary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              s.tr('legal_privacy_body'),
              style: TextStyle(height: 1.55, color: colors.mutedForeground),
            ),
            const SizedBox(height: 24),
            Text(
              s.tr('terms_of_use'),
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 18,
                color: colors.primary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              s.tr('legal_terms_body'),
              style: TextStyle(height: 1.55, color: colors.mutedForeground),
            ),
          ],
        ),
      ),
    );
  }
}
