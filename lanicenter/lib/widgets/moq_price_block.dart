// File: lib/widgets/moq_price_block.dart
import 'package:flutter/material.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/pricing.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/models/product.dart';
import 'package:lanicenter/widgets/price_text.dart';

/// Compact MOQ tiers — matches website retail → wholesale → divider logic.
class MoqPriceBlock extends StatelessWidget {
  const MoqPriceBlock({
    super.key,
    required this.product,
    required this.quantity,
    required this.s,
    this.compact = false,
    this.onTierTap,
  });

  final Product product;
  final int quantity;
  final AppStrings s;
  final bool compact;

  /// When set, tapping a MOQ row jumps quantity to that tier's minQty.
  final ValueChanged<int>? onTierTap;

  String _tierLabel(String tier) {
    switch (tier) {
      case 'wholesale':
        return s.t('tier_wholesale');
      case 'divider':
        return s.t('tier_divider');
      default:
        return s.t('tier_retail');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tiers = Pricing.tiersFor(product);
    final resolved = Pricing.resolve(product, quantity);
    final savings = Pricing.savingsVsRetail(product, quantity);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Flexible(
              child: PriceText(
                resolved.unitPrice,
                tight: true,
                style: TextStyle(
                  fontSize: compact ? 14 : 26,
                  fontWeight: FontWeight.w900,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
            if (product.compareAtPrice != null &&
                product.compareAtPrice! > resolved.unitPrice + 0.5) ...[
              const SizedBox(width: 10),
              Padding(
                padding: EdgeInsets.only(bottom: compact ? 1 : 6),
                child: PriceText(
                  product.compareAtPrice!,
                  tight: true,
                  style: TextStyle(
                    fontSize: compact ? 12 : 15,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    decoration: TextDecoration.lineThrough,
                    decorationColor: Theme.of(
                      context,
                    ).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
            const SizedBox(width: 8),
            Padding(
              padding: EdgeInsets.only(bottom: compact ? 1 : 4),
              child: Text(
                s.t('per_unit'),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
            boxShadow: LaniSurfaces.elevationSoft,
          ),
          child: Text(
            s.t('active_tier', {'tier': _tierLabel(resolved.tier)}),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        if (!compact && tiers.length > 1) ...[
          const SizedBox(height: 12),
          Text(
            s.t('moq_pricing'),
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          ...tiers.map((t) {
            final active = t.tier == resolved.tier;
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: LaniSpringTap(
                enabled: onTierTap != null,
                onTap: onTierTap == null
                    ? null
                    : () => onTierTap!(t.minQty < 1 ? 1 : t.minQty),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: active
                        ? Theme.of(
                            context,
                          ).colorScheme.primary.withValues(alpha: 0.16)
                        : Theme.of(context).colorScheme.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                    boxShadow: active ? null : LaniSurfaces.elevationSoft,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.t('moq_from', {
                            'qty': '${t.minQty}',
                            'tier': _tierLabel(t.tier),
                          }),
                          style: TextStyle(
                            fontWeight: active
                                ? FontWeight.w800
                                : FontWeight.w600,
                            fontSize: 13,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ),
                      PriceText(
                        t.unitPrice,
                        tight: true,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          color: active
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
        if (savings > 0) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                s.t('you_save'),
                style: TextStyle(
                  color: LaniColors.discount,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: PriceText(
                  savings,
                  tight: true,
                  style: TextStyle(
                    color: LaniColors.discount,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
