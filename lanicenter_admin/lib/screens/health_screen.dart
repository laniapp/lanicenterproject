import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lanicenter_admin/widgets/async_body.dart';

final healthOpsProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) {
  return ref.watch(platformApiProvider).healthOps();
});

/// Structured health cards — not a raw JSON dump.
class HealthScreen extends ConsumerWidget {
  const HealthScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final async = ref.watch(healthOpsProvider);

    return AdminPage(
      title: s.tr('health'),
      onRefresh: () async => ref.invalidate(healthOpsProvider),
      child: AsyncBody(
        async: async,
        onRetry: () => ref.invalidate(healthOpsProvider),
        builder: (health) {
          final status = '${health['status'] ?? health['ok'] ?? '—'}';
          final job = health['settlementJob'];
          final jobAt = job is Map ? job['lastAt']?.toString() : null;
          return ListView(
            padding: const EdgeInsets.only(bottom: 16),
            children: [
              LaniTgSection(
                margin: EdgeInsets.zero,
                children: [
                  LaniTgCell(
                    leading: const Icon(
                      FLucideIcons.heart,
                      color: LaniStaff.primary,
                      size: 22,
                    ),
                    title: s.tr('health_status'),
                    subtitle: status,
                  ),
                  LaniTgCell(
                    leading: const Icon(
                      FLucideIcons.clock,
                      color: LaniStaff.primary,
                      size: 22,
                    ),
                    title: s.tr('health_settlement_job'),
                    subtitle:
                        (jobAt ?? '').isEmpty ? s.tr('never') : jobAt!,
                    showDivider: false,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              LaniTgSection(
                header: s.tr('health_details'),
                margin: EdgeInsets.zero,
                children: [
                  for (var i = 0; i < health.entries.length; i++)
                    LaniTgCell(
                      title: health.entries.elementAt(i).key,
                      subtitle: () {
                        final v = health.entries.elementAt(i).value;
                        return v is Map || v is List ? v.toString() : '$v';
                      }(),
                      showDivider: i < health.entries.length - 1,
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
