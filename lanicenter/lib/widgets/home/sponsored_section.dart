// File: lib/widgets/home/sponsored_section.dart
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/formatters.dart';
import 'package:lanicenter/core/utils/network_image_headers.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/product.dart';
import 'package:lanicenter/widgets/product_card.dart';

/// Compact sponsored hero + dense product strip.
class SponsoredSection extends StatelessWidget {
  const SponsoredSection({
    super.key,
    required this.products,
    required this.padding,
    required this.title,
    required this.badgeLabel,
    required this.lang,
    required this.onProduct,
    required this.onAddToCart,
    this.onViewAll,
    this.viewAllLabel,
  });

  final List<Product> products;
  final double padding;
  final String title;
  final String badgeLabel;
  final AppLang lang;
  final ValueChanged<Product> onProduct;
  final ValueChanged<Product> onAddToCart;
  final VoidCallback? onViewAll;
  final String? viewAllLabel;

  @override
  Widget build(BuildContext context) {
    if (products.isEmpty) return const SizedBox.shrink();
    final hero = products.first;
    final rail = products.length > 1 ? products.sublist(1) : const <Product>[];
    final heroImage = hero.images.isNotEmpty ? hero.images.first : null;

    return Padding(
      padding: EdgeInsets.fromLTRB(padding, 8, padding, 4),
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
                  ),
                ),
              ),
              if (onViewAll != null && (viewAllLabel ?? '').isNotEmpty)
                LaniSpringTap(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onViewAll!();
                  },
                  child: Text(
                    viewAllLabel!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          LaniTapScale(
            scale: 0.97,
            onTap: () => onProduct(hero),
            child: DecoratedBox(
              decoration: LaniSurfaces.mediaShell(),
              child: ClipRRect(
                borderRadius: LaniSurfaces.radius,
                child: SizedBox(
                  height: 96,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (heroImage != null && heroImage.isNotEmpty)
                        CachedNetworkImage(
                          imageUrl: heroImage,
                          httpHeaders: networkImageHeadersFor(heroImage),
                          fit: BoxFit.cover,
                          memCacheWidth: 600,
                          fadeInDuration: const Duration(milliseconds: 180),
                          errorWidget: (_, _, _) =>
                              Container(color: LaniColors.primarySoft),
                        )
                      else
                        Container(color: LaniColors.primary),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: AlignmentDirectional.centerStart,
                            end: AlignmentDirectional.centerEnd,
                            colors: [
                              LaniOcean.ink.withValues(alpha: 0.65),
                              LaniOcean.ink.withValues(alpha: 0.15),
                              LaniOcean.ink.withValues(alpha: 0),
                            ],
                          ),
                        ),
                      ),
                      PositionedDirectional(
                        top: 8,
                        start: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary,
                            borderRadius: BorderRadius.circular(999),
                            boxShadow: LaniSurfaces.elevationSoft,
                          ),
                          child: Text(
                            badgeLabel,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onPrimary,
                              fontWeight: FontWeight.w800,
                              fontSize: 10,
                            ),
                          ),
                        ),
                      ),
                      PositionedDirectional(
                        start: 10,
                        end: 10,
                        bottom: 8,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              hero.localizedName(lang),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onPrimary,
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              Money.format(hero.price),
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (rail.isNotEmpty) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 168,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const LaniScrollPhysics(),
                itemCount: rail.length.clamp(0, 12),
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final p = rail[i];
                  return SizedBox(
                    width: 112,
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
        ],
      ),
    );
  }
}
