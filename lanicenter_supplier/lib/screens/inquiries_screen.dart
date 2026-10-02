import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/widgets/async_body.dart';
import 'package:lanicenter_supplier/widgets/seller_top_bar.dart';

final _inquiriesProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final client = ref.watch(apiClientProvider);
  final r = await client.dio.get('/api/inquiries');
  final list = (r.data as Map?)?['inquiries'] as List? ?? const [];
  return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
});

/// Buyer inquiry tickets â€” reply only (no chat).
class InquiriesScreen extends ConsumerWidget {
  const InquiriesScreen({super.key});

  static String rowMessage(Map<String, dynamic> row) =>
      row['message']?.toString() ?? '';

  static Future<void> _reply(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> row,
  ) async {
    final strings = ref.read(stringsProvider);
    LaniMotion.lightHaptic();
    final ctrl = TextEditingController();
    final ok = await showAppFormSheetSave(
      context: context,
      title: Text(strings.tr('reply')),
      cancelLabel: strings.tr('cancel'),
      saveLabel: strings.tr('send'),
      maxHeightFactor: 0.48,
      body: (ctx, _) => LaniTextField(
        controller: ctrl,
        maxLines: 3,
        label: strings.tr('reply'),
      ),
    );
    if (ok != true) return;
    final reply = ctrl.text.trim();
    if (reply.isEmpty) return;
    await ref.read(apiClientProvider).dio.post(
      '/api/inquiries/${row['id']}/reply',
      data: {'reply': reply},
    );
    ref.invalidate(_inquiriesProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(_inquiriesProvider);
    return FScaffold(
      header: SellerTopBar(title: strings.tr('inquiries')),
      childPad: false,
      child: AsyncBody(
        async: async,
        onRetry: () => ref.invalidate(_inquiriesProvider),
        builder: (rows) {
          if (rows.isEmpty) {
            return EmptyState(
              messageKey: 'inquiries_empty',
              icon: FLucideIcons.inbox,
              lottie: LaniLottieAsset.document,
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 16),
            children: [
              LaniTgSection(
                children: [
                  for (var i = 0; i < rows.length; i++)
                    LaniFadeRise(
                      key: ValueKey('inquiry-${rows[i]['id'] ?? i}'),
                      delay: Duration(milliseconds: 28 * i.clamp(0, 14)),
                      child: LaniTgCell(
                        dense: true,
                        title: rowMessage(rows[i]),
                        subtitle: [
                          () {
                            final raw = '${rows[i]['status'] ?? ''}';
                            final key = switch (raw.toUpperCase()) {
                              'OPEN' || 'NEW' || 'PENDING' =>
                                'inquiry_status_open',
                              'ANSWERED' || 'REPLIED' =>
                                'inquiry_status_answered',
                              'CLOSED' || 'RESOLVED' =>
                                'inquiry_status_closed',
                              _ => '',
                            };
                            return key.isEmpty
                                ? raw
                                : strings.softMin(key, raw);
                          }(),
                          '${rows[i]['city'] ?? ''}',
                        ].where((e) => e.isNotEmpty).join(' Â· '),
                        leading: Icon(
                          FLucideIcons.mail,
                          color: LaniColors.primary,
                          size: 22,
                        ),
                        trailing: LaniDirectionalIcons.chevronForward(
                          color: LaniColors.textMuted,
                          size: 20,
                        ),
                        showDivider: i < rows.length - 1,
                        onTap: () => _reply(context, ref, rows[i]),
                      ),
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
