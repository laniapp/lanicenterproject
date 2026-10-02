import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';
import 'package:kurdish_pdf/pdf.dart';
import 'package:kurdish_pdf/widgets.dart' as pw;
import 'package:lani_pos/helpers/app_localizations.dart';
import 'package:lani_pos/helpers/app_paths.dart';
import 'package:lani_pos/helpers/kurdish_printing_helper.dart';
import 'package:lani_pos/helpers/safe_date_format.dart';
import 'package:lani_pos/models/product.dart';
import 'package:lani_pos/providers/settings_provider.dart';

enum PriceListPriceType { retail, wholesale, wholesaler }

enum PriceListLayout { compactTable, photoCatalog }

class PriceListColumnOptions {
  final bool image;
  final bool barcode;
  final bool category;
  final bool size;
  final bool details;
  final bool stock;
  final bool price;

  const PriceListColumnOptions({
    this.image = false,
    this.barcode = true,
    this.category = true,
    this.size = true,
    this.details = false,
    this.stock = false,
    this.price = true,
  });

  PriceListColumnOptions copyWith({
    bool? image,
    bool? barcode,
    bool? category,
    bool? size,
    bool? details,
    bool? stock,
    bool? price,
  }) {
    return PriceListColumnOptions(
      image: image ?? this.image,
      barcode: barcode ?? this.barcode,
      category: category ?? this.category,
      size: size ?? this.size,
      details: details ?? this.details,
      stock: stock ?? this.stock,
      price: price ?? this.price,
    );
  }
}

class PriceListPdfHelper {
  /// Wholesale/wholesaler are stored per-piece; pack display = ×12.
  static double resolvePrice(
    Product p,
    PriceListPriceType type, {
    required bool showPackPrice,
  }) {
    switch (type) {
      case PriceListPriceType.retail:
        return p.price;
      case PriceListPriceType.wholesale:
        final unit = p.wholesalePrice;
        return showPackPrice ? unit * 12.0 : unit;
      case PriceListPriceType.wholesaler:
        final unit = p.wholesalerPrice;
        return showPackPrice ? unit * 12.0 : unit;
    }
  }

  static String priceTypeLabel(AppLocalizations loc, PriceListPriceType type) {
    switch (type) {
      case PriceListPriceType.retail:
        return loc.translate('retail_price_mode');
      case PriceListPriceType.wholesale:
        return loc.translate('wholesale_price_mode');
      case PriceListPriceType.wholesaler:
        return loc.translate('wholesaler_price_mode');
    }
  }

