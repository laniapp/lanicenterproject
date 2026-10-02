import 'dart:typed_data';
import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

import 'app_paths.dart';
import 'kurdish_printing_helper.dart';

/// Central helper to generate and view PDF reports.
/// PDFs are generated and opened with the default system PDF viewer.
class ReportPrintingHelper {
  /// Generate a PDF and open it with the system's default PDF viewer.
  static Future<void> printReport({
    required Future<Uint8List> Function() buildPdf,
    String baseName = 'Report',
    String subfolder = 'reports',
  }) async {
    await KurdishPrintingHelper.initialize();
    final name = '${baseName}_${DateTime.now().millisecondsSinceEpoch}';
    try {
      final pdfData = await buildPdf();
      final folder = await AppPaths.invoicesSubfolder(subfolder);
      final file = File(p.join(folder, '$name.pdf'));
      await file.writeAsBytes(pdfData);
      await AppPaths.openFile(file.path);
    } catch (e) {
      debugPrint('Error generating PDF: $e');
    }
  }
}
