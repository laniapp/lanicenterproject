import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lani_design/lani_design.dart';
import 'package:provider/provider.dart';
import '../helpers/app_localizations.dart';
import '../helpers/responsive.dart';
import '../providers/customer_provider.dart';
import '../providers/product_provider.dart';
import '../providers/report_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/role_display_widget.dart';
import './advanced_accountant_screen.dart';
import './admin_panel_screen.dart';
import './cashier_screen.dart';
import './debt_management_screen.dart';
import './inventory_hub_screen.dart';
import './settings_screen.dart';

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
    final customerProvider = Provider.of<CustomerProvider>(context, listen: false);
    await productProvider.fetchAndSetProducts();
    if (!context.mounted) return;
    await customerProvider.fetchAndSetCustomers();
  }

  DateTimeRange _rangeFor(DashboardFilter filter) {
    final now = DateTime.now();
    switch (filter) {
      case DashboardFilter.today:
        return DateTimeRange(
          start: DateTime(now.year, now.month, now.day),
          end: now,
        );
      case DashboardFilter.week:
        return DateTimeRange(
          start: now.subtract(const Duration(days: 7)),
          end: now,
        );
      case DashboardFilter.month:
        return DateTimeRange(
          start: DateTime(now.year, now.month, 1),
          end: now,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<SettingsProvider>(context);
    final reportProvider = Provider.of<ReportProvider>(context);
    final products = Provider.of<ProductProvider>(context);
    final customers = Provider.of<CustomerProvider>(context);
    final loc = AppLocalizations.of(context);
    final compact = AppResponsive.isCompact(context);
    final currencyFormat = NumberFormat('#,##0');
    final dateRange = _rangeFor(_filter);
    final filteredSales = reportProvider.getFilteredSales(dateRange);
    final totalSales = filteredSales.fold(
      0.0,
      (sum, sale) => sum + (sale.totalAmount - sale.discount),
    );
    final totalDiscount = filteredSales.fold(0.0, (sum, sale) => sum + sale.discount);
    final transactionCount = filteredSales.length;
    final averageSale = transactionCount == 0 ? 0.0 : totalSales / transactionCount;
    final topProducts = reportProvider.getProductPerformance(dateRange).take(5).toList();
    final lowStock = products.lowStockItems.take(5).toList();
    final debtors = customers.customers.where((c) => c.totalDebt > 0).toList()
      ..sort((a, b) => b.totalDebt.compareTo(a.totalDebt));
    final openDebt = debtors.fold(0.0, (sum, c) => sum + c.totalDebt);
    final symbol = settings.currencySymbol;

    String money(double value) => '${currencyFormat.format(value)} $symbol';

    return RefreshIndicator(
      onRefresh: () => _refreshData(context),
      child: ListView(
        padding: AppResponsive.pagePadding(context),
        children: [
          if (!compact)
            Padding(
              padding: const EdgeInsets.only(bottom: LaniSpace.sm),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: RoleDisplayWidget(),
              ),
            ),
          Wrap(
            spacing: LaniSpace.sm,
            runSpacing: LaniSpace.sm,
            children: [
              LaniFilterChip(
                label: loc?.today ?? 'Today',
                selected: _filter == DashboardFilter.today,
                onSelected: (_) => setState(() => _filter = DashboardFilter.today),
              ),
              LaniFilterChip(
                label: loc?.thisWeek ?? 'This Week',
                selected: _filter == DashboardFilter.week,
                onSelected: (_) => setState(() => _filter = DashboardFilter.week),
              ),
              LaniFilterChip(
                label: loc?.thisMonth ?? 'This Month',
                selected: _filter == DashboardFilter.month,
                onSelected: (_) => setState(() => _filter = DashboardFilter.month),
              ),
            ],
          ),
          const SizedBox(height: LaniSpace.lg),
          _KpiGrid(
            children: [
              _KpiTile(
                label: loc?.totalSales ?? 'Total Sales',
                value: money(totalSales),
                icon: Icons.point_of_sale,
                tone: LaniTone.primary,
              ),
              _KpiTile(
                label: loc?.translate('discount_label') ?? 'Discount',
                value: money(totalDiscount),
                icon: Icons.sell_outlined,
                tone: LaniTone.success,
              ),
              _KpiTile(
                label: loc?.translate('transactions') ?? 'Transactions',
                value: transactionCount.toString(),
                icon: Icons.receipt_long,
                tone: LaniTone.warning,
              ),
              _KpiTile(
                label: loc?.translate('average_sale') ?? 'Average sale',
                value: money(averageSale),
                icon: Icons.payments_outlined,
                tone: LaniTone.info,
              ),
            ],
          ),
          const SizedBox(height: LaniSpace.lg),
          _buildQuickLinks(context),
          const SizedBox(height: LaniSpace.lg),
          _InsightPair(
            compact: compact,
            left: _InsightPanel(
              title: loc?.translate('top_selling_products') ?? 'Top Selling Products',
              icon: Icons.star_outline,
              emptyText: loc?.noSalesFound ?? 'No sales found',
              emptyAction: loc?.translate('cashier') ?? 'Cashier',
              onEmptyAction: () => widget.onSelectScreen(CashierScreen.routeName),
              children: [
                for (final item in topProducts)
                  LaniTgCell(
                    title: item.product.name,
                    subtitle:
                        '${loc?.translate('quantity_sold') ?? 'Quantity sold'}: ${item.netUnitsSold}',
                    dense: true,
                    onTap: () => widget.onSelectScreen(AdminPanelScreen.routeName),
                  ),
              ],
            ),
            right: _InsightPanel(
              title: loc?.translate('low_stock_products') ?? 'Low Stock Products',
              icon: Icons.inventory_2_outlined,
              emptyText: loc?.translate('no_low_stock_now') ?? 'No low-stock products',
              emptyAction: loc?.translate('inventory') ?? 'Inventory',
              onEmptyAction: () =>
                  widget.onSelectScreen(InventoryHubScreen.routeName),
              children: [
                for (final product in lowStock)
                  LaniTgCell(
                    title: product.name,
                    subtitle:
                        '${loc?.translate('quantity_in_stock') ?? 'Quantity in stock'}: ${product.stock}',
                    dense: true,
                    onTap: () =>
                        widget.onSelectScreen(InventoryHubScreen.routeName),
                  ),
              ],
            ),
          ),
          const SizedBox(height: LaniSpace.lg),
          _InsightPanel(
            title: loc?.translate('open_debt') ?? 'Open Debt',
            icon: Icons.account_balance_wallet_outlined,
            emptyText: loc?.translate('no_open_debt') ?? 'No open debt',
            emptyAction: loc?.translate('debt_management') ?? 'Debt Management',
            onEmptyAction: () =>
                widget.onSelectScreen(DebtManagementScreen.routeName),
            trailing: debtors.isEmpty
                ? null
                : Text(
                    money(openDebt),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
            children: [
              for (final customer in debtors.take(5))
                LaniTgCell(
                  title: customer.name,
                  subtitle: money(customer.totalDebt),
                  dense: true,
                  onTap: () =>
                      widget.onSelectScreen(DebtManagementScreen.routeName),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickLinks(BuildContext context) {
    final hideCashier = Provider.of<SettingsProvider>(context).phoneDataEntryMode;
    final loc = AppLocalizations.of(context);
    final links = <Widget>[
      LaniQuickAction(
        icon: Icons.receipt,
        label: loc?.translate('invoices') ?? 'Invoices',
        onTap: () => widget.onSelectScreen(AdvancedAccountantScreen.routeName),
      ),
      if (!hideCashier)
        LaniQuickAction(
          icon: Icons.point_of_sale,
          label: loc?.translate('cashier') ?? 'Cashier',
          onTap: () => widget.onSelectScreen(CashierScreen.routeName),
        ),
      LaniQuickAction(
        icon: Icons.inventory_2_outlined,
        label: loc?.productManagement ?? 'Products',
        onTap: () => widget.onSelectScreen(AdminPanelScreen.routeName),
      ),
      LaniQuickAction(
        icon: Icons.account_balance_wallet_outlined,
        label: loc?.translate('debt_management') ?? 'Debt Management',
        onTap: () => widget.onSelectScreen(DebtManagementScreen.routeName),
      ),
      LaniQuickAction(
        icon: Icons.settings,
        label: loc?.settings ?? 'Settings',
        onTap: () => widget.onSelectScreen(SettingsScreen.routeName),
      ),
    ];

    return LaniPanel(
      padding: const EdgeInsets.symmetric(
        horizontal: LaniSpace.md,
        vertical: LaniSpace.md,
      ),
      child: Wrap(
        spacing: LaniSpace.sm,
        runSpacing: LaniSpace.sm,
        children: links,
      ),
    );
  }
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final cols = width < 600 ? 1 : (width < 980 ? 2 : 4);
        final rows = <Widget>[];
        for (var i = 0; i < children.length; i += cols) {
          final slice = children.skip(i).take(cols).toList();
          rows.add(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var j = 0; j < slice.length; j++) ...[
                  if (j > 0) const SizedBox(width: LaniSpace.md),
                  Expanded(child: slice[j]),
                ],
                for (var j = slice.length; j < cols; j++) ...[
                  const SizedBox(width: LaniSpace.md),
                  const Expanded(child: SizedBox.shrink()),
                ],
              ],
            ),
          );
          if (i + cols < children.length) {
            rows.add(const SizedBox(height: LaniSpace.md));
          }
        }
        return Column(children: rows);
      },
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.tone,
  });

  final String label;
  final String value;
  final IconData icon;
  final LaniTone tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LaniPanel(
      padding: const EdgeInsets.all(LaniSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: laniToneBg(tone),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 18, color: laniToneFg(tone)),
              ),
              const SizedBox(width: LaniSpace.sm),
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: LaniSpace.md),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _InsightPair extends StatelessWidget {
  const _InsightPair({
    required this.compact,
    required this.left,
    required this.right,
  });

  final bool compact;
  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return Column(
        children: [
          left,
          const SizedBox(height: LaniSpace.lg),
          right,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: left),
        const SizedBox(width: LaniSpace.md),
        Expanded(child: right),
      ],
    );
  }
}

class _InsightPanel extends StatelessWidget {
  const _InsightPanel({
    required this.title,
    required this.icon,
    required this.emptyText,
    required this.emptyAction,
    required this.onEmptyAction,
    required this.children,
    this.trailing,
  });

  final String title;
  final IconData icon;
  final String emptyText;
  final String emptyAction;
  final VoidCallback onEmptyAction;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return LaniPanel(
      padding: const EdgeInsets.all(LaniSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LaniPanelHeader(
            title: title,
            badge: Icon(icon, size: 18, color: LaniPos.primary),
            trailing: trailing,
          ),
          if (children.isEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: LaniSpace.md),
              child: Text(
                emptyText,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: LaniOcean.muted,
                ),
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: LaniPrimaryButton(
                label: emptyAction,
                expand: false,
                onPress: onEmptyAction,
              ),
            ),
          ] else
            ...children,
        ],
      ),
    );
  }
}
