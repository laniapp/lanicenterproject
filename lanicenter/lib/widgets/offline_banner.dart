// File: lib/widgets/offline_banner.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/connectivity_provider.dart';

class OfflineBanner extends ConsumerWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final online = ref.watch(connectivityOnlineProvider).valueOrNull;
    if (online != false) return const SizedBox.shrink();
    final s = ref.watch(stringsProvider);
    return Material(
      color: Theme.of(context).colorScheme.error.withValues(alpha: 0.92),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              Icon(FLucideIcons.wifiOff, color: Theme.of(context).colorScheme.onPrimary, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.tr('offline_banner'),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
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
