import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:lani_pos/providers/report_provider.dart';
import 'package:lani_pos/providers/settings_provider.dart';
import 'package:lani_pos/widgets/report_filter_bar.dart';
import '../../../helpers/app_localizations.dart';
import '../../../helpers/csv_helper.dart';
import '../../../helpers/safe_date_format.dart';

class SalesProfitTab extends StatefulWidget {
  const SalesProfitTab({super.key});

  @override
  State<SalesProfitTab> createState() => _SalesProfitTabState();
}

class _SalesProfitTabState extends State<SalesProfitTab> {
  DateTimeRange? _dateRange;
  String _searchQuery = '';
  int? _sortColumnIndex;
  bool _sortAscending = false;
  String _chartMode = 'week'; // 'day', 'week', 'month'
  DateTime? _selectedDay;
  DateTime? _selectedMonth;

  int _getDaysInRange(DateTimeRange range) => range.end.difference(range.start).inDays + 1;


  List<MapEntry<dynamic, double>> _getChartProfits(List sales, ReportProvider reportProvider) {
    if (_chartMode == 'day' && _selectedDay != null) {
      // Group by hour for selected day
      final Map<int, double> profitMap = {for (var h = 0; h < 24; h++) h: 0.0};
      for (final sale in sales) {
        if (sale.date.year == _selectedDay!.year && sale.date.month == _selectedDay!.month && sale.date.day == _selectedDay!.day) {
          profitMap[sale.date.hour] = profitMap[sale.date.hour]! + (sale.totalAmount - sale.discount);
        }
      }
      return profitMap.entries.toList();
    } else if (_chartMode == 'week' && _dateRange != null) {
      // Group by day for selected week
      final days = _getDaysInRange(_dateRange!);
      final Map<DateTime, double> profitMap = {};
      for (int i = 0; i < days; i++) {
        final day = _dateRange!.start.add(Duration(days: i));
        profitMap[DateTime(day.year, day.month, day.day)] = 0.0;
      }
      for (final sale in sales) {
        final date = DateTime(sale.date.year, sale.date.month, sale.date.day);
        if (profitMap.containsKey(date)) {
          profitMap[date] = profitMap[date]! + (sale.totalAmount - sale.discount);
        }
      }
      return profitMap.entries.toList();
    } else if (_chartMode == 'month' && _selectedMonth != null) {
      // Group by day for selected month
      final daysInMonth = DateUtils.getDaysInMonth(_selectedMonth!.year, _selectedMonth!.month);
      final Map<DateTime, double> profitMap = {};
      for (int i = 1; i <= daysInMonth; i++) {
        profitMap[DateTime(_selectedMonth!.year, _selectedMonth!.month, i)] = 0.0;
      }
      for (final sale in sales) {
        if (sale.date.year == _selectedMonth!.year && sale.date.month == _selectedMonth!.month) {
          final date = DateTime(sale.date.year, sale.date.month, sale.date.day);
          profitMap[date] = profitMap[date]! + (sale.totalAmount - sale.discount);
        }
      }
      return profitMap.entries.toList();
    }
    return [];
  }

  List filteredAndSearched(List sales) {
    if (_searchQuery.isEmpty) return sales;
    return sales.where((inv) {
      return inv.id.toLowerCase().contains(_searchQuery.toLowerCase()) ||
        (inv.customerName?.toLowerCase() ?? '').contains(_searchQuery.toLowerCase());
    }).toList();
  }

  void _onSort(int columnIndex, bool ascending, List sales, ReportProvider reportProvider) {
    setState(() {
      _sortColumnIndex = columnIndex;
      _sortAscending = ascending;
      switch (columnIndex) {
        case 0:
          sales.sort((a, b) => ascending ? a.id.compareTo(b.id) : b.id.compareTo(a.id));
          break;
        case 1:
          sales.sort((a, b) => ascending ? a.customerName.compareTo(b.customerName) : b.customerName.compareTo(a.customerName));
          break;
        case 2:
          sales.sort((a, b) => ascending ? a.date.compareTo(b.date) : b.date.compareTo(a.date));
          break;
        case 3:
          sales.sort((a, b) => ascending ? (a.totalAmount - a.discount).compareTo(b.totalAmount - b.discount) : (b.totalAmount - b.discount).compareTo(a.totalAmount - a.discount));
          break;
      }
    });
  }

