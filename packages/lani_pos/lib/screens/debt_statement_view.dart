import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lani_design/lani_design.dart';
import 'package:provider/provider.dart';

import '../helpers/app_localizations.dart';
import '../helpers/debt_statement.dart';
import '../models/customer.dart';
import '../models/debt_transaction.dart';
import '../providers/settings_provider.dart';

class DebtStatementView extends StatelessWidget {
  final Customer customer;
  final List<DebtTransaction> transactions;
  final VoidCallback? onPrint;

  const DebtStatementView({
    super.key,
    required this.customer,
    required this.transactions,
    this.onPrint,
  });

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.maybeOf(context);
    final settings = Provider.of<SettingsProvider>(context);
    final money = NumberFormat('#,##0');
    final statement = buildDebtStatement(
      currentBalance: customer.totalDebt,
      transactions: transactions,
    );
    final symbol = settings.currencySymbol;
    final closingLabel = customer.totalDebt > 0
        ? (loc?.translate('customer_owes') ?? 'Customer owes')
        : customer.totalDebt < 0
            ? (loc?.translate('we_owe_customer') ?? 'We owe this customer')
            : (loc?.translate('no_debt_or_credit') ?? 'No debt or credit');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LaniPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(customer.name, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: LaniSpace.xs),
              Text('${loc?.translate('phone') ?? 'Phone'}: ${customer.phone}'),
              const SizedBox(height: LaniSpace.md),
              Text(closingLabel, style: TextStyle(color: LaniOcean.muted)),
              Text(
                '${money.format(customer.totalDebt.abs())} $symbol',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              ),
              const SizedBox(height: LaniSpace.sm),
              Text(
                '${loc?.translate('opening_balance') ?? 'Opening balance'}: ${money.format(statement.opening)} $symbol',
              ),
              Text(
                '${loc?.translate('closing_balance') ?? 'Closing balance'}: ${money.format(statement.closing)} $symbol',
              ),
            ],
          ),
        ),
        const SizedBox(height: LaniSpace.sm),
        if (onPrint != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: LaniPrimaryButton(
              expand: false,
              label: loc?.translate('print_debt_report_pdf') ?? 'Print Debt Report (PDF)',
              onPress: onPrint,
            ),
          ),
        const SizedBox(height: LaniSpace.sm),
        if (statement.lines.isEmpty)
          LaniPanel(
            child: Text(loc?.translate('no_statement_lines') ?? 'No movements on this account yet.'),
          )
        else
          ...statement.lines.map((line) {
            final isDebt = line.debtIn > 0;
            return LaniPanel(
              margin: const EdgeInsets.only(bottom: LaniSpace.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          DateFormat('dd/MM/yyyy HH:mm').format(line.date),
                          style: TextStyle(color: LaniOcean.muted),
                        ),
                      ),
                      Text(
                        isDebt
                            ? (loc?.translate('debt_in') ?? 'Debt added')
                            : (loc?.translate('payment_out') ?? 'Payment received'),
                        style: TextStyle(
                          color: isDebt ? LaniOcean.danger : LaniOcean.success,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: LaniSpace.xs),
                  Text(line.description),
                  const SizedBox(height: LaniSpace.sm),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          isDebt
                              ? '+ ${money.format(line.debtIn)} $symbol'
                              : '− ${money.format(line.paymentOut)} $symbol',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: isDebt ? LaniOcean.danger : LaniOcean.success,
                          ),
                        ),
                      ),
                      Text(
                        '${loc?.translate('running_balance') ?? 'Balance'}: ${money.format(line.balance)} $symbol',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }
}

class CompanyDebtReportView extends StatelessWidget {
  final List<Customer> customers;
  final ValueChanged<Customer> onOpenCustomer;
  final VoidCallback? onPrint;

  const CompanyDebtReportView({
    super.key,
    required this.customers,
    required this.onOpenCustomer,
    this.onPrint,
  });

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.maybeOf(context);
    final settings = Provider.of<SettingsProvider>(context);
    final money = NumberFormat('#,##0');
    final position = buildCompanyDebtPosition(customers);
    final symbol = settings.currencySymbol;
    final open = customers.where((c) => c.totalDebt != 0).toList()
      ..sort((a, b) => b.totalDebt.abs().compareTo(a.totalDebt.abs()));
    final netLabel = position.net > 0
        ? (loc?.translate('shop_is_owed') ?? 'Shop is owed')
        : position.net < 0
            ? (loc?.translate('shop_owes_net') ?? 'Shop owes customers')
            : (loc?.translate('no_debt_or_credit') ?? 'No debt or credit');

    return ListView(
      padding: const EdgeInsets.all(LaniSpace.sm),
      children: [
        LaniPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                loc?.translate('company_debt_report') ?? 'Company debt report',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: LaniSpace.md),
              _totalRow(context, loc?.translate('customers_owe_shop') ?? 'Customers owe the shop', position.customersOwe, symbol, money, LaniOcean.danger),
              const SizedBox(height: LaniSpace.sm),
              _totalRow(context, loc?.translate('shop_owes_customers') ?? 'Shop owes customers', position.shopOwes, symbol, money, Theme.of(context).colorScheme.primary),
              const SizedBox(height: LaniSpace.sm),
              _totalRow(context, netLabel, position.net.abs(), symbol, money, LaniOcean.warning),
              const SizedBox(height: LaniSpace.sm),
              Text('${loc?.translate('debtors') ?? 'Debtors'}: ${position.debtorCount}'),
              Text('${loc?.translate('creditors') ?? 'Creditors'}: ${position.creditorCount}'),
            ],
          ),
        ),
        if (onPrint != null) ...[
          const SizedBox(height: LaniSpace.sm),
          LaniPrimaryButton(
            label: loc?.translate('print_debt_report_pdf') ?? 'Print Debt Report (PDF)',
            onPress: onPrint,
          ),
        ],
        const SizedBox(height: LaniSpace.md),
        if (open.isEmpty)
          LaniPanel(
            child: Text(loc?.translate('no_customer_balances') ?? 'No customer debt or shop credit'),
          )
        else
          ...open.map((customer) {
            final owesShop = customer.totalDebt > 0;
            return LaniPanel(
              margin: const EdgeInsets.only(bottom: LaniSpace.sm),
              padding: EdgeInsets.zero,
              child: Material(
                color: Colors.transparent,
                child: ListTile(
                  title: Text(customer.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                    owesShop
                        ? (loc?.translate('customer_owes') ?? 'Customer owes')
                        : (loc?.translate('we_owe_customer') ?? 'We owe this customer'),
                  ),
                  trailing: Text(
                    '${money.format(customer.totalDebt.abs())} $symbol',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: owesShop ? LaniOcean.danger : Theme.of(context).colorScheme.primary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  onTap: () => onOpenCustomer(customer),
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _totalRow(
    BuildContext context,
    String label,
    double amount,
    String symbol,
    NumberFormat money,
    Color color,
  ) {
    return Row(
      children: [
        Expanded(child: Text(label)),
        Text(
          '${money.format(amount)} $symbol',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
