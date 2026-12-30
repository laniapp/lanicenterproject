// File: lib/screens/not_found_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/widgets/state_views.dart';

class NotFoundScreen extends ConsumerWidget {
  const NotFoundScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    return LaniPage(
      nested: true,
      title: Text(s.tr('page_not_found_title')),
      onBack: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/');
        }
      },
      child: LaniFadeRise(
        child: EmptyState(
          message: '${s.tr('page_not_found_title')}\n${s.tr('page_not_found_body')}',
          icon: FLucideIcons.unlink,
          lottie: LaniLottieAsset.emptySearch,
          actionLabel: s.tr('go_home'),
          onAction: () => context.go('/'),
        ),
      ),
    );
  }
}
