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
import '../providers/user_provider.dart';
import '../helpers/accountant_books.dart';
import '../helpers/advanced_reports_pdf_helper.dart';
import '../helpers/debt_statement.dart';
import '../helpers/report_printing_helper.dart';
import '../providers/accountant_close_provider.dart';
import 'debt_statement_view.dart';
import '_debt_summary_widget.dart';

class DebtManagementScreen extends StatefulWidget {
  static const String routeName = '/debt-management';
  final bool embedded;
  final bool showInlineExport;
  const DebtManagementScreen({
    super.key,
    this.embedded = false,
    this.showInlineExport = true,
  });

  @override
  State<DebtManagementScreen> createState() => _DebtManagementScreenState();
}

class _DebtManagementScreenState extends State<DebtManagementScreen> {
  String _search = '';
  bool _companyReport = false;

  String _balanceLine(AppLocalizations? loc, double amount, NumberFormat currencyFormat) {
    if (amount > 0) {
      return '${loc?.translate('customer_owes') ?? 'Customer owes'}: ${currencyFormat.format(amount)} IQD';
    }
    if (amount < 0) {
      return '${loc?.translate('we_owe_customer') ?? 'We owe this customer'}: ${currencyFormat.format(amount.abs())} IQD';
    }
    return loc?.translate('no_debt_or_credit') ?? 'No debt or credit';
  }

  void _showReceiveDialog(BuildContext context, Customer customer) {
    final amountController = TextEditingController();
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final currencyFormat = NumberFormat('#,##0');
    String? errorText;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final loc = AppLocalizations.maybeOf(context);
          final typed = double.tryParse(amountController.text.replaceAll(',', ''));
          final preview = (typed != null && typed > 0) ? customer.totalDebt - typed : customer.totalDebt;
          return AlertDialog(
            title: Text('${loc?.translate('payment_from') ?? 'Payment from'} ${customer.name}'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(loc?.translate('current_balance') ?? 'Current balance'),
                const SizedBox(height: 4),
                Text(
                  _balanceLine(loc, customer.totalDebt, currencyFormat),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                LaniTextField(
                  controller: amountController,
                  keyboardType: TextInputType.number,
                  label: '${loc?.translate('amount') ?? 'Amount'} (${settings.currencySymbol})',
                  hint: '',
                  onChanged: (_) => setDialogState(() => errorText = null),
                ),
                if (errorText != null) ...[
                  const SizedBox(height: 8),
                  Text(errorText!, style: TextStyle(color: LaniOcean.danger)),
                ],
                if (typed != null && typed > 0) ...[
                  const SizedBox(height: 12),
                  Text(loc?.translate('balance_after_this_payment') ?? 'After this payment'),
                  const SizedBox(height: 4),
                  Text(
                    _balanceLine(loc, preview, currencyFormat),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(loc?.translate('cancel') ?? 'Cancel'),
              ),
              LaniPrimaryButton(
                expand: false,
                label: loc?.translate('save') ?? 'Save',
                onPress: () async {
                  final amountIqd = double.tryParse(amountController.text.replaceAll(',', ''));
                  if (amountIqd == null || amountIqd <= 0) {
                    setDialogState(() {
                      errorText = loc?.translate('enter_valid_amount') ?? 'Enter a valid amount';
                    });
                    return;
                  }
                  final exchangeRate = settings.getCurrentExchangeRate();
                  if (!guardOpenPeriod(context, DateTime.now())) return;
                  await Provider.of<CustomerProvider>(context, listen: false).addTransaction(
                    customer.id,
                    amountIqd,
                    TransactionType.payment,
                    loc?.translate('payment_received') ?? 'Payment received',
                    exchangeRate,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                },
              ),
            ],
          );
        },
      ),
    ).whenComplete(amountController.dispose);
  }

