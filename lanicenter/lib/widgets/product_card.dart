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
import 'package:lanicenter/widgets/native_glass/lani_liquid_glass_gate.dart';
import 'package:lanicenter/widgets/native_glass/native_glass_pane.dart';
import 'package:lanicenter/widgets/price_text.dart';
/// Image on top (heart/badges only). Price + add button live in the bottom bar.
class ProductCard extends ConsumerWidget {
  const ProductCard({
    super.key,
    required this.product,
    required this.onTap,
    this.onAddToCart,
    this.displayName,
    this.enableHero = true,
    this.enableEnterAnim = true,
    this.showOutOfStockBadge = true,
    this.compact = false,
  });

  final Product product;
  final VoidCallback onTap;
  final VoidCallback? onAddToCart;
  final String? displayName;
  final bool enableHero;
  final bool enableEnterAnim;
  final bool showOutOfStockBadge;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    final name = displayName ?? product.localizedName(lang);
    final range = product.priceRange;
    final showNew = product.sponsored && product.discountPercent <= 0;
    final compareAt = product.compareAtPrice;
    final showStrike =
        compareAt != null &&
        compareAt > range.min + 0.5 &&
        product.discountPercent > 0;
    final canAdd =
        onAddToCart != null && product.inStock && product.isAvailable;

    // Product tiles stay solid M3/Lani — glass panes are chrome-only and look
    // inconsistent next to compact rails / sponsored heroes.
    final image = Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(
          color: _hasPhoto
              ? Theme.of(context).colorScheme.surfaceContainerLowest
              : LaniOcean.primarySoft2,
          child: _hasPhoto
              ? Padding(
                  padding: EdgeInsets.all(compact ? 6 : 10),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(
                      compact ? LaniSpace.radiusXs : LaniSpace.radiusSm,
                    ),
                    child: _buildImage(context),
                  ),
                )
              : _buildImage(context),
        ),
        if (product.discountPercent > 0)
          Positioned.directional(
            textDirection: Directionality.of(context),
            top: 8,
            start: 8,
            child: _Badge(
              label: '\u200E-${product.discountPercent}%',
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
          child: _WishlistHeart(productId: product.id, compact: compact),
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
              Expanded(flex: 3, child: image),
              bottom,
            ],
          );
    final scheme = Theme.of(context).colorScheme;
    final corner = compact ? LaniSpace.radiusSm : LaniSpace.radiusMd;
    final Widget solidChrome = DecoratedBox(
      decoration: LaniSurfaces.cardM3(scheme),
      child: ClipRRect(
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: ColoredBox(color: scheme.surfaceContainerLowest, child: column),
      ),
    );
    // iOS 26+: real SwiftUI Liquid Glass card shell (UiKitView).
    final Widget chrome = LaniLiquidGlassGate.useRealAppleGlass
        ? NativeGlassPane(
            shape: NativeGlassPaneShape.rounded,
            cornerRadius: corner,
            interactive: true,
            child: ClipRRect(
              borderRadius: radius,
              clipBehavior: Clip.antiAlias,
              child: column,
            ),
          )
        : solidChrome;

    final tappable = LaniTapScale(scale: 0.97, onTap: onTap, child: chrome);
    return Semantics(
      button: true,
      label: name,
      child: enableEnterAnim
          ? LaniFadeRise(
              duration: LaniMotion.fast,
              offset: 0.018,
              child: tappable,
            )
          : tappable,
    );
  }

  bool get _hasPhoto {
    final raw = (product.image ?? '').trim().isNotEmpty
        ? product.image
        : (product.images.isNotEmpty ? product.images.first : null);
    return resolveMediaUrl(raw).isNotEmpty;
  }

  Widget _buildImage(BuildContext context) {
    final raw = (product.image ?? '').trim().isNotEmpty
        ? product.image
        : (product.images.isNotEmpty ? product.images.first : null);
    final src = resolveMediaUrl(raw);
    final headers = networkImageHeadersFor(src);
    // Decode near display size — product tiles are ~half screen / 2–3 cols.
    final memW = compact ? 220 : 360;
    // Soft brand well — not a "broken image" glyph (API demo SKUs often
    // ship with image:null; a slash-camera reads as a client bug).
    final placeholder = ColoredBox(
      color: LaniOcean.primarySoft2,
      child: Center(
        child: Icon(
          FLucideIcons.shoppingBag,
          size: 32,
          color: LaniOcean.primary.withValues(alpha: 0.8),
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
            fadeInDuration: const Duration(milliseconds: 180),
            fadeOutDuration: const Duration(milliseconds: 120),
            fadeInCurve: Curves.easeOutCubic,
            placeholder: (_, _) => placeholder,
            errorWidget: (_, _, _) => placeholder,
          )
        : placeholder;
    if (!enableHero) return image;
    return LaniHero(tag: laniProductHeroTag(product.id), child: image);
  }
}

class _WishlistHeart extends ConsumerWidget {
  const _WishlistHeart({required this.productId, required this.compact});

  final String productId;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wished = ref.watch(
      wishlistProvider.select((ids) => ids.contains(productId)),
    );
    final scheme = Theme.of(context).colorScheme;
    return LaniLiquidPress(
      pressedScale: 0.97,
      onTap: () async {
        await ref.read(wishlistProvider.notifier).toggle(productId);
      },
      child: DecoratedBox(
        decoration: LaniSurfaces.chipM3(scheme),
        child: Padding(
          padding: EdgeInsets.all(compact ? 5 : 7),
          child: Icon(
            FLucideIcons.heart,
            size: compact ? 13 : 16,
            color: wished ? scheme.error : scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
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
