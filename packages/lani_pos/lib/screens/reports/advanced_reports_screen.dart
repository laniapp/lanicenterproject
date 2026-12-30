import 'package:flutter/material.dart';
import 'package:lani_pos/screens/reports/tabs/customer_debt_tab.dart';
import 'package:lani_pos/screens/reports/tabs/product_performance_tab.dart';
import 'package:lani_pos/screens/reports/tabs/sales_profit_tab.dart';
import 'package:lani_pos/screens/reports/tabs/owner_finance_tab.dart';
import 'package:provider/provider.dart';
import 'package:lani_pos/providers/report_provider.dart';
import 'package:intl/intl.dart';
import '../../providers/bank_provider.dart';
import 'package:lani_pos/providers/customer_provider.dart';
import 'package:lani_pos/providers/expenditure_provider.dart';
import 'package:lani_pos/providers/return_invoice_provider.dart';
import 'package:lani_pos/providers/settings_provider.dart';
import 'package:lani_pos/providers/user_provider.dart';
import '../../helpers/app_localizations.dart';
import '../../helpers/owner_finance_math.dart';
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
            final expProv = Provider.of<ExpenditureProvider>(context, listen: false);
            final returns = Provider.of<ReturnInvoiceProvider>(context, listen: false);
            final snap = computeOwnerFinance(
              sales: reportProvider.getFilteredSales(null),
              returns: returns.returnInvoices,
              debtTransactions: customerProv.transactions,
              customers: customerProv.customers,
              expenditures: expProv.items,
              bankTransactions: bankProv.transactions,
              bankBalance: bankProv.totalBalance,
            );
            final nf = NumberFormat('#,##0');
            data = {
              'title': loc.translate('owner_finance_summary'),
              'headers': [loc.translate('metric'), loc.translate('value')],
              'rows': [
                [loc.translate('cash_sales'), nf.format(snap.cashSales)],
                [loc.translate('card_sales'), nf.format(snap.cardSales)],
                [loc.translate('mobile_sales'), nf.format(snap.mobileSales)],
                [loc.translate('debt_sales'), nf.format(snap.debtSales)],
                [loc.translate('total_returns'), nf.format(snap.totalReturns)],
                [loc.translate('total_sales'), nf.format(snap.netSales)],
                [loc.translate('debt_payments'), nf.format(snap.debtCollections)],
                [loc.translate('received_from_owner'), nf.format(snap.receivedFromOwner)],
                [loc.translate('sent_to_owner'), nf.format(snap.sentToOwner)],
                [loc.translate('total_expenditure'), nf.format(snap.expenditures)],
                [loc.translate('cash_in_hand'), nf.format(snap.cashInHand)],
                [loc.translate('bank_balance'), nf.format(snap.bankBalance)],
                [loc.translate('available_balance'), nf.format(snap.available)],
              ],
              'summary': {
                loc.translate('total_sales'): nf.format(snap.netSales),
                loc.translate('cash_in_hand'): nf.format(snap.cashInHand),
                loc.translate('bank_balance'): nf.format(snap.bankBalance),
                loc.translate('available_balance'): nf.format(snap.available),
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