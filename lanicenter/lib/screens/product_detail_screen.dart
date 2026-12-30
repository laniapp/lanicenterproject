// File: lib/screens/product_detail_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/constants/cart_limits.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/core/utils/inquiry_guard.dart';
import 'package:lanicenter/core/utils/product_insights.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/product.dart';
import 'package:lanicenter/models/product_variant.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/screens/supplier_screen.dart'
    show storefrontMediaUrl, supplierDetailProvider;
import 'package:lanicenter/services/marketplace_api.dart';
import 'package:lanicenter/services/product_share.dart';
import 'package:lanicenter/widgets/ai/ask_lani_suggest.dart';
import 'package:lanicenter/widgets/buyer_qty_stepper.dart';
import 'package:lanicenter/widgets/app_network_image.dart';
import 'package:lanicenter/widgets/auth_guard.dart';
import 'package:lanicenter/widgets/marketplace/reco_rail.dart';
import 'package:lanicenter/widgets/moq_price_block.dart';
import 'package:lanicenter/widgets/native_glass/native_liquid_glass.dart';
import 'package:lanicenter/widgets/press_scale.dart';
import 'package:lanicenter/widgets/product_image_gallery.dart';
import 'package:lanicenter/widgets/product_reviews_section.dart';
import 'package:lanicenter/widgets/product_variant_picker.dart';
import 'package:lanicenter/widgets/source_store_badge.dart';
import 'package:lanicenter/widgets/lani_buyer_panel.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';
import 'package:lanicenter/widgets/state_views.dart';

part 'product_detail_widgets.dart';

/// Hide raw database ids. Shoppers should see a SKU, not a UUID.
bool _showPublicSku(String raw) {
  final t = raw.trim();
  if (t.isEmpty) return false;
  return !RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  ).hasMatch(t);
}

class ProductDetailScreen extends ConsumerStatefulWidget {
  const ProductDetailScreen({
    super.key,
    required this.productId,
    this.initialVariantId,
  });

  final String productId;
  final String? initialVariantId;

  @override
  ConsumerState<ProductDetailScreen> createState() =>
      _ProductDetailScreenState();
}

