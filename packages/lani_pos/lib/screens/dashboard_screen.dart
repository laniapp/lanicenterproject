import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lani_design/lani_design.dart';
import 'package:provider/provider.dart';
import '../helpers/app_localizations.dart';
import '../helpers/responsive.dart';
import '../providers/report_provider.dart';
import '../providers/product_provider.dart';
import '../providers/settings_provider.dart';
import '../models/product.dart';
import '../models/product_performance.dart' as model;
import '../widgets/role_display_widget.dart';
import './advanced_accountant_screen.dart';
import './settings_screen.dart';
import './admin_panel_screen.dart';
import './cashier_screen.dart';

enum DashboardFilter { today, week, month }

class DashboardScreen extends StatefulWidget {
  static const routeName = '/dashboard';
  final void Function(String screen) onSelectScreen;
  const DashboardScreen({super.key, required this.onSelectScreen});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  DashboardFilter _filter = DashboardFilter.today;

  Future<void> _refreshData(BuildContext context) async {
    if (!context.mounted) return;
    final productProvider = Provider.of<ProductProvider>(context, listen: false);
    await productProvider.fetchAndSetProducts();
    if (!context.mounted) return;
  }

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final currencyFormat = NumberFormat("#,##0");
    final reportProvider = Provider.of<ReportProvider>(context);
    final compact = AppResponsive.isCompact(context);
    final logoPreferred = compact ? 90.0 : 110.0;
    final logoSize = AppResponsive.logoSize(context, preferred: logoPreferred);
    final kpiCols = AppResponsive.gridColumns(
      context,
      phone: 1,
      phoneLandscape: 3,
      tablet: 3,
      desktop: 3,
    );

    final now = DateTime.now();
    DateTimeRange dateRange;
    switch (_filter) {
      case DashboardFilter.today:
        dateRange = DateTimeRange(start: DateTime(now.year, now.month, now.day), end: now);
        break;
      case DashboardFilter.week:
        dateRange = DateTimeRange(start: now.subtract(const Duration(days: 7)), end: now);
        break;
      case DashboardFilter.month:
        dateRange = DateTimeRange(start: DateTime(now.year, now.month, 1), end: now);
        break;
    }

    final filteredSales = reportProvider.getFilteredSales(dateRange);
    final totalSales = filteredSales.fold(0.0, (sum, sale) => sum + (sale.totalAmount - sale.discount));
    final totalDiscount = filteredSales.fold(0.0, (sum, sale) => sum + sale.discount);
    final transactionCount = filteredSales.length;
    final loc = AppLocalizations.of(context);

