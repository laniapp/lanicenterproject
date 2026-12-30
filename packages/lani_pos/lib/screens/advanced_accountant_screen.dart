import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lani_design/lani_design.dart';
import 'package:provider/provider.dart';
import 'package:lani_pos/screens/reports/tabs/accountant_overview_tab.dart';
import 'package:lani_pos/screens/reports/tabs/day_report_tab.dart';
import 'package:lani_pos/screens/reports/tabs/product_performance_tab.dart';
import 'package:lani_pos/screens/reports/tabs/sales_profit_tab.dart';
import 'package:lani_pos/screens/reports/tabs/owner_finance_tab.dart';
import 'package:lani_pos/screens/reports/tabs/purchases_tab.dart';
import '../helpers/app_localizations.dart';
import '../helpers/report_printing_helper.dart';
import '../helpers/safe_date_format.dart';
import '../providers/bank_provider.dart';
import '../providers/customer_provider.dart';
import '../providers/expenditure_provider.dart';
import '../providers/report_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/user_provider.dart';
import 'accountant_screen.dart';
import 'bank_screen.dart';
import 'debt_management_screen.dart';
import 'expenditure_list_screen.dart';

/// One advanced accountant hub: overview + day report + invoices + reports + bank + expenditures.
class AdvancedAccountantScreen extends StatefulWidget {
  static const String routeName = 'advanced_accountant';

  const AdvancedAccountantScreen({super.key});

  @override
  State<AdvancedAccountantScreen> createState() => _AdvancedAccountantScreenState();
}

