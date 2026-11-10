import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/models/platform_dashboard.dart';
import 'package:lanicenter_admin/widgets/admin_hover.dart';

const _drawIn = LaniMotion.dramatic;
const _drawCurve = LaniMotion.easeOut;

List<TouchedSpotIndicatorData> _softTouchedIndicators(
  LineChartBarData barData,
  List<int> spotIndexes,
) {
  return [
    for (final _ in spotIndexes)
      TouchedSpotIndicatorData(
        FlLine(
          color: LaniStaff.primary.withValues(alpha: 0.18),
          strokeWidth: 1.5,
        ),
        FlDotData(
          show: true,
          getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
            radius: 5.5,
            color: LaniStaff.primary,
            strokeWidth: 3,
            strokeColor: Colors.white,
          ),
        ),
      ),
  ];
}

LineTouchTooltipData _softLineTooltip({
  required List<LineTooltipItem> Function(List<LineBarSpot> spots) items,
}) {
  return LineTouchTooltipData(
    getTooltipColor: (_) => LaniStaff.primary,
    tooltipPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    tooltipMargin: 14,
    fitInsideHorizontally: true,
    fitInsideVertically: true,
    getTooltipItems: items,
  );
}

/// Plays grow-in once per [dataKey] so fl_chart's duration is visible.
class _ChartGrow extends StatefulWidget {
  const _ChartGrow({
    required this.dataKey,
    required this.builder,
  });

  final Object dataKey;
  final Widget Function(BuildContext context, bool grown) builder;

  @override
  State<_ChartGrow> createState() => _ChartGrowState();
}

class _ChartGrowState extends State<_ChartGrow> {
  bool _grown = false;
  Object? _lastKey;

  @override
  void initState() {
    super.initState();
    _lastKey = widget.dataKey;
    _scheduleGrow();
  }

  @override
  void didUpdateWidget(covariant _ChartGrow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.dataKey != _lastKey) {
      _lastKey = widget.dataKey;
      _grown = false;
      _scheduleGrow();
    }
  }

  void _scheduleGrow() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _grown) return;
      setState(() => _grown = true);
    });
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _grown);
}

class OrdersTrendChart extends StatelessWidget {
  const OrdersTrendChart({
    super.key,
    required this.title,
    required this.emptyLabel,
    required this.points,
    this.entranceDelay = Duration.zero,
  });

