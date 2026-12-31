import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart' show FileType;
import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore_for_file: use_build_context_synchronously

import '../helpers/app_localizations.dart';
import '../widgets/row_skeleton.dart';
import '../helpers/app_paths.dart';
import '../helpers/picked_file_helper.dart';
import '../helpers/platform_capabilities.dart';
import '../helpers/kurdish_printing_helper.dart';
import '../helpers/price_label_bitmap_helper.dart';
import '../helpers/price_label_digits.dart';
import '../helpers/price_label_pdf_helper.dart';
import '../helpers/windows_printer_helper.dart';
import '../models/price_label_layout.dart';
import '../models/product.dart';
import '../providers/category_provider.dart';
import '../providers/invoice_provider.dart';
import '../providers/product_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/price_label_preview.dart';
import '../widgets/price_label_sheet_preview.dart';

class PriceLabelPrinterScreen extends StatefulWidget {
  static const routeName = '/price-label-printer';
  final bool embedded;
  const PriceLabelPrinterScreen({super.key, this.embedded = false});

  @override
  State<PriceLabelPrinterScreen> createState() => _PriceLabelPrinterScreenState();
}

class _PriceLabelPrinterScreenState extends State<PriceLabelPrinterScreen> {
  static const _layoutKey = 'price_label_layout_v1';
  static const _templatesKey = 'price_label_templates_v1';

  final _searchCtrl = TextEditingController();
  final _shopCtrl = TextEditingController();
  final _currencyCtrl = TextEditingController();
  final _widthCtrl = TextEditingController();
  final _heightCtrl = TextEditingController();
  final _quickPriceCtrl = TextEditingController();
  final _quickCopiesCtrl = TextEditingController();
  final Map<String, TextEditingController> _priceCtrls = {};
  final Map<String, TextEditingController> _wholesaleCtrls = {};
  final Map<String, TextEditingController> _packPcsCtrls = {};
  final Map<String, TextEditingController> _copiesCtrls = {};

  PriceLabelLayout _layout = PriceLabelLayout.preset39x24();
  final List<PriceLabelItem> _queue = [];
  int _previewIndex = 0;
  double _zoom = 1.0;
  String _search = '';
  String? _categoryFilter;
  bool _busy = false;
  bool _loaded = false;
  Map<String, String> _templates = {}; // name -> json

  @override
  void initState() {
    super.initState();
    _quickPriceCtrl.addListener(_syncQuickFillQueue);
    _quickCopiesCtrl.addListener(_syncQuickFillQueue);
    _loadPersisted();
  }

