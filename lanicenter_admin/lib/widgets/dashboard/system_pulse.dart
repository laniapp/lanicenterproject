import 'package:flutter/material.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';

class SystemPulse extends StatelessWidget {
  const SystemPulse({
    super.key,
    required this.title,
    required this.openHealthLabel,
    required this.orders24hLabel,
    required this.failedPaymentsLabel,
    required this.pendingPayoutsLabel,
    required this.settlementJobLabel,
    required this.neverLabel,
    required this.health,
    required this.onOpenHealth,
    this.errorMessage,
    this.loading = false,
  });

  final String title;
  final String openHealthLabel;
  final String orders24hLabel;
  final String failedPaymentsLabel;
  final String pendingPayoutsLabel;
  final String settlementJobLabel;
  final String neverLabel;
  final Map<String, dynamic>? health;
  final VoidCallback onOpenHealth;
  final String? errorMessage;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final h = health ?? const {};
    final job = h['settlementJob'];
    String jobText = neverLabel;
    if (job is Map && job['lastAt'] != null) {
      final at = DateTime.tryParse('${job['lastAt']}');
      if (at != null) {
        jobText = at.toLocal().toString().substring(0, 16);
      }
    }

    Widget chip(String label, String value) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: LaniOcean.fieldFill,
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
                style: const TextStyle(
                  fontSize: 10.5,
                  color: LaniTokens.muted,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return LaniPanel(
      margin: EdgeInsets.zero,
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
                      ),
                ),
              ),
              LaniSpringTap(
                onTap: onOpenHealth,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Text(
                    openHealthLabel,
                    style: const TextStyle(
                      color: LaniTokens.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (loading)
            SizedBox(
              height: 2,
              child: ColoredBox(
                color: LaniTokens.primary.withValues(alpha: 0.35),
              ),
            ),
          if (errorMessage != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                errorMessage!,
                style: TextStyle(color: LaniTokens.danger, fontSize: 12),
              ),
            ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, c) {
              final chips = [
                chip(orders24hLabel, '${h['ordersLast24h'] ?? 0}'),
                chip(
                  failedPaymentsLabel,
                  '${h['failedOrExceptionPayments'] ?? 0}',
                ),
                chip(pendingPayoutsLabel, '${h['pendingPayouts'] ?? 0}'),
              ];
              if (c.maxWidth < 520) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < chips.length; i++) ...[
                      if (i > 0) const SizedBox(height: 8),
                      chips[i],
                    ],
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: chips[0]),
                  const SizedBox(width: 8),
                  Expanded(child: chips[1]),
                  const SizedBox(width: 8),
                  Expanded(child: chips[2]),
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          Text(
            '$settlementJobLabel: $jobText',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              color: LaniTokens.muted,
            ),
          ),
        ],
      ),
    );
  }
}
