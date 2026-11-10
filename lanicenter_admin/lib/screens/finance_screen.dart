import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lani_design/lani_design.dart';
import 'package:lanicenter_admin/core/optimistic.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/l10n/status_labels.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/widgets/admin_desk_table.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lanicenter_admin/widgets/async_body.dart';

final financeSummaryProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final data = await ref.watch(platformApiProvider).financeSummary();
  return Map<String, dynamic>.from(data['summary'] as Map? ?? data);
});

final settlementsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  return ref.watch(platformApiProvider).listSettlements(status: 'OPEN');
});

final payoutsListProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  return ref.watch(platformApiProvider).listPayouts();
});

final ledgerListProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  return ref.watch(platformApiProvider).listLedger(pageSize: 40);
});

Future<void> _createPayoutFromFinance(
  BuildContext context,
  WidgetRef ref,
) async {
  final s = ref.read(stringsProvider).valueOrNull;
  final sellerCtrl = TextEditingController();
  final amountCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  final ok = await showLaniSheet<bool>(
    context: context,
    title: s?.tr('create_payout') ?? 'Create payout',
    expandBody: false,
    mainAxisMaxRatio: 0.5,
    builder: (ctx) {
      final bottom = laniSheetBottomInset(ctx, breath: 8);
      return Padding(
        padding: EdgeInsets.fromLTRB(16, 4, 16, bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LaniTextField(
              controller: sellerCtrl,
              label: s?.tr('seller_id') ?? 'Seller ID',
            ),
            const SizedBox(height: 8),
            LaniTextField(
              controller: amountCtrl,
              keyboardType: TextInputType.number,
              label: s?.tr('amount_iqd') ?? 'Amount IQD',
            ),
            const SizedBox(height: 8),
            LaniTextField(
              controller: noteCtrl,
              label: s?.tr('note') ?? 'Note',
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: AdminPillButton(
                    label: s?.tr('cancel') ?? 'Cancel',
                    onPress: () => Navigator.pop(ctx, false),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AdminPillButton(
                    filled: true,
                    label: s?.tr('save') ?? 'Save',
                    onPress: () => Navigator.pop(ctx, true),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
  if (ok != true) {
    sellerCtrl.dispose();
    amountCtrl.dispose();
    noteCtrl.dispose();
    return;
  }
  final sellerId = sellerCtrl.text.trim();
  final amount = int.tryParse(amountCtrl.text.trim()) ?? 0;
  final noteRaw = noteCtrl.text.trim();
  sellerCtrl.dispose();
  amountCtrl.dispose();
  noteCtrl.dispose();
  if (sellerId.isEmpty || amount <= 0) return;
  try {
    await ref.read(platformApiProvider).createPayout(
          sellerId: sellerId,
          amountIqd: amount,
          note: noteRaw.isEmpty ? null : noteRaw,
        );
    ref.invalidate(payoutsListProvider);
    ref.invalidate(financeSummaryProvider);
    if (context.mounted) {
      ApiErrors.showMessage(context, s?.tr('toast_saved') ?? 'Saved');
    }
  } catch (e) {
    if (context.mounted) ApiErrors.showSnack(context, ref, e);
  }
}

class FinanceScreen extends ConsumerStatefulWidget {
  const FinanceScreen({super.key});

  @override
  ConsumerState<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends ConsumerState<FinanceScreen> {
  final Set<String> _hiddenPayoutIds = {};
  final Set<String> _releasedSettlementIds = {};

  List<Map<String, dynamic>> _settlementsWithoutOverlay(
    List<Map<String, dynamic>> items,
  ) {
    if (_releasedSettlementIds.isEmpty) return items;
    return items
        .where((e) => !_releasedSettlementIds.contains('${e['id']}'))
        .toList();
  }

  List<String> _releasableSettlementIds(List<Map<String, dynamic>> items) {
    return _settlementsWithoutOverlay(items)
        .where((e) => e['status'] == 'RELEASABLE')
        .map((e) => '${e['id']}')
        .toList();
  }

  Future<void> _markPayoutPaid(BuildContext context, String payoutId) async {
    final s = ref.read(stringsProvider).valueOrNull;
    final wasHidden = _hiddenPayoutIds.contains(payoutId);
    await runOptimistic(
      apply: () => setState(() => _hiddenPayoutIds.add(payoutId)),
      revert: () => setState(() {
        if (!wasHidden) _hiddenPayoutIds.remove(payoutId);
      }),
      sync: () async {
        await ref.read(platformApiProvider).markPayoutPaid(payoutId);
        ref.invalidate(payoutsListProvider);
        ref.invalidate(financeSummaryProvider);
        if (mounted) setState(() => _hiddenPayoutIds.remove(payoutId));
        if (context.mounted) {
          ApiErrors.showMessage(context, s?.tr('toast_saved') ?? 'Saved');
        }
      },
      onError: (e) {
        if (context.mounted) ApiErrors.showSnack(context, ref, e);
      },
    );
  }

  Future<void> _bulkReleaseSettlements(
    BuildContext context,
    List<String> ids,
  ) async {
    final s = ref.read(stringsProvider).valueOrNull;
    final priorReleased = Set<String>.from(_releasedSettlementIds);
    await runOptimistic(
      apply: () => setState(() => _releasedSettlementIds.addAll(ids)),
      revert: () => setState(() {
        _releasedSettlementIds
          ..clear()
          ..addAll(priorReleased);
      }),
      sync: () async {
        final res =
            await ref.read(platformApiProvider).bulkReleaseSettlements(ids);
        ref.invalidate(settlementsProvider);
        ref.invalidate(financeSummaryProvider);
        if (mounted) {
          setState(() {
            for (final id in ids) {
              _releasedSettlementIds.remove(id);
            }
          });
        }
        if (context.mounted) {
          ApiErrors.showMessage(
            context,
            s?.tr('finance_released_n', {
                  'count': '${res['released'] ?? 0}',
                }) ??
                'Released',
          );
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
    final summaryAsync = ref.watch(financeSummaryProvider);
    final settlementsAsync = ref.watch(settlementsProvider);
    final payoutsAsync = ref.watch(payoutsListProvider);
    final ledgerAsync = ref.watch(ledgerListProvider);
    final nf = NumberFormat.decimalPattern();
    final df = DateFormat.yMMMd().add_Hm();

    return AdminPage(
      title: s.tr('finance'),
      onRefresh: () async {
        ref.invalidate(financeSummaryProvider);
        ref.invalidate(settlementsProvider);
        ref.invalidate(payoutsListProvider);
        ref.invalidate(ledgerListProvider);
      },
      child: ListView(
        children: [
          Text(
            s.tr('finance_summary'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          AsyncBody(
            async: summaryAsync,
            onRetry: () => ref.invalidate(financeSummaryProvider),
            builder: (sum) {
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  LaniStatusBadge(
                    label: s.tr('finance_held_summary', {
                      'amount': nf.format(
                        ((sum['heldNetIqd'] as num?)?.toDouble() ?? 0).round(),
                      ),
                      'count': '${sum['heldCount'] ?? 0}',
                    }),
                    tone: LaniTone.warning,
                  ),
                  LaniStatusBadge(
                    label: s.tr('finance_releasable_summary', {
                      'amount': nf.format(
                        ((sum['releasableNetIqd'] as num?)?.toDouble() ?? 0)
                            .round(),
                      ),
                      'count': '${sum['releasableCount'] ?? 0}',
                    }),
                    tone: LaniTone.success,
                  ),
                  LaniStatusBadge(
                    label: s.tr('finance_fees_summary', {
                      'amount': nf.format(
                        ((sum['feeRevenueIqd'] as num?)?.toDouble() ?? 0)
                            .round(),
                      ),
                    }),
                  ),
                  LaniStatusBadge(
                    label: s.tr('finance_pending_payouts_summary', {
                      'amount': nf.format(
                        ((sum['pendingPayoutIqd'] as num?)?.toDouble() ?? 0)
                            .round(),
                      ),
                    }),
                    tone: LaniTone.primary,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 24),
          LaniPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  s.tr('finance_ops'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  s.tr('finance_ops_ledger_note'),
                  style: TextStyle(
                    color: Theme.of(context).hintColor,
                    height: 1.35,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    AdminPillButton(
                      label: s.tr('bulk_release'),
                      onPress: () async {
                        final items = settlementsAsync.valueOrNull ?? [];
                        final ids = _releasableSettlementIds(items);
                        if (ids.isEmpty) {
                          ApiErrors.showMessage(context, s.tr('empty'));
                          return;
                        }
                        await _bulkReleaseSettlements(context, ids);
                      },
                    ),
                    AdminPillButton(
                      label: s.tr('create_payout'),
                      onPress: () => _createPayoutFromFinance(context, ref),
                    ),
                    AdminPillButton(
                      label: s.tr('refresh'),
                      onPress: () async {
                        ref.invalidate(financeSummaryProvider);
                        ref.invalidate(settlementsProvider);
                        ref.invalidate(payoutsListProvider);
                        ref.invalidate(ledgerListProvider);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                AsyncBody(
                  async: payoutsAsync,
                  onRetry: () => ref.invalidate(payoutsListProvider),
                  builder: (items) {
                    final pending = items
                        .where(
                          (e) =>
                              (e['status'] == 'PENDING' ||
                                  e['status'] == 'PROCESSING') &&
                              !_hiddenPayoutIds.contains('${e['id']}'),
                        )
                        .take(8)
                        .toList();
                    if (pending.isEmpty) {
                      return Text(
                        s.tr('finance_ops_no_pending_payouts'),
                        style: TextStyle(
                          color: Theme.of(context).hintColor,
                          height: 1.35,
                        ),
                      );
                    }
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final row in pending)
                          AdminPillButton(
                            filled: true,
                            label: s.tr('finance_mark_payout_paid', {
                              'amount': nf.format(
                                ((row['amountIqd'] as num?)?.toDouble() ?? 0)
                                    .round(),
                              ),
                            }),
                            onPress: () =>
                                _markPayoutPaid(context, '${row['id']}'),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: Text(
                  s.tr('settlements'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              AdminPillButton(
                label: s.tr('bulk_release'),
                onPress: () async {
                  final items = settlementsAsync.valueOrNull ?? [];
                  final ids = _releasableSettlementIds(items);
                  if (ids.isEmpty) {
                    ApiErrors.showMessage(
                      context,
                      s.tr('empty'),
                    );
                    return;
                  }
                  await _bulkReleaseSettlements(context, ids);
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          AsyncBody(
            async: settlementsAsync,
            onRetry: () => ref.invalidate(settlementsProvider),
            builder: (items) {
              final visible = _settlementsWithoutOverlay(items);
              if (visible.isEmpty) return Text(s.tr('empty'));
              final rows = visible.take(40).toList();
              if (adminIsDesktop(context)) {
                return AdminDeskTable(
                  columns: [
                    AdminDeskColumn(s.tr('supporters'), flex: 2),
                    AdminDeskColumn(s.tr('status')),
                    AdminDeskColumn(s.tr('orders')),
                    AdminDeskColumn(s.tr('amount_iqd'), numeric: true),
                  ],
                  rows: [
                    for (final row in rows)
                      AdminDeskRowData(
                        onTap: '${row['orderId'] ?? ''}'.isEmpty
                            ? null
                            : () {
                                LaniMotion.lightHaptic();
                                context.go('/orders/${row['orderId']}');
                              },
                        cells: [
                          adminDeskText(
                            '${row['sellerName'] ?? row['sellerId'] ?? '—'}',
                            strong: true,
                          ),
                          adminDeskText(
                            settlementStatusLabel(s, '${row['status'] ?? ''}'),
                          ),
                          adminDeskText('${row['orderId'] ?? ''}'),
                          adminDeskText(
                            '${row['netSellerIqd'] ?? ''}',
                            numeric: true,
                            strong: true,
                          ),
                        ],
                      ),
                  ],
                );
              }
              return LaniTgSection(
                margin: EdgeInsets.zero,
                children: [
                  for (var i = 0; i < rows.length; i++)
                    LaniFadeRise(
                      delay: Duration(milliseconds: 28 * i.clamp(0, 14)),
                      child: LaniTgCell(
                      title:
                          '${settlementStatusLabel(s, '${rows[i]['status'] ?? ''}')} · ${rows[i]['sellerName'] ?? rows[i]['sellerId']}',
                      subtitle: s.tr('finance_order_line', {
                        'orderId': '${rows[i]['orderId']}',
                        'amount': '${rows[i]['netSellerIqd']}',
                      }),
                      onTap: '${rows[i]['orderId'] ?? ''}'.isEmpty
                          ? null
                          : () {
                              LaniMotion.lightHaptic();
                              context.go('/orders/${rows[i]['orderId']}');
                            },
                      trailing: (rows[i]['status'] == 'HELD' ||
                              rows[i]['status'] == 'RELEASABLE')
                          ? LaniSpringTap(
                              onTap: () async {
                                LaniMotion.lightHaptic();
                                try {
                                  await ref
                                      .read(platformApiProvider)
                                      .releaseSettlement('${rows[i]['id']}');
                                  ref.invalidate(settlementsProvider);
                                  ref.invalidate(financeSummaryProvider);
                                } catch (e) {
                                  if (context.mounted) {
                                    ApiErrors.showSnack(context, ref, e);
                                  }
                                }
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                child: Text(
                                  s.tr('release'),
                                  style: const TextStyle(
                                    color: LaniStaff.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            )
                          : null,
                      showDivider: i < rows.length - 1,
                    ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 24),
          AsyncBody(
            async: payoutsAsync,
            onRetry: () => ref.invalidate(payoutsListProvider),
            builder: (items) {
              if (items.isEmpty) return Text(s.tr('empty'));
              final rows = items.take(40).toList();
              return LaniTgSection(
                header: s.tr('payouts'),
                margin: EdgeInsets.zero,
                children: [
                  for (var i = 0; i < rows.length; i++)
                    LaniFadeRise(
                      delay: Duration(milliseconds: 28 * i.clamp(0, 14)),
                      child: LaniTgCell(
                      title:
                          '${payoutStatusLabel(s, '${rows[i]['status'] ?? ''}')} · ${rows[i]['sellerName'] ?? rows[i]['sellerId']}',
                      subtitle:
                          s.tr('amount_iqd_value', {
                            'amount': nf.format(
                              ((rows[i]['amountIqd'] as num?)?.toDouble() ?? 0)
                                  .round(),
                            ),
                          }),
                      trailing: (rows[i]['status'] == 'PENDING' ||
                              rows[i]['status'] == 'PROCESSING') &&
                          !_hiddenPayoutIds.contains('${rows[i]['id']}')
                          ? LaniSpringTap(
                              onTap: () async {
                                LaniMotion.lightHaptic();
                                await _markPayoutPaid(
                                  context,
                                  '${rows[i]['id']}',
                                );
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                child: Text(
                                  s.tr('mark_paid'),
                                  style: const TextStyle(
                                    color: LaniStaff.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            )
                          : null,
                      showDivider: i < rows.length - 1,
                    ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 24),
          AsyncBody(
            async: ledgerAsync,
            onRetry: () => ref.invalidate(ledgerListProvider),
            builder: (items) {
              if (items.isEmpty) {
                return Text(s.tr('ledger_empty'));
              }
              final rows = items.take(40).toList();
              return LaniTgSection(
                header: s.tr('ledger'),
                margin: EdgeInsets.zero,
                children: [
                  for (var i = 0; i < rows.length; i++)
                    LaniFadeRise(
                      delay: Duration(milliseconds: 28 * i.clamp(0, 14)),
                      child: LaniTgCell(
                      title:
                          '${ledgerTokenLabel(s, '${rows[i]['entryType'] ?? rows[i]['accountType'] ?? ''}')} · '
                          '${rows[i]['sellerName'] ?? rows[i]['sellerId'] ?? s.tr('ledger_platform')}',
                      subtitle: [
                        if (rows[i]['accountType'] != null)
                          ledgerTokenLabel(s, '${rows[i]['accountType']}'),
                        s.tr('ledger_net', {
                          'amount': nf.format(
                            ((rows[i]['netIqd'] as num?)?.toDouble() ?? 0)
                                .round(),
                          ),
                        }),
                        if (rows[i]['orderId'] != null)
                          s.tr('ledger_order', {'id': '${rows[i]['orderId']}'}),
                        if (DateTime.tryParse('${rows[i]['createdAt']}') !=
                            null)
                          df.format(
                            DateTime.parse('${rows[i]['createdAt']}').toLocal(),
                          ),
                      ].join(' · '),
                      showDivider: i < rows.length - 1,
                    ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
