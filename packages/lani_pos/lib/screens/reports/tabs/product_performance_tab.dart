
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:lani_pos/providers/report_provider.dart';
import 'package:lani_pos/providers/settings_provider.dart';
import 'package:lani_pos/widgets/report_filter_bar.dart';
import 'package:lani_pos/helpers/csv_helper.dart';
import 'package:lani_pos/providers/category_provider.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../../helpers/app_localizations.dart';
import '../price_list_composer_screen.dart';


class ProductPerformanceTab extends StatefulWidget {
  const ProductPerformanceTab({super.key});

  @override
  State<ProductPerformanceTab> createState() => _ProductPerformanceTabState();
}

class _ProductPerformanceTabState extends State<ProductPerformanceTab> {
  DateTimeRange? _dateRange;
  String _search = '';
  String _sortBy = 'unitsSold';
  bool _sortAsc = false;
  String? _categoryFilter;

  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _showExportDialog(List performance, BuildContext context, CategoryProvider categoryProvider) async {
    final loc = AppLocalizations.of(context);
    final columns = [
      {'key': 'name', 'label': loc?.translate('product_name') ?? 'Product Name'},
      {'key': 'category', 'label': loc?.translate('category') ?? 'Category'},
      {'key': 'unitsSold', 'label': loc?.translate('units_sold') ?? 'Units Sold'},
      {'key': 'unitsReturned', 'label': loc?.translate('units_returned') ?? 'Units Returned'},
      {'key': 'netUnitsSold', 'label': loc?.translate('net_units_sold') ?? 'Net Units Sold'},
      {'key': 'totalRevenue', 'label': loc?.translate('total_sales_display') ?? 'Total Sales'},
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
                    onChanged: (val) {
                      if (val == true) {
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
    if (result == null || result.isEmpty) return;
    if (!mounted) return;
    // Prepare data for CSV export
    final List<String> header = [
      if (result.contains('name')) loc?.translate('product_name') ?? 'Product Name',
      if (result.contains('category')) loc?.translate('category') ?? 'Category',
      if (result.contains('unitsSold')) loc?.translate('units_sold') ?? 'Units Sold',
      if (result.contains('unitsReturned')) loc?.translate('units_returned') ?? 'Units Returned',
      if (result.contains('netUnitsSold')) loc?.translate('net_units_sold') ?? 'Net Units Sold',
      if (result.contains('totalRevenue')) loc?.translate('total_sales_display') ?? 'Total Sales',
    ];
    final List<List<dynamic>> rows = [header];
    for (final stat in performance) {
      final row = [
        if (result.contains('name')) stat.product.name,
        if (result.contains('category')) categoryProvider.getCategoryName(stat.product.categoryName),
        if (result.contains('unitsSold')) stat.unitsSold,
        if (result.contains('unitsReturned')) stat.unitsReturned,
        if (result.contains('netUnitsSold')) stat.netUnitsSold,
        if (result.contains('totalRevenue')) stat.totalRevenue,
      ];
      rows.add(row);
    }
  await CsvHelper.exportCustomRows(rows, this.context, filePrefix: 'product_performance');
  }

  @override
  Widget build(BuildContext context) {
    final reportProvider = Provider.of<ReportProvider>(context);
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final currencyFormat = NumberFormat("#,##0");
    final loc = AppLocalizations.of(context);
    final categoryProvider = Provider.of<CategoryProvider>(context, listen: false);

    // Get and filter performance data
    List performance = reportProvider.getProductPerformance(_dateRange);
    if (_categoryFilter != null && _categoryFilter!.isNotEmpty) {
      performance = performance.where((p) => categoryProvider.getCategoryName(p.product.categoryName) == _categoryFilter).toList();
    }
    if (_search.isNotEmpty) {
      performance = performance.where((p) =>
        p.product.name.toLowerCase().contains(_search.toLowerCase()) ||
        (p.product.barcode.isNotEmpty && p.product.barcode.contains(_search))
      ).toList();
    }
    // Sorting
    performance.sort((a, b) {
      int cmp;
      switch (_sortBy) {
        case 'name':
          cmp = a.product.name.toLowerCase().compareTo(b.product.name.toLowerCase());
          break;
        case 'category':
          cmp = a.product.categoryName.toLowerCase().compareTo(b.product.categoryName.toLowerCase());
          break;
        case 'revenue':
          cmp = a.totalRevenue.compareTo(b.totalRevenue);
          break;
        case 'unitsReturned':
          cmp = a.unitsReturned.compareTo(b.unitsReturned);
          break;
        case 'netUnitsSold':
          cmp = a.netUnitsSold.compareTo(b.netUnitsSold);
          break;
        case 'unitsSold':
        default:
          cmp = a.unitsSold.compareTo(b.unitsSold);
      }
      return _sortAsc ? cmp : -cmp;
    });

  // Collect categories for filter dropdown
  final categories = performance.map((p) => categoryProvider.getCategoryName(p.product.categoryName)).toSet().toList()..sort();

    // Prepare chart data (top 5 by net units sold)
    final topProducts = performance.take(5).toList();
    final Map<String, double> chartData = {
      for (var p in topProducts) p.product.name: p.netUnitsSold.toDouble()
    };

    return Column(
      children: [
        ReportFilterBar(
          onDateRangeChanged: (dateRange) {
            setState(() {
              _dateRange = dateRange;
            });
          },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4),
          child: Row(
            children: [
              // Search
              Expanded(
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: loc?.translate('search_product') ?? loc?.translate('search_for_product') ?? 'Search product...',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    isDense: true,
                  ),
                  onChanged: (val) => setState(() => _search = val),
                ),
              ),
              const SizedBox(width: 8),
              // Category filter
              DropdownButton<String>(
                value: _categoryFilter,
                hint: Text(loc?.translate('category') ?? loc?.translate('category_name') ?? 'Category'),
                items: [
                  DropdownMenuItem(value: null, child: Text(loc?.translate('all') ?? 'All')),
                  ...categories.map((cat) => DropdownMenuItem(value: cat, child: Text(cat)))
                ],
                onChanged: (val) => setState(() => _categoryFilter = val),
              ),
              const SizedBox(width: 8),
              // Sort
              DropdownButton<String>(
                value: _sortBy,
                items: [
                  DropdownMenuItem(value: 'unitsSold', child: Text(loc?.translate('units_sold') ?? 'Units Sold')),
                  DropdownMenuItem(value: 'netUnitsSold', child: Text(loc?.translate('net_units_sold') ?? 'Net Units Sold')),
                  DropdownMenuItem(value: 'revenue', child: Text(loc?.translate('total_sales_display') ?? 'Total Sales')),
                  DropdownMenuItem(value: 'name', child: Text(loc?.translate('product_name') ?? 'Product Name')),
                  DropdownMenuItem(value: 'category', child: Text(loc?.translate('category') ?? loc?.translate('category_name') ?? 'Category')),
                  DropdownMenuItem(value: 'unitsReturned', child: Text(loc?.translate('units_returned') ?? 'Units Returned')),
                ],
                onChanged: (val) => setState(() => _sortBy = val!),
              ),
              IconButton(
                icon: Icon(_sortAsc ? Icons.arrow_upward : Icons.arrow_downward),
                tooltip: loc?.translate('sort_direction') ?? loc?.translate('sort') ?? 'Sort direction',
                onPressed: () => setState(() => _sortAsc = !_sortAsc),
              ),
              const SizedBox(width: 8),
              // Price list for shops
              FilledButton.tonalIcon(
                icon: const Icon(Icons.request_quote_outlined),
                label: Text(loc?.translate('send_price_list') ?? 'Price list'),
                onPressed: () {
                  final ids = performance.map<String>((s) => s.product.id as String).toSet();
                  PriceListComposerScreen.open(context, preselectedIds: ids);
                },
              ),
              const SizedBox(width: 8),
              // Export
              ElevatedButton.icon(
                icon: const Icon(Icons.download),
                label: Text(loc?.translate('export_csv') ?? loc?.translate('export') ?? 'Export CSV'),
                onPressed: () => _showExportDialog(performance, context, categoryProvider),
              ),
            ],
          ),
        ),
        // Chart
        if (chartData.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: SizedBox(
                  height: 180,
                  child: BarChart(
                    BarChartData(
                      alignment: BarChartAlignment.spaceAround,
                      maxY: chartData.values.isEmpty ? 10 : (chartData.values.reduce((a, b) => a > b ? a : b) * 1.2),
                      barGroups: [
                        for (int i = 0; i < chartData.length; i++)
                          BarChartGroupData(
                            x: i,
                            barRods: [
                              BarChartRodData(
                                toY: chartData.values.elementAt(i),
                                color: Theme.of(context).colorScheme.primary,
                                width: 18,
                              ),
                            ],
                          ),
                      ],
                      titlesData: FlTitlesData(
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        topTitles: AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            getTitlesWidget: (value, meta) {
                              final idx = value.toInt();
                              if (idx < 0 || idx >= chartData.length) return const SizedBox();
                              return Padding(
                                padding: const EdgeInsets.only(top: 4.0),
                                child: Text(
                                  chartData.keys.elementAt(idx),
                                  style: const TextStyle(fontSize: 12),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                    ),
                  ),
                ),
              ),
            ),
          ),
        // DataTable
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              sortColumnIndex: _getSortColumnIndex(),
              sortAscending: _sortAsc,
              columns: [
                DataColumn(
                  label: Text(loc?.translate('product_name') ?? 'Product Name'),
                  onSort: (i, asc) => setState(() { _sortBy = 'name'; _sortAsc = asc; }),
                ),
                DataColumn(
                  label: Text(loc?.translate('category') ?? loc?.translate('category_name') ?? 'Category'),
                  onSort: (i, asc) => setState(() { _sortBy = 'category'; _sortAsc = asc; }),
                ),
                DataColumn(
                  label: Text(loc?.translate('units_sold') ?? 'Units Sold'),
                  numeric: true,
                  onSort: (i, asc) => setState(() { _sortBy = 'unitsSold'; _sortAsc = asc; }),
                ),
                DataColumn(
                  label: Text(loc?.translate('units_returned') ?? 'Units Returned'),
                  numeric: true,
                  onSort: (i, asc) => setState(() { _sortBy = 'unitsReturned'; _sortAsc = asc; }),
                ),
                DataColumn(
                  label: Text(loc?.translate('net_units_sold') ?? 'Net Units Sold'),
                  numeric: true,
                  onSort: (i, asc) => setState(() { _sortBy = 'netUnitsSold'; _sortAsc = asc; }),
                ),
                DataColumn(
                  label: Text(loc?.translate('total_sales_display') ?? 'Total Sales'),
                  numeric: true,
                  onSort: (i, asc) => setState(() { _sortBy = 'revenue'; _sortAsc = asc; }),
                ),
                DataColumn(
                  label: Text(loc?.translate('details') ?? loc?.translate('view_details') ?? 'Details'),
                ),
              ],
              rows: [
                for (final stat in performance)
                  DataRow(
                    cells: [
                      DataCell(Text(stat.product.name)),
                      DataCell(Text(categoryProvider.getCategoryName(stat.product.categoryName))),
                      DataCell(Text('${stat.unitsSold}')),
                      DataCell(Text('${stat.unitsReturned}')),
                      DataCell(Text('${stat.netUnitsSold}')),
                      DataCell(Text('${currencyFormat.format(stat.totalRevenue)} ${settings.currencySymbol}')),
                      DataCell(
                        IconButton(
                          icon: const Icon(Icons.info_outline),
                          tooltip: loc?.translate('details') ?? 'Details',
                          onPressed: () => _showProductDetails(context, stat, categoryProvider),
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
  }

  int? _getSortColumnIndex() {
    switch (_sortBy) {
      case 'name': return 0;
      case 'category': return 1;
      case 'unitsSold': return 2;
      case 'unitsReturned': return 3;
      case 'netUnitsSold': return 4;
      case 'revenue': return 5;
      default: return null;
    }
  }

  void _showProductDetails(BuildContext context, dynamic stat, CategoryProvider categoryProvider) {
  final loc = AppLocalizations.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(stat.product.name),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${loc?.translate('category') ?? loc?.translate('category_name') ?? 'Category'}: ${categoryProvider.getCategoryName(stat.product.categoryName)}'),
              if (stat.product.summary != null && stat.product.summary!.isNotEmpty)
                Text('${loc?.translate('summary') ?? 'Summary'}: ${stat.product.summary}'),
              if (stat.product.size != null && stat.product.size!.isNotEmpty)
                Text('${loc?.translate('size') ?? 'Size'}: ${stat.product.size}'),
              Text('${loc?.translate('stock') ?? 'Stock'}: ${stat.product.stock}'),
              const Divider(),
              Text('${loc?.translate('units_sold') ?? 'Units Sold'}: ${stat.unitsSold}'),
              Text('${loc?.translate('units_returned') ?? 'Units Returned'}: ${stat.unitsReturned}'),
              Text('${loc?.translate('net_units_sold') ?? 'Net Units Sold'}: ${stat.netUnitsSold}'),
              Text('${loc?.translate('total_sales_display') ?? 'Total Sales'}: ${stat.totalRevenue}'),
            ],
          ),
        ),
        actions: [
          TextButton(
            child: Text(loc?.translate('close') ?? 'Close'),
            onPressed: () => Navigator.of(ctx).pop(),
          ),
        ],
      ),
    );
  }

  /// Return the currently filtered performance data for exporting.
  Map<String, dynamic> exportReportData(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final reportProvider = Provider.of<ReportProvider>(context, listen: false);
    final categoryProvider = Provider.of<CategoryProvider>(context, listen: false);
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final currencyFormat = NumberFormat("#,##0");

    List performance = reportProvider.getProductPerformance(_dateRange);
    if (_categoryFilter != null && _categoryFilter!.isNotEmpty) {
      performance = performance.where((p) => categoryProvider.getCategoryName(p.product.categoryName) == _categoryFilter).toList();
    }
    if (_search.isNotEmpty) {
      performance = performance.where((p) => p.product.name.toLowerCase().contains(_search.toLowerCase()) || (p.product.barcode.isNotEmpty && p.product.barcode.contains(_search))).toList();
    }
    // Build headers including profit (exclude Category for PDF export)
    final headers = [
      loc.translate('product_name'),
      loc.translate('units_sold'),
      loc.translate('net_units_sold'),
      loc.translate('total_sales_display'),
    ];
    final rows = performance.map((p) {
      return [
        p.product.name,
        p.unitsSold.toString(),
        p.netUnitsSold.toString(),
        '${currencyFormat.format(p.totalRevenue ?? 0)} ${settings.currencySymbol}',
      ];
    }).toList();

    return {
      'title': loc.translate('product_activity'),
      'headers': headers,
      'rows': rows,
      'baseName': 'advanced_product_performance',
    };
  }
}