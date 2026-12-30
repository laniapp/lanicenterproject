import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lani_design/lani_design.dart';
import 'package:provider/provider.dart';
import '../../../helpers/app_localizations.dart';
import '../../../helpers/pos_user_label.dart';
import '../../../helpers/safe_date_format.dart';
import '../../../models/sale_invoice.dart';
import '../../../models/user.dart';
import '../../../helpers/owner_finance_math.dart';
import '../../../providers/accountant_close_provider.dart';
import '../../../providers/bank_provider.dart';
import '../../../providers/customer_provider.dart';
import '../../../providers/expenditure_provider.dart';
import '../../../providers/report_provider.dart';
import '../../../providers/return_invoice_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../providers/user_provider.dart';

String localizePaymentMethod(AppLocalizations loc, String raw) {
  switch (raw.toLowerCase()) {
    case 'cash':
      return loc.translate('cash');
    case 'debt':
    case 'credit':
      return loc.translate('debt');
    case 'card':
      return loc.translate('card');
    case 'mobile':
      return loc.translate('mobile');
    default:
      return raw;
  }
}

/// Fast one-day sales report with cashier filter + one-tap print.
class DayReportTab extends StatefulWidget {
  const DayReportTab({super.key});

  @override
  State<DayReportTab> createState() => _DayReportTabState();
}

class _DayReportTabState extends State<DayReportTab> {
  DateTime _day = DateTime.now();
  /// null = all cashiers / users
  String? _selectedUserId;

  DateTime get _dayStart => DateTime(_day.year, _day.month, _day.day);

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  List<SaleInvoice> _daySales(ReportProvider reports) {
    final range = DateTimeRange(start: _dayStart, end: _dayStart);
    return reports.getFilteredSales(range).where((inv) {
      if (!_isSameDay(inv.date, _dayStart)) return false;
      if (_selectedUserId == null) return true;
      return inv.userId == _selectedUserId;
    }).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
  }

  String _userLabel(UserProvider users, String userId) {
    return posUserLabel(users, userId, loc: AppLocalizations.of(context));
  }

