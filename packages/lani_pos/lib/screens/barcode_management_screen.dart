import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';
import 'package:provider/provider.dart';
import 'package:flutter/services.dart';
import 'package:kurdish_pdf/pdf.dart';
import 'package:kurdish_pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:barcode/barcode.dart';
// ignore_for_file: use_build_context_synchronously

import '../providers/product_provider.dart';
import '../models/product.dart';
import '../providers/settings_provider.dart';
import '../providers/invoice_provider.dart';
import '../helpers/windows_printer_helper.dart';
import '../helpers/app_localizations.dart';
import '../helpers/responsive.dart';
import '../helpers/platform_capabilities.dart';
import '../helpers/kurdish_printing_helper.dart';

class BarcodeManagementScreen extends StatefulWidget {
  static const routeName = '/barcode-management';
  final bool embedded;
  const BarcodeManagementScreen({super.key, this.embedded = false});

  @override
  State<BarcodeManagementScreen> createState() => _BarcodeManagementScreenState();
}

class _BarcodeManagementScreenState extends State<BarcodeManagementScreen> {
  final TextEditingController _barcodeController = TextEditingController();
  final TextEditingController _copiesController = TextEditingController(text: '1');
  final TextEditingController _searchController = TextEditingController();
  bool _printingNow = false;
  Product? _selectedProduct;
  final Map<String, int> _batchSelection = {}; // barcode -> copies
  bool _printing = false;
  String _searchQuery = '';
  final Map<String, TextEditingController> _copiesControllers = {};
  // No RepaintBoundary preview key needed for price-only TSPL printing

  @override
  void dispose() {
  _barcodeController.dispose();
  _copiesController.dispose();
  _searchController.dispose();
    super.dispose();
  }

  // Price-only printing flow: preview capture and raster helpers removed

  Future<void> _onFindProduct() async {
    final prov = Provider.of<ProductProvider>(context, listen: false);
    final raw = _barcodeController.text.trim();
    if (raw.isEmpty) return;

    // Normalize input: trim and use exact lookup first
    final code = raw;
    Product? p = prov.findByBarcode(code);

    if (p == null) {
      // Fallback: try case-insensitive 'contains' on barcode, then on name
      final lower = code.toLowerCase();
      try {
        p = prov.items.firstWhere((prod) => prod.barcode.toLowerCase().contains(lower));
      } catch (_) {
        try {
          p = prov.items.firstWhere((prod) => prod.name.toLowerCase().contains(lower));
        } catch (_) {
          p = null;
        }
      }
    }

    if (p != null) {
      // Ensure the exact barcode value is used for printing and preview
      _barcodeController.text = p.barcode;
    }
    setState(() => _selectedProduct = p);
  }

