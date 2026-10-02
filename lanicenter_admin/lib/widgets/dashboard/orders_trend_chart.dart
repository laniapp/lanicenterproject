import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/models/platform_dashboard.dart';

class OrdersTrendChart extends StatelessWidget {
  const OrdersTrendChart({
    super.key,
    required this.title,
    required this.emptyLabel,
    required this.points,
  });

  final String title;
  final String emptyLabel;
  final List<OrdersDayPoint> points;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final hasData = points.any((p) => p.count > 0 || p.gmvIqd > 0);
    return _ChartCard(
      title: title,
      child: !hasData
          ? _EmptyChart(emptyLabel)
          : SizedBox(
              height: 200,
              child: LineChart(
                LineChartData(
                  minY: 0,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => FlLine(
                      color: colors.border.withValues(alpha: 0.7),
                      strokeWidth: 1,
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 32,
                        getTitlesWidget: (v, _) => Text(
                          v.toInt().toString(),
                          style: TextStyle(
                            fontSize: 10,
                            color: colors.mutedForeground,
                          ),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        interval: (points.length / 5).clamp(1, 14).toDouble(),
                        getTitlesWidget: (v, meta) {
                          final i = v.toInt();
                          if (i < 0 || i >= points.length) {
                            return const SizedBox.shrink();
                          }
                          final d = points[i].date;
                          final short =
                              d.length >= 10 ? d.substring(5, 10) : d;
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              short,
                              style: TextStyle(
                                fontSize: 9,
                                color: colors.mutedForeground,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: [
                        for (var i = 0; i < points.length; i++)
                          FlSpot(i.toDouble(), points[i].count.toDouble()),
                      ],
                      isCurved: true,
                      color: LaniStaff.primary,
                      barWidth: 2.5,
                      dotData: const FlDotData(show: false),
                      belowBarData: BarAreaData(
                        show: true,
                        color: LaniStaff.primary.withValues(alpha: 0.12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class StatusMixChart extends StatelessWidget {
  const StatusMixChart({
    super.key,
    required this.title,
    required this.emptyLabel,
    required this.items,
  });

  final String title;
  final String emptyLabel;
  final List<StatusCount> items;

  // Chart series only — keep Ocean primary first; extra accents must not
  // read as purple/indigo (too close to buyer Ocean blue).
  static const _colors = [
    LaniStaff.primary,
    LaniOcean.success,
    LaniOcean.sky,
    LaniOcean.warning,
    LaniOcean.danger,
    LaniOcean.muted,
    Color(0xFFDB2777), // rose — warm, not blue-adjacent
  ];

  @override
  Widget build(BuildContext context) {
    final total = items.fold<int>(0, (a, b) => a + b.count);
    return _ChartCard(
      title: title,
      child: total == 0
          ? _EmptyChart(emptyLabel)
          : SizedBox(
              height: 200,
              child: Row(
                children: [
                  Expanded(
                    child: PieChart(
                      PieChartData(
                        sectionsSpace: 2,
                        centerSpaceRadius: 36,
                        sections: [
                          for (var i = 0; i < items.length; i++)
                            PieChartSectionData(
                              value: items[i].count.toDouble(),
                              title: items[i].count > 0
                                  ? '${items[i].count}'
                                  : '',
                              color: _colors[i % _colors.length],
                              radius: 42,
                              titleStyle: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ListView(
                      children: [
                        for (var i = 0; i < items.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: _colors[i % _colors.length],
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    items[i].status,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ),
                                Text(
                                  '${items[i].count}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class PaymentMixChart extends StatelessWidget {
  const PaymentMixChart({
    super.key,
    required this.title,
    required this.emptyLabel,
    required this.items,
  });

  final String title;
  final String emptyLabel;
  final List<MethodCount> items;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final maxY = items.fold<int>(0, (a, b) => a > b.count ? a : b.count);
    return _ChartCard(
      title: title,
      child: items.isEmpty || maxY == 0
          ? _EmptyChart(emptyLabel)
          : SizedBox(
              height: 200,
              child: BarChart(
                BarChartData(
                  maxY: (maxY * 1.15).ceilToDouble(),
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => FlLine(
                      color: colors.border.withValues(alpha: 0.7),
                      strokeWidth: 1,
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 28,
                        getTitlesWidget: (v, _) => Text(
                          v.toInt().toString(),
                          style: TextStyle(
                            fontSize: 10,
                            color: colors.mutedForeground,
                          ),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (v, _) {
                          final i = v.toInt();
                          if (i < 0 || i >= items.length) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              items[i].method,
                              style: TextStyle(
                                fontSize: 10,
                                color: colors.mutedForeground,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < items.length; i++)
                      BarChartGroupData(
                        x: i,
                        barRods: [
                          BarChartRodData(
                            toY: items[i].count.toDouble(),
                            color: LaniStaff.primary,
                            width: 18,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
    );
  }
}

class SellersTrendChart extends StatelessWidget {
  const SellersTrendChart({
    super.key,
    required this.title,
    required this.emptyLabel,
    required this.points,
  });

  final String title;
  final String emptyLabel;
  final List<OrgDayCount> points;

  @override
  Widget build(BuildContext context) {
    final hasData = points.any((p) => p.count > 0);
    return _ChartCard(
      title: title,
      child: !hasData
          ? _EmptyChart(emptyLabel)
          : SizedBox(
              height: 160,
              child: LineChart(
                LineChartData(
                  minY: 0,
                  gridData: const FlGridData(show: false),
                  borderData: FlBorderData(show: false),
                  titlesData: const FlTitlesData(show: false),
                  lineBarsData: [
                    LineChartBarData(
                      spots: [
                        for (var i = 0; i < points.length; i++)
                          FlSpot(i.toDouble(), points[i].count.toDouble()),
                      ],
                      isCurved: true,
                      color: LaniOcean.sky,
                      barWidth: 2,
                      dotData: const FlDotData(show: false),
                      belowBarData: BarAreaData(
                        show: true,
                        color: LaniOcean.sky.withValues(alpha: 0.12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    return LaniPanel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.foreground,
                ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _EmptyChart extends StatelessWidget {
  const _EmptyChart(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 160,
      child: Center(
        child: Text(
          label,
          style: TextStyle(
            color: context.theme.colors.mutedForeground,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}
