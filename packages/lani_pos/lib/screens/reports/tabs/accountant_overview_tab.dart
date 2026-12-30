import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lani_design/lani_design.dart';
import 'package:provider/provider.dart';
import '../../../helpers/accountant_books.dart';
import '../../../helpers/app_localizations.dart';
import '../../../helpers/owner_finance_math.dart';
import '../../../widgets/row_skeleton.dart';
import '../../../providers/accountant_close_provider.dart';
import '../../../providers/bank_provider.dart';
import '../../../providers/customer_provider.dart';
import '../../../providers/expenditure_provider.dart';
import '../../../providers/report_provider.dart';
import '../../../providers/return_invoice_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../providers/user_provider.dart';

/// Fast KPI overview for the Advanced Accountant hub.
class AccountantOverviewTab extends StatefulWidget {
  final void Function(int tabIndex) onJumpToTab;

  const AccountantOverviewTab({super.key, required this.onJumpToTab});

  @override
  State<AccountantOverviewTab> createState() => _AccountantOverviewTabState();
}

class _AccountantOverviewTabState extends State<AccountantOverviewTab> {
  bool _loading = true;
  OwnerFinanceSnapshot? _finance;
  ProfitSnapshot? _profit;

  DateTimeRange get _monthRange {
    final now = DateTime.now();
    return DateTimeRange(start: DateTime(now.year, now.month, 1), end: now);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final reports = Provider.of<ReportProvider>(context, listen: false);
    final customers = Provider.of<CustomerProvider>(context, listen: false);
    final bank = Provider.of<BankProvider>(context, listen: false);
    final expenditure = Provider.of<ExpenditureProvider>(context, listen: false);
    final returns = Provider.of<ReturnInvoiceProvider>(context, listen: false);
    final close = Provider.of<AccountantCloseProvider>(context, listen: false);

    await Future.wait([
      bank.init(),
      expenditure.fetchAndSet(),
      close.load(),
    ]);

    final range = _monthRange;
    final sales = reports.getFilteredSales(range);
    final monthReturns = returns.returnInvoices.where((ret) => ownerFinanceInRange(ret.date, range)).toList();
    final finance = computeOwnerFinance(
      sales: reports.getFilteredSales(null),
      returns: returns.returnInvoices,
      debtTransactions: customers.transactions,
      customers: customers.customers,
      expenditures: expenditure.items,
      bankTransactions: bank.transactions,
      bankBalance: bank.totalBalance,
      range: range,
    );
    final profit = computeProfit(sales: sales, returns: monthReturns);

    if (!mounted) return;
    setState(() {
      _finance = finance;
      _profit = profit;
      _loading = false;
    });
  }

  Map<String, dynamic> exportReportData(BuildContext ctx) {
    final loc = AppLocalizations.of(ctx)!;
    final money = NumberFormat('#,##0');
    final finance = _finance;
    final profit = _profit;
    if (finance == null || profit == null) {
      return {
        'title': loc.translate('accountant_overview'),
        'headers': [loc.translate('metric'), loc.translate('value')],
        'rows': <List<String>>[],
        'baseName': 'accountant_overview',
      };
    }
    return {
      'title': loc.translate('accountant_overview'),
      'headers': [loc.translate('metric'), loc.translate('value')],
      'rows': [
        [loc.translate('total_sales'), money.format(finance.netSales)],
        [loc.translate('cost_of_goods'), money.format(profit.cost - profit.returnCost)],
        [loc.translate('gross_profit'), money.format(profit.grossProfit)],
        [loc.translate('cash_in_hand'), money.format(finance.cashInHand)],
        [loc.translate('bank_balance'), money.format(finance.bankBalance)],
        [loc.translate('available_balance'), money.format(finance.available)],
        [loc.translate('customers_owe_shop'), money.format(finance.customersOwe)],
        [loc.translate('shop_owes_customers'), money.format(finance.shopOwesCustomers)],
        [loc.translate('total_expenditure'), money.format(finance.expenditures)],
      ],
      'summary': {
        loc.translate('gross_profit'): money.format(profit.grossProfit),
        loc.translate('available_balance'): money.format(finance.available),
        loc.translate('bank_balance'): money.format(finance.bankBalance),
      },
      'baseName': 'accountant_overview',
    };
  }

