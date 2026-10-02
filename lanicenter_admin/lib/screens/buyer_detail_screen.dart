import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lani_design/lani_design.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/l10n/status_labels.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lanicenter_admin/widgets/async_body.dart';

final buyerDetailProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String>((ref, id) {
  return ref.watch(platformApiProvider).getBuyer(id);
});

class BuyerDetailScreen extends ConsumerWidget {
  const BuyerDetailScreen({super.key, required this.buyerId});

  final String buyerId;

  Future<void> _setActive(
    BuildContext context,
    WidgetRef ref,
    bool isActive,
  ) async {
    final s = ref.read(stringsProvider).valueOrNull;
    String? reason;
    if (!isActive) {
      final ctrl = TextEditingController();
      final ok = await showAppFormSheetSave(
        context: context,
        title: Text(s?.tr('ban_buyer') ?? 'Ban buyer'),
        cancelLabel: s?.tr('cancel') ?? 'Cancel',
        saveLabel: s?.tr('save') ?? 'Save',
        body: (ctx, _) => LaniTextField(
          controller: ctrl,
          label: s?.tr('suspend_reason') ?? 'Reason',
        ),
      );
      if (ok != true) return;
      reason = ctrl.text.trim();
    }
    try {
      await ref.read(platformApiProvider).setBuyerActive(
            buyerId,
            isActive: isActive,
            reason: reason,
          );
      ref.invalidate(buyerDetailProvider(buyerId));
      if (context.mounted) {
        ApiErrors.showMessage(context, s?.tr('toast_saved') ?? 'Saved');
      }
    } catch (e) {
      if (context.mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final async = ref.watch(buyerDetailProvider(buyerId));
    final nf = NumberFormat.decimalPattern();

    return AdminPage(
      title: s.tr('buyer_detail'),
      nested: true,
      onBack: () => context.go('/buyers'),
      onRefresh: () async => ref.invalidate(buyerDetailProvider(buyerId)),
      child: AsyncBody(
        async: async,
        onRetry: () => ref.invalidate(buyerDetailProvider(buyerId)),
        builder: (b) {
          final active = b['isActive'] != false;
          final orders = (b['recentOrders'] as List? ?? [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          return ListView(
            padding: EdgeInsets.zero,
            children: [
              LaniTgSection(
                  margin: EdgeInsets.zero,
                  children: [
                    LaniTgCell(
                      title: '${b['name'] ?? '—'}',
                      subtitle: '${b['phone'] ?? ''} · ${b['email'] ?? ''}',
                    ),
                    LaniTgCell(
                      title: s.tr('status'),
                      subtitle: active
                          ? s.tr('status_active')
                          : s.tr('status_suspended'),
                      showDivider: false,
                    ),
                  ],
                ),
              const SizedBox(height: 12),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: active
                    ? LaniDestructiveButton(
                        expand: false,
                        label: s.tr('ban_buyer'),
                        onPress: () {
                          LaniMotion.lightHaptic();
                          _setActive(context, ref, false);
                        },
                      )
                    : LaniOutlineButton(
                        expand: false,
                        label: s.tr('unban_buyer'),
                        onPress: () {
                          LaniMotion.lightHaptic();
                          _setActive(context, ref, true);
                        },
                      ),
              ),
              const SizedBox(height: 24),
              if (orders.isEmpty)
                Text(s.tr('empty'))
              else
                LaniTgSection(
                    header: s.tr('recent_orders'),
                    margin: EdgeInsets.zero,
                    children: [
                      for (var i = 0; i < orders.length; i++)
                        LaniTgCell(
                          title: () {
                            final id = '${orders[i]['id'] ?? ''}';
                            final short = id.length > 8
                                ? id.substring(0, 8)
                                : id;
                            return '${orderStatusLabel(s, '${orders[i]['status'] ?? ''}')} · #$short';
                          }(),
                          subtitle: [
                            if ('${orders[i]['paymentMethod'] ?? ''}'
                                .isNotEmpty)
                              paymentMethodLabel(
                                s,
                                '${orders[i]['paymentMethod']}',
                              ),
                            if ('${orders[i]['paymentStatus'] ?? ''}'
                                .isNotEmpty)
                              payStatusLabel(
                                s,
                                '${orders[i]['paymentStatus']}',
                              ),
                          ].where((e) => e.isNotEmpty).join(' / '),
                          trailing: Text(
                            nf.format(
                              ((orders[i]['totalIqd'] as num?)?.toDouble() ??
                                      0)
                                  .round(),
                            ),
                          ),
                          showDivider: i < orders.length - 1,
                          onTap: () {
                            LaniMotion.lightHaptic();
                            context.go('/orders/${orders[i]['id']}');
                          },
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