  final String title;
  final String emptyLabel;
  final List<OrdersDayPoint> points;
  final Duration entranceDelay;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final hasData = points.any((p) => p.count > 0 || p.gmvIqd > 0);
    final dataKey = Object.hash(
      title,
      points.length,
      hasData,
      points.isEmpty ? 0 : points.last.count,
    );
    return _ChartCard(
      title: title,
      entranceDelay: entranceDelay,
      child: !hasData
          ? _EmptyChart(emptyLabel)
          : _ChartGrow(
              dataKey: dataKey,
              builder: (context, grown) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 8, 4),
                  child: SizedBox(
                    height: 212,
                    child: LineChart(
                      LineChartData(
                        minY: 0,
                        gridData: FlGridData(
                          show: true,
                          drawVerticalLine: false,
                          horizontalInterval: null,
                          getDrawingHorizontalLine: (_) => FlLine(
                            color: LaniOcean.line.withValues(alpha: 0.4),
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
                              reservedSize: 36,
                              getTitlesWidget: (v, _) => Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  end: 6,
                                ),
                                child: Text(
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
                          ),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 28,
                              interval:
                                  (points.length / 5).clamp(1, 14).toDouble(),
                              getTitlesWidget: (v, meta) {
                                final i = v.toInt();
                                if (i < 0 || i >= points.length) {
                                  return const SizedBox.shrink();
                                }
                                final d = points[i].date;
                                final short =
                                    d.length >= 10 ? d.substring(5, 10) : d;
                                return Padding(
                                  padding: const EdgeInsets.only(top: 10),
                                  child: Text(
                                    short,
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
                        lineTouchData: LineTouchData(
                          enabled: true,
                          getTouchedSpotIndicator: _softTouchedIndicators,
                          touchTooltipData: _softLineTooltip(
                            items: (spots) => [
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
                                FlSpot(
                                  i.toDouble(),
                                  grown ? points[i].count.toDouble() : 0,
                                ),
                            ],
                            isCurved: true,
                            curveSmoothness: 0.32,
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
                                  LaniStaff.primary.withValues(alpha: 0.2),
                                  LaniStaff.primary.withValues(alpha: 0.02),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      duration: _drawIn,
                      curve: _drawCurve,
                    ),
                  ),
                );
              },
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
    this.entranceDelay = Duration.zero,
  });

  final String title;
  final String emptyLabel;
  final List<StatusCount> items;
  final Duration entranceDelay;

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
    final dataKey = Object.hash(title, total, items.length);
    return _ChartCard(
      title: title,
      entranceDelay: entranceDelay,
      child: total == 0
          ? _EmptyChart(emptyLabel)
          : _ChartGrow(
              dataKey: dataKey,
              builder: (context, grown) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
                  child: SizedBox(
                    height: 212,
                    child: Row(
                      children: [
                        Expanded(
                          flex: 5,
                          child: PieChart(
                            PieChartData(
                              sectionsSpace: 4,
                              centerSpaceRadius: 44,
                              startDegreeOffset: -90,
                              sections: [
                                for (var i = 0; i < items.length; i++)
                                  if (items[i].count > 0)
                                    PieChartSectionData(
                                      value: grown
                                          ? items[i].count.toDouble()
                                          : 0.01,
                                      title: grown ? '${items[i].count}' : '',
                                      color: _colors[i % _colors.length],
                                      radius: grown ? 46 : 28,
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
                            duration: _drawIn,
                            curve: _drawCurve,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          flex: 6,
                          child: ListView(
                            padding: const EdgeInsetsDirectional.only(end: 4),
                            children: [
                              for (var i = 0; i < items.length; i++)
                                LaniFadeRise(
                                  delay: Duration(
                                    milliseconds: 50 + 45 * i.clamp(0, 8),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 10,
                                          height: 10,
                                          decoration: BoxDecoration(
                                            color: _colors[i % _colors.length],
                                            borderRadius:
                                                BorderRadius.circular(99),
                                            boxShadow:
                                                LaniSurfaces.elevationSoft,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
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
              },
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
    this.entranceDelay = Duration.zero,
  });

  final String title;
  final String emptyLabel;
  final List<MethodCount> items;
  final Duration entranceDelay;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final maxY = items.fold<int>(0, (a, b) => a > b.count ? a : b.count);
    final dataKey = Object.hash(title, items.length, maxY);
    return _ChartCard(
      title: title,
      entranceDelay: entranceDelay,
      child: items.isEmpty || maxY == 0
          ? _EmptyChart(emptyLabel)
          : _ChartGrow(
              dataKey: dataKey,
              builder: (context, grown) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 8, 4),
                  child: SizedBox(
                    height: 212,
                    child: BarChart(
                      BarChartData(
                        maxY: (maxY * 1.2).ceilToDouble(),
                        gridData: FlGridData(
                          show: true,
                          drawVerticalLine: false,
                          getDrawingHorizontalLine: (_) => FlLine(
                            color: LaniOcean.line.withValues(alpha: 0.4),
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
                              reservedSize: 36,
                              getTitlesWidget: (v, _) => Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  end: 6,
                                ),
                                child: Text(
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
                          ),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 28,
                              getTitlesWidget: (v, _) {
                                final i = v.toInt();
                                if (i < 0 || i >= items.length) {
                                  return const SizedBox.shrink();
                                }
                                return Padding(
                                  padding: const EdgeInsets.only(top: 10),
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
                            tooltipPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            getTooltipItem:
                                (group, groupIndex, rod, rodIndex) {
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
                                  toY: grown
                                      ? items[i].count.toDouble()
                                      : 0,
                                  color: LaniStaff.primary,
                                  width: 22,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(10),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                      duration: _drawIn,
                      curve: _drawCurve,
                    ),
                  ),
                );
              },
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
    this.entranceDelay = Duration.zero,
  });

  final String title;
  final String emptyLabel;
  final List<OrgDayCount> points;
  final Duration entranceDelay;

  @override
  Widget build(BuildContext context) {
    final hasData = points.any((p) => p.count > 0);
    final dataKey = Object.hash(
      title,
      points.length,
      hasData,
      points.isEmpty ? 0 : points.last.count,
    );
    return _ChartCard(
      title: title,
      entranceDelay: entranceDelay,
      child: !hasData
          ? _EmptyChart(emptyLabel)
          : _ChartGrow(
              dataKey: dataKey,
              builder: (context, grown) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                  child: SizedBox(
                    height: 188,
                    child: LineChart(
                      LineChartData(
                        minY: 0,
                        gridData: const FlGridData(show: false),
                        borderData: FlBorderData(show: false),
                        titlesData: const FlTitlesData(show: false),
                        lineTouchData: LineTouchData(
                          enabled: true,
                          getTouchedSpotIndicator: _softTouchedIndicators,
                          touchTooltipData: _softLineTooltip(
                            items: (spots) => [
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
                                FlSpot(
                                  i.toDouble(),
                                  grown ? points[i].count.toDouble() : 0,
                                ),
                            ],
                            isCurved: true,
                            curveSmoothness: 0.32,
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
                      duration: _drawIn,
                      curve: _drawCurve,
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.title,
    required this.child,
    this.entranceDelay = Duration.zero,
  });

  final String title;
  final Widget child;
  final Duration entranceDelay;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    return LaniFadeRise(
      delay: entranceDelay,
      duration: LaniMotion.slow,
      offset: 0.04,
      child: AdminHover(
        borderRadius: BorderRadius.circular(LaniSpace.radiusMd),
        idleColor: Colors.transparent,
        hoverColor: Colors.transparent,
        scaleOnHover: 1.012,
        liftOnHover: 2,
        cursor: SystemMouseCursors.basic,
        child: LaniPanel(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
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
              const SizedBox(height: 16),
              child,
            ],
          ),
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
      height: 180,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: context.theme.colors.mutedForeground,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              height: 1.35,
            ),
          ),
        ),
      ),
    );
  }
}
