import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lani_design/lani_design.dart';
import 'package:lanicenter_admin/core/optimistic.dart';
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

class OrderDetailScreen extends ConsumerStatefulWidget {
  const OrderDetailScreen({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends ConsumerState<OrderDetailScreen> {
  final Map<String, dynamic> _orderOverlay = {};
  bool? _buyerActiveOverlay;
  final Set<String> _hiddenProductIds = {};

  Map<String, dynamic> _mergedOrder(Map<String, dynamic> o) {
    if (_orderOverlay.isEmpty) return o;
    return {...o, ..._orderOverlay};
  }

  bool _buyerActive(Map<String, dynamic>? buyer) {
    if (_buyerActiveOverlay != null) return _buyerActiveOverlay!;
    return buyer?['isActive'] != false;
  }

  Map<String, dynamic>? _patchForAction(String action, {String? note}) {
    switch (action) {
      case 'payment_exception':
        return {'paymentStatus': 'EXCEPTION'};
      case 'mark_return':
        return {'status': 'RETURNED'};
      case 'force_cancel':
        return {'status': 'FAILED'};
      case 'note':
        if (note == null || note.isEmpty) return null;
        return {'internalNote': note};
      default:
        return null;
    }
  }

  Future<void> _action(
    BuildContext context,
    String action, {
    String? note,
  }) async {
    final s = ref.read(stringsProvider).valueOrNull;
    final patch = _patchForAction(action, note: note);
    if (patch == null) return;

    final priorOverlay = Map<String, dynamic>.from(_orderOverlay);
    await runOptimistic(
      apply: () => setState(() => _orderOverlay.addAll(patch)),
      revert: () => setState(() {
        _orderOverlay
          ..clear()
          ..addAll(priorOverlay);
      }),
      sync: () async {
        await ref.read(platformApiProvider).orderAction(
              widget.orderId,
              action: action,
              note: note,
            );
        ref.invalidate(orderDetailProvider(widget.orderId));
        if (mounted) setState(() => _orderOverlay.clear());
        if (context.mounted) {
          ApiErrors.showMessage(context, s?.tr('toast_saved') ?? 'Saved');
        }
      },
      onError: (e) {
        if (context.mounted) ApiErrors.showSnack(context, ref, e);
      },
    );
  }

  Future<String?> _reason(
    BuildContext context, {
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

  Future<void> _noteDialog(BuildContext context) async {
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
      await _action(context, 'note', note: ctrl.text.trim());
    }
  }

  Future<void> _setBuyerActive(
    BuildContext context,
    String buyerId,
    bool currentlyActive,
    String reason,
  ) async {
    final s = ref.read(stringsProvider);
    final prior = _buyerActiveOverlay;
    final next = !currentlyActive;
    await runOptimistic(
      apply: () => setState(() => _buyerActiveOverlay = next),
      revert: () => setState(() => _buyerActiveOverlay = prior),
      sync: () async {
        await ref.read(platformApiProvider).setBuyerActive(
              buyerId,
              isActive: next,
              reason: reason,
            );
        ref.invalidate(orderDetailProvider(widget.orderId));
        if (mounted) setState(() => _buyerActiveOverlay = null);
        if (context.mounted) {
          ApiErrors.showMessage(context, s.tr('toast_saved'));
        }
      },
      onError: (e) {
        if (context.mounted) ApiErrors.showSnack(context, ref, e);
      },
    );
  }

  Future<void> _hideLineProduct(BuildContext context, String productId) async {
    final s = ref.read(stringsProvider);
    final wasHidden = _hiddenProductIds.contains(productId);
    await runOptimistic(
      apply: () => setState(() => _hiddenProductIds.add(productId)),
      revert: () => setState(() {
        if (!wasHidden) _hiddenProductIds.remove(productId);
      }),
      sync: () async {
        await ref.read(platformApiProvider).hideProduct(productId);
        if (context.mounted) {
          ApiErrors.showMessage(context, s.tr('hide_product'));
        }
      },
      onError: (e) {
        if (context.mounted) ApiErrors.showSnack(context, ref, e);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final async = ref.watch(orderDetailProvider(widget.orderId));
    final nf = NumberFormat.decimalPattern();

    return AdminPage(
      title: s.tr('order_detail'),
      nested: true,
      onBack: () => context.go('/orders'),
      onRefresh: () async => ref.invalidate(orderDetailProvider(widget.orderId)),
      child: AsyncBody(
        async: async,
        onRetry: () => ref.invalidate(orderDetailProvider(widget.orderId)),
        builder: (raw) {
          final o = _mergedOrder(raw);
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
          final buyerActive = _buyerActive(buyer);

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
                  AdminPillButton(
                    label: s.tr('add_note'),
                    onPress: () => _noteDialog(context),
                  ),
                  AdminPillButton(
                    label: s.tr('payment_exception'),
                    onPress: () => _action(context, 'payment_exception'),
                  ),
                  AdminPillButton(
                    label: s.tr('mark_return'),
                    onPress: () => _action(context, 'mark_return'),
                  ),
                  AdminDestructivePill(
                    label: s.tr('force_cancel'),
                    onPress: () => _action(context, 'force_cancel'),
                  ),
                  if (buyerId.isNotEmpty)
                    AdminPillButton(
                      label: buyerActive
                          ? s.tr('ban_buyer')
                          : s.tr('unban_buyer'),
                      onPress: () async {
                        final reason = await _reason(
                          context,
                          titleKey: buyerActive ? 'ban_buyer' : 'unban_buyer',
                          saveKey: buyerActive ? 'ban_buyer' : 'unban_buyer',
                        );
                        if (reason == null || !context.mounted) return;
                        await _setBuyerActive(
                          context,
                          buyerId,
                          buyerActive,
                          reason,
                        );
                      },
                    ),
                  if (sellerId.isNotEmpty)
                    AdminPillButton(
                      label: s.tr('block_supplier'),
                      onPress: () async {
                        final reason = await _reason(
                          context,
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
                  LaniDestructiveButton(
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
                                widget.orderId,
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
                            final productHidden =
                                _hiddenProductIds.contains(productId);
                            return LaniTgCell(
                              title:
                                  '${line['productName'] ?? line['name'] ?? line['id']}',
                              subtitle: '${s.tr('qty_prefix')} $qty',
                              trailing: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text('$price'),
                                  if (productId.isNotEmpty && !productHidden)
                                    LaniSpringTap(
                                      onTap: () => _hideLineProduct(
                                        context,
                                        productId,
                                      ),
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
                                  if (productHidden)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                        s.tr('hidden'),
                                        style: TextStyle(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                          fontSize: 13,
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
