// File: lib/widgets/home/price_under_rail.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/formatters.dart';
import 'package:lanicenter/core/utils/responsive.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/product.dart';
import 'package:lanicenter/models/product_filter.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/widgets/product_card.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';

/// Default ceiling matching common Kurdistan entry fashion price bands (IQD).
const double kPriceUnderCeilingIqd = 30000;

final priceUnderProductsProvider =
    FutureProvider.autoDispose<List<Product>>((ref) async {
  final page = await ref.watch(catalogServiceProvider).fetchProducts(
        filter: const ProductFilter(
          maxPrice: kPriceUnderCeilingIqd,
          sort: 'newest',
        ),
        page: 1,
        pageSize: 12,
      );
  return page.items;
});

/// iBazar-style “under N IQD” product rail with See more → browse + maxPrice.
class PriceUnderRail extends ConsumerWidget {
  const PriceUnderRail({
    super.key,
    required this.onProduct,
    required this.onAddToCart,
  });

  final ValueChanged<Product> onProduct;
  final ValueChanged<Product> onAddToCart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(priceUnderProductsProvider);
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    final pad = Responsive.pagePadding(context);
    final amount =
        '${Money.display(kPriceUnderCeilingIqd, tight: true)} ${Money.iqdLabel}';
    final title = s.tr('section_price_under', {'amount': amount});

    return async.when(
      loading: () => Padding(
        padding: EdgeInsets.fromLTRB(pad, 6, pad, 2),
        child: const ShimmerBox(height: 196, radius: LaniSpace.radiusMd),
      ),
      error: (_, _) => const SizedBox.shrink(),
      data: (products) {
        if (products.isEmpty) return const SizedBox.shrink();
        final items = products.take(12).toList();
        return Padding(
          padding: EdgeInsets.fromLTRB(pad, 6, pad, 2),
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
                  LaniSpringTap(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      ref
                          .read(filterProvider.notifier)
                          .setPriceRange(null, kPriceUnderCeilingIqd);
                      context.push('/browse');
                    },
                    child: Text(
                      s.softMin('see_more', s.tr('see_all')),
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
      },
    );
  }
}
