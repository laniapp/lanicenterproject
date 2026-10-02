import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../helpers/app_localizations.dart';
import '../../helpers/price_list_pdf_helper.dart';
import '../../helpers/report_printing_helper.dart';
import '../../models/product.dart';
import '../../providers/category_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/user_provider.dart';
import '../../widgets/product_image.dart';

/// Advanced chooser to build a shop price-list PDF from products.
class PriceListComposerScreen extends StatefulWidget {
  const PriceListComposerScreen({super.key, this.preselectedIds});

  /// Optional product IDs to pre-check (e.g. from current Product Activity filter).
  final Set<String>? preselectedIds;

  static Future<void> open(BuildContext context, {Set<String>? preselectedIds}) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PriceListComposerScreen(preselectedIds: preselectedIds),
      ),
    );
  }

  @override
  State<PriceListComposerScreen> createState() => _PriceListComposerScreenState();
}

class _PriceListComposerScreenState extends State<PriceListComposerScreen> {
  final _shopController = TextEditingController();
  final _searchController = TextEditingController();

  PriceListPriceType _priceType = PriceListPriceType.wholesale;
  PriceListLayout _layout = PriceListLayout.compactTable;
  PriceListColumnOptions _columns = const PriceListColumnOptions(
    image: false,
    barcode: true,
    category: true,
    size: true,
    details: false,
    stock: false,
    price: true,
  );
  bool _showPackPrice = true;
  String? _categoryFilter;
  String _search = '';
  final Set<String> _selectedIds = {};
  bool _generating = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final products = Provider.of<ProductProvider>(context, listen: false).items;
      if (widget.preselectedIds != null && widget.preselectedIds!.isNotEmpty) {
        _selectedIds.addAll(
          widget.preselectedIds!.where((id) => products.any((p) => p.id == id)),
        );
      } else {
        _selectedIds.addAll(products.map((p) => p.id));
      }
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _shopController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  List<Product> _filtered(List<Product> all, CategoryProvider cats) {
    var list = all.toList();
    if (_categoryFilter != null && _categoryFilter!.isNotEmpty) {
      list = list
          .where((p) => cats.getCategoryName(p.categoryName) == _categoryFilter)
          .toList();
    }
    if (_search.trim().isNotEmpty) {
      final q = _search.trim().toLowerCase();
      list = list
          .where(
            (p) =>
                p.name.toLowerCase().contains(q) ||
                p.barcode.contains(q) ||
                (p.size?.toLowerCase().contains(q) ?? false),
          )
          .toList();
    }
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  Future<void> _generate() async {
    final loc = AppLocalizations.of(context);
    if (loc == null) return;
    final shop = _shopController.text.trim();
    if (shop.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(loc.translate('price_list_shop_required'))),
      );
      return;
    }
    if (_selectedIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(loc.translate('price_list_select_products'))),
      );
      return;
    }
    if (!_columns.price && !_columns.image && !_columns.barcode && !_columns.size && !_columns.details) {
      // still allow name-only but require price usually
    }

    setState(() => _generating = true);
    try {
      final products = Provider.of<ProductProvider>(context, listen: false)
          .items
          .where((p) => _selectedIds.contains(p.id))
          .toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      final cats = Provider.of<CategoryProvider>(context, listen: false);
      final settings = Provider.of<SettingsProvider>(context, listen: false);
      final user = Provider.of<UserProvider>(context, listen: false);
      final preparedBy = user.currentUser?.name ?? user.currentUser?.username ?? '';

      final effectiveColumns = _layout == PriceListLayout.photoCatalog
          ? _columns.copyWith(image: true)
          : _columns;

      final bytes = await PriceListPdfHelper.generate(
        loc: loc,
        settings: settings,
        products: products,
        shopName: shop,
        priceType: _priceType,
        columns: effectiveColumns,
        layout: _layout,
        showPackPrice: _showPackPrice,
        categoryNameOf: cats.getCategoryName,
        preparedBy: preparedBy,
      );

      await ReportPrintingHelper.printReport(
        baseName: 'price_list_${shop.replaceAll(RegExp(r'[^\w\-]+'), '_')}',
        subfolder: 'price_lists',
        buildPdf: () async => bytes,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(loc.translate('price_list_ready')),
            backgroundColor: Colors.green.shade700,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${loc.translate('error_occurred')}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final products = Provider.of<ProductProvider>(context).items;
    final cats = Provider.of<CategoryProvider>(context);
    final settings = Provider.of<SettingsProvider>(context);
    final nf = NumberFormat('#,##0');
    final filtered = _filtered(products, cats);
    final categories = products
        .map((p) => cats.getCategoryName(p.categoryName))
        .toSet()
        .toList()
      ..sort();
    final scheme = Theme.of(context).colorScheme;
    final selectedVisible = filtered.where((p) => _selectedIds.contains(p.id)).length;
    final wide = MediaQuery.of(context).size.width >= 860;

    final optionsPanel = Material(
      color: scheme.surfaceContainerLowest,
      elevation: 1,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            loc.translate('price_list_recipient'),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _shopController,
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              filled: true,
              prefixIcon: const Icon(Icons.storefront_outlined),
              labelText: loc.translate('shop_name'),
              hintText: loc.translate('shop_name_hint'),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            loc.translate('price_type'),
            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          SegmentedButton<PriceListPriceType>(
            segments: [
              ButtonSegment(
                value: PriceListPriceType.retail,
                label: Text(loc.translate('retail_price_mode'), style: const TextStyle(fontSize: 11)),
                icon: const Icon(Icons.storefront, size: 16),
              ),
              ButtonSegment(
                value: PriceListPriceType.wholesale,
                label: Text(loc.translate('wholesale_price_mode'), style: const TextStyle(fontSize: 11)),
                icon: const Icon(Icons.inventory_2_outlined, size: 16),
              ),
              ButtonSegment(
                value: PriceListPriceType.wholesaler,
                label: Text(loc.translate('wholesaler_price_mode'), style: const TextStyle(fontSize: 11)),
                icon: const Icon(Icons.local_shipping_outlined, size: 16),
              ),
            ],
            selected: {_priceType},
            onSelectionChanged: (s) => setState(() {
              _priceType = s.first;
              if (_priceType == PriceListPriceType.retail) {
                _showPackPrice = false;
              } else {
                _showPackPrice = true;
              }
            }),
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
          ),
          if (_priceType != PriceListPriceType.retail) ...[
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(loc.translate('show_pack_price_12')),
              subtitle: Text(
                loc.translate('show_pack_price_12_sub'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              value: _showPackPrice,
              onChanged: (v) => setState(() => _showPackPrice = v),
            ),
          ],
          const SizedBox(height: 16),
          Text(
            loc.translate('report_layout'),
            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          SegmentedButton<PriceListLayout>(
            segments: [
              ButtonSegment(
                value: PriceListLayout.compactTable,
                label: Text(loc.translate('layout_table'), style: const TextStyle(fontSize: 12)),
                icon: const Icon(Icons.table_rows_outlined, size: 16),
              ),
              ButtonSegment(
                value: PriceListLayout.photoCatalog,
                label: Text(loc.translate('layout_catalog'), style: const TextStyle(fontSize: 12)),
                icon: const Icon(Icons.grid_view_outlined, size: 16),
              ),
            ],
            selected: {_layout},
            onSelectionChanged: (s) => setState(() {
              _layout = s.first;
              if (_layout == PriceListLayout.photoCatalog) {
                _columns = _columns.copyWith(image: true);
              }
            }),
          ),
          const SizedBox(height: 16),
          Text(
            loc.translate('columns_to_include'),
            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _colChip(Icons.image_outlined, loc.translate('photos'), _columns.image, (v) {
                setState(() => _columns = _columns.copyWith(image: v));
              }),
              _colChip(Icons.qr_code_2, loc.translate('barcode'), _columns.barcode, (v) {
                setState(() => _columns = _columns.copyWith(barcode: v));
              }),
              _colChip(Icons.category_outlined, loc.translate('category'), _columns.category, (v) {
                setState(() => _columns = _columns.copyWith(category: v));
              }),
              _colChip(Icons.straighten, loc.translate('size'), _columns.size, (v) {
                setState(() => _columns = _columns.copyWith(size: v));
              }),
              _colChip(Icons.notes_outlined, loc.translate('summary'), _columns.details, (v) {
                setState(() => _columns = _columns.copyWith(details: v));
              }),
              _colChip(Icons.warehouse_outlined, loc.translate('stock'), _columns.stock, (v) {
                setState(() => _columns = _columns.copyWith(stock: v));
              }),
              _colChip(Icons.sell_outlined, loc.translate('price'), _columns.price, (v) {
                setState(() => _columns = _columns.copyWith(price: v));
              }),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.primaryContainer.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  loc.translate('price_list_summary'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text('${loc.translate('products')}: ${_selectedIds.length}'),
                Text('${loc.translate('price_type')}: ${PriceListPdfHelper.priceTypeLabel(loc, _priceType)}'),
                if (_shopController.text.trim().isNotEmpty)
                  Text('${loc.translate('price_list_for')}: ${_shopController.text.trim()}'),
              ],
            ),
          ),
        ],
      ),
    );

    final pickerPanel = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: wide ? 280 : double.infinity,
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(Icons.search),
                    hintText: loc.translate('search_product'),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onChanged: (v) => setState(() => _search = v),
                ),
              ),
              DropdownButton<String?>(
                value: _categoryFilter,
                hint: Text(loc.translate('category')),
                items: [
                  DropdownMenuItem(value: null, child: Text(loc.translate('all'))),
                  ...categories.map((c) => DropdownMenuItem(value: c, child: Text(c))),
                ],
                onChanged: (v) => setState(() => _categoryFilter = v),
              ),
              TextButton(
                onPressed: () => setState(() {
                  _selectedIds.addAll(filtered.map((p) => p.id));
                }),
                child: Text(loc.translate('select_all')),
              ),
              TextButton(
                onPressed: () => setState(() {
                  for (final p in filtered) {
                    _selectedIds.remove(p.id);
                  }
                }),
                child: Text(loc.translate('clear')),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '${loc.translate('showing')} $selectedVisible / ${filtered.length}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey[600]),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: filtered.isEmpty
              ? Center(child: Text(loc.translate('no_products_found')))
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final p = filtered[i];
                    final selected = _selectedIds.contains(p.id);
                    final price = PriceListPdfHelper.resolvePrice(
                      p,
                      _priceType,
                      showPackPrice: _showPackPrice,
                    );
                    return Material(
                      color: selected ? scheme.primaryContainer.withValues(alpha: 0.25) : null,
                      child: CheckboxListTile(
                        value: selected,
                        onChanged: (v) => setState(() {
                          if (v == true) {
                            _selectedIds.add(p.id);
                          } else {
                            _selectedIds.remove(p.id);
                          }
                        }),
                        controlAffinity: ListTileControlAffinity.leading,
                        secondary: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: SizedBox(
                            width: 48,
                            height: 48,
                            child: ProductImage(
                              storedPath: p.primaryImagePath,
                              width: 48,
                              height: 48,
                              placeholder: Icon(Icons.inventory_2_outlined, color: Colors.grey[500]),
                            ),
                          ),
                        ),
                        title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          [
                            cats.getCategoryName(p.categoryName),
                            if (p.size?.trim().isNotEmpty == true) p.size!,
                            if (p.barcode.isNotEmpty) p.barcode,
                            '${nf.format(price)} ${settings.currencySymbol}',
                          ].join(' · '),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(loc.translate('price_list_composer')),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.icon(
              onPressed: _generating ? null : _generate,
              icon: _generating
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.picture_as_pdf_outlined, size: 18),
              label: Text(loc.translate('create_price_list_pdf')),
            ),
          ),
        ],
      ),
      body: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: 360, child: optionsPanel),
                Expanded(child: pickerPanel),
              ],
            )
          : Column(
              children: [
                SizedBox(height: 280, child: optionsPanel),
                const Divider(height: 1),
                Expanded(child: pickerPanel),
              ],
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: _generating ? null : _generate,
            icon: _generating
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.send_outlined),
            label: Text('${loc.translate('create_price_list_pdf')} (${_selectedIds.length})'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
            ),
          ),
        ),
      ),
    );
  }

  Widget _colChip(
    IconData icon,
    String label,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    return FilterChip(
      avatar: Icon(icon, size: 16),
      label: Text(label),
      selected: value,
      onSelected: onChanged,
      showCheckmark: true,
    );
  }
}