    // Body-only: HomeScreen already provides the AppBar.
    return RefreshIndicator(
      onRefresh: () => _refreshData(context),
      child: ListView(
        padding: AppResponsive.pagePadding(context),
        children: [
          if (!compact)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: RoleDisplayWidget(),
              ),
            ),
          LaniFadeRise(
            child: Center(
              child: Container(
                width: logoSize + 24,
                height: logoSize + 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: LaniPos.primarySoft.withValues(alpha: 0.85),
                  boxShadow: [
                    BoxShadow(
                      color: LaniPos.primary.withValues(alpha: 0.16),
                      blurRadius: 28,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: LaniBrandMark(
                  size: logoSize * 0.72,
                  brand: LaniAppBrand.pos,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          LaniFadeRise(
            delay: const Duration(milliseconds: 40),
            child: _buildQuickLinks(context),
          ),
          const SizedBox(height: 16),
          LaniFadeRise(
            delay: const Duration(milliseconds: 80),
            child: SegmentedButton<DashboardFilter>(
              segments: [
                ButtonSegment(
                  value: DashboardFilter.today,
                  label: Text(loc?.today ?? 'Today'),
                  icon: compact ? null : const Icon(Icons.today, size: 16),
                ),
                ButtonSegment(
                  value: DashboardFilter.week,
                  label: Text(loc?.thisWeek ?? 'This Week'),
                  icon: compact ? null : const Icon(Icons.calendar_view_week, size: 16),
                ),
                ButtonSegment(
                  value: DashboardFilter.month,
                  label: Text(loc?.thisMonth ?? 'This Month'),
                  icon: compact ? null : const Icon(Icons.calendar_month, size: 16),
                ),
              ],
              selected: {_filter},
              onSelectionChanged: (Set<DashboardFilter> newSelection) {
                setState(() {
                  _filter = newSelection.first;
                });
              },
              style: ButtonStyle(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: WidgetStatePropertyAll(
                  Theme.of(context).textTheme.labelMedium,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          LaniFadeRise(
            delay: const Duration(milliseconds: 120),
            child: GridView.count(
              crossAxisCount: kpiCols,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: kpiCols == 1 ? 3.2 : (compact ? 1.55 : 1.35),
              children: [
                LaniStatCard(
                  label: loc?.totalSales ?? 'Total Sales',
                  value: '${currencyFormat.format(totalSales)} ${settings.currencySymbol}',
                  icon: Icons.point_of_sale,
                  tone: LaniTone.primary,
                ),
                LaniStatCard(
                  label: loc?.translate('discount_label') ?? 'Total Discount',
                  value: '${currencyFormat.format(totalDiscount)} ${settings.currencySymbol}',
                  icon: Icons.sell_outlined,
                  tone: LaniTone.success,
                ),
                LaniStatCard(
                  label: loc?.translate('transactions') ?? 'Transactions',
                  value: transactionCount.toString(),
                  icon: Icons.receipt_long,
                  tone: LaniTone.warning,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          LaniFadeRise(
            delay: const Duration(milliseconds: 160),
            child: _buildInsightsSection(
              loc?.translate('top_selling_products') ?? 'Top Selling Products',
              Icons.star,
              reportProvider.getProductPerformance(dateRange).take(5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickLinks(BuildContext context) {
    final hideCashier = Provider.of<SettingsProvider>(context).phoneDataEntryMode;
    final compact = AppResponsive.isCompact(context);
    final links = <Widget>[
      LaniQuickAction(
        icon: Icons.receipt,
        label: AppLocalizations.of(context)?.translate('invoices') ?? 'Invoices',
        onTap: () => widget.onSelectScreen(AdvancedAccountantScreen.routeName),
      ),
      if (!hideCashier)
        LaniQuickAction(
          icon: Icons.point_of_sale,
          label: AppLocalizations.of(context)?.translate('cashier') ?? 'Cashier',
          onTap: () => widget.onSelectScreen(CashierScreen.routeName),
        ),
      LaniQuickAction(
        icon: Icons.inventory_2_outlined,
        label: AppLocalizations.of(context)?.productManagement ?? 'Products',
        onTap: () => widget.onSelectScreen(AdminPanelScreen.routeName),
      ),
      LaniQuickAction(
        icon: Icons.settings,
        label: AppLocalizations.of(context)?.settings ?? 'Settings',
        onTap: () => widget.onSelectScreen(SettingsScreen.routeName),
      ),
    ];

    return LaniPanel(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 14,
        vertical: compact ? 10 : 12,
      ),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: compact ? 8 : 10,
        runSpacing: compact ? 8 : 10,
        children: links,
      ),
    );
  }

  Widget _buildInsightsSection(String title, IconData icon, Iterable<dynamic> items) {
    return LaniPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LaniPanelHeader(
            title: title,
            badge: Icon(icon, size: 18, color: LaniPos.primary),
          ),
          if (items.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Text(
                  AppLocalizations.of(context)?.noDataAvailable ?? 'No data available',
                  style: TextStyle(color: LaniOcean.muted),
                ),
              ),
            )
          else
            ...items.map((item) => _buildInsightRow(item)),
        ],
      ),
    );
  }

  Widget _buildInsightRow(dynamic item) {
    String title = '';
    String subtitle = '';
    final loc = AppLocalizations.of(context);
    if (item is model.ProductPerformance) {
      title = item.product.name;
      subtitle = '${loc?.translate('quantity_sold') ?? 'Quantity Sold'}: ${item.netUnitsSold}';
    } else if (item is Product) {
      title = item.name;
      subtitle = '${loc?.translate('quantity_in_stock') ?? 'Quantity in Stock'}: ${item.stock}';
    }

    return LaniTgCell(
      title: title,
      subtitle: subtitle,
      dense: true,
      onTap: () => widget.onSelectScreen(AdminPanelScreen.routeName),
    );
  }
}
