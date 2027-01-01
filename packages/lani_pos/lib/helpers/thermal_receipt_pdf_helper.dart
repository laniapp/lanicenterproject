import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:kurdish_pdf/pdf.dart';
import 'package:kurdish_pdf/widgets.dart' as pw;

import '../models/invoice_item.dart';
import '../providers/settings_provider.dart';
import 'app_localizations.dart';
import 'kurdish_number_words.dart';
import 'kurdish_printing_helper.dart';
import 'report_brand.dart';

/// 80 mm market receipt. Black ink only, sans Kurdish face, cutter feed at the end.
class ThermalReceiptPdfHelper {
  static const double paperWidthMm = 80;
  static const double sideMarginMm = 4;
  static const double topMarginMm = 3;
  /// Blank feed so the cutter clears the last printed line.
  static const double cutterFeedMm = 18;

  static final NumberFormat _iqd = NumberFormat('#,##0');
  static final NumberFormat _usd = NumberFormat('#,##0.00');

  static PdfPageFormat get pageFormat => PdfPageFormat(
        paperWidthMm * PdfPageFormat.mm,
        double.infinity,
        marginLeft: sideMarginMm * PdfPageFormat.mm,
        marginRight: sideMarginMm * PdfPageFormat.mm,
        marginTop: topMarginMm * PdfPageFormat.mm,
        marginBottom: cutterFeedMm * PdfPageFormat.mm,
      );

  static Future<Uint8List> generateCashReceipt({
    required String invoiceId,
    required List<InvoiceItem> cartItems,
    required double subtotal,
    required double discountAmount,
    required double totalAmount,
    required double amountPaid,
    required double changeDue,
    required SettingsProvider settingsProvider,
    required AppLocalizations loc,
    String? cashierName,
  }) {
    return _build(
      invoiceId: invoiceId,
      cartItems: cartItems,
      subtotal: subtotal,
      discountAmount: discountAmount,
      totalAmount: totalAmount,
      amountPaid: amountPaid,
      changeDue: changeDue,
      settingsProvider: settingsProvider,
      loc: loc,
      cashierName: cashierName,
      debt: false,
    );
  }

  static Future<Uint8List> generateDebtReceipt({
    required String invoiceId,
    required List<InvoiceItem> cartItems,
    required double subtotal,
    required double discountAmount,
    required double totalAmount,
    required SettingsProvider settingsProvider,
    required AppLocalizations loc,
    String? cashierName,
    String? customerName,
    String? customerPhone,
    DateTime? dueDate,
  }) {
    return _build(
      invoiceId: invoiceId,
      cartItems: cartItems,
      subtotal: subtotal,
      discountAmount: discountAmount,
      totalAmount: totalAmount,
      amountPaid: 0,
      changeDue: 0,
      settingsProvider: settingsProvider,
      loc: loc,
      cashierName: cashierName,
      customerName: customerName,
      customerPhone: customerPhone,
      dueDate: dueDate,
      debt: true,
    );
  }