  Future<void> _togglePeriodLock() async {
    final close = Provider.of<AccountantCloseProvider>(context, listen: false);
    final user = Provider.of<UserProvider>(context, listen: false).currentUser;
    final now = DateTime.now();
    if (close.isPeriodLocked(now)) {
      await close.unlockPeriod(now);
    } else {
      await close.lockPeriod(now, user?.name ?? user?.username ?? '');
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final close = Provider.of<AccountantCloseProvider>(context);
    final fmt = NumberFormat('#,##0');
    final symbol = settings.currencySymbol;

    if (_loading || _finance == null || _profit == null) {
      return const PosRowSkeleton();
    }

    final finance = _finance!;
    final profit = _profit!;
    final locked = close.isPeriodLocked(DateTime.now());

    return LaniFadeRise(
      child: RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            loc?.translate('accountant_overview') ?? 'This Month Overview',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            loc?.translate('accountant_overview_hint') ??
                'All finance reports in one place. Tap a card to open details.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: LaniOcean.muted),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  locked
                      ? (loc?.translate('period_locked') ?? 'This month is locked')
                      : (loc?.translate('lock_period') ?? 'Lock month'),
                ),
              ),
              TextButton(
                onPressed: _togglePeriodLock,
                child: Text(locked
                    ? (loc?.translate('unlock_period') ?? 'Unlock month')
                    : (loc?.translate('lock_period') ?? 'Lock month')),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _kpiCard(context, icon: Icons.point_of_sale, color: LaniOcean.success, title: loc?.translate('total_sales') ?? 'Total sales', value: '${fmt.format(finance.netSales)} $symbol', onTap: () => widget.onJumpToTab(3)),
              _kpiCard(context, icon: Icons.trending_up, color: LaniPos.primary, title: loc?.translate('gross_profit') ?? 'Gross profit', value: '${fmt.format(profit.grossProfit)} $symbol', onTap: () => widget.onJumpToTab(3)),
              _kpiCard(context, icon: Icons.payments, color: LaniPos.primary, title: loc?.translate('debt_payments') ?? 'Debt Payments', value: '${fmt.format(finance.debtCollections)} $symbol', onTap: () => widget.onJumpToTab(5)),
              _kpiCard(context, icon: Icons.money_off, color: LaniOcean.warning, title: loc?.translate('expenditures') ?? 'Expenditures', value: '${fmt.format(finance.expenditures)} $symbol', onTap: () => widget.onJumpToTab(8)),
              _kpiCard(context, icon: Icons.account_balance_wallet, color: LaniPos.primaryDeep, title: loc?.translate('available_balance') ?? 'Available', value: '${fmt.format(finance.available)} $symbol', onTap: () => widget.onJumpToTab(6)),
              _kpiCard(context, icon: Icons.book, color: LaniOcean.danger, title: loc?.translate('customers_owe_shop') ?? 'Customers owe the shop', value: '${fmt.format(finance.customersOwe)} $symbol', onTap: () => widget.onJumpToTab(5)),
              _kpiCard(context, icon: Icons.savings_outlined, color: LaniPos.primary, title: loc?.translate('shop_owes_customers') ?? 'Shop owes customers', value: '${fmt.format(finance.shopOwesCustomers)} $symbol', onTap: () => widget.onJumpToTab(5)),
              _kpiCard(context, icon: Icons.account_balance, color: LaniPos.accent, title: loc?.translate('bank_balance') ?? 'Bank', value: '${fmt.format(finance.bankBalance)} $symbol', onTap: () => widget.onJumpToTab(7)),
              _kpiCard(context, icon: Icons.local_shipping_outlined, color: LaniOcean.warning, title: loc?.translate('purchases') ?? 'Purchases', value: loc?.translate('supplier_debt') ?? 'Supplier debt', onTap: () => widget.onJumpToTab(9)),
            ],
          ),
          const SizedBox(height: 24),
          Text(
            loc?.translate('quick_actions') ?? 'Quick Actions',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(avatar: const Icon(Icons.today, size: 18), label: Text(loc?.translate('day_report') ?? 'Day Report'), onPressed: () => widget.onJumpToTab(1)),
              ActionChip(avatar: const Icon(Icons.receipt_long, size: 18), label: Text(loc?.translate('invoices') ?? 'Invoices'), onPressed: () => widget.onJumpToTab(2)),
              ActionChip(avatar: const Icon(Icons.analytics, size: 18), label: Text(loc?.translate('sales_report') ?? 'Sales'), onPressed: () => widget.onJumpToTab(3)),
              ActionChip(avatar: const Icon(Icons.inventory_2, size: 18), label: Text(loc?.translate('product_activity') ?? 'Products'), onPressed: () => widget.onJumpToTab(4)),
              ActionChip(avatar: const Icon(Icons.pie_chart, size: 18), label: Text(loc?.translate('owner_finance') ?? 'Owner Finance'), onPressed: () => widget.onJumpToTab(6)),
              ActionChip(avatar: const Icon(Icons.local_shipping_outlined, size: 18), label: Text(loc?.translate('purchases') ?? 'Purchases'), onPressed: () => widget.onJumpToTab(7)),
            ],
          ),
        ],
      ),
    ),
    );
  }

  Widget _kpiCard(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String title,
    required String value,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    final width = MediaQuery.of(context).size.width;
    final cardWidth = width > 1100 ? (width - 80) / 3 : (width > 700 ? (width - 56) / 2 : width - 32);
    return SizedBox(
      width: cardWidth.clamp(220, 420),
      child: LaniPanel(
        padding: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: color.withValues(alpha: 0.15),
                  child: Icon(icon, color: color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: Theme.of(context).textTheme.bodyMedium),
                      const SizedBox(height: 4),
                      Text(value, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                      if (subtitle != null)
                        Text(subtitle, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: LaniOcean.muted)),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: LaniOcean.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