  void _syncQuickFillQueue() {
    if (_queue.length != 1 || _queue.first.productId != '_quick_price') return;
    final price = PriceLabelDigits.parsePrice(_quickPriceCtrl.text);
    final copies = PriceLabelDigits.parseInt(_quickCopiesCtrl.text);
    var changed = false;
    if (price != null && price > 0 && _queue.first.price != price) {
      _queue.first.price = price;
      _priceCtrls['_quick_price']?.text = price.round().toString();
      changed = true;
    }
    if (copies != null && copies > 0 && _queue.first.copies != copies) {
      _queue.first.copies = copies;
      _copiesCtrls['_quick_price']?.text = copies.toString();
      changed = true;
    }
    if (changed && mounted) setState(() {});
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _shopCtrl.dispose();
    _currencyCtrl.dispose();
    _widthCtrl.dispose();
    _heightCtrl.dispose();
    _quickPriceCtrl.dispose();
    _quickCopiesCtrl.dispose();
    for (final c in _priceCtrls.values) {
      c.dispose();
    }
    for (final c in _wholesaleCtrls.values) {
      c.dispose();
    }
    for (final c in _packPcsCtrls.values) {
      c.dispose();
    }
    for (final c in _copiesCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadPersisted() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_layoutKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        _layout = PriceLabelLayout.decode(raw);
      } catch (_) {}
    }
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    if (_layout.shopName.trim().isEmpty) {
      _layout.shopName = settings.businessName;
    }
    final tRaw = prefs.getString(_templatesKey);
    if (tRaw != null && tRaw.isNotEmpty) {
      try {
        final map = jsonDecode(tRaw) as Map<String, dynamic>;
        _templates = map.map((k, v) => MapEntry(k, v.toString()));
      } catch (_) {}
    }
    _shopCtrl.text = _layout.shopName;
    _currencyCtrl.text = _layout.currencySuffix;
    _widthCtrl.text = _layout.widthMm.toStringAsFixed(0);
    _heightCtrl.text = _layout.heightMm.toStringAsFixed(0);
    if (_quickPriceCtrl.text.isEmpty) _quickPriceCtrl.text = '2500';
    final locCode = AppLocalizations.of(context)?.locale.languageCode;
    final savedHasDigitChoice = raw != null && raw.contains('kurdishDigits');
    if (!savedHasDigitChoice && (locCode == 'ckb' || locCode == 'ar')) {
      _layout.kurdishDigits = true;
    }
    _refreshQuickCopies();
    if (mounted) {
      setState(() => _loaded = true);
    }
  }

  Future<void> _saveLayout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_layoutKey, _layout.encode());
  }

  Future<void> _saveTemplates() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_templatesKey, jsonEncode(_templates));
  }

  void _syncSizeCtrls() {
    _widthCtrl.text = _layout.widthMm.toStringAsFixed(
        _layout.widthMm == _layout.widthMm.roundToDouble() ? 0 : 1);
    _heightCtrl.text = _layout.heightMm.toStringAsFixed(
        _layout.heightMm == _layout.heightMm.roundToDouble() ? 0 : 1);
  }

  double _resolvePrice(Product p) {
    final inv = Provider.of<InvoiceProvider>(context, listen: false);
    return inv.getLatestSellPrice(p.id) ?? p.price;
  }

  void _addProduct(Product p) {
    final existing = _queue.indexWhere((e) => e.productId == p.id);
    if (existing >= 0) {
      setState(() {
        _queue[existing].copies += 1;
        _copiesCtrls[p.id]?.text = _queue[existing].copies.toString();
        _previewIndex = existing;
      });
      return;
    }
    final price = _resolvePrice(p);
    final unitWs = p.wholesalePrice > 0 ? p.wholesalePrice : price;
    final cats = Provider.of<CategoryProvider>(context, listen: false);
    final packPcs = p.unitsPerPack > 1 ? p.unitsPerPack : 12;
    final item = PriceLabelItem(
      productId: p.id,
      name: p.name,
      barcode: p.barcode,
      category: cats.getCategoryName(p.categoryName),
      size: p.size ?? '',
      stock: p.stock,
      price: price,
      wholesalePrice: unitWs,
      wholesalerPrice: p.wholesalerPrice > 0 ? p.wholesalerPrice : null,
      packPcs: packPcs,
      copies: 1,
    );
    final priceCtrl = TextEditingController(text: price.round().toString());
    priceCtrl.addListener(() {
      final v = PriceLabelDigits.parsePrice(priceCtrl.text) ?? item.price;
      item.price = v;
      setState(() {});
    });
    final wsCtrl = TextEditingController(text: unitWs.round().toString());
    wsCtrl.addListener(() {
      final v = PriceLabelDigits.parsePrice(wsCtrl.text);
      item.wholesalePrice = v;
      setState(() {});
    });
    final packCtrl = TextEditingController(text: packPcs.toString());
    packCtrl.addListener(() {
      final v = PriceLabelDigits.parseInt(packCtrl.text) ?? 12;
      item.packPcs = v < 1 ? 1 : v;
      setState(() {});
    });
    final copiesCtrl = TextEditingController(text: '1');
    copiesCtrl.addListener(() {
      final v = PriceLabelDigits.parseInt(copiesCtrl.text) ?? 1;
      item.copies = v < 1 ? 1 : v;
      setState(() {});
    });
    _priceCtrls[p.id] = priceCtrl;
    _wholesaleCtrls[p.id] = wsCtrl;
    _packPcsCtrls[p.id] = packCtrl;
    _copiesCtrls[p.id] = copiesCtrl;
    setState(() {
      _queue.add(item);
      _previewIndex = _queue.length - 1;
    });
  }

  void _removeFromQueue(int i) {
    final id = _queue[i].productId;
    _priceCtrls.remove(id)?.dispose();
    _wholesaleCtrls.remove(id)?.dispose();
    _packPcsCtrls.remove(id)?.dispose();
    _copiesCtrls.remove(id)?.dispose();
    setState(() {
      _queue.removeAt(i);
      if (_previewIndex >= _queue.length) {
        _previewIndex = (_queue.length - 1).clamp(0, 9999);
      }
    });
  }

  void _clearQueue() {
    for (final c in _priceCtrls.values) {
      c.dispose();
    }
    for (final c in _wholesaleCtrls.values) {
      c.dispose();
    }
    for (final c in _packPcsCtrls.values) {
      c.dispose();
    }
    for (final c in _copiesCtrls.values) {
      c.dispose();
    }
    _priceCtrls.clear();
    _wholesaleCtrls.clear();
    _packPcsCtrls.clear();
    _copiesCtrls.clear();
    setState(() {
      _queue.clear();
      _previewIndex = 0;
    });
  }

  Future<void> _pickPrinter() async {
    final loc = AppLocalizations.of(context);
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final printers = await WindowsPrinterHelper.listPrinters();
    if (!mounted) return;
    if (printers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(loc?.translate('no_printers_found') ?? 'No printers found')),
      );
      return;
    }
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(loc?.translate('select_printer') ?? 'Select printer'),
        children: printers
            .map((p) => SimpleDialogOption(
                  onPressed: () => Navigator.of(ctx).pop(p),
                  child: Text(p),
                ))
            .toList(),
      ),
    );
    if (picked != null) settings.setSelectedPrinterName(picked);
  }

  Future<void> _printPdf({bool testOne = false}) async {
    if (_queue.isEmpty) return;
    setState(() => _busy = true);
    try {
      await _saveLayout();
      final settings = Provider.of<SettingsProvider>(context, listen: false);
      final items = testOne
          ? [_queue[_previewIndex].copyWith(copies: 1)]
          : _queue;
      await PriceLabelPdfHelper.previewAndPrint(
        layout: _layout,
        items: items,
        companyLogoPath: settings.logoPath,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${AppLocalizations.of(context)?.translate('print_failed') ?? 'Print failed'}: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _printStickers({bool testOne = false}) async {
    if (_queue.isEmpty) return;
    final loc = AppLocalizations.of(context);
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final printer = settings.selectedPrinterName;
    if (printer == null || printer.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(loc?.translate('select_printer') ?? 'Please select a printer')),
      );
      return;
    }

    final items = testOne
        ? [_queue[_previewIndex].copyWith(copies: 1)]
        : _queue;

    setState(() => _busy = true);
    try {
      await _saveLayout();
      final companyLogo = settings.logoPath;
      if (PosPlatform.isWindows) {
        // Prefer PDF direct print when available; fall back to bitmap
        final ok = await PriceLabelPdfHelper.directPrint(
          printerName: printer,
          layout: _layout,
          items: items,
          companyLogoPath: companyLogo,
        );
        if (!ok) {
          final r = await PriceLabelBitmapHelper.printOnWindows(
            printerName: printer,
            layout: _layout,
            items: items,
            companyLogoPath: companyLogo,
          );
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(r.success
                ? (loc?.translate('printed') ?? 'Printed')
                : '${loc?.translate('print_failed') ?? 'Print failed'}: ${r.stderrText}'),
          ));
        } else if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(loc?.translate('printed') ?? 'Printed')),
          );
        }
      } else {
        await PriceLabelPdfHelper.previewAndPrint(
          layout: _layout,
          items: items,
          companyLogoPath: companyLogo,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${loc?.translate('print_failed') ?? 'Print failed'}: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickLabelLogo() async {
    final loc = AppLocalizations.of(context);
    try {
      final paths = await PickedFileHelper.pickAndMaterialize(type: FileType.image);
      if (paths.isEmpty) return;
      final source = File(paths.first);
      final brandDir = await AppPaths.brandDir();
      final ext = p.extension(source.path);
      final dest = p.join(brandDir, 'price_label_logo$ext');
      await source.copy(dest);
      setState(() {
        _layout.logoPath = dest;
        _layout.showLogo = true;
        if (!_layout.fieldOrder.contains('logo')) {
          _layout.fieldOrder = ['logo', ..._layout.fieldOrder];
        }
      });
      await _saveLayout();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(loc?.translate('logo_updated') ?? 'Logo updated')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${loc?.translate('print_failed') ?? 'Error'}: $e')),
        );
      }
    }
  }

  void _clearLabelLogo() {
    setState(() => _layout.logoPath = '');
    _saveLayout();
  }

  void _useCompanyLogo() {
    setState(() {
      _layout.logoPath = '';
      _layout.showLogo = true;
      if (!_layout.fieldOrder.contains('logo')) {
        _layout.fieldOrder = ['logo', ..._layout.fieldOrder];
      }
    });
    _saveLayout();
  }

  Future<void> _saveTemplateDialog() async {
    final loc = AppLocalizations.of(context);
    final nameCtrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(loc?.translate('save_template') ?? 'Save template'),
        content: TextField(
          controller: nameCtrl,
          autofocus: true,
          decoration: InputDecoration(
            labelText: loc?.translate('template_name') ?? 'Template name',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(loc?.cancel ?? 'Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, nameCtrl.text.trim()),
            child: Text(loc?.translate('save') ?? 'Save'),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    if (name == null || name.isEmpty) return;
    setState(() => _templates[name] = _layout.encode());
    await _saveTemplates();
    await _saveLayout();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(loc?.translate('template_saved') ?? 'Template saved')),
      );
    }
  }

  Future<void> _loadTemplatePicker() async {
    final loc = AppLocalizations.of(context);
    if (_templates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(loc?.translate('no_templates') ?? 'No saved templates')),
      );
      return;
    }
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(loc?.translate('load_template') ?? 'Load template'),
        children: _templates.keys
            .map((k) => SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, k),
                  child: Text(k),
                ))
            .toList(),
      ),
    );
    if (picked == null) return;
    try {
      setState(() {
        _layout = PriceLabelLayout.decode(_templates[picked]!);
        _shopCtrl.text = _layout.shopName;
        _currencyCtrl.text = _layout.currencySuffix;
        _syncSizeCtrls();
      });
      await _saveLayout();
    } catch (_) {}
  }

  void _applyPreset(PriceLabelLayout preset) {
    final shop = _layout.shopName;
    final currency = _layout.currencySuffix;
    setState(() {
      _layout = preset;
      _layout.shopName = shop;
      _layout.currencySuffix = currency;
      _shopCtrl.text = shop;
      _currencyCtrl.text = currency;
      _syncSizeCtrls();
    });
    _saveLayout();
  }

  List<Product> _filteredProducts(ProductProvider products, CategoryProvider cats) {
    return products.items.where((p) {
      if (_categoryFilter != null &&
          cats.getCategoryName(p.categoryName) != _categoryFilter) {
        return false;
      }
      if (_search.isEmpty) return true;
      final q = _search.toLowerCase();
      return p.name.toLowerCase().contains(q) || p.barcode.toLowerCase().contains(q);
    }).toList();
  }

  void _addVisible(ProductProvider products, CategoryProvider cats) {
    for (final p in _filteredProducts(products, cats).take(80)) {
      _addProduct(p);
    }
  }

  void _copiesFromStock() {
    for (final item in _queue) {
      final n = item.stock < 1 ? 1 : item.stock;
      item.copies = n;
      _copiesCtrls[item.productId]?.text = n.toString();
    }
    setState(() {});
  }

  int get _labelCount =>
      _queue.fold<int>(0, (sum, item) => sum + (item.copies < 1 ? 1 : item.copies));

  void _refreshQuickCopies() {
    final fit = PriceLabelPdfHelper.sheetFit(_layout, autoColumns: true);
    if (_quickCopiesCtrl.text.trim().isEmpty) {
      _quickCopiesCtrl.text = fit.perPage.toString();
    }
  }

  void _applyPriceLogoLayout() {
    final w = PriceLabelDigits.parsePrice(_widthCtrl.text) ?? _layout.widthMm;
    final h = PriceLabelDigits.parsePrice(_heightCtrl.text) ?? _layout.heightMm;
    _layout
      ..widthMm = w > 5 ? w : _layout.widthMm
      ..heightMm = h > 5 ? h : _layout.heightMm
      ..sheetMode = true
      ..showLogo = true
      ..showPrice = true
      ..showCurrency = true
      ..showProductName = false
      ..showShopName = false
      ..showBarcode = false
      ..showBarcodeDigits = false
      ..showCategory = false
      ..showSize = false
      ..showWholesale = false
      ..showWholesaler = false
      ..showStock = false
      ..showBorder = true
      ..priceCentered = true
      ..boldPrice = true
      ..logoFreeMove = true
      ..logoYMm = 0.6
      ..logoXMm = ((_layout.widthMm - _layout.marginMm * 2 - _layout.logoWidthMm) / 2)
          .clamp(0.0, _layout.widthMm);
    final fit = PriceLabelPdfHelper.sheetFit(_layout, autoColumns: true);
    _layout.columns = fit.columns;
  }

  void _fillA4WithPrice() {
    final loc = AppLocalizations.of(context);
    final price = PriceLabelDigits.parsePrice(_quickPriceCtrl.text);
    if (price == null || price <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(loc?.translate('enter_label_price') ?? 'Write a price first.')),
      );
      return;
    }
    _applyPriceLogoLayout();
    final fit = PriceLabelPdfHelper.sheetFit(_layout);
    final copies = PriceLabelDigits.parseInt(_quickCopiesCtrl.text) ?? fit.perPage;
    _clearQueue();
    final item = PriceLabelItem(
      productId: '_quick_price',
      name: '',
      barcode: '',
      price: price,
      copies: copies < 1 ? fit.perPage : copies,
    );
    final priceCtrl = TextEditingController(text: price.round().toString());
    priceCtrl.addListener(() {
      final v = PriceLabelDigits.parsePrice(priceCtrl.text) ?? item.price;
      item.price = v;
      setState(() {});
    });
    final copiesCtrl = TextEditingController(text: item.copies.toString());
    copiesCtrl.addListener(() {
      final v = PriceLabelDigits.parseInt(copiesCtrl.text) ?? 1;
      item.copies = v < 1 ? 1 : v;
      setState(() {});
    });
    _priceCtrls[item.productId] = priceCtrl;
    _copiesCtrls[item.productId] = copiesCtrl;
    _wholesaleCtrls[item.productId] = TextEditingController();
    _packPcsCtrls[item.productId] = TextEditingController(text: '1');
    setState(() {
      _queue.add(item);
      _previewIndex = 0;
      _quickCopiesCtrl.text = item.copies.toString();
    });
    _saveLayout();
  }

  Widget _buildQueuePane(AppLocalizations? loc, ProductProvider products) {
    final cats = Provider.of<CategoryProvider>(context);
    final filtered = _filteredProducts(products, cats);
    final shown = filtered.take(80).toList();
    final categories = products.items
        .map((p) => cats.getCategoryName(p.categoryName))
        .toSet()
        .toList()
      ..sort();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          loc?.translate('label_queue') ?? 'Queue',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _searchCtrl,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search, size: 20),
            isDense: true,
            labelText: loc?.translate('search_product') ?? 'Search products',
            suffixIcon: _search.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear, size: 18),
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() => _search = '');
                    },
                  )
                : null,
          ),
          onChanged: (v) => setState(() => _search = v.trim()),
          onSubmitted: (v) {
            final code = v.trim();
            if (code.isEmpty) return;
            Product? p = products.findByBarcode(code);
            if (p == null) {
              final lower = code.toLowerCase();
              for (final prod in products.items) {
                if (prod.name.toLowerCase().contains(lower) ||
                    prod.barcode.toLowerCase().contains(lower)) {
                  p = prod;
                  break;
                }
              }
            }
            if (p != null) {
              _addProduct(p);
              _searchCtrl.clear();
              setState(() => _search = '');
            }
          },
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: LaniFilterChip(
                  label: loc?.translate('all_categories') ?? 'All categories',
                  selected: _categoryFilter == null,
                  onSelected: (_) => setState(() => _categoryFilter = null),
                ),
              ),
              for (final cat in categories)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: LaniFilterChip(
                    label: cat,
                    selected: _categoryFilter == cat,
                    onSelected: (_) => setState(() => _categoryFilter = cat),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          children: [
            TextButton(
              onPressed: shown.isEmpty ? null : () => _addVisible(products, cats),
              child: Text(loc?.translate('add_visible') ?? 'Add visible'),
            ),
            TextButton(
              onPressed: _queue.isEmpty ? null : _copiesFromStock,
              child: Text(loc?.translate('copies_from_stock') ?? 'Copies from stock'),
            ),
          ],
        ),
        Expanded(
          flex: 3,
          child: LaniPanel(
            margin: EdgeInsets.zero,
            padding: EdgeInsets.zero,
            child: ListView.builder(
              itemCount: shown.length,
              itemBuilder: (_, i) {
                final p = shown[i];
                final inQ = _queue.any((e) => e.productId == p.id);
                return ListTile(
                  dense: true,
                  title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(p.barcode, style: const TextStyle(fontSize: 11)),
                  trailing: Icon(inQ ? Icons.check_circle : Icons.add_circle_outline,
                      color: inQ ? LaniOcean.success : Theme.of(context).colorScheme.primary, size: 20),
                  onTap: () => _addProduct(p),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(
              '${loc?.translate('selected') ?? 'Selected'}: ${_queue.length} · ${loc?.translate('labels_to_print') ?? 'Labels to print'}: $_labelCount',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const Spacer(),
            TextButton(
              onPressed: _queue.isEmpty ? null : _clearQueue,
              child: Text(loc?.clear ?? 'Clear'),
            ),
          ],
        ),
        Expanded(
          flex: 2,
          child: LaniPanel(
            margin: EdgeInsets.zero,
            padding: EdgeInsets.zero,
            child: _queue.isEmpty
                ? Center(child: Text(loc?.translate('queue_empty') ?? 'Add products to print'))
                : ListView.builder(
                    itemCount: _queue.length,
                    itemBuilder: (_, i) {
                      final it = _queue[i];
                      final selected = i == _previewIndex;
                      final packTotal = it.wholesalePackTotal;
                      return ListTile(
                        selected: selected,
                        dense: true,
                        onTap: () => setState(() => _previewIndex = i),
                        title: Text(it.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                SizedBox(
                                  width: 70,
                                  child: TextField(
                                    controller: _priceCtrls[it.productId],
                                    keyboardType: TextInputType.number,
                                    decoration: InputDecoration(
                                      isDense: true,
                                      labelText: loc?.translate('price') ?? 'Price',
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 70,
                                  child: TextField(
                                    controller: _wholesaleCtrls[it.productId],
                                    keyboardType: TextInputType.number,
                                    decoration: InputDecoration(
                                      isDense: true,
                                      labelText: loc?.translate('wholesale_unit') ?? 'WS unit',
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 52,
                                  child: TextField(
                                    controller: _packPcsCtrls[it.productId],
                                    keyboardType: TextInputType.number,
                                    decoration: InputDecoration(
                                      isDense: true,
                                      labelText: loc?.translate('pack_pcs') ?? 'Pcs',
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 48,
                                  child: TextField(
                                    controller: _copiesCtrls[it.productId],
                                    keyboardType: TextInputType.number,
                                    decoration: InputDecoration(
                                      isDense: true,
                                      labelText: loc?.translate('copies') ?? 'Qty',
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (_layout.showWholesale && packTotal != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  '×${it.packPcs}: ${packTotal.round()}',
                                  style: TextStyle(fontSize: 11, color: LaniOcean.muted),
                                ),
                              ),
                          ],
                        ),
                        isThreeLine: true,
                        trailing: IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => _removeFromQueue(i),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildPreviewPane(AppLocalizations? loc) {
    final item = _queue.isEmpty
        ? PriceLabelItem(
            productId: '_demo',
            name: loc?.translate('sample_product') ?? 'Sample product',
            barcode: '1234567890123',
            category: loc?.translate('show_category') ?? 'Category',
            size: 'M',
            stock: 8,
            price: 2500,
            wholesalePrice: 2200,
            wholesalerPrice: 2000,
            packPcs: 12,
          )
        : _queue[_previewIndex.clamp(0, _queue.length - 1)];

    final fit = PriceLabelPdfHelper.sheetFit(_layout, autoColumns: _layout.sheetMode);
    final pages = _labelCount == 0 ? 1 : ((_labelCount + fit.perPage - 1) ~/ fit.perPage);
    final sheetItems = _queue.isEmpty
        ? [
            PriceLabelItem(
              productId: '_demo',
              name: item.name,
              barcode: item.barcode,
              price: PriceLabelDigits.parsePrice(_quickPriceCtrl.text) ?? item.price,
              copies: fit.perPage,
            )
          ]
        : _queue;

    return Column(
      children: [
        Text(
          loc?.translate('live_preview') ?? 'Live preview',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
        const SizedBox(height: 4),
        Text(
          '${_layout.widthMm.toStringAsFixed(0)}×${_layout.heightMm.toStringAsFixed(0)} mm · ${_layout.dpi} dpi'
          '${_layout.sheetMode ? ' · A4 ×${fit.columns} · ${loc?.translate('labels_per_page') ?? 'Labels per page'}: ${fit.perPage} · ${loc?.translate('a4_pages') ?? 'Pages'}: $pages' : ''}'
          ' · ${loc?.translate('labels_to_print') ?? 'Labels to print'}: $_labelCount',
          style: TextStyle(fontSize: 12, color: LaniOcean.muted),
        ),
        const SizedBox(height: 8),
        LaniPanel(
          margin: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                loc?.translate('quick_a4_fill') ?? 'Fill A4 with one price',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _quickPriceCtrl,
                      keyboardType: TextInputType.text,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _fillA4WithPrice(),
                      decoration: InputDecoration(
                        isDense: true,
                        labelText: loc?.translate('quick_price') ?? 'Price',
                        hintText: loc?.translate('price_digits_hint') ?? '2500 or ٢٥٠٠',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _quickCopiesCtrl,
                      keyboardType: TextInputType.text,
                      decoration: InputDecoration(
                        isDense: true,
                        labelText: loc?.translate('copies') ?? 'Qty',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _presetChip('25×15', () {
                    _widthCtrl.text = '25';
                    _heightCtrl.text = '15';
                    setState(() {
                      _layout.widthMm = 25;
                      _layout.heightMm = 15;
                    });
                    _quickCopiesCtrl.clear();
                    _refreshQuickCopies();
                  }),
                  _presetChip('30×20', () {
                    _widthCtrl.text = '30';
                    _heightCtrl.text = '20';
                    setState(() {
                      _layout.widthMm = 30;
                      _layout.heightMm = 20;
                    });
                    _quickCopiesCtrl.clear();
                    _refreshQuickCopies();
                  }),
                  _presetChip('35×20', () {
                    _widthCtrl.text = '35';
                    _heightCtrl.text = '20';
                    setState(() {
                      _layout.widthMm = 35;
                      _layout.heightMm = 20;
                    });
                    _quickCopiesCtrl.clear();
                    _refreshQuickCopies();
                  }),
                ],
              ),
              const SizedBox(height: 8),
              _fieldToggle(loc?.translate('kurdish_digits') ?? 'Kurdish numbers', _layout.kurdishDigits, (v) {
                setState(() => _layout.kurdishDigits = v);
                _saveLayout();
              }),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton.icon(
                  onPressed: _fillA4WithPrice,
                  icon: const Icon(Icons.grid_on, size: 18),
                  label: Text(loc?.translate('fill_a4') ?? 'Fill A4'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: Center(
            child: Transform.scale(
              scale: _zoom,
              child: _layout.sheetMode
                  ? PriceLabelSheetPreview(
                      layout: _layout,
                      items: sheetItems,
                      maxWidth: 280,
                      maxHeight: 360,
                      companyLogoPath: Provider.of<SettingsProvider>(context, listen: false).logoPath,
                    )
                  : PriceLabelPreview(
                      layout: _layout,
                      item: item,
                      maxWidth: 320,
                      maxHeight: 260,
                      companyLogoPath: Provider.of<SettingsProvider>(context, listen: false).logoPath,
                    ),
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: '50%',
              onPressed: () => setState(() => _zoom = 0.5),
              icon: const Icon(Icons.zoom_out),
            ),
            Text('${(_zoom * 100).round()}%'),
            IconButton(
              tooltip: '200%',
              onPressed: () => setState(() => _zoom = (_zoom + 0.25).clamp(0.5, 2.0)),
              icon: const Icon(Icons.zoom_in),
            ),
            IconButton(
              onPressed: () => setState(() => _zoom = 1.0),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: _busy || _queue.isEmpty
                  ? null
                  : () {
                      // Phone (and non-Windows): PDF test. Windows: sticker test.
                      if (PosPlatform.supportsStickerPrinters) {
                        _printStickers(testOne: true);
                      } else {
                        _printPdf(testOne: true);
                      }
                    },
              icon: const Icon(Icons.science_outlined, size: 18),
              label: Text(loc?.translate('test_print') ?? 'Test print 1'),
            ),
            ElevatedButton.icon(
              onPressed: _busy || _queue.isEmpty ? null : _printPdf,
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
              label: Text(loc?.translate('print_pdf') ?? 'Print PDF'),
            ),
            if (PosPlatform.supportsStickerPrinters) // sticker printers = desktop
              FilledButton.icon(
                onPressed: _busy || _queue.isEmpty ? null : () => _printStickers(),
                icon: _busy
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.print, size: 18),
                label: Text(loc?.translate('print_stickers') ?? 'Print stickers'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildEditorPane(AppLocalizations? loc, SettingsProvider settings) {
    return ListView(
      children: [
        Text(
          loc?.translate('paper_design') ?? 'Paper & design',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _presetChip('39×24', () => _applyPreset(PriceLabelLayout.preset39x24())),
            _presetChip('50×30', () => _applyPreset(PriceLabelLayout.preset50x30())),
            _presetChip('60×40', () => _applyPreset(PriceLabelLayout.preset60x40())),
            _presetChip('70×50', () => _applyPreset(PriceLabelLayout.preset70x50())),
            _presetChip('A4', () => _applyPreset(PriceLabelLayout.sheetA4())),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _widthCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  isDense: true,
                  labelText: loc?.translate('label_width_mm') ?? 'Width mm',
                ),
                onChanged: (v) {
                  final n = PriceLabelDigits.parsePrice(v);
                  if (n != null && n > 5) {
                    setState(() => _layout.widthMm = n);
                    _saveLayout();
                  }
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _heightCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  isDense: true,
                  labelText: loc?.translate('label_height_mm') ?? 'Height mm',
                ),
                onChanged: (v) {
                  final n = PriceLabelDigits.parsePrice(v);
                  if (n != null && n > 5) {
                    setState(() => _layout.heightMm = n);
                    _saveLayout();
                  }
                },
              ),
            ),
          ],
        ),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(loc?.translate('sheet_mode') ?? 'A4 sheet mode'),
          value: _layout.sheetMode,
          onChanged: (v) {
            setState(() => _layout.sheetMode = v);
            _saveLayout();
          },
        ),
        if (_layout.sheetMode) ...[
          Row(
            children: [
              Expanded(
                child: Text('${loc?.translate('columns') ?? 'Columns'}: ${_layout.columns}'),
              ),
              IconButton(
                onPressed: () {
                  setState(() => _layout.columns = (_layout.columns - 1).clamp(1, 6));
                  _saveLayout();
                },
                icon: const Icon(Icons.remove),
              ),
              IconButton(
                onPressed: () {
                  setState(() => _layout.columns = (_layout.columns + 1).clamp(1, 6));
                  _saveLayout();
                },
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(loc?.translate('crop_marks') ?? 'Crop marks'),
            value: _layout.cropMarks,
            onChanged: (v) {
              setState(() => _layout.cropMarks = v);
              _saveLayout();
            },
          ),
          _fontSlider(loc?.translate('label_gap_mm') ?? 'Gap mm', _layout.gapMm, 0, 8, (v) {
            setState(() => _layout.gapMm = v);
            _saveLayout();
          }),
          _fontSlider(loc?.translate('page_margin_mm') ?? 'Page margin mm', _layout.pageMarginMm, 4, 20, (v) {
            setState(() => _layout.pageMarginMm = v);
            _saveLayout();
          }),
        ],
        _fontSlider(loc?.translate('label_dpi') ?? 'DPI', _layout.dpi.toDouble(), 150, 300, (v) {
          setState(() => _layout.dpi = v.round());
          _saveLayout();
        }),
        const Divider(),
        Text(loc?.translate('fields') ?? 'Fields', style: const TextStyle(fontWeight: FontWeight.w600)),
        _fieldToggle(loc?.translate('show_logo') ?? 'Logo', _layout.showLogo, (v) {
          setState(() {
            _layout.showLogo = v;
            if (v && !_layout.fieldOrder.contains('logo')) {
              _layout.fieldOrder = ['logo', ..._layout.fieldOrder];
            }
          });
          _saveLayout();
        }),
        if (_layout.showLogo) ...[
          Row(
            children: [
              if (_layout.resolvedLogoPath(settings.logoPath).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(
                      width: 40,
                      height: 40,
                      child: _layout.logoPath.isNotEmpty && File(_layout.logoPath).existsSync()
                          ? Image.file(File(_layout.logoPath), fit: BoxFit.contain)
                          : (settings.logoPath.startsWith('assets/')
                              ? Image.asset(settings.logoPath, fit: BoxFit.contain, package: 'lani_pos')
                              : (File(settings.logoPath).existsSync()
                                  ? Image.file(File(settings.logoPath), fit: BoxFit.contain)
                                  : const Icon(Icons.image_outlined))),
                    ),
                  ),
                ),
              Expanded(
                child: Text(
                  _layout.logoPath.isNotEmpty
                      ? (loc?.translate('custom_label_logo') ?? 'Custom label logo')
                      : (loc?.translate('using_company_logo') ?? 'Using company logo'),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              OutlinedButton.icon(
                onPressed: _pickLabelLogo,
                icon: const Icon(Icons.upload_file, size: 16),
                label: Text(loc?.translate('pick_logo') ?? 'Pick logo'),
              ),
              OutlinedButton(
                onPressed: _useCompanyLogo,
                child: Text(loc?.translate('use_company_logo') ?? 'Company logo'),
              ),
              if (_layout.logoPath.isNotEmpty)
                TextButton(
                  onPressed: _clearLabelLogo,
                  child: Text(loc?.translate('clear') ?? 'Clear'),
                ),
            ],
          ),
          _fontSlider(loc?.translate('logo_size') ?? 'Logo mm', _layout.logoHeightMm, 3, 18, (v) {
            setState(() => _layout.logoHeightMm = v);
            _saveLayout();
          }),
          _fieldToggle(loc?.translate('logo_free_move') ?? 'Move logo with sliders', _layout.logoFreeMove, (v) {
            setState(() {
              _layout.logoFreeMove = v;
              if (v) {
                _layout.logoXMm = ((_layout.widthMm - _layout.marginMm * 2 - _layout.logoWidthMm) / 2)
                    .clamp(0.0, _layout.widthMm);
                _layout.logoYMm = 0.6;
              }
            });
            _saveLayout();
          }),
          if (_layout.logoFreeMove) ...[
            _fontSlider(
              loc?.translate('logo_x') ?? 'Logo X',
              _layout.clampedLogoXMm(),
              0,
              (_layout.widthMm - _layout.marginMm * 2 - _layout.logoWidthMm).clamp(1.0, _layout.widthMm),
              (v) {
                setState(() => _layout.logoXMm = v);
                _saveLayout();
              },
            ),
            _fontSlider(
              loc?.translate('logo_y') ?? 'Logo Y',
              _layout.clampedLogoYMm(),
              0,
              (_layout.heightMm - _layout.marginMm * 2 - _layout.logoHeightMm).clamp(1.0, _layout.heightMm),
              (v) {
                setState(() => _layout.logoYMm = v);
                _saveLayout();
              },
            ),
          ],
        ],
        _fieldToggle(loc?.translate('show_shop_name') ?? 'Shop name', _layout.showShopName, (v) {
          setState(() => _layout.showShopName = v);
          _saveLayout();
        }),
        if (_layout.showShopName) ...[
          TextField(
            controller: _shopCtrl,
            decoration: InputDecoration(
              isDense: true,
              labelText: loc?.translate('shop_name') ?? 'Shop name',
            ),
            onChanged: (v) {
              setState(() => _layout.shopName = v);
              _saveLayout();
            },
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () {
                final name = settings.businessName;
                setState(() {
                  _layout.shopName = name;
                  _shopCtrl.text = name;
                });
                _saveLayout();
              },
              child: Text(loc?.translate('use_settings_shop') ?? 'Shop name from Settings'),
            ),
          ),
        ],
        _fieldToggle(loc?.translate('show_product_name') ?? 'Product name', _layout.showProductName, (v) {
          setState(() => _layout.showProductName = v);
          _saveLayout();
        }),
        _fieldToggle(loc?.translate('show_category') ?? 'Category', _layout.showCategory, (v) {
          setState(() => _layout.showCategory = v);
          _saveLayout();
        }),
        _fieldToggle(loc?.translate('show_size') ?? 'Size', _layout.showSize, (v) {
          setState(() => _layout.showSize = v);
          _saveLayout();
        }),
        _fieldToggle(loc?.translate('show_barcode') ?? 'Barcode', _layout.showBarcode, (v) {
          setState(() => _layout.showBarcode = v);
          _saveLayout();
        }),
        _fieldToggle(loc?.translate('use_qr') ?? 'QR code instead of barcode', _layout.useQr, (v) {
          setState(() => _layout.useQr = v);
          _saveLayout();
        }),
        _fieldToggle(loc?.translate('show_barcode_digits') ?? 'Barcode digits', _layout.showBarcodeDigits, (v) {
          setState(() => _layout.showBarcodeDigits = v);
          _saveLayout();
        }),
        _fieldToggle(loc?.translate('show_price') ?? 'Price', _layout.showPrice, (v) {
          setState(() => _layout.showPrice = v);
          _saveLayout();
        }),
        _fieldToggle(loc?.translate('kurdish_digits') ?? 'Kurdish numbers', _layout.kurdishDigits, (v) {
          setState(() => _layout.kurdishDigits = v);
          _saveLayout();
        }),
        _fieldToggle(loc?.translate('show_currency') ?? 'Currency suffix', _layout.showCurrency, (v) {
          setState(() => _layout.showCurrency = v);
          _saveLayout();
        }),
        if (_layout.showCurrency)
          TextField(
            controller: _currencyCtrl,
            decoration: InputDecoration(
              isDense: true,
              labelText: loc?.translate('currency_suffix') ?? 'Currency suffix',
            ),
            onChanged: (v) {
              setState(() => _layout.currencySuffix = v.trim().isEmpty ? 'IQD' : v.trim());
              _saveLayout();
            },
          ),
        _fieldToggle(loc?.translate('show_wholesale') ?? 'Wholesale (unit × pcs)', _layout.showWholesale, (v) {
          setState(() => _layout.showWholesale = v);
          _saveLayout();
        }),
        _fieldToggle(loc?.translate('show_wholesaler') ?? 'Wholesaler price', _layout.showWholesaler, (v) {
          setState(() => _layout.showWholesaler = v);
          _saveLayout();
        }),
        _fieldToggle(loc?.translate('show_stock') ?? 'Stock', _layout.showStock, (v) {
          setState(() => _layout.showStock = v);
          _saveLayout();
        }),
        _fieldToggle(loc?.translate('bold_price') ?? 'Bold price', _layout.boldPrice, (v) {
          setState(() => _layout.boldPrice = v);
          _saveLayout();
        }),
        _fieldToggle(loc?.translate('bold_name') ?? 'Bold product name', _layout.boldName, (v) {
          setState(() => _layout.boldName = v);
          _saveLayout();
        }),
        _fieldToggle(loc?.translate('bold_shop') ?? 'Bold shop name', _layout.boldShop, (v) {
          setState(() => _layout.boldShop = v);
          _saveLayout();
        }),
        _fieldToggle(loc?.translate('price_centered') ?? 'Center the price', _layout.priceCentered, (v) {
          setState(() => _layout.priceCentered = v);
          _saveLayout();
        }),
        _fieldToggle(loc?.translate('show_border') ?? 'Label border', _layout.showBorder, (v) {
          setState(() => _layout.showBorder = v);
          _saveLayout();
        }),
        const Divider(),
        Text(loc?.translate('field_order') ?? 'Field order', style: const TextStyle(fontWeight: FontWeight.w600)),
        ..._fieldOrderEditor(loc),
        const Divider(),
        Text(loc?.translate('typography') ?? 'Typography', style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Text(loc?.translate('label_font') ?? 'Font', style: const TextStyle(fontSize: 12)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final entry in KurdishPrintingHelper.reportFonts.entries)
              LaniFilterChip(
                label: entry.value,
                selected: KurdishPrintingHelper.resolveFontKey(_layout.labelFont) == entry.key,
                onSelected: (_) {
                  setState(() => _layout.labelFont = entry.key);
                  _saveLayout();
                },
              ),
          ],
        ),
        const SizedBox(height: 8),
        _fontSlider(loc?.translate('shop_font') ?? 'Shop', _layout.shopFontPt, 5, 14, (v) {
          setState(() => _layout.shopFontPt = v);
          _saveLayout();
        }),
        _fontSlider(loc?.translate('name_font') ?? 'Name', _layout.nameFontPt, 6, 16, (v) {
          setState(() => _layout.nameFontPt = v);
          _saveLayout();
        }),
        _fontSlider(loc?.translate('price_font') ?? 'Price', _layout.priceFontPt, 8, 28, (v) {
          setState(() => _layout.priceFontPt = v);
          _saveLayout();
        }),
        _fontSlider(loc?.translate('digits_font') ?? 'Digits', _layout.digitsFontPt, 5, 14, (v) {
          setState(() => _layout.digitsFontPt = v);
          _saveLayout();
        }),
        const Divider(),
        if (PosPlatform.supportsStickerPrinters) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(loc?.translate('selected_printer') ?? 'Printer'),
            subtitle: Text(settings.selectedPrinterName?.isNotEmpty == true
                ? settings.selectedPrinterName!
                : (loc?.translate('select_printer') ?? 'Select')),
            trailing: const Icon(Icons.print_outlined),
            onTap: _pickPrinter,
          ),
          const Divider(),
        ],
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _saveTemplateDialog,
              icon: const Icon(Icons.save_outlined, size: 18),
              label: Text(loc?.translate('save_template') ?? 'Save template'),
            ),
            OutlinedButton.icon(
              onPressed: _loadTemplatePicker,
              icon: const Icon(Icons.folder_open, size: 18),
              label: Text(loc?.translate('load_template') ?? 'Load'),
            ),
            OutlinedButton.icon(
              onPressed: _templates.isEmpty ? null : _deleteTemplatePicker,
              icon: const Icon(Icons.delete_outline, size: 18),
              label: Text(loc?.translate('delete_template') ?? 'Delete template'),
            ),
          ],
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  List<Widget> _fieldOrderEditor(AppLocalizations? loc) {
    final order = _layout.resolvedFieldOrder();
    String labelFor(String key) {
      switch (key) {
        case 'logo':
          return loc?.translate('show_logo') ?? 'Logo';
        case 'shop':
          return loc?.translate('show_shop_name') ?? 'Shop name';
        case 'name':
          return loc?.translate('show_product_name') ?? 'Product name';
        case 'category':
          return loc?.translate('show_category') ?? 'Category';
        case 'size':
          return loc?.translate('show_size') ?? 'Size';
        case 'barcode':
          return loc?.translate('show_barcode') ?? 'Barcode';
        case 'price':
          return loc?.translate('show_price') ?? 'Price';
        case 'wholesale':
          return loc?.translate('show_wholesale') ?? 'Wholesale';
        case 'wholesaler':
          return loc?.translate('show_wholesaler') ?? 'Wholesaler price';
        case 'stock':
          return loc?.translate('show_stock') ?? 'Stock';
        default:
          return key;
      }
    }

    return [
      for (var i = 0; i < order.length; i++)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(labelFor(order[i]), style: const TextStyle(fontSize: 13)),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_upward, size: 18),
                onPressed: i == 0
                    ? null
                    : () {
                        final next = List<String>.from(order);
                        final tmp = next[i - 1];
                        next[i - 1] = next[i];
                        next[i] = tmp;
                        setState(() => _layout.fieldOrder = next);
                        _saveLayout();
                      },
              ),
              IconButton(
                icon: const Icon(Icons.arrow_downward, size: 18),
                onPressed: i == order.length - 1
                    ? null
                    : () {
                        final next = List<String>.from(order);
                        final tmp = next[i + 1];
                        next[i + 1] = next[i];
                        next[i] = tmp;
                        setState(() => _layout.fieldOrder = next);
                        _saveLayout();
                      },
              ),
            ],
          ),
        ),
    ];
  }

  Future<void> _deleteTemplatePicker() async {
    final loc = AppLocalizations.of(context);
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(loc?.translate('delete_template') ?? 'Delete template'),
        children: _templates.keys
            .map((k) => SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, k),
                  child: Text(k),
                ))
            .toList(),
      ),
    );
    if (picked == null) return;
    setState(() => _templates.remove(picked));
    await _saveTemplates();
  }

  Widget _presetChip(String label, VoidCallback onTap) {
    return ActionChip(label: Text(label), onPressed: onTap);
  }

  Widget _fieldToggle(String title, bool value, ValueChanged<bool> onChanged) {
    return SwitchListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(title, style: const TextStyle(fontSize: 13)),
      value: value,
      onChanged: onChanged,
    );
  }

  Widget _fontSlider(String label, double value, double min, double max, ValueChanged<double> onChanged) {
    return Row(
      children: [
        SizedBox(width: 56, child: Text(label, style: const TextStyle(fontSize: 12))),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: ((max - min) * 2).round(),
            label: value.toStringAsFixed(0),
            onChanged: onChanged,
          ),
        ),
        Text(value.toStringAsFixed(0), style: const TextStyle(fontSize: 12)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final products = Provider.of<ProductProvider>(context);
    final settings = Provider.of<SettingsProvider>(context);
    final wide = MediaQuery.sizeOf(context).width >= 980;

    if (!_loaded) {
      return Scaffold(
        appBar: widget.embedded
            ? null
            : AppBar(
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: LaniPos.onPrimary,
                title: Text(loc?.translate('price_label_printing') ?? 'Price Label Studio'),
              ),
        body: const PosRowSkeleton(),
      );
    }

    final body = Padding(
      padding: const EdgeInsets.all(12),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 3, child: _buildQueuePane(loc, products)),
                const SizedBox(width: 12),
                Expanded(flex: 4, child: _buildPreviewPane(loc)),
                const SizedBox(width: 12),
                Expanded(flex: 3, child: _buildEditorPane(loc, settings)),
              ],
            )
          : ListView(
              children: [
                SizedBox(height: 280, child: _buildQueuePane(loc, products)),
                const Divider(height: 24),
                SizedBox(height: 360, child: _buildPreviewPane(loc)),
                const Divider(height: 24),
                _buildEditorPane(loc, settings),
              ],
            ),
    );

    return Scaffold(
      appBar: widget.embedded
          ? null
          : AppBar(
              backgroundColor: Theme.of(context).colorScheme.primary,
              foregroundColor: LaniPos.onPrimary,
              title: Text(loc?.translate('price_label_printing') ?? 'Price Label Studio'),
              actions: [
                if (PosPlatform.supportsStickerPrinters)
                  IconButton(
                    tooltip: loc?.translate('select_printer') ?? 'Printer',
                    icon: const Icon(Icons.print_outlined),
                    onPressed: _pickPrinter,
                  ),
              ],
            ),
      body: LaniFadeRise(child: body),
    );
  }
}
