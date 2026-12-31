import 'dart:io';
import 'package:kurdish_pdf/pdf.dart';
import 'package:kurdish_pdf/widgets.dart' as pw;
import 'package:path_provider/path_provider.dart';
import '../models/inventory_models.dart';
import '../providers/product_provider.dart';
import '../providers/settings_provider.dart';
import 'app_localizations.dart';
import 'app_paths.dart';
import 'kurdish_printing_helper.dart';
import 'report_brand.dart';

class InventoryPdfHelper {
  static Future<void> _saveAndOpen(pw.Document doc, String name) async {
    final bytes = await doc.save();
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$name');
    await file.writeAsBytes(bytes, flush: true);
    await AppPaths.openFile(file.path);
  }

  static Future<pw.Font?> _font() async {
    await KurdishPrintingHelper.initialize();
    return KurdishPrintingHelper.kurdishFont;
  }

  static pw.TextStyle _style(pw.Font? font, {double size = 10, bool bold = false}) =>
      pw.TextStyle(
        font: font,
        fontSize: size,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      );

  static Future<void> printCountSheet(
    StockCount count,
    ProductProvider products,
    AppLocalizations loc, {
    SettingsProvider? settings,
  }) async {
    final font = await _font();
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        theme: font != null ? KurdishPrintingHelper.pdfTheme() : null,
        textDirection: pw.TextDirection.rtl,
        footer: (ctx) => ReportBrand.madeByFooter(loc, font),
        build: (ctx) {
          final rows = <pw.Widget>[
            if (settings != null)
              pw.Text(ReportBrand.businessName(settings), style: _style(font, size: 14, bold: true)),
            pw.Text(count.name, style: _style(font, size: 16, bold: true)),
            pw.Text(
              '${count.periodType.name} · ${count.periodKey ?? ''}',
              style: _style(font, size: 10),
            ),
            pw.SizedBox(height: 10),
          ];
          for (var i = 0; i < count.lines.length; i++) {
            final line = count.lines[i];
            final p = products.findById(line.productId);
            final name = p?.name ?? line.productId;
            final barcode = p?.barcode ?? '';
            rows.add(
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 2),
                child: pw.Text(
                  '${i + 1}. $barcode | $name | '
                  '${loc.translate('system_qty')} ${count.blind ? '—' : line.systemQty} | ${loc.translate('counted_qty')} ______',
                  style: _style(font, size: 9),
                  textDirection: pw.TextDirection.rtl,
                ),
              ),
            );
          }
          return rows;
        },
      ),
    );
    await _saveAndOpen(doc, 'count_sheet_${DateTime.now().millisecondsSinceEpoch}.pdf');
  }

  static Future<void> printPeriodReport(
    Map<String, dynamic> report,
    AppLocalizations loc, {
    SettingsProvider? settings,
  }) async {
    final font = await _font();
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        theme: font != null ? KurdishPrintingHelper.pdfTheme() : null,
        textDirection: pw.TextDirection.rtl,
        footer: (ctx) => ReportBrand.madeByFooter(loc, font),
        build: (ctx) {
          final widgets = <pw.Widget>[
            if (settings != null)
              pw.Text(ReportBrand.businessName(settings), style: _style(font, size: 14, bold: true)),
            pw.Text(loc.translate('inventory_period_report'), style: _style(font, size: 16, bold: true)),
            pw.SizedBox(height: 8),
            pw.Text(
              '${loc.translate('perfect')}: ${report['perfect']} (${(report['accuracyPct'] as num?)?.toStringAsFixed(1)}%)\n'
              '${loc.translate('shortage')}: ${report['shortage']} ${loc.translate('qty')} ${report['lossQty']} ${loc.translate('value')} ${report['lossValue']}\n'
              '${loc.translate('surplus')}: ${report['surplus']} ${loc.translate('qty')} ${report['surplusQty']} ${loc.translate('value')} ${report['surplusValue']}\n'
              '${loc.translate('total')}: ${report['netValue']}',
              style: _style(font, size: 11),
            ),
            pw.SizedBox(height: 12),
            pw.Text(loc.translate('losses'), style: _style(font, size: 12, bold: true)),
          ];
          for (final l in (report['lossLines'] as List? ?? [])) {
            widgets.add(
              pw.Text(
                '${l['productName']}: ${loc.translate('system_qty')} ${l['systemQty']} ${loc.translate('counted_qty')} ${l['countedQty']} ${loc.translate('variance')} ${l['variance']} ${loc.translate('value')} ${l['varianceValue']}',
                style: _style(font, size: 9),
                textDirection: pw.TextDirection.rtl,
              ),
            );
          }
          return widgets;
        },
      ),
    );
    await _saveAndOpen(doc, 'inventory_period_${DateTime.now().millisecondsSinceEpoch}.pdf');
  }

  static Future<void> printShelfLabels(
    List<Map<String, dynamic>> rows,
    AppLocalizations loc, {
    SettingsProvider? settings,
  }) async {
    final font = await _font();
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        theme: font != null ? KurdishPrintingHelper.pdfTheme() : null,
        textDirection: pw.TextDirection.rtl,
        footer: (ctx) => ReportBrand.madeByFooter(loc, font),
        build: (ctx) => [
          if (settings != null)
            pw.Text(ReportBrand.businessName(settings), style: _style(font, size: 14, bold: true)),
          pw.Text(loc.translate('shelf_bin_labels'), style: _style(font, size: 14, bold: true)),
          pw.SizedBox(height: 8),
          pw.Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final r in rows.take(200))
                pw.Container(
                  width: 160,
                  padding: const pw.EdgeInsets.all(6),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey700),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        '${r['name']}',
                        style: _style(font, size: 9, bold: true),
                        textDirection: pw.TextDirection.rtl,
                      ),
                      pw.Text('${r['barcode']}', style: _style(font, size: 8)),
                      pw.Text(
                        '${r['locationName']} · ${loc.translate('qty')} ${r['locationQty']}',
                        style: _style(font, size: 8),
                        textDirection: pw.TextDirection.rtl,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
    await _saveAndOpen(doc, 'shelf_labels_${DateTime.now().millisecondsSinceEpoch}.pdf');
  }
}
