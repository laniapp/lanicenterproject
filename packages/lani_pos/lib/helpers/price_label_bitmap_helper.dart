import 'dart:typed_data';
import 'package:printing/printing.dart';
import '../models/price_label_layout.dart';
import 'price_label_pdf_helper.dart';
import 'windows_printer_helper.dart';

/// Rasterize price-label PDFs to PNG for Windows sticker printers (Kurdish-safe).
class PriceLabelBitmapHelper {
  /// Rasterize each PDF page to PNG at [dpi].
  static Future<List<Uint8List>> rasterizeLabels({
    required PriceLabelLayout layout,
    required List<PriceLabelItem> items,
    int? dpi,
    String companyLogoPath = '',
  }) async {
    final bytes = await PriceLabelPdfHelper.buildPdf(
      layout: layout,
      items: items,
      companyLogoPath: companyLogoPath,
    );
    final out = <Uint8List>[];
    final pages = Printing.raster(bytes, dpi: (dpi ?? layout.dpi).toDouble());
    await for (final page in pages) {
      out.add(await page.toPng());
    }
    return out;
  }

  /// Print stickers on Windows via image spooler (PrintDocument preferred).
  static Future<PrintResult> printOnWindows({
    required String printerName,
    required PriceLabelLayout layout,
    required List<PriceLabelItem> items,
    String companyLogoPath = '',
  }) async {
    final images = await rasterizeLabels(
      layout: layout,
      items: items,
      companyLogoPath: companyLogoPath,
    );
    if (images.isEmpty) {
      return PrintResult(
        success: false,
        exitCode: null,
        stdoutText: '',
        stderrText: 'No pages to print',
        method: 'raster',
      );
    }

    PrintResult? last;
    for (final png in images) {
      if (layout.sheetMode) {
        // A4 sheet — mspaint /pt is fine for full pages
        last = await WindowsPrinterHelper.printImageBytesWithLogs(printerName, png);
      } else {
        last = await WindowsPrinterHelper.printImageUsingPrintDocumentWithLogs(
          printerName,
          png,
          widthMm: layout.widthMm,
          heightMm: layout.heightMm,
        );
        if (!(last.success)) {
          last = await WindowsPrinterHelper.printImageBytesWithLogs(printerName, png);
        }
      }
      if (!(last.success)) return last;
    }
    return last ??
        PrintResult(success: true, exitCode: 0, stdoutText: '', stderrText: '', method: 'raster');
  }
}
