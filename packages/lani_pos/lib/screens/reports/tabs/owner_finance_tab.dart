import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../../helpers/app_localizations.dart';
import '../../../helpers/owner_finance_math.dart';
import '../../../widgets/row_skeleton.dart';
import '../../../helpers/safe_date_format.dart';
import '../../../providers/report_provider.dart';
import '../../../providers/bank_provider.dart';
import '../../../providers/expenditure_provider.dart';
import '../../../providers/customer_provider.dart';
import '../../../providers/return_invoice_provider.dart';

class OwnerFinanceTab extends StatefulWidget {
  const OwnerFinanceTab({super.key});

  @override
  State<OwnerFinanceTab> createState() => _OwnerFinanceTabState();
}

class _OwnerFinanceTabState extends State<OwnerFinanceTab> {
  DateTimeRange? _range;
  bool _loading = true;

  OwnerFinanceSnapshot _snapshot(BuildContext ctx, {bool listen = false}) {
    final report = Provider.of<ReportProvider>(ctx, listen: listen);
    final bankProv = Provider.of<BankProvider>(ctx, listen: listen);
    final customerProv = Provider.of<CustomerProvider>(ctx, listen: listen);
    final expProv = Provider.of<ExpenditureProvider>(ctx, listen: listen);
    final returns = Provider.of<ReturnInvoiceProvider>(ctx, listen: listen);
    return computeOwnerFinance(
      sales: report.getFilteredSales(null),
      returns: returns.returnInvoices,
      debtTransactions: customerProv.transactions,
      customers: customerProv.customers,
      expenditures: expProv.items,
      bankTransactions: bankProv.transactions,
      bankBalance: bankProv.totalBalance,
      range: _range,
    );
  }

  Map<String, dynamic> exportReportData(BuildContext ctx) {
    final loc = AppLocalizations.of(ctx)!;
    final snap = _snapshot(ctx);
    final nf = NumberFormat('#,##0');
    final rows = [
      [loc.translate('cash_sales'), nf.format(snap.cashSales)],
      [loc.translate('card_sales'), nf.format(snap.cardSales)],
      [loc.translate('mobile_sales'), nf.format(snap.mobileSales)],
      [loc.translate('debt_sales'), nf.format(snap.debtSales)],
      [loc.translate('total_returns'), nf.format(snap.totalReturns)],
      [loc.translate('total_sales'), nf.format(snap.netSales)],
      [loc.translate('debt_payments'), nf.format(snap.debtCollections)],
      [loc.translate('customers_owe_shop'), nf.format(snap.customersOwe)],
      [loc.translate('shop_owes_customers'), nf.format(snap.shopOwesCustomers)],
      [loc.translate('received_from_owner'), nf.format(snap.receivedFromOwner)],
      [loc.translate('sent_to_owner'), nf.format(snap.sentToOwner)],
      [loc.translate('till_deposit'), nf.format(snap.tillDeposits)],
      [loc.translate('total_expenditure'), nf.format(snap.expenditures)],
      [loc.translate('cash_in_hand'), nf.format(snap.cashInHand)],
      [loc.translate('bank_balance'), nf.format(snap.bankBalance)],
      [loc.translate('available_balance'), nf.format(snap.available)],
    ];
    return {
      'title': loc.translate('owner_finance_summary'),
      'headers': [loc.translate('metric'), loc.translate('value')],
      'rows': rows,
      'baseName': 'owner_finance_summary',
      'summary': {
        loc.translate('total_sales'): nf.format(snap.netSales),
        loc.translate('cash_in_hand'): nf.format(snap.cashInHand),
        loc.translate('bank_balance'): nf.format(snap.bankBalance),
        loc.translate('available_balance'): nf.format(snap.available),
      },
    };
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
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

  Widget _metricCard(String title, double value, NumberFormat nf, {bool emphasize = false}) {
    if (!emphasize) {
      return Card(
        child: ListTile(
          title: Text(title),
          trailing: Text(nf.format(value)),
        ),
      );
    }
    return Builder(builder: (ctx) {
      final scheme = Theme.of(ctx).colorScheme;
      final bg = scheme.secondaryContainer;
      final fg = scheme.onSecondaryContainer;
      return Card(
        color: bg,
        child: ListTile(
          title: Text(title, style: TextStyle(color: fg)),
          trailing: Text(nf.format(value), style: TextStyle(color: fg, fontWeight: FontWeight.bold)),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final nf = NumberFormat('#,##0');
    if (_loading) return const PosRowSkeleton();
    final snap = _snapshot(context, listen: true);
    return Column(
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
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(12.0),
            children: [
              _metricCard(loc?.translate('cash_sales') ?? 'Cash sales', snap.cashSales, nf),
              _metricCard(loc?.translate('card_sales') ?? 'Card sales', snap.cardSales, nf),
              _metricCard(loc?.translate('mobile_sales') ?? 'Mobile sales', snap.mobileSales, nf),
              _metricCard(loc?.translate('debt_sales') ?? 'Debt sales', snap.debtSales, nf),
              _metricCard(loc?.translate('total_returns') ?? 'Total returns', snap.totalReturns, nf),
              _metricCard(loc?.translate('total_sales') ?? 'Total Sales', snap.netSales, nf),
              _metricCard(loc?.translate('debt_payments') ?? 'Debt Payments', snap.debtCollections, nf),
              _metricCard(loc?.translate('customers_owe_shop') ?? 'Customers owe the shop', snap.customersOwe, nf),
              _metricCard(loc?.translate('shop_owes_customers') ?? 'Shop owes customers', snap.shopOwesCustomers, nf),
              _metricCard(loc?.translate('sent_to_owner') ?? 'Sent to owner', snap.sentToOwner, nf),
              _metricCard(loc?.translate('received_from_owner') ?? 'Received from owner', snap.receivedFromOwner, nf),
              _metricCard(loc?.translate('till_deposit') ?? 'Till deposit', snap.tillDeposits, nf),
              _metricCard(loc?.translate('total_expenditure') ?? 'Total Expenditure', snap.expenditures, nf),
              _metricCard(loc?.translate('cash_in_hand') ?? 'Cash in hand', snap.cashInHand, nf),
              _metricCard(loc?.translate('bank_balance') ?? 'Bank balance', snap.bankBalance, nf, emphasize: true),
              _metricCard(loc?.translate('available_balance') ?? 'Available', snap.available, nf, emphasize: true),
            ],
          ),
        ),
      ],
    );
  }
}
