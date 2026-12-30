import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../../helpers/app_localizations.dart';
import '../../../widgets/row_skeleton.dart';
import '../../../helpers/safe_date_format.dart';
import '../../../providers/report_provider.dart';
import '../../../helpers/database_helper.dart';
import '../../../providers/bank_provider.dart';
import '../../../providers/expenditure_provider.dart';
import '../../../providers/customer_provider.dart';
import '../../../models/debt_transaction.dart';

class OwnerFinanceTab extends StatefulWidget {
  const OwnerFinanceTab({super.key});

  @override
  State<OwnerFinanceTab> createState() => _OwnerFinanceTabState();
}

class _OwnerFinanceTabState extends State<OwnerFinanceTab> {
  DateTimeRange? _range;
  bool _loading = true;

  // Provide export data so AdvancedReportsScreen can export the live tab view
  Map<String, dynamic> exportReportData(BuildContext ctx) {
    // We'll synchronously build rows/summary using the same logic as _computeMetrics
    // Note: _computeMetrics is async because it queries DB for expenditures; here we return a summary placeholder
    // that AdvancedReportsScreen will fallback to recomputing if needed. But we will compute what we can from providers.
    final loc = AppLocalizations.of(ctx)!;
    final report = Provider.of<ReportProvider>(ctx, listen: false);
    final bankProv = Provider.of<BankProvider>(ctx, listen: false);
    final customerProv = Provider.of<CustomerProvider>(ctx, listen: false);
    final expProv = Provider.of<ExpenditureProvider>(ctx, listen: false);

    // cash sales in range
    final sales = report.getFilteredSales(_range).where((s) => s.paymentMethod == 'cash');
    double totalSales = sales.fold(0.0, (p, s) => p + (s.totalAmount - s.discount));
  // payments and debts in range; debts subtract so net effect is correct
  final payments = customerProv.transactions.where((tx) => tx.type == TransactionType.payment && (_range == null || (tx.date.isAfter(_range!.start) && tx.date.isBefore(_range!.end.add(const Duration(days: 1))))));
  final paymentsSum = payments.fold(0.0, (p, t) => p + t.amountIqd);
  final debts = customerProv.transactions.where((tx) => tx.type == TransactionType.debt && (_range == null || (tx.date.isAfter(_range!.start) && tx.date.isBefore(_range!.end.add(const Duration(days: 1))))));
  final debtsSum = debts.fold(0.0, (p, t) => p + t.amountIqd);
  totalSales += (paymentsSum - debtsSum);
  final totalDebt = customerProv.customers.fold<double>(0.0, (s, c) => s + (c.totalDebt > 0 ? c.totalDebt : 0));
  final shopOwesCustomers = customerProv.customers.fold<double>(0.0, (s, c) => s + (c.totalDebt < 0 ? c.totalDebt.abs() : 0));

    final sent = bankProv.transactions.where((t) => _range == null ? t.type == 'send' : (t.type == 'send' && t.date.isAfter(_range!.start) && t.date.isBefore(_range!.end.add(const Duration(days: 1))))).fold(0.0, (s, t) => s + t.amount);
    final received = bankProv.transactions.where((t) => _range == null ? t.type == 'receive' : (t.type == 'receive' && t.date.isAfter(_range!.start) && t.date.isBefore(_range!.end.add(const Duration(days: 1))))).fold(0.0, (s, t) => s + t.amount);

    final totalExpend = expProv.items.where((e) {
      if (_range == null) return true;
      return !e.date.isBefore(_range!.start) &&
          e.date.isBefore(_range!.end.add(const Duration(days: 1)));
    }).fold(0.0, (s, e) => s + e.amount);

    final currentBalance = bankProv.totalBalance + totalSales - totalExpend;

    final nf = NumberFormat('#,##0');

    final summary = {
      loc.translate('total_sales'): nf.format(totalSales),
      loc.translate('customers_owe_shop'): nf.format(totalDebt),
      loc.translate('shop_owes_customers'): nf.format(shopOwesCustomers),
      loc.translate('received_from_owner'): nf.format(received),
      loc.translate('sent_to_owner'): nf.format(sent),
      loc.translate('total_expenditure'): nf.format(totalExpend),
      loc.translate('bank_balance'): nf.format(currentBalance),
    };

    final rows = [
      [loc.translate('total_sales'), nf.format(totalSales)],
      [loc.translate('customers_owe_shop'), nf.format(totalDebt)],
      [loc.translate('shop_owes_customers'), nf.format(shopOwesCustomers)],
      [loc.translate('received_from_owner'), nf.format(received)],
      [loc.translate('sent_to_owner'), nf.format(sent)],
      [loc.translate('total_expenditure'), nf.format(totalExpend)],
      [loc.translate('bank_balance'), nf.format(currentBalance)],
    ];

    return {
      'title': loc.translate('owner_finance_summary'),
      'headers': [loc.translate('metric'), loc.translate('value')],
      'rows': rows,
      'baseName': 'owner_finance_summary',
      'summary': summary,
    };
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Capture providers synchronously, then perform async work to avoid using
      // BuildContext across an async gap (fixes use_build_context_synchronously info).
      final bankProv = Provider.of<BankProvider>(context, listen: false);
      final expProv = Provider.of<ExpenditureProvider>(context, listen: false);
      Future.microtask(() async {
        await bankProv.init();
        await expProv.fetchAndSet();
        if (!mounted) return;
        setState(() => _loading = false);
      });
    });
  }

  Future<Map<String, dynamic>> _computeMetrics() async {
  final report = Provider.of<ReportProvider>(context, listen: false);
  final bankProv = Provider.of<BankProvider>(context, listen: false);

    // Sales total: only cash sales within range
  final sales = report.getFilteredSales(_range).where((s) => s.paymentMethod == 'cash').toList();
    double totalSales = 0.0;
    for (var s in sales) {
      totalSales += (s.totalAmount - s.discount);
    }

  // Add customer payments (debt payments) recorded in CustomerProvider within the same range,
  // but subtract debt entries so that debt sale + payment net to zero
  final customerProv = Provider.of<CustomerProvider>(context, listen: false);
  final payments = customerProv.transactions.where((tx) => tx.type == TransactionType.payment && (_range == null || (tx.date.isAfter(_range!.start) && tx.date.isBefore(_range!.end.add(const Duration(days: 1))))));
  final paymentsSum = payments.fold(0.0, (s, t) => s + t.amountIqd);
  final debts = customerProv.transactions.where((tx) => tx.type == TransactionType.debt && (_range == null || (tx.date.isAfter(_range!.start) && tx.date.isBefore(_range!.end.add(const Duration(days: 1))))));
  final debtsSum = debts.fold(0.0, (s, t) => s + t.amountIqd);
  totalSales += (paymentsSum - debtsSum);
  final totalDebt = customerProv.customers.fold<double>(0.0, (sum, c) => sum + (c.totalDebt > 0 ? c.totalDebt : 0));
  final shopOwesCustomers = customerProv.customers.fold<double>(0.0, (sum, c) => sum + (c.totalDebt < 0 ? c.totalDebt.abs() : 0));

    // Sent to owner = sum of bank transactions where type == 'send'
    final sent = bankProv.transactions.where((t) {
      if (_range == null) return t.type == 'send';
      return t.type == 'send' && t.date.isAfter(_range!.start) && t.date.isBefore(_range!.end.add(const Duration(days: 1)));
    }).fold(0.0, (s, t) => s + t.amount);

    // Received from owner = sum of 'receive' transactions in range
    final received = bankProv.transactions.where((t) {
      if (_range == null) return t.type == 'receive';
      return t.type == 'receive' && t.date.isAfter(_range!.start) && t.date.isBefore(_range!.end.add(const Duration(days: 1)));
    }).fold(0.0, (s, t) => s + t.amount);

    // Total expenditures
    final db = DatabaseHelper();
    final totalExpend = await db.getTotalExpenditureInRange(_range?.start, _range?.end);

    // Available = bank + period sales − expenditures (spending reduces balance)
    final currentBalance = bankProv.totalBalance + totalSales - totalExpend;

    return {
      'totalSales': totalSales,
      'totalDebt': totalDebt,
      'shopOwesCustomers': shopOwesCustomers,
      'sentToOwner': sent,
  'ownerReceived': received,
  'totalExpenditure': totalExpend,
  // include sales in the returned balance so exports can reuse this value
  'currentBalance': currentBalance,
    };
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final nf = NumberFormat('#,##0');
    return _loading ? const PosRowSkeleton() : Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(8.0),
          child: Row(children: [
            ElevatedButton(onPressed: () async {
              final picked = await showDateRangePicker(context: context, firstDate: DateTime(2000), lastDate: DateTime.now(), initialDateRange: _range);
              if (picked != null) setState(() => _range = picked);
            }, child: Text(_range == null
                ? (loc?.translate('select_date_range') ?? 'Select date range')
                : SafeDateFormat.range(_range!.start, _range!.end))),
            const SizedBox(width: 12),
            ElevatedButton(onPressed: () => setState(() => _range = null), child: Text(loc?.translate('clear') ?? 'Clear')),
          ]),
        ),
        FutureBuilder<Map<String, dynamic>>(
          future: _computeMetrics(),
          builder: (ctx, snap) {
            if (!snap.hasData) return const PosRowSkeleton(rows: 3);
            final data = snap.data!;
            return Padding(
              padding: const EdgeInsets.all(12.0),
              child: Column(
                children: [
                        Card(
                          child: ListTile(
                            title: Text(loc?.translate('total_sales') ?? 'Total Sales'),
                            trailing: Text(nf.format(data['totalSales'])),
                          ),
                        ),
                  Card(
                    child: ListTile(
                      title: Text(loc?.translate('sent_to_owner') ?? 'Sent to owner'),
                      trailing: Text(nf.format(data['sentToOwner'])),
                    ),
                  ),
                  Card(
                    child: ListTile(
                      title: Text(loc?.translate('received_from_owner') ?? 'Received from owner'),
                      trailing: Text(nf.format((data['ownerReceived'] ?? 0.0) as double)),
                    ),
                  ),
                  Card(
                    child: ListTile(
                      title: Text(loc?.translate('total_expenditure') ?? 'Total Expenditure'),
                      trailing: Text(nf.format(data['totalExpenditure'])),
                    ),
                  ),
                    Card(
                      child: ListTile(
                        title: Text(loc?.translate('customers_owe_shop') ?? 'Customers owe the shop'),
                        trailing: Text(nf.format(data['totalDebt'] ?? 0.0)),
                      ),
                    ),
                    Card(
                      child: ListTile(
                        title: Text(loc?.translate('shop_owes_customers') ?? 'Shop owes customers'),
                        trailing: Text(nf.format(data['shopOwesCustomers'] ?? 0.0)),
                      ),
                    ),
                    // Bank balance: use theme-aware colors so it remains readable in dark mode
                  Builder(builder: (ctx) {
                    final scheme = Theme.of(ctx).colorScheme;
                    final bg = scheme.secondaryContainer; // good contrast background
                    final fg = scheme.onSecondaryContainer; // readable on top of bg
                    return Card(
                      color: bg,
                      child: ListTile(
                        title: Text(loc?.translate('bank_balance') ?? 'Current Balance', style: TextStyle(color: fg)),
                        trailing: Text(nf.format(data['currentBalance']), style: TextStyle(color: fg, fontWeight: FontWeight.bold)),
                      ),
                    );
                  }),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}
