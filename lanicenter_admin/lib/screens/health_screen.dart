import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/l10n/status_labels.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lanicenter_admin/widgets/async_body.dart';

final healthOpsProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) {
  return ref.watch(platformApiProvider).healthOps();
});

/// Structured health cards — not a raw JSON dump.
String _healthValue(AsyncValue<AppStrings> s, Object? value) {
  if (value is Map) {
    final bits = <String>[
      if (value['lastAt'] != null) '${value['lastAt']}',
      if (value['scanned'] != null)
        '${s.tr('health_scanned')}: ${value['scanned']}',
      if (value['released'] != null)
        '${s.tr('health_released')}: ${value['released']}',
      if (value['errors'] != null) '${s.tr('health_errors')}: ${value['errors']}',
      if (value['configured'] != null)
        value['configured'] == true
            ? s.tr('health_configured')
            : s.tr('health_not_configured'),
    ];
    if (bits.isNotEmpty) return bits.join(' · ');
  }
  return '$value';
}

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
          final status = healthValueLabel(
            s,
            '${health['status'] ?? health['ok'] ?? '—'}',
          );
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
                      title: healthFieldLabel(
                        s,
                        health.entries.elementAt(i).key,
                      ),
                      subtitle: _healthValue(
                        s,
                        health.entries.elementAt(i).value,
                      ),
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
