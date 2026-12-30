import 'package:flutter/material.dart';
import 'package:lani_pos/screens/reports/tabs/customer_debt_tab.dart';
import 'package:lani_pos/screens/reports/tabs/product_performance_tab.dart';
import 'package:lani_pos/screens/reports/tabs/sales_profit_tab.dart';
import 'package:lani_pos/screens/reports/tabs/owner_finance_tab.dart';
import 'package:provider/provider.dart';
import 'package:lani_pos/providers/report_provider.dart';
import 'package:intl/intl.dart';
import '../../helpers/database_helper.dart';
import '../../providers/bank_provider.dart';
import 'package:lani_pos/providers/customer_provider.dart';
import '../../models/debt_transaction.dart';
import 'package:lani_pos/providers/settings_provider.dart';
import 'package:lani_pos/providers/user_provider.dart';
import '../../helpers/app_localizations.dart';
import '../../helpers/advanced_reports_pdf_helper.dart';
import '../../helpers/report_printing_helper.dart';

class AdvancedReportsScreen extends StatefulWidget {
  static const String routeName = 'advanced_reports';

  const AdvancedReportsScreen({super.key});

  @override
  State<AdvancedReportsScreen> createState() => _AdvancedReportsScreenState();
}

class _AdvancedReportsScreenState extends State<AdvancedReportsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  // GlobalKeys used to access the live tab states so we can export exactly what's shown
  final GlobalKey salesProfitKey = GlobalKey();
  final GlobalKey productPerfKey = GlobalKey();
  final GlobalKey customerDebtKey = GlobalKey();
  final GlobalKey ownerFinanceKey = GlobalKey();

  @override
  void initState() {
    super.initState();
  _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _exportCurrentTab() async {
  final loc = AppLocalizations.of(context)!;
    final idx = _tabController.index;
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final userProvider = Provider.of<UserProvider>(context, listen: false);
    final preparedBy = userProvider.currentUser?.name ?? userProvider.currentUser?.username ?? '';
    switch (idx) {
      case 0: // SalesProfit
        // Try to get the exact filtered data from the tab state; fallback to provider if unavailable
        final dyn = salesProfitKey.currentState as dynamic;
        Map<String, dynamic>? data = dyn != null && dyn.exportReportData != null ? dyn.exportReportData(context) as Map<String, dynamic>? : null;
        final dataMap = data ?? {
          'title': loc.translate('sales_report'),
          'headers': [loc.translate('invoice_number'), loc.translate('customer_name'), loc.translate('date'), loc.translate('total_sales_display')],
          'rows': Provider.of<ReportProvider>(context, listen: false).getFilteredSales(null).map((inv) => [inv.id.toString(), inv.customerName.toString(), '${inv.date.day.toString().padLeft(2, '0')}/${inv.date.month.toString().padLeft(2, '0')}/${inv.date.year}', (inv.totalAmount - inv.discount).toString()]).toList(),
          'baseName': 'advanced_sales_report'
        };
        await ReportPrintingHelper.printReport(
          baseName: (dataMap['baseName'] ?? dataMap['title']).toString(),
          subfolder: 'advanced_reports',
          buildPdf: () async => await AdvancedReportsPdfHelper.generateReportForTable(
            loc: loc,
            title: dataMap['title'].toString(),
            headers: List<String>.from(dataMap['headers'] as List),
            rows: List<List<String>>.from((dataMap['rows'] as List).map((r) => List<String>.from((r as List).map((c) => c?.toString() ?? '')))),
            preparedBy: preparedBy,
            settings: settings,
            summary: dataMap['summary'] != null ? Map<String,String>.from(dataMap['summary'] as Map) : null,
          ),
        );
        break;
      case 1: // ProductPerformance
        final dynP = productPerfKey.currentState as dynamic;
        Map<String, dynamic>? dataP = dynP != null && dynP.exportReportData != null ? dynP.exportReportData(context) as Map<String, dynamic>? : null;
        final dataPMap = dataP ?? {
          'title': loc.translate('product_activity'),
          'headers': [loc.translate('product_name'), loc.translate('units_sold'), loc.translate('total_sales_display')],
          'rows': Provider.of<ReportProvider>(context, listen: false).getProductPerformance(null).map((p) => [p.product.name, p.unitsSold.toString(), p.totalRevenue.toString()]).toList(),
          'baseName': 'advanced_product_performance'
        };
        await ReportPrintingHelper.printReport(
          baseName: (dataPMap['baseName'] ?? dataPMap['title']).toString(),
          subfolder: 'advanced_reports',
          buildPdf: () async => await AdvancedReportsPdfHelper.generateReportForTable(
            loc: loc,
            title: dataPMap['title'].toString(),
            headers: List<String>.from(dataPMap['headers'] as List),
            rows: List<List<String>>.from((dataPMap['rows'] as List).map((r) => List<String>.from((r as List).map((c) => c?.toString() ?? '')))),
            preparedBy: preparedBy,
            settings: settings,
            summary: dataPMap['summary'] != null ? Map<String,String>.from(dataPMap['summary'] as Map) : null,
          ),
        );
        break;
      case 2: // CustomerDebt
        try {
          final dynC = customerDebtKey.currentState as dynamic;
          Map<String, dynamic>? dataC = dynC != null && dynC.exportReportData != null ? dynC.exportReportData(context) as Map<String, dynamic>? : null;
          final dataCMap = dataC ?? {
            'title': loc.translate('debt_report'),
            'headers': [loc.translate('customer'), loc.translate('phone'), loc.translate('status_label'), loc.translate('amount')],
            'rows': Provider.of<CustomerProvider>(context, listen: false).customers.where((c) => c.totalDebt != 0).map((c) {
              final label = c.totalDebt > 0 ? loc.translate('customer_owes') : loc.translate('we_owe_customer');
              return [c.name, c.phone.toString(), label, NumberFormat('#,##0').format(c.totalDebt.abs())];
            }).toList(),
            'baseName': 'advanced_customer_debt'
          };
          await ReportPrintingHelper.printReport(
            baseName: (dataCMap['baseName'] ?? dataCMap['title']).toString(),
            subfolder: 'advanced_reports',
            buildPdf: () async => await AdvancedReportsPdfHelper.generateReportForTable(
              loc: loc,
              title: dataCMap['title'].toString(),
              headers: List<String>.from(dataCMap['headers'] as List),
              rows: List<List<String>>.from((dataCMap['rows'] as List).map((r) => List<String>.from((r as List).map((c) => c?.toString() ?? '')))),
              preparedBy: preparedBy,
              settings: settings,
              summary: dataCMap['summary'] != null ? Map<String,String>.from(dataCMap['summary'] as Map) : null,
            ),
          );
        } catch (_) {}
        break;
      case 3: // OwnerFinance
        try {
          final dynO = ownerFinanceKey.currentState as dynamic;
          Map<String, dynamic>? dataO = dynO != null && dynO.exportReportData != null ? dynO.exportReportData(context) as Map<String, dynamic>? : null;
          if (dataO == null) {
            // build a simple summary-based report by recomputing metrics via providers
            final loc = AppLocalizations.of(context)!;
            final reportProvider = Provider.of<ReportProvider>(context, listen: false);
            final bankProv = Provider.of<BankProvider>(context, listen: false);
            final customerProv = Provider.of<CustomerProvider>(context, listen: false);
            final db = DatabaseHelper();
            // Sum cash sales only
            final sales = reportProvider.getFilteredSales(null).where((s) => s.paymentMethod == 'cash');
            double totalSales = sales.fold(0.0, (p, s) => p + (s.totalAmount - s.discount));
            // Net customer transactions: payments minus debts so debt sale + payment net to zero
            final paymentsSum = customerProv.transactions.where((tx) => tx.type == TransactionType.payment).fold(0.0, (p, t) => p + t.amountIqd);
            final debtsSum = customerProv.transactions.where((tx) => tx.type == TransactionType.debt).fold(0.0, (p, t) => p + t.amountIqd);
            totalSales += (paymentsSum - debtsSum);
            final sent = bankProv.transactions.where((t) => t.type == 'send').fold(0.0, (p, e) => p + e.amount);
            final received = bankProv.transactions.where((t) => t.type == 'receive').fold(0.0, (p, e) => p + e.amount);
            final totalExpend = await db.getTotalExpenditureInRange(null, null);
            // Available = bank + sales − expenditures
            final currentBalance = bankProv.totalBalance + totalSales - totalExpend;

            final summary = {
              loc.translate('total_sales'): NumberFormat('#,##0').format(totalSales),
              loc.translate('received_from_owner'): NumberFormat('#,##0').format(received),
              loc.translate('sent_to_owner'): NumberFormat('#,##0').format(sent),
              loc.translate('total_expenditure'): NumberFormat('#,##0').format(totalExpend),
              loc.translate('bank_balance'): NumberFormat('#,##0').format(currentBalance),
            };

            await ReportPrintingHelper.printReport(
              baseName: 'owner_finance_summary',
              subfolder: 'advanced_reports',
              buildPdf: () async => await AdvancedReportsPdfHelper.generateReportForTable(
                loc: loc,
                title: loc.translate('owner_finance_summary'),
                headers: [loc.translate('metric'), loc.translate('value')],
                rows: [
                  [loc.translate('total_sales'), NumberFormat('#,##0').format(totalSales)],
                  [loc.translate('received_from_owner'), NumberFormat('#,##0').format(received)],
                  [loc.translate('sent_to_owner'), NumberFormat('#,##0').format(sent)],
                  [loc.translate('total_expenditure'), NumberFormat('#,##0').format(totalExpend)],
                  [loc.translate('bank_balance'), NumberFormat('#,##0').format(currentBalance)],
                ],
                preparedBy: preparedBy,
                settings: settings,
                summary: summary,
              ),
            );
          } else {
            // If the tab provided custom export data, reuse the generic table exporter
            await ReportPrintingHelper.printReport(
              baseName: (dataO['baseName'] ?? dataO['title']).toString(),
              subfolder: 'advanced_reports',
              buildPdf: () async => await AdvancedReportsPdfHelper.generateReportForTable(
                loc: AppLocalizations.of(context)!,
                title: dataO['title'].toString(),
                headers: List<String>.from(dataO['headers'] as List),
                rows: List<List<String>>.from((dataO['rows'] as List).map((r) => List<String>.from((r as List).map((c) => c?.toString() ?? '')))),
                preparedBy: preparedBy,
                settings: settings,
                summary: dataO['summary'] != null ? Map<String,String>.from(dataO['summary'] as Map) : null,
              ),
            );
          }
        } catch (_) {}
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text(loc?.advancedReports ?? loc?.translate('advanced_reports_title') ?? 'Advanced Reports'),
          actions: [
            IconButton(
              tooltip: loc?.translate('export') ?? 'Export',
              icon: const Icon(Icons.picture_as_pdf),
              onPressed: _exportCurrentTab,
            ),
          ],
          bottom: TabBar(
            controller: _tabController,
            isScrollable: true,
            tabs: [
              Tab(text: loc?.translate('sales_report') ?? 'Sales Report'),
              Tab(text: loc?.translate('product_activity') ?? 'Product Activity'),
              Tab(text: loc?.translate('customer_debt') ?? 'Customer Debt'),
              Tab(text: loc?.translate('owner_finance') ?? 'Owner Finance'),
            ],
          ),
        ),
        body: TabBarView(
          controller: _tabController,
          children: [
            SalesProfitTab(key: salesProfitKey),
            ProductPerformanceTab(key: productPerfKey),
            CustomerDebtTab(key: customerDebtKey),
            OwnerFinanceTab(key: ownerFinanceKey),
          ],
        ),
      ),
    );
  }
}