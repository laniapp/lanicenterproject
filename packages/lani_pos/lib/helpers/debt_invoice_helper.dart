import 'package:logging/logging.dart';
import 'dart:typed_data';
import 'package:kurdish_pdf/pdf.dart';
import 'package:kurdish_pdf/widgets.dart' as pw;
import 'package:intl/intl.dart';
import '../models/invoice_item.dart';
import '../providers/settings_provider.dart';
import '../helpers/kurdish_printing_helper.dart';
import '../helpers/app_localizations.dart';
import '../helpers/kurdish_number_words.dart';
import 'report_brand.dart';

class DebtInvoiceHelper {
  static Future<Uint8List> generateDebtInvoice({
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
    String? customerName,
    String? customerPhone,
    DateTime? dueDate,
  }) async {
  final log = Logger('DebtInvoiceHelper');
  log.info('Using DebtInvoiceHelper.generateDebtInvoice');
  final pdf = pw.Document();
    await KurdishPrintingHelper.initialize();
    final isRtl = loc.locale.languageCode == 'ar' || loc.locale.languageCode == 'ckb';
    final font = KurdishPrintingHelper.kurdishFont;
    final currencyFormat = NumberFormat("#,##0");
      final primaryColor = PdfColor.fromHex('#2563EB');
      final primarySoft = PdfColor.fromHex('#EFF6FF');
      final borderColor = PdfColor.fromHex('#cbd5e1');
      final mutedText = PdfColors.grey600;
      final noteBackground = PdfColor.fromHex('#EFF6FF');
      final noteBorder = PdfColor.fromHex('#93C5FD');

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        theme: KurdishPrintingHelper.pdfTheme(),
        textDirection: isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
          build: (ctx) => pw.Padding(
            padding: const pw.EdgeInsets.all(28),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.all(18),
                  decoration: pw.BoxDecoration(
                    color: primarySoft,
                    borderRadius: pw.BorderRadius.circular(14),
                    border: pw.Border.all(color: borderColor),
                  ),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Expanded(
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              ReportBrand.businessName(settingsProvider),
                              style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold, fontSize: 20, color: primaryColor),
                            ),
                            if (loc.translate('business_bio').isNotEmpty) ...[
                              pw.SizedBox(height: 6),
                              pw.Text(loc.translate('business_bio'), style: pw.TextStyle(font: font, fontSize: 10, color: mutedText)),
                            ],
                            if ((settingsProvider.phoneNumber ?? '').isNotEmpty)
                              pw.Padding(
                                padding: const pw.EdgeInsets.only(top: 4),
                                child: pw.Text(settingsProvider.phoneNumber ?? '', style: pw.TextStyle(font: font, fontSize: 10, color: mutedText)),
                              ),
                            if ((settingsProvider.email ?? '').isNotEmpty)
                              pw.Padding(
                                padding: const pw.EdgeInsets.only(top: 2),
                                child: pw.Text(settingsProvider.email ?? '', style: pw.TextStyle(font: font, fontSize: 10, color: mutedText)),
                              ),
                          ],
                        ),
                      ),
                      pw.SizedBox(width: 16),
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.end,
                        children: [
                          pw.Container(
                            padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: pw.BoxDecoration(
                              color: primaryColor,
                              borderRadius: pw.BorderRadius.circular(999),
                            ),
                            child: pw.Text(
                              loc.translate('debt_invoice'),
                              style: pw.TextStyle(font: font, fontSize: 15, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                            ),
                          ),
                          pw.SizedBox(height: 10),
                          pw.Container(
                            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: pw.BoxDecoration(
                              color: PdfColor.fromHex('#f8fafc'),
                              borderRadius: pw.BorderRadius.circular(999),
                              border: pw.Border.all(color: borderColor),
                            ),
                            child: pw.Text(
                              loc.translate('open_debt'),
                              style: pw.TextStyle(font: font, fontSize: 10, fontWeight: pw.FontWeight.bold, color: primaryColor),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(height: 16),
                pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.all(16),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.white,
                    borderRadius: pw.BorderRadius.circular(14),
                    border: pw.Border.all(color: borderColor),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Row(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Expanded(
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text('${loc.translate('invoice_number')}: $invoiceId', style: pw.TextStyle(font: font, fontSize: 12, fontWeight: pw.FontWeight.bold)),
                                pw.SizedBox(height: 6),
                                pw.Text('${loc.translate('date')}: ${DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now())}', style: pw.TextStyle(font: font, fontSize: 11, color: mutedText)),
                                if (dueDate != null)
                                  pw.Padding(
                                    padding: const pw.EdgeInsets.only(top: 4),
                                    child: pw.Text('${loc.translate('due_date')}: ${DateFormat('dd/MM/yyyy').format(dueDate)}', style: pw.TextStyle(font: font, fontSize: 11, color: mutedText)),
                                  ),
                              ],
                            ),
                          ),
                          pw.SizedBox(width: 16),
                          pw.Expanded(
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                if (customerName != null)
                                  pw.Text(
                                    '${loc.translate('customer')}: $customerName${customerPhone != null && customerPhone.isNotEmpty ? ' ($customerPhone)' : ''}',
                                    style: pw.TextStyle(font: font, fontSize: 11, color: mutedText),
                                  ),
                                if (cashierName != null)
                                  pw.Padding(
                                    padding: const pw.EdgeInsets.only(top: 4),
                                    child: pw.Text('${loc.translate('cashier')}: $cashierName', style: pw.TextStyle(font: font, fontSize: 11, color: mutedText)),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(height: 18),
                pw.Table(
                  border: pw.TableBorder.all(color: borderColor, width: 0.7),
                  defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
                  children: [
                    isRtl
                        ? pw.TableRow(
                            decoration: pw.BoxDecoration(color: primaryColor),
                            children: [
                              pw.Padding(padding: const pw.EdgeInsets.all(9), child: pw.Text(loc.translate('total'), style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold, color: PdfColors.white))),
                              pw.Padding(padding: const pw.EdgeInsets.all(9), child: pw.Text(loc.translate('price'), style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold, color: PdfColors.white))),
                              pw.Padding(padding: const pw.EdgeInsets.all(9), child: pw.Text(loc.translate('quantity'), style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold, color: PdfColors.white))),
                              pw.Padding(padding: const pw.EdgeInsets.all(9), child: pw.Text(loc.translate('product'), style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold, color: PdfColors.white))),
                            ],
                          )
                        : pw.TableRow(
                            decoration: pw.BoxDecoration(color: primaryColor),
                            children: [
                              pw.Padding(padding: const pw.EdgeInsets.all(9), child: pw.Text(loc.translate('product'), style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold, color: PdfColors.white))),
                              pw.Padding(padding: const pw.EdgeInsets.all(9), child: pw.Text(loc.translate('quantity'), style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold, color: PdfColors.white))),
                              pw.Padding(padding: const pw.EdgeInsets.all(9), child: pw.Text(loc.translate('price'), style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold, color: PdfColors.white))),
                              pw.Padding(padding: const pw.EdgeInsets.all(9), child: pw.Text(loc.translate('total'), style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold, color: PdfColors.white))),
                            ],
                          ),
                    ...cartItems.map(
                      (item) => isRtl
                          ? pw.TableRow(
                              decoration: const pw.BoxDecoration(color: PdfColors.white),
                              children: [
                                pw.Padding(
                                  padding: const pw.EdgeInsets.all(8),
                                  child: pw.Column(
                                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                                    children: [
                                      pw.Text(currencyFormat.format(item.salePrice * item.quantity), style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold)),
                                      pw.Text('${(item.salePriceUsd * item.quantity).toStringAsFixed(2)} ${loc.translate('usd')}', style: pw.TextStyle(fontSize: 8, color: mutedText, font: font)),
                                    ],
                                  ),
                                ),
                                pw.Padding(
                                  padding: const pw.EdgeInsets.all(8),
                                  child: pw.Column(
                                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                                    children: [
                                      pw.Text(currencyFormat.format(item.salePrice), style: pw.TextStyle(font: font)),
                                      pw.Text('${item.salePriceUsd.toStringAsFixed(2)} ${loc.translate('usd')}', style: pw.TextStyle(fontSize: 8, color: mutedText, font: font)),
                                    ],
                                  ),
                                ),
                                pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text(item.quantity.toString(), style: pw.TextStyle(font: font))),
                                pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text(item.displayName, style: pw.TextStyle(font: font))),
                              ],
                            )
                          : pw.TableRow(
                              decoration: const pw.BoxDecoration(color: PdfColors.white),
                              children: [
                                pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text(item.displayName, style: pw.TextStyle(font: font))),
                                pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text(item.quantity.toString(), style: pw.TextStyle(font: font))),
                                pw.Padding(
                                  padding: const pw.EdgeInsets.all(8),
                                  child: pw.Column(
                                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                                    children: [
                                      pw.Text(currencyFormat.format(item.salePrice), style: pw.TextStyle(font: font)),
                                      pw.Text('${item.salePriceUsd.toStringAsFixed(2)} ${loc.translate('usd')}', style: pw.TextStyle(fontSize: 8, color: mutedText, font: font)),
                                    ],
                                  ),
                                ),
                                pw.Padding(
                                  padding: const pw.EdgeInsets.all(8),
                                  child: pw.Column(
                                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                                    children: [
                                      pw.Text(currencyFormat.format(item.salePrice * item.quantity), style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold)),
                                      pw.Text('${(item.salePriceUsd * item.quantity).toStringAsFixed(2)} ${loc.translate('usd')}', style: pw.TextStyle(fontSize: 8, color: mutedText, font: font)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 18),
                pw.Row(
                  mainAxisAlignment: isRtl ? pw.MainAxisAlignment.start : pw.MainAxisAlignment.end,
                  children: [
                    pw.Container(
                      width: 280,
                      padding: const pw.EdgeInsets.all(14),
                      decoration: pw.BoxDecoration(
                        color: PdfColor.fromHex('#f8fafc'),
                        borderRadius: pw.BorderRadius.circular(14),
                        border: pw.Border.all(color: borderColor),
                      ),
                      child: pw.Table(
                        border: null,
                        children: [
                          pw.TableRow(
                            children: [
                              pw.Text(loc.translate('subtotal'), style: pw.TextStyle(font: font, fontSize: 11, color: mutedText)),
                              pw.Text('${subtotal.toStringAsFixed(2)} ${loc.translate('iqd')}', textAlign: pw.TextAlign.right, style: pw.TextStyle(font: font, fontSize: 11)),
                            ],
                          ),
                          pw.TableRow(
                            children: [
                              pw.Padding(
                                padding: const pw.EdgeInsets.only(top: 2),
                                child: pw.Text(loc.translate('subtotal_usd'), style: pw.TextStyle(font: font, fontSize: 9, color: mutedText)),
                              ),
                              pw.Padding(
                                padding: const pw.EdgeInsets.only(top: 2),
                                child: pw.Text('${settingsProvider.usdToIqd != null && settingsProvider.usdToIqd! > 0 ? (subtotal / settingsProvider.usdToIqd!).toStringAsFixed(2) : '-'} ${loc.translate('usd')}', textAlign: pw.TextAlign.right, style: pw.TextStyle(font: font, fontSize: 9, color: mutedText)),
                              ),
                            ],
                          ),
                          if (discountAmount > 0) ...[
                            pw.TableRow(
                              children: [
                                pw.Padding(
                                  padding: const pw.EdgeInsets.only(top: 6),
                                  child: pw.Text(loc.translate('discount'), style: pw.TextStyle(font: font, fontSize: 11, color: mutedText)),
                                ),
                                pw.Padding(
                                  padding: const pw.EdgeInsets.only(top: 6),
                                  child: pw.Text('-${discountAmount.toStringAsFixed(2)} ${loc.translate('iqd')}', textAlign: pw.TextAlign.right, style: pw.TextStyle(font: font, fontSize: 11)),
                                ),
                              ],
                            ),
                          ],
                          pw.TableRow(
                            children: [
                              pw.Padding(
                                padding: const pw.EdgeInsets.only(top: 10),
                                child: pw.Text(loc.translate('total'), style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold, fontSize: 14, color: primaryColor)),
                              ),
                              pw.Padding(
                                padding: const pw.EdgeInsets.only(top: 10),
                                child: pw.Text('${totalAmount.toStringAsFixed(2)} ${loc.translate('iqd')}', textAlign: pw.TextAlign.right, style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold, fontSize: 14, color: primaryColor)),
                              ),
                            ],
                          ),
                          pw.TableRow(
                            children: [
                              pw.Padding(
                                padding: const pw.EdgeInsets.only(top: 4),
                                child: pw.Text(loc.translate('amount_in_words'), style: pw.TextStyle(font: font, fontSize: 10, color: mutedText)),
                              ),
                              pw.Padding(
                                padding: const pw.EdgeInsets.only(top: 4),
                                child: pw.Text(
                                  KurdishNumberWords.iqdCurrency(totalAmount),
                                  textAlign: pw.TextAlign.right,
                                  style: pw.TextStyle(font: font, fontSize: 10, color: mutedText),
                                ),
                              ),
                            ],
                          ),
                          pw.TableRow(
                            children: [
                              pw.Padding(
                                padding: const pw.EdgeInsets.only(top: 2),
                                child: pw.Text(loc.translate('total_usd'), style: pw.TextStyle(font: font, fontSize: 9, color: mutedText)),
                              ),
                              pw.Padding(
                                padding: const pw.EdgeInsets.only(top: 2),
                                child: pw.Text('${settingsProvider.usdToIqd != null && settingsProvider.usdToIqd! > 0 ? (totalAmount / settingsProvider.usdToIqd!).toStringAsFixed(2) : '-'} ${loc.translate('usd')}', textAlign: pw.TextAlign.right, style: pw.TextStyle(font: font, fontSize: 9, color: mutedText)),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 20),
                pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.all(14),
                  decoration: pw.BoxDecoration(
                    color: noteBackground,
                    borderRadius: pw.BorderRadius.circular(12),
                    border: pw.Border.all(color: noteBorder),
                  ),
                  child: pw.Text(
                    loc.translate('debt_invoice_note'),
                    style: pw.TextStyle(font: font, fontSize: 11, color: PdfColor.fromHex('#9a3412')),
                  ),
                ),
                pw.SizedBox(height: 8),
                ReportBrand.madeByFooter(loc, font),
              ],
            ),
          ),
      ),
    );
    return pdf.save();
  }
}
