import 'dart:typed_data';
import 'package:kurdish_pdf/pdf.dart';
import 'package:flutter/material.dart';
import 'package:kurdish_pdf/widgets.dart' as pw;
import '../models/accountant_invoice.dart';
import '../providers/settings_provider.dart';
import '../helpers/app_localizations.dart';
import 'kurdish_printing_helper.dart';
import 'report_brand.dart';

class AccountantReportPdfHelper {
  static String _formatDate(DateTime d) {
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  static Future<Uint8List> generateReport({
    required List<AccountantInvoice> invoices,
    required SettingsProvider settings,
    required AppLocalizations loc,
    String title = 'Accounting Report',
    DateTimeRange? dateRange,
    String preparedBy = '',
  }) async {
    await KurdishPrintingHelper.initialize();
    final font = KurdishPrintingHelper.kurdishFont;
    final isRtl = loc.locale.languageCode == 'ar' || loc.locale.languageCode == 'ckb';

    final pdf = pw.Document();

    final totals = {
      'sales': 0.0,
      'purchases': 0.0,
      'returns': 0.0,
    };
    for (final inv in invoices) {
      if (inv.type == 'Sale') totals['sales'] = totals['sales']! + inv.totalAmount;
      if (inv.type == 'Purchase') totals['purchases'] = totals['purchases']! + inv.totalAmount;
      if (inv.type == 'Return') totals['returns'] = totals['returns']! + inv.totalAmount;
    }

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
          // Header
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(ReportBrand.businessName(settings), style: pw.TextStyle(font: font, fontSize: 18, fontWeight: pw.FontWeight.bold)),
                  pw.SizedBox(height: 4),
                  pw.Text(loc.translate('accounting_panel_title'), style: pw.TextStyle(font: font, fontSize: 12, color: PdfColors.grey700)),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(title, style: pw.TextStyle(font: font, fontSize: 14, fontWeight: pw.FontWeight.bold)),
                  pw.SizedBox(height: 4),
                  pw.Text('${loc.translate('date')}: ${_formatDate(DateTime.now())}', style: pw.TextStyle(font: font, fontSize: 10, color: PdfColors.grey700)),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Divider(),

          // Filters summary
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('${loc.translate('date')}: ${dateRange != null ? '${_formatDate(dateRange.start)} - ${_formatDate(dateRange.end)}' : loc.translate('all')}', style: pw.TextStyle(font: font, fontSize: 10)),
                  pw.SizedBox(height: 4),
                  pw.Text('${loc.translate('prepared_by')}: ${preparedBy.isNotEmpty ? preparedBy : loc.translate('unknown')}', style: pw.TextStyle(font: font, fontSize: 10)),
                ],
              ),
              pw.Container(
                width: 260,
                padding: const pw.EdgeInsets.all(8),
                decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey300), borderRadius: pw.BorderRadius.circular(6)),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                      pw.Text(loc.translate('total_sales'), style: pw.TextStyle(font: font, fontSize: 10, fontWeight: pw.FontWeight.bold)),
                      pw.Text('${totals['sales']!.toStringAsFixed(2)} ${loc.translate('iqd')}', style: pw.TextStyle(font: font, fontSize: 10, color: PdfColor.fromHex('#16a34a'))),
                    ]),
                    pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                      pw.Text(loc.translate('total_purchases'), style: pw.TextStyle(font: font, fontSize: 10, fontWeight: pw.FontWeight.bold)),
                      pw.Text('${totals['purchases']!.toStringAsFixed(2)} ${loc.translate('iqd')}', style: pw.TextStyle(font: font, fontSize: 10, color: PdfColor.fromHex('#dc2626'))),
                    ]),
                    pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                      pw.Text(loc.translate('total_returns'), style: pw.TextStyle(font: font, fontSize: 10, fontWeight: pw.FontWeight.bold)),
                      pw.Text('${totals['returns']!.toStringAsFixed(2)} ${loc.translate('iqd')}', style: pw.TextStyle(font: font, fontSize: 10, color: PdfColor.fromHex('#f59e0b'))),
                    ]),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 12),

          // Table header
          pw.Table.fromTextArray(
            headers: [
              loc.translate('invoice_number'),
              loc.translate('type'),
              loc.translate('date'),
              loc.translate('customer'),
              loc.translate('total'),
              loc.translate('user'),
              loc.translate('status'),
            ],
            data: invoices.isEmpty
                ? [
                    [
                      loc.translate('no_data_available'),
                      '',
                      '',
                      '',
                      '',
                      '',
                      '',
                    ]
                  ]
                : invoices.map((inv) => [
              inv.id,
              _localizedType(inv.type, loc),
              _formatDate(inv.date),
              inv.customerName,
              '${inv.totalAmount.toStringAsFixed(2)} ${loc.translate('iqd')}',
              // Display user id (resolved to full name earlier in UI if needed)
              inv.userId,
              _localizedStatus(inv.status, loc),
            ]).toList(),
            headerStyle: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold, fontSize: 10),
            cellStyle: pw.TextStyle(font: font, fontSize: 9),
            headerDecoration: pw.BoxDecoration(color: PdfColors.grey300),
            cellAlignment: pw.Alignment.centerLeft,
            columnWidths: {
              0: pw.FlexColumnWidth(2),
              1: pw.FlexColumnWidth(1.2),
              2: pw.FlexColumnWidth(1.4),
              3: pw.FlexColumnWidth(2.2),
              4: pw.FlexColumnWidth(1.4),
              5: pw.FlexColumnWidth(1.6),
              6: pw.FlexColumnWidth(1.2),
            },
          ),

          pw.SizedBox(height: 12),
          pw.Divider(),
          pw.SizedBox(height: 8),
          // Footer summary
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('${loc.translate('generated_on')}: ${_formatDate(DateTime.now())}', style: pw.TextStyle(font: font, fontSize: 9, color: PdfColors.grey700)),
              pw.Text('${loc.translate('prepared_by')}: ${preparedBy.isNotEmpty ? preparedBy : loc.translate('unknown')}', style: pw.TextStyle(font: font, fontSize: 9, color: PdfColors.grey700)),
            ],
          ),
        ];
      },
    ));

    return pdf.save();
  }

  static String _localizedType(String type, AppLocalizations loc) {
    final key = type.toLowerCase();
    return loc.translate(key);
  }

  static String _localizedStatus(dynamic status, AppLocalizations loc) {
    try {
      // status might be an enum like InvoiceStatus.normal or a string
      final raw = status is String ? status : status.toString().split('.').last;
      return loc.translate(raw);
    } catch (_) {
      return status.toString();
    }
  }
}
