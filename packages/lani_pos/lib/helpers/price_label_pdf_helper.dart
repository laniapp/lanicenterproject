import 'dart:io';
import 'package:flutter/services.dart';
import 'package:kurdish_pdf/pdf.dart';
import 'package:kurdish_pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/price_label_layout.dart';
import 'kurdish_printing_helper.dart';
import 'price_label_digits.dart';

class PriceLabelSheetFit {
  final int columns;
  final int rows;
  final int perPage;
  const PriceLabelSheetFit({
    required this.columns,
    required this.rows,
    required this.perPage,
  });
}

class PriceLabelPdfHelper {
  /// How many labels of this size fit on one A4 page.
  static PriceLabelSheetFit sheetFit(PriceLabelLayout layout, {bool autoColumns = false}) {
    const pageW = 210.0;
    const pageH = 297.0;
    final usableW = pageW - layout.pageMarginMm * 2;
    final usableH = pageH - layout.pageMarginMm * 2;
    final fitCols = ((usableW + layout.gapMm) / (layout.widthMm + layout.gapMm)).floor().clamp(1, 12);
    final cols = autoColumns ? fitCols : layout.columns.clamp(1, 12);
    final rows = ((usableH + layout.gapMm) / (layout.heightMm + layout.gapMm)).floor().clamp(1, 40);
    return PriceLabelSheetFit(columns: cols, rows: rows, perPage: cols * rows);
  }

  static PdfPageFormat _stickerFormat(PriceLabelLayout layout) {
    double mm(double v) => v * PdfPageFormat.mm;
    return PdfPageFormat(mm(layout.widthMm), mm(layout.heightMm), marginAll: 0);
  }

  static String _formatPrice(PriceLabelLayout layout, double price) {
    return PriceLabelDigits.formatPrice(
      price,
      kurdishDigits: layout.kurdishDigits,
      showCurrency: layout.showCurrency,
      currencySuffix: layout.currencySuffix,
    );
  }

  static Future<pw.MemoryImage?> _loadLogo(
    PriceLabelLayout layout,
    String companyLogoPath,
  ) async {
    if (!layout.showLogo) return null;
    final path = layout.resolvedLogoPath(companyLogoPath);
    if (path.isEmpty) return null;
    try {
      if (path.startsWith('assets/')) {
        final data = await rootBundle.load(path);
        return pw.MemoryImage(data.buffer.asUint8List());
      }
      final f = File(path);
      if (await f.exists()) {
        return pw.MemoryImage(await f.readAsBytes());
      }
    } catch (_) {}
    return null;
  }

  static pw.TextStyle _textStyle({
    required pw.Font? font,
    required pw.Font? boldFont,
    required double size,
    required bool bold,
  }) {
    return pw.TextStyle(
      font: bold ? (boldFont ?? font) : font,
      fontFallback: KurdishPrintingHelper.fontFallback,
      fontSize: size,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    );
  }

