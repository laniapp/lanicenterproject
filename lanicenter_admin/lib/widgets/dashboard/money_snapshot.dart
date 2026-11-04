import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lanicenter_admin/models/platform_dashboard.dart';

class MoneySnapshot extends StatelessWidget {
  const MoneySnapshot({
    super.key,
    required this.title,
    required this.openFinanceLabel,
    required this.heldLabel,
    required this.releasableLabel,
    required this.pendingPayoutsLabel,
    required this.feeRevenueLabel,
    required this.money,
    required this.onOpenFinance,
  });

  final String title;
  final String openFinanceLabel;
  final String heldLabel;
  final String releasableLabel;
  final String pendingPayoutsLabel;
  final String feeRevenueLabel;
  final DashboardMoney money;
  final VoidCallback onOpenFinance;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final nf = NumberFormat.decimalPattern();
    Widget cell(String label, String value, {bool hot = false}) {
      return Expanded(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: hot ? LaniStaff.primarySoft : LaniOcean.fieldFill,
            borderRadius: BorderRadius.circular(LaniSpace.radiusSm),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: colors.mutedForeground,
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: colors.foreground,
                      ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return LaniPanel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.foreground,
                      ),
                ),
              ),
              AdminActionSlot(
                child: LaniOutlineButton(
                  expand: false,
                  size: FButtonSizeVariant.sm,
                  label: openFinanceLabel,
                  onPress: onOpenFinance,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, c) {
              final wide = c.maxWidth >= 720;
              final row1 = Row(
                children: [
                  cell(
                    heldLabel,
                    '${money.heldCount} · ${nf.format(money.heldNetIqd.round())}',
                    hot: money.heldCount > 0,
                  ),
                  const SizedBox(width: 8),
                  cell(
                    releasableLabel,
                    '${money.releasableCount} · ${nf.format(money.releasableNetIqd.round())}',
                    hot: money.releasableCount > 0,
                  ),
                ],
              );
              final row2 = Row(
                children: [
                  cell(
                    pendingPayoutsLabel,
                    '${money.pendingPayoutCount} · ${nf.format(money.pendingPayoutIqd.round())}',
                    hot: money.pendingPayoutCount > 0,
                  ),
                  const SizedBox(width: 8),
                  cell(
                    feeRevenueLabel,
                    nf.format(money.feeRevenueIqd.round()),
                  ),
                ],
              );
              if (wide) {
                return Row(
                  children: [
                    Expanded(child: row1),
                    const SizedBox(width: 8),
                    Expanded(child: row2),
                  ],
                );
              }
              return Column(
                children: [
                  row1,
                  const SizedBox(height: 8),
                  row2,
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