  void _showDebtDialog(BuildContext context, Customer customer) {
    final amountController = TextEditingController();
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final currencyFormat = NumberFormat('#,##0');
    String? errorText;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final loc = AppLocalizations.maybeOf(context);
          final typed = double.tryParse(amountController.text.replaceAll(',', ''));
          final preview = (typed != null && typed > 0) ? customer.totalDebt + typed : customer.totalDebt;
          return AlertDialog(
            title: Text('${loc?.translate('new_debt') ?? 'New debt'} ${customer.name}'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(loc?.translate('current_balance') ?? 'Current balance'),
                const SizedBox(height: 4),
                Text(
                  _balanceLine(loc, customer.totalDebt, currencyFormat),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                LaniTextField(
                  controller: amountController,
                  keyboardType: TextInputType.number,
                  label: '${loc?.translate('amount') ?? 'Amount'} (${settings.currencySymbol})',
                  hint: '',
                  onChanged: (_) => setDialogState(() => errorText = null),
                ),
                if (errorText != null) ...[
                  const SizedBox(height: 8),
                  Text(errorText!, style: TextStyle(color: LaniOcean.danger)),
                ],
                if (typed != null && typed > 0) ...[
                  const SizedBox(height: 12),
                  Text(loc?.translate('balance_after_this_payment') ?? 'After this payment'),
                  const SizedBox(height: 4),
                  Text(
                    _balanceLine(loc, preview, currencyFormat),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(loc?.translate('cancel') ?? 'Cancel'),
              ),
              LaniPrimaryButton(
                expand: false,
                label: loc?.translate('save') ?? 'Save',
                onPress: () async {
                  final amountIqd = double.tryParse(amountController.text.replaceAll(',', ''));
                  if (amountIqd == null || amountIqd <= 0) {
                    setDialogState(() {
                      errorText = loc?.translate('enter_valid_amount') ?? 'Enter a valid amount';
                    });
                    return;
                  }
                  if (!guardOpenPeriod(context, DateTime.now())) return;
                  final exchangeRate = settings.getCurrentExchangeRate();
                  await Provider.of<CustomerProvider>(context, listen: false).addTransaction(
                    customer.id,
                    amountIqd,
                    TransactionType.debt,
                    loc?.translate('new_debt_added') ?? 'New debt added',
                    exchangeRate,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                },
              ),
            ],
          );
        },
      ),
    ).whenComplete(amountController.dispose);
  }

