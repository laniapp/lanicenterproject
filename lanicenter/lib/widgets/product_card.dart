// File: lib/widgets/product_card.dart
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/media_url.dart';
import 'package:lanicenter/core/utils/network_image_headers.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/product.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/widgets/native_glass/wnm_liquid_glass.dart';
import 'package:lanicenter/widgets/price_text.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';

/// Image on top (heart/badges only). Price + add button live in the bottom bar.
class ProductCard extends ConsumerWidget {
  const ProductCard({
    super.key,
    required this.product,
    required this.onTap,
    this.onAddToCart,
    this.displayName,
    this.enableHero = true,
    this.showOutOfStockBadge = true,
    this.compact = false,
  });

  final Product product;
  final VoidCallback onTap;
  final VoidCallback? onAddToCart;
  final String? displayName;
  final bool enableHero;
  final bool showOutOfStockBadge;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    final name = displayName ?? product.localizedName(lang);
    final range = product.priceRange;
    final wished = ref.watch(wishlistProvider).contains(product.id);
    final showNew = product.sponsored && product.discountPercent <= 0;
    final compareAt = product.compareAtPrice;
    final showStrike =
        compareAt != null &&
        compareAt > range.min + 0.5 &&
        product.discountPercent > 0;
    final canAdd =
        onAddToCart != null && product.inStock && product.isAvailable;

    final glassCard =
        WnmLiquidGlass.enabled || LaniAppleGlass.paneAllowed(context);
    final image = Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(
          color: glassCard
              ? Colors.transparent
              : Theme.of(context).colorScheme.surfaceContainerLowest,
          child: Padding(
            padding: EdgeInsets.all(compact ? 6 : 10),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(
                compact ? LaniSpace.radiusXs : LaniSpace.radiusSm,
              ),
              child: _buildImage(),
            ),
          ),
        ),
        if (product.discountPercent > 0)
          Positioned.directional(
            textDirection: Directionality.of(context),
            top: 8,
            start: 8,
            child: _Badge(
              label: '-${product.discountPercent}%',
              color: Theme.of(context).colorScheme.primary,
            ),
          )
        else if (showNew)
          Positioned.directional(
            textDirection: Directionality.of(context),
            top: 8,
            start: 8,
            child: _Badge(
              label: s.tr('badge_new'),
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        if (showOutOfStockBadge && (!product.inStock || !product.isAvailable))
          Positioned.directional(
            textDirection: Directionality.of(context),
            start: 8,
            bottom: 8,
            child: _Badge(
              label: s.tr('out_of_stock'),
              color: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: 0.72),
            ),
          ),
        Positioned.directional(
          textDirection: Directionality.of(context),
          top: 6,
          end: 6,
          child: LaniLiquidPress(
            onTap: () async {
              await ref.read(wishlistProvider.notifier).toggle(product.id);
            },
            child: DecoratedBox(
              decoration: LaniSurfaces.chipM3(Theme.of(context).colorScheme),
              child: Padding(
                padding: EdgeInsets.all(compact ? 5 : 7),
                child: Icon(
                  FLucideIcons.heart,
                  size: compact ? 13 : 16,
                  color: wished
                      ? Theme.of(context).colorScheme.error
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ],
    );

    final bottom = Padding(
      padding: EdgeInsets.fromLTRB(
        compact ? 8 : 10,
        0,
        compact ? 8 : 10,
        compact ? 8 : 10,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            name,
            maxLines: compact ? 1 : 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: compact ? 11 : 12.5,
              height: 1.15,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          SizedBox(height: compact ? 6 : 8),
          if (showStrike)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: PriceText(
                compareAt,
                tight: true,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: LaniColors.text.withValues(alpha: 0.72),
                  fontSize: 11,
                  decoration: TextDecoration.lineThrough,
                  decorationColor: LaniColors.text.withValues(alpha: 0.72),
                ),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: PriceText(
                  range.min,
                  tight: true,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: Theme.of(context).colorScheme.primary,
                    fontSize: compact ? 12.5 : 14,
                  ),
                ),
              ),
              if (canAdd)
                LaniPrimaryIconButton(
                  icon: FLucideIcons.plus,
                  size: compact ? 32 : 38,
                  iconSize: compact ? 17 : 20,
                  onPress: () {
                    onAddToCart!();
                  },
                ),
            ],
          ),
        ],
      ),
    );

    final radius = BorderRadius.circular(LaniSpace.radiusMd);
    final column = compact
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: image),
              bottom,
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 5, child: image),
              bottom,
            ],
          );
    final scheme = Theme.of(context).colorScheme;
    // iOS 26+: the card is the glass. Android keeps the opaque M3 card.
    final clipped = ClipRRect(
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: column,
    );
    final Widget chrome;
    if (WnmLiquidGlass.enabled) {
      chrome = WnmLiquidGlass.rounded(
        radius: LaniSpace.radiusMd,
        child: clipped,
      );
    } else if (LaniAppleGlass.paneAllowed(context)) {
      chrome = LaniAppleGlassPane(
        borderRadius: radius,
        interactive: true,
        child: clipped,
      );
    } else {
      chrome = DecoratedBox(
        decoration: LaniSurfaces.cardM3(scheme),
        child: ClipRRect(
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: ColoredBox(
            color: scheme.surfaceContainerLowest,
            child: column,
          ),
        ),
      );
    }

    return Semantics(
      button: true,
      label: name,
      child: LaniFadeRise(
        duration: LaniMotion.normal,
        offset: 0.018,
        child: LaniTapScale(onTap: onTap, child: chrome),
      ),
    );
  }

  Widget _buildImage() {
    final raw = (product.image ?? '').trim().isNotEmpty
        ? product.image
        : (product.images.isNotEmpty ? product.images.first : null);
    final src = resolveMediaUrl(raw);
    final headers = networkImageHeadersFor(src);
    // Decode near display size — product tiles are ~half screen / 2–3 cols.
    final memW = compact ? 220 : 360;
    final placeholder = ColoredBox(
      color: LaniOcean.canvas,
      child: Center(
        child: Icon(
          FLucideIcons.image,
          size: 28,
          color: LaniColors.textMuted.withValues(alpha: 0.55),
        ),
      ),
    );
    final image = src.isNotEmpty
        ? CachedNetworkImage(
            imageUrl: src,
            httpHeaders: headers.isEmpty ? null : headers,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            memCacheWidth: memW,
            maxWidthDiskCache: memW * 2,
            fadeInDuration: const Duration(milliseconds: 520),
            fadeOutDuration: const Duration(milliseconds: 180),
            fadeInCurve: Curves.easeOutCubic,
            placeholder: (_, _) => const ShimmerBox(height: double.infinity),
            errorWidget: (_, _, _) => placeholder,
          )
        : placeholder;
    if (!enableHero) return image;
    return LaniHero(tag: laniProductHeroTag(product.id), child: image);
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Color.alphaBlend(color.withValues(alpha: 0.16), scheme.surface),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w800,
          fontSize: 11,
        ),
      ),
    );
  }
}
