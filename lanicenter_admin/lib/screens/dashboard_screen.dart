import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/l10n/status_labels.dart';
import 'package:lanicenter_admin/models/platform_dashboard.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/screens/health_screen.dart' show healthOpsProvider;
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lanicenter_admin/widgets/async_body.dart';
import 'package:lanicenter_admin/widgets/dashboard/attention_board.dart';
import 'package:lanicenter_admin/widgets/dashboard/kpi_delta_card.dart';
import 'package:lanicenter_admin/widgets/dashboard/money_snapshot.dart';
import 'package:lanicenter_admin/widgets/dashboard/orders_trend_chart.dart';
import 'package:lanicenter_admin/widgets/dashboard/system_pulse.dart';

final dashboardDaysProvider = StateProvider.autoDispose<int>((ref) => 30);

final dashboardProvider =
    FutureProvider.autoDispose<PlatformDashboard>((ref) {
  final days = ref.watch(dashboardDaysProvider);
  return ref.watch(platformApiProvider).dashboard(days: days);
});

final queuesProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) {
  return ref.watch(platformApiProvider).queues();
});

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen>
    with WidgetsBindingObserver {
  Timer? _poll;
  DateTime? _lastUpdated;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startPoll();
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startPoll();
      _refreshAll();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _poll?.cancel();
      _poll = null;
    }
  }

  void _startPoll() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 45), (_) {
      if (!mounted) return;
      _refreshAll();
    });
  }

  Future<void> _refreshAll() async {
    ref.invalidate(dashboardProvider);
    ref.invalidate(queuesProvider);
    ref.invalidate(healthOpsProvider);
    setState(() => _lastUpdated = DateTime.now());
  }

  int _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('$v') ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(dashboardProvider);
    final queuesAsync = ref.watch(queuesProvider);
    final healthAsync = ref.watch(healthOpsProvider);
    final days = ref.watch(dashboardDaysProvider);
    final nf = NumberFormat.decimalPattern();
    final width = MediaQuery.sizeOf(context).width;
    final desktop = LaniBreakpoints.isDesktop(width);

    // Track successful loads for last-updated display
    ref.listen(dashboardProvider, (prev, next) {
      next.whenData((_) {
        if (mounted) setState(() => _lastUpdated = DateTime.now());
      });
    });

    final updatedLabel = _lastUpdated == null
        ? strings.tr('updating')
        : strings.tr('last_updated', {
            'time': DateFormat.Hm().format(_lastUpdated!.toLocal()),
          });

    return AdminPage(
      title: strings.tr('dashboard'),
      actions: [
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 8),
          child: Center(
            child: Text(
              updatedLabel,
              style: const TextStyle(
                fontSize: 12,
                color: LaniTokens.muted,
              ),
            ),
          ),
        ),
      ],
      onRefresh: _refreshAll,
      child: AsyncBody(
        async: async,
        onRetry: () => ref.invalidate(dashboardProvider),
        builder: (data) {
          final money = data.money ??
              const DashboardMoney(
                heldCount: 0,
                heldNetIqd: 0,
                releasableCount: 0,
                releasableNetIqd: 0,
                pendingPayoutCount: 0,
                pendingPayoutIqd: 0,
                feeRevenueIqd: 0,
              );

          final kpis = [
            KpiDeltaCard(
              label: strings.tr('active_orgs'),
              value: '${data.activeOrgs}',
              deltaPct: data.activeOrgsDeltaPct,
              onTap: () => context.go('/suppliers'),
            ),
            KpiDeltaCard(
              label: strings.tr('new_orgs'),
              value: '${data.newOrgs}',
              deltaPct: data.newOrgsDeltaPct,
              onTap: () => context.go('/suppliers'),
            ),
            KpiDeltaCard(
              label: strings.tr('orders_period'),
              value: '${data.ordersInPeriod}',
              deltaPct: data.ordersDeltaPct,
              onTap: () => context.go('/orders'),
            ),
            KpiDeltaCard(
              label: strings.tr('gmv_iqd'),
              value: nf.format(data.gmvIqd.round()),
              deltaPct: data.gmvDeltaPct,
              onTap: () => context.go('/finance'),
            ),
          ];

          final charts = [
            OrdersTrendChart(
              title: strings.tr('orders_trend'),
              emptyLabel: strings.tr('chart_empty'),
              points: data.ordersOverTime,
              entranceDelay: const Duration(milliseconds: 40),
            ),
            StatusMixChart(
              title: strings.tr('orders_by_status'),
              emptyLabel: strings.tr('chart_empty'),
              entranceDelay: const Duration(milliseconds: 100),
              items: [
                for (final row in data.ordersByStatus)
                  StatusCount(
                    status: orderStatusLabel(strings, row.status),
                    count: row.count,
                  ),
              ],
            ),
            PaymentMixChart(
              title: strings.tr('payment_mix'),
              emptyLabel: strings.tr('chart_empty'),
              entranceDelay: const Duration(milliseconds: 160),
              items: [
                for (final row in data.ordersByPaymentMethod)
                  MethodCount(
                    method: paymentMethodLabel(strings, row.method),
                    count: row.count,
                  ),
              ],
            ),
            SellersTrendChart(
              title: strings.tr('new_supporters_over_time'),
              emptyLabel: strings.tr('chart_empty'),
              points: data.orgsOverTime,
              entranceDelay: const Duration(milliseconds: 220),
            ),
          ];

          return CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        strings.tr('period_days', {'days': '${data.days}'}),
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              color: LaniTokens.muted,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final d in [7, 30, 90])
                          AdminPillButton(
                            filled: days == d,
                            label: strings.tr('period_days', {'days': '$d'}),
                            onPress: () {
                              ref.read(dashboardDaysProvider.notifier).state =
                                  d;
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
              SliverToBoxAdapter(
                child: AttentionBoard(
                    title: strings.tr('attention'),
                    loading: queuesAsync.isLoading,
                    errorMessage: queuesAsync.hasError
                        ? ApiErrors.message(
                            queuesAsync.error!,
                            strings.valueOrNull,
                          )
                        : null,
                    tiles: [
                      AttentionTileData(
                        label: strings.tr('stuck_payment'),
                        count:
                            _asInt(queuesAsync.valueOrNull?['stuckPayment']),
                        icon: FLucideIcons.creditCard,
                        onTap: () =>
                            context.go('/orders?filter=stuck_payment'),
                      ),
                      AttentionTileData(
                        label: strings.tr('undelivered'),
                        count:
                            _asInt(queuesAsync.valueOrNull?['undelivered']),
                        icon: FLucideIcons.truck,
                        onTap: () =>
                            context.go('/orders?filter=undelivered'),
                      ),
                      AttentionTileData(
                        label: strings.tr('returns'),
                        count:
                            _asInt(queuesAsync.valueOrNull?['returnOrders']),
                        icon: FLucideIcons.undo2,
                        onTap: () => context.go('/orders?filter=returns'),
                      ),
                      AttentionTileData(
                        label: strings.tr('supplier_apps'),
                        count:
                            _asInt(queuesAsync.valueOrNull?['pendingApps']),
                        icon: FLucideIcons.handshake,
                        onTap: () => context.go('/supplier-applications'),
                      ),
                      AttentionTileData(
                        label: strings.tr('kyc_review_title'),
                        count: _asInt(queuesAsync.valueOrNull?['pendingKyc']),
                        icon: FLucideIcons.idCard,
                        onTap: () => context.go('/kyc-review'),
                      ),
                      AttentionTileData(
                        label: strings.tr('settlements'),
                        count: _asInt(
                          queuesAsync.valueOrNull?['releasableSettlements'],
                        ),
                        icon: FLucideIcons.landmark,
                        onTap: () => context.go('/finance'),
                      ),
                      AttentionTileData(
                        label: strings.tr('payouts'),
                        count: _asInt(
                          queuesAsync.valueOrNull?['pendingPayouts'],
                        ),
                        icon: FLucideIcons.wallet,
                        onTap: () => context.go('/finance'),
                      ),
                      AttentionTileData(
                        label: strings.tr('inquiries'),
                        count: _asInt(
                          queuesAsync.valueOrNull?['openInquiries'],
                        ),
                        icon: FLucideIcons.mail,
                        onTap: () => context.go('/inquiries'),
                      ),
                    ],
                  ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 20)),
              SliverToBoxAdapter(
                child: LaniFadeRise(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        strings.tr('kpis'),
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                      ),
                      const SizedBox(height: 10),
                      AdminStatGrid(children: kpis),
                    ],
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 20)),
              SliverToBoxAdapter(
                child: Text(
                  strings.tr('analytics'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 10)),
              if (desktop)
                SliverToBoxAdapter(
                  child: Column(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: charts[0]),
                          const SizedBox(width: 16),
                          Expanded(child: charts[1]),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: charts[2]),
                          const SizedBox(width: 16),
                          Expanded(child: charts[3]),
                        ],
                      ),
                    ],
                  ),
                )
              else
                SliverToBoxAdapter(
                  child: Column(
                    children: [
                      for (var i = 0; i < charts.length; i++) ...[
                        if (i > 0) const SizedBox(height: 16),
                        charts[i],
                      ],
                    ],
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 20)),
              SliverToBoxAdapter(
                child: LaniFadeRise(
                  delay: const Duration(milliseconds: 80),
                  child: MoneySnapshot(
                    title: strings.tr('money_snapshot'),
                    openFinanceLabel: strings.tr('open_finance'),
                    heldLabel: strings.tr('held_escrow'),
                    releasableLabel: strings.tr('releasable'),
                    pendingPayoutsLabel: strings.tr('pending_payouts'),
                    feeRevenueLabel: strings.tr('fee_revenue'),
                    money: money,
                    onOpenFinance: () => context.go('/finance'),
                  ),
                ),
              ),
              if (data.topSellers.isNotEmpty) ...[
                const SliverToBoxAdapter(child: SizedBox(height: 20)),
                SliverToBoxAdapter(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          strings.tr('top_sellers'),
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        const SizedBox(height: 8),
                        LaniTgSection(
                          margin: EdgeInsets.zero,
                          children: [
                            for (var i = 0; i < data.topSellers.length; i++)
                              LaniFadeRise(
                                delay: Duration(
                                  milliseconds: 28 * i.clamp(0, 8),
                                ),
                                child: LaniTgCell(
                                title: data.topSellers[i].sellerName,
                                subtitle: strings.tr('orders_count', {
                                  'n': '${data.topSellers[i].orders}',
                                }),
                                showDivider: i < data.topSellers.length - 1,
                                trailing: Text(
                                  nf.format(
                                    data.topSellers[i].gmvIqd.round(),
                                  ),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                onTap: () => context.go(
                                  '/suppliers/${data.topSellers[i].sellerId}',
                                ),
                              ),
                              ),
                          ],
                        ),
                      ],
                    ),
                ),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 20)),
              SliverToBoxAdapter(
                child: SystemPulse(
                    title: strings.tr('system_pulse'),
                    openHealthLabel: strings.tr('open_health'),
                    orders24hLabel: strings.tr('orders_24h'),
                    failedPaymentsLabel: strings.tr('failed_payments'),
                    pendingPayoutsLabel: strings.tr('pending_payouts'),
                    settlementJobLabel: strings.tr('settlement_job'),
                    neverLabel: strings.tr('never_ran'),
                    health: healthAsync.valueOrNull,
                    loading: healthAsync.isLoading,
                    errorMessage: healthAsync.hasError
                        ? ApiErrors.message(
                            healthAsync.error!,
                            strings.valueOrNull,
                          )
                        : null,
                    onOpenHealth: () => context.go('/health'),
                  ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 28)),
            ],
          );
        },
      ),
    );
  }
}