class _ProductDetailScreenState extends ConsumerState<ProductDetailScreen>
    with TickerProviderStateMixin {
  bool _descExpanded = false;
  int _previewQty = 1;
  String? _previewVariantId;
  String? _selectedColor;
  String? _selectedSize;
  double? _reviewAvg;
  int _reviewCount = 0;
  late final AnimationController _enter;

  @override
  void initState() {
    super.initState();
    final seed = (widget.initialVariantId ?? '').trim();
    if (seed.isNotEmpty) _previewVariantId = seed;
    _enter = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 720),
    )..forward();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      trackProductView(ref, widget.productId);
    });
  }

  @override
  void dispose() {
    _enter.dispose();
    super.dispose();
  }

  Future<void> _addSelected(Product product, ProductVariant? variant) async {
    final s = ref.read(stringsProvider);
    final cap = _buyMax(product, variant);
    if (!product.isAvailable || cap <= 0) {
      if (!mounted) return;
      showLaniErrorToast(context, s.tr('err_out_of_stock'));
      return;
    }
    final qty = _previewQty.clamp(1, cap);
    HapticFeedback.mediumImpact();
    try {
      await ref.read(cartProvider.notifier).add(
            product,
            qty: qty,
            variantId: variant?.id,
          );
      if (!mounted) return;
      final lang = ref.read(localeProvider);
      showLaniToast(
        context,
        title: s.tr('added_to_cart', {'name': product.localizedName(lang)}),
        description: s.tr('open_cart'),
      );
    } catch (e) {
      if (!mounted) return;
      showLaniErrorToast(context, ApiErrors.message(e, s.valueOrNull));
    }
  }

  int _buyMax(Product product, ProductVariant? variant) {
    final blocked = !product.isAvailable ||
        (variant != null && variant.isAvailable == false);
    if (blocked) return 0;
    if (product.tracksInventory) {
      final avail = variant?.availableStock ?? product.stockTotal;
      if (avail <= 0) return 0;
    }
    // Wholesale tiers on this page go past a small on-hand count.
    return kMaxBuyQuantity;
  }

  void _selectVariant(ProductVariant v) {
    HapticFeedback.selectionClick();
    setState(() {
      _previewVariantId = v.id;
      if (v.color.isNotEmpty) _selectedColor = v.color;
      if (v.size.isNotEmpty) _selectedSize = v.size;
    });
  }

  Widget _fadeSlide({required int index, required Widget child}) {
    // Avoid CurvedAnimation here — creating it in build without dispose
    // triggers framework `_dependents.isEmpty` when the screen unmounts.
    final start = (0.08 * index).clamp(0.0, 0.55);
    final end = (start + 0.35).clamp(0.0, 1.0);
    final curve = Interval(start, end, curve: Curves.easeOutCubic);
    return AnimatedBuilder(
      animation: _enter,
      builder: (context, child) {
        final t = curve.transform(_enter.value);
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, 18 * (1 - t)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(productDetailProvider(widget.productId));
    final wished = ref.watch(wishlistProvider).contains(widget.productId);
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    final categories = ref.watch(categoriesProvider).valueOrNull ?? const [];
    // Prefer viewPadding — parent shells may zero MediaQuery.padding.
    final viewPad = MediaQuery.viewPaddingOf(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final startInset = (rtl ? viewPad.right : viewPad.left) + 16;

    return Scaffold(
      backgroundColor: LaniColors.canvasOf(context),
      body: async.when(
        loading: () => Padding(
          padding: EdgeInsets.only(top: viewPad.top, bottom: viewPad.bottom),
          child: Column(
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: EdgeInsetsDirectional.only(
                    start: startInset,
                    top: 8,
                  ),
                  child: _PdpBackButton(label: s.tr('back')),
                ),
              ),
              const Expanded(
                child: Center(child: ShimmerBox(height: 240, width: 240)),
              ),
            ],
          ),
        ),
        error: (e, _) => Padding(
          padding: EdgeInsets.only(top: viewPad.top, bottom: viewPad.bottom),
          child: Column(
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: EdgeInsetsDirectional.only(
                    start: startInset,
                    top: 8,
                  ),
                  child: _PdpBackButton(label: s.tr('back')),
                ),
              ),
              Expanded(
                child: AppErrorView(
                  message: ApiErrors.message(e, s.valueOrNull),
                  retryLabel: s.tr('retry'),
                  onRetry: () =>
                      ref.invalidate(productDetailProvider(widget.productId)),
                ),
              ),
            ],
          ),
        ),
        data: (product) {
          // Seed preview from an in-stock SKU when possible (#5/#7 video).
          if (_previewVariantId == null) {
            _previewVariantId = product.findVariant()?.id;
          } else {
            final locked = product.findVariant(id: _previewVariantId);
            if (locked != null &&
                (locked.availableStock <= 0 || locked.isAvailable == false)) {
              final stocked = product.findVariant();
              if (stocked != null &&
                  stocked.availableStock > 0 &&
                  (widget.initialVariantId ?? '').trim().isEmpty) {
                _previewVariantId = stocked.id;
              }
            }
          }
          final seeded = product.findVariant(id: _previewVariantId);
          _selectedColor ??= (seeded?.color.isNotEmpty == true)
              ? seeded!.color
              : null;
          _selectedSize ??= (seeded?.size.isNotEmpty == true)
              ? seeded!.size
              : null;
          final variant =
              product.findVariant(
                id: _previewVariantId,
                color: _selectedColor,
                size: _selectedSize,
                model: seeded?.model,
              ) ??
              seeded;
          if (variant != null) _previewVariantId = variant.id;
          final view = product.pricedFor(variant);
          final images = view.images.isNotEmpty
              ? view.images
              : [view.image ?? product.image ?? ''];
          final multiSku = product.variants.length > 1;
          final canBuy = view.isAvailable && view.inStock;
          final galleryH = MediaQuery.sizeOf(context).width * 1.02;

          return Column(
            children: [
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(top: viewPad.top),
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: LaniScrollPhysics(),
                    ),
                    slivers: [
                      SliverToBoxAdapter(
                        child: SizedBox(
                          height: galleryH,
                          child: Stack(
                            fit: StackFit.expand,
                            clipBehavior: Clip.hardEdge,
                            children: [
                              ProductImageGallery(
                                key: ValueKey(
                                  'gallery-${variant?.id ?? product.id}-${images.isNotEmpty ? images.first : ''}',
                                ),
                                images: images
                                    .where((u) => u.isNotEmpty)
                                    .toList(),
                                videoUrl: product.videoUrl,
                                heroTag: '${laniProductHeroTag(product.id)}',
                                height: galleryH,
                              ),
                              // Soft bottom fade into the content card.
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                height: 72,
                                child: IgnorePointer(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          LaniOcean.ink.withValues(alpha: 0),
                                          LaniColors.canvasOf(
                                            context,
                                          ).withValues(alpha: 0.88),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                // The gallery is already inset by the notch.
                                top: 8,
                                left: viewPad.left + 16,
                                right: viewPad.right + 16,
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _PdpBackButton(label: s.tr('back')),
                                    const Spacer(),
                                    LaniFrostActionPill(
                                      children: [
                                        _PdpGlassAction(
                                          icon: FLucideIcons.heart,
                                          color: wished
                                              ? Theme.of(
                                                  context,
                                                ).colorScheme.error
                                              : Theme.of(
                                                  context,
                                                ).colorScheme.onSurface,
                                          onTap: () async {
                                            final ok = await requireAuth(
                                              context,
                                              ref,
                                              reason: s.tr('auth_wishlist'),
                                            );
                                            if (!ok) return;
                                            await ref
                                                .read(wishlistProvider.notifier)
                                                .toggle(widget.productId);
                                          },
                                        ),
                                        _PdpGlassAction(
                                          icon: FLucideIcons.share2,
                                          onTap: () async {
                                            await ProductShare.share(
                                              productId: widget.productId,
                                              variantId:
                                                  variant?.id ??
                                                  _previewVariantId,
                                              name: product.localizedName(lang),
                                              subject: s
                                                  .tr('share_product_subject', {
                                                    'name': product
                                                        .localizedName(lang),
                                                  }),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              if (product.discountPercent > 0)
                                Positioned.directional(
                                  textDirection: Directionality.of(context),
                                  start: 16,
                                  bottom: 28,
                                  child: _fadeSlide(
                                    index: 0,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 7,
                                      ),
                                      decoration: BoxDecoration(
                                        color: LaniColors.discount,
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                        boxShadow: LaniSurfaces.elevationSoft,
                                      ),
                                      child: Text(
                                        s.tr('off_percent', {
                                          'pct': '${product.discountPercent}',
                                        }),
                                        style: TextStyle(
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.onPrimary,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: _PullUp(
                          offset: 28,
                          child: Container(
                            decoration: BoxDecoration(
                              color: Theme.of(
                                context,
                              ).colorScheme.surfaceContainerLowest,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(28),
                              ),
                            ),
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Center(
                                  child: Container(
                                    width: 40,
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: LaniOcean.mutedSoft.withValues(
                                        alpha: 0.55,
                                      ),
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 28),
                                _fadeSlide(
                                  index: 1,
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          product.localizedName(lang),
                                          textAlign: TextAlign.start,
                                          style: Theme.of(context)
                                              .textTheme
                                              .headlineSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: -0.4,
                                                height: 1.15,
                                              ),
                                        ),
                                      ),
                                      if (_reviewAvg != null &&
                                          _reviewCount > 0) ...[
                                        const SizedBox(width: 10),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 5,
                                          ),
                                          decoration: LaniSurfaces.panel()
                                              .copyWith(
                                                color: LaniSurfaces.fillOf(
                                                  context,
                                                ),
                                              ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                FLucideIcons.star,
                                                size: 14,
                                                color: Theme.of(
                                                  context,
                                                ).colorScheme.onSurface,
                                              ),
                                              const SizedBox(width: 3),
                                              Text(
                                                _reviewAvg!.toStringAsFixed(1),
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),
                                AskLaniSuggest(
                                  suggestionKey: 'ask_suggest_product',
                                  vars: {
                                    'name': askLaniClip(
                                      product.localizedName(lang),
                                    ),
                                  },
                                ),
                                if (product.isDropship) ...[
                                  const SizedBox(height: 8),
                                  _fadeSlide(
                                    index: 1,
                                    child: Builder(
                                      builder: (_) {
                                        final label = SourceStoreBadge.labelFor(
                                          product.sourceStore,
                                          s.tr,
                                        );
                                        if (label == null) {
                                          return const SizedBox.shrink();
                                        }
                                        return Align(
                                          alignment:
                                              AlignmentDirectional.centerStart,
                                          child: SourceStoreBadge(
                                            label: label,
                                            store: product.sourceStore,
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 8),
                                _fadeSlide(
                                  index: 2,
                                  child: Builder(
                                    builder: (_) {
                                      final cat = product.localizedCategory(
                                        lang,
                                        categories: categories,
                                      );
                                      final brand = product.brand.trim();
                                      final brandLower = brand.toLowerCase();
                                      // Hide catalog placeholders (Other / General / …).
                                      final showBrand =
                                          brand.isNotEmpty &&
                                          brandLower != 'general' &&
                                          brandLower != 'other' &&
                                          brandLower != 'n/a' &&
                                          brandLower != 'na' &&
                                          brandLower != 'گشتی' &&
                                          brandLower != 'ھیتر' &&
                                          brandLower != 'أخرى' &&
                                          brandLower != 'اخرى' &&
                                          brandLower != 'عام';
                                      final line = showBrand && cat.isNotEmpty
                                          ? '$brand · $cat'
                                          : (cat.isNotEmpty
                                                ? cat
                                                : (showBrand ? brand : ''));
                                      if (line.isEmpty) {
                                        return const SizedBox.shrink();
                                      }
                                      return Text(
                                        line,
                                        style: TextStyle(
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.onSurfaceVariant,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                if ((product.sellerId ?? '')
                                    .trim()
                                    .isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  _fadeSlide(
                                    index: 2,
                                    child: _SellerRow(
                                      sellerId: product.sellerId!.trim(),
                                      viewLabel: s.tr('view_supplier'),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 18),
                                if (s.valueOrNull != null) ...[
                                  _fadeSlide(
                                    index: 3,
                                    child: MoqPriceBlock(
                                      product: view,
                                      quantity: _previewQty,
                                      s: s.valueOrNull!,
                                      onTierTap: (minQty) {
                                        final cap = _buyMax(product, variant);
                                        final next = cap <= 0
                                            ? 1
                                            : minQty.clamp(1, cap);
                                        setState(() => _previewQty = next);
                                      },
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  _fadeSlide(
                                    index: 3,
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            s.tr('quantity'),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 15,
                                            ),
                                          ),
                                        ),
                                        BuyerQtyStepper(
                                          quantity: _previewQty.clamp(
                                            1,
                                            _buyMax(product, variant) <= 0
                                                ? 1
                                                : _buyMax(product, variant),
                                          ),
                                          min: 1,
                                          max: _buyMax(product, variant) <= 0
                                              ? 1
                                              : _buyMax(product, variant),
                                          enabled: canBuy,
                                          onChanged: (next) => setState(
                                            () => _previewQty = next,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                _fadeSlide(
                                  index: 3,
                                  child: _ProductFeatureRow(product: product),
                                ),
                                // BNPL / Ù‚ÛŒØ³Øª strip removed from PDP (checkout still supports Qi).
                                const SizedBox(height: 14),
                                _fadeSlide(
                                  index: 4,
                                  child: Builder(
                                    builder: (_) {
                                      final anyVariantInStock = product.variants
                                          .any(
                                            (v) =>
                                                v.isAvailable &&
                                                v.availableStock > 0,
                                          );
                                      final Color badgeColor;
                                      final String badgeText;
                                      if (view.inStock) {
                                        badgeColor = LaniColors.success;
                                        badgeText = s.tr('in_stock');
                                      } else if (anyVariantInStock) {
                                        badgeColor = LaniColors.primary;
                                        badgeText = s.tr(
                                          'choose_available_model',
                                        );
                                      } else {
                                        badgeColor = LaniColors.danger;
                                        badgeText = s.tr('out_of_stock');
                                      }
                                      return Row(
                                        children: [
                                          Flexible(
                                            child: AnimatedContainer(
                                              duration: LaniMotion.fast,
                                              curve: LaniMotion.easeOut,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 6,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: badgeColor.withValues(
                                                  alpha: 0.12,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                                boxShadow:
                                                    LaniSurfaces.elevationSoft,
                                              ),
                                              child: Text(
                                                badgeText,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 12,
                                                  color: badgeColor,
                                                ),
                                              ),
                                            ),
                                          ),
                                          if (multiSku) ...[
                                            const SizedBox(width: 8),
                                            Text(
                                              s.tr('variations_count', {
                                                'n':
                                                    '${product.variants.length}',
                                              }),
                                              style: TextStyle(
                                                color: Theme.of(
                                                  context,
                                                ).colorScheme.onSurfaceVariant,
                                                fontWeight: FontWeight.w600,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ],
                                        ],
                                      );
                                    },
                                  ),
                                ),
                                if (multiSku) ...[
                                  const SizedBox(height: 18),
                                  _fadeSlide(
                                    index: 5,
                                    child:
                                        product.uniqueColors.isNotEmpty ||
                                            product.uniqueSizes.isNotEmpty
                                        ? ProductVariantPicker(
                                            product: product,
                                            selectedVariantId:
                                                _previewVariantId,
                                            selectedColor: _selectedColor,
                                            selectedSize: _selectedSize,
                                            langCode: lang.code,
                                            colorLabel: s.tr('select_color'),
                                            sizeLabel: s.tr('select_size'),
                                            selectedLabel: s.tr(
                                              'selected_option',
                                            ),
                                            onChanged: (color, size) {
                                              setState(() {
                                                _selectedColor = color;
                                                _selectedSize = size;
                                              });
                                            },
                                            onVariantSelected: _selectVariant,
                                          )
                                        : _ModelPreviewStrip(
                                            product: product,
                                            selectedId: variant?.id,
                                            onSelect: _selectVariant,
                                          ),
                                  ),
                                ],
                                const SizedBox(height: 22),
                                _fadeSlide(
                                  index: 8,
                                  child: Text(
                                    s.tr('description'),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                _fadeSlide(
                                  index: 9,
                                  child: Builder(
                                    builder: (_) {
                                      final modelDesc =
                                          (variant?.description ?? '').trim();
                                      final desc = modelDesc.isNotEmpty
                                          ? modelDesc
                                          : product
                                                .localizedSummary(lang)
                                                .trim();
                                      final text = desc.isNotEmpty
                                          ? desc
                                          : s.tr('default_product_desc');
                                      final long = text.length > 110;
                                      return Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          AnimatedSize(
                                            duration: const Duration(
                                              milliseconds: 260,
                                            ),
                                            curve: Curves.easeOutCubic,
                                            child: Text(
                                              text,
                                              maxLines: _descExpanded || !long
                                                  ? null
                                                  : 3,
                                              overflow: _descExpanded || !long
                                                  ? TextOverflow.visible
                                                  : TextOverflow.ellipsis,
                                              style: TextStyle(
                                                height: 1.5,
                                                fontSize: 15,
                                                color: Theme.of(
                                                  context,
                                                ).colorScheme.onSurface,
                                              ),
                                            ),
                                          ),
                                          if (long)
                                            LaniSpringTap(
                                              onTap: () => setState(
                                                () => _descExpanded =
                                                    !_descExpanded,
                                              ),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      vertical: 4,
                                                    ),
                                                child: Text(
                                                  _descExpanded
                                                      ? s.tr('read_less')
                                                      : s.tr('read_more'),
                                                  style: TextStyle(
                                                    color: Theme.of(
                                                      context,
                                                    ).colorScheme.primary,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      );
                                    },
                                  ),
                                ),
                                const SizedBox(height: 8),
                                if (_showPublicSku(
                                  ProductVariant.canonicalizeSku(
                                    (variant?.sku.isNotEmpty == true
                                            ? variant!.sku
                                            : product.sku)
                                        .trim(),
                                  ),
                                ))
                                  _SpecRow(
                                    label: s.tr('product_code'),
                                    value: ProductVariant.canonicalizeSku(
                                      (variant?.sku.isNotEmpty == true
                                              ? variant!.sku
                                              : product.sku)
                                          .trim(),
                                    ),
                                  ),
                                if (product.material != null)
                                  _SpecRow(
                                    label: s.tr('material'),
                                    value: product.material!,
                                  ),
                                for (final attr in product.attributes)
                                  if (attr.displayValue.isNotEmpty)
                                    _SpecRow(
                                      label: attr.attributeName.isNotEmpty
                                          ? attr.attributeName
                                          : s.tr('specifications'),
                                      value: attr.displayValue,
                                    ),
                                const SizedBox(height: 12),
                                const _OrderProtectionCard(),
                                ProductReviewsSection(
                                  productId: widget.productId,
                                  onSummary: (avg, count) {
                                    if (!mounted) return;
                                    setState(() {
                                      _reviewAvg = avg;
                                      _reviewCount = count;
                                    });
                                  },
                                ),
                                RecoRail(productId: widget.productId),
                                const SizedBox(height: 120),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Safe-area inset lives inside LaniFrostBuyBar so the dock
              // color is continuous (no white CTA over a grey home strip).
              _BottomBuyBar(
                canBuy: canBuy,
                unavailableLabel: s.tr('out_of_stock'),
                single: true,
                addLabel: s.tr('add_to_cart'),
                buyLabel: s.tr('add_to_cart'),
                singleLabel: s.tr('add_to_cart'),
                onAdd: () async {},
                onBuy: () async {},
                onSingle: () => _addSelected(product, variant),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PdpBackButton extends StatelessWidget {
  const _PdpBackButton({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: NativeGlassIconButton(
        blur: true,
        icon: LaniDirectionalIcons.arrowBackDataOf(context),
        iconWidget: LaniDirectionalIcons.arrowBack(
          size: 21,
          color: Theme.of(context).colorScheme.onSurface,
        ),
        symbol: 'chevron.backward',
        onTap: () {
          if (context.canPop()) {
            context.pop();
          } else {
            context.go('/');
          }
        },
      ),
    );
  }
}

/// Overlaps the sheet onto the gallery without leaving a canvas strip
/// under the buy bar. [Transform.translate] keeps the full layout height,
/// so the last [offset] pixels of the scroll were grey scaffold.
class _PullUp extends SingleChildRenderObjectWidget {
  const _PullUp({required this.offset, required super.child});

  final double offset;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderPullUp(offset);

  @override
  void updateRenderObject(BuildContext context, _RenderPullUp renderObject) {
    renderObject.offset = offset;
  }
}

class _RenderPullUp extends RenderProxyBox {
  _RenderPullUp(this._offset);

  double _offset;

  set offset(double value) {
    if (_offset == value) return;
    _offset = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = Size.zero;
      return;
    }
    child.layout(constraints, parentUsesSize: true);
    final height = (child.size.height - _offset).clamp(0.0, double.infinity);
    size = Size(child.size.width, height);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    context.paintChild(child, offset - Offset(0, _offset));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null) return false;
    return child.hitTest(result, position: position + Offset(0, _offset));
  }
}