  Future<void> _showExportDialog(List sales, BuildContext context, ReportProvider reportProvider, SettingsProvider settings) async {
    final loc = AppLocalizations.of(context);
    final columns = [
      {'key': 'id', 'label': loc?.translate('invoice_number') ?? 'Invoice ID'},
      {'key': 'customerName', 'label': loc?.translate('customer_name') ?? 'Customer'},
      {'key': 'date', 'label': loc?.translate('date') ?? 'Date'},
      {'key': 'amount', 'label': loc?.translate('total_sales_display') ?? 'Total Sales'},
    ];
    final selected = Set<String>.from(columns.map((c) => c['key']!));
    final result = await showDialog<Set<String>>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(loc?.translate('select_columns_export') ?? 'Select columns to export'),
          content: SizedBox(
            width: 300,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final col in columns)
                  CheckboxListTile(
                    value: selected.contains(col['key']),
                    title: Text(col['label']!),
                    onChanged: (checked) {
                      if (checked == true) {
                        selected.add(col['key']!);
                      } else {
                        selected.remove(col['key']!);
                      }
                      (ctx as Element).markNeedsBuild();
                    },
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              child: Text(loc?.translate('cancel') ?? 'Cancel'),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
            ElevatedButton(
              child: Text(loc?.translate('export') ?? 'Export'),
              onPressed: () => Navigator.of(ctx).pop(Set<String>.from(selected)),
            ),
          ],
        );
      },
    );
    if (!mounted) return;
    if (result == null || result.isEmpty) return;
    // Prepare data for CSV export
    final rows = [
      [
        if (result.contains('id')) loc?.translate('invoice_number') ?? 'Invoice ID',
        if (result.contains('customerName')) loc?.translate('customer_name') ?? 'Customer',
        if (result.contains('date')) loc?.translate('date') ?? 'Date',
        if (result.contains('amount')) loc?.translate('total_sales_display') ?? 'Total Sales',
      ],
      for (final invoice in sales)
        [
          if (result.contains('id')) invoice.id,
          if (result.contains('customerName')) invoice.customerName,
          if (result.contains('date')) SafeDateFormat.date(invoice.date),
          if (result.contains('amount')) '${NumberFormat("#,##0").format(invoice.totalAmount - invoice.discount)} ${settings.currencySymbol}',
        ]
    ];
  await CsvHelper.exportCustomRows(rows, this.context, filePrefix: 'sales_profit');
  }

  void _showSaleDetailDialog(BuildContext context, dynamic invoice, ReportProvider reportProvider, SettingsProvider settings) {
    final loc = AppLocalizations.of(context);
    final currencyFormat = NumberFormat("#,##0");
    final saleAmount = invoice.totalAmount - invoice.discount;
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text('${loc?.translate('invoice_number') ?? 'Invoice ID'}: ${invoice.id}'),
          content: SizedBox(
            width: 350,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${loc?.translate('customer_name') ?? 'Customer'}: ${invoice.customerName}'),
                Text('${loc?.translate('date') ?? 'Date'}: ${SafeDateFormat.date(invoice.date)}'),
                Text('${loc?.translate('total_sales_display') ?? 'Total Sales'}: ${currencyFormat.format(saleAmount)} ${settings.currencySymbol}', style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                Text(loc?.translate('products') ?? 'Products', style: const TextStyle(fontWeight: FontWeight.bold)),
                const Divider(),
                if (invoice.items != null && invoice.items.isNotEmpty)
                  SizedBox(
                    height: 120,
                    child: ListView.builder(
                      itemCount: invoice.items.length,
                      itemBuilder: (ctx, i) {
                        final item = invoice.items[i];
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(item.productName),
                          subtitle: Text('${loc?.translate('qty') ?? 'Qty'}: ${item.quantity}'),
                          trailing: Text('${currencyFormat.format(item.salePrice)} ${settings.currencySymbol}'),
                        );
                      },
                    ),
                  )
                else
                  Text(loc?.translate('no_data_available') ?? 'No data available'),
              ],
            ),
          ),
          actions: [
            TextButton(
              child: Text(loc?.translate('close') ?? 'Close'),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ],
        );
      },
    );
  }

  void _pickDay(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDay ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (!mounted) return;
    if (picked != null) setState(() => _selectedDay = picked);
  }

  void _pickMonth(BuildContext context) async {
    final now = DateTime.now();
    final initialDate = _selectedMonth ?? DateTime(now.year, now.month);
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (ctx) {
        int selectedYear = initialDate.year;
        int selectedMonth = initialDate.month;
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text(AppLocalizations.of(context)?.translate('select_month') ?? 'Select Month'),
              content: SizedBox(
                width: 320,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.arrow_left),
                          onPressed: selectedYear > 2023
                              ? () => setState(() => selectedYear--)
                              : null,
                        ),
                        Text('$selectedYear', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        IconButton(
                          icon: const Icon(Icons.arrow_right),
                          onPressed: selectedYear < now.year || (selectedYear == now.year && selectedMonth < now.month)
                              ? () => setState(() => selectedYear++)
                              : null,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    GridView.builder(
                      shrinkWrap: true,
                      itemCount: 12,
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 1.8,
                      ),
                      itemBuilder: (context, i) {
                        final monthNum = i + 1;
                        final isDisabled = (selectedYear == now.year && monthNum > now.month) ||
                          (selectedYear == 2020 && monthNum < 1);
                        return ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: monthNum == selectedMonth && selectedYear == initialDate.year
                                ? Theme.of(context).colorScheme.primary
                                : null,
                            foregroundColor: Colors.white,
                            textStyle: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          onPressed: isDisabled
                              ? null
                              : () {
                                  Navigator.of(context).pop(DateTime(selectedYear, monthNum));
                                },
                          child: Text(monthNum.toString().padLeft(2, '0')),
                        );
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  child: Text(AppLocalizations.of(context)?.translate('cancel') ?? 'Cancel'),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            );
          },
        );
      },
    );
    if (!mounted) return;
    if (picked != null) setState(() => _selectedMonth = DateTime(picked.year, picked.month));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final now = DateTime.now();
    if (_chartMode == 'day' && _selectedDay == null) {
      _selectedDay = DateTime(now.year, now.month, now.day);
    }
    if (_chartMode == 'week' && _dateRange == null) {
      final startOfWeek = now.subtract(Duration(days: now.weekday - 1));
      final endOfWeek = startOfWeek.add(const Duration(days: 6));
      _dateRange = DateTimeRange(start: startOfWeek, end: endOfWeek);
    }
    if (_chartMode == 'month' && _selectedMonth == null) {
      _selectedMonth = DateTime(now.year, now.month);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reportProvider = Provider.of<ReportProvider>(context);
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final currencyFormat = NumberFormat("#,##0");
    final loc = AppLocalizations.of(context);
    final filteredSales = reportProvider.getFilteredSales(_dateRange);
    final totalSales = filteredSales.fold<double>(0.0, (sum, inv) => sum + (inv.totalAmount - inv.discount));
  // Removed unused dailyProfits variable
    final searchedSales = filteredAndSearched(filteredSales);
    return Column(
      children: [
        ReportFilterBar(
          onDateRangeChanged: (dateRange) {
            setState(() {
              _dateRange = dateRange;
            });
          },
        ),
        // Add chart mode toggle and date/month pickers
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Text(loc?.translate('sales_report') ?? 'Sales Report', style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              ToggleButtons(
                isSelected: [
                  _chartMode == 'day',
                  _chartMode == 'week',
                  _chartMode == 'month',
                ],
                onPressed: (idx) {
                  setState(() {
                    if (idx == 0) {
                      _chartMode = 'day';
                      if (_selectedDay == null) {
                        final now = DateTime.now();
                        _selectedDay = DateTime(now.year, now.month, now.day);
                      }
                    }
                    if (idx == 1) {
                      _chartMode = 'week';
                      if (_dateRange == null) {
                        final now = DateTime.now();
                        final startOfWeek = now.subtract(Duration(days: now.weekday - 1));
                        final endOfWeek = startOfWeek.add(const Duration(days: 6));
                        _dateRange = DateTimeRange(start: startOfWeek, end: endOfWeek);
                      }
                    }
                    if (idx == 2) {
                      _chartMode = 'month';
                      if (_selectedMonth == null) {
                        final now = DateTime.now();
                        _selectedMonth = DateTime(now.year, now.month);
                      }
                    }
                  });
                },
                children: [
                  Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Text(loc?.translate('day') ?? 'Day')),
                  Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Text(loc?.translate('week') ?? 'Week')),
                  Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Text(loc?.translate('month') ?? 'Month')),
                ],
              ),
              const SizedBox(width: 8),
              if (_chartMode == 'day')
                OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_today, size: 18),
                  label: Text(_selectedDay != null ? SafeDateFormat.date(_selectedDay!) : (loc?.translate('select_day') ?? 'Select Day')),
                  onPressed: () => _pickDay(context),
                ),
              if (_chartMode == 'week')
                OutlinedButton.icon(
                  icon: const Icon(Icons.date_range, size: 18),
                  label: Text(_dateRange != null
                      ? '${_dateRange!.start.year.toString().padLeft(4, '0')}/'
                        '${_dateRange!.start.month.toString().padLeft(2, '0')}/'
                        '${_dateRange!.start.day.toString().padLeft(2, '0')} - '
                        '${_dateRange!.end.year.toString().padLeft(4, '0')}/'
                        '${_dateRange!.end.month.toString().padLeft(2, '0')}/'
                        '${_dateRange!.end.day.toString().padLeft(2, '0')}'
                      : (loc?.translate('select_date_range') ?? 'Select Date Range')),
                  onPressed: () async {
                    final today = DateTime.now();
                    DateTimeRange? initialRange = _dateRange;
                    // Ensure initialDateRange.end does not exceed today
                    if (initialRange != null && initialRange.end.isAfter(today)) {
                      initialRange = DateTimeRange(start: initialRange.start, end: today);
                    }
                    final picked = await showDateRangePicker(
                      context: context,
                      initialDateRange: initialRange,
                      firstDate: DateTime(2020),
                      lastDate: today,
                    );
                    if (picked != null) setState(() => _dateRange = picked);
                  },
                ),
              if (_chartMode == 'month')
                OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_month, size: 18),
                  label: Text(_selectedMonth != null ?
                    // Show month as number (e.g., 2025-08)
                    '${_selectedMonth!.year}-${_selectedMonth!.month.toString().padLeft(2, '0')}'
                    : (loc?.translate('select_month') ?? 'Select Month')),
                  onPressed: () => _pickMonth(context),
                ),
            ],
          ),
        ),
        // Use _getChartProfits directly for the chart
        if (_chartMode == 'day' && _selectedDay != null && _getChartProfits(filteredSales, reportProvider).isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SizedBox(
              height: 180,
              child: Card(
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: LineChart(
                          LineChartData(
                            gridData: FlGridData(show: true, drawVerticalLine: false),
                            borderData: FlBorderData(show: false),
                            titlesData: FlTitlesData(
                              leftTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  reservedSize: 40,
                                  getTitlesWidget: (value, meta) => Text(
                                    currencyFormat.format(value),
                                    style: const TextStyle(fontSize: 10),
                                  ),
                                ),
                              ),
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  getTitlesWidget: (value, meta) {
                                    final chartProfits = _getChartProfits(filteredSales, reportProvider);
                                    final idx = value.toInt();
                                    if (idx < 0 || idx >= chartProfits.length) return const SizedBox.shrink();
                                    final hour = chartProfits[idx].key;
                                    return Text('${hour.toString().padLeft(2, '0')}:00', style: const TextStyle(fontSize: 10));
                                  },
                                ),
                              ),
                              rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                            ),
                            minY: 0,
                            lineBarsData: [
                              LineChartBarData(
                                spots: [
                                  for (int i = 0; i < _getChartProfits(filteredSales, reportProvider).length; i++)
                                    FlSpot(i.toDouble(), _getChartProfits(filteredSales, reportProvider)[i].value)
                                ],
                                isCurved: true,
                                color: Colors.green,
                                barWidth: 3,
                                dotData: FlDotData(show: false),
                                belowBarData: BarAreaData(show: true, color: Colors.green.withOpacity(0.15)),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (_chartMode == 'week' && _dateRange != null && _getChartProfits(filteredSales, reportProvider).isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SizedBox(
              height: 180,
              child: Card(
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: LineChart(
                          LineChartData(
                            gridData: FlGridData(show: true, drawVerticalLine: false),
                            borderData: FlBorderData(show: false),
                            titlesData: FlTitlesData(
                              leftTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  reservedSize: 40,
                                  getTitlesWidget: (value, meta) => Text(
                                    currencyFormat.format(value),
                                    style: const TextStyle(fontSize: 10),
                                  ),
                                ),
                              ),
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  getTitlesWidget: (value, meta) {
                                    final chartProfits = _getChartProfits(filteredSales, reportProvider);
                                    final idx = value.toInt();
                                    if (idx < 0 || idx >= chartProfits.length) return const SizedBox.shrink();
                                    final date = chartProfits[idx].key;
                                    return Text(SafeDateFormat.short(date), style: const TextStyle(fontSize: 10));
                                  },
                                ),
                              ),
                              rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                            ),
                            minY: 0,
                            lineBarsData: [
                              LineChartBarData(
                                spots: [
                                  for (int i = 0; i < _getChartProfits(filteredSales, reportProvider).length; i++)
                                    FlSpot(i.toDouble(), _getChartProfits(filteredSales, reportProvider)[i].value)
                                ],
                                isCurved: true,
                                color: Colors.green,
                                barWidth: 3,
                                dotData: FlDotData(show: false),
                                belowBarData: BarAreaData(show: true, color: Colors.green.withOpacity(0.15)),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (_chartMode == 'month' && _selectedMonth != null && _getChartProfits(filteredSales, reportProvider).isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SizedBox(
              height: 180,
              child: Card(
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: LineChart(
                          LineChartData(
                            gridData: FlGridData(show: true, drawVerticalLine: false),
                            borderData: FlBorderData(show: false),
                            titlesData: FlTitlesData(
                              leftTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  reservedSize: 40,
                                  getTitlesWidget: (value, meta) => Text(
                                    currencyFormat.format(value),
                                    style: const TextStyle(fontSize: 10),
                                  ),
                                ),
                              ),
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  getTitlesWidget: (value, meta) {
                                    final chartProfits = _getChartProfits(filteredSales, reportProvider);
                                    final idx = value.toInt();
                                    if (idx < 0 || idx >= chartProfits.length) return const SizedBox.shrink();
                                    final date = chartProfits[idx].key;
                                    return Text(SafeDateFormat.short(date), style: const TextStyle(fontSize: 10));
                                  },
                                ),
                              ),
                              rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                            ),
                            minY: 0,
                            lineBarsData: [
                              LineChartBarData(
                                spots: [
                                  for (int i = 0; i < _getChartProfits(filteredSales, reportProvider).length; i++)
                                    FlSpot(i.toDouble(), _getChartProfits(filteredSales, reportProvider)[i].value)
                                ],
                                isCurved: true,
                                color: Colors.green,
                                barWidth: 3,
                                dotData: FlDotData(show: false),
                                belowBarData: BarAreaData(show: true, color: Colors.green.withOpacity(0.15)),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: loc?.translate('search') ?? 'Search',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    isDense: true,
                  ),
                  onChanged: (val) => setState(() => _searchQuery = val),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                icon: const Icon(Icons.download),
                label: Text(loc?.translate('export_csv') ?? loc?.translate('export') ?? 'Export CSV'),
                onPressed: () => _showExportDialog(searchedSales, context, reportProvider, settings),
                style: ElevatedButton.styleFrom(minimumSize: const Size(40, 40)),
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SingleChildScrollView(
              child: DataTable(
                sortColumnIndex: _sortColumnIndex,
                sortAscending: _sortAscending,
                columns: [
                  DataColumn(
                    label: Text(loc?.translate('invoice_number') ?? 'Invoice ID'),
                    onSort: (i, asc) => _onSort(i, asc, searchedSales, reportProvider),
                  ),
                  DataColumn(
                    label: Text(loc?.translate('customer_name') ?? 'Customer'),
                    onSort: (i, asc) => _onSort(i, asc, searchedSales, reportProvider),
                  ),
                  DataColumn(
                    label: Text(loc?.translate('date') ?? 'Date'),
                    onSort: (i, asc) => _onSort(i, asc, searchedSales, reportProvider),
                  ),
                  DataColumn(
                    label: Text(loc?.translate('total_sales_display') ?? 'Total Sales'),
                    numeric: true,
                    onSort: (i, asc) => _onSort(i, asc, searchedSales, reportProvider),
                  ),
                ],
                rows: [
                  for (final invoice in searchedSales)
                    DataRow(
                      cells: [
                        DataCell(Text(invoice.id)),
                        DataCell(Text(invoice.customerName)),
                        DataCell(Text(SafeDateFormat.date(invoice.date))),
                        DataCell(Text(
                          '${currencyFormat.format(invoice.totalAmount - invoice.discount)} ${settings.currencySymbol}',
                          style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold),
                        )),
                      ],
                      onSelectChanged: (selected) {
                        if (selected == true) {
                          _showSaleDetailDialog(context, invoice, reportProvider, settings);
                        }
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16.0),
          child: Text(
            '${AppLocalizations.of(context)?.translate('total_sales_display') ?? 'Total Sales'}: ${currencyFormat.format(totalSales)} ${settings.currencySymbol}',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
      ],
    );
  }

  /// Expose the current filtered and searched data for export.
  Map<String, dynamic> exportReportData(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final reportProvider = Provider.of<ReportProvider>(context, listen: false);
    final filteredSales = reportProvider.getFilteredSales(_dateRange);
    final searched = filteredAndSearched(filteredSales);
    final headers = [loc.translate('invoice_number'), loc.translate('customer_name'), loc.translate('date'), loc.translate('total_sales_display')];
    final money = NumberFormat('#,##0');
    final rows = searched.map((inv) => [inv.id.toString(), inv.customerName ?? '', SafeDateFormat.date(inv.date), money.format(inv.totalAmount - inv.discount)]).toList();
    final totalSales = searched.fold<double>(0.0, (sum, inv) => sum + (inv.totalAmount - inv.discount));
    final currency = Provider.of<SettingsProvider>(context, listen: false).currencySymbol;
    final summary = {loc.translate('total_sales_display'): '${money.format(totalSales)} $currency'};
    return {'title': loc.translate('sales_report'), 'headers': headers, 'rows': rows, 'baseName': 'advanced_sales_report', 'summary': summary};
  }
}