  void _toggleBatchSelection(Product p) {
    setState(() {
      if (_batchSelection.containsKey(p.barcode)) {
        _batchSelection.remove(p.barcode);
        // dispose per-item controller
        final c = _copiesControllers.remove(p.barcode);
        c?.dispose();
      } else {
        _batchSelection[p.barcode] = 1;
        final c = TextEditingController(text: '1');
        c.addListener(() {
          final v = int.tryParse(c.text.trim()) ?? 0;
          setState(() {
            if (v <= 0) {
              _batchSelection.remove(p.barcode);
              final removed = _copiesControllers.remove(p.barcode);
              removed?.dispose();
            } else {
              _batchSelection[p.barcode] = v;
            }
          });
        });
        _copiesControllers[p.barcode] = c;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final prov = Provider.of<ProductProvider>(context);
    final settings = Provider.of<SettingsProvider>(context);

    return Scaffold(
      appBar: widget.embedded
          ? null
          : AppBar(
              backgroundColor: Theme.of(context).colorScheme.primary,
              foregroundColor: LaniPos.onPrimary,
              title: Text(loc?.translate('barcode_printing') ?? 'Barcode Printing'),
              actions: [
                IconButton(
                  tooltip: loc?.translate('generate_sequence') ?? 'Generate sequence',
                  icon: const Icon(Icons.format_list_numbered),
                  onPressed: _showGenerateSequenceWindow,
                ),
              ],
            ),
      body: LaniFadeRise(
        child: Stack(children: [
        Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          children: [
            if (widget.embedded)
              Align(
                alignment: Alignment.centerRight,
                child: IconButton(
                  tooltip: loc?.translate('generate_sequence') ?? 'Generate sequence',
                  icon: const Icon(Icons.format_list_numbered),
                  onPressed: _showGenerateSequenceWindow,
                ),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: MediaQuery.sizeOf(context).width > 500
                      ? 280
                      : MediaQuery.sizeOf(context).width - 40,
                  child: LaniTextField(
                    controller: _barcodeController,
                    label: loc?.translate('barcode') ?? 'Barcode',
                    hint: loc?.translate('enter_barcode') ?? 'Enter barcode...',
                    onSubmitted: (_) async {
                      await _onFindProduct();
                    },
                  ),
                ),
                SizedBox(
                  width: 70,
                  child: LaniTextField(
                    controller: _copiesController,
                    keyboardType: TextInputType.number,
                    label: loc?.translate('copies') ?? 'Copies',
                  ),
                ),
                LaniPrimaryButton(
                  expand: false,
                  label: loc?.translate('search') ?? 'Search',
                  onPress: _onFindProduct,
                ),
                if (PosPlatform.supportsStickerPrinters)
                  LaniPrimaryButton(
                    expand: false,
                    label: loc?.translate('print') ?? 'Print',
                    onPress: _printingNow
                        ? null
                        : () async {
                            final code = _barcodeController.text.trim();
                            if (code.isEmpty) return;
                            final copies = int.tryParse(_copiesController.text.trim()) ?? 1;
                            await _printNow(code, copies);
                          },
                  ),
                // PDF works on phone and Windows (system print / preview).
                if (PosPlatform.supportsPdfPrint)
                  LaniPrimaryButton(
                    key: const Key('barcode_print_pdf_button'),
                    expand: false,
                    label: loc?.translate('print_pdf') ?? 'PDF',
                    onPress: _printingNow
                        ? null
                        : () async {
                            final code = _barcodeController.text.trim();
                            if (code.isEmpty) return;
                            final copies = int.tryParse(_copiesController.text.trim()) ?? 1;
                            await _printOrSharePdf(singleCode: code, singleCopies: copies);
                          },
                  ),
              ],
            ),

            const SizedBox(height: 12),

            if (_selectedProduct != null)
              ListTile(
                title: Text(_selectedProduct!.name),
              ),

            const SizedBox(height: 12),

            if (PosPlatform.supportsStickerPrinters)
            Row(children: [
              const Spacer(),
              Text(loc?.translate('selected_printer') ?? 'Printer:'),
              const SizedBox(width: 8),
              LaniPrimaryButton(
                expand: false,
                label: settings.selectedPrinterName?.isNotEmpty == true
                    ? settings.selectedPrinterName!
                    : (loc?.translate('select_printer') ?? 'Select'),
                onPress: () async {
                  final currentLoc = loc;
                  final printers = await WindowsPrinterHelper.listPrinters();
                  if (!mounted) return;
                  final picked = await showDialog<String>(
                    context: context,
                    builder: (ctx) => SimpleDialog(
                      title: Text(currentLoc?.translate('select_printer') ?? 'Select printer'),
                      children: printers.map((p) => SimpleDialogOption(onPressed: () => Navigator.of(ctx).pop(p), child: Text(p))).toList(),
                    ),
                  );
                  if (picked != null) {
                    settings.setSelectedPrinterName(picked);
                  }
                },
              ),
            ]),

            if (PosPlatform.supportsStickerPrinters) const SizedBox(height: 8),

            // Live search filter for product list (by name or barcode)
            LaniTextField(
              controller: _searchController,
              prefix: const Icon(Icons.search),
              label: loc?.translate('search_product') ?? 'Search products',
              hint: loc?.translate('search_for_product') ?? 'Type name or barcode',
              suffix: _searchQuery.isNotEmpty
                  ? IconButton(icon: const Icon(Icons.clear), onPressed: () { setState(() { _searchQuery = ''; _searchController.clear(); }); })
                  : null,
              onChanged: (v) => setState(() => _searchQuery = v.trim().toLowerCase()),
            ),

            const SizedBox(height: 8),

            SizedBox(
              height: 160,
              child: Builder(builder: (ctx) {
                final filtered = prov.items.where((p) {
                  if (_searchQuery.isEmpty) return true;
                  final name = p.name.toLowerCase();
                  final barcode = p.barcode.toLowerCase();
                  return name.contains(_searchQuery) || barcode.contains(_searchQuery);
                }).toList();

                return ListView.builder(
                  itemCount: filtered.length,
                  itemBuilder: (c, i) {
                    final p = filtered[i];
                    final selected = _batchSelection.containsKey(p.barcode);
                  return ListTile(
                    leading: Checkbox(value: selected, onChanged: (_) => _toggleBatchSelection(p)),
                    title: Text(p.name),
                    subtitle: Text(p.barcode),
                    trailing: selected
                        ? Row(mainAxisSize: MainAxisSize.min, children: [
                            IconButton(
                              icon: const Icon(Icons.remove),
                              onPressed: () {
                                final ctrl = _copiesControllers[p.barcode];
                                if (ctrl == null) return;
                                final cur = int.tryParse(ctrl.text) ?? 1;
                                final next = (cur - 1).clamp(0, 9999);
                                ctrl.text = next.toString();
                              },
                            ),
                            SizedBox(
                              width: 64,
                              child: LaniTextField(
                                controller: _copiesControllers[p.barcode],
                                keyboardType: TextInputType.number,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.add),
                              onPressed: () {
                                final ctrl = _copiesControllers[p.barcode];
                                if (ctrl == null) return;
                                final cur = int.tryParse(ctrl.text) ?? 0;
                                ctrl.text = (cur + 1).toString();
                              },
                            ),
                          ])
                        : null,
                    onTap: () => _toggleBatchSelection(p),
                  );
                },
                );
              }),
            ),

            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                // Single-item image print removed; using batch print as primary 'Print' action

                const SizedBox(width: 8),

                const SizedBox(width: 8),

                const SizedBox(width: 8),
              ],
            )
          ],
        ),
        ),
        // Stickers (desktop) + PDF (phone and Windows).
        if (_batchSelection.isNotEmpty)
        Positioned(
          bottom: 16,
          right: 16,
          child: Builder(builder: (ctx) {
            Widget batchBtn({
              required IconData icon,
              required String label,
              required Future<void> Function() onPressed,
            }) {
              return ElevatedButton.icon(
                onPressed: _printing ? null : onPressed,
                icon: Icon(icon),
                label: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4.0, horizontal: 6.0),
                  child: Text(
                    label,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  minimumSize: const Size(150, 56),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 6,
                ),
              );
            }

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (PosPlatform.supportsStickerPrinters) ...[
                  batchBtn(
                    icon: Icons.print,
                    label: loc?.translate('print') ?? 'Print',
                    onPressed: () => _batchPrintStickers(ctx, prov),
                  ),
                  const SizedBox(height: 8),
                ],
                if (PosPlatform.supportsPdfPrint)
                  batchBtn(
                    icon: Icons.picture_as_pdf_outlined,
                    label: loc?.translate('print_pdf') ?? 'PDF',
                    onPressed: () => _printOrSharePdf(),
                  ),
              ],
            );
          }),
        ),
      ]),
      ),
    );
  }

  Future<void> _batchPrintStickers(BuildContext ctx, ProductProvider prov) async {
    setState(() => _printing = true);
    try {
      final currentLoc = AppLocalizations.of(context);
      final settingsSnapshot = Provider.of<SettingsProvider>(context, listen: false);
      final messenger = ScaffoldMessenger.of(context);
      final printer = settingsSnapshot.selectedPrinterName;
      if (!mounted) return;
      if (printer == null || printer.isEmpty) {
        messenger.showSnackBar(SnackBar(
            content: Text(currentLoc?.translate('select_printer') ?? 'Please select a printer in Settings')));
        return;
      }
      final items = <Map<String, dynamic>>[];
      _batchSelection.forEach((barcode, copies) {
        final prod = prov.findByBarcode(barcode);
        String priceText = '-';
        if (prod != null) {
          final invoiceProv = Provider.of<InvoiceProvider>(context, listen: false);
          final sp = invoiceProv.getLatestSellPrice(prod.id);
          if (sp != null) {
            priceText = sp.toStringAsFixed(sp.truncateToDouble() == sp ? 0 : 2);
          }
        }
        items.add({'barcode': barcode, 'price': priceText, 'copies': copies});
      });

      PrintResult? batchResult;
      for (final it in items) {
        final code = it['barcode']?.toString() ?? '';
        final priceText = it['price']?.toString() ?? '-';
        final copies = it['copies'] as int? ?? 1;
        final bytes = WindowsPrinterHelper.generateTsplLabel(code,
            name: priceText.replaceAll(RegExp(r'[^\x00-\x7F]'), '?'),
            widthMm: 39.0,
            heightMm: 24.0,
            copies: copies,
            dpi: 203);
        final r = await WindowsPrinterHelper.printRawBytesWithLogs(printer, bytes);
        batchResult = r;
        await Future.delayed(const Duration(milliseconds: 120));
      }

      if (!mounted) return;
      for (final k in _copiesControllers.keys.toList()) {
        _copiesControllers[k]?.dispose();
      }
      _copiesControllers.clear();
      final copiedCount = _batchSelection.values.fold<int>(0, (s, v) => s + v);
      _batchSelection.clear();

      final okLabel = currentLoc?.translate('ok') ?? 'OK';
      final title = (batchResult?.success ?? true)
          ? (currentLoc?.translate('printed') ?? 'Printed')
          : (currentLoc?.translate('print_failed') ?? 'Print failed');
      final copiesLabel = currentLoc?.translate('copies') ?? 'Copies';
      final printerLabel = currentLoc?.translate('selected_printer') ?? 'Printer';
      final printerName = settingsSnapshot.selectedPrinterName ?? '';

      showDialog(
        context: ctx,
        builder: (dctx) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$copiesLabel: $copiedCount'),
            const SizedBox(height: 6),
            Text('$printerLabel: $printerName'),
            const SizedBox(height: 12),
            if (batchResult != null) ...[
              Text('TSPL method: ${batchResult.method}'),
              const SizedBox(height: 8),
              Text('TSPL stdout:'),
              Text(batchResult.stdoutText.isEmpty ? '(empty)' : batchResult.stdoutText),
              const SizedBox(height: 8),
              Text('TSPL stderr:'),
              Text(batchResult.stderrText.isEmpty ? '(empty)' : batchResult.stderrText),
            ],
          ])),
          actions: [TextButton(onPressed: () => Navigator.of(dctx).pop(), child: Text(okLabel))],
        ),
      );
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  /// Phone + any device without sticker printers: system PDF preview / share.
  Future<void> _printOrSharePdf({String? singleCode, int singleCopies = 1}) async {
    setState(() {
      _printingNow = true;
      _printing = true;
    });
    try {
      final prov = Provider.of<ProductProvider>(context, listen: false);
      final invoiceProv = Provider.of<InvoiceProvider>(context, listen: false);
      final entries = <MapEntry<String, int>>[];
      if (singleCode != null && singleCode.isNotEmpty) {
        entries.add(MapEntry(singleCode, singleCopies.clamp(1, 99)));
      } else {
        _batchSelection.forEach((code, copies) {
          entries.add(MapEntry(code, copies.clamp(1, 99)));
        });
      }
      if (entries.isEmpty) return;

      await KurdishPrintingHelper.initialize();
      final font = KurdishPrintingHelper.kurdishFont;
      final bc = Barcode.code128();
      final doc = pw.Document();
      for (final e in entries) {
        final prod = prov.findByBarcode(e.key);
        final name = prod?.name ?? e.key;
        final nameRtl = KurdishPrintingHelper.isKurdishText(name) ||
            RegExp(r'[\u0600-\u06FF]').hasMatch(name);
        double? sp;
        if (prod != null) sp = invoiceProv.getLatestSellPrice(prod.id);
        final price = sp == null
            ? ''
            : sp.toStringAsFixed(sp.truncateToDouble() == sp ? 0 : 2);
        for (var i = 0; i < e.value; i++) {
          doc.addPage(
            pw.Page(
              pageFormat: const PdfPageFormat(39 * PdfPageFormat.mm, 24 * PdfPageFormat.mm),
              margin: const pw.EdgeInsets.all(2 * PdfPageFormat.mm),
              theme: KurdishPrintingHelper.pdfTheme(),
              textDirection: nameRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
              build: (_) => pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.Text(name,
                      maxLines: 1,
                      style: pw.TextStyle(font: font, fontSize: 7),
                      textAlign: pw.TextAlign.center,
                      textDirection: nameRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr),
                  if (price.isNotEmpty)
                    pw.Text(price, style: pw.TextStyle(font: font, fontSize: 9, fontWeight: pw.FontWeight.bold)),
                  pw.SizedBox(height: 2),
                  pw.BarcodeWidget(
                    barcode: bc,
                    data: e.key,
                    width: 32 * PdfPageFormat.mm,
                    height: 10 * PdfPageFormat.mm,
                    drawText: true,
                    textStyle: pw.TextStyle(font: font, fontSize: 6),
                  ),
                ],
              ),
            ),
          );
        }
      }
      await Printing.layoutPdf(
        name: 'lani_pos_barcodes.pdf',
        onLayout: (_) async => doc.save(),
      );
      if (mounted && singleCode == null) {
        for (final k in _copiesControllers.keys.toList()) {
          _copiesControllers[k]?.dispose();
        }
        _copiesControllers.clear();
        _batchSelection.clear();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  '${AppLocalizations.of(context)?.translate('print_failed') ?? 'Print failed'}: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _printingNow = false;
          _printing = false;
        });
      }
    }
  }

  void _showGenerateSequenceWindow() {
    final prefixController = TextEditingController(text: 'LANI-');
    final paddingController = TextEditingController(text: '4');
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final suggestedStart = (settings.lastGeneratedBarcodeSequenceEnd ?? 0) + 1;
    final startController = TextEditingController(text: suggestedStart.toString());
    final endController = TextEditingController(text: '10');

    List<String> generated = [];

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, dialogSetState) => AlertDialog(
          title: Text(AppLocalizations.of(context)?.translate('generate_sequence') ?? 'Generate Sequence'),
          content: SizedBox(
            width: AppResponsive.dialogWidth(context),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(child: TextFormField(controller: prefixController, decoration: InputDecoration(labelText: AppLocalizations.of(context)?.translate('prefix') ?? 'Prefix'))),
                    const SizedBox(width: 8),
                    Expanded(child: TextFormField(controller: paddingController, decoration: InputDecoration(labelText: AppLocalizations.of(context)?.translate('padding') ?? 'Padding'), keyboardType: TextInputType.number)),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: TextFormField(controller: startController, decoration: InputDecoration(labelText: AppLocalizations.of(context)?.translate('start') ?? 'Start'), keyboardType: TextInputType.number)),
                    const SizedBox(width: 8),
                    Expanded(child: TextFormField(controller: endController, decoration: InputDecoration(labelText: AppLocalizations.of(context)?.translate('end') ?? 'End'), keyboardType: TextInputType.number)),
                  ],
                ),
                const SizedBox(height: 8),
                // Reset Start button clears persisted last end and sets Start to 1
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () {
                      final settingsLocal = Provider.of<SettingsProvider>(context, listen: false);
                      settingsLocal.lastGeneratedBarcodeSequenceEnd = null;
                      startController.text = '1';
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)?.translate('start_reset') ?? 'Start reset to 1')));
                    },
                    child: Text(AppLocalizations.of(context)?.translate('reset_start') ?? 'Reset Start'),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: LaniPrimaryButton(
                    label: AppLocalizations.of(context)?.translate('generate_and_add') ?? 'Generate & Preview',
                    onPress: () {
                      final prefix = prefixController.text;
                      final padding = int.tryParse(paddingController.text) ?? 4;
                      final start = int.tryParse(startController.text) ?? 1;
                      final end = int.tryParse(endController.text) ?? 10;
                      if (start > end) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)?.translate('start_must_be_less') ?? "'Start' must be less than or equal to 'End'."), backgroundColor: LaniOcean.danger));
                        return;
                      }
                      final lines = [for (int i = start; i <= end; i++) '$prefix${i.toString().padLeft(padding, '0')}'];
                      if (ctx.mounted) dialogSetState(() => generated = lines);
                    },
                  ),
                ),
                const SizedBox(height: 12),
                if (generated.isNotEmpty)
                  SizedBox(
                    height: 160,
                    child: SingleChildScrollView(
                      child: SelectableText(generated.join('\n')),
                    ),
                  ),
              ],
            ),
          ),
            actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(AppLocalizations.of(context)?.translate('cancel') ?? 'Cancel')),
            TextButton(
              onPressed: generated.isEmpty
                  ? null
                  : () async {
                      // Copy all generated to clipboard so the user can paste into batch screen
                      await Clipboard.setData(ClipboardData(text: generated.join('\n')));
                      // persist last end
                      final end = int.tryParse(endController.text) ?? (generated.isNotEmpty ? generated.length : null);
                      if (end != null) settings.lastGeneratedBarcodeSequenceEnd = end;
                      Navigator.of(ctx).pop();
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)?.translate('copied_to_clipboard') ?? 'Generated codes copied to clipboard')));
                    },
              child: Text(AppLocalizations.of(context)?.translate('copy_all') ?? 'Copy All'),
            ),
            TextButton(
              onPressed: generated.isEmpty
                  ? null
                  : () {
                      // Apply first generated code to the barcode input for quick scanning/printing
                      _barcodeController.text = generated.first;
                      Navigator.of(ctx).pop();
                    },
              child: Text(AppLocalizations.of(context)?.translate('apply_first') ?? 'Use First'),
            ),
            TextButton(
              onPressed: generated.isEmpty
                  ? null
                  : () async {
                      // Close the dialog first, then print all generated codes using per-item TSPL flow
                      Navigator.of(ctx).pop();

                      final loc = AppLocalizations.of(context);
                      final settings = Provider.of<SettingsProvider>(context, listen: false);
                      final prodProv = Provider.of<ProductProvider>(context, listen: false);
                      final invoiceProv = Provider.of<InvoiceProvider>(context, listen: false);
                      final messenger = ScaffoldMessenger.of(context);
                      final printer = settings.selectedPrinterName;
                      if (printer == null || printer.isEmpty) {
                        messenger.showSnackBar(SnackBar(content: Text(loc?.translate('select_printer') ?? 'Please select a printer in Settings')));
                        return;
                      }

                      // persist last end before printing
                      final end = int.tryParse(endController.text) ?? (generated.isNotEmpty ? generated.length : null);
                      if (end != null) settings.lastGeneratedBarcodeSequenceEnd = end;
                      // perform printing
                      setState(() => _printing = true);
                      PrintResult? lastResult;
                      try {
                        for (final codeRaw in generated) {
                          final code = codeRaw.trim();
                          if (code.isEmpty) continue;

                          final prod = prodProv.findByBarcode(code);
                          double? spv;
                          if (prod != null) spv = invoiceProv.getLatestSellPrice(prod.id);
                          String priceText = '-';
                          if (spv != null) priceText = spv.toStringAsFixed(spv.truncateToDouble() == spv ? 0 : 2);

                          final bytes = WindowsPrinterHelper.generateTsplLabel(code, name: priceText, widthMm: 39.0, heightMm: 24.0, copies: 1, dpi: 203);
                          final primary = await WindowsPrinterHelper.printRawBytesWithLogs(printer, bytes);
                          lastResult = primary;
                          if (!primary.success) {
                            final sanitized = WindowsPrinterHelper.generateTsplLabel(code, name: priceText.replaceAll(RegExp(r'[^\\x00-\\x7F]'), '?'), widthMm: 39.0, heightMm: 24.0, copies: 1, dpi: 203);
                            final fb = await WindowsPrinterHelper.printRawBytesWithLogs(printer, sanitized);
                            lastResult = fb;
                          }
                          await Future.delayed(const Duration(milliseconds: 120));
                        }
                      } finally {
                        if (mounted) setState(() => _printing = false);
                      }

                      // show result dialog/snackbar
                      final title = (lastResult?.success ?? true) ? (loc?.translate('printed') ?? 'Printed') : (loc?.translate('print_failed') ?? 'Print failed');
                      final okLabel = loc?.translate('ok') ?? 'OK';
                      showDialog(context: context, builder: (dctx) => AlertDialog(title: Text(title), content: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${loc?.translate('selected_printer') ?? 'Printer'}: $printer'), const SizedBox(height:8), if (lastResult != null) ...[Text('Method: ${lastResult.method}'), const SizedBox(height:6), Text('Stdout:'), Text(lastResult.stdoutText.isEmpty ? '(empty)' : lastResult.stdoutText), const SizedBox(height:6), Text('Stderr:'), Text(lastResult.stderrText.isEmpty ? '(empty)' : lastResult.stderrText)],])), actions: [TextButton(onPressed: () => Navigator.of(dctx).pop(), child: Text(okLabel))]));
                    },
              child: Text(AppLocalizations.of(context)?.translate('print_all') ?? 'Print All'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _printNow(String code, int copies) async {
    setState(() => _printingNow = true);
    try {
      final loc = AppLocalizations.of(context);
      final settings = Provider.of<SettingsProvider>(context, listen: false);
      final prov = Provider.of<ProductProvider>(context, listen: false);
      final invoiceProv = Provider.of<InvoiceProvider>(context, listen: false);
      final messenger = ScaffoldMessenger.of(context);
      final printer = settings.selectedPrinterName;
      if (printer == null || printer.isEmpty) {
        messenger.showSnackBar(SnackBar(content: Text(loc?.translate('select_printer') ?? 'Please select a printer in Settings')));
        return;
      }
      final prod = prov.findByBarcode(code);
      double? spv;
      if (prod != null) spv = invoiceProv.getLatestSellPrice(prod.id);
      String priceText = '-';
      if (spv != null) priceText = spv.toStringAsFixed(spv.truncateToDouble() == spv ? 0 : 2);

      final bytes = WindowsPrinterHelper.generateTsplLabel(code, name: priceText, widthMm: 39.0, heightMm: 24.0, copies: copies, dpi: 203);
      final result = await WindowsPrinterHelper.printRawBytesWithLogs(printer, bytes);
        if (!result.success) {
          final sanitized = WindowsPrinterHelper.generateTsplLabel(code, name: priceText.replaceAll(RegExp(r'[^\\x00-\\x7F]'), '?'), widthMm: 39.0, heightMm: 24.0, copies: copies, dpi: 203);
          final fb = await WindowsPrinterHelper.printRawBytesWithLogs(printer, sanitized);
          final copiesLabel = loc?.translate('copies') ?? 'Copies';
          final printerLabel = loc?.translate('selected_printer') ?? 'Printer';
                        final content = 'Primary: ${result.method} success=${result.success}\nFallback: ${fb.method} success=${fb.success}';
          showDialog(context: context, builder: (ctx) => AlertDialog(title: Text(fb.success ? (loc?.translate('printed') ?? 'Printed') : (loc?.translate('print_failed') ?? 'Print failed')), content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [Text('$copiesLabel: $copies'), const SizedBox(height:6), Text('$printerLabel: $printer'), const SizedBox(height:8), Text(content)]), actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(loc?.translate('ok') ?? 'OK'))]));
        } else {
          final copiesLabel = loc?.translate('copies') ?? 'Copies';
          final printerLabel = loc?.translate('selected_printer') ?? 'Printer';
          messenger.showSnackBar(SnackBar(content: Text('${loc?.translate('printed') ?? 'Printed'}. $copiesLabel: $copies. $printerLabel: $printer')));
      }
      // clear barcode for next scan
      setState(() {
        _barcodeController.clear();
        _copiesController.text = '1';
        _selectedProduct = null;
      });
    } finally {
      if (mounted) setState(() => _printingNow = false);
    }
  }
}

