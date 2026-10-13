import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:lanicenter_supplier/core/money/lani_money.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/screens/orders_screen.dart';
import 'package:lanicenter_supplier/widgets/async_body.dart';
import 'package:lanicenter_supplier/widgets/seller_top_bar.dart';

final reportRangeProvider = StateProvider.autoDispose<int>((_) => 30);

({DateTime from, DateTime to}) _rangeForDays(int days) {
  final to = DateTime.now();
  final from = to.subtract(Duration(days: days));
  return (from: from, to: to);
}

num _asNum(dynamic raw) => LaniMoney.asNum(raw);

final todayReportProvider = FutureProvider.autoDispose<Map<String, dynamic>>((
  ref,
) {
  return ref.watch(sellerApiProvider).todayReport();
});

final salesReportProvider = FutureProvider.autoDispose<Map<String, dynamic>>((
  ref,
) async {
  final days = ref.watch(reportRangeProvider);
  final r = _rangeForDays(days);
  return ref
      .watch(sellerApiProvider)
      .salesReport(from: r.from, to: r.to, groupBy: 'day');
});

final topProductsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
      final days = ref.watch(reportRangeProvider);
      final r = _rangeForDays(days);
      return ref
          .watch(sellerApiProvider)
          .topProductsReport(from: r.from, to: r.to);
    });

final statusBreakdownProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
      final days = ref.watch(reportRangeProvider);
      final r = _rangeForDays(days);
      return ref
          .watch(sellerApiProvider)
          .statusBreakdown(from: r.from, to: r.to);
    });

final insightsProvider = FutureProvider.autoDispose<Map<String, dynamic>>((
  ref,
) async {
  final days = ref.watch(reportRangeProvider);
  final r = _rangeForDays(days);
  return ref.watch(sellerApiProvider).productInsights(from: r.from, to: r.to);
});

