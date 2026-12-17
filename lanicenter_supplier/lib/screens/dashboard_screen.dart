import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:lanicenter_supplier/core/money/lani_money.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/models/dashboard_stats.dart';
import 'package:lanicenter_supplier/models/order_item.dart';
import 'package:lanicenter_supplier/models/product_item.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/providers/live_alarm_provider.dart';
import 'package:lanicenter_supplier/screens/orders_screen.dart';
import 'package:lanicenter_supplier/screens/products_screen.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_status_panel.dart';
import 'package:lanicenter_supplier/widgets/async_body.dart';
import 'package:lanicenter_supplier/widgets/seller_top_bar.dart';
import 'package:lanicenter_supplier/widgets/supplier_counter_motion.dart';

const _lowStockThreshold = 5;

String _shortDayLabel(Map<String, dynamic> point) {
  final raw =
      point['date'] ??
      point['day'] ??
      point['label'] ??
      point['x'] ??
      point['period'];
  if (raw == null) return '';
  final dt = DateTime.tryParse('$raw');
  if (dt != null) return DateFormat.E().format(dt);
  final s = '$raw'.trim();
  if (s.length >= 10 && s.contains('-')) {
    return '${s.substring(5, 7)}/${s.substring(8, 10)}';
  }
  return s.length > 6 ? s.substring(0, 6) : s;
}

/// Compact axis label for large IQD values (e.g. 1.5M, 515K).
String _compactIqd(double value) {
  final v = value.abs();
  if (v >= 1000000) {
    final m = value / 1000000;
    return '${m >= 10 ? m.toStringAsFixed(0) : m.toStringAsFixed(1)}M';
  }
  if (v >= 1000) {
    final k = value / 1000;
    return '${k >= 10 ? k.toStringAsFixed(0) : k.toStringAsFixed(1)}K';
  }
  return value.round().toString();
}

final dashboardProvider = FutureProvider.autoDispose<DashboardStats>((ref) {
  watchActiveSeller(ref);
  return ref.watch(sellerApiProvider).dashboard();
});

final lowStockProvider = FutureProvider.autoDispose<List<ProductItem>>((ref) {
  watchActiveSeller(ref);
  return ref
      .watch(sellerApiProvider)
      .listLowStock(threshold: _lowStockThreshold, limit: 8);
});

final attentionOrdersProvider = FutureProvider.autoDispose<List<OrderItem>>((
  ref,
) async {
  watchActiveSeller(ref);
  final api = ref.watch(sellerApiProvider);
  final results = await Future.wait([
    api.listOrders(status: 'RETURNED', pageSize: 10),
    api.listOrders(status: 'FAILED', pageSize: 10),
    api.listOrders(status: 'PENDING', pageSize: 10),
  ]);
  final byId = <String, OrderItem>{};
  for (final page in results) {
    for (final o in page.items) {
      byId.putIfAbsent(o.id, () => o);
    }
  }
  final merged = byId.values.toList()
    ..sort((a, b) {
      final aAt = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bAt = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bAt.compareTo(aAt);
    });
  return merged.take(8).toList();
});

final todayReportProvider = FutureProvider.autoDispose<Map<String, dynamic>>((
  ref,
) {
  return ref.watch(sellerApiProvider).todayReport();
});

final topProductsDashProvider = FutureProvider.autoDispose((ref) {
  final to = DateTime.now();
  final from = to.subtract(const Duration(days: 30));
  return ref.watch(sellerApiProvider).topProductsReport(from: from, to: to);
});

final salesActivityProvider = FutureProvider.autoDispose((ref) {
  final to = DateTime.now();
  final from = to.subtract(const Duration(days: 14));
  return ref
      .watch(sellerApiProvider)
      .salesReport(from: from, to: to, groupBy: 'day');
});

