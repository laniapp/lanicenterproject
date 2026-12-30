import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lani_design/lani_design.dart';
import 'package:provider/provider.dart';

import '../../../helpers/accountant_books.dart';
import '../../../helpers/app_localizations.dart';
import '../../../helpers/database_helper.dart';
import '../../../helpers/safe_date_format.dart';
import '../../../providers/invoice_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../widgets/row_skeleton.dart';

class PurchasesTab extends StatefulWidget {
  const PurchasesTab({super.key});

  @override
  State<PurchasesTab> createState() => _PurchasesTabState();
}

class _PurchasesTabState extends State<PurchasesTab> {
  bool _loading = true;
  List<SupplierReturnCredit> _returns = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final invoices = Provider.of<InvoiceProvider>(context, listen: false);
    await invoices.fetchAndSetInvoices();
    final db = await DatabaseHelper().database;
    final returns = <SupplierReturnCredit>[];
    try {
      final rows = await db.query('supplier_returns');
      for (final row in rows) {
        final id = row['id'] as String;
        final lines = await db.query('supplier_return_lines', where: 'returnId = ?', whereArgs: [id]);
        final amount = lines.fold<double>(
          0,
          (sum, line) => sum + (((line['unitCost'] ?? 0) as num).toDouble() * ((line['qty'] ?? 0) as num).toDouble()),
        );
        returns.add(
          SupplierReturnCredit(
            supplierId: (row['supplierId'] as String?) ?? '',
            supplierName: (row['supplierName'] as String?) ?? '',
            amount: amount,
          ),
        );
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _returns = returns;
      _loading = false;
    });
  }

  Map<String, dynamic> exportReportData(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final invoices = Provider.of<InvoiceProvider>(context, listen: false).invoices;
    final rowsData = buildSupplierBalances(purchases: invoices, returns: _returns);
    final money = NumberFormat('#,##0');
    return {
      'title': loc.translate('purchases'),
      'headers': [
        loc.translate('supplier_debt'),
        loc.translate('purchases'),
        loc.translate('total_returns'),
        loc.translate('amount'),
      ],
      'rows': rowsData
          .map((row) => [row.supplierName, money.format(row.purchases), money.format(row.returns), money.format(row.balance)])
          .toList(),
      'baseName': 'supplier_debt',
      'summary': {
        loc.translate('supplier_debt'): money.format(rowsData.fold<double>(0, (sum, row) => sum + row.balance)),
      },
    };
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final settings = Provider.of<SettingsProvider>(context);
    final invoices = Provider.of<InvoiceProvider>(context).invoices;
    final money = NumberFormat('#,##0');
    if (_loading) return const PosRowSkeleton();
    final balances = buildSupplierBalances(purchases: invoices, returns: _returns);
    final total = balances.fold<double>(0, (sum, row) => sum + row.balance);

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        LaniPanel(
          child: Text(
            '${loc?.translate('supplier_debt') ?? 'Supplier debt'}: ${money.format(total)} ${settings.currencySymbol}',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 12),
        for (final row in balances)
          LaniPanel(
            margin: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(row.supplierName, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('${loc?.translate('purchases') ?? 'Purchases'}: ${money.format(row.purchases)} ${settings.currencySymbol}'),
                Text('${loc?.translate('total_returns') ?? 'Returns'}: ${money.format(row.returns)} ${settings.currencySymbol}'),
                Text('${loc?.translate('supplier_debt') ?? 'Supplier debt'}: ${money.format(row.balance)} ${settings.currencySymbol}'),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Text(loc?.translate('purchases') ?? 'Purchases', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final invoice in invoices)
          LaniPanel(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(invoice.invoiceNumber),
              subtitle: Text('${invoice.supplierName} • ${SafeDateFormat.date(invoice.date)}'),
              trailing: Text('${money.format(invoice.totalAmount)} ${settings.currencySymbol}'),
            ),
          ),
      ],
    );
  }
}
