import 'dart:convert';
import 'dart:io';
import 'package:csv/csv.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'app_localizations.dart';

class CsvHelper {
  static Future<void> exportCustomRows(List<List<dynamic>> rows, BuildContext context, {String filePrefix = 'report'}) async {
    final loc = AppLocalizations.of(context);
    if (rows.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(loc?.translate('no_data_to_export') ?? 'No data to export')),
        );
      }
      return;
    }
    final String csv = const ListToCsvConverter().convert(rows);
    final bytes = utf8.encode(csv);
    final fileName = '$filePrefix-${DateFormat('yyyy-MM-dd').format(DateTime.now())}.csv';
    try {
      if (Platform.isAndroid || Platform.isIOS) {
        // Mobile: saveFile requires bytes; also share as fallback-friendly path.
        final outputFile = await FilePicker.platform.saveFile(
          dialogTitle: loc?.translate('save_file_as') ?? 'Save the file as',
          fileName: fileName,
          type: FileType.custom,
          allowedExtensions: ['csv'],
          bytes: bytes,
        );
        if (!context.mounted) return;
        if (outputFile != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${loc?.translate('report_saved_successfully') ?? 'Report saved successfully'}: $outputFile'),
              backgroundColor: Colors.green,
            ),
          );
        } else {
          // User cancelled save dialog — offer share sheet with a temp file.
          final dir = await getTemporaryDirectory();
          final temp = File(p.join(dir.path, fileName));
          await temp.writeAsBytes(bytes);
          await Share.shareXFiles([XFile(temp.path)], text: filePrefix);
        }
        return;
      }

      String? outputFile = await FilePicker.platform.saveFile(
        dialogTitle: loc?.translate('save_file_as') ?? 'Save the file as',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: ['csv'],
      );
      if (outputFile != null) {
        if (!outputFile.toLowerCase().endsWith('.csv')) {
          outputFile = '$outputFile.csv';
        }
        final file = File(outputFile);
        await file.writeAsBytes(bytes);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${loc?.translate('report_saved_successfully') ?? 'Report saved successfully'}: $outputFile'),
              backgroundColor: Colors.green,
            ),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${loc?.translate('error_occurred') ?? 'An error occurred'}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}
