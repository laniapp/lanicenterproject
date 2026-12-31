import 'dart:io';
import 'package:flutter/services.dart';
import 'package:lani_pos/providers/settings_provider.dart';
import 'package:kurdish_pdf/pdf.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:kurdish_pdf/widgets.dart' as pw;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'app_localizations.dart';
import 'kurdish_printing_helper.dart';
import 'report_brand.dart';
import 'safe_date_format.dart';

class AdvancedReportsPdfHelper {
  static Future<Uint8List> generateReport({
    required AppLocalizations loc,
    SettingsProvider? settings,
  }) async {
    await KurdishPrintingHelper.initialize();
    final font = KurdishPrintingHelper.kurdishFont;
    final isRtl = loc.locale.languageCode == 'ar' || loc.locale.languageCode == 'ckb';

    final pdf = pw.Document();

    pdf.addPage(pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        theme: KurdishPrintingHelper.pdfTheme(),
        textDirection: isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
      ),
      footer: (context) => ReportBrand.madeByFooter(loc, font),
      build: (context) {
        return [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text(settings == null ? loc.translate('business_name') : ReportBrand.businessName(settings), style: pw.TextStyle(font: font, fontSize: 18, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 4),
                pw.Text(loc.translate('advanced_reports_title'), style: pw.TextStyle(font: font, fontSize: 12, color: PdfColors.grey700)),
              ]),
              pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
                pw.Text('${loc.translate('generated')}: ${SafeDateFormat.dateTime(DateTime.now())}', style: pw.TextStyle(font: font, fontSize: 10, color: PdfColors.grey700)),
              ]),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Divider(),
          pw.SizedBox(height: 8),
          // Summary box placeholder
          pw.Container(
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey300), borderRadius: pw.BorderRadius.circular(6)),
            child: pw.Text(loc.translate('financial_summary'), style: pw.TextStyle(font: font, fontSize: 10)),
          ),
          pw.SizedBox(height: 12),

          // Placeholder table: consumer of this helper can be updated later to pass tab-specific data
          pw.Text(loc.translate('no_data_available'), style: pw.TextStyle(font: font, fontSize: 10, color: PdfColors.grey700)),
          pw.SizedBox(height: 20),
          pw.Divider(),
          pw.SizedBox(height: 8),
          pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.Text('${loc.translate('prepared_by')}: ${loc.translate('unknown')}', style: pw.TextStyle(font: font, fontSize: 9, color: PdfColors.grey700)),
            pw.Text('${loc.translate('generated_on')}: ${SafeDateFormat.dateTime(DateTime.now())}', style: pw.TextStyle(font: font, fontSize: 9, color: PdfColors.grey700)),
          ])
        ];
      },
    ));

    return pdf.save();
  }

  /// Generate a generic table-based report. Headers and rows must be simple strings.
  /// summary: optional ordered map of label->value to display above the table (e.g., totals)
  static Future<Uint8List> generateReportForTable({
    required AppLocalizations loc,
    required String title,
    required List<String> headers,
    required List<List<String>> rows,
    String preparedBy = '',
    required SettingsProvider settings,
    Map<String, String>? summary,
  }) async {
    await KurdishPrintingHelper.initialize();
    final font = KurdishPrintingHelper.kurdishFont;
    final isRtl = loc.locale.languageCode == 'ar' || loc.locale.languageCode == 'ckb';

    final pdf = pw.Document();
    // Try to load logo image bytes if present in settings
    pw.MemoryImage? logoImage;
    Uint8List? logoBytesList;
  if (settings.showLogoInReport && settings.logoPath.isNotEmpty) {
      try {
        if (await File(settings.logoPath).exists()) {
          logoBytesList = await File(settings.logoPath).readAsBytes();
        } else {
          final logoBytes = await rootBundle.load(settings.logoPath);
          logoBytesList = logoBytes.buffer.asUint8List();
        }
        logoImage = pw.MemoryImage(logoBytesList);
      } catch (e) {
        logoImage = null;
        logoBytesList = null;
      }
    }
    pdf.addPage(pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        theme: KurdishPrintingHelper.pdfTheme(),
        textDirection: isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
        buildBackground: (pw.Context context) {
          if (!settings.watermarkEnabled) return pw.SizedBox();
          if (logoImage == null || logoBytesList == null) return pw.SizedBox();
          final page = context.page.pageFormat;
          final w = page.width;
          final h = page.height;
          final wmWidth = w * 0.6;
          final wmHeight = h * 0.6;
          return pw.Center(
            child: pw.Transform.rotate(
              angle: -20 * 3.1415926535 / 180,
              child: pw.Opacity(
                opacity: 0.18,
                child: pw.Image(logoImage, width: wmWidth, height: wmHeight, fit: pw.BoxFit.contain),
              ),
            ),
          );
        },
      ),
      footer: (context) => ReportBrand.madeByFooter(loc, font),
      build: (context) {
        return [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text(ReportBrand.businessName(settings), style: pw.TextStyle(font: font, fontSize: 18, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 4),
                pw.Text(title, style: pw.TextStyle(font: font, fontSize: 12, color: PdfColors.grey700)),
              ]),
              pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
                if (logoImage != null)
                  pw.Container(alignment: pw.Alignment.topRight, child: pw.Image(logoImage, width: 48, height: 48)),
                pw.Text('${loc.translate('generated')}: ${SafeDateFormat.dateTime(DateTime.now())}', style: pw.TextStyle(font: font, fontSize: 10, color: PdfColors.grey700)),
              ]),
            ],
          ),
          pw.SizedBox(height: 10),
          // Optional summary box (totals, counts). Wrap so many KPI labels stay on the page.
          if (summary != null && summary.isNotEmpty) pw.Container(
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey300), borderRadius: pw.BorderRadius.circular(6)),
            child: pw.Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                for (final entry in summary.entries)
                  pw.SizedBox(
                    width: 120,
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(entry.key, style: pw.TextStyle(font: font, fontSize: 10, fontWeight: pw.FontWeight.bold)),
                        pw.Text(entry.value, style: pw.TextStyle(font: font, fontSize: 10)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          pw.SizedBox(height: 8),
          pw.Directionality(
            textDirection: isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
            child: pw.Table.fromTextArray(
              headers: headers,
              data: rows,
              headerStyle: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold, fontSize: 10),
              cellStyle: pw.TextStyle(font: font, fontSize: 9),
              headerDecoration: pw.BoxDecoration(color: PdfColors.grey300),
              cellAlignment: isRtl ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Divider(),
          pw.SizedBox(height: 8),
          pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.Text('${loc.translate('prepared_by')}: ${preparedBy.isNotEmpty ? preparedBy : loc.translate('unknown')}', style: pw.TextStyle(font: font, fontSize: 9, color: PdfColors.grey700)),
            pw.Text('${loc.translate('generated_on')}: ${SafeDateFormat.dateTime(DateTime.now())}', style: pw.TextStyle(font: font, fontSize: 9, color: PdfColors.grey700)),
          ])
        ];
      },
    ));
    return pdf.save();
  }

  static Future<void> saveAndOpen(Uint8List bytes, {String fileName = 'report'}) async {
    if (kIsWeb) {
      // Web: not handled here
      return;
    }
    final dir = await getApplicationDocumentsDirectory();
    final outDir = Directory(p.join(dir.path, 'lani_pos_reports'));
    if (!await outDir.exists()) await outDir.create(recursive: true);
    final file = File(p.join(outDir.path, '$fileName.pdf'));
    await file.writeAsBytes(bytes);
    // Attempt to open the file on desktop platforms
    try {
      if (!kIsWeb) {
        // On Windows/Mac/Linux the system opener may not be available in Dart; leave file saved and user can open it.
      }
    } catch (_) {}
  }
}
