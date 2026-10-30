// File: lib/widgets/product_variant_picker.dart
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/network_image_headers.dart';
import 'package:lanicenter/models/product.dart';
import 'package:lanicenter/models/product_variant.dart';

/// Color/size preview chips that resolve a SKU (qty lives in the variations sheet).
class ProductVariantPicker extends StatelessWidget {
  const ProductVariantPicker({
    super.key,
    required this.product,
    required this.selectedColor,
    required this.selectedSize,
    required this.onChanged,
    required this.colorLabel,
    required this.sizeLabel,
    required this.selectedLabel,
    this.selectedVariantId,
    this.onVariantSelected,
    this.langCode = 'ckb',
  });

  final Product product;
  final String? selectedColor;
  final String? selectedSize;
  final String? selectedVariantId;
  final void Function(String? color, String? size) onChanged;
  final ValueChanged<ProductVariant>? onVariantSelected;
  final String colorLabel;
  final String sizeLabel;
  final String selectedLabel;
  final String langCode;

  ProductColorOption? _optionFor(String color) {
    final lower = color.toLowerCase();
    for (final c in product.colorOptions) {
      if (c.slug == lower ||
          c.nameEn.toLowerCase() == lower ||
          c.nameCkb.toLowerCase() == lower ||
          c.nameAr.toLowerCase() == lower) {
        return c;
      }
    }
    return null;
  }

  bool _skuSellable(ProductVariant v) {
    if (!v.isAvailable) return false;
    if (!product.tracksInventory) return true;
    return v.availableStock > 0;
  }

  bool _colorInStock(String color) {
    return product.variants.any(
      (v) =>
          _skuSellable(v) &&
          (selectedSize == null ||
              selectedSize!.isEmpty ||
              v.size.toLowerCase() == selectedSize!.toLowerCase()) &&
          v.color.toLowerCase() == color.toLowerCase(),
    );
  }

  bool _sizeInStock(String size) {
    return product.variants.any(
      (v) =>
          _skuSellable(v) &&
          (selectedColor == null ||
              selectedColor!.isEmpty ||
              v.color.toLowerCase() == selectedColor!.toLowerCase()) &&
          v.size.toLowerCase() == size.toLowerCase(),
    );
  }

  String _selectedLabelText(ProductVariant? selected) {
    if (selected == null) return '';
    final attrs = selected.attrsLabel(
      langCode: langCode,
      colorOptions: product.colorOptions,
    );
    if (attrs.isNotEmpty) return attrs;
    final title = selected.titleFor(langCode);
    if (title.isNotEmpty) return title;
    if (selected.sku.isNotEmpty) return selected.sku;
    return product.name;
  }

  @override
  Widget build(BuildContext context) {
    final colors = product.uniqueColors;
    final sizes = product.uniqueSizes;
    if (colors.isEmpty && sizes.isEmpty) {
      return const SizedBox.shrink();
    }

    final selected =
        product.findVariant(
          id: selectedVariantId,
          color: selectedColor,
          size: selectedSize,
        ) ??
        product.findVariant();
    final currentModel = selected?.model;
    final attrs = _selectedLabelText(selected);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (attrs.isNotEmpty) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: LaniSurfaces.compactM3(Theme.of(context).colorScheme, selected: true),
            child: Text(
              '$selectedLabel: $attrs',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
          const SizedBox(height: 14),
        ],
        if (colors.isNotEmpty) ...[
          Text(
            colorLabel,
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final color in colors)
                _ColorChip(
                  label: _optionFor(color)?.labelFor(langCode) ?? color,
                  hex: _optionFor(color)?.hex ?? '#9CA3AF',
                  imageUrl:
                      _optionFor(color)?.imageUrl ??
                      product.variants
                          .where(
                            (v) => v.color.toLowerCase() == color.toLowerCase(),
                          )
                          .map((v) => v.imageUrl)
                          .firstWhere(
                            (u) => (u ?? '').isNotEmpty,
                            orElse: () => null,
                          ),
                  selected:
                      (selectedColor ?? '').toLowerCase() ==
                      color.toLowerCase(),
                  enabled: _colorInStock(color) || product.variants.isEmpty,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onChanged(color, selectedSize);
                    final match = product.findVariant(
                      color: color,
                      size: selectedSize,
                      model: currentModel,
                    );
                    if (match != null) onVariantSelected?.call(match);
                  },
                ),
            ],
          ),
          if (sizes.isNotEmpty) const SizedBox(height: 16),
        ],
        if (sizes.isNotEmpty) ...[
          Text(
            sizeLabel,
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final size in sizes)
                Opacity(
                  opacity:
                      (_sizeInStock(size) || product.variants.isEmpty) ? 1 : 0.4,
                  child: LaniSelectChip(
                    label: size,
                    selected: (selectedSize ?? '').toLowerCase() ==
                        size.toLowerCase(),
                    enabled: _sizeInStock(size) || product.variants.isEmpty,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onChanged(selectedColor, size);
                      final match = product.findVariant(
                        color: selectedColor,
                        size: size,
                        model: currentModel,
                      );
                      if (match != null) onVariantSelected?.call(match);
                    },
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _ColorChip extends StatelessWidget {
  const _ColorChip({
    required this.label,
    required this.hex,
    required this.selected,
    required this.enabled,
    required this.onTap,
    this.imageUrl,
  });

  final String label;
  final String hex;
  final String? imageUrl;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  Color get _swatch {
    try {
      final h = hex.replaceFirst('#', '');
      return Color(int.parse('FF$h', radix: 16));
    } catch (_) {
      return LaniOcean.slate;
    }
  }

  @override
  Widget build(BuildContext context) {
    final headers = networkImageHeadersFor(imageUrl);
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: LaniTapScale(
        enabled: enabled,
        onTap: onTap,
        child: AnimatedContainer(
          duration: LaniMotion.fast,
          curve: LaniMotion.easeOut,
          padding: const EdgeInsetsDirectional.fromSTEB(6, 6, 12, 6),
          decoration: LaniSurfaces.panel(selected: selected).copyWith(
            borderRadius: BorderRadius.circular(LaniSpace.radiusSm),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: (imageUrl ?? '').isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: imageUrl!,
                          httpHeaders: headers.isEmpty ? null : headers,
                          fit: BoxFit.cover,
                          errorWidget: (_, _, _) => ColoredBox(color: _swatch),
                        )
                      : ColoredBox(color: _swatch),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: selected ? LaniOcean.primary : LaniOcean.ink,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  fontSize: 13,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