/// Invalidate dashboard tiles when catalog/orders change on another device.
final liveDashboardSyncProvider = Provider<void>((ref) {
  final sub = ref.watch(liveAlarmProvider).events.listen((ev) {
    if (ev.type == 'dashboard' ||
        ev.type == 'orders' ||
        ev.type == 'products') {
      ref.invalidate(dashboardProvider);
      ref.invalidate(lowStockProvider);
      ref.invalidate(attentionOrdersProvider);
      ref.invalidate(todayReportProvider);
      ref.invalidate(salesActivityProvider);
      ref.invalidate(topProductsDashProvider);
    }
  });
  ref.onDispose(sub.cancel);
});

Future<void> _refreshDashboard(WidgetRef ref) async {
  await Future.wait([
    ref.refresh(dashboardProvider.future),
    ref.refresh(lowStockProvider.future),
    ref.refresh(attentionOrdersProvider.future),
    ref.refresh(todayReportProvider.future),
    ref.refresh(salesActivityProvider.future),
    ref.refresh(topProductsDashProvider.future),
  ]);
}

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(liveDashboardSyncProvider);
    final strings = ref.watch(stringsProvider);
    final s = strings.valueOrNull;
    final user = ref.watch(authProvider).user;
    final async = ref.watch(dashboardProvider);
    final lowStock = ref.watch(lowStockProvider);
    final attention = ref.watch(attentionOrdersProvider);
    final today = ref.watch(todayReportProvider);
    final salesActivity = ref.watch(salesActivityProvider);
    final topProducts = ref.watch(topProductsDashProvider);
    final money = ref.watch(moneyDisplayProvider);

    return FScaffold(
      header: SellerTopBar(
        title: strings.tr('nav_dashboard'),
      ),
      childPad: false,
      child: RefreshIndicator(
        color: LaniColors.primary,
        onRefresh: () => _refreshDashboard(ref),
        child: AsyncBody(
          async: async,
          onRetry: () => ref.invalidate(dashboardProvider),
          builder: (stats) {
            final revenueLabel = money.format(_asNum(stats.totalRevenueIqd));
            final productLabel = '${stats.productCount}';
            final orderLabel = '${stats.orderCount}';
            final customerLabel = '${stats.customerCount}';
            return ListView(
              padding: const EdgeInsetsDirectional.fromSTEB(10, 4, 10, 20),
              children: [
                LaniFadeRise(duration: LaniMotion.fast, 
                  child: Text(
                    '${strings.tr('welcome')}, ${user?.name ?? ''}',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: LaniColors.textSecondary,
                    ),
                  ),
                ),
                if (user?.storeVerified == true ||
                    user?.storeTopRated == true) ...[
                  const SizedBox(height: 6),
                  LaniFadeRise(duration: LaniMotion.fast, 
                    delay: const Duration(milliseconds: 40),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (user?.storeVerified == true)
                          LaniStatusBadge(
                            label: s?.tr('store_verified') ?? 'Verified',
                            tone: LaniTone.success,
                          ),
                        if (user?.storeTopRated == true)
                          LaniStatusBadge(
                            label: s?.tr('store_top_rated') ?? 'Top rated',
                            tone: LaniTone.info,
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                const KycStatusPanel(),
                const SizedBox(height: 8),
                LaniFadeRise(duration: LaniMotion.fast, 
                  delay: const Duration(milliseconds: 50),
                  child: SupplierMotionSwap(
                  id: today.when(
                    data: (data) =>
                        '${data['orders'] ?? data['totalOrders']}|${data['revenueIqd'] ?? data['codAmountIqd']}|${data['pending']}',
                    loading: () => 'loading',
                    error: (_, _) => 'error',
                  ),
                  child: today.when(
                  data: (data) => DefaultTextStyle.merge(
                    style: const TextStyle(
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                    child: LaniTgListSurface(
                    margin: EdgeInsets.zero,
                    child: LaniTgCell(
                          title: strings.tr('today_sales'),
                          subtitle: [
                            '${strings.tr('orders_count')}: ${data['orders'] ?? data['totalOrders'] ?? 0}',
                            money.format(
                              _asNum(data['revenueIqd'] ?? data['codAmountIqd']),
                            ),
                            if (_asNum(data['pending']) > 0)
                              '${strings.tr('status_PENDING')}: ${data['pending']}',
                          ].join(' · '),
                          leading: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: laniToneBg(LaniTone.primary),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              FLucideIcons.calendar,
                              color: LaniColors.primary,
                              size: 20,
                            ),
                          ),
                          onTap: () => context.push('/reports'),
                          showDivider: false,
                        ),
                  ),
                  ),
                  loading: () => const SizedBox(
                    height: 52,
                    child: LaniRowSkeleton(
                      rows: 1,
                      rowHeight: 52,
                      padding: EdgeInsets.zero,
                    ),
                  ),
                  error: (e, _) => _DashSectionError(
                    error: e,
                    strings: strings,
                    onRetry: () => ref.invalidate(todayReportProvider),
                  ),
                ),
                ),
                ),
                const SizedBox(height: 8),
                LaniStatsGrid(
                  children: [
                    SupplierDashboardStatTile(
                      index: 0,
                      value: revenueLabel,
                      child: LaniStatCard(
                        label: strings.tr('stat_revenue'),
                        value: revenueLabel,
                        icon: FLucideIcons.wallet,
                        tone: LaniTone.success,
                        onTap: () => context.push('/reports'),
                      ),
                    ),
                    SupplierDashboardStatTile(
                      index: 1,
                      value: productLabel,
                      child: LaniStatCard(
                        label: strings.tr('stat_products'),
                        value: productLabel,
                        icon: FLucideIcons.package,
                        tone: LaniTone.primary,
                        onTap: () => context.go('/products'),
                      ),
                    ),
                    SupplierDashboardStatTile(
                      index: 2,
                      value: orderLabel,
                      child: LaniStatCard(
                        label: strings.tr('stat_orders'),
                        value: orderLabel,
                        icon: FLucideIcons.receiptText,
                        tone: LaniTone.warning,
                        onTap: () => context.go('/orders'),
                      ),
                    ),
                    SupplierDashboardStatTile(
                      index: 3,
                      value: customerLabel,
                      child: LaniStatCard(
                        label: strings.tr('stat_customers'),
                        value: customerLabel,
                        icon: FLucideIcons.users,
                        tone: LaniTone.info,
                        onTap: () => context.go('/orders'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                LaniFadeRise(duration: LaniMotion.fast, 
                  delay: const Duration(milliseconds: 130),
                  child: salesActivity.when(
                  data: (data) => _ModernSalesChart(
                    data: data,
                    strings: strings,
                    money: money,
                  ),
                  loading: () => LaniPanel(
                    child: SizedBox(
                      height: 160,
                      child: LaniRowSkeleton(
                      rows: 1,
                      rowHeight: 52,
                      padding: EdgeInsets.zero,
                    ),
                    ),
                  ),
                  error: (e, _) => LaniPanel(
                    child: _DashSectionError(
                      error: e,
                      strings: strings,
                      onRetry: () => ref.invalidate(salesActivityProvider),
                    ),
                  ),
                ),
                ),
                const SizedBox(height: 8),
                LaniFadeRise(duration: LaniMotion.fast, 
                  delay: const Duration(milliseconds: 170),
                  child: LaniPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        LaniPanelHeader(title: strings.tr('top_products')),
                        topProducts.when(
                          data: (items) {
                            if (items.isEmpty) {
                              return Text(
                                strings.tr('empty'),
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(color: LaniColors.textMuted),
                              );
                            }
                            final shown = items.take(5).toList();
                            return LaniTgListSurface(
                              margin: EdgeInsets.zero,
                              child: Column(
                                children: [
                                  for (var i = 0; i < shown.length; i++)
                                    LaniFadeRise(duration: LaniMotion.fast, 
                                      delay: Duration(
                                        milliseconds: 28 * i.clamp(0, 8),
                                      ),
                                      child: LaniTgCell(
                                        title: '${shown[i]['name'] ?? ''}',
                                        subtitle:
                                            '${strings.tr('orders_count')}: ${shown[i]['qty'] ?? 0}',
                                        trailing: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment:
                                              AlignmentDirectional.centerEnd,
                                          child: SupplierAnimatedMoneyText(
                                            text: money.format(
                                              _asNum(
                                                shown[i]['revenueIqd'] ??
                                                    shown[i]['revenue'],
                                              ),
                                            ),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              color: LaniColors.text,
                                            ),
                                          ),
                                        ),
                                        showDivider: i < shown.length - 1,
                                        onTap: () {
                                          LaniMotion.lightHaptic();
                                          context.go('/products');
                                        },
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
                          loading: () => const SizedBox(
                            height: 48,
                            child: LaniRowSkeleton(
                      rows: 1,
                      rowHeight: 52,
                      padding: EdgeInsets.zero,
                    ),
                          ),
                          error: (e, _) => _DashSectionError(
                            error: e,
                            strings: strings,
                            onRetry: () =>
                                ref.invalidate(topProductsDashProvider),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                LaniFadeRise(duration: LaniMotion.fast, 
                  delay: const Duration(milliseconds: 210),
                  child: LaniPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LaniPanelHeader(title: strings.tr('needs_attention')),
                      attention.when(
                          data: (items) {
                            if (items.isEmpty) {
                              return Text(
                                strings.tr('empty'),
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(color: LaniColors.textMuted),
                              );
                            }
                            return LaniTgListSurface(
                              margin: EdgeInsets.zero,
                              child: Column(
                                children: [
                                  for (var i = 0; i < items.length; i++)
                                    LaniFadeRise(duration: LaniMotion.fast, 
                                      delay: Duration(
                                        milliseconds: 28 * i.clamp(0, 8),
                                      ),
                                      child: LaniTgCell(
                                      leading: Icon(
                                        FLucideIcons.circleAlert,
                                        color: laniToneFg(
                                          orderStatusTone(items[i].status),
                                        ),
                                        size: 22,
                                      ),
                                      title: items[i].customerName,
                                      subtitle:
                                          '${statusLabel(s, items[i].status)} · ${items[i].phone}',
                                      trailing: LaniStatusBadge(
                                        label: statusLabel(s, items[i].status),
                                        tone: orderStatusTone(items[i].status),
                                      ),
                                      showDivider: i < items.length - 1,
                                      onTap: () {
                                        LaniMotion.lightHaptic();
                                        context.push(
                                          '/orders/${items[i].id}',
                                          extra: items[i],
                                        );
                                      },
                                    ),
                                    ),
                                ],
                              ),
                            );
                          },
                          loading: () => const SizedBox(
                            height: 48,
                            child: LaniRowSkeleton(
                      rows: 1,
                      rowHeight: 52,
                      padding: EdgeInsets.zero,
                    ),
                          ),
                          error: (e, _) => _DashSectionError(
                            error: e,
                            strings: strings,
                            onRetry: () =>
                                ref.invalidate(attentionOrdersProvider),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                LaniFadeRise(duration: LaniMotion.fast, 
                  delay: const Duration(milliseconds: 250),
                  child: LaniPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LaniPanelHeader(title: strings.tr('low_stock')),
                      lowStock.when(
                          data: (items) {
                            if (items.isEmpty) {
                              return Text(
                                strings.tr('low_stock_empty'),
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(color: LaniColors.textMuted),
                              );
                            }
                            return LaniTgListSurface(
                              margin: EdgeInsets.zero,
                              child: Column(
                                children: [
                                  for (var i = 0; i < items.length; i++)
                                    LaniFadeRise(duration: LaniMotion.fast, 
                                      delay: Duration(
                                        milliseconds: 28 * i.clamp(0, 8),
                                      ),
                                      child: LaniTgCell(
                                      leading: Icon(
                                        FLucideIcons.triangleAlert,
                                        color: LaniColors.warning,
                                        size: 22,
                                      ),
                                      title: items[i].nameFor(
                                        ref.watch(localeProvider),
                                      ),
                                      subtitle:
                                          '${strings.tr('stock')}: ${items[i].totalStock}',
                                      trailing: SupplierMotionSwap(
                                        id: items[i].totalStock,
                                        slide: false,
                                        child: DefaultTextStyle.merge(
                                          style: const TextStyle(
                                            fontFeatures: [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                          child: LaniStatusBadge(
                                            label: '${items[i].totalStock}',
                                            tone: LaniTone.warning,
                                          ),
                                        ),
                                      ),
                                      showDivider: i < items.length - 1,
                                      onTap: () {
                                        LaniMotion.lightHaptic();
                                        context.go('/products');
                                      },
                                    ),
                                    ),
                                ],
                              ),
                            );
                          },
                          loading: () => const SizedBox(
                            height: 48,
                            child: LaniRowSkeleton(
                      rows: 1,
                      rowHeight: 52,
                      padding: EdgeInsets.zero,
                    ),
                          ),
                          error: (e, _) => _DashSectionError(
                            error: e,
                            strings: strings,
                            onRetry: () => ref.invalidate(lowStockProvider),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                LaniFadeRise(duration: LaniMotion.fast, 
                  delay: const Duration(milliseconds: 290),
                  child: LaniPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LaniPanelHeader(title: strings.tr('quick_actions')),
                      Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            SupplierDashboardStatTile(
                              index: 0,
                              child: LaniQuickAction(
                                icon: FLucideIcons.plus,
                                label: strings.tr('add_product'),
                                onTap: () => openProductEditor(context, ref),
                              ),
                            ),
                            SupplierDashboardStatTile(
                              index: 1,
                              child: LaniQuickAction(
                                icon: FLucideIcons.shoppingCart,
                                label: strings.tr('add_order'),
                                onTap: () => createManualOrder(context, ref),
                              ),
                            ),
                            SupplierDashboardStatTile(
                              index: 2,
                              child: LaniQuickAction(
                                icon: FLucideIcons.userPlus,
                                label: strings.tr('add_admin'),
                                onTap: () => context.push('/staff'),
                              ),
                            ),
                            SupplierDashboardStatTile(
                              index: 3,
                              child: LaniQuickAction(
                                icon: FLucideIcons.settings,
                                label: strings.tr('settings'),
                                onTap: () => context.push('/settings'),
                              ),
                            ),
                            SupplierDashboardStatTile(
                              index: 4,
                              child: LaniQuickAction(
                                icon: FLucideIcons.folders,
                                label: strings.tr('categories'),
                                onTap: () => context.go('/categories'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DashSectionError extends StatelessWidget {
  const _DashSectionError({
    required this.error,
    required this.strings,
    required this.onRetry,
  });

  final Object error;
  final AsyncValue<AppStrings> strings;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (ApiErrors.isForbidden(error)) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          strings.tr('no_access'),
          textAlign: TextAlign.center,
          style: TextStyle(color: LaniColors.textSecondary, fontSize: 13),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          Text(
            ApiErrors.message(error, strings.valueOrNull),
            textAlign: TextAlign.center,
            style: TextStyle(color: LaniColors.text, fontSize: 13),
          ),
          const SizedBox(height: 8),
          LaniOutlineButton(
            expand: false,
            size: FButtonSizeVariant.sm,
            label: strings.tr('retry'),
            onPress: onRetry,
          ),
        ],
      ),
    );
  }
}

/// Modern gradient sales trend card for the dashboard.
class _ModernSalesChart extends StatelessWidget {
  const _ModernSalesChart({
    required this.data,
    required this.strings,
    required this.money,
  });

  final Map<String, dynamic> data;
  final AsyncValue<AppStrings> strings;
  final MoneyDisplay money;

  @override
  Widget build(BuildContext context) {
    final series =
        (data['series'] as List? ??
                data['points'] as List? ??
                data['items'] as List? ??
                [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();

    final spots = <FlSpot>[];
    var periodOrders = 0;
    for (var i = 0; i < series.length; i++) {
      final point = series[i];
      final value =
          point['revenueIqd'] ??
          point['revenue'] ??
          point['orders'] ??
          point['y'] ??
          0;
      spots.add(FlSpot(i.toDouble(), _asNum(value).toDouble()));
      periodOrders += _asNum(point['orders'] ?? 0).toInt();
    }

    final totalIqd = _asNum(data['revenueIqd']).toDouble() > 0
        ? _asNum(data['revenueIqd']).toDouble()
        : spots.fold<double>(0, (s, p) => s + p.y);
    final orders = _asNum(data['totalOrders']).toInt() > 0
        ? _asNum(data['totalOrders']).toInt()
        : periodOrders;

    // Compare second half vs first half for a simple trend cue.
    var trendPct = 0.0;
    var hasTrend = false;
    if (spots.length >= 4) {
      final mid = spots.length ~/ 2;
      final first = spots.sublist(0, mid).fold<double>(0, (s, p) => s + p.y);
      final second = spots.sublist(mid).fold<double>(0, (s, p) => s + p.y);
      if (first > 0) {
        trendPct = ((second - first) / first) * 100;
        hasTrend = true;
      } else if (second > 0) {
        trendPct = 100;
        hasTrend = true;
      }
    }
    final trendUp = trendPct >= 0;

    return DecoratedBox(
      decoration: LaniSurfaces.card(color: LaniColors.surface),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          strings.tr('sales_activity'),
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: LaniColors.text,
                                letterSpacing: -0.2,
                              ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          strings.tr('sales_activity_hint'),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: LaniColors.textMuted,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (hasTrend)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color:
                            (trendUp ? LaniColors.success : LaniColors.danger)
                                .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            trendUp
                                ? FLucideIcons.trendingUp
                                : FLucideIcons.trendingDown,
                            size: 16,
                            color: trendUp
                                ? LaniColors.success
                                : LaniColors.danger,
                          ),
                          const SizedBox(width: 4),
                          SupplierAnimatedMoneyText(
                            text:
                                '${trendUp ? '+' : ''}${trendPct.toStringAsFixed(0)}%',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: trendUp
                                  ? LaniColors.success
                                  : LaniColors.danger,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SupplierAnimatedMoneyText(
                    text: money.format(totalIqd.round()),
                    style: (Theme.of(context).textTheme.headlineSmall ??
                            const TextStyle())
                        .copyWith(
                      fontWeight: FontWeight.w800,
                      color: LaniColors.text,
                      letterSpacing: -0.6,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${strings.tr('orders_count')}: $orders',
                    style: const TextStyle(
                      fontSize: 13,
                      color: LaniColors.textSecondary,
                      fontWeight: FontWeight.w500,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            if (spots.isEmpty)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 24, 16, 28),
                child: Text(
                  strings.tr('empty'),
                  style: TextStyle(color: LaniColors.textMuted),
                ),
              )
            else
              SizedBox(
                height: 140,
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 12, 12),
                  // Time series always LTR so days read chronologically.
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: _SalesLineChart(series: series, spots: spots),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SalesLineChart extends StatelessWidget {
  const _SalesLineChart({required this.series, required this.spots});

  final List<Map<String, dynamic>> series;
  final List<FlSpot> spots;

  @override
  Widget build(BuildContext context) {
    final peak = spots.map((s) => s.y).fold<double>(0, (a, b) => a > b ? a : b);
    final maxY = peak <= 0 ? 1.0 : peak * 1.15;
    final last = spots.length - 1;
    // Evenly spaced bottom labels, always include first + last.
    final labelIndexes = <int>{0, last};
    final steps = spots.length <= 7 ? 1 : (spots.length / 5).ceil().clamp(1, 4);
    for (var i = 0; i < spots.length; i += steps) {
      labelIndexes.add(i);
    }

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: last < 0 ? 0 : last.toDouble(),
        minY: 0,
        maxY: maxY,
        clipData: const FlClipData.none(),
        extraLinesData: ExtraLinesData(
          horizontalLines: [
            HorizontalLine(
              y: 0,
              color: LaniColors.border.withValues(alpha: 0.7),
              strokeWidth: 1,
            ),
          ],
        ),
        titlesData: FlTitlesData(
          show: true,
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 36,
              interval: maxY / 3,
              getTitlesWidget: (value, meta) {
                if (value <= 0 || value >= maxY * 0.98) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Text(
                    _compactIqd(value),
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w500,
                      color: LaniColors.textMuted,
                      letterSpacing: 0,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                    textAlign: TextAlign.right,
                  ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 26,
              interval: 1,
              getTitlesWidget: (value, meta) {
                final i = value.round();
                if (i < 0 || i >= series.length || !labelIndexes.contains(i)) {
                  return const SizedBox.shrink();
                }
                final label = _shortDayLabel(series[i]);
                if (label.isEmpty) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                      color: LaniColors.textMuted,
                      letterSpacing: 0,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        borderData: FlBorderData(show: false),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: maxY / 3,
          getDrawingHorizontalLine: (_) => FlLine(
            color: LaniColors.border.withValues(alpha: 0.4),
            strokeWidth: 1,
            dashArray: const [4, 6],
          ),
        ),
        lineTouchData: LineTouchData(
          handleBuiltInTouches: true,
          getTouchLineStart: (_, _) => 0,
          getTouchedSpotIndicator: (bar, indexes) {
            return indexes.map((i) {
              return TouchedSpotIndicatorData(
                FlLine(
                  color: LaniColors.primary.withValues(alpha: 0.35),
                  strokeWidth: 1.5,
                  dashArray: [3, 4],
                ),
                FlDotData(
                  show: true,
                  getDotPainter: (spot, pct, bar, idx) {
                    return FlDotCirclePainter(
                      radius: 5,
                      color: LaniColors.primary,
                      strokeWidth: 2.5,
                      strokeColor: LaniColors.surface,
                    );
                  },
                ),
              );
            }).toList();
          },
          touchTooltipData: LineTouchTooltipData(
            tooltipBorderRadius: BorderRadius.circular(AppTheme.radiusSm),
            tooltipPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 8,
            ),
            getTooltipColor: (_) => LaniColors.text,
            getTooltipItems: (touched) => touched.map((t) {
              final i = t.x.round();
              final day = (i >= 0 && i < series.length)
                  ? _shortDayLabel(series[i])
                  : '';
              return LineTooltipItem(
                [if (day.isNotEmpty) day, _compactIqd(t.y)].join('\n'),
                const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                  height: 1.35,
                  letterSpacing: 0,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              );
            }).toList(),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: spots.length > 2,
            curveSmoothness: 0.32,
            preventCurveOverShooting: true,
            color: LaniColors.primary,
            barWidth: 2.5,
            isStrokeCapRound: true,
            dotData: FlDotData(
              show: true,
              checkToShowDot: (spot, _) =>
                  spot.x == 0 || spot.x == last.toDouble() || spots.length <= 3,
              getDotPainter: (spot, pct, bar, idx) {
                return FlDotCirclePainter(
                  radius: 3.5,
                  color: LaniColors.primary,
                  strokeWidth: 2,
                  strokeColor: LaniColors.surface,
                );
              },
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  LaniColors.primary.withValues(alpha: 0.22),
                  LaniColors.primary.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
        ],
      ),
      duration: LaniMotion.reduced(context)
          ? Duration.zero
          : LaniMotion.fast,
      curve: LaniMotion.easeOut,
    );
  }
}

num _asNum(dynamic value) => LaniMoney.asNum(value);
