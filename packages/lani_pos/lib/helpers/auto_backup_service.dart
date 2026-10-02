import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart';
import '../providers/settings_provider.dart';
import 'backup_package_helper.dart';
import 'google_drive_helper.dart';

class AutoBackupService {
  Timer? _timer;
  final SettingsProvider settingsProvider;
  final GoogleDriveHelper _googleDriveHelper = GoogleDriveHelper();

  AutoBackupService({required this.settingsProvider}) {
    _googleDriveHelper.initialize();
  }

  void start() {
    _googleDriveHelper.initialize();

    stop();
    if (!settingsProvider.autoBackupEnabled || settingsProvider.autoBackupPath == null) {
      return;
    }

    Duration? interval;
    switch (settingsProvider.autoBackupInterval) {
      case AutoBackupInterval.hourly:
        interval = const Duration(hours: 1);
        break;
      case AutoBackupInterval.daily:
        interval = const Duration(days: 1);
        break;
      case AutoBackupInterval.onExit:
      case AutoBackupInterval.onActivity:
      case AutoBackupInterval.none:
        return;
    }

    _timer = Timer.periodic(interval, (timer) {
      _performBackup();
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> performBackupNow() async {
    if (!settingsProvider.autoBackupEnabled || settingsProvider.autoBackupPath == null) {
      return;
    }
    await _performBackup();
  }

  Future<void> notifyActivity() async {
    if (!settingsProvider.autoBackupEnabled || settingsProvider.autoBackupPath == null) {
      return;
    }
    if (settingsProvider.autoBackupInterval != AutoBackupInterval.onActivity) {
      return;
    }
    await _performBackup();
  }

  Future<void> _performBackup() async {
    final String? backupPath = settingsProvider.autoBackupPath;
    if (backupPath == null) return;

    try {
      final package = await BackupPackageHelper.createCloudPackage();
      final timestamp = DateFormat('yyyy-MM-dd_HH-mm-ss').format(DateTime.now());
      final destinationFile =
          File(join(backupPath, 'lani_pos_backup_auto_$timestamp.zip'));
      await package.copy(destinationFile.path);

      if (_googleDriveHelper.isSignedIn) {
        try {
          // Publish this device's bridge zip only — never overwrite the peer device file.
          await _googleDriveHelper.upload(package);
        } catch (e) {
          debugPrint('Auto cloud backup upload failed: $e');
        }
      }

      try {
        await package.delete();
      } catch (_) {}
    } catch (e) {
      debugPrint('Auto backup failed: $e');
    }
  }
}
