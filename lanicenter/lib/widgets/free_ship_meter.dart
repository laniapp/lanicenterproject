import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/formatters.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/widgets/home/hero_banners.dart';

class FreeShipMeter extends ConsumerWidget {
  const FreeShipMeter({
    super.key,
    required this.cartTotalIqd,
    this.thresholdIqd,
  });

  final num cartTotalIqd;
  final num? thresholdIqd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final chrome = ref.watch(chromeProvider).valueOrNull;
    final monetization = ref.watch(monetizationProvider).valueOrNull;
    final scheme = Theme.of(context).colorScheme;
    final plusActive = monetization?['active'] == true ||
        monetization?['plusActive'] == true ||
        monetization?['membership']?['active'] == true;
    if (plusActive) {
      return Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        decoration: LaniSurfaces.cardM3(scheme),
        child: Text(
          s.tr('free_ship_unlocked'),
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: LaniColors.success,
            fontSize: 13,
          ),
        ),
      );
    }
    final threshold =
        (thresholdIqd ?? chrome?['freeShippingThresholdIqd'] ?? 150000)
            .toDouble();
    final total = cartTotalIqd.toDouble();
    if (threshold <= 0) return const SizedBox.shrink();
    final met = total >= threshold;
    final remaining = (threshold - total).clamp(0.0, threshold);
    final progress = (total / threshold).clamp(0.0, 1.0);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: LaniSurfaces.cardM3(scheme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LaniSoftProgress(
            value: progress,
            height: 8,
            color: LaniColors.success,
            // Same-white track on white card — no darker nested well.
            trackColor: scheme.surfaceContainerLowest,
          ),
          const SizedBox(height: 8),
          Text(
            met
                ? s.tr('free_ship_unlocked')
                : s.tr('free_ship_remaining', {
                    'amount': Money.display(remaining, tight: true),
                  }),
            textAlign: TextAlign.start,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: met ? LaniColors.success : scheme.onSurface,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}