  static Future<Uint8List> generate({
    required AppLocalizations loc,
    required SettingsProvider settings,
    required List<Product> products,
    required String shopName,
    required PriceListPriceType priceType,
    required PriceListColumnOptions columns,
    required PriceListLayout layout,
    required bool showPackPrice,
    required String Function(String categoryIdOrName) categoryNameOf,
    String preparedBy = '',
  }) async {
    await KurdishPrintingHelper.initialize();
    final font = KurdishPrintingHelper.kurdishFont;
    final isRtl = loc.locale.languageCode == 'ar' || loc.locale.languageCode == 'ckb';
    final nf = NumberFormat('#,##0');
    final symbol = settings.currencySymbol;
    final typeLabel = priceTypeLabel(loc, priceType);

    // Preload thumbs. Photo catalog expands every image into its own card.
    final Map<String, pw.MemoryImage> images = {};
    final needImages = columns.image || layout == PriceListLayout.photoCatalog;
    final imagesDir = needImages ? await AppPaths.productImagesDir() : null;

    Future<pw.MemoryImage?> loadThumb(String? stored) async {
      if (stored == null || stored.trim().isEmpty || imagesDir == null) return null;
      final path = AppPaths.resolveImageSync(stored, imagesDir: imagesDir);
      if (path == null) return null;
      try {
        final bytes = await File(path).readAsBytes();
        final thumb = await compute(_makeThumbJpeg, bytes);
        if (thumb == null || thumb.isEmpty) return null;
        return pw.MemoryImage(thumb);
      } catch (e) {
        debugPrint('PriceList image skip $stored: $e');
        return null;
      }
    }

    List<_CatalogVariant> catalogVariants = const [];
    if (layout == PriceListLayout.photoCatalog) {
      catalogVariants = _expandPhotoVariants(products);
      for (final v in catalogVariants) {
        if (v.imageRef == null) continue;
        if (images.containsKey(v.imageKey)) continue;
        final mem = await loadThumb(v.imageRef);
        if (mem != null) images[v.imageKey] = mem;
      }
    } else if (needImages) {
      for (final p in products) {
        final stored = p.primaryImagePath;
        if (stored == null) continue;
        final mem = await loadThumb(stored);
        if (mem != null) images[p.id] = mem;
      }
    }

    pw.MemoryImage? logoImage;
    if (settings.showLogoInReport && settings.logoPath.isNotEmpty) {
      try {
        if (await File(settings.logoPath).exists()) {
          logoImage = pw.MemoryImage(await File(settings.logoPath).readAsBytes());
        }
      } catch (_) {}
    }

    final pdf = pw.Document();
    var business = settings.businessName.isNotEmpty
        ? settings.businessName
        : loc.translate('business_name');
    final bnLower = business.toLowerCase();
    if (business.contains('ڕۆشنبیر') ||
        bnLower.contains('roshnbir') ||
        bnLower.contains('roshnibir') ||
        bnLower.contains('roshnber') ||
        bnLower.contains('sana center') ||
        bnLower.contains('sanacenter') ||
        bnLower.contains('sana_center') ||
        business.contains('سانا') ||
        bnLower.contains('lani center')) {
      business = loc.translate('business_name');
    }

    if (layout == PriceListLayout.photoCatalog) {
      _addCatalogPages(
        pdf: pdf,
        font: font,
        isRtl: isRtl,
        loc: loc,
        business: business,
        shopName: shopName,
        typeLabel: typeLabel,
        showPackPrice: showPackPrice && priceType != PriceListPriceType.retail,
        variants: catalogVariants,
        columns: columns,
        images: images,
        logoImage: logoImage,
        categoryNameOf: categoryNameOf,
        resolvePrice: (p) => resolvePrice(p, priceType, showPackPrice: showPackPrice),
        nf: nf,
        symbol: symbol,
        preparedBy: preparedBy,
        settings: settings,
      );
    } else {
      _addTablePages(
        pdf: pdf,
        font: font,
        isRtl: isRtl,
        loc: loc,
        business: business,
        shopName: shopName,
        typeLabel: typeLabel,
        showPackPrice: showPackPrice && priceType != PriceListPriceType.retail,
        products: products,
        columns: columns,
        images: images,
        logoImage: logoImage,
        categoryNameOf: categoryNameOf,
        resolvePrice: (p) => resolvePrice(p, priceType, showPackPrice: showPackPrice),
        nf: nf,
        symbol: symbol,
        preparedBy: preparedBy,
        settings: settings,
      );
    }

    return pdf.save();
  }

  /// One product with N photos → N catalog cards (colors / variants).
  static List<_CatalogVariant> _expandPhotoVariants(List<Product> products) {
    final out = <_CatalogVariant>[];
    for (final p in products) {
      final refs = p.imagePaths.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      if (refs.isEmpty) {
        out.add(_CatalogVariant(
          product: p,
          imageKey: '${p.id}::0',
          imageRef: null,
          variantIndex: 0,
          variantCount: 1,
        ));
        continue;
      }
      for (var i = 0; i < refs.length; i++) {
        out.add(_CatalogVariant(
          product: p,
          imageKey: '${p.id}::$i',
          imageRef: refs[i],
          variantIndex: i,
          variantCount: refs.length,
        ));
      }
    }
    return out;
  }

