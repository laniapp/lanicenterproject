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

  Future<String?> _reason(
    BuildContext context,
    WidgetRef ref, {
    required String titleKey,
    required String saveKey,
  }) async {
    final s = ref.read(stringsProvider).valueOrNull;
    final ctrl = TextEditingController();
    final reason = await showAppFormSheetValue(
      context: context,
      title: Text(s?.tr(titleKey) ?? titleKey),
      cancelLabel: s?.tr('cancel') ?? 'Cancel',
      saveLabel: s?.tr(saveKey) ?? saveKey,
      value: () => ctrl.text.trim(),
      body: (ctx, _) => LaniTextField(
        controller: ctrl,
        label: s?.tr('suspend_reason') ?? 'Reason',
      ),
    );
    if (reason == null) return null;
    if (reason.isEmpty) {
      if (context.mounted) {
        ApiErrors.showMessage(
          context,
          s?.tr('err_suspend_reason_required') ?? 'Reason required',
        );
      }
      return null;
    }
    return reason;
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
          final buyerId = '${buyer?['id'] ?? ''}';
          final sellerId = '${seller?['id'] ?? ''}';
          final buyerActive = buyer?['isActive'] != false;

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
                  if (buyerId.isNotEmpty)
                    AdminActionSlot(
                      child: LaniOutlineButton(
                        expand: false,
                        label: buyerActive
                            ? s.tr('ban_buyer')
                            : s.tr('unban_buyer'),
                        onPress: () async {
                          LaniMotion.lightHaptic();
                          final reason = await _reason(
                            context,
                            ref,
                            titleKey: buyerActive ? 'ban_buyer' : 'unban_buyer',
                            saveKey: buyerActive ? 'ban_buyer' : 'unban_buyer',
                          );
                          if (reason == null || !context.mounted) return;
                          try {
                            await ref.read(platformApiProvider).setBuyerActive(
                                  buyerId,
                                  isActive: !buyerActive,
                                  reason: reason,
                                );
                            ref.invalidate(orderDetailProvider(orderId));
                            if (context.mounted) {
                              ApiErrors.showMessage(
                                context,
                                s.tr('toast_saved'),
                              );
                            }
                          } catch (e) {
                            if (context.mounted) {
                              ApiErrors.showSnack(context, ref, e);
                            }
                          }
                        },
                      ),
                    ),
                  if (sellerId.isNotEmpty)
                    AdminActionSlot(
                      child: LaniOutlineButton(
                        expand: false,
                        label: s.tr('block_supplier'),
                        onPress: () async {
                          LaniMotion.lightHaptic();
                          final reason = await _reason(
                            context,
                            ref,
                            titleKey: 'block_supplier',
                            saveKey: 'staff_btn_suspend',
                          );
                          if (reason == null || !context.mounted) return;
                          try {
                            await ref
                                .read(platformApiProvider)
                                .setOrganizationActive(
                                  sellerId,
                                  isActive: false,
                                  reason: reason,
                                );
                            if (context.mounted) {
                              ApiErrors.showMessage(
                                context,
                                s.tr('toast_supporter_suspended'),
                              );
                            }
                          } catch (e) {
                            if (context.mounted) {
                              ApiErrors.showSnack(context, ref, e);
                            }
                          }
                        },
                      ),
                    ),
                  AdminActionSlot(
                    child: LaniDestructiveButton(
                      expand: false,
                      label: s.tr('delete_order'),
                      onPress: () async {
                        LaniMotion.lightHaptic();
                        final ok = await showLaniConfirmSheet(
                          context: context,
                          title: s.tr('delete_order'),
                          message: s.tr('delete_order_body'),
                          confirmLabel: s.tr('delete_order'),
                          cancelLabel: s.tr('cancel'),
                          destructive: true,
                        );
                        if (ok != true || !context.mounted) return;
                        try {
                          await ref.read(platformApiProvider).orderAction(
                                orderId,
                                action: 'delete',
                              );
                          if (context.mounted) context.go('/orders');
                        } catch (e) {
                          if (context.mounted) {
                            ApiErrors.showSnack(context, ref, e);
                          }
                        }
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
                        Builder(
                          builder: (context) {
                            final line = lines[i];
                            final productId =
                                '${line['productId'] ?? line['product']?['id'] ?? ''}';
                            final qty =
                                line['qty'] ?? line['quantity'] ?? 1;
                            final price = line['unitPriceIqd'] ??
                                line['unitPrice'] ??
                                line['priceIqd'] ??
                                '';
                            return LaniTgCell(
                              title:
                                  '${line['productName'] ?? line['name'] ?? line['id']}',
                              subtitle: '${s.tr('qty_prefix')} $qty',
                              trailing: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text('$price'),
                                  if (productId.isNotEmpty)
                                    LaniSpringTap(
                                      onTap: () async {
                                        LaniMotion.lightHaptic();
                                        try {
                                          await ref
                                              .read(platformApiProvider)
                                              .hideProduct(productId);
                                          if (context.mounted) {
                                            ApiErrors.showMessage(
                                              context,
                                              s.tr('hide_product'),
                                            );
                                          }
                                        } catch (e) {
                                          if (context.mounted) {
                                            ApiErrors.showSnack(
                                              context,
                                              ref,
                                              e,
                                            );
                                          }
                                        }
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Text(
                                          s.tr('hide_product'),
                                          style: const TextStyle(
                                            color: LaniStaff.primary,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              showDivider: i < lines.length - 1,
                            );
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
