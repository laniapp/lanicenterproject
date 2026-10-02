import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../models/customer.dart';
import '../helpers/app_localizations.dart';
import '../helpers/responsive.dart';
import '../models/debt_transaction.dart';
import '../providers/customer_provider.dart';
import '../providers/settings_provider.dart';
import '_debt_summary_widget.dart';

class DebtManagementScreen extends StatefulWidget {
  static const String routeName = '/debt-management';
  final bool embedded;
  const DebtManagementScreen({super.key, this.embedded = false});

  @override
  State<DebtManagementScreen> createState() => _DebtManagementScreenState();
}

class _DebtManagementScreenState extends State<DebtManagementScreen> {
  String _search = '';

  void _showReceiveDialog(BuildContext context, Customer customer) {
  final amountController = TextEditingController();
  final settings = Provider.of<SettingsProvider>(context, listen: false);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocalizations.maybeOf(context)?.translate('payment_from') ?? 'Payment from ${customer.name}'),
        content: TextField(
          controller: amountController,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: "${AppLocalizations.maybeOf(context)?.translate('amount') ?? 'Amount'} (${settings.currencySymbol})",
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppLocalizations.maybeOf(context)?.translate('cancel') ?? 'Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final amountIqd = double.tryParse(amountController.text);
              if (amountIqd != null && amountIqd > 0) {
                final exchangeRate = settings.getCurrentExchangeRate();
                await Provider.of<CustomerProvider>(context, listen: false)
                    .addTransaction(customer.id, amountIqd, TransactionType.payment, AppLocalizations.maybeOf(context)?.translate('payment_received') ?? 'Payment received', exchangeRate);
                if (ctx.mounted) Navigator.pop(ctx);
              }
            },
            child: Text(AppLocalizations.maybeOf(context)?.translate('save') ?? 'Save'),
          ),
        ],
      ),
    );
  }

  void _showDebtDialog(BuildContext context, Customer customer) {
    final amountController = TextEditingController();
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocalizations.maybeOf(context)?.translate('new_debt') ?? 'New debt for ${customer.name}'),
        content: TextField(
          controller: amountController,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: "${AppLocalizations.maybeOf(context)?.translate('amount') ?? 'Amount'} (${settings.currencySymbol})",
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppLocalizations.maybeOf(context)?.translate('cancel') ?? 'Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final amountIqd = double.tryParse(amountController.text);
              if (amountIqd != null && amountIqd > 0) {
                final exchangeRate = settings.getCurrentExchangeRate();
                await Provider.of<CustomerProvider>(context, listen: false)
                    .addTransaction(customer.id, amountIqd, TransactionType.debt, AppLocalizations.maybeOf(context)?.translate('new_debt_added') ?? 'New debt added', exchangeRate);
                if (ctx.mounted) Navigator.pop(ctx);
              }
            },
            child: Text(AppLocalizations.maybeOf(context)?.translate('save') ?? 'Save'),
          ),
        ],
      ),
    );
  }

  void _showTransactionHistoryDialog(BuildContext context, Customer customer) {
  final customerProvider = Provider.of<CustomerProvider>(context, listen: false);
  final transactions = customerProvider.getTransactionsForCustomer(customer.id);
    
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${AppLocalizations.maybeOf(context)?.translate('transaction_history') ?? 'Transaction History'} - ${customer.name}'),
        content: SizedBox(
          width: double.maxFinite,
          height: AppResponsive.dialogMaxHeight(context, fraction: 0.55),
          child: transactions.isEmpty
              ? Center(child: Text(AppLocalizations.maybeOf(context)?.translate('no_transactions_for_customer') ?? 'No transactions recorded for this customer.'))
              : ListView.builder(
                  itemCount: transactions.length,
                  itemBuilder: (ctx, index) {
                    final transaction = transactions[index];
                    final isDebt = transaction.type == TransactionType.debt;
                    return ListTile(
                      leading: Icon(
                        isDebt ? Icons.add_circle : Icons.remove_circle,
                        color: isDebt ? LaniOcean.danger : LaniOcean.success,
                      ),
                      title: Text(
                        isDebt
                          ? AppLocalizations.maybeOf(context)?.translate('debt') ?? 'قەرز'
                          : AppLocalizations.maybeOf(context)?.translate('payment') ?? 'وەرگرتن',
                        style: TextStyle(color: isDebt ? LaniOcean.danger : LaniOcean.success),
                      ),
                      subtitle: Text(transaction.description),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${NumberFormat("#,##0").format(transaction.amountIqd.abs())} IQD',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: isDebt ? LaniOcean.danger : LaniOcean.success,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${NumberFormat("#,##0.00").format(transaction.amountUsd.abs())} USD',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: isDebt ? LaniOcean.danger : LaniOcean.success,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            DateFormat('dd/MM/yyyy HH:mm').format(transaction.date),
                            style: TextStyle(fontSize: 12, color: LaniOcean.muted),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppLocalizations.maybeOf(context)?.translate('close') ?? 'Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final customers = Provider.of<CustomerProvider>(context).customers;
    final settings = Provider.of<SettingsProvider>(context);
    final currencyFormat = NumberFormat("#,##0");
    final filtered = _search.isEmpty
        ? customers
        : customers.where((c) =>
            c.name.toLowerCase().contains(_search.toLowerCase()) ||
            c.phone.contains(_search)
          ).toList();

    String getDebtLabel(double amount) {
      final loc = AppLocalizations.maybeOf(context);
      if (amount > 0) {
        return loc?.totalDebt ?? 'Total Debt';
      } else if (amount < 0) {
        return loc?.translate('total_credit') ?? 'Total Credit';
      } else {
        return loc?.translate('no_debt_or_credit') ?? 'No Debt or Credit';
      }
    }

    final body = LaniFadeRise(
      child: Column(
        children: [
          DebtSummaryWidget(customers: customers),
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: TextField(
              onChanged: (value) => setState(() => _search = value),
              decoration: InputDecoration(
                labelText: AppLocalizations.maybeOf(context)?.searchByNameOrMobile ?? 'Search by name or mobile',
                prefixIcon: Icon(Icons.search, color: Theme.of(context).colorScheme.primary),
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? Center(child: Text(AppLocalizations.maybeOf(context)?.noCustomersFound ?? 'No customers found'))
                : ListView.builder(
                    itemCount: filtered.length,
                    itemBuilder: (ctx, index) {
                      final customer = filtered[index];
                      final totalDebtIqd = customer.totalDebt;
                      final totalDebtUsd = settings.getCurrentExchangeRate() > 0 ? totalDebtIqd / settings.getCurrentExchangeRate() : 0.0;
                      final isCreditor = totalDebtIqd < 0;
                      final statusColor = totalDebtIqd > 0
                          ? LaniOcean.danger
                          : (isCreditor ? Theme.of(context).colorScheme.primary : LaniOcean.success);
                      return LaniPanel(
                        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        padding: EdgeInsets.zero,
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: statusColor,
                            child: Text(
                              customer.name.isNotEmpty ? customer.name[0].toUpperCase() : '?',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                            ),
                          ),
                          title: Text(customer.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${AppLocalizations.maybeOf(context)?.contactNumber ?? 'Mobile'}: ${customer.phone}'),
                              Wrap(
                                spacing: 8,
                                runSpacing: 2,
                                children: [
                                  Text(
                                    '${getDebtLabel(totalDebtIqd)}: ${currencyFormat.format(totalDebtIqd.abs())} IQD',
                                    style: TextStyle(
                                      color: statusColor,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    '${currencyFormat.format(totalDebtUsd.abs())} USD',
                                    style: TextStyle(
                                      color: statusColor,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  TextButton(
                                    style: TextButton.styleFrom(
                                      backgroundColor: LaniOcean.warning,
                                      foregroundColor: Colors.white,
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                                    ),
                                    onPressed: () => _showTransactionHistoryDialog(context, customer),
                                    child: Text(AppLocalizations.maybeOf(context)?.debtDetails ?? 'Details', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                  ),
                                  TextButton(
                                    style: TextButton.styleFrom(
                                      backgroundColor: LaniOcean.success,
                                      foregroundColor: Colors.white,
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                                    ),
                                    onPressed: () => _showReceiveDialog(context, customer),
                                    child: Text(AppLocalizations.maybeOf(context)?.paymentFrom ?? 'Payment', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                  ),
                                  TextButton(
                                    style: TextButton.styleFrom(
                                      backgroundColor: LaniOcean.danger,
                                      foregroundColor: Colors.white,
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                                    ),
                                    onPressed: () => _showDebtDialog(context, customer),
                                    child: Text(AppLocalizations.maybeOf(context)?.newDebt ?? 'New Debt', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          isThreeLine: true,
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );

    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: LaniPos.onPrimary,
        title: Text(AppLocalizations.maybeOf(context)?.debtManagement ?? 'Debt Management'),
      ),
      body: body,
    );
  }
}
