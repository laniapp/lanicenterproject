import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/models/platform_dashboard.dart';
import 'package:lanicenter_admin/widgets/admin_hover.dart';

const _chartAnim = LaniMotion.normal;
const _chartCurve = LaniMotion.easeOut;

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
      switchKey: Object.hash(title, points.length, hasData),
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
                      color: LaniOcean.line.withValues(alpha: 0.55),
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
                            fontWeight: FontWeight.w600,
                            color: colors.mutedForeground,
                            fontFeatures: const [
                              FontFeature.tabularFigures(),
                            ],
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
                                fontWeight: FontWeight.w600,
                                color: colors.mutedForeground,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  lineTouchData: LineTouchData(
                    enabled: true,
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipColor: (_) => LaniStaff.primary,
                      getTooltipItems: (spots) => [
                        for (final s in spots)
                          LineTooltipItem(
                            '${s.y.toInt()}',
                            const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: [
                        for (var i = 0; i < points.length; i++)
                          FlSpot(i.toDouble(), points[i].count.toDouble()),
                      ],
                      isCurved: true,
                      curveSmoothness: 0.28,
                      color: LaniStaff.primary,
                      barWidth: 3,
                      isStrokeCapRound: true,
                      dotData: const FlDotData(show: false),
                      belowBarData: BarAreaData(
                        show: true,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            LaniStaff.primary.withValues(alpha: 0.22),
                            LaniStaff.primary.withValues(alpha: 0.02),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                duration: _chartAnim,
                curve: _chartCurve,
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

  /// Soft staff rose family — no rainbow chrome.
  static const _colors = [
    LaniStaff.primary,
    Color(0xFFFB7185),
    Color(0xFFF43F5E),
    LaniOcean.success,
    LaniOcean.sky,
    LaniOcean.warning,
    LaniOcean.muted,
  ];

  @override
  Widget build(BuildContext context) {
    final total = items.fold<int>(0, (a, b) => a + b.count);
    return _ChartCard(
      title: title,
      switchKey: Object.hash(title, total, items.length),
      child: total == 0
          ? _EmptyChart(emptyLabel)
          : SizedBox(
              height: 200,
              child: Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: PieChart(
                      PieChartData(
                        sectionsSpace: 3,
                        centerSpaceRadius: 40,
                        startDegreeOffset: -90,
                        sections: [
                          for (var i = 0; i < items.length; i++)
                            if (items[i].count > 0)
                              PieChartSectionData(
                                value: items[i].count.toDouble(),
                                title: '${items[i].count}',
                                color: _colors[i % _colors.length],
                                radius: 44,
                                titleStyle: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  fontFeatures: [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                        ],
                      ),
                      duration: _chartAnim,
                      curve: _chartCurve,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 6,
                    child: ListView(
                      children: [
                        for (var i = 0; i < items.length; i++)
                          LaniFadeRise(
                            delay: Duration(milliseconds: 40 * i.clamp(0, 8)),
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                children: [
                                  AnimatedContainer(
                                    duration: LaniMotion.fast,
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: _colors[i % _colors.length],
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      items[i].status,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${items[i].count}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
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
      switchKey: Object.hash(title, items.length, maxY),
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
                      color: LaniOcean.line.withValues(alpha: 0.55),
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
                            fontWeight: FontWeight.w600,
                            color: colors.mutedForeground,
                            fontFeatures: const [
                              FontFeature.tabularFigures(),
                            ],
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
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: colors.mutedForeground,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barTouchData: BarTouchData(
                    enabled: true,
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => LaniStaff.primary,
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        return BarTooltipItem(
                          '${rod.toY.toInt()}',
                          const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        );
                      },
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
                            width: 20,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(8),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                duration: _chartAnim,
                curve: _chartCurve,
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
      switchKey: Object.hash(title, points.length, hasData),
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
                  lineTouchData: LineTouchData(
                    enabled: true,
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipColor: (_) => LaniStaff.primary,
                    ),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: [
                        for (var i = 0; i < points.length; i++)
                          FlSpot(i.toDouble(), points[i].count.toDouble()),
                      ],
                      isCurved: true,
                      curveSmoothness: 0.28,
                      color: LaniStaff.primary,
                      barWidth: 2.5,
                      isStrokeCapRound: true,
                      dotData: const FlDotData(show: false),
                      belowBarData: BarAreaData(
                        show: true,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            LaniStaff.primary.withValues(alpha: 0.2),
                            LaniStaff.primary.withValues(alpha: 0.02),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                duration: _chartAnim,
                curve: _chartCurve,
              ),
            ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.title,
    required this.switchKey,
    required this.child,
  });

  final String title;
  final Object switchKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    return AdminHover(
      borderRadius: BorderRadius.circular(LaniSpace.radiusMd),
      idleColor: Colors.transparent,
      hoverColor: Colors.transparent,
      scaleOnHover: 1.01,
      liftOnHover: 1,
      cursor: SystemMouseCursors.basic,
      child: LaniPanel(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                    color: colors.foreground,
                  ),
            ),
            const SizedBox(height: 14),
            AnimatedSwitcher(
              duration: LaniMotion.normal,
              switchInCurve: LaniMotion.easeOut,
              switchOutCurve: LaniMotion.easeOut,
              child: KeyedSubtree(
                key: ValueKey(switchKey),
                child: child,
              ),
            ),
          ],
        ),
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
            fontWeight: FontWeight.w600,
            height: 1.35,
          ),
        ),
      ),
    );
  }
}
