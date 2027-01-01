import 'dart:typed_data';
import 'dart:ui' show Locale;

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
    required List<InvoiceItem> cartItems,
    required double subtotal,
    required double discountAmount,
    required double totalAmount,
    required double amountPaid,
    required double changeDue,
    required SettingsProvider settingsProvider,
    required AppLocalizations loc,
    String? cashierName,
    DateTime? soldAt,
  }) {
    return _build(
      cartItems: cartItems,
      subtotal: subtotal,
      discountAmount: discountAmount,
      totalAmount: totalAmount,
      amountPaid: amountPaid,
      changeDue: changeDue,
      settingsProvider: settingsProvider,
      loc: loc,
      cashierName: cashierName,
      soldAt: soldAt,
      debt: false,
    );
  }

  static Future<Uint8List> generateDebtReceipt({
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
    DateTime? soldAt,
  }) {
    return _build(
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
      soldAt: soldAt,
      debt: true,
    );
  }

  /// Slip number: seconds, day, minute, then hour, month, year, milliseconds.
  static String shortReceiptNumber(DateTime at) {
    String two(int n) => n.toString().padLeft(2, '0');
    final yy = (at.year % 100).toString().padLeft(2, '0');
    final ms = at.millisecond.toString().padLeft(3, '0');
    return '${two(at.second)}${two(at.day)}${two(at.minute)}${two(at.hour)}${two(at.month)}$yy$ms';
  }

  static Future<Uint8List> _build({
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
    DateTime? soldAt,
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
    final sold = soldAt ?? DateTime.now();
    final shortId = shortReceiptNumber(sold);
    final amountWords = KurdishNumberWords.iqdCurrency(totalAmount);
    final kurdishSlip = loc.locale.languageCode == 'ckb' ||
        _hasArabic(ReportBrand.businessName(settingsProvider)) ||
        _hasArabic(cashierName ?? '') ||
        _hasArabic(customerName ?? '') ||
        _hasArabic(amountWords) ||
        cartItems.any((item) => _hasArabic(item.displayName));
    final receiptLoc = kurdishSlip && loc.locale.languageCode == 'en'
        ? AppLocalizations(const Locale('ckb'))
        : loc;
    final pageRtl = receiptLoc.locale.languageCode == 'ar' ||
        receiptLoc.locale.languageCode == 'ckb' ||
        kurdishSlip;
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
        textDirection: pageRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Center(
                child: _text(
                  ReportBrand.businessName(settingsProvider),
                  style(size: 13, heavy: true),
                  pageRtl: pageRtl,
                  align: pw.TextAlign.center,
                ),
              ),
              if ((settingsProvider.phoneNumber ?? '').trim().isNotEmpty)
                pw.Center(
                  child: _text(
                    settingsProvider.phoneNumber!.trim(),
                    style(size: 9),
                    pageRtl: pageRtl,
                    align: pw.TextAlign.center,
                    forceLtr: true,
                  ),
                ),
              pw.SizedBox(height: 4),
              _rule(),
              pw.SizedBox(height: 4),
              if (debt)
                pw.Center(
                  child: _text(
                    receiptLoc.translate('debt_invoice'),
                    style(size: 11, heavy: true),
                    pageRtl: pageRtl,
                    align: pw.TextAlign.center,
                  ),
                ),
              _meta(receiptLoc.translate('invoice_number'), shortId, style(), pageRtl: pageRtl, ltrValue: true),
              _meta(
                receiptLoc.translate('date'),
                _formatDate(sold),
                style(),
                pageRtl: pageRtl,
                ltrValue: true,
              ),
              if ((cashierName ?? '').trim().isNotEmpty)
                _meta(receiptLoc.translate('cashier'), cashierName!.trim(), style(), pageRtl: pageRtl),
              if ((customerName ?? '').trim().isNotEmpty)
                _meta(receiptLoc.translate('customer'), customerName!.trim(), style(), pageRtl: pageRtl),
              if ((customerPhone ?? '').trim().isNotEmpty)
                _meta(receiptLoc.translate('phone'), customerPhone!.trim(), style(), pageRtl: pageRtl, ltrValue: true),
              if (dueDate != null)
                _meta(
                  receiptLoc.translate('due_date'),
                  _formatDate(dueDate, time: false),
                  style(),
                  pageRtl: pageRtl,
                  ltrValue: true,
                ),
              pw.SizedBox(height: 4),
              _rule(),
              pw.SizedBox(height: 4),
              ...cartItems.map((item) => _itemRow(item, receiptLoc, style, pageRtl: pageRtl)),
              pw.SizedBox(height: 2),
              _rule(),
              pw.SizedBox(height: 4),
              if (discountAmount > 0) ...[
                _amountRow(
                  receiptLoc.translate('subtotal'),
                  _money(subtotal, receiptLoc, cartItems),
                  style(),
                  pageRtl: pageRtl,
                ),
                _amountRow(
                  receiptLoc.translate('discount'),
                  '-${_money(discountAmount, receiptLoc, cartItems)}',
                  style(),
                  pageRtl: pageRtl,
                ),
              ],
              _amountRow(
                receiptLoc.translate('total'),
                _money(totalAmount, receiptLoc, cartItems),
                style(size: 12, heavy: true),
                pageRtl: pageRtl,
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 2, bottom: 2),
                child: _text(
                  amountWords,
                  style(size: 8),
                  pageRtl: true,
                  align: pageRtl ? pw.TextAlign.right : pw.TextAlign.left,
                ),
              ),
              if (!debt) ...[
                _amountRow(
                  receiptLoc.translate('paid'),
                  _money(amountPaid, receiptLoc, cartItems),
                  style(),
                  pageRtl: pageRtl,
                ),
                _amountRow(
                  receiptLoc.translate('change'),
                  _money(changeDue, receiptLoc, cartItems),
                  style(heavy: true),
                  pageRtl: pageRtl,
                ),
              ],
              if (debt) ...[
                pw.SizedBox(height: 4),
                _text(receiptLoc.translate('open_debt'), style(heavy: true), pageRtl: pageRtl),
                pw.SizedBox(height: 2),
                _text(receiptLoc.translate('debt_invoice_note'), style(size: 8), pageRtl: pageRtl),
              ],
              pw.SizedBox(height: 6),
              _rule(),
              pw.SizedBox(height: 6),
              pw.Center(
                child: pw.BarcodeWidget(
                  barcode: pw.Barcode.code128(),
                  data: shortId,
                  drawText: false,
                  width: 62 * PdfPageFormat.mm,
                  height: 12 * PdfPageFormat.mm,
                  color: black,
                ),
              ),
              pw.SizedBox(height: 6),
              pw.Center(
                child: _text(
                  receiptLoc.translate('thank_you_for_your_purchase'),
                  style(size: 10, heavy: true),
                  pageRtl: pageRtl,
                  align: pw.TextAlign.center,
                ),
              ),
              pw.SizedBox(height: 3),
              pw.Center(
                child: _text(
                  ReportBrand.madeBy(receiptLoc),
                  style(size: 7),
                  pageRtl: pageRtl,
                  align: pw.TextAlign.center,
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

  static final RegExp _arabicScript = RegExp(r'[\u0600-\u06FF]');

  static bool _hasArabic(String text) => _arabicScript.hasMatch(text);

  static pw.Widget _text(
    String text,
    pw.TextStyle style, {
    required bool pageRtl,
    pw.TextAlign? align,
    bool forceLtr = false,
  }) {
    final rtl = !forceLtr && _hasArabic(text);
    return pw.Text(
      text,
      style: style,
      textDirection: rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
      textAlign: align ??
          ((rtl || pageRtl) ? pw.TextAlign.right : pw.TextAlign.left),
    );
  }

  static pw.Widget _meta(
    String label,
    String value,
    pw.TextStyle style, {
    required bool pageRtl,
    bool ltrValue = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 1.5),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          _text(
            label,
            style,
            pageRtl: pageRtl,
            align: pageRtl ? pw.TextAlign.right : pw.TextAlign.left,
          ),
          pw.SizedBox(width: 6),
          pw.Expanded(
            child: _text(
              value,
              style,
              pageRtl: pageRtl,
              forceLtr: ltrValue,
              align: pageRtl ? pw.TextAlign.left : pw.TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _itemRow(
    InvoiceItem item,
    AppLocalizations loc,
    pw.TextStyle Function({double size, bool heavy}) style, {
    required bool pageRtl,
  }) {
    final unit = _lineUnit(item);
    final line = unit * item.quantity;
    final qtyPrice =
        '${item.quantity} × ${_formatUnit(item, loc)}';
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 5),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          _text(
            item.displayName,
            style(size: 10, heavy: true),
            pageRtl: pageRtl,
          ),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              _moneyLabel(qtyPrice, style(size: 9), pageRtl: pageRtl),
              _moneyLabel(
                _formatUnitAmount(item, line, loc),
                style(size: 9, heavy: true),
                pageRtl: pageRtl,
              ),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _amountRow(
    String label,
    String value,
    pw.TextStyle style, {
    required bool pageRtl,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Expanded(child: _text(label, style, pageRtl: pageRtl)),
          _moneyLabel(value, style, pageRtl: pageRtl),
        ],
      ),
    );
  }

  /// Keep the digits left-to-right and draw دینار right-to-left beside them.
  static pw.Widget _moneyLabel(
    String value,
    pw.TextStyle style, {
    required bool pageRtl,
  }) {
    return _text(
      value,
      style,
      pageRtl: pageRtl,
      forceLtr: !_hasArabic(value),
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
    return '$day ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}:${date.second.toString().padLeft(2, '0')}';
  }
}