  static pw.Widget _labelContent({
    required PriceLabelLayout layout,
    required PriceLabelItem item,
    required pw.Font? font,
    required pw.Font? boldFont,
    required double labelW,
    required double labelH,
    pw.MemoryImage? logo,
  }) {
    final margin = layout.marginMm * PdfPageFormat.mm;
    final children = <pw.Widget>[];
    final logoH = layout.logoHeightMm * PdfPageFormat.mm;

    for (final key in layout.resolvedFieldOrder()) {
      switch (key) {
        case 'logo':
          if (layout.logoFreeMove) break;
          if (layout.showLogo && logo != null) {
            children.add(pw.Center(
              child: pw.Image(logo, height: logoH, fit: pw.BoxFit.contain),
            ));
            children.add(pw.SizedBox(height: 1));
          }
          break;
        case 'shop':
          if (layout.showShopName && layout.shopName.trim().isNotEmpty) {
            children.add(pw.Text(
              layout.shopName,
              textAlign: pw.TextAlign.center,
              style: _textStyle(font: font, boldFont: boldFont, size: layout.fitFontPt(layout.shopFontPt), bold: layout.boldShop),
              maxLines: 1,
            ));
          }
          break;
        case 'name':
          if (layout.showProductName) {
            children.add(pw.Text(
              item.name,
              textAlign: pw.TextAlign.center,
              style: _textStyle(font: font, boldFont: boldFont, size: layout.fitFontPt(layout.nameFontPt), bold: layout.boldName),
              maxLines: 2,
            ));
          }
          break;
        case 'category':
          if (layout.showCategory && item.category.trim().isNotEmpty) {
            children.add(pw.Text(
              item.category,
              textAlign: pw.TextAlign.center,
              style: _textStyle(font: font, boldFont: boldFont, size: layout.fitFontPt(layout.digitsFontPt), bold: false),
              maxLines: 1,
            ));
          }
          break;
        case 'size':
          if (layout.showSize && item.size.trim().isNotEmpty) {
            children.add(pw.Text(
              item.size,
              textAlign: pw.TextAlign.center,
              style: _textStyle(font: font, boldFont: boldFont, size: layout.fitFontPt(layout.digitsFontPt), bold: false),
              maxLines: 1,
            ));
          }
          break;
        case 'barcode':
          if (layout.showBarcode && item.barcode.trim().isNotEmpty) {
            children.add(pw.SizedBox(height: 2));
            final codeH = layout.useQr ? labelH * 0.34 : labelH * 0.28;
            children.add(pw.Center(
              child: pw.BarcodeWidget(
                barcode: layout.useQr ? pw.Barcode.qrCode() : pw.Barcode.code128(),
                data: item.barcode,
                width: layout.useQr ? codeH : labelW - margin * 2,
                height: codeH,
                drawText: false,
              ),
            ));
            if (layout.showBarcodeDigits) {
              children.add(pw.Text(
                item.barcode,
                textAlign: pw.TextAlign.center,
                style: _textStyle(font: font, boldFont: boldFont, size: layout.fitFontPt(layout.digitsFontPt), bold: false),
              ));
            }
          }
          break;
        case 'price':
          if (layout.showPrice) {
            children.add(pw.Text(
              _formatPrice(layout, item.price),
              textAlign: layout.priceCentered ? pw.TextAlign.center : pw.TextAlign.left,
              style: _textStyle(
                font: font,
                boldFont: boldFont,
                size: layout.fitFontPt(layout.priceFontPt),
                bold: layout.boldPrice,
              ),
              maxLines: 1,
            ));
          }
          break;
        case 'wholesale':
          if (layout.showWholesale && item.wholesalePackTotal != null) {
            final pcs = item.packPcs < 1 ? 1 : item.packPcs;
            children.add(pw.Text(
              '×$pcs: ${_formatPrice(layout, item.wholesalePackTotal!)}',
              textAlign: pw.TextAlign.center,
              style: _textStyle(font: font, boldFont: boldFont, size: layout.fitFontPt(layout.digitsFontPt), bold: false),
            ));
          }
          break;
        case 'wholesaler':
          if (layout.showWholesaler && (item.wholesalerPrice ?? 0) > 0) {
            children.add(pw.Text(
              _formatPrice(layout, item.wholesalerPrice!),
              textAlign: pw.TextAlign.center,
              style: _textStyle(font: font, boldFont: boldFont, size: layout.fitFontPt(layout.digitsFontPt), bold: false),
            ));
          }
          break;
        case 'stock':
          if (layout.showStock) {
            children.add(pw.Text(
              '${item.stock}',
              textAlign: pw.TextAlign.center,
              style: _textStyle(font: font, boldFont: boldFont, size: layout.fitFontPt(layout.digitsFontPt), bold: false),
            ));
          }
          break;
      }
    }

    return pw.Container(
      width: labelW,
      height: labelH,
      padding: pw.EdgeInsets.all(margin),
      alignment: pw.Alignment.center,
      decoration: layout.showBorder
          ? pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey700, width: 0.4))
          : null,
      child: pw.SizedBox(
        width: labelW - margin * 2,
        height: labelH - margin * 2,
        child: pw.Stack(
          children: [
            pw.Positioned.fill(
              child: pw.Center(
                child: pw.Column(
                  mainAxisAlignment: pw.MainAxisAlignment.center,
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
            ),
            if (layout.showLogo && layout.logoFreeMove && logo != null)
              pw.Positioned(
                left: layout.clampedLogoXMm() * PdfPageFormat.mm,
                top: layout.clampedLogoYMm() * PdfPageFormat.mm,
                child: pw.Image(
                  logo,
                  height: logoH,
                  width: layout.logoWidthMm * PdfPageFormat.mm,
                  fit: pw.BoxFit.contain,
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Expand queue by copies.
  static List<PriceLabelItem> expandCopies(List<PriceLabelItem> items) {
    final out = <PriceLabelItem>[];
    for (final it in items) {
      final n = it.copies < 1 ? 1 : it.copies;
      for (var i = 0; i < n; i++) {
        out.add(it);
      }
    }
    return out;
  }

  static Future<Uint8List> buildPdf({
    required PriceLabelLayout layout,
    required List<PriceLabelItem> items,
    String companyLogoPath = '',
  }) async {
    await KurdishPrintingHelper.initialize();
    await KurdishPrintingHelper.ensureLabelFont(layout.labelFont);
    final font = KurdishPrintingHelper.labelFont(layout.labelFont) ?? KurdishPrintingHelper.kurdishFont;
    final boldFont = KurdishPrintingHelper.labelFont(layout.labelFont, bold: true) ??
        KurdishPrintingHelper.kurdishFontBold;
    final logo = await _loadLogo(layout, companyLogoPath);
    final doc = pw.Document();
    final expanded = expandCopies(items);
    if (expanded.isEmpty) {
      doc.addPage(pw.Page(
        pageFormat: _stickerFormat(layout),
        build: (_) => pw.Center(child: pw.Text('—', style: pw.TextStyle(font: font))),
      ));
      return doc.save();
    }

    if (!layout.sheetMode) {
      for (final item in expanded) {
        final format = _stickerFormat(layout);
        doc.addPage(
          pw.Page(
            pageFormat: format,
            margin: pw.EdgeInsets.zero,
            theme: font != null
                ? pw.ThemeData.withFont(
                    base: font,
                    bold: boldFont ?? font,
                    fontFallback: KurdishPrintingHelper.fontFallback,
                  )
                : null,
            textDirection: pw.TextDirection.rtl,
            build: (_) => _labelContent(
              layout: layout,
              item: item,
              font: font,
              boldFont: boldFont,
              labelW: format.width,
              labelH: format.height,
              logo: logo,
            ),
          ),
        );
      }
      return doc.save();
    }

    // A4 sheet grid
    final page = PdfPageFormat.a4;
    final margin = layout.pageMarginMm * PdfPageFormat.mm;
    final gap = layout.gapMm * PdfPageFormat.mm;
    final labelW = layout.widthMm * PdfPageFormat.mm;
    final labelH = layout.heightMm * PdfPageFormat.mm;
    final fit = sheetFit(layout);
    final perPage = fit.perPage;

    for (var i = 0; i < expanded.length; i += perPage) {
      final chunk = expanded.skip(i).take(perPage).toList();
      doc.addPage(
        pw.Page(
          pageFormat: page,
          margin: pw.EdgeInsets.all(margin),
          theme: font != null
              ? pw.ThemeData.withFont(
                  base: font,
                  bold: boldFont ?? font,
                  fontFallback: KurdishPrintingHelper.fontFallback,
                )
              : null,
          textDirection: pw.TextDirection.rtl,
          build: (_) {
            final cells = <pw.Widget>[];
            for (final item in chunk) {
              cells.add(
                pw.Container(
                  width: labelW,
                  height: labelH,
                  decoration: (layout.cropMarks || layout.showBorder)
                      ? pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400, width: 0.3))
                      : null,
                  child: _labelContent(
                    layout: layout,
                    item: item,
                    font: font,
                    boldFont: boldFont,
                    labelW: labelW,
                    labelH: labelH,
                    logo: logo,
                  ),
                ),
              );
            }
            return pw.Wrap(
              spacing: gap,
              runSpacing: gap,
              children: cells,
            );
          },
        ),
      );
    }
    return doc.save();
  }

  static Future<void> previewAndPrint({
    required PriceLabelLayout layout,
    required List<PriceLabelItem> items,
    String companyLogoPath = '',
  }) async {
    final bytes = await buildPdf(layout: layout, items: items, companyLogoPath: companyLogoPath);
    await Printing.layoutPdf(onLayout: (_) async => bytes);
  }

  static Future<bool> directPrint({
    required String printerName,
    required PriceLabelLayout layout,
    required List<PriceLabelItem> items,
    String companyLogoPath = '',
  }) async {
    final bytes = await buildPdf(layout: layout, items: items, companyLogoPath: companyLogoPath);
    final printers = await Printing.listPrinters();
    final match = printers.where((p) => p.name == printerName).toList();
    if (match.isEmpty) {
      await Printing.layoutPdf(onLayout: (_) async => bytes);
      return false;
    }
    await Printing.directPrintPdf(
      printer: match.first,
      onLayout: (_) async => bytes,
    );
    return true;
  }
}
