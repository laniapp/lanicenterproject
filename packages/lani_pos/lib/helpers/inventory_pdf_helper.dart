import 'dart:io';
import 'package:kurdish_pdf/pdf.dart';
import 'package:kurdish_pdf/widgets.dart' as pw;
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';
import '../models/inventory_models.dart';
import '../providers/product_provider.dart';
import 'kurdish_printing_helper.dart';

class InventoryPdfHelper {
  static Future<void> _saveAndOpen(pw.Document doc, String name) async {
    final bytes = await doc.save();
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$name');
    await file.writeAsBytes(bytes, flush: true);
    await OpenFilex.open(file.path);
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

  static Future<void> printCountSheet(StockCount count, ProductProvider products) async {
    final font = await _font();
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        theme: font != null ? pw.ThemeData.withFont(base: font) : null,
        textDirection: pw.TextDirection.rtl,
        build: (ctx) {
          final rows = <pw.Widget>[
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
                  'sys ${count.blind ? '—' : line.systemQty} | counted ______',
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

  static Future<void> printPeriodReport(Map<String, dynamic> report) async {
    final font = await _font();
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        theme: font != null ? pw.ThemeData.withFont(base: font) : null,
        textDirection: pw.TextDirection.rtl,
        build: (ctx) {
          final widgets = <pw.Widget>[
            pw.Text('Inventory period report', style: _style(font, size: 16, bold: true)),
            pw.SizedBox(height: 8),
            pw.Text(
              'Perfect: ${report['perfect']} (${(report['accuracyPct'] as num?)?.toStringAsFixed(1)}%)\n'
              'Shortage: ${report['shortage']} qty ${report['lossQty']} value ${report['lossValue']}\n'
              'Surplus: ${report['surplus']} qty ${report['surplusQty']} value ${report['surplusValue']}\n'
              'Net: ${report['netValue']}',
              style: _style(font, size: 11),
            ),
            pw.SizedBox(height: 12),
            pw.Text('Losses', style: _style(font, size: 12, bold: true)),
          ];
          for (final l in (report['lossLines'] as List? ?? [])) {
            widgets.add(
              pw.Text(
                '${l['productName']}: sys ${l['systemQty']} counted ${l['countedQty']} var ${l['variance']} val ${l['varianceValue']}',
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

  static Future<void> printShelfLabels(List<Map<String, dynamic>> rows) async {
    final font = await _font();
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        theme: font != null ? pw.ThemeData.withFont(base: font) : null,
        textDirection: pw.TextDirection.rtl,
        build: (ctx) => [
          pw.Text('Shelf / bin labels', style: _style(font, size: 14, bold: true)),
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
                        '${r['locationName']} · qty ${r['locationQty']}',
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
