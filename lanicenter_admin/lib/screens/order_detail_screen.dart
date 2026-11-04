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

final orderDetailProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String>((ref, id) {
  return ref.watch(platformApiProvider).getOrder(id);
});

class OrderDetailScreen extends ConsumerWidget {
  const OrderDetailScreen({super.key, required this.orderId});

  final String orderId;

  Future<void> _action(
    BuildContext context,
    WidgetRef ref,
    String action, {
    String? note,
  }) async {
    final s = ref.read(stringsProvider).valueOrNull;
    try {
      await ref.read(platformApiProvider).orderAction(
            orderId,
            action: action,
            note: note,
          );
      ref.invalidate(orderDetailProvider(orderId));
      if (context.mounted) {
        ApiErrors.showMessage(context, s?.tr('toast_saved') ?? 'Saved');
      }
    } catch (e) {
      if (context.mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _noteDialog(BuildContext context, WidgetRef ref) async {
    final s = ref.read(stringsProvider).valueOrNull;
    final ctrl = TextEditingController();
    final ok = await showAppFormSheetSave(
      context: context,
      title: Text(s?.tr('add_note') ?? 'Add note'),
      cancelLabel: s?.tr('cancel') ?? 'Cancel',
      saveLabel: s?.tr('save') ?? 'Save',
      body: (ctx, _) => LaniTextField(
        controller: ctrl,
        maxLines: 3,
        label: s?.tr('note') ?? 'Note',
      ),
    );
    if (ok == true && ctrl.text.trim().isNotEmpty) {
      if (!context.mounted) return;
      await _action(context, ref, 'note', note: ctrl.text.trim());
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final async = ref.watch(orderDetailProvider(orderId));
    final nf = NumberFormat.decimalPattern();

    return AdminPage(
      title: s.tr('order_detail'),
      nested: true,
      onBack: () => context.go('/orders'),
      onRefresh: () async => ref.invalidate(orderDetailProvider(orderId)),
      child: AsyncBody(
        async: async,
        onRetry: () => ref.invalidate(orderDetailProvider(orderId)),
        builder: (o) {
          final lines = (o['lines'] as List? ?? [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          final seller = o['seller'] is Map
              ? Map<String, dynamic>.from(o['seller'] as Map)
              : null;
          final buyer = o['buyer'] is Map
              ? Map<String, dynamic>.from(o['buyer'] as Map)
              : null;

          return ListView(
            padding: EdgeInsets.zero,
            children: [
              LaniTgSection(
                  margin: EdgeInsets.zero,
                  children: [
                    LaniTgCell(
                      title: '${o['customerName'] ?? '—'}',
                      subtitle: [
                        orderStatusLabel(s, '${o['status'] ?? ''}'),
                        [
                          if ('${o['paymentMethod'] ?? ''}'.isNotEmpty)
                            paymentMethodLabel(s, '${o['paymentMethod']}'),
                          if ('${o['paymentStatus'] ?? ''}'.isNotEmpty)
                            payStatusLabel(s, '${o['paymentStatus']}'),
                        ].where((e) => e.isNotEmpty).join(' / '),
                      ].where((e) => e.isNotEmpty).join(' · '),
                    ),
                    LaniTgCell(
                      title: s.tr('phone'),
                      subtitle: '${o['phone'] ?? '—'}',
                    ),
                    LaniTgCell(
                      title: s.tr('amount_iqd'),
                      subtitle: nf.format(
                        ((o['totalIqd'] as num?)?.toDouble() ?? 0).round(),
                      ),
                    ),
                    if (seller != null)
                      LaniTgCell(
                        title: s.tr('supporters'),
                        subtitle: '${seller['name'] ?? ''}',
                      ),
                    if (buyer != null)
                      LaniTgCell(
                        title: s.tr('buyers'),
                        subtitle: '${buyer['name'] ?? buyer['phone'] ?? ''}',
                      ),
                    if (o['internalNote'] != null)
                      LaniTgCell(
                        title: s.tr('note'),
                        subtitle: '${o['internalNote']}',
                        showDivider: false,
                      ),
                  ],
                ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  AdminActionSlot(
                    child: LaniOutlineButton(
                      expand: false,
                      label: s.tr('add_note'),
                      onPress: () {
                        LaniMotion.lightHaptic();
                        _noteDialog(context, ref);
                      },
                    ),
                  ),
                  AdminActionSlot(
                    child: LaniOutlineButton(
                      expand: false,
                      label: s.tr('payment_exception'),
                      onPress: () {
                        LaniMotion.lightHaptic();
                        _action(context, ref, 'payment_exception');
                      },
                    ),
                  ),
                  AdminActionSlot(
                    child: LaniOutlineButton(
                      expand: false,
                      label: s.tr('mark_return'),
                      onPress: () {
                        LaniMotion.lightHaptic();
                        _action(context, ref, 'mark_return');
                      },
                    ),
                  ),
                  AdminActionSlot(
                    child: LaniDestructiveButton(
                      expand: false,
                      label: s.tr('force_cancel'),
                      onPress: () {
                        LaniMotion.lightHaptic();
                        _action(context, ref, 'force_cancel');
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              if (lines.isEmpty)
                Text(s.tr('empty'))
              else
                LaniTgSection(
                    header: s.tr('order_lines'),
                    margin: EdgeInsets.zero,
                    children: [
                      for (var i = 0; i < lines.length; i++)
                        LaniTgCell(
                          title:
                              '${lines[i]['productName'] ?? lines[i]['name'] ?? lines[i]['id']}',
                          subtitle:
                              '${s.tr('qty_prefix')} ${lines[i]['qty'] ?? lines[i]['quantity'] ?? 1}',
                          trailing: Text(
                            '${lines[i]['unitPriceIqd'] ?? lines[i]['priceIqd'] ?? ''}',
                          ),
                          showDivider: i < lines.length - 1,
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