  Map<String, dynamic> exportReportData(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final customerProvider = Provider.of<CustomerProvider>(context, listen: false);
    final money = NumberFormat('#,##0');
    if (_companyReport) {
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

    final filtered = _search.isEmpty
        ? customerProvider.customers
        : customerProvider.customers
            .where((c) =>
                c.name.toLowerCase().contains(_search.toLowerCase()) ||
                c.phone.contains(_search))
            .toList();
    return {
      'title': loc.translate('debt_management'),
      'headers': [
        loc.translate('customer'),
        loc.translate('phone'),
        loc.translate('status_label'),
        loc.translate('amount'),
      ],
      'rows': filtered.map((c) {
        final label = c.totalDebt > 0
            ? loc.translate('customer_owes')
            : c.totalDebt < 0
                ? loc.translate('we_owe_customer')
                : loc.translate('no_debt_or_credit');
        return [c.name, c.phone, label, money.format(c.totalDebt.abs())];
      }).toList(),
      'baseName': 'debt_management',
    };
  }

  Future<void> _printCompanyReport(BuildContext context) async {
    final loc = AppLocalizations.of(context);
    if (loc == null) return;
    final customerProvider = Provider.of<CustomerProvider>(context, listen: false);
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final user = Provider.of<UserProvider>(context, listen: false).currentUser;
    final position = buildCompanyDebtPosition(customerProvider.customers);
    final open = customerProvider.customers.where((c) => c.totalDebt != 0).toList()
      ..sort((a, b) => b.totalDebt.abs().compareTo(a.totalDebt.abs()));
    final money = NumberFormat('#,##0');
    try {
    await ReportPrintingHelper.printReport(
      baseName: 'company_debt_report',
      subfolder: 'debt_statements',
      buildPdf: () async => AdvancedReportsPdfHelper.generateReportForTable(
        loc: loc,
        title: loc.translate('company_debt_report'),
        headers: [
          loc.translate('customer'),
          loc.translate('phone'),
          loc.translate('status_label'),
          loc.translate('amount'),
        ],
        rows: open.map((c) {
          final label = c.totalDebt > 0 ? loc.translate('customer_owes') : loc.translate('we_owe_customer');
          return [c.name, c.phone, label, money.format(c.totalDebt.abs())];
        }).toList(),
        preparedBy: user?.name ?? user?.username ?? '',
        settings: settings,
        summary: {
          loc.translate('customers_owe_shop'): money.format(position.customersOwe),
          loc.translate('shop_owes_customers'): money.format(position.shopOwes),
          loc.translate('running_balance'): money.format(position.net),
        },
      ),
    );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${loc.translate('failed_to_export_pdf')}: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _printCustomerStatement(BuildContext context, Customer customer) async {
    final loc = AppLocalizations.of(context);
    if (loc == null) return;
    final customerProvider = Provider.of<CustomerProvider>(context, listen: false);
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final user = Provider.of<UserProvider>(context, listen: false).currentUser;
    final statement = buildDebtStatement(
      currentBalance: customer.totalDebt,
      transactions: customerProvider.getTransactionsForCustomer(customer.id),
    );
    final money = NumberFormat('#,##0');
    try {
      await ReportPrintingHelper.printReport(
        baseName: 'customer_debt_statement',
        subfolder: 'debt_statements',
        buildPdf: () async => AdvancedReportsPdfHelper.generateReportForTable(
          loc: loc,
          title: '${loc.translate('person_debt_report')} — ${customer.name}',
          headers: [
            loc.translate('date'),
            loc.translate('description'),
            loc.translate('debt_in'),
            loc.translate('payment_out'),
            loc.translate('running_balance'),
          ],
          rows: statement.lines
              .map((line) => [
                    '${line.date.day.toString().padLeft(2, '0')}/${line.date.month.toString().padLeft(2, '0')}/${line.date.year}',
                    line.description,
                    line.debtIn == 0 ? '' : money.format(line.debtIn),
                    line.paymentOut == 0 ? '' : money.format(line.paymentOut),
                    money.format(line.balance),
                  ])
              .toList(),
          preparedBy: user?.name ?? user?.username ?? '',
          settings: settings,
          summary: {
            loc.translate('opening_balance'): money.format(statement.opening),
            loc.translate('closing_balance'): money.format(statement.closing),
          },
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${loc.translate('failed_to_export_pdf')}: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _showTransactionHistoryDialog(BuildContext context, Customer customer) {
    final customerProvider = Provider.of<CustomerProvider>(context, listen: false);
    final transactions = customerProvider.getTransactionsForCustomer(customer.id);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocalizations.maybeOf(context)?.translate('debt_statement') ?? 'Debt statement'),
        content: SizedBox(
          width: AppResponsive.dialogWidth(context, maxWidth: 640),
          height: AppResponsive.dialogMaxHeight(context, fraction: 0.7),
          child: SingleChildScrollView(
            child: DebtStatementView(
              customer: customer,
              transactions: transactions,
              onPrint: () => _printCustomerStatement(context, customer),
            ),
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
        return loc?.translate('customer_owes') ?? 'Customer owes';
      } else if (amount < 0) {
        return loc?.translate('we_owe_customer') ?? 'We owe this customer';
      } else {
        return loc?.translate('no_debt_or_credit') ?? 'No Debt or Credit';
      }
    }

    final loc = AppLocalizations.maybeOf(context);
    final body = LaniFadeRise(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: LaniChoiceGroup(
              children: [
                LaniFilterChip(
                  label: loc?.translate('debt_management') ?? 'Debt Management',
                  selected: !_companyReport,
                  onSelected: (_) => setState(() => _companyReport = false),
                ),
                LaniFilterChip(
                  label: loc?.translate('company_debt_report') ?? 'Company debt report',
                  selected: _companyReport,
                  onSelected: (_) => setState(() => _companyReport = true),
                ),
              ],
            ),
          ),
          if (_companyReport)
            Expanded(
              child: CompanyDebtReportView(
                customers: customers,
                onPrint: widget.showInlineExport ? () => _printCompanyReport(context) : null,
                onOpenCustomer: (customer) => _showTransactionHistoryDialog(context, customer),
              ),
            )
          else ...[
          DebtSummaryWidget(customers: customers),
          Builder(builder: (ctx) {
            final aging = buildDebtAging(
              customers: customers,
              transactions: Provider.of<CustomerProvider>(context, listen: false).transactions,
              asOf: DateTime.now(),
            );
            final money = NumberFormat('#,##0');
            var current = 0.0, d31 = 0.0, d61 = 0.0, over = 0.0;
            for (final row in aging) {
              current += row.bucket.current;
              d31 += row.bucket.days31to60;
              d61 += row.bucket.days61to90;
              over += row.bucket.over90;
            }
            return Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: LaniPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(loc?.translate('debt_aging') ?? 'Debt aging', style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('${loc?.translate('aging_current') ?? '0-30 days'}: ${money.format(current)}'),
                    Text('${loc?.translate('aging_31_60') ?? '31-60 days'}: ${money.format(d31)}'),
                    Text('${loc?.translate('aging_61_90') ?? '61-90 days'}: ${money.format(d61)}'),
                    Text('${loc?.translate('aging_over_90') ?? 'Over 90 days'}: ${money.format(over)}'),
                  ],
                ),
              ),
            );
          }),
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
                        child: Material(
                          color: Colors.transparent,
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
                        ),
                      );
                    },
                  ),
          ),
          ],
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