  static Future<Uint8List> _build({
    required String invoiceId,
    required List<InvoiceItem> cartItems,
    required double subtotal,
    required double discountAmount,
    required double totalAmount,
    required double amountPaid,
    required double changeDue,
    required SettingsProvider settingsProvider,
    required AppLocalizations loc,
    required bool debt,
    String? cashierName,
    String? customerName,
    String? customerPhone,
    DateTime? dueDate,
  }) async {
    await KurdishPrintingHelper.initialize();
    await KurdishPrintingHelper.ensureLabelFont(
      KurdishPrintingHelper.defaultReportFont,
    );
    final font = KurdishPrintingHelper.labelFont(
          KurdishPrintingHelper.defaultReportFont,
        ) ??
        KurdishPrintingHelper.kurdishFont;
    final bold = KurdishPrintingHelper.labelFont(
          KurdishPrintingHelper.defaultReportFont,
          bold: true,
        ) ??
        KurdishPrintingHelper.kurdishFontBold ??
        font;
    final isRtl =
        loc.locale.languageCode == 'ar' || loc.locale.languageCode == 'ckb';
    final pdf = pw.Document();
    final black = PdfColors.black;

    pw.TextStyle style({
      double size = 9.5,
      bool heavy = false,
    }) {
      return pw.TextStyle(
        font: heavy ? bold : font,
        fontFallback: KurdishPrintingHelper.fontFallback,
        fontSize: size,
        fontWeight: heavy ? pw.FontWeight.bold : pw.FontWeight.normal,
        color: black,
      );
    }

    pdf.addPage(
      pw.Page(
        pageFormat: pageFormat,
        theme: pw.ThemeData.withFont(
          base: font,
          bold: bold,
          fontFallback: KurdishPrintingHelper.fontFallback,
        ),
        textDirection: isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Center(
                child: pw.Text(
                  ReportBrand.businessName(settingsProvider),
                  textAlign: pw.TextAlign.center,
                  style: style(size: 13, heavy: true),
                ),
              ),
              if ((settingsProvider.phoneNumber ?? '').trim().isNotEmpty)
                pw.Center(
                  child: pw.Text(
                    settingsProvider.phoneNumber!.trim(),
                    textAlign: pw.TextAlign.center,
                    style: style(size: 9),
                  ),
                ),
              pw.SizedBox(height: 4),
              _rule(),
              pw.SizedBox(height: 4),
              if (debt)
                pw.Center(
                  child: pw.Text(
                    loc.translate('debt_invoice'),
                    style: style(size: 11, heavy: true),
                  ),
                ),
              _meta(loc.translate('invoice_number'), invoiceId, style(), ltrValue: true),
              _meta(
                loc.translate('date'),
                _formatDate(DateTime.now()),
                style(),
                ltrValue: true,
              ),
              if ((cashierName ?? '').trim().isNotEmpty)
                _meta(loc.translate('cashier'), cashierName!.trim(), style()),
              if ((customerName ?? '').trim().isNotEmpty)
                _meta(loc.translate('customer'), customerName!.trim(), style()),
              if ((customerPhone ?? '').trim().isNotEmpty)
                _meta(loc.translate('phone'), customerPhone!.trim(), style(), ltrValue: true),
              if (dueDate != null)
                _meta(
                  loc.translate('due_date'),
                  _formatDate(dueDate, time: false),
                  style(),
                  ltrValue: true,
                ),
              pw.SizedBox(height: 4),
              _rule(),
              pw.SizedBox(height: 4),
              ...cartItems.map((item) => _itemRow(item, loc, style)),
              pw.SizedBox(height: 2),
              _rule(),
              pw.SizedBox(height: 4),
              if (discountAmount > 0) ...[
                _amountRow(
                  loc.translate('subtotal'),
                  _money(subtotal, loc, cartItems),
                  style(),
                ),
                _amountRow(
                  loc.translate('discount'),
                  '-${_money(discountAmount, loc, cartItems)}',
                  style(),
                ),
              ],
              _amountRow(
                loc.translate('total'),
                _money(totalAmount, loc, cartItems),
                style(size: 12, heavy: true),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 2, bottom: 2),
                child: pw.Text(
                  KurdishNumberWords.iqdCurrency(totalAmount),
                  style: style(size: 8),
                ),
              ),
              if (!debt) ...[
                _amountRow(
                  loc.translate('paid'),
                  _money(amountPaid, loc, cartItems),
                  style(),
                ),
                _amountRow(
                  loc.translate('change'),
                  _money(changeDue, loc, cartItems),
                  style(heavy: true),
                ),
              ],
              if (debt) ...[
                pw.SizedBox(height: 4),
                pw.Text(loc.translate('open_debt'), style: style(heavy: true)),
                pw.SizedBox(height: 2),
                pw.Text(loc.translate('debt_invoice_note'), style: style(size: 8)),
              ],
              pw.SizedBox(height: 6),
              _rule(),
              pw.SizedBox(height: 6),
              pw.Center(
                child: pw.BarcodeWidget(
                  barcode: pw.Barcode.code128(),
                  data: invoiceId,
                  drawText: true,
                  width: 62 * PdfPageFormat.mm,
                  height: 12 * PdfPageFormat.mm,
                  color: black,
                  textStyle: style(size: 7),
                ),
              ),
              pw.SizedBox(height: 6),
              pw.Center(
                child: pw.Text(
                  loc.translate('thank_you_for_your_purchase'),
                  textAlign: pw.TextAlign.center,
                  style: style(size: 10, heavy: true),
                ),
              ),
              pw.SizedBox(height: 3),
              pw.Center(
                child: pw.Text(
                  ReportBrand.madeBy(loc),
                  style: style(size: 7),
                ),
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  static pw.Widget _rule() {
    return pw.Container(height: 0.8, color: PdfColors.black);
  }

  static pw.Widget _meta(
    String label,
    String value,
    pw.TextStyle style, {
    bool ltrValue = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 1.5),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('$label: ', style: style),
          pw.Expanded(
            child: pw.Text(
              value,
              style: style,
              textDirection: ltrValue ? pw.TextDirection.ltr : null,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _itemRow(
    InvoiceItem item,
    AppLocalizations loc,
    pw.TextStyle Function({double size, bool heavy}) style,
  ) {
    final unit = _lineUnit(item);
    final line = unit * item.quantity;
    final qtyPrice =
        '${item.quantity} × ${_formatUnit(item, loc)}';
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 5),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Text(item.displayName, style: style(size: 10, heavy: true)),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(qtyPrice, style: style(size: 9)),
              pw.Text(_formatUnitAmount(item, line, loc), style: style(size: 9, heavy: true)),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _amountRow(String label, String value, pw.TextStyle style) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Expanded(child: pw.Text(label, style: style)),
          pw.Text(value, style: style),
        ],
      ),
    );
  }

  static bool _usdLine(InvoiceItem item) =>
      item.salePriceIqd == 0 && item.salePriceUsd > 0;

  static double _lineUnit(InvoiceItem item) =>
      _usdLine(item) ? item.salePriceUsd : (item.salePriceIqd != 0 ? item.salePriceIqd : item.salePrice);

  static String _formatUnit(InvoiceItem item, AppLocalizations loc) {
    if (_usdLine(item)) {
      return '${_usd.format(item.salePriceUsd)} ${loc.translate('usd')}';
    }
    return '${_iqd.format(_lineUnit(item).round())} ${loc.translate('iqd')}';
  }

  static String _formatUnitAmount(
    InvoiceItem item,
    double amount,
    AppLocalizations loc,
  ) {
    if (_usdLine(item)) {
      return '${_usd.format(amount)} ${loc.translate('usd')}';
    }
    return '${_iqd.format(amount.round())} ${loc.translate('iqd')}';
  }

  static String _money(
    double amount,
    AppLocalizations loc,
    List<InvoiceItem> items,
  ) {
    final usdOnly = items.isNotEmpty && items.every(_usdLine);
    if (usdOnly) {
      return '${_usd.format(amount)} ${loc.translate('usd')}';
    }
    return '${_iqd.format(amount.round())} ${loc.translate('iqd')}';
  }

  static String _formatDate(DateTime date, {bool time = true}) {
    final day =
        '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
    if (!time) return day;
    return '$day ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }
}