  /// Users who can appear in the filter (cashiers / admins + anyone who sold that day).
  List<User> _filterUsers(UserProvider users, List<SaleInvoice> dayAll) {
    final byId = <String, User>{};
    for (final u in users.allUsers) {
      if (u.role == UserRole.cashier ||
          u.role == UserRole.admin ||
          u.role == UserRole.itemSupervisor) {
        byId[u.id] = u;
      }
    }
    // Include every userId that appears on invoices that day (even if hidden).
    for (final inv in dayAll) {
      if (inv.userId.isEmpty) continue;
      byId.putIfAbsent(
        inv.userId,
        () => users.getUserById(inv.userId) ??
            User(
              id: inv.userId,
              username: '',
              password: '',
              role: UserRole.cashier,
              name: posUserLabel(
                users,
                inv.userId,
                loc: AppLocalizations.of(context),
              ),
              phoneNumber: '',
              idNumber: '',
            ),
      );
    }
    final list = byId.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  Map<String, dynamic> _metrics(List<SaleInvoice> sales) {
    double cash = 0, debt = 0, discount = 0;
    for (final s in sales) {
      final net = s.totalAmount - s.discount;
      discount += s.discount;
      final method = s.paymentMethod.toLowerCase();
      if (method.contains('debt') || method.contains('credit')) {
        debt += net;
      } else {
        cash += net;
      }
    }
    return {
      'count': sales.length,
      'cash': cash,
      'debt': debt,
      'discount': discount,
      'total': cash + debt,
    };
  }

  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dayStart,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _day = picked;
      _selectedUserId = null;
    });
  }

  void _setQuickDay(DateTime day) {
    setState(() {
      _day = day;
      _selectedUserId = null;
    });
  }

  Map<String, dynamic> exportReportData(BuildContext ctx) {
    final loc = AppLocalizations.of(ctx)!;
    final reports = Provider.of<ReportProvider>(ctx, listen: false);
    final users = Provider.of<UserProvider>(ctx, listen: false);
    final sales = _daySales(reports);
    final m = _metrics(sales);
    final nf = NumberFormat('#,##0');
    final cashierLabel = _selectedUserId == null
        ? (loc.translate('all_cashiers') )
        : _userLabel(users, _selectedUserId!);

    final summary = {
      loc.translate('date'): SafeDateFormat.date(_dayStart),
      loc.translate('cashier'): cashierLabel,
      loc.translate('invoices'): '${m['count']}',
      loc.translate('cash_sales'): nf.format(m['cash']),
      loc.translate('debt_sales'): nf.format(m['debt']),
      loc.translate('total_sales_display'): nf.format(m['total']),
    };

    final rows = sales
        .map((inv) => [
              inv.id,
              SafeDateFormat.time(inv.date),
              inv.customerName,
              _userLabel(users, inv.userId),
              localizePaymentMethod(loc, inv.paymentMethod),
              nf.format(inv.totalAmount - inv.discount),
            ])
        .toList();

    return {
      'title': loc.translate('day_report'),
      'headers': [
        loc.translate('invoice_number'),
        loc.translate('time'),
        loc.translate('customer_name'),
        loc.translate('cashier'),
        loc.translate('payment_method'),
        loc.translate('total_sales_display'),
      ],
      'rows': rows,
      'baseName': 'day_report',
      'summary': summary,
    };
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<AccountantCloseProvider>(context, listen: false).load();
    });
  }

  Future<void> _closeDay(double expectedCash) async {
    final countedCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final loc = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(loc?.translate('close_day') ?? 'Close day'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: countedCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: loc?.translate('counted_cash') ?? 'Counted cash'),
            ),
            TextField(
              controller: noteCtrl,
              decoration: InputDecoration(labelText: loc?.translate('note') ?? 'Note'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(loc?.translate('cancel') ?? 'Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text(loc?.translate('save') ?? 'Save')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final counted = double.tryParse(countedCtrl.text) ?? 0;
    final user = Provider.of<UserProvider>(context, listen: false).currentUser;
    await Provider.of<AccountantCloseProvider>(context, listen: false).closeDay(
      day: _dayStart,
      expectedCash: expectedCash,
      countedCash: counted,
      closedBy: user?.name ?? user?.username ?? '',
      note: noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim(),
    );
  }

  Widget _closeDayCard(BuildContext context, AppLocalizations? loc, NumberFormat nf, String symbol) {
    final reports = Provider.of<ReportProvider>(context, listen: false);
    final customers = Provider.of<CustomerProvider>(context, listen: false);
    final returns = Provider.of<ReturnInvoiceProvider>(context, listen: false);
    final expenditures = Provider.of<ExpenditureProvider>(context, listen: false);
    final bank = Provider.of<BankProvider>(context, listen: false);
    final close = Provider.of<AccountantCloseProvider>(context);
    final range = DateTimeRange(start: _dayStart, end: _dayStart);
    final snap = computeOwnerFinance(
      sales: reports.getFilteredSales(null),
      returns: returns.returnInvoices,
      debtTransactions: customers.transactions,
      customers: customers.customers,
      expenditures: expenditures.items,
      bankTransactions: bank.transactions,
      bankBalance: bank.totalBalance,
      range: range,
    );
    final existing = close.closeFor(_dayStart);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(loc?.translate('close_day') ?? 'Close day', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text('${loc?.translate('cash_in_hand') ?? 'Cash in hand'}: ${nf.format(snap.cashInHand)} $symbol'),
            if (existing != null) ...[
              Text('${loc?.translate('counted_cash') ?? 'Counted cash'}: ${nf.format(existing.countedCash)} $symbol'),
              Text('${loc?.translate('cash_difference') ?? 'Cash difference'}: ${nf.format(existing.difference)} $symbol'),
              Text(loc?.translate('day_closed') ?? 'Day closed'),
            ] else
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton(
                  onPressed: () => _closeDay(snap.cashInHand),
                  child: Text(loc?.translate('close_day') ?? 'Close day'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final settings = Provider.of<SettingsProvider>(context);
    final reports = Provider.of<ReportProvider>(context);
    final users = Provider.of<UserProvider>(context);
    final symbol = settings.currencySymbol;
    final nf = NumberFormat('#,##0');

    final dayAll = reports.getFilteredSales(
      DateTimeRange(start: _dayStart, end: _dayStart),
    ).where((inv) => _isSameDay(inv.date, _dayStart)).toList();
    final filterUsers = _filterUsers(users, dayAll);
    final sales = _daySales(reports);
    final m = _metrics(sales);
    final today = DateTime.now();
    final yesterday = today.subtract(const Duration(days: 1));

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          loc?.translate('day_report') ?? 'Day Report',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(
          loc?.translate('day_report_hint') ??
              'Pick one day and a cashier, then print a clean daily sales report.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey[600]),
        ),
        const SizedBox(height: 16),

        // Date quick picks
        Text(
          loc?.translate('date') ?? 'Date',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ChoiceChip(
              label: Text(loc?.translate('today') ?? 'Today'),
              selected: _isSameDay(_day, today),
              onSelected: (_) => _setQuickDay(today),
            ),
            ChoiceChip(
              label: Text(loc?.translate('yesterday') ?? 'Yesterday'),
              selected: _isSameDay(_day, yesterday),
              onSelected: (_) => _setQuickDay(yesterday),
            ),
            ActionChip(
              avatar: const Icon(Icons.calendar_month, size: 18),
              label: Text(SafeDateFormat.date(_dayStart)),
              onPressed: _pickDay,
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Cashier filter
        Text(
          loc?.translate('cashier') ?? 'Cashier',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilterChip(
              label: Text(loc?.translate('all_cashiers') ?? 'All cashiers'),
              selected: _selectedUserId == null,
              onSelected: (_) => setState(() => _selectedUserId = null),
              avatar: const Icon(Icons.groups_outlined, size: 18),
            ),
            for (final u in filterUsers)
              FilterChip(
                label: Text(posUserLabel(users, u.id, loc: loc)),
                selected: _selectedUserId == u.id,
                onSelected: (_) => setState(() => _selectedUserId = u.id),
                avatar: Icon(
                  u.role == UserRole.admin ? Icons.admin_panel_settings_outlined : Icons.person_outline,
                  size: 18,
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),

        // Summary KPIs
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _kpi(
              context,
              Icons.receipt_long,
              LaniPos.primary,
              loc?.translate('invoices') ?? 'Invoices',
              '${m['count']}',
            ),
            _kpi(
              context,
              Icons.payments,
              LaniOcean.success,
              loc?.translate('cash_sales') ?? 'Cash',
              '${nf.format(m['cash'])} $symbol',
            ),
            _kpi(
              context,
              Icons.credit_card,
              LaniOcean.warning,
              loc?.translate('debt_sales') ?? 'Debt sales',
              '${nf.format(m['debt'])} $symbol',
            ),
            _kpi(
              context,
              Icons.account_balance_wallet,
              LaniPos.primaryDeep,
              loc?.translate('total_sales_display') ?? 'Total',
              '${nf.format(m['total'])} $symbol',
              emphasize: true,
            ),
          ],
        ),
        const SizedBox(height: 20),
        _closeDayCard(context, loc, nf, symbol),
        const SizedBox(height: 20),

        Text(
          loc?.translate('invoices') ?? 'Invoices',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        if (sales.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(
                  loc?.translate('no_sales_for_day') ?? 'No sales for this day / cashier.',
                  style: TextStyle(color: Colors.grey[600]),
                ),
              ),
            ),
          )
        else
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < sales.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  ListTile(
                    dense: true,
                    leading: CircleAvatar(
                      radius: 18,
                      backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                    title: Text(
                      sales[i].id,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${SafeDateFormat.time(sales[i].date)} · ${sales[i].customerName} · ${_userLabel(users, sales[i].userId)}',
                    ),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${nf.format(sales[i].totalAmount - sales[i].discount)} $symbol',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          loc == null ? sales[i].paymentMethod : localizePaymentMethod(loc, sales[i].paymentMethod),
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey[600]),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _kpi(
    BuildContext context,
    IconData icon,
    Color color,
    String title,
    String value, {
    bool emphasize = false,
  }) {
    final width = MediaQuery.of(context).size.width;
    final cardWidth = width > 1100
        ? (width - 80) / 4
        : (width > 700 ? (width - 56) / 2 : width - 32);
    return SizedBox(
      width: cardWidth.clamp(200, 360),
      child: Material(
        color: emphasize
            ? Theme.of(context).colorScheme.secondaryContainer
            : Theme.of(context).cardColor,
        elevation: 1,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: color.withValues(alpha: 0.15),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