class _AdvancedAccountantScreenState extends State<AdvancedAccountantScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final GlobalKey overviewKey = GlobalKey();
  final GlobalKey dayReportKey = GlobalKey();
  final GlobalKey invoicesKey = GlobalKey();
  final GlobalKey salesProfitKey = GlobalKey();
  final GlobalKey productPerfKey = GlobalKey();
  final GlobalKey debtKey = GlobalKey();
  final GlobalKey ownerFinanceKey = GlobalKey();
  final GlobalKey purchasesKey = GlobalKey();

  static const int _tabCount = 10;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabCount, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _jumpToTab(int index) {
    if (index < 0 || index >= _tabCount) return;
    _tabController.animateTo(index);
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
    if (_exporting) return;
    final loc = AppLocalizations.of(context);
    if (loc == null) return;
    setState(() => _exporting = true);
    try {
      final idx = _tabController.index;
      final settings = Provider.of<SettingsProvider>(context, listen: false);
      final userProvider = Provider.of<UserProvider>(context, listen: false);
      final preparedBy = userProvider.currentUser?.name ?? userProvider.currentUser?.username ?? '';

      if (idx == 7) {
        await Provider.of<BankProvider>(context, listen: false).init();
      } else if (idx == 8) {
        await Provider.of<ExpenditureProvider>(context, listen: false).fetchAndSet();
      }
      if (!mounted) return;

      if (idx == 2) {
        final invoices = invoicesKey.currentState as dynamic;
        if (invoices != null) {
          await invoices.exportPdf();
          return;
        }
      }

      final data = _dataForTab(idx, loc);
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
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Map<String, dynamic> _dataForTab(int idx, AppLocalizations loc) {
    switch (idx) {
      case 0:
        return _tabData(overviewKey) ?? _overviewFallback(loc);
      case 1:
        return _tabData(dayReportKey) ??
            {
              'title': loc.translate('day_report'),
              'headers': [
                loc.translate('invoice_number'),
                loc.translate('time'),
                loc.translate('customer_name'),
                loc.translate('cashier'),
                loc.translate('payment_method'),
                loc.translate('total_sales_display'),
              ],
              'rows': <List<String>>[],
              'baseName': 'day_report',
            };
      case 2:
        return _tabData(invoicesKey) ??
            {
              'title': loc.translate('accounting_panel_title'),
              'headers': [
                loc.translate('invoice_number'),
                loc.translate('customer_name'),
                loc.translate('date'),
                loc.translate('total_sales_display'),
              ],
              'rows': <List<String>>[],
              'baseName': 'accountant_invoices',
            };
      case 3:
        return _tabData(salesProfitKey) ??
            {
              'title': loc.translate('sales_report'),
              'headers': [
                loc.translate('invoice_number'),
                loc.translate('customer_name'),
                loc.translate('date'),
                loc.translate('total_sales_display'),
              ],
              'rows': Provider.of<ReportProvider>(context, listen: false)
                  .getFilteredSales(null)
                  .map((inv) => [
                        inv.id.toString(),
                        inv.customerName.toString(),
                        SafeDateFormat.date(inv.date),
                        (inv.totalAmount - inv.discount).toString(),
                      ])
                  .toList(),
              'baseName': 'advanced_sales_report',
            };
      case 4:
        return _tabData(productPerfKey) ??
            {
              'title': loc.translate('product_activity'),
              'headers': [
                loc.translate('product_name'),
                loc.translate('units_sold'),
                loc.translate('total_sales_display'),
              ],
              'rows': Provider.of<ReportProvider>(context, listen: false)
                  .getProductPerformance(null)
                  .map((p) => [p.product.name, p.unitsSold.toString(), p.totalRevenue.toString()])
                  .toList(),
              'baseName': 'advanced_product_performance',
            };
      case 5:
        return _tabData(debtKey) ?? _debtFallback(loc);
      case 6:
        return _tabData(ownerFinanceKey) ??
            {
              'title': loc.translate('owner_finance'),
              'headers': [loc.translate('item'), loc.translate('amount')],
              'rows': <List<String>>[],
              'baseName': 'advanced_owner_finance',
            };
      case 7:
        return _bankData(loc);
      case 8:
        return _expenditureData(loc);
      case 9:
        return _tabData(purchasesKey) ??
            {
              'title': loc.translate('purchases'),
              'headers': [loc.translate('supplier_debt'), loc.translate('amount')],
              'rows': <List<String>>[],
              'baseName': 'supplier_debt',
            };
      default:
        return _overviewFallback(loc);
    }
  }

  Map<String, dynamic> _overviewFallback(AppLocalizations loc) {
    final money = NumberFormat('#,##0');
    final reports = Provider.of<ReportProvider>(context, listen: false);
    final customers = Provider.of<CustomerProvider>(context, listen: false);
    final bank = Provider.of<BankProvider>(context, listen: false);
    final expenditure = Provider.of<ExpenditureProvider>(context, listen: false);
    final now = DateTime.now();
    final range = DateTimeRange(start: DateTime(now.year, now.month, 1), end: now);
    final sales = reports.getFilteredSales(range);
    final cashSales = sales
        .where((s) => s.paymentMethod.toLowerCase() == 'cash')
        .fold(0.0, (sum, s) => sum + (s.totalAmount - s.discount));
    final totalDebt = customers.customers.fold(0.0, (sum, c) => sum + (c.totalDebt > 0 ? c.totalDebt : 0));
    final shopOwes = customers.customers.fold(0.0, (sum, c) => sum + (c.totalDebt < 0 ? c.totalDebt.abs() : 0));
    return {
      'title': loc.translate('accountant_overview'),
      'headers': [loc.translate('metric'), loc.translate('value')],
      'rows': [
        [loc.translate('total_sales_display'), money.format(cashSales)],
        [loc.translate('transactions'), '${sales.length}'],
        [loc.translate('customers_owe_shop'), money.format(totalDebt)],
        [loc.translate('shop_owes_customers'), money.format(shopOwes)],
        [loc.translate('total_expenditure'), money.format(expenditure.total)],
        [loc.translate('bank_balance'), money.format(bank.totalBalance)],
      ],
      'baseName': 'accountant_overview',
    };
  }

  Map<String, dynamic> _debtFallback(AppLocalizations loc) {
    final money = NumberFormat('#,##0');
    final customers = Provider.of<CustomerProvider>(context, listen: false).customers;
    final open = customers.where((c) => c.totalDebt != 0).toList()
      ..sort((a, b) => b.totalDebt.abs().compareTo(a.totalDebt.abs()));
    return {
      'title': loc.translate('company_debt_report'),
      'headers': [
        loc.translate('customer'),
        loc.translate('phone'),
        loc.translate('status_label'),
        loc.translate('amount'),
      ],
      'rows': open.map((c) {
        final label = c.totalDebt > 0 ? loc.translate('customer_owes') : loc.translate('we_owe_customer');
        return [c.name, c.phone, label, money.format(c.totalDebt.abs())];
      }).toList(),
      'baseName': 'company_debt_report',
    };
  }

  Map<String, dynamic> _bankData(AppLocalizations loc) {
    final money = NumberFormat('#,##0');
    final bank = Provider.of<BankProvider>(context, listen: false);
    String accountName(String accountId) {
      for (final account in bank.accounts) {
        if (account.id == accountId) return account.name;
      }
      return accountId;
    }

    return {
      'title': loc.translate('bank_balance'),
      'headers': [
        loc.translate('account_name'),
        loc.translate('type'),
        loc.translate('date'),
        loc.translate('note'),
        loc.translate('amount'),
      ],
      'rows': bank.transactions.map((t) {
        final type = t.type == 'receive'
            ? loc.translate('received_from_owner')
            : loc.translate('sent_to_owner');
        return [
          accountName(t.accountId),
          type,
          SafeDateFormat.date(t.date.toLocal()),
          t.note ?? '',
          money.format(t.amount),
        ];
      }).toList(),
      'summary': {
        loc.translate('bank_balance'): money.format(bank.totalBalance),
      },
      'baseName': 'bank_report',
    };
  }

  Map<String, dynamic> _expenditureData(AppLocalizations loc) {
    final money = NumberFormat('#,##0');
    final expenditure = Provider.of<ExpenditureProvider>(context, listen: false);
    return {
      'title': loc.translate('expenditures'),
      'headers': [
        loc.translate('vendor'),
        loc.translate('date'),
        loc.translate('note'),
        loc.translate('amount'),
      ],
      'rows': expenditure.items
          .map((e) => [
                e.vendor.isNotEmpty ? e.vendor : loc.translate('vendor'),
                SafeDateFormat.date(e.date.toLocal()),
                e.note ?? '',
                money.format(e.amount),
              ])
          .toList(),
      'summary': {
        loc.translate('total_expenditure'): money.format(expenditure.total),
      },
      'baseName': 'expenditure_report',
    };
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return LaniFadeRise(
      child: Column(
      children: [
        Material(
          color: scheme.surface,
          elevation: 1,
          child: Row(
            children: [
              Expanded(
                child: TabBar(
                  controller: _tabController,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  labelColor: scheme.primary,
                  indicatorColor: scheme.primary,
                  unselectedLabelColor: LaniOcean.muted,
                  tabs: [
                    Tab(text: loc?.translate('overview') ?? 'Overview'),
                    Tab(text: loc?.translate('day_report') ?? 'Day Report'),
                    Tab(text: loc?.translate('invoices') ?? 'Invoices'),
                    Tab(text: loc?.translate('sales_report') ?? 'Sales'),
                    Tab(text: loc?.translate('product_activity') ?? 'Products'),
                    Tab(text: loc?.translate('debt') ?? 'Debt'),
                    Tab(text: loc?.translate('owner_finance') ?? 'Finance'),
                    Tab(text: loc?.translate('bank_balance') ?? 'Bank'),
                    Tab(text: loc?.translate('expenditures') ?? 'Expenditures'),
                    Tab(text: loc?.translate('purchases') ?? 'Purchases'),
                  ],
                ),
              ),
              IconButton(
                tooltip: loc?.translate('export_pdf') ?? 'Export PDF',
                onPressed: _exporting ? null : _exportCurrentTab,
                icon: _exporting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(Icons.picture_as_pdf_outlined, color: scheme.primary),
              ),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              AccountantOverviewTab(key: overviewKey, onJumpToTab: _jumpToTab),
              DayReportTab(key: dayReportKey),
              AccountantScreen(key: invoicesKey, embedded: true),
              SalesProfitTab(key: salesProfitKey),
              ProductPerformanceTab(key: productPerfKey),
              DebtManagementScreen(key: debtKey, embedded: true, showInlineExport: false),
              OwnerFinanceTab(key: ownerFinanceKey),
              const BankScreen(embedded: true),
              const ExpenditureListScreen(embedded: true),
              PurchasesTab(key: purchasesKey),
            ],
          ),
        ),
      ],
    ),
    );
  }
}
