// lib/helpers/backup_helper.dart
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import '../helpers/database_helper.dart';
import 'app_localizations.dart';

class BackupHelper {
  static Future<void> createBackup(BuildContext context) async {
    final loc = AppLocalizations.of(context);
    try {
      final dbPath = await DatabaseHelper.getDbPath();
      final source = File(dbPath);

      if (!await source.exists()) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(loc?.translate('no_database_to_backup') ?? 'No database exists to backup!')),
          );
        }
        return;
      }

      final String? directoryPath = await FilePicker.platform.getDirectoryPath(
        dialogTitle: loc?.translate('select_backup_folder') ?? 'Select a folder for backup',
      );
      if (directoryPath != null) {
        final timestamp = DateFormat('yyyy-MM-dd_HH-mm-ss').format(DateTime.now());
        final destination = File(join(directoryPath, 'lani_pos_backup_$timestamp.db'));
        
        await destination.writeAsBytes(await source.readAsBytes());

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${loc?.translate('backup_created_successfully') ?? 'Backup created successfully'}: ${destination.path}'),
              backgroundColor: Colors.green,
            ),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${loc?.translate('backup_create_error') ?? 'Error occurred while creating backup'}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  static Future<void> restoreBackup(BuildContext context) async {
    final loc = AppLocalizations.of(context);
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['db'],
        dialogTitle: loc?.translate('select_backup_file') ?? 'Select backup file',
      );
      if (result != null && result.files.single.path != null) {
        final source = File(result.files.single.path!);
        
        final dbPath = await DatabaseHelper.getDbPath();
        // Close open DB before overwriting the file (critical on Android).
        await DatabaseHelper().closeDatabase();
        final destination = File(dbPath);
        await destination.parent.create(recursive: true);
        
        await destination.writeAsBytes(await source.readAsBytes());

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(loc?.translate('backup_restored_reopen_app') ?? 'Backup restored successfully. Please close and reopen the application'),
              backgroundColor: Colors.green,
            ),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${loc?.translate('backup_restore_error') ?? 'Error occurred while restoring backup'}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}
