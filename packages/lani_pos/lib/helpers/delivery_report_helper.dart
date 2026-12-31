import 'package:kurdish_pdf/pdf.dart';
import 'package:kurdish_pdf/widgets.dart' as pw;
import 'package:flutter/services.dart';
import '../helpers/kurdish_printing_helper.dart';
import '../helpers/app_localizations.dart';
import '../providers/settings_provider.dart';
import '../models/delivery.dart';
import 'report_brand.dart';

class DeliveryReportHelper {
  static Future<Uint8List> generateDeliveryReport({
    required Delivery delivery,
    required SettingsProvider settingsProvider,
    required AppLocalizations loc,
  }) async {

    await KurdishPrintingHelper.initialize();
    final font = KurdishPrintingHelper.kurdishFont;
    final isRtl = loc.locale.languageCode == 'ar' || loc.locale.languageCode == 'ckb';

    // Calculate totals from items and deliveryFee
    final subtotal = delivery.items.fold<double>(0.0, (sum, item) => sum + (item.salePriceIqd * item.quantity));
    final discount = delivery.discount;
    final total = subtotal - discount + delivery.deliveryFee;

    // Load logo image if enabled
    pw.MemoryImage? logoImage;
    if (settingsProvider.showLogoInReport && settingsProvider.logoPath.isNotEmpty) {
      try {
        final logoBytes = await rootBundle.load(settingsProvider.logoPath);
        logoImage = pw.MemoryImage(logoBytes.buffer.asUint8List());
      } catch (e) {
        logoImage = null;
      }
    }

    final pdf = pw.Document();
    pdf.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(35),
          theme: KurdishPrintingHelper.pdfTheme(),
          textDirection: isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
        ),
        footer: (ctx) => ReportBrand.madeByFooter(loc, font),
        build: (ctx) => [
          pw.Text(
            ReportBrand.businessName(settingsProvider),
            style: pw.TextStyle(font: font, fontSize: 18, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          if (logoImage != null)
            pw.Align(
              alignment: pw.Alignment.topRight,
              child: pw.Image(logoImage, width: 80, height: 80),
            ),
          pw.SizedBox(height: 10),
          pw.Text(
            loc.translate('delivery_report'),
            style: pw.TextStyle(
              font: font,
              fontSize: 28,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromHex('#f97316'),
            ),
          ),
          if (settingsProvider.deliveryCompanyCode.isNotEmpty)
            pw.Text(
              '${loc.translate('delivery_company_code')}: ${settingsProvider.deliveryCompanyCode}',
              style: pw.TextStyle(font: font, fontSize: 14, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700),
            ),
          pw.Divider(),
          pw.SizedBox(height: 10),
          pw.Text('${loc.translate('delivery_id')}: ${delivery.id}', style: pw.TextStyle(font: font, fontSize: 12)),
          pw.Text('${loc.translate('customer_name')}: ${delivery.customerName}', style: pw.TextStyle(font: font, fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.Text('${loc.translate('address')}: ${delivery.address}', style: pw.TextStyle(font: font, fontSize: 12)),
          pw.Text('${loc.translate('phone')}: ${delivery.phone}', style: pw.TextStyle(font: font, fontSize: 12)),
          pw.Text('${loc.translate('status')}: ${loc.translate(delivery.status.toLowerCase())}', style: pw.TextStyle(font: font, fontSize: 12)),
          if (delivery.deliveredDate != null)
            pw.Text('${loc.translate('delivered_on')}: ${delivery.deliveredDate}', style: pw.TextStyle(font: font, fontSize: 12)),
          pw.SizedBox(height: 16),
          pw.Text(loc.translate('items'), style: pw.TextStyle(font: font, fontSize: 14, fontWeight: pw.FontWeight.bold)),
          // Itemized Table (like invoice)
          pw.Table(
            border: const pw.TableBorder(
              horizontalInside: pw.BorderSide(width: 1, color: PdfColors.grey300),
            ),
            defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
            children: [
              pw.TableRow(
                children: [
                  pw.Container(
                    alignment: pw.Alignment.centerLeft,
                    child: pw.Text(loc.translate('description'), style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold, color: PdfColors.grey500)),
                  ),
                  pw.Container(
                    alignment: pw.Alignment.center,
                    child: pw.Text(loc.translate('qty'), style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold, color: PdfColors.grey500)),
                  ),
                  pw.Container(
                    alignment: pw.Alignment.centerRight,
                    child: pw.Text(loc.translate('unit_price'), style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold, color: PdfColors.grey500)),
                  ),
                  pw.Container(
                    alignment: pw.Alignment.centerRight,
                    child: pw.Text(loc.translate('total'), style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold, color: PdfColors.grey500)),
                  ),
                ],
              ),
              ...delivery.items.map((item) => pw.TableRow(
                children: [
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(vertical: 8.0, horizontal: 6.0),
                    child: pw.Text(item.productName, textDirection: isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr, style: pw.TextStyle(font: font)),
                  ),
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(vertical: 8.0, horizontal: 6.0),
                    child: pw.Text(item.quantity.toString(), textDirection: isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr, style: pw.TextStyle(font: font)),
                  ),
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(vertical: 8.0, horizontal: 6.0),
                    child: pw.Column(
                      crossAxisAlignment: isRtl ? pw.CrossAxisAlignment.start : pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text('${item.salePriceIqd.toStringAsFixed(2)} ${loc.translate('iqd')}', textDirection: isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr, style: pw.TextStyle(font: font)),
                        pw.Text('${item.salePriceUsd.toStringAsFixed(2)} ${loc.translate('usd')}', style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600, font: font), textDirection: isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr),
                      ],
                    ),
                  ),
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(vertical: 8.0, horizontal: 6.0),
                    child: pw.Column(
                      crossAxisAlignment: isRtl ? pw.CrossAxisAlignment.start : pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text('${(item.salePriceIqd * item.quantity - item.discount).toStringAsFixed(2)} ${loc.translate('iqd')}', textDirection: isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr, style: pw.TextStyle(font: font)),
                        pw.Text('${(item.salePriceUsd * item.quantity - (item.discount > 0 ? item.discount : 0)).toStringAsFixed(2)} ${loc.translate('usd')}', style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600, font: font), textDirection: isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr),
                      ],
                    ),
                  ),
                ],
              )),
            ],
          ),
          pw.SizedBox(height: 30),
          // Totals Section
          pw.Row(
            mainAxisAlignment: isRtl ? pw.MainAxisAlignment.start : pw.MainAxisAlignment.end,
            children: [
              pw.Container(
                width: 260,
                child: pw.Table(
                  border: null,
                  children: [
                    pw.TableRow(
                      children: [
                        pw.Text(loc.translate('subtotal'), style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold)),
                        pw.Text('${subtotal.toStringAsFixed(2)} ${loc.translate('iqd')}', textAlign: pw.TextAlign.right, style: pw.TextStyle(font: font)),
                      ],
                    ),
                    pw.TableRow(
                      children: [
                        pw.Text(loc.translate('subtotal_usd'), style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold, fontSize: 10, color: PdfColors.grey600)),
                        pw.Text('${(settingsProvider.usdToIqd != null && settingsProvider.usdToIqd! > 0) ? (subtotal / settingsProvider.usdToIqd!).toStringAsFixed(2) : '-'} ${loc.translate('usd')}', textAlign: pw.TextAlign.right, style: pw.TextStyle(font: font, fontSize: 10, color: PdfColors.grey600)),
                      ],
                    ),
                    if (discount > 0) ...[
                      pw.TableRow(
                        children: [
                          pw.Text(loc.translate('discount'), style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold)),
                          pw.Text('-${discount.toStringAsFixed(2)} ${loc.translate('iqd')}', textAlign: pw.TextAlign.right, style: pw.TextStyle(font: font)),
                        ],
                      ),
                      pw.TableRow(
                        children: [
                          pw.Text('${loc.translate('discount')} USD', style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold, fontSize: 10, color: PdfColors.grey600)),
                          pw.Text('-${(settingsProvider.usdToIqd != null && settingsProvider.usdToIqd! > 0) ? (discount / settingsProvider.usdToIqd!).toStringAsFixed(2) : '-'} ${loc.translate('usd')}', textAlign: pw.TextAlign.right, style: pw.TextStyle(font: font, fontSize: 10, color: PdfColors.grey600)),
                        ],
                      ),
                    ],
                    if (delivery.deliveryFee > 0) ...[
                      pw.TableRow(
                        children: [
                          pw.Text(loc.translate('delivery_fee'), style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold)),
                          pw.Text('${delivery.deliveryFee.toStringAsFixed(2)} ${loc.translate('iqd')}', textAlign: pw.TextAlign.right, style: pw.TextStyle(font: font)),
                        ],
                      ),
                      pw.TableRow(
                        children: [
                          pw.Text('${loc.translate('delivery_fee')} USD', style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold, fontSize: 10, color: PdfColors.grey600)),
                          pw.Text('${(settingsProvider.usdToIqd != null && settingsProvider.usdToIqd! > 0) ? (delivery.deliveryFee / settingsProvider.usdToIqd!).toStringAsFixed(2) : '-'} ${loc.translate('usd')}', textAlign: pw.TextAlign.right, style: pw.TextStyle(font: font, fontSize: 10, color: PdfColors.grey600)),
                        ],
                      ),
                    ],
                    pw.TableRow(
                      children: [
                        pw.Text(loc.translate('total'), style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#f97316'))),
                        pw.Text('${total.toStringAsFixed(2)} ${loc.translate('iqd')}', textAlign: pw.TextAlign.right, style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#f97316'))),
                      ],
                    ),
                    pw.TableRow(
                      children: [
                        pw.Text(loc.translate('total_usd'), style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold, fontSize: 10, color: PdfColors.grey600)),
                        pw.Text('${(settingsProvider.usdToIqd != null && settingsProvider.usdToIqd! > 0) ? (total / settingsProvider.usdToIqd!).toStringAsFixed(2) : '-'} ${loc.translate('usd')}', textAlign: pw.TextAlign.right, style: pw.TextStyle(font: font, fontSize: 10, color: PdfColors.grey600)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 20),
          pw.Center(
            child: pw.Text(
              loc.translate('thank_you_for_your_business'),
              style: pw.TextStyle(font: font, fontSize: 14, color: PdfColor.fromHex('#f97316')),
            ),
          ),
        ],
      ),
    );
    return pdf.save();
  }
}
