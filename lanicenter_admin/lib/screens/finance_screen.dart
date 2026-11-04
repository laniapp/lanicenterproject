import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lani_design/lani_design.dart';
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

class FinanceScreen extends ConsumerWidget {
  const FinanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
          Row(
            children: [
              Expanded(
                child: Text(
                  s.tr('settlements'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              AdminActionSlot(
                child: LaniOutlineButton(
                  expand: false,
                  label: s.tr('bulk_release'),
                onPress: () async {
                  final items = settlementsAsync.valueOrNull ?? [];
                  final ids = items
                      .where((e) => e['status'] == 'RELEASABLE')
                      .map((e) => '${e['id']}')
                      .toList();
                  if (ids.isEmpty) {
                    ApiErrors.showMessage(
                      context,
                      s.tr('empty'),
                    );
                    return;
                  }
                  try {
                    final res = await ref
                        .read(platformApiProvider)
                        .bulkReleaseSettlements(ids);
                    ref.invalidate(settlementsProvider);
                    ref.invalidate(financeSummaryProvider);
                    if (context.mounted) {
                      ApiErrors.showMessage(
                        context,
                        s.tr('finance_released_n', {
                          'count': '${res['released'] ?? 0}',
                        }),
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
            ],
          ),
          const SizedBox(height: 8),
          AsyncBody(
            async: settlementsAsync,
            onRetry: () => ref.invalidate(settlementsProvider),
            builder: (items) {
              if (items.isEmpty) return Text(s.tr('empty'));
              final rows = items.take(40).toList();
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
                              rows[i]['status'] == 'PROCESSING')
                          ? LaniSpringTap(
                              onTap: () async {
                                LaniMotion.lightHaptic();
                                try {
                                  await ref
                                      .read(platformApiProvider)
                                      .markPayoutPaid('${rows[i]['id']}');
                                  ref.invalidate(payoutsListProvider);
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
