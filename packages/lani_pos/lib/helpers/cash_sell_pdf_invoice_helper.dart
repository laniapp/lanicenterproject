import 'package:logging/logging.dart';
import 'package:flutter/services.dart';
import 'dart:io';
import 'dart:math' as math;
import 'package:kurdish_pdf/pdf.dart';
import 'package:kurdish_pdf/widgets.dart' as pw;
import '../models/invoice_item.dart';
import '../providers/settings_provider.dart';
import '../helpers/kurdish_printing_helper.dart';
import 'app_localizations.dart';
import 'kurdish_number_words.dart';
import 'report_brand.dart';

class PdfInvoiceHelper {
  // Safe date formatting without locale dependencies
  static String _formatDateSafe(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  static Future<Uint8List> generateInvoice({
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
  bool forceBlackAndWhite = false,
  }) async {
  final log = Logger('CashSellPdfInvoiceHelper');
  log.info('Using PdfInvoiceHelper.generateInvoice');
  final pdf = pw.Document();

  // Initialize Kurdish printing helper with Rudaw font (for RTL scripts)
  await KurdishPrintingHelper.initialize();
  final bool isRtl = loc.locale.languageCode == 'ar' || loc.locale.languageCode == 'ckb';
  final rudawFont = KurdishPrintingHelper.kurdishFont;
  final activeFont = rudawFont;
  // Only per-call override controls B/W; global setting was removed.
  final bool effectiveBlackAndWhite = forceBlackAndWhite;

    // Load logo image if enabled (used for header as well as watermark)
    pw.MemoryImage? logoImage;
    Uint8List? logoBytesList;
  if (settingsProvider.showLogoInReport && settingsProvider.logoPath.isNotEmpty) {
      try {
        // If the path points to an existing filesystem file, read it from disk.
        if (await File(settingsProvider.logoPath).exists()) {
          logoBytesList = await File(settingsProvider.logoPath).readAsBytes();
        } else {
          // Fallback: try to load from asset bundle (original behavior)
          final logoBytes = await rootBundle.load(settingsProvider.logoPath);
          logoBytesList = logoBytes.buffer.asUint8List();
        }

  // Use original logo bytes for both color and B/W; caller may set forceBlackAndWhite
  logoImage = pw.MemoryImage(logoBytesList);
      } catch (e) {
        logoImage = null;
        logoBytesList = null;
      }
    }

    // Load QR code image
    pw.MemoryImage? qrImage;
    try {
      final qrBytes = await rootBundle.load('assets/images/qr-code.png');
      qrImage = pw.MemoryImage(qrBytes.buffer.asUint8List());
    } catch (e) {
      qrImage = null;
    }


    pdf.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(32),
          theme: KurdishPrintingHelper.pdfTheme(),
          textDirection: isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
          // draw a faint rotated watermark using the logo if available
          buildBackground: (pw.Context context) {
              // Only draw watermark if watermark setting is enabled and logo is available.
              if (!settingsProvider.watermarkEnabled) return pw.SizedBox();
              if (logoImage == null || logoBytesList == null) return pw.SizedBox();
              if (effectiveBlackAndWhite) {
                // If B/W, use the grayscale image we produced earlier (logoImage already grayscale)
              }
            final page = context.page.pageFormat;
            final w = page.width;
            final h = page.height;
            // Choose watermark size relative to page
            final wmWidth = w * 0.6;
            final wmHeight = h * 0.6;
            // center the watermark then rotate
            return pw.Center(
              child: pw.Transform.rotate(
                angle: -20 * math.pi / 180,
                child: pw.Opacity(
                  opacity: 0.22,
                  child: pw.Image(logoImage, width: wmWidth, height: wmHeight, fit: pw.BoxFit.contain),
                ),
              ),
            );
          },
        ),
        build: (pw.Context context) {
          return [
            // Modern Header
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(ReportBrand.businessName(settingsProvider), style: pw.TextStyle(font: activeFont, fontWeight: pw.FontWeight.bold, fontSize: 20, color: effectiveBlackAndWhite ? PdfColors.black : PdfColor.fromHex('#f97316'))),
                    if (loc.translate('business_bio').isNotEmpty)
                      pw.Text(loc.translate('business_bio'), style: pw.TextStyle(font: activeFont, fontSize: 10, color: effectiveBlackAndWhite ? PdfColors.black : PdfColors.grey600)),
                    if ((settingsProvider.phoneNumber ?? '').isNotEmpty)
                      pw.Text(settingsProvider.phoneNumber ?? '', style: pw.TextStyle(font: activeFont, fontSize: 10, color: effectiveBlackAndWhite ? PdfColors.black : PdfColors.grey600)),
                    if ((settingsProvider.email ?? '').isNotEmpty)
                      pw.Text(settingsProvider.email ?? '', style: pw.TextStyle(font: activeFont, fontSize: 10, color: effectiveBlackAndWhite ? PdfColors.black : PdfColors.grey600)),
                  ],
                ),
                if (logoImage != null)
                  pw.Container(
                    alignment: pw.Alignment.topRight,
                    child: pw.Image(logoImage, width: 60, height: 60),
                  ),
              ],
            ),
            pw.SizedBox(height: 12),
            pw.Divider(),
            // Invoice Info with barcode of the invoice ID
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('${loc.translate('invoice_number')}: $invoiceId', style: pw.TextStyle(font: activeFont, fontSize: 12, color: effectiveBlackAndWhite ? PdfColors.black : PdfColors.grey700)),
                    pw.SizedBox(height: 6),
                    // Barcode (code128) for the invoice id. Placed under the invoice number in the header.
                    pw.Container(
                      width: 160,
                      height: 36,
                      child: pw.BarcodeWidget(
                        barcode: pw.Barcode.code128(),
                        data: invoiceId,
                        drawText: false,
                        width: 160,
                        height: 36,
                        color: PdfColors.black,
                      ),
                    ),
                  ],
                ),
                pw.Text('${loc.translate('date')}: ${_formatDateSafe(DateTime.now())}', style: pw.TextStyle(font: activeFont, fontSize: 12, color: effectiveBlackAndWhite ? PdfColors.black : PdfColors.grey700)),
              ],
            ),
            pw.SizedBox(height: 10),
            // Customer & Cashier
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('${loc.translate('customer_name')}: ', style: pw.TextStyle(font: activeFont, fontWeight: pw.FontWeight.bold, fontSize: 12, color: effectiveBlackAndWhite ? PdfColors.black : null)),
                pw.Text('${loc.translate('cashier')}: ${cashierName ?? ''}', style: pw.TextStyle(font: activeFont, fontWeight: pw.FontWeight.bold, fontSize: 12, color: effectiveBlackAndWhite ? PdfColors.black : null)),
              ],
            ),
            pw.SizedBox(height: 18),
            // Modern Table
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.7),
              defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
              children: [
                pw.TableRow(
                  decoration: pw.BoxDecoration(color: PdfColors.grey300),
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(6),
                      child: pw.Text(loc.translate('description'), style: pw.TextStyle(font: activeFont, fontWeight: pw.FontWeight.bold, color: effectiveBlackAndWhite ? PdfColors.black : null)),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(6),
                      child: pw.Text(loc.translate('qty'), style: pw.TextStyle(font: activeFont, fontWeight: pw.FontWeight.bold, color: effectiveBlackAndWhite ? PdfColors.black : null)),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(6),
                      child: pw.Text(loc.translate('unit_price'), style: pw.TextStyle(font: activeFont, fontWeight: pw.FontWeight.bold, color: effectiveBlackAndWhite ? PdfColors.black : null)),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(6),
                      child: pw.Text(loc.translate('total'), style: pw.TextStyle(font: activeFont, fontWeight: pw.FontWeight.bold, color: effectiveBlackAndWhite ? PdfColors.black : null)),
                    ),
                  ],
                ),
                ...cartItems.map((item) => pw.TableRow(
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(6),
                      child: pw.Text(item.displayName, style: pw.TextStyle(font: activeFont)),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(6),
                      child: pw.Text(item.quantity.toString(), style: pw.TextStyle(font: activeFont)),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(6),
                      child: pw.Text('${item.salePriceIqd.toStringAsFixed(2)} ${loc.translate('iqd')}', style: pw.TextStyle(font: activeFont, fontSize: 10)),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(6),
                      child: pw.Text('${(item.salePriceIqd * item.quantity).toStringAsFixed(2)} ${loc.translate('iqd')}', style: pw.TextStyle(font: activeFont, fontWeight: pw.FontWeight.bold, fontSize: 10)),
                    ),
                  ],
                )),
              ],
            ),
            pw.SizedBox(height: 18),
            // Totals Section
            pw.Container(
              alignment: pw.Alignment.centerRight,
              child: pw.Container(
                width: 260,
                decoration: pw.BoxDecoration(
                  color: PdfColors.grey200,
                  borderRadius: pw.BorderRadius.circular(8),
                ),
                padding: const pw.EdgeInsets.all(12),
                child: pw.Table(
                  border: null,
                  children: [
                    if (discountAmount > 0) ...[
                      pw.TableRow(
                        children: [
                          pw.Text(loc.translate('subtotal'), style: pw.TextStyle(font: activeFont, fontWeight: pw.FontWeight.bold)),
                          pw.Text('${subtotal.toStringAsFixed(2)} ${loc.translate('iqd')}', textAlign: pw.TextAlign.right, style: pw.TextStyle(font: activeFont)),
                        ],
                      ),
                      pw.TableRow(
                        children: [
                          pw.Text(loc.translate('discount'), style: pw.TextStyle(font: activeFont, fontWeight: pw.FontWeight.bold)),
                          pw.Text('-${discountAmount.toStringAsFixed(2)} ${loc.translate('iqd')}', textAlign: pw.TextAlign.right, style: pw.TextStyle(font: activeFont)),
                        ],
                      ),
                    ],
                    pw.TableRow(
                      children: [
              pw.Text(loc.translate('total'), style: pw.TextStyle(font: activeFont, fontWeight: pw.FontWeight.bold, color: effectiveBlackAndWhite ? PdfColors.black : PdfColor.fromHex('#2563EB'))),
                pw.Text('${totalAmount.toStringAsFixed(2)} ${loc.translate('iqd')}', textAlign: pw.TextAlign.right, style: pw.TextStyle(font: activeFont, fontWeight: pw.FontWeight.bold, color: effectiveBlackAndWhite ? PdfColors.black : PdfColor.fromHex('#2563EB'))),
                      ],
                    ),
                    pw.TableRow(
                      children: [
                        pw.Text(loc.translate('amount_in_words'), style: pw.TextStyle(font: activeFont, fontWeight: pw.FontWeight.bold)),
                        pw.Text(
                          KurdishNumberWords.iqdCurrency(totalAmount),
                          textAlign: pw.TextAlign.right,
                          style: pw.TextStyle(font: activeFont, fontSize: 10),
                        ),
                      ],
                    ),
                    pw.TableRow(
                      children: [
                        pw.Text(loc.translate('paid'), style: pw.TextStyle(font: activeFont, fontWeight: pw.FontWeight.bold)),
                        pw.Text('${amountPaid.toStringAsFixed(2)} ${loc.translate('iqd')}', textAlign: pw.TextAlign.right, style: pw.TextStyle(font: activeFont)),
                      ],
                    ),
                    pw.TableRow(
                      children: [
                        pw.Text(loc.translate('change'), style: pw.TextStyle(font: activeFont, fontWeight: pw.FontWeight.bold)),
                        pw.Text('${changeDue.toStringAsFixed(2)} ${loc.translate('iqd')}', textAlign: pw.TextAlign.right, style: pw.TextStyle(font: activeFont)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            pw.SizedBox(height: 18),
            // Footer
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                if (qrImage != null)
                  pw.Container(
                    width: 60,
                    height: 60,
                    child: pw.Image(qrImage),
                  ),
                pw.Expanded(child: pw.Container()),
              ],
            ),
            pw.Spacer(),
                pw.Center(
              child: pw.Text(
                loc.translate('thank_you_for_your_purchase'),
                style: pw.TextStyle(
                  font: activeFont,
                  fontSize: 13,
                  color: effectiveBlackAndWhite ? PdfColors.black : PdfColor.fromHex('#2563EB'),
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
            ReportBrand.madeByFooter(loc, activeFont),
          ];
        },
      ),
    );

    return pdf.save();
  }
}
