// File: lib/widgets/home/featured_rail.dart
import 'package:flutter/material.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/product.dart';
import 'package:lanicenter/widgets/product_card.dart';

/// Compact featured product strip (dense like iBazzar — no giant spotlight shell).
class FeaturedRail extends StatelessWidget {
  const FeaturedRail({
    super.key,
    required this.products,
    required this.padding,
    required this.title,
    required this.lang,
    required this.onProduct,
    required this.onAddToCart,
    this.onViewAll,
    this.viewAllLabel,
    this.subtitle,
    this.badgeLabel = 'Featured',
  });

  final List<Product> products;
  final double padding;
  final String title;
  final String? subtitle;
  final String badgeLabel;
  final AppLang lang;
  final ValueChanged<Product> onProduct;
  final ValueChanged<Product> onAddToCart;
  final VoidCallback? onViewAll;
  final String? viewAllLabel;

  @override
  Widget build(BuildContext context) {
    if (products.isEmpty) return const SizedBox.shrink();
    final items = products.take(12).toList();

    return Padding(
      padding: EdgeInsets.fromLTRB(padding, 6, padding, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    letterSpacing: -0.2,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
              if (onViewAll != null && (viewAllLabel ?? '').isNotEmpty)
                LaniSpringTap(
                  onTap: onViewAll,
                  child: Text(
                    viewAllLabel!,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          // Dense strip — tall fixed height left a white band under cards.
          SizedBox(
            height: 196,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const LaniScrollPhysics(),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final p = items[i];
                return SizedBox(
                  width: 128,
                  child: ProductCard(
                    product: p,
                    displayName: p.localizedName(lang),
                    enableHero: false,
                    enableEnterAnim: false,
                    compact: true,
                    onTap: () => onProduct(p),
                    onAddToCart: () => onAddToCart(p),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
