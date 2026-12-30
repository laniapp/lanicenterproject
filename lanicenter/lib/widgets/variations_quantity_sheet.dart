// File: lib/widgets/variations_quantity_sheet.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/constants/cart_limits.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/pricing.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/product.dart';
import 'package:lanicenter/models/product_variant.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/widgets/app_network_image.dart';
import 'package:lanicenter/widgets/buyer_frost_pane.dart';
import 'package:lanicenter/widgets/buyer_qty_stepper.dart';
import 'package:lanicenter/widgets/image_album_viewer.dart';
import 'package:lanicenter/widgets/moq_price_block.dart';
import 'package:lanicenter/widgets/native_glass/lani_liquid_glass_gate.dart';
import 'package:lanicenter/widgets/native_glass/liquid_glass_channel.dart';
import 'package:lanicenter/widgets/price_text.dart';

/// Alibaba-style “Select variations and quantity” bottom sheet.
///
/// On iOS, asks the Runner to prefer Liquid Glass sheet chrome when the
/// binary was built with `LANI_LIQUID_GLASS_SDK`; sheet *body* stays Flutter.
Future<void> showVariationsQuantitySheet(
  BuildContext context, {
  required Product product,
  String? previewVariantId,
  bool startOrder = false,
}) async {
  if (LaniLiquidGlassGate.useRealAppleGlass && LiquidGlassChannel.isIos) {
    await LiquidGlassChannel.preferGlassSheetChrome();
  }
  if (!context.mounted) return;
  return showLaniSheet<void>(
    context: context,
    useSafeArea: true,
    framed: true,
    mainAxisMaxRatio: 0.92,
    builder: (_) => VariationsQuantitySheet(
      product: product,
      previewVariantId: previewVariantId,
      startOrderOnAdd: startOrder,
    ),
  );
}

class VariationsQuantitySheet extends ConsumerStatefulWidget {
  const VariationsQuantitySheet({
    super.key,
    required this.product,
    this.previewVariantId,
    this.startOrderOnAdd = false,
  });

  final Product product;
  final String? previewVariantId;
  final bool startOrderOnAdd;

  @override
  ConsumerState<VariationsQuantitySheet> createState() =>
      _VariationsQuantitySheetState();
}

