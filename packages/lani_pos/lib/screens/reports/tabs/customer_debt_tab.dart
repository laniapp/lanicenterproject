import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lani_design/lani_design.dart';
import 'package:provider/provider.dart';

import 'package:lani_pos/helpers/debt_statement.dart';
import 'package:lani_pos/models/customer.dart';
import 'package:lani_pos/providers/customer_provider.dart';
import '../../../helpers/app_localizations.dart';
import '../../debt_statement_view.dart';

class CustomerDebtTab extends StatefulWidget {
  const CustomerDebtTab({super.key});

  @override
  State<CustomerDebtTab> createState() => _CustomerDebtTabState();
}

class _CustomerDebtTabState extends State<CustomerDebtTab> {
  bool _companyMode = true;
  String _search = '';
  Customer? _selected;

  List<Customer> _filtered(List<Customer> customers) {
    if (_search.isEmpty) return customers;
    final q = _search.toLowerCase();
    return customers
        .where((c) => c.name.toLowerCase().contains(q) || c.phone.contains(_search))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final customerProvider = Provider.of<CustomerProvider>(context);
    final customers = customerProvider.customers;
    final selected = _selected == null
        ? null
        : customers.firstWhere(
            (c) => c.id == _selected!.id,
            orElse: () => _selected!,
          );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: LaniChoiceGroup(
            children: [
              LaniFilterChip(
                label: loc?.translate('company_debt_report') ?? 'Company debt report',
                selected: _companyMode,
                onSelected: (_) => setState(() {
                  _companyMode = true;
                  _selected = null;
                }),
              ),
              LaniFilterChip(
                label: loc?.translate('person_debt_report') ?? 'Customer statement',
                selected: !_companyMode,
                onSelected: (_) => setState(() => _companyMode = false),
              ),
            ],
          ),
        ),
        Expanded(
          child: _companyMode
              ? CompanyDebtReportView(
                  customers: customers,
                  onOpenCustomer: (customer) => setState(() {
                    _companyMode = false;
                    _selected = customer;
                  }),
                )
              : selected != null
                  ? ListView(
                      padding: const EdgeInsets.all(8),
                      children: [
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton(
                            onPressed: () => setState(() => _selected = null),
                            child: Text(loc?.translate('select_customer_statement') ?? 'Choose a customer for the statement'),
                          ),
                        ),
                        DebtStatementView(
                          customer: selected,
                          transactions: customerProvider.getTransactionsForCustomer(selected.id),
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: LaniTextField(
                            hint: loc?.searchByNameOrMobile ?? 'Search by name or mobile',
                            onChanged: (value) => setState(() => _search = value),
                          ),
                        ),
                        Expanded(
                          child: ListView(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            children: _filtered(customers).map((customer) {
                              return LaniPanel(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: EdgeInsets.zero,
                                child: Material(
                                  color: Colors.transparent,
                                  child: ListTile(
                                    title: Text(customer.name),
                                    subtitle: Text(customer.phone),
                                    onTap: () => setState(() => _selected = customer),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ],
                    ),
        ),
      ],
    );
  }

  Map<String, dynamic> exportReportData(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final customerProvider = Provider.of<CustomerProvider>(context, listen: false);
    final money = NumberFormat('#,##0');
    if (!_companyMode && _selected != null) {
      final customer = customerProvider.customers.firstWhere(
        (c) => c.id == _selected!.id,
        orElse: () => _selected!,
      );
      final statement = buildDebtStatement(
        currentBalance: customer.totalDebt,
        transactions: customerProvider.getTransactionsForCustomer(customer.id),
      );
      return {
        'title': '${loc.translate('person_debt_report')} — ${customer.name}',
        'headers': [
          loc.translate('date'),
          loc.translate('description'),
          loc.translate('debt_in'),
          loc.translate('payment_out'),
          loc.translate('running_balance'),
        ],
        'rows': statement.lines
            .map((line) => [
                  '${line.date.day.toString().padLeft(2, '0')}/${line.date.month.toString().padLeft(2, '0')}/${line.date.year}',
                  line.description,
                  line.debtIn == 0 ? '' : money.format(line.debtIn),
                  line.paymentOut == 0 ? '' : money.format(line.paymentOut),
                  money.format(line.balance),
                ])
            .toList(),
        'summary': {
          loc.translate('opening_balance'): money.format(statement.opening),
          loc.translate('closing_balance'): money.format(statement.closing),
        },
        'baseName': 'customer_debt_statement',
      };
    }

    final position = buildCompanyDebtPosition(customerProvider.customers);
    final open = customerProvider.customers.where((c) => c.totalDebt != 0).toList()
      ..sort((a, b) => b.totalDebt.abs().compareTo(a.totalDebt.abs()));
    return {
      'title': loc.translate('company_debt_report'),
      'headers': [
        loc.translate('customer'),
        loc.translate('phone'),
        loc.translate('status_label'),
        loc.translate('amount'),
      ],
      'rows': open.map((c) {
        final label = c.totalDebt > 0 ? loc.translate('customer_owes') : loc.translate('we_owe_customer');
        return [c.name, c.phone, label, money.format(c.totalDebt.abs())];
      }).toList(),
      'summary': {
        loc.translate('customers_owe_shop'): money.format(position.customersOwe),
        loc.translate('shop_owes_customers'): money.format(position.shopOwes),
        loc.translate('running_balance'): money.format(position.net),
      },
      'baseName': 'company_debt_report',
    };
  }
}
