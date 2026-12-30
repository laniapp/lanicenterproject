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

  Map<String, dynamic>? _tabData(GlobalKey key) {
    final dyn = key.currentState as dynamic;
    if (dyn == null) return null;
    try {
      final data = dyn.exportReportData(context);
      if (data is Map<String, dynamic>) return data;
      if (data is Map) return Map<String, dynamic>.from(data);
    } catch (_) {}
    return null;
  }

  Future<void> _exportCurrentTab() async {
    final loc = AppLocalizations.of(context)!;
    final idx = _tabController.index;
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final userProvider = Provider.of<UserProvider>(context, listen: false);
    final preparedBy = userProvider.currentUser?.name ?? userProvider.currentUser?.username ?? '';
    try {
      late final Map<String, dynamic> data;
      switch (idx) {
        case 0:
          data = _tabData(salesProfitKey) ??
              {
                'title': loc.translate('sales_report'),
                'headers': [loc.translate('invoice_number'), loc.translate('customer_name'), loc.translate('date'), loc.translate('total_sales_display')],
                'rows': Provider.of<ReportProvider>(context, listen: false).getFilteredSales(null).map((inv) => [inv.id.toString(), inv.customerName.toString(), '${inv.date.day.toString().padLeft(2, '0')}/${inv.date.month.toString().padLeft(2, '0')}/${inv.date.year}', (inv.totalAmount - inv.discount).toString()]).toList(),
                'baseName': 'advanced_sales_report'
              };
          break;
        case 1:
          data = _tabData(productPerfKey) ??
              {
                'title': loc.translate('product_activity'),
                'headers': [loc.translate('product_name'), loc.translate('units_sold'), loc.translate('total_sales_display')],
                'rows': Provider.of<ReportProvider>(context, listen: false).getProductPerformance(null).map((p) => [p.product.name, p.unitsSold.toString(), p.totalRevenue.toString()]).toList(),
                'baseName': 'advanced_product_performance'
              };
          break;
        case 2:
          data = _tabData(customerDebtKey) ??
              {
                'title': loc.translate('debt_report'),
                'headers': [loc.translate('customer'), loc.translate('phone'), loc.translate('status_label'), loc.translate('amount')],
                'rows': Provider.of<CustomerProvider>(context, listen: false).customers.where((c) => c.totalDebt != 0).map((c) {
                  final label = c.totalDebt > 0 ? loc.translate('customer_owes') : loc.translate('we_owe_customer');
                  return [c.name, c.phone.toString(), label, NumberFormat('#,##0').format(c.totalDebt.abs())];
                }).toList(),
                'baseName': 'advanced_customer_debt'
              };
          break;
        default:
          final live = _tabData(ownerFinanceKey);
          if (live != null) {
            data = live;
          } else {
            final reportProvider = Provider.of<ReportProvider>(context, listen: false);
            final bankProv = Provider.of<BankProvider>(context, listen: false);
            final customerProv = Provider.of<CustomerProvider>(context, listen: false);
            final db = DatabaseHelper();
            final sales = reportProvider.getFilteredSales(null).where((s) => s.paymentMethod == 'cash');
            double totalSales = sales.fold(0.0, (p, s) => p + (s.totalAmount - s.discount));
            final paymentsSum = customerProv.transactions.where((tx) => tx.type == TransactionType.payment).fold(0.0, (p, t) => p + t.amountIqd);
            final debtsSum = customerProv.transactions.where((tx) => tx.type == TransactionType.debt).fold(0.0, (p, t) => p + t.amountIqd);
            totalSales += (paymentsSum - debtsSum);
            final sent = bankProv.transactions.where((t) => t.type == 'send').fold(0.0, (p, e) => p + e.amount);
            final received = bankProv.transactions.where((t) => t.type == 'receive').fold(0.0, (p, e) => p + e.amount);
            final totalExpend = await db.getTotalExpenditureInRange(null, null);
            if (!mounted) return;
            final currentBalance = bankProv.totalBalance + totalSales - totalExpend;
            data = {
              'title': loc.translate('owner_finance_summary'),
              'headers': [loc.translate('metric'), loc.translate('value')],
              'rows': [
                [loc.translate('total_sales'), NumberFormat('#,##0').format(totalSales)],
                [loc.translate('received_from_owner'), NumberFormat('#,##0').format(received)],
                [loc.translate('sent_to_owner'), NumberFormat('#,##0').format(sent)],
                [loc.translate('total_expenditure'), NumberFormat('#,##0').format(totalExpend)],
                [loc.translate('bank_balance'), NumberFormat('#,##0').format(currentBalance)],
              ],
              'summary': {
                loc.translate('total_sales'): NumberFormat('#,##0').format(totalSales),
                loc.translate('received_from_owner'): NumberFormat('#,##0').format(received),
                loc.translate('sent_to_owner'): NumberFormat('#,##0').format(sent),
                loc.translate('total_expenditure'): NumberFormat('#,##0').format(totalExpend),
                loc.translate('bank_balance'): NumberFormat('#,##0').format(currentBalance),
              },
              'baseName': 'owner_finance_summary',
            };
          }
      }
      await ReportPrintingHelper.printTable(
        loc: loc,
        settings: settings,
        preparedBy: preparedBy,
        data: data,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${loc.translate('failed_to_export_pdf')}: $e'),
          backgroundColor: Colors.red,
        ),
      );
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