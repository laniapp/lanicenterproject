import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lani_design/lani_design.dart';
import 'package:provider/provider.dart';
import '../../../helpers/app_localizations.dart';
import '../../../widgets/row_skeleton.dart';
import '../../../helpers/database_helper.dart';
import '../../../providers/bank_provider.dart';
import '../../../providers/customer_provider.dart';
import '../../../providers/expenditure_provider.dart';
import '../../../providers/report_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../models/debt_transaction.dart';

/// Fast KPI overview for the Advanced Accountant hub.
class AccountantOverviewTab extends StatefulWidget {
  final void Function(int tabIndex) onJumpToTab;

  const AccountantOverviewTab({super.key, required this.onJumpToTab});

  @override
  State<AccountantOverviewTab> createState() => _AccountantOverviewTabState();
}

class _AccountantOverviewTabState extends State<AccountantOverviewTab> {
  bool _loading = true;
  double _expenditure = 0;
  double _bankBalance = 0;
  double _totalDebt = 0;
  double _shopOwesCustomers = 0;
  double _cashSales = 0;
  double _debtPayments = 0;
  int _txnCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final now = DateTime.now();
    final range = DateTimeRange(start: DateTime(now.year, now.month, 1), end: now);
    final reports = Provider.of<ReportProvider>(context, listen: false);
    final customers = Provider.of<CustomerProvider>(context, listen: false);
    final bank = Provider.of<BankProvider>(context, listen: false);
    final expenditure = Provider.of<ExpenditureProvider>(context, listen: false);

    await Future.wait([
      bank.init(),
      expenditure.fetchAndSet(),
    ]);

    final sales = reports.getFilteredSales(range);
    final cashSales = sales
        .where((s) => s.paymentMethod.toLowerCase() == 'cash')
        .fold(0.0, (sum, s) => sum + (s.totalAmount - s.discount));
    final debtPayments = customers.transactions
        .where((t) =>
            t.type == TransactionType.payment &&
            !t.date.isBefore(range.start) &&
            !t.date.isAfter(range.end.add(const Duration(days: 1))))
        .fold(0.0, (sum, t) => sum + t.amountIqd);
    final totalDebt = customers.customers.fold(0.0, (sum, c) => sum + (c.totalDebt > 0 ? c.totalDebt : 0));
    final shopOwesCustomers = customers.customers.fold(0.0, (sum, c) => sum + (c.totalDebt < 0 ? c.totalDebt.abs() : 0));
    final exp = await DatabaseHelper().getTotalExpenditureInRange(range.start, range.end);

    if (!mounted) return;
    setState(() {
      _cashSales = cashSales;
      _debtPayments = debtPayments;
      _totalDebt = totalDebt;
      _shopOwesCustomers = shopOwesCustomers;
      _bankBalance = bank.totalBalance;
      _expenditure = exp;
      _txnCount = sales.length;
      _loading = false;
    });
  }

  Map<String, dynamic> exportReportData(BuildContext ctx) {
    final loc = AppLocalizations.of(ctx)!;
    final money = NumberFormat('#,##0');
    final available = _cashSales + _debtPayments - _expenditure;
    return {
      'title': loc.translate('accountant_overview'),
      'headers': [loc.translate('metric'), loc.translate('value')],
      'rows': [
        [loc.translate('total_sales_display'), money.format(_cashSales)],
        [loc.translate('transactions'), '$_txnCount'],
        [loc.translate('debt_payments'), money.format(_debtPayments)],
        [loc.translate('expenditures'), money.format(_expenditure)],
        [loc.translate('available_balance'), money.format(available)],
        [loc.translate('customers_owe_shop'), money.format(_totalDebt)],
        [loc.translate('shop_owes_customers'), money.format(_shopOwesCustomers)],
        [loc.translate('bank_balance'), money.format(_bankBalance)],
      ],
      'summary': {
        loc.translate('available_balance'): money.format(available),
        loc.translate('bank_balance'): money.format(_bankBalance),
      },
      'baseName': 'accountant_overview',
    };
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final fmt = NumberFormat('#,##0');
    final symbol = settings.currencySymbol;

    if (_loading) {
      return const PosRowSkeleton();
    }

    final available = _cashSales + _debtPayments - _expenditure;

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
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _kpiCard(
                context,
                icon: Icons.point_of_sale,
                color: LaniOcean.success,
                title: loc?.translate('total_sales_display') ?? 'Cash Sales',
                value: '${fmt.format(_cashSales)} $symbol',
                subtitle: '${loc?.translate('transactions') ?? 'Transactions'}: $_txnCount',
                onTap: () => widget.onJumpToTab(1),
              ),
              _kpiCard(
                context,
                icon: Icons.payments,
                color: LaniPos.primary,
                title: loc?.translate('debt_payments') ?? 'Debt Payments',
                value: '${fmt.format(_debtPayments)} $symbol',
                onTap: () => widget.onJumpToTab(5),
              ),
              _kpiCard(
                context,
                icon: Icons.money_off,
                color: LaniOcean.warning,
                title: loc?.translate('expenditures') ?? 'Expenditures',
                value: '${fmt.format(_expenditure)} $symbol',
                onTap: () => widget.onJumpToTab(8),
              ),
              _kpiCard(
                context,
                icon: Icons.account_balance_wallet,
                color: LaniPos.primaryDeep,
                title: loc?.translate('available_balance') ?? 'Available',
                value: '${fmt.format(available)} $symbol',
                onTap: () => widget.onJumpToTab(6),
              ),
              _kpiCard(
                context,
                icon: Icons.book,
                color: LaniOcean.danger,
                title: loc?.translate('customers_owe_shop') ?? 'Customers owe the shop',
                value: '${fmt.format(_totalDebt)} $symbol',
                onTap: () => widget.onJumpToTab(5),
              ),
              _kpiCard(
                context,
                icon: Icons.savings_outlined,
                color: LaniPos.primary,
                title: loc?.translate('shop_owes_customers') ?? 'Shop owes customers',
                value: '${fmt.format(_shopOwesCustomers)} $symbol',
                onTap: () => widget.onJumpToTab(5),
              ),
              _kpiCard(
                context,
                icon: Icons.account_balance,
                color: LaniPos.accent,
                title: loc?.translate('bank_balance') ?? 'Bank',
                value: '${fmt.format(_bankBalance)} $symbol',
                onTap: () => widget.onJumpToTab(7),
              ),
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
              ActionChip(
                avatar: const Icon(Icons.today, size: 18),
                label: Text(loc?.translate('day_report') ?? 'Day Report'),
                onPressed: () => widget.onJumpToTab(1),
              ),
              ActionChip(
                avatar: const Icon(Icons.receipt_long, size: 18),
                label: Text(loc?.translate('invoices') ?? 'Invoices'),
                onPressed: () => widget.onJumpToTab(2),
              ),
              ActionChip(
                avatar: const Icon(Icons.analytics, size: 18),
                label: Text(loc?.translate('sales_report') ?? 'Sales'),
                onPressed: () => widget.onJumpToTab(3),
              ),
              ActionChip(
                avatar: const Icon(Icons.inventory_2, size: 18),
                label: Text(loc?.translate('product_activity') ?? 'Products'),
                onPressed: () => widget.onJumpToTab(4),
              ),
              ActionChip(
                avatar: const Icon(Icons.pie_chart, size: 18),
                label: Text(loc?.translate('owner_finance') ?? 'Owner Finance'),
                onPressed: () => widget.onJumpToTab(6),
              ),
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
