import 'dart:typed_data';
import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

import '../providers/settings_provider.dart';
import 'advanced_reports_pdf_helper.dart';
import 'app_localizations.dart';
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
      rethrow;
    }
  }

  /// Print a table report from the live tab payload used by Advanced Accountant.
  static Future<void> printTable({
    required AppLocalizations loc,
    required SettingsProvider settings,
    required String preparedBy,
    required Map<String, dynamic> data,
    String subfolder = 'advanced_reports',
  }) async {
    final headers = _stringList(data['headers']);
    final safeHeaders = headers.isEmpty
        ? <String>[loc.translate('item'), loc.translate('amount')]
        : headers;
    var rows = _stringRows(data['rows'], safeHeaders.length);
    if (rows.isEmpty) {
      final empty = List<String>.filled(safeHeaders.length, '');
      empty[0] = loc.translate('no_data_available');
      rows = [empty];
    }
    Map<String, String>? summary;
    final rawSummary = data['summary'];
    if (rawSummary is Map && rawSummary.isNotEmpty) {
      summary = {
        for (final entry in rawSummary.entries)
          entry.key.toString(): entry.value?.toString() ?? '',
      };
    }
    await printReport(
      baseName: (data['baseName'] ?? data['title'] ?? 'report').toString(),
      subfolder: subfolder,
      buildPdf: () => AdvancedReportsPdfHelper.generateReportForTable(
        loc: loc,
        title: (data['title'] ?? data['baseName'] ?? 'Report').toString(),
        headers: safeHeaders,
        rows: rows,
        preparedBy: preparedBy,
        settings: settings,
        summary: summary,
      ),
    );
  }

  static List<String> _stringList(dynamic value) {
    if (value is! List) return <String>[];
    return value.map((item) => item?.toString() ?? '').toList();
  }

  static List<List<String>> _stringRows(dynamic value, int width) {
    if (value is! List) return <List<String>>[];
    return value.map((row) {
      final cells = row is List
          ? row.map((cell) => cell?.toString() ?? '').toList()
          : <String>[row?.toString() ?? ''];
      if (cells.length == width) return cells;
      if (cells.length > width) return cells.sublist(0, width);
      return [...cells, ...List<String>.filled(width - cells.length, '')];
    }).toList();
  }
}
