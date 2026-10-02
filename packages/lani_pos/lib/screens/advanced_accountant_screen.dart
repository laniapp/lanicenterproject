import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';
import 'package:provider/provider.dart';
import 'package:lani_pos/screens/reports/tabs/accountant_overview_tab.dart';
import 'package:lani_pos/screens/reports/tabs/day_report_tab.dart';
import 'package:lani_pos/screens/reports/tabs/product_performance_tab.dart';
import 'package:lani_pos/screens/reports/tabs/sales_profit_tab.dart';
import 'package:lani_pos/screens/reports/tabs/owner_finance_tab.dart';
import '../helpers/app_localizations.dart';
import '../helpers/advanced_reports_pdf_helper.dart';
import '../helpers/report_printing_helper.dart';
import '../helpers/safe_date_format.dart';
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
  final GlobalKey salesProfitKey = GlobalKey();
  final GlobalKey productPerfKey = GlobalKey();
  final GlobalKey ownerFinanceKey = GlobalKey();
  final GlobalKey dayReportKey = GlobalKey();

  static const int _tabCount = 9;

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

  Future<void> _exportCurrentTab() async {
    final loc = AppLocalizations.of(context);
    if (loc == null) return;
    final idx = _tabController.index;
    // Overview / invoices / debt / bank / expenditures use their own export actions.
    // Day report (1) has its own print button; PDF icon still works.
    if (idx == 0 || idx == 2 || idx == 5 || idx == 7 || idx == 8) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(loc.translate('use_tab_export'))),
      );
      return;
    }

    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final userProvider = Provider.of<UserProvider>(context, listen: false);
    final preparedBy = userProvider.currentUser?.name ?? userProvider.currentUser?.username ?? '';

    Map<String, dynamic>? data;
    if (idx == 1) {
      final dyn = dayReportKey.currentState as dynamic;
      data = dyn != null && dyn.exportReportData != null
          ? dyn.exportReportData(context) as Map<String, dynamic>?
          : null;
    } else if (idx == 3) {
      final dyn = salesProfitKey.currentState as dynamic;
      data = dyn != null && dyn.exportReportData != null ? dyn.exportReportData(context) as Map<String, dynamic>? : null;
      data ??= {
        'title': loc.translate('sales_report'),
        'headers': [loc.translate('invoice_number'), loc.translate('customer_name'), loc.translate('date'), loc.translate('total_sales_display')],
        'rows': Provider.of<ReportProvider>(context, listen: false)
            .getFilteredSales(null)
            .map((inv) => [inv.id.toString(), inv.customerName.toString(), SafeDateFormat.date(inv.date), (inv.totalAmount - inv.discount).toString()])
            .toList(),
        'baseName': 'advanced_sales_report',
      };
    } else if (idx == 4) {
      final dynP = productPerfKey.currentState as dynamic;
      data = dynP != null && dynP.exportReportData != null ? dynP.exportReportData(context) as Map<String, dynamic>? : null;
      data ??= {
        'title': loc.translate('product_activity'),
        'headers': [loc.translate('product_name'), loc.translate('units_sold'), loc.translate('total_sales_display')],
        'rows': Provider.of<ReportProvider>(context, listen: false)
            .getProductPerformance(null)
            .map((p) => [p.product.name, p.unitsSold.toString(), p.totalRevenue.toString()])
            .toList(),
        'baseName': 'advanced_product_performance',
      };
    } else if (idx == 6) {
      final dynO = ownerFinanceKey.currentState as dynamic;
      data = dynO != null && dynO.exportReportData != null ? dynO.exportReportData(context) as Map<String, dynamic>? : null;
      data ??= {
        'title': loc.translate('owner_finance'),
        'headers': [loc.translate('item'), loc.translate('amount')],
        'rows': <List<String>>[],
        'baseName': 'advanced_owner_finance',
      };
    }

    if (data == null) return;
    await ReportPrintingHelper.printReport(
      baseName: (data['baseName'] ?? data['title']).toString(),
      subfolder: 'advanced_reports',
      buildPdf: () async => await AdvancedReportsPdfHelper.generateReportForTable(
        loc: loc,
        title: data!['title'].toString(),
        headers: List<String>.from(data['headers'] as List),
        rows: List<List<String>>.from((data['rows'] as List).map((r) => List<String>.from((r as List).map((c) => c?.toString() ?? '')))),
        preparedBy: preparedBy,
        settings: settings,
        summary: data['summary'] != null ? Map<String, String>.from(data['summary'] as Map) : null,
      ),
    );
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
                  ],
                ),
              ),
              IconButton(
                tooltip: loc?.translate('export') ?? 'Export PDF',
                onPressed: _exportCurrentTab,
                icon: Icon(Icons.picture_as_pdf_outlined, color: scheme.primary),
              ),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              AccountantOverviewTab(onJumpToTab: _jumpToTab),
              DayReportTab(key: dayReportKey),
              const AccountantScreen(embedded: true),
              SalesProfitTab(key: salesProfitKey),
              ProductPerformanceTab(key: productPerfKey),
              const DebtManagementScreen(embedded: true),
              OwnerFinanceTab(key: ownerFinanceKey),
              const BankScreen(embedded: true),
              const ExpenditureListScreen(embedded: true),
            ],
          ),
        ),
      ],
    ),
    );
  }
}
