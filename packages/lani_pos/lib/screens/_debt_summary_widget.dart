import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';
import '../models/customer.dart';
import '../helpers/app_localizations.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../providers/settings_provider.dart';
import '../helpers/responsive.dart';

class DebtSummaryWidget extends StatelessWidget {
  final List<Customer> customers;
  const DebtSummaryWidget({super.key, required this.customers});

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<SettingsProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currencyFormat = NumberFormat("#,##0");
    final compact = AppResponsive.isCompact(context);
    final accent = isDark ? LaniOcean.warning : LaniOcean.warning;
    if (customers.isEmpty) {
      return LaniPanel(
        margin: const EdgeInsets.all(8),
        child: Center(
          child: Text(
            AppLocalizations.maybeOf(context)?.translate('no_customers') ?? 'No customers',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: accent,
            ),
          ),
        ),
      );
    }

    final loc = AppLocalizations.maybeOf(context);
    final customersOwe = customers.fold<double>(0, (sum, c) => sum + (c.totalDebt > 0 ? c.totalDebt : 0));
    final shopOwes = customers.fold<double>(0, (sum, c) => sum + (c.totalDebt < 0 ? c.totalDebt.abs() : 0));
    final currentRate = settings.getCurrentExchangeRate();
    final customersOweUsd = currentRate > 0 ? customersOwe / currentRate : 0.0;
    final shopOwesUsd = currentRate > 0 ? shopOwes / currentRate : 0.0;
    final debtors = customers.where((c) => c.totalDebt > 0).length;
    final creditors = customers.where((c) => c.totalDebt < 0).length;

    Widget amountLine(String label, double iqd, double usd, Color color) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isDark ? color : null,
            ),
          ),
          Wrap(
            spacing: 12,
            children: [
              Text(
                '${currencyFormat.format(iqd)} IQD',
                style: TextStyle(
                  fontSize: compact ? 16 : 18,
                  color: color,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                '${currencyFormat.format(usd)} USD',
                style: TextStyle(
                  fontSize: compact ? 16 : 18,
                  color: color,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      );
    }

    final amountBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        amountLine(
          loc?.translate('customers_owe_shop') ?? 'Customers owe the shop',
          customersOwe,
          customersOweUsd,
          LaniOcean.warning,
        ),
        const SizedBox(height: 8),
        amountLine(
          loc?.translate('shop_owes_customers') ?? 'Shop owes customers',
          shopOwes,
          shopOwesUsd,
          Theme.of(context).colorScheme.primary,
        ),
      ],
    );

    final countsBlock = Column(
      crossAxisAlignment: compact ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      children: [
        Text(
          '${loc?.translate('debtors') ?? 'Debtors'}: $debtors',
          style: const TextStyle(color: LaniOcean.danger, fontWeight: FontWeight.w600),
        ),
        Text(
          '${loc?.translate('creditors') ?? 'Creditors'}: $creditors',
          style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600),
        ),
      ],
    );

    return LaniPanel(
      margin: const EdgeInsets.all(8),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                amountBlock,
                const SizedBox(height: 8),
                countsBlock,
              ],
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(child: amountBlock),
                countsBlock,
              ],
            ),
    );
  }
}
