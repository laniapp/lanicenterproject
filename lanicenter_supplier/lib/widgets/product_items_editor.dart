import 'dart:convert';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lanicenter_supplier/core/money/lani_money.dart';
import 'package:lanicenter_supplier/core/utils/network_image_headers.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/models/product_item.dart';
import 'package:lanicenter_supplier/widgets/product_color_picker.dart';

/// Product-level MOQ price list (max 5) + free-form items (SKUs / models).
class ProductPricesAndItemsEditor extends ConsumerStatefulWidget {
  const ProductPricesAndItemsEditor({
    super.key,
    required this.tierMoq,
    required this.tierPrice,
    required this.items,
    required this.onItemsChanged,
    this.selectedColors = const {},
    this.onColorsChanged,
    this.colorOptions = kProductColorOptions,
    this.enabled = true,
    this.trackInventory = true,
  });

  final List<TextEditingController> tierMoq;
  final List<TextEditingController> tierPrice;
  final List<ProductVariantItem> items;
  final ValueChanged<List<ProductVariantItem>> onItemsChanged;
  final Set<String> selectedColors;
  final ValueChanged<Set<String>>? onColorsChanged;
  final List<ProductColorOption> colorOptions;
  final bool enabled;
  /// When false (Mode B), hide per-model numeric stock fields.
  final bool trackInventory;

  @override
  ConsumerState<ProductPricesAndItemsEditor> createState() =>
      _ProductPricesAndItemsEditorState();
}

