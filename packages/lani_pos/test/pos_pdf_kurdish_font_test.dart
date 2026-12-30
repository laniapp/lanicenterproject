import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kurdish_pdf/pdf.dart';
import 'package:lani_pos/helpers/advanced_reports_pdf_helper.dart';
import 'package:lani_pos/helpers/app_localizations.dart';
import 'package:lani_pos/helpers/kurdish_printing_helper.dart';
import 'package:lani_pos/providers/settings_provider.dart';
import 'package:kurdish_pdf/widgets.dart' as pw;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  test('POS report PDFs embed a font that can draw Sorani', () async {
    await KurdishPrintingHelper.initialize();
    expect(KurdishPrintingHelper.kurdishFont, isNotNull);

    final pdf = pw.Document();
    pdf.addPage(
      pw.Page(
        theme: KurdishPrintingHelper.pdfTheme(),
        build: (_) => pw.Text(
          'کەشفی حیسابی قەرز',
          textDirection: pw.TextDirection.rtl,
        ),
      ),
    );
    final bytes = await pdf.save();
    expect(bytes.length, greaterThan(500));
    final asText = String.fromCharCodes(bytes);
    expect(asText.contains('Helvetica'), isFalse);
    expect(asText.contains('LaniSansUiKurdishPdf'), isTrue);
  });

  test('POS PDF font keeps shaped Kurdish letters ە ڕ ڵ ێ', () async {
    await KurdishPrintingHelper.initialize();
    final font = KurdishPrintingHelper.kurdishFont;
    final pdf = pw.Document();
    pdf.addPage(
      pw.Page(
        theme: KurdishPrintingHelper.pdfTheme(),
        textDirection: pw.TextDirection.rtl,
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Text('ڕاپۆرتی ڕۆژانە', style: pw.TextStyle(font: font, fontSize: 16)),
            pw.Text('قەرزی پسووڵە', style: pw.TextStyle(font: font, fontSize: 14)),
            pw.Text('شەنکار مەردان', style: pw.TextStyle(font: font, fontSize: 14)),
            pw.Text('هانا عەبدوڵا', style: pw.TextStyle(font: font, fontSize: 14)),
            pw.Text('کڕیار قەرزدارە', style: pw.TextStyle(font: font, fontSize: 14)),
            pw.Text('پەیام نووری', style: pw.TextStyle(font: font, fontSize: 14)),
            pw.Text('حیسابی سەرەتا', style: pw.TextStyle(font: font, fontSize: 14)),
            pw.Text('هەموو کاشرەکان', style: pw.TextStyle(font: font, fontSize: 14)),
            pw.Text('چای ڤانێلیا ژمارە', style: pw.TextStyle(font: font, fontSize: 14)),
            pw.Text('ڵا عەبدوڵڵا', style: pw.TextStyle(font: font, fontSize: 14)),
            pw.Text('ە ڕ ڵ ێ ۆ ڤ چ پ گ ک ی ھ ه', style: pw.TextStyle(font: font, fontSize: 16)),
            pw.Text('sal-0278  30/12/2026', style: pw.TextStyle(font: font, fontSize: 12)),
            pw.Text('ڕاپۆرتی ڕۆژانە', style: pw.TextStyle(font: KurdishPrintingHelper.kurdishFontBold, fontSize: 16, fontWeight: pw.FontWeight.bold)),
          ],
        ),
      ),
    );
    final bytes = await pdf.save();
    final out = File('/tmp/lani-pos-verify/ckb-shaped-letters.pdf');
    await out.parent.create(recursive: true);
    await out.writeAsBytes(bytes, flush: true);
    expect(String.fromCharCodes(bytes).contains('LaniSansUiKurdishPdf'), isTrue);
  });

  test('ckb table report PDF keeps Sorani labels', () async {
    await KurdishPrintingHelper.initialize();
    final loc = AppLocalizations(const Locale('ckb'));
    final font = KurdishPrintingHelper.kurdishFont;
    final pdf = pw.Document();
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        theme: KurdishPrintingHelper.pdfTheme(),
        textDirection: pw.TextDirection.rtl,
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Text(loc.translate('person_debt_report'), style: pw.TextStyle(font: font, fontSize: 16, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 8),
            pw.Text('${loc.translate('opening_balance')}: 0'),
            pw.Text('${loc.translate('closing_balance')}: 174,750'),
            pw.Text('${loc.translate('status_label')}: ${loc.translate('customer_owes')}'),
            pw.SizedBox(height: 8),
            pw.Table.fromTextArray(
              headers: [
                loc.translate('date'),
                loc.translate('description'),
                loc.translate('debt_in'),
                loc.translate('payment_out'),
                loc.translate('running_balance'),
              ],
              data: const [
                ['18/10/2026', 'sal-0035', '211250', '', '211250'],
              ],
              headerStyle: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold, fontSize: 10),
              cellStyle: pw.TextStyle(font: font, fontSize: 9),
            ),
          ],
        ),
      ),
    );
    final bytes = await pdf.save();
    final out = File('/tmp/lani-pos-verify/ckb-debt-statement.pdf');
    await out.parent.create(recursive: true);
    await out.writeAsBytes(bytes, flush: true);
    expect(bytes.length, greaterThan(1000));
  });

  test('live ckb table report helper embeds the Kurdish PDF font', () async {
    final loc = AppLocalizations(const Locale('ckb'));
    final settings = SettingsProvider();
    final bytes = await AdvancedReportsPdfHelper.generateReportForTable(
      loc: loc,
      title: '${loc.translate('person_debt_report')} — پەیام نووری',
      headers: [
        loc.translate('date'),
        loc.translate('description'),
        loc.translate('debt_in'),
        loc.translate('payment_out'),
        loc.translate('running_balance'),
      ],
      rows: const [
        ['29/10/2026', 'قەرزی پسووڵە sal-0278', '35,750', '', '40,750'],
        ['17/11/2026', 'پارەی پێشەکی پسووڵە sal-0143', '', '5,000', '110,750'],
      ],
      preparedBy: 'شەنکار مەردان',
      settings: settings,
      summary: {
        loc.translate('opening_balance'): '5,000',
        loc.translate('closing_balance'): '110,750',
      },
    );
    final out = File('/tmp/lani-pos-verify/ckb-live-helper-statement.pdf');
    await out.parent.create(recursive: true);
    await out.writeAsBytes(bytes, flush: true);
    final asText = String.fromCharCodes(bytes);
    expect(asText.contains('Helvetica'), isFalse);
    expect(asText.contains('LaniSansUiKurdishPdf'), isTrue);
    expect(asText.contains('NotoKufiArabic'), isFalse);
    settings.dispose();
  });

  test('settings report font choice is embedded in the PDF', () async {
    const faces = <String, String>{
      'notoSansArabic': 'LaniSansKurdishPdf',
      'notoSansArabicUi': 'LaniSansUiKurdishPdf',
      'amiri': 'LaniAmiriKurdishPdf',
      'scheherazade': 'LaniScheherKurdishPdf',
    };
    for (final entry in faces.entries) {
      SharedPreferences.setMockInitialValues({'reportFont': entry.key});
      KurdishPrintingHelper.reset();
      await KurdishPrintingHelper.initialize();
      final font = KurdishPrintingHelper.kurdishFont;
      expect(font, isNotNull, reason: entry.key);
      final pdf = pw.Document();
      pdf.addPage(
        pw.Page(
          theme: KurdishPrintingHelper.pdfTheme(),
          textDirection: pw.TextDirection.rtl,
          build: (_) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Text('ڕاپۆرتی ڕۆژانە', style: pw.TextStyle(font: font, fontSize: 16)),
              pw.Text('قەرزی پسووڵە', style: pw.TextStyle(font: font, fontSize: 14)),
              pw.Text('هانا عەبدوڵا', style: pw.TextStyle(font: font, fontSize: 14)),
              pw.Text('چای ڤانێلیا لا هەموو', style: pw.TextStyle(font: font, fontSize: 14)),
              pw.Text('sal-0278  30/12/2026', style: pw.TextStyle(font: font, fontSize: 12)),
            ],
          ),
        ),
      );
      final bytes = await pdf.save();
      final out = File('/tmp/lani-pos-verify/ckb-report-font-${entry.key}.pdf');
      await out.parent.create(recursive: true);
      await out.writeAsBytes(bytes, flush: true);
      expect(String.fromCharCodes(bytes).contains(entry.value), isTrue, reason: entry.key);
    }
    SharedPreferences.setMockInitialValues({});
    KurdishPrintingHelper.reset();
  });

  test('table report PDF builds with an empty row and a wide summary', () async {
    final loc = AppLocalizations(const Locale('ckb'));
    final settings = SettingsProvider();
    final bytes = await AdvancedReportsPdfHelper.generateReportForTable(
      loc: loc,
      title: loc.translate('accountant_overview'),
      headers: [loc.translate('metric'), loc.translate('value')],
      rows: [
        [loc.translate('no_data_available'), ''],
      ],
      preparedBy: 'Admin',
      settings: settings,
      summary: {
        loc.translate('total_sales_display'): '0',
        loc.translate('transactions'): '0',
        loc.translate('debt_payments'): '0',
        loc.translate('expenditures'): '0',
        loc.translate('available_balance'): '0',
        loc.translate('customers_owe_shop'): '0',
        loc.translate('shop_owes_customers'): '0',
        loc.translate('bank_balance'): '0',
      },
    );
    expect(bytes.length, greaterThan(500));
    expect(String.fromCharCodes(bytes).contains('LaniSansUiKurdishPdf'), isTrue);
    settings.dispose();
  });
}