class _VariationsQuantitySheetState
    extends ConsumerState<VariationsQuantitySheet> {
  late Map<String, int> _qtys;
  String? _sizeFilter;
  String? _colorFilter;
  String? _previewId;
  bool _busy = false;

  List<ProductVariant> get _variants {
    final list = widget.product.variants;
    if (list.isNotEmpty) return list;
    // Fallback synthetic row when API returned no variants (legacy).
    return [
      ProductVariant(
        id: widget.product.id,
        sku: widget.product.sku,
        attributes: const {},
        retailPrice: widget.product.price,
        wholesalePrice: widget.product.wholesalePrice,
        dividerPrice: widget.product.dividerPrice,
        priceTiers: widget.product.priceTiers,
        stock: widget.product.stockTotal,
        isAvailable: widget.product.isAvailable,
      ),
    ];
  }

  @override
  void initState() {
    super.initState();
    _qtys = {for (final v in _variants) v.id: 0};
    _previewId = widget.previewVariantId ??
        _variants.cast<ProductVariant?>().firstWhere(
              (v) => v?.isAvailable != false,
              orElse: () => _variants.isEmpty ? null : _variants.first,
            )?.id;
    // Seed selected model at 1 so CTA is enabled (Alibaba-style default).
    final seed = _previewId;
    if (seed != null && (_variants.length == 1 || widget.previewVariantId != null)) {
      final v = _variants.cast<ProductVariant?>().firstWhere(
            (x) => x?.id == seed,
            orElse: () => null,
          );
      if (v != null && v.isAvailable != false) {
        _qtys[seed] = 1;
      }
    }
  }

  int get _totalQty => _qtys.values.fold(0, (s, q) => s + q);

  int get _selectedModels =>
      _qtys.values.where((q) => q > 0).length;

  List<ProductVariant> get _visible {
    var list = _variants;
    final size = (_sizeFilter ?? '').trim();
    final color = (_colorFilter ?? '').trim();
    if (size.isNotEmpty) {
      list = list
          .where((v) => v.size.toLowerCase() == size.toLowerCase())
          .toList();
    }
    if (color.isNotEmpty) {
      list = list
          .where((v) => v.color.toLowerCase() == color.toLowerCase())
          .toList();
    }
    return list;
  }

  String _rowLabel(ProductVariant v, String langCode) {
    final title = v.titleFor(langCode).trim();
    if (title.isNotEmpty && !ProductVariant.looksLikeSkuId(title)) {
      return title;
    }
    final attrs = v.attrsLabel(
      langCode: langCode,
      colorOptions: widget.product.colorOptions,
    );
    if (attrs.isNotEmpty) return attrs;
    if (v.color.isNotEmpty) {
      return ProductVariant.colorLabelFor(
        v.color,
        langCode,
        colorOptions: widget.product.colorOptions,
      );
    }
    if (v.model.isNotEmpty && !ProductVariant.looksLikeSkuId(v.model)) {
      return v.model;
    }
    final name = widget.product.localizedName(AppLang.fromCode(langCode)).trim();
    if (name.isNotEmpty) return name;
    return ProductVariant.canonicalizeSku(v.sku);
  }

  String? _ownThumb(ProductVariant v) {
    if ((v.imageUrl ?? '').trim().isNotEmpty) return v.imageUrl;
    for (final c in widget.product.colorOptions) {
      if (c.nameEn.toLowerCase() == v.color.toLowerCase() ||
          c.slug == v.color.toLowerCase() ||
          c.nameCkb.toLowerCase() == v.color.toLowerCase()) {
        if ((c.imageUrl ?? '').trim().isNotEmpty) return c.imageUrl;
      }
    }
    return null;
  }

  Color? _swatchColor(ProductVariant v) {
    final key = v.color.trim().toLowerCase();
    if (key.isEmpty) return null;
    for (final c in widget.product.colorOptions) {
      if (c.nameEn.toLowerCase() == key ||
          c.slug == key ||
          c.nameCkb.toLowerCase() == key ||
          c.nameAr.toLowerCase() == key) {
        try {
          final h = c.hex.replaceFirst('#', '');
          if (h.length >= 6) {
            return Color(int.parse('FF${h.substring(0, 6)}', radix: 16));
          }
        } catch (e) {
          debugPrint('[variations] color parse failed: $e');
        }
      }
    }
    return null;
  }

  Widget _thumbBox(ProductVariant v, {required String langCode}) {
    final url = _ownThumb(v);
    if (url != null) {
      return AppNetworkImage(
        url: url,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
      );
    }
    final swatch = _swatchColor(v);
    final onSwatch = swatch == null || swatch.computeLuminance() > 0.55
        ? LaniColors.text
        : LaniOcean.onPrimary;
    return ColoredBox(
      color: swatch ?? LaniColors.surfaceMuted,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            _rowLabel(v, langCode),
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: onSwatch,
              fontWeight: FontWeight.w800,
              fontSize: 12,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openAlbum(
    ProductVariant focus, {
    required String langCode,
    required String Function(ProductVariant v) subtitleFor,
  }) async {
    final album = <AlbumImage>[];
    final indexMap = <String, int>{};
    for (final v in _visible) {
      final url = (_ownThumb(v) ?? '').trim();
      if (url.isEmpty) continue;
      indexMap[v.id] = album.length;
      album.add(
        AlbumImage(
          url: url,
          title: _rowLabel(v, langCode),
          subtitle: subtitleFor(v),
        ),
      );
    }
    if (album.isEmpty) return;
    setState(() => _previewId = focus.id);
    await openImageAlbum(
      context,
      images: album,
      initialIndex: indexMap[focus.id] ?? 0,
    );
  }

  double _unitFor(ProductVariant v, int totalQty) {
    final priced = widget.product.pricedFor(v);
    return Pricing.resolve(priced, totalQty < 1 ? 1 : totalQty).unitPrice;
  }

  double get _subtotal {
    final total = _totalQty;
    var sum = 0.0;
    for (final v in _variants) {
      final q = _qtys[v.id] ?? 0;
      if (q <= 0) continue;
      sum += _unitFor(v, total) * q;
    }
    return sum;
  }

  Future<void> _submit({required bool goToCart}) async {
    // Skip OOS variants; clamp any qty above the variant's available stock.
    final selected = <String, int>{};
    final tracks = widget.product.tracksInventory;
    for (final e in _qtys.entries) {
      final v = widget.product.findVariant(id: e.key);
      if (v == null) continue;
      if (!v.isAvailable) continue;
      if (tracks) {
        final avail = v.availableStock;
        if (avail <= 0) continue;
      }
      final qty = e.value.clamp(0, kMaxBuyQuantity);
      if (qty > 0) selected[e.key] = qty;
    }
    if (selected.isEmpty) return;
    setState(() => _busy = true);
    try {
      await ref.read(cartProvider.notifier).addVariants(
            widget.product,
            selected,
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      if (goToCart) {
        context.go('/cart');
      } else {
        final s = ref.read(stringsProvider);
        final cartCount =
            ref.read(cartProvider).valueOrNull?.itemCount ?? 0;
        showLaniToast(
          context,
          title: s.tr('added_to_cart_short'),
          actionLabel: s.tr('view_cart_count', {'count': '$cartCount'}),
          onAction: () {
            if (context.mounted) context.go('/cart');
          },
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    final sizes = widget.product.uniqueSizes;
    final colors = widget.product.uniqueColors;
    final total = _totalQty;
    final screenH = MediaQuery.sizeOf(context).height;
    final height = screenH * 0.92;
    final preview = _variants.cast<ProductVariant?>().firstWhere(
          (v) => v?.id == _previewId,
          orElse: () => _variants.isEmpty ? null : _variants.first,
        );

    String stockLine(ProductVariant v) {
      if (!v.isAvailable || v.availableStock <= 0) return s.tr('out_of_stock');
      return s.tr('in_stock');
    }

    Future<void> openAlbum(ProductVariant v) => _openAlbum(
          v,
          langCode: lang.code,
          subtitleFor: stockLine,
        );

    return SizedBox(
      height: height,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 8, 4),
            child: Row(
              children: [
                if (preview != null) ...[
                  GestureDetector(
                    onTap: () => openAlbum(preview),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Stack(
                        children: [
                          SizedBox(
                            width: 64,
                            height: 64,
                            child: _thumbBox(preview, langCode: lang.code),
                          ),
                          PositionedDirectional(
                            end: 4,
                            bottom: 4,
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: LaniOcean.ink.withValues(alpha: 0.55),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                FLucideIcons.maximize,
                                size: 14,
                                color: Theme.of(context).colorScheme.onPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.tr('variations_sheet_title'),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                      if (preview != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          _rowLabel(preview, lang.code),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                LaniBarIcon(
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  icon: FLucideIcons.x,
                  onTap: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          if (s.valueOrNull != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: MoqPriceBlock(
                product: widget.product,
                quantity: total < 1 ? 1 : total,
                s: s.valueOrNull!,
                compact: true,
                onTierTap: (minQty) {
                  if (_visible.isEmpty) return;
                  final id = _previewId ?? _visible.first.id;
                  setState(() {
                    final cur = _qtys[id] ?? 0;
                    if (cur < minQty) _qtys[id] = minQty;
                  });
                },
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
            child: Text(
              s.tr('variations_multi_hint'),
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                height: 1.35,
              ),
            ),
          ),
          if (colors.length > 1) ...[
            const SizedBox(height: 6),
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  LaniFilterChip(
                    label: s.tr('all'),
                    selected: _colorFilter == null,
                    onSelected: (_) => setState(() => _colorFilter = null),
                  ),
                  ...colors.map(
                    (c) => Padding(
                      padding: const EdgeInsetsDirectional.only(start: 8),
                      child: LaniFilterChip(
                        label: ProductVariant.colorLabelFor(
                          c,
                          lang.code,
                          colorOptions: widget.product.colorOptions,
                        ),
                        selected: _colorFilter == c,
                        onSelected: (_) => setState(() => _colorFilter = c),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (sizes.length > 1) ...[
            const SizedBox(height: 6),
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  LaniFilterChip(
                    label: s.tr('all'),
                    selected: _sizeFilter == null,
                    onSelected: (_) => setState(() => _sizeFilter = null),
                  ),
                  ...sizes.map(
                    (sz) => Padding(
                      padding: const EdgeInsetsDirectional.only(start: 8),
                      child: LaniFilterChip(
                        label: sz,
                        selected: _sizeFilter == sz,
                        onSelected: (_) => setState(() => _sizeFilter = sz),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 6),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.68,
              ),
              itemCount: _visible.length,
              itemBuilder: (_, i) {
                final v = _visible[i];
                final q = _qtys[v.id] ?? 0;
                final unit = _unitFor(v, total < 1 ? 1 : total);
                final selected = _previewId == v.id;
                final tracks = widget.product.tracksInventory;
                final avail = v.availableStock;
                final disabled =
                    !v.isAvailable || (tracks && avail <= 0);
                final rowMax = disabled ? 0 : kMaxBuyQuantity;
                final dark =
                    Theme.of(context).brightness == Brightness.dark;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  decoration: BoxDecoration(
                    color: selected
                        ? (dark
                              ? Theme.of(context)
                                    .colorScheme
                                    .primary
                                    .withValues(alpha: 0.22)
                              : LaniOcean.primarySoft)
                        : (dark
                              ? Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHigh
                              : LaniOcean.surface),
                    borderRadius: BorderRadius.circular(LaniSpace.radiusMd),
                    border: Border.all(
                      color: const Color(0xFFFFFFFF).withValues(
                        alpha: dark ? 0.16 : 0.96,
                      ),
                      width: 1,
                    ),
                    boxShadow: LaniSurfaces.elevationSoft,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(LaniSpace.radiusMd),
                    child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => openAlbum(v),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              _thumbBox(v, langCode: lang.code),
                              PositionedDirectional(
                                start: 0,
                                end: 0,
                                bottom: 0,
                                child: Container(
                                  height: 48,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.bottomCenter,
                                      end: Alignment.topCenter,
                                      colors: [
                                        Color(0x99000000),
                                        Color(0x00000000),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              PositionedDirectional(
                                top: 8,
                                end: 8,
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: LaniOcean.ink.withValues(alpha: 0.45),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    FLucideIcons.maximize,
                                    size: 16,
                                    color: Theme.of(context).colorScheme.onPrimary,
                                  ),
                                ),
                              ),
                              if (q > 0)
                                PositionedDirectional(
                                  top: 8,
                                  start: 8,
                                  child: BuyerSwap(
                                    swapKey: q,
                                    alignment: Alignment.center,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary,
                                        borderRadius: BorderRadius.circular(99),
                                        border: Border.all(
                                          color: const Color(0xFFFFFFFF)
                                              .withValues(alpha: 0.55),
                                          width: 1,
                                        ),
                                      ),
                                      child: Text(
                                        '×$q',
                                        style: TextStyle(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onPrimary,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      LaniSpringTap(
                        onTap: () => setState(() => _previewId = v.id),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _rowLabel(v, lang.code),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 2),
                              PriceText(
                                unit,
                                tight: true,
                                style: TextStyle(
                                  color: disabled
                                      ? LaniColors.textMuted
                                      : LaniColors.primary,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                  decoration: disabled
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                              Text(
                                stockLine(v),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: disabled
                                      ? LaniColors.danger
                                      : LaniColors.textMuted,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: disabled
                                    ? Text(
                                        s.tr('out_of_stock'),
                                        style: TextStyle(
                                          color: Theme.of(context).colorScheme.error,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      )
                                    : _RowQty(
                                        quantity: q,
                                        enabled: !_busy,
                                        max: rowMax,
                                        quantityLabel: s.tr('quantity'),
                                        cancelLabel: s.tr('cancel'),
                                        okLabel: s.tr('ok'),
                                        onChanged: (next) {
                                          HapticFeedback.selectionClick();
                                          final clamped =
                                              next.clamp(0, rowMax);
                                          setState(() {
                                            _previewId = v.id;
                                            _qtys[v.id] = clamped;
                                          });
                                        },
                                      ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  ),
                );
              },
            ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(
              16,
              10,
              16,
              laniSheetBottomInset(context, breath: 8),
            ),
            decoration: BoxDecoration(
              color: LaniColors.surface,
              boxShadow: LaniSurfaces.elevationSoft,
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        total <= 0
                            ? s.tr('variations_pick_qty')
                            : s.tr('variations_selected_summary', {
                                'models': '$_selectedModels',
                                'qty': '$total',
                              }),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Text(
                      s.tr('subtotal'),
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(width: 8),
                    BuyerSwap(
                      swapKey: _subtotal,
                      alignment: AlignmentDirectional.centerEnd,
                      child: PriceText(
                        _subtotal,
                        tight: true,
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                LaniPrimaryButton(
                  icon: FLucideIcons.shoppingBag,
                  label: widget.startOrderOnAdd
                      ? s.tr('start_order')
                      : (total <= 0
                          ? s.tr('add_to_cart')
                          : s.tr('add_models_qty', {'n': '$total'})),
                  onPress: _busy || total <= 0
                      ? null
                      : () => _submit(goToCart: widget.startOrderOnAdd),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}


class _RowQty extends StatelessWidget {
  const _RowQty({
    required this.quantity,
    required this.onChanged,
    required this.enabled,
    required this.max,
    required this.quantityLabel,
    required this.cancelLabel,
    required this.okLabel,
  });

  final int quantity;
  final ValueChanged<int> onChanged;
  final bool enabled;
  final int max;
  final String quantityLabel;
  final String cancelLabel;
  final String okLabel;

  Future<void> _editQty(BuildContext context) async {
    if (!enabled) return;
    final next = await showLaniQuantitySheet(
      context,
      title: quantityLabel,
      quantity: quantity,
      maxQuantity: max,
      minQuantity: 0,
      cancelLabel: cancelLabel,
      okLabel: okLabel,
    );
    if (next == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => onChanged(next));
  }

  @override
  Widget build(BuildContext context) {
    return BuyerQtyStepper(
      quantity: quantity,
      min: 0,
      max: max,
      enabled: enabled,
      onChanged: onChanged,
      onEdit: () => _editQty(context),
    );
  }
}
