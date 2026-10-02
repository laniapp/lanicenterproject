import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:lani_pos/providers/customer_provider.dart';
import 'package:lani_pos/providers/settings_provider.dart';
import '../../../helpers/app_localizations.dart';

class CustomerDebtTab extends StatefulWidget {
  const CustomerDebtTab({super.key});

  @override
  State<CustomerDebtTab> createState() => _CustomerDebtTabState();
}

class _CustomerDebtTabState extends State<CustomerDebtTab> {
  // no local filters used here currently

  @override
  Widget build(BuildContext context) {
    final customerProvider = Provider.of<CustomerProvider>(context);
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final currencyFormat = NumberFormat("#,##0");

    final indebtedCustomers = customerProvider.customers.where((c) => c.totalDebt > 0).toList();

  final loc = AppLocalizations.of(context);
  return indebtedCustomers.isEmpty
    ? Center(child: Text(loc?.translate('no_indebted_customers') ?? 'No indebted customers'))
        : ListView.builder(
            itemCount: indebtedCustomers.length,
            itemBuilder: (ctx, i) {
              final customer = indebtedCustomers[i];
              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.person)),
                  title: Text(customer.name),
                  subtitle: Text('${loc?.translate('phone') ?? 'Phone'}: ${customer.phone}'),
                  trailing: Text(
        
                    '${currencyFormat.format(customer.totalDebt)} ${settings.currencySymbol}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontWeight: FontWeight.bold,
                    ),
  
                  ),
                ),
              );
            },
          );
  }

  /// Provide the currently shown indebted customers for exporting
  Map<String, dynamic> exportReportData(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final customerProvider = Provider.of<CustomerProvider>(context, listen: false);
    final indebtedCustomers = customerProvider.customers.where((c) => c.totalDebt > 0).toList();
    final headers = [loc.translate('customer'), loc.translate('phone'), loc.translate('total_debt_all_customers')];
  final rows = indebtedCustomers.map((c) => [c.name, c.phone.toString(), c.totalDebt.toString()]).toList();
    return {'title': loc.translate('debt_report'), 'headers': headers, 'rows': rows, 'baseName': 'advanced_customer_debt'};
  }
}