class _ProductPricesAndItemsEditorState
    extends ConsumerState<ProductPricesAndItemsEditor> {
  final TextEditingController _quickSizes = TextEditingController();

  @override
  void dispose() {
    _quickSizes.dispose();
    super.dispose();
  }

  List<MoqPriceTier> _readProductTiers() {
    final out = <MoqPriceTier>[];
    final seen = <int>{};
    for (var i = 0; i < 5; i++) {
      final moqText = widget.tierMoq[i].text.trim();
      final priceText = widget.tierPrice[i].text.trim();
      if (moqText.isEmpty || priceText.isEmpty) continue;
      final moq = int.tryParse(moqText) ?? 0;
      final price = LaniMoney.toIqd(priceText);
      if (moq < 1 || price <= 0 || seen.contains(moq)) continue;
      seen.add(moq);
      out.add(MoqPriceTier(moq: moq, price: price));
    }
    out.sort((a, b) => a.moq.compareTo(b.moq));
    return out;
  }

  Future<void> _editItem(int index) async {
    final current = widget.items[index];
    final strings = ref.read(stringsProvider);
    final edited = await showLaniSheet<ProductVariantItem>(
      context: context,
      framed: false,
      mainAxisMaxRatio: 0.92,
      builder: (ctx) => LaniSheetFrame(
        title: strings.tr('items_edit_title'),
        onClose: () => Navigator.pop(ctx),
        padding: EdgeInsets.zero,
        child: _ItemEditorSheet(
          item: current,
          productTiers: _readProductTiers(),
          colorChoices: {
            ...widget.selectedColors,
            ...widget.colorOptions.map((o) => o.id),
          }.toList(),
          colorOptions: widget.colorOptions,
          trackInventory: widget.trackInventory,
        ),
      ),
    );
    if (edited == null) return;
    final next = [...widget.items];
    next[index] = edited;
    widget.onItemsChanged(next);
    _syncColorFromItem(edited.color);
  }

  void _syncColorFromItem(String color) {
    final c = color.trim();
    if (c.isEmpty || widget.onColorsChanged == null) return;
    if (widget.selectedColors.contains(c)) return;
    widget.onColorsChanged!({...widget.selectedColors, c});
  }

  List<String> _parseSizes(String raw) {
    final out = <String>[];
    for (final part in raw.split(RegExp(r'[,;/|]'))) {
      final t = part.trim();
      if (t.isEmpty || out.contains(t)) continue;
      out.add(t);
    }
    return out;
  }

  Future<void> _quickAddMatrix() async {
    final colors = widget.selectedColors.toList();
    final sizes = _parseSizes(_quickSizes.text);
    if (colors.isEmpty && sizes.isEmpty) {
      showLaniToast(
        context,
        title: ref.read(stringsProvider).tr('items_quick_need'),
      );
      return;
    }
    final existing = <String>{
      for (final v in widget.items)
        '${v.color.trim().toLowerCase()}|${v.size.trim().toLowerCase()}',
    };
    final next = [...widget.items];
    void addRow(String color, String size) {
      final key = '${color.trim().toLowerCase()}|${size.trim().toLowerCase()}';
      if (existing.contains(key)) return;
      existing.add(key);
      next.add(ProductVariantItem(color: color, size: size, stock: 0));
    }

    if (colors.isEmpty) {
      for (final s in sizes) {
        addRow('', s);
      }
    } else if (sizes.isEmpty) {
      for (final c in colors) {
        addRow(c, '');
      }
    } else {
      for (final c in colors) {
        for (final s in sizes) {
          addRow(c, s);
        }
      }
    }
    widget.onItemsChanged(next);
  }

  Color? _swatchFor(String color) {
    final c = color.trim().toLowerCase();
    if (c.isEmpty) return null;
    for (final o in widget.colorOptions) {
      if (o.id.toLowerCase() == c) return o.swatch;
    }
    for (final o in kProductColorOptions) {
      if (o.id.toLowerCase() == c) return o.swatch;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final money = ref.watch(moneyDisplayProvider);
    final lang = ref.watch(localeProvider).code;
    final cur = money.currency.toUpperCase();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          strings.tr('prices_list_title'),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          strings.tr('prices_list_hint'),
          style: TextStyle(fontSize: 12, color: LaniColors.textSecondary),
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < 5; i++) ...[
          LaniFormRow(
            left: LaniTextField(
              controller: widget.tierMoq[i],
              enabled: widget.enabled,
              keyboardType: TextInputType.number,
              label: strings.tr('prices_list_moq'),
              onChanged: (_) => setState(() {}),
            ),
            right: LaniTextField(
              controller: widget.tierPrice[i],
              enabled: widget.enabled,
              keyboardType: TextInputType.number,
              label: '${strings.tr('prices_list_price')} ($cur)',
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: LaniColors.primary.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(AppTheme.radiusSm),
            border: Border.all(color: LaniColors.primary.withValues(alpha: 0.2)),
          ),
          child: Text(
            strings.tr('items_inherit_banner'),
            style: TextStyle(fontSize: 13, color: LaniColors.text, height: 1.35),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                strings.tr('items_table_title'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            LaniSpringTap(
              onTap: widget.enabled
                  ? () async {
                      final next = [
                        ...widget.items,
                        const ProductVariantItem(),
                      ];
                      widget.onItemsChanged(next);
                      await _editItem(next.length - 1);
                    }
                  : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(FLucideIcons.plus, size: 18, color: LaniColors.primary),
                    const SizedBox(width: 4),
                    Text(
                      strings.tr('items_add'),
                      style: const TextStyle(
                        color: LaniColors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        Text(
          strings.tr('items_table_hint'),
          style: TextStyle(fontSize: 12, color: LaniColors.textSecondary),
        ),
        const SizedBox(height: 10),
        Text(
          strings.tr('items_quick_title'),
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
        const SizedBox(height: 4),
        Text(
          strings.tr('items_quick_hint'),
          style: TextStyle(fontSize: 12, color: LaniColors.textSecondary),
        ),
        const SizedBox(height: 6),
        LaniTextField(
          controller: _quickSizes,
          enabled: widget.enabled,
          label: strings.tr('items_quick_sizes'),
          hint: 'S, M, L, XL',
        ),
        const SizedBox(height: 6),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: LaniOutlineButton(
            label: strings.tr('items_quick_add'),
            expand: false,
            onPress: widget.enabled ? _quickAddMatrix : null,
          ),
        ),
        const SizedBox(height: 12),
        if (widget.items.isEmpty)
          Text(
            strings.tr('items_empty'),
            style: TextStyle(color: LaniColors.textSecondary),
          )
        else
          ...List.generate(widget.items.length, (i) {
            final v = widget.items[i];
            final title = v.displayTitle.isEmpty
                ? strings.tr('variant_default')
                : v.displayTitle;
            final swatch = _swatchFor(v.color);
            final subtitleParts = <String>[];
            if (v.color.trim().isNotEmpty) {
              subtitleParts.add(
                colorLabel(
                  v.color,
                  lang: lang,
                  options: widget.colorOptions,
                ),
              );
            }
            if (v.size.trim().isNotEmpty) subtitleParts.add(v.size);
            subtitleParts.add('${strings.tr('stock')}: ${v.stock}');
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: LaniPanel(
                padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
                child: LaniListRow(
                  title: title,
                  subtitle: subtitleParts.join(' · '),
                  showDivider: false,
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: v.imageUrl != null && v.imageUrl!.isNotEmpty
                          ? (v.imageUrl!.startsWith('data:')
                              ? Image.memory(
                                  base64Decode(v.imageUrl!.split(',').last),
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) =>
                                      const Icon(FLucideIcons.image),
                                )
                              : CachedNetworkImage(
                                  imageUrl: v.imageUrl!,
                                  httpHeaders: networkImageHeadersFor(v.imageUrl),
                                  fit: BoxFit.cover,
                                  memCacheWidth: 144,
                                  memCacheHeight: 144,
                                  errorWidget: (_, _, _) =>
                                      const Icon(FLucideIcons.image),
                                ))
                          : ColoredBox(
                              color: (swatch ?? LaniColors.border)
                                  .withValues(alpha: swatch == null ? 0.35 : 1),
                              child: Icon(
                                FLucideIcons.package,
                                color: swatch != null &&
                                        swatch.computeLuminance() < 0.4
                                    ? Colors.white
                                    : LaniColors.textSecondary,
                              ),
                            ),
                    ),
                  ),
                  trailing: LaniBarIcon(
                    tooltip: strings.tr('delete'),
                    icon: FLucideIcons.trash2,
                    color: LaniColors.danger,
                    onTap: widget.enabled
                        ? () {
                            final next = [...widget.items]..removeAt(i);
                            widget.onItemsChanged(next);
                          }
                        : null,
                  ),
                  onTap: widget.enabled ? () => _editItem(i) : null,
                ),
              ),
            );
          }),
      ],
    );
  }
}

class _ItemEditorSheet extends ConsumerStatefulWidget {
  const _ItemEditorSheet({
    required this.item,
    required this.productTiers,
    required this.colorChoices,
    required this.colorOptions,
    this.trackInventory = true,
  });

  final ProductVariantItem item;
  final List<MoqPriceTier> productTiers;
  final List<String> colorChoices;
  final List<ProductColorOption> colorOptions;
  final bool trackInventory;

  @override
  ConsumerState<_ItemEditorSheet> createState() => _ItemEditorSheetState();
}

class _ItemEditorSheetState extends ConsumerState<_ItemEditorSheet> {
  late final TextEditingController _titleCkb;
  late final TextEditingController _titleEn;
  late final TextEditingController _titleAr;
  late final TextEditingController _color;
  late final TextEditingController _size;
  late final TextEditingController _description;
  late final TextEditingController _custom;
  late final TextEditingController _stock;
  late final TextEditingController _sku;
  late final List<TextEditingController> _prices;
  late bool _available;
  String? _imageUrl;
  Uint8List? _imageBytes;

  @override
  void initState() {
    super.initState();
    final v = widget.item;
    _titleCkb = TextEditingController(text: v.titleCkb);
    _titleEn = TextEditingController(text: v.titleEn);
    _titleAr = TextEditingController(text: v.titleAr);
    _color = TextEditingController(text: v.color);
    _size = TextEditingController(text: v.size);
    _description = TextEditingController(text: v.description);
    _custom = TextEditingController(text: v.customText);
    _stock = TextEditingController(text: '${v.stock}');
    _sku = TextEditingController(text: v.sku);
    _available = v.isAvailable;
    _imageUrl = v.imageUrl;
    _prices = List.generate(5, (i) {
      final p = i < v.prices.length ? v.prices[i] : null;
      return TextEditingController(
        text: p == null || p <= 0 ? '' : LaniMoney.inputValue(p),
      );
    });
  }

  @override
  void dispose() {
    _titleCkb.dispose();
    _titleEn.dispose();
    _titleAr.dispose();
    _color.dispose();
    _size.dispose();
    _description.dispose();
    _custom.dispose();
    _stock.dispose();
    _sku.dispose();
    for (final c in _prices) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      imageQuality: 85,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    final b64 = base64Encode(bytes);
    final mime = file.mimeType ?? 'image/jpeg';
    setState(() {
      _imageBytes = bytes;
      _imageUrl = 'data:$mime;base64,$b64';
    });
  }

  void _save() {
    final prices = List<double?>.generate(5, (i) {
      final t = _prices[i].text.trim();
      if (t.isEmpty) return null;
      final n = LaniMoney.toIqd(t);
      return n > 0 ? n : null;
    });
    Navigator.pop(
      context,
      widget.item.copyWith(
        titleCkb: _titleCkb.text.trim(),
        titleEn: _titleEn.text.trim(),
        titleAr: _titleAr.text.trim(),
        color: _color.text.trim(),
        size: _size.text.trim(),
        description: _description.text.trim(),
        customText: _custom.text.trim(),
        stock: widget.trackInventory
            ? (int.tryParse(_stock.text.trim()) ?? 0)
            : 0,
        sku: _sku.text.trim(),
        isAvailable: _available,
        imageUrl: _imageUrl,
        prices: prices,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final money = ref.watch(moneyDisplayProvider);
    final lang = ref.watch(localeProvider).code;
    final cur = money.currency.toUpperCase();
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final tiers = widget.productTiers;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              strings.tr('items_inherit_banner'),
              style: TextStyle(fontSize: 12, color: LaniColors.textSecondary),
            ),
            const SizedBox(height: 12),
            LaniTextField(
              controller: _titleCkb,
              label: strings.tr('name_ckb'),
              hint: strings.tr('items_field_inherit'),
            ),
            const SizedBox(height: 8),
            LaniTextField(
              controller: _titleEn,
              label: strings.tr('name_en'),
              hint: strings.tr('items_field_inherit'),
            ),
            const SizedBox(height: 8),
            LaniTextField(
              controller: _titleAr,
              label: strings.tr('name_ar'),
              hint: strings.tr('items_field_inherit'),
            ),
            const SizedBox(height: 12),
            Text(
              strings.tr('colors'),
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final name in widget.colorChoices.take(24))
                  LaniFilterChip(
                    label: colorLabel(
                      name,
                      lang: lang,
                      options: widget.colorOptions,
                    ),
                    selected:
                        _color.text.trim().toLowerCase() == name.toLowerCase(),
                    onSelected: (_) => setState(() => _color.text = name),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            LaniFormRow(
              left: LaniTextField(
                controller: _color,
                label: strings.tr('colors'),
                hint: strings.tr('items_color_or_model'),
              ),
              right: LaniTextField(
                controller: _size,
                label: strings.tr('size'),
              ),
            ),
            const SizedBox(height: 8),
            LaniTextField(
              controller: _description,
              maxLines: 2,
              label: strings.tr('items_col_description'),
              hint: strings.tr('items_field_inherit'),
            ),
            const SizedBox(height: 8),
            LaniTextField(
              controller: _custom,
              label: strings.tr('items_col_custom'),
              hint: strings.tr('items_custom_ph'),
            ),
            const SizedBox(height: 12),
            Text(
              strings.tr('items_prices_title'),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            Text(
              strings.tr('items_prices_inherit_hint'),
              style: TextStyle(fontSize: 12, color: LaniColors.textSecondary),
            ),
            const SizedBox(height: 6),
            for (var i = 0; i < 5; i++)
              if (i < tiers.length || i == 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: LaniTextField(
                    controller: _prices[i],
                    keyboardType: TextInputType.number,
                    label: i < tiers.length
                        ? '${strings.tr('prices_list_price')} @ ${tiers[i].moq} ($cur)'
                        : '${strings.tr('prices_list_price')} ${i + 1} ($cur)',
                    hint: strings.tr('items_price_inherit'),
                  ),
                ),
            if (widget.trackInventory) ...[
              LaniTextField(
                controller: _stock,
                keyboardType: TextInputType.number,
                label: strings.tr('stock'),
              ),
              const SizedBox(height: 8),
            ],
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LaniTextField(
                  controller: _sku,
                  label: strings.tr('sku'),
                  hint: strings.tr('sku_placeholder_auto'),
                  enabled: false,
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    strings.tr('sku_locked_hint') == 'sku_locked_hint'
                        ? 'Auto ID (LC-********). Not editable'
                        : strings.tr('sku_locked_hint'),
                    style: TextStyle(
                      color: LaniColors.textSecondary,
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
            LaniSwitchTile(
              title: widget.trackInventory
                  ? strings.tr('available')
                  : strings.tr('stock_status_in_stock'),
              value: _available,
              onChange: (v) => setState(() => _available = v),
            ),
            const SizedBox(height: 8),
            LaniOutlineButton(
              label: strings.tr('items_col_image'),
              onPress: _pickImage,
            ),
            if (_imageBytes != null) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(_imageBytes!, height: 100, fit: BoxFit.cover),
              ),
            ] else if ((_imageUrl ?? '').isNotEmpty &&
                !_imageUrl!.startsWith('data:')) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: CachedNetworkImage(
                  imageUrl: _imageUrl!,
                  httpHeaders: networkImageHeadersFor(_imageUrl),
                  height: 100,
                  fit: BoxFit.cover,
                  memCacheHeight: 200,
                  errorWidget: (_, _, _) => const Icon(FLucideIcons.image),
                ),
              ),
            ],
            const SizedBox(height: 16),
            LaniPrimaryButton(
              label: strings.tr('items_save'),
              onPress: _save,
            ),
          ],
        ),
      ),
    );
  }
}