class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final s = strings.valueOrNull;
    final range = ref.watch(reportRangeProvider);
    final today = ref.watch(todayReportProvider);
    final sales = ref.watch(salesReportProvider);
    final top = ref.watch(topProductsProvider);
    final status = ref.watch(statusBreakdownProvider);
    final insights = ref.watch(insightsProvider);
    final money = NumberFormat.decimalPattern();

    return FScaffold(
      header: SellerTopBar(
        showBack: true,
        title: strings.tr('reports'),
      ),
      childPad: false,
      child: RefreshIndicator(
        color: LaniColors.primary,
        onRefresh: () async {
          ref.invalidate(todayReportProvider);
          ref.invalidate(salesReportProvider);
          ref.invalidate(topProductsProvider);
          ref.invalidate(statusBreakdownProvider);
          ref.invalidate(insightsProvider);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            AsyncBody(
                async: today,
                onRetry: () => ref.invalidate(todayReportProvider),
                builder: (data) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LaniSectionTitle(strings.tr('today_sales')),
                      LaniStatsGrid(
                        children: [
                          LaniStatCard(
                            label: strings.tr('orders_count'),
                            value:
                                '${data['orders'] ?? data['totalOrders'] ?? 0}',
                            icon: FLucideIcons.receiptText,
                            tone: LaniTone.warning,
                          ),
                          LaniStatCard(
                            label: strings.tr('revenue'),
                            value: money.format(_asNum(data['revenueIqd'])),
                            icon: FLucideIcons.wallet,
                            tone: LaniTone.success,
                          ),
                          LaniStatCard(
                            label: strings.tr('status_PENDING'),
                            value: '${data['pending'] ?? 0}',
                            icon: FLucideIcons.hourglass,
                            tone: LaniTone.info,
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            const SizedBox(height: 16),
            SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    for (final d in [7, 30, 90])
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: LaniFilterChip(
                          label: strings.tr('days_n', {'n': '$d'}),
                          selected: range == d,
                          onSelected: (_) =>
                              ref.read(reportRangeProvider.notifier).state = d,
                        ),
                      ),
                  ],
                ),
            ),
            const SizedBox(height: 12),
            AsyncBody(
              async: sales,
              onRetry: () => ref.invalidate(salesReportProvider),
              builder: (data) {
                final series = (data['series'] as List? ?? [])
                    .whereType<Map>()
                    .map((e) => Map<String, dynamic>.from(e))
                    .toList();
                final spots = <FlSpot>[];
                for (var i = 0; i < series.length; i++) {
                  spots.add(
                    FlSpot(
                      i.toDouble(),
                      _asNum(series[i]['revenueIqd']).toDouble(),
                    ),
                  );
                }
                final aov = _asNum(data['aovIqd']).toDouble();
                return LaniPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LaniPanelHeader(
                        title: strings.tr('revenue'),
                        badge: LaniStatusBadge(
                          label: strings.tr('days_n', {'n': '$range'}),
                          tone: LaniTone.primary,
                        ),
                      ),
                      LaniStatsGrid(
                        children: [
                          LaniStatCard(
                            label: strings.tr('revenue'),
                            value: money.format(_asNum(data['revenueIqd'])),
                            icon: FLucideIcons.trendingUp,
                            tone: LaniTone.success,
                            embedded: true,
                          ),
                          LaniStatCard(
                            label: strings.tr('orders_count'),
                            value: '${data['totalOrders'] ?? 0}',
                            icon: FLucideIcons.shoppingBag,
                            tone: LaniTone.primary,
                            embedded: true,
                          ),
                          LaniStatCard(
                            label: strings.tr('aov'),
                            value: money.format(aov.round()),
                            icon: FLucideIcons.chartColumn,
                            tone: LaniTone.info,
                            embedded: true,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 200,
                        child: spots.length < 2
                            ? Center(
                                child: Text(
                                  strings.tr('empty'),
                                  style: TextStyle(color: LaniColors.textMuted),
                                ),
                              )
                            : Directionality(
                                textDirection: TextDirection.ltr,
                                child: Builder(
                                  builder: (context) {
                                    final peak = spots
                                        .map((s) => s.y)
                                        .fold<double>(
                                          0,
                                          (a, b) => a > b ? a : b,
                                        );
                                    final maxY = peak <= 0 ? 1.0 : peak * 1.15;
                                    final last = spots.length - 1;
                                    return LineChart(
                                      LineChartData(
                                        minX: 0,
                                        maxX: last.toDouble(),
                                        minY: 0,
                                        maxY: maxY,
                                        clipData: const FlClipData.none(),
                                        titlesData: FlTitlesData(
                                          show: true,
                                          topTitles: const AxisTitles(
                                            sideTitles: SideTitles(
                                              showTitles: false,
                                            ),
                                          ),
                                          rightTitles: const AxisTitles(
                                            sideTitles: SideTitles(
                                              showTitles: false,
                                            ),
                                          ),
                                          leftTitles: AxisTitles(
                                            sideTitles: SideTitles(
                                              showTitles: true,
                                              reservedSize: 36,
                                              interval: maxY / 3,
                                              getTitlesWidget: (value, meta) {
                                                if (value <= 0 ||
                                                    value >= maxY * 0.98) {
                                                  return const SizedBox.shrink();
                                                }
                                                final v = value.abs();
                                                final label = v >= 1000000
                                                    ? '${(value / 1000000).toStringAsFixed(1)}M'
                                                    : v >= 1000
                                                        ? '${(value / 1000).toStringAsFixed(0)}K'
                                                        : value
                                                            .round()
                                                            .toString();
                                                return Text(
                                                  label,
                                                  style: TextStyle(
                                                    fontSize: 9.5,
                                                    color: LaniColors.textMuted,
                                                    letterSpacing: 0,
                                                  ),
                                                  textAlign: TextAlign.right,
                                                );
                                              },
                                            ),
                                          ),
                                          bottomTitles: const AxisTitles(
                                            sideTitles: SideTitles(
                                              showTitles: false,
                                            ),
                                          ),
                                        ),
                                        borderData: FlBorderData(show: false),
                                        gridData: FlGridData(
                                          show: true,
                                          drawVerticalLine: false,
                                          horizontalInterval: maxY / 3,
                                          getDrawingHorizontalLine: (_) =>
                                              FlLine(
                                                color: LaniColors.border
                                                    .withValues(alpha: 0.4),
                                                strokeWidth: 1,
                                                dashArray: const [4, 6],
                                              ),
                                        ),
                                        lineTouchData: LineTouchData(
                                          touchTooltipData:
                                              LineTouchTooltipData(
                                                tooltipBorderRadius:
                                                    BorderRadius.circular(
                                                      AppTheme.radiusSm,
                                                    ),
                                                getTooltipColor: (_) =>
                                                    LaniColors.text,
                                                getTooltipItems: (touched) =>
                                                    touched.map((t) {
                                                      return LineTooltipItem(
                                                        money.format(
                                                          t.y.round(),
                                                        ),
                                                        const TextStyle(
                                                          color: Colors.white,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          fontSize: 12,
                                                          letterSpacing: 0,
                                                        ),
                                                      );
                                                    }).toList(),
                                              ),
                                        ),
                                        lineBarsData: [
                                          LineChartBarData(
                                            spots: spots,
                                            isCurved: true,
                                            curveSmoothness: 0.32,
                                            preventCurveOverShooting: true,
                                            color: LaniColors.primary,
                                            barWidth: 2.5,
                                            isStrokeCapRound: true,
                                            dotData: const FlDotData(
                                              show: false,
                                            ),
                                            belowBarData: BarAreaData(
                                              show: true,
                                              gradient: LinearGradient(
                                                begin: Alignment.topCenter,
                                                end: Alignment.bottomCenter,
                                                colors: [
                                                  LaniColors.primary.withValues(
                                                    alpha: 0.22,
                                                  ),
                                                  LaniColors.primary.withValues(
                                                    alpha: 0,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ),
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
            AsyncBody(
              async: status,
              onRetry: () => ref.invalidate(statusBreakdownProvider),
              builder: (items) {
                final total = items.fold<int>(
                  0,
                  (sum, e) =>
                      sum +
                      ((e['count'] is num) ? (e['count'] as num).toInt() : 0),
                );
                return LaniPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LaniPanelHeader(title: strings.tr('status_breakdown')),
                      if (items.isEmpty)
                        Text(
                          strings.tr('empty'),
                          style: TextStyle(color: LaniColors.textMuted),
                        )
                      else ...[
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final item in items)
                              LaniStatusBadge(
                                label:
                                    '${statusLabel(s, '${item['status']}')} · ${item['count'] ?? 0}',
                                tone: orderStatusTone('${item['status']}'),
                              ),
                          ],
                        ),
                        if (total > 0) ...[
                          const SizedBox(height: 14),
                          for (final item in items) ...[
                            _StatusBarRow(
                              label: statusLabel(s, '${item['status']}'),
                              count: (item['count'] is num)
                                  ? (item['count'] as num).toInt()
                                  : 0,
                              total: total,
                              tone: orderStatusTone('${item['status']}'),
                            ),
                            const SizedBox(height: 8),
                          ],
                        ],
                      ],
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
            AsyncBody(
              async: top,
              onRetry: () => ref.invalidate(topProductsProvider),
              builder: (items) {
                final shown = items.take(10).toList();
                return LaniPanel(
                  padding: shown.isEmpty
                      ? const EdgeInsets.all(16)
                      : const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LaniPanelHeader(title: strings.tr('top_products')),
                      if (shown.isEmpty)
                        Text(
                          strings.tr('empty'),
                          style: TextStyle(color: LaniColors.textMuted),
                        )
                      else
                        for (var i = 0; i < shown.length; i++)
                          LaniListRow(
                            leading: Container(
                              width: 32,
                              height: 32,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: laniToneBg(LaniTone.primary),
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                '${i + 1}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: LaniColors.primary,
                                  fontSize: 12,
                                  letterSpacing: 0,
                                ),
                              ),
                            ),
                            title: '${shown[i]['name'] ?? ''}',
                            subtitle:
                                'SKU ${shown[i]['sku'] ?? '—'} · '
                                '${strings.tr('orders_count')}: ${shown[i]['qty'] ?? 0}',
                            showDivider: i < shown.length - 1,
                            trailing: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerEnd,
                              child: Text(
                                money.format(_asNum(shown[i]['revenue'])),
                                maxLines: 1,
                                softWrap: false,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: LaniColors.text,
                                  letterSpacing: 0,
                                ),
                              ),
                            ),
                          ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
            AsyncBody(
              async: insights,
              onRetry: () => ref.invalidate(insightsProvider),
              builder: (data) {
                final totals = Map<String, dynamic>.from(
                  data['totals'] as Map? ?? {},
                );
                final conversion = totals['conversion'] is num
                    ? (totals['conversion'] as num).toDouble()
                    : 0.0;
                return LaniPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LaniPanelHeader(title: strings.tr('product_insights')),
                      LaniStatsGrid(
                        children: [
                          LaniStatCard(
                            label: strings.tr('views'),
                            value: '${totals['views'] ?? 0}',
                            icon: FLucideIcons.eye,
                            tone: LaniTone.info,
                            embedded: true,
                          ),
                          LaniStatCard(
                            label: strings.tr('clicks'),
                            value: '${totals['clicks'] ?? 0}',
                            icon: FLucideIcons.pointer,
                            tone: LaniTone.primary,
                            embedded: true,
                          ),
                          LaniStatCard(
                            label: strings.tr('conversion'),
                            value: '${(conversion * 100).toStringAsFixed(1)}%',
                            icon: FLucideIcons.percent,
                            tone: LaniTone.success,
                            embedded: true,
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBarRow extends StatelessWidget {
  const _StatusBarRow({
    required this.label,
    required this.count,
    required this.total,
    required this.tone,
  });

  final String label;
  final int count;
  final int total;
  final LaniTone tone;

  @override
  Widget build(BuildContext context) {
    final ratio = total > 0 ? count / total : 0.0;
    final fg = laniToneFg(tone);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: LaniColors.textSecondary,
                ),
              ),
            ),
            Text(
              '$count',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: SizedBox(
            height: 8,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: LaniColors.border),
                FractionallySizedBox(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: ratio.clamp(0.0, 1.0),
                  child: ColoredBox(color: fg),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