  static void _addTablePages({
    required pw.Document pdf,
    required pw.Font? font,
    required bool isRtl,
    required AppLocalizations loc,
    required String business,
    required String shopName,
    required String typeLabel,
    required bool showPackPrice,
    required List<Product> products,
    required PriceListColumnOptions columns,
    required Map<String, pw.MemoryImage> images,
    required pw.MemoryImage? logoImage,
    required String Function(String) categoryNameOf,
    required double Function(Product) resolvePrice,
    required NumberFormat nf,
    required String symbol,
    required String preparedBy,
    required SettingsProvider settings,
  }) {
    final headers = <String>[
      '#',
      if (columns.image) loc.translate('photos'),
      loc.translate('product_name'),
      if (columns.barcode) loc.translate('barcode'),
      if (columns.category) loc.translate('category'),
      if (columns.size) loc.translate('size'),
      if (columns.details) loc.translate('summary'),
      if (columns.stock) loc.translate('stock'),
      if (columns.price) loc.translate('price'),
    ];

    final data = <List<pw.Widget>>[];
    for (var i = 0; i < products.length; i++) {
      final p = products[i];
      final row = <pw.Widget>[
        pw.Text('${i + 1}', style: pw.TextStyle(font: font, fontSize: 8)),
        if (columns.image)
          images.containsKey(p.id)
              ? pw.Container(
                  width: 28,
                  height: 28,
                  child: pw.Image(images[p.id]!, fit: pw.BoxFit.cover),
                )
              : pw.Container(
                  width: 28,
                  height: 28,
                  color: PdfColors.grey200,
                  child: pw.Center(
                    child: pw.Text('—', style: pw.TextStyle(font: font, fontSize: 7)),
                  ),
                ),
        pw.Text(p.name, style: pw.TextStyle(font: font, fontSize: 8, fontWeight: pw.FontWeight.bold)),
        if (columns.barcode)
          pw.Text(p.barcode, style: pw.TextStyle(font: font, fontSize: 7)),
        if (columns.category)
          pw.Text(categoryNameOf(p.categoryName), style: pw.TextStyle(font: font, fontSize: 7.5)),
        if (columns.size)
          pw.Text(p.size?.trim().isNotEmpty == true ? p.size! : '—', style: pw.TextStyle(font: font, fontSize: 7.5)),
        if (columns.details)
          pw.Text(
            (p.summary ?? '').trim().isEmpty ? '—' : p.summary!,
            style: pw.TextStyle(font: font, fontSize: 7),
            maxLines: 2,
          ),
        if (columns.stock)
          pw.Text('${p.stock}', style: pw.TextStyle(font: font, fontSize: 8)),
        if (columns.price)
          pw.Text(
            '${nf.format(resolvePrice(p))} $symbol',
            style: pw.TextStyle(font: font, fontSize: 8, fontWeight: pw.FontWeight.bold),
          ),
      ];
      data.add(row);
    }

    pdf.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.fromLTRB(22, 24, 22, 28),
          theme: pw.ThemeData.withFont(base: font),
          textDirection: isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
        ),
        header: (context) => _headerBlock(
          font: font,
          business: business,
          shopName: shopName,
          title: loc.translate('price_list_title'),
          typeLabel: typeLabel,
          showPackPrice: showPackPrice,
          packHint: loc.translate('price_list_pack_hint'),
          forLabel: loc.translate('price_list_for'),
          dateLabel: SafeDateFormat.date(DateTime.now()),
          logoImage: logoImage,
          productCount: products.length,
          itemsLabel: loc.translate('products'),
        ),
        footer: (context) => _footerBlock(
          font: font,
          preparedBy: preparedBy.isNotEmpty ? preparedBy : loc.translate('unknown'),
          preparedLabel: loc.translate('prepared_by'),
          page: context.pageNumber,
          pages: context.pagesCount,
          pageLabel: loc.translate('page'),
        ),
        build: (context) => [
          pw.SizedBox(height: 6),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.35),
            columnWidths: _columnWidths(columns),
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFE8EEF5)),
                children: headers
                    .map(
                      (h) => pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 4),
                        child: pw.Text(h, style: pw.TextStyle(font: font, fontSize: 8, fontWeight: pw.FontWeight.bold)),
                      ),
                    )
                    .toList(),
              ),
              for (var r = 0; r < data.length; r++)
                pw.TableRow(
                  decoration: r.isEven
                      ? const pw.BoxDecoration(color: PdfColor.fromInt(0xFFFAFBFC))
                      : null,
                  children: data[r]
                      .map(
                        (cell) => pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 3),
                          child: cell,
                        ),
                      )
                      .toList(),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static Map<int, pw.TableColumnWidth> _columnWidths(PriceListColumnOptions c) {
    final widths = <pw.TableColumnWidth>[
      const pw.FixedColumnWidth(22), // #
      if (c.image) const pw.FixedColumnWidth(34),
      const pw.FlexColumnWidth(2.6), // name
      if (c.barcode) const pw.FlexColumnWidth(1.4),
      if (c.category) const pw.FlexColumnWidth(1.3),
      if (c.size) const pw.FlexColumnWidth(0.8),
      if (c.details) const pw.FlexColumnWidth(1.8),
      if (c.stock) const pw.FixedColumnWidth(32),
      if (c.price) const pw.FlexColumnWidth(1.2),
    ];
    return {for (var i = 0; i < widths.length; i++) i: widths[i]};
  }

  static void _addCatalogPages({
    required pw.Document pdf,
    required pw.Font? font,
    required bool isRtl,
    required AppLocalizations loc,
    required String business,
    required String shopName,
    required String typeLabel,
    required bool showPackPrice,
    required List<_CatalogVariant> variants,
    required PriceListColumnOptions columns,
    required Map<String, pw.MemoryImage> images,
    required pw.MemoryImage? logoImage,
    required String Function(String) categoryNameOf,
    required double Function(Product) resolvePrice,
    required NumberFormat nf,
    required String symbol,
    required String preparedBy,
    required SettingsProvider settings,
  }) {
    // Fixed 3-column table grid — reliable in PDF (Wrap was broken).
    const cols = 3;
    const rowsPerPage = 3; // 9 cards / page
    final perPage = cols * rowsPerPage;

    for (var pageStart = 0; pageStart < variants.length; pageStart += perPage) {
      final slice = variants.skip(pageStart).take(perPage).toList();
      final pageIndex = (pageStart ~/ perPage) + 1;
      final pageCount = ((variants.length + perPage - 1) / perPage).ceil();

      final cells = <_CatalogVariant?>[...slice];
      while (cells.length % cols != 0) {
        cells.add(null);
      }

      final tableRows = <pw.TableRow>[];
      for (var r = 0; r < cells.length; r += cols) {
        final rowVariants = cells.sublist(r, r + cols);
        tableRows.add(
          pw.TableRow(
            children: [
              for (final v in rowVariants)
                pw.Padding(
                  padding: const pw.EdgeInsets.all(3.5),
                  child: v == null
                      ? pw.SizedBox(height: 200)
                      : _catalogCard(
                          variant: v,
                          font: font,
                          loc: loc,
                          columns: columns,
                          image: images[v.imageKey],
                          categoryNameOf: categoryNameOf,
                          priceText: '${nf.format(resolvePrice(v.product))} $symbol',
                        ),
                ),
            ],
          ),
        );
      }

      pdf.addPage(
        pw.Page(
          pageTheme: pw.PageTheme(
            pageFormat: PdfPageFormat.a4,
            margin: const pw.EdgeInsets.fromLTRB(16, 16, 16, 16),
            theme: pw.ThemeData.withFont(base: font),
            textDirection: isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
          ),
          build: (context) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                _headerBlock(
                  font: font,
                  business: business,
                  shopName: shopName,
                  title: loc.translate('price_list_title'),
                  typeLabel: typeLabel,
                  showPackPrice: showPackPrice,
                  packHint: loc.translate('price_list_pack_hint'),
                  forLabel: loc.translate('price_list_for'),
                  dateLabel: SafeDateFormat.date(DateTime.now()),
                  logoImage: logoImage,
                  productCount: variants.length,
                  itemsLabel: loc.translate('products'),
                ),
                pw.SizedBox(height: 8),
                pw.Table(
                  columnWidths: const {
                    0: pw.FlexColumnWidth(1),
                    1: pw.FlexColumnWidth(1),
                    2: pw.FlexColumnWidth(1),
                  },
                  children: tableRows,
                ),
                pw.Spacer(),
                _footerBlock(
                  font: font,
                  preparedBy: preparedBy.isNotEmpty ? preparedBy : loc.translate('unknown'),
                  preparedLabel: loc.translate('prepared_by'),
                  page: pageIndex,
                  pages: pageCount,
                  pageLabel: loc.translate('page'),
                ),
              ],
            );
          },
        ),
      );
    }
  }

  /// Photo on top + details under it. Fixed sizes only (PDF-safe).
  static pw.Widget _catalogCard({
    required _CatalogVariant variant,
    required pw.Font? font,
    required AppLocalizations loc,
    required PriceListColumnOptions columns,
    required pw.MemoryImage? image,
    required String Function(String) categoryNameOf,
    required String priceText,
  }) {
    final product = variant.product;
    final lines = <String>[];
    if (columns.category) {
      final c = categoryNameOf(product.categoryName).trim();
      if (c.isNotEmpty) lines.add(c);
    }
    if (columns.size && (product.size?.trim().isNotEmpty ?? false)) {
      lines.add('${loc.translate('size')}: ${product.size!.trim()}');
    }
    if (columns.details && (product.summary?.trim().isNotEmpty ?? false)) {
      lines.add(product.summary!.trim());
    }
    if (columns.barcode && product.barcode.trim().isNotEmpty) {
      lines.add(product.barcode.trim());
    }
    if (variant.variantCount > 1) {
      lines.add('${variant.variantIndex + 1}/${variant.variantCount}');
    }

    return pw.Container(
      height: 200,
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey400, width: 0.8),
        borderRadius: pw.BorderRadius.circular(8),
        color: PdfColors.white,
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Container(
            height: 100,
            decoration: const pw.BoxDecoration(
              color: PdfColor.fromInt(0xFFF0F3F7),
              borderRadius: pw.BorderRadius.only(
                topLeft: pw.Radius.circular(8),
                topRight: pw.Radius.circular(8),
              ),
            ),
            alignment: pw.Alignment.center,
            padding: const pw.EdgeInsets.all(5),
            child: image != null
                ? pw.Image(image, height: 90, fit: pw.BoxFit.contain)
                : pw.Text('—', style: pw.TextStyle(font: font, fontSize: 18, color: PdfColors.grey500)),
          ),
          pw.Container(height: 0.8, color: PdfColors.grey400),
          pw.Expanded(
            child: pw.Padding(
              padding: const pw.EdgeInsets.fromLTRB(6, 5, 6, 6),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    product.name,
                    maxLines: 2,
                    style: pw.TextStyle(font: font, fontSize: 9, fontWeight: pw.FontWeight.bold),
                  ),
                  if (lines.isNotEmpty) ...[
                    pw.SizedBox(height: 3),
                    pw.Text(
                      lines.join(' · '),
                      maxLines: 2,
                      style: pw.TextStyle(font: font, fontSize: 7, color: PdfColors.grey700),
                    ),
                  ],
                  pw.Spacer(),
                  if (columns.price)
                    pw.Container(
                      width: double.infinity,
                      padding: const pw.EdgeInsets.symmetric(vertical: 4),
                      decoration: pw.BoxDecoration(
                        color: const PdfColor.fromInt(0xFF1B4F72),
                        borderRadius: pw.BorderRadius.circular(4),
                      ),
                      child: pw.Text(
                        priceText,
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                          font: font,
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.white,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _headerBlock({
    required pw.Font? font,
    required String business,
    required String shopName,
    required String title,
    required String typeLabel,
    required bool showPackPrice,
    required String packHint,
    required String forLabel,
    required String dateLabel,
    required pw.MemoryImage? logoImage,
    required int productCount,
    required String itemsLabel,
  }) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Container(
          padding: const pw.EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: pw.BoxDecoration(
            color: const PdfColor.fromInt(0xFF1B4F72),
            borderRadius: pw.BorderRadius.circular(6),
          ),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              if (logoImage != null) ...[
                pw.Container(
                  width: 36,
                  height: 36,
                  decoration: pw.BoxDecoration(
                    color: PdfColors.white,
                    borderRadius: pw.BorderRadius.circular(4),
                  ),
                  padding: const pw.EdgeInsets.all(2),
                  child: pw.Image(logoImage, fit: pw.BoxFit.contain),
                ),
                pw.SizedBox(width: 8),
              ],
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      business,
                      style: pw.TextStyle(font: font, fontSize: 13, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      title,
                      style: pw.TextStyle(font: font, fontSize: 9, color: PdfColors.grey300),
                    ),
                  ],
                ),
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(dateLabel, style: pw.TextStyle(font: font, fontSize: 8, color: PdfColors.grey300)),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    '$productCount $itemsLabel',
                    style: pw.TextStyle(font: font, fontSize: 8, color: PdfColors.white),
                  ),
                ],
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 6),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey400, width: 0.6),
            borderRadius: pw.BorderRadius.circular(5),
            color: const PdfColor.fromInt(0xFFF4F7FA),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Row(
                children: [
                  pw.Expanded(
                    child: pw.RichText(
                      text: pw.TextSpan(
                        children: [
                          pw.TextSpan(
                            text: '$forLabel: ',
                            style: pw.TextStyle(font: font, fontSize: 9, color: PdfColors.grey700),
                          ),
                          pw.TextSpan(
                            text: shopName.isEmpty ? '—' : shopName,
                            style: pw.TextStyle(font: font, fontSize: 11, fontWeight: pw.FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: pw.BoxDecoration(
                      color: const PdfColor.fromInt(0xFF148F77),
                      borderRadius: pw.BorderRadius.circular(10),
                    ),
                    child: pw.Text(
                      typeLabel,
                      style: pw.TextStyle(font: font, fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                    ),
                  ),
                ],
              ),
              if (showPackPrice) ...[
                pw.SizedBox(height: 4),
                pw.Text(
                  packHint,
                  style: pw.TextStyle(font: font, fontSize: 8, color: PdfColors.grey700),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _footerBlock({
    required pw.Font? font,
    required String preparedBy,
    required String preparedLabel,
    required int page,
    required int pages,
    required String pageLabel,
  }) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 8),
      padding: const pw.EdgeInsets.only(top: 4),
      decoration: const pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: PdfColors.grey400, width: 0.5)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text('$preparedLabel: $preparedBy', style: pw.TextStyle(font: font, fontSize: 7.5, color: PdfColors.grey700)),
          pw.Text('$pageLabel $page / $pages', style: pw.TextStyle(font: font, fontSize: 7.5, color: PdfColors.grey700)),
        ],
      ),
    );
  }
}

/// One catalog card = one product photo (color / variant).
class _CatalogVariant {
  final Product product;
  final String imageKey;
  final String? imageRef;
  final int variantIndex;
  final int variantCount;

  const _CatalogVariant({
    required this.product,
    required this.imageKey,
    required this.imageRef,
    required this.variantIndex,
    required this.variantCount,
  });
}

Uint8List? _makeThumbJpeg(Uint8List bytes) {
  try {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    final thumb = img.copyResize(decoded, width: 320, interpolation: img.Interpolation.average);
    return Uint8List.fromList(img.encodeJpg(thumb, quality: 70));
  } catch (_) {
    return null;
  }
}
