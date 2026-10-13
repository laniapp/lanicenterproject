import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lani_pos/constants/app_constants.dart';
import 'package:lani_pos/helpers/backup_package_helper.dart';
import 'package:lani_pos/helpers/google_drive_helper.dart';
import 'package:lani_pos/helpers/platform_capabilities.dart';

/// Maps `docs/POS_PHONE_PC_PARITY.md` Phase E acceptance rows to code contracts.
///
/// These prove the *implementation* is wired for both hosts. They do **not**
/// replace real Android + Windows device QA required for goal completion.
void main() {
  group('Phase E code contracts (phone ↔ Windows)', () {
    test('E1/E2 shared product surface: PDF + device names exist', () {
      expect(PosPlatform.supportsPdfPrint, isTrue);
      expect(
        PosPlatform.deviceDisplayName,
        anyOf('Lani POS Phone', 'Lani POS PC'),
      );
    });

    test('E3 camera is phone-only hardware gap', () {
      expect(PosPlatform.supportsCameraCapture, PosPlatform.isMobile);
    });

    test('E4/E5 data-entry and till modes are not OS-locked in capabilities', () {
      // Mode switching is Settings-driven; both platforms must support PDF till tools.
      expect(PosPlatform.supportsPdfPrint, isTrue);
      // Cashier visibility is settings.phoneDataEntryMode — not PosPlatform-gated.
      final settingsSource = File('lib/providers/settings_provider.dart');
      final path = settingsSource.existsSync()
          ? settingsSource.path
          : 'lib/providers/settings_provider.dart';
      final text = File(path).existsSync()
          ? File(path).readAsStringSync()
          : File('../../packages/lani_pos/lib/providers/settings_provider.dart')
              .readAsStringSync();
      expect(text.contains('phoneDataEntryMode'), isTrue);
      expect(text.contains('PosPlatform.isMobile'), isTrue);

      final drawer = File('lib/widgets/main_drawer.dart').existsSync()
          ? File('lib/widgets/main_drawer.dart')
          : File('../../packages/lani_pos/lib/widgets/main_drawer.dart');
      final drawerText = drawer.readAsStringSync();
      // Data-entry mode must gate Cashier on both hosts (not mobile-only).
      expect(drawerText.contains('phoneDataEntryMode'), isTrue);
      expect(drawerText.contains('hideCashier'), isTrue);
      expect(
        drawerText.contains('if (!hideCashier && (user.isCashier || user.isAdmin))'),
        isTrue,
      );
      // Settings exposes the toggle under Appearance for phone *and* desktop.
      final settingsUi = File('lib/screens/settings_screen.dart').existsSync()
          ? File('lib/screens/settings_screen.dart')
          : File('../../packages/lani_pos/lib/screens/settings_screen.dart');
      expect(
        settingsUi.readAsStringSync().contains('phoneDataEntryMode'),
        isTrue,
      );
    });

    test('E6 live sync registers Phone/PC display names and syncs sales tables', () {
      final sync = File('lib/sync/sync_engine.dart').existsSync()
          ? File('lib/sync/sync_engine.dart')
          : File('../../packages/lani_pos/lib/sync/sync_engine.dart');
      final text = sync.readAsStringSync();
      expect(text.contains('PosPlatform.deviceDisplayName'), isTrue);
      expect(text.contains('latestRelease'), isTrue);
      expect(text.contains('AppConstants.appVersion'), isTrue);
      // Peer sale visibility requires invoices on the live sync entity map.
      expect(text.contains("'sale_invoices': 'sale_invoices'"), isTrue);
      expect(text.contains("'sale_invoice_items': 'sale_invoice_items'"), isTrue);
      expect(text.contains("'return_invoices': 'return_invoices'"), isTrue);
      expect(text.contains("'stock_movements': 'stock_movements'"), isTrue);
    });

    test('E7 Drive Bridge peer zips are distinct; safe import prefers peer + keeps sales', () {
      expect(
        GoogleDriveHelper.deviceBridgeFileName,
        isNot(GoogleDriveHelper.peerBridgeFileName),
      );
      expect(BackupPackageHelper.brandFolderInZip, 'brand');
      expect(BackupPackageHelper.imagesFolderInZip, 'product_images');

      final preferPeer = GoogleDriveHelper.bridgeDownloadNamePriority(
        preferPeerBridge: true,
      );
      expect(preferPeer.first, GoogleDriveHelper.peerBridgeFileName);
      expect(
        preferPeer.indexOf(GoogleDriveHelper.peerBridgeFileName),
        lessThan(preferPeer.indexOf(GoogleDriveHelper.deviceBridgeFileName)),
      );

      final drive = File('lib/helpers/google_drive_helper.dart').existsSync()
          ? File('lib/helpers/google_drive_helper.dart')
          : File('../../packages/lani_pos/lib/helpers/google_drive_helper.dart');
      final driveText = drive.readAsStringSync();
      // Publish uses this device zip; product import prefers peer zip first.
      expect(driveText.contains('fileName ?? deviceBridgeFileName'), isTrue);
      expect(
        driveText.contains('downloadForProductImport'),
        isTrue,
      );
      expect(
        driveText.contains('preferPeerBridge: true'),
        isTrue,
      );
      expect(driveText.contains('bridgeDownloadNamePriority'), isTrue);

      final backup = File('lib/helpers/backup_package_helper.dart').existsSync()
          ? File('lib/helpers/backup_package_helper.dart')
          : File('../../packages/lani_pos/lib/helpers/backup_package_helper.dart');
      expect(
        backup.readAsStringSync().contains('createPackageFromPaths'),
        isTrue,
      );

      final restore =
          File('lib/helpers/restore_products_helper.dart').existsSync()
              ? File('lib/helpers/restore_products_helper.dart')
              : File(
                  '../../packages/lani_pos/lib/helpers/restore_products_helper.dart',
                );
      final restoreText = restore.readAsStringSync();
      // Safe merge must never wipe/replace sales ledger tables.
      expect(restoreText.contains('sale_invoices'), isFalse);
      expect(restoreText.contains('sale_invoice_items'), isFalse);
      expect(restoreText.contains('keeps local sales'), isTrue);

      final settings = File('lib/screens/settings_screen.dart').existsSync()
          ? File('lib/screens/settings_screen.dart')
          : File('../../packages/lani_pos/lib/screens/settings_screen.dart');
      final settingsText = settings.readAsStringSync();
      expect(settingsText.contains('_handleBackupToCloud'), isTrue);
      expect(settingsText.contains('_handleImportProductsFromCloud'), isTrue);
      expect(settingsText.contains('Sales kept'), isTrue);
    });

    test('E8/E9 live-sync vs Drive/local restore conflict UX is present in Settings', () {
      final settings = File('lib/screens/settings_screen.dart').existsSync()
          ? File('lib/screens/settings_screen.dart')
          : File('../../packages/lani_pos/lib/screens/settings_screen.dart');
      final text = settings.readAsStringSync();
      expect(text.contains('_confirmDriveWhileLiveSync'), isTrue);
      expect(text.contains('LiveSyncDriveConflict.confirmBridgeAction'), isTrue);
      expect(text.contains('live_sync_drive_conflict'), isTrue);
      expect(text.contains('live_sync_enable_confirm'), isTrue);
      // Bridge conflict copy lives in the shared helper (widget-tested in e8_*).
      final conflictHelper =
          File('lib/helpers/live_sync_drive_conflict.dart').existsSync()
              ? File('lib/helpers/live_sync_drive_conflict.dart')
              : File(
                  '../../packages/lani_pos/lib/helpers/live_sync_drive_conflict.dart',
                );
      expect(
        conflictHelper.readAsStringSync().contains('live_sync_drive_conflict_bridge'),
        isTrue,
      );
      expect(text.contains('disable_live_sync_before_drive_restore'), isTrue);
      expect(text.contains('disable_live_sync_before_local_restore'), isTrue);
      expect(text.contains('_handleRestoreLocalBackup'), isTrue);
      // Publish + safe import + counts import all go through live-sync warning.
      expect(
        RegExp(r'_confirmDriveWhileLiveSync\(').allMatches(text).length,
        greaterThanOrEqualTo(3),
      );
      // E8: Bridge publish path must warn while sync is ON (not only enable-confirm).
      expect(text.contains('_handleBackupToCloud'), isTrue);
      final publishIdx = text.indexOf('Future<void> _handleBackupToCloud');
      expect(publishIdx, greaterThan(0));
      final publishBody = text.substring(
        publishIdx,
        publishIdx + 600 > text.length ? text.length : publishIdx + 600,
      );
      expect(publishBody.contains('isSignedIn'), isTrue);
      expect(publishBody.contains('_confirmDriveWhileLiveSync'), isTrue);
      expect(publishBody.contains('publish_bridge_to_drive'), isTrue);
      // E9: local restore blocked with a dialog (not a silent no-op) while sync ON.
      final localRestoreIdx = text.indexOf('_handleRestoreLocalBackup');
      final localRestoreBody = text.substring(
        localRestoreIdx,
        localRestoreIdx + 700 > text.length ? text.length : localRestoreIdx + 700,
      );
      expect(localRestoreBody.contains('cloudSyncEnabled'), isTrue);
      expect(localRestoreBody.contains('showDialog'), isTrue);
      expect(
        localRestoreBody.contains('disable_live_sync_before_local_restore'),
        isTrue,
      );
      // Emergency restore path checks cloudSyncEnabled before wiping.
      expect(text.contains('_handleRestoreFromCloud'), isTrue);
      expect(text.contains('cloudSyncEnabled'), isTrue);
      // Defense in depth: BackupHelper itself refuses restore while sync ON.
      final backup = File('lib/helpers/backup_helper.dart').existsSync()
          ? File('lib/helpers/backup_helper.dart')
          : File('../../packages/lani_pos/lib/helpers/backup_helper.dart');
      final backupText = backup.readAsStringSync();
      expect(backupText.contains('cloudSyncEnabled'), isTrue);
      expect(
        backupText.contains('disable_live_sync_before_local_restore'),
        isTrue,
      );
      final locales = File('lib/helpers/app_localizations.dart').existsSync()
          ? File('lib/helpers/app_localizations.dart')
          : File('../../packages/lani_pos/lib/helpers/app_localizations.dart');
      final localeText = locales.readAsStringSync();
      expect(
        RegExp(r"'live_sync_enable_confirm'").allMatches(localeText).length,
        greaterThanOrEqualTo(3),
      );
      expect(
        RegExp(r"'live_sync_drive_conflict_bridge'")
            .allMatches(localeText)
            .length,
        greaterThanOrEqualTo(3),
      );
      expect(
        RegExp(r"'disable_live_sync_before_local_restore'")
            .allMatches(localeText)
            .length,
        greaterThanOrEqualTo(3),
      );
      expect(
        RegExp(r"'disable_live_sync_before_drive_restore'")
            .allMatches(localeText)
            .length,
        greaterThanOrEqualTo(3),
      );
    });

    test('E10 PDF barcode path is not mobile-only', () {
      final barcode = File('lib/screens/barcode_management_screen.dart').existsSync()
          ? File('lib/screens/barcode_management_screen.dart')
          : File('../../packages/lani_pos/lib/screens/barcode_management_screen.dart');
      final text = barcode.readAsStringSync();
      expect(text.contains('supportsPdfPrint'), isTrue);
      // Must not gate the PDF button on isMobile alone.
      expect(
        text.contains('if (PosPlatform.isMobile)\n                  ElevatedButton'),
        isFalse,
      );
    });

    test('E11 sticker printers are Windows-only', () {
      expect(PosPlatform.supportsStickerPrinters, PosPlatform.isWindows);
    });

    test('E12 Server Manager is Linux-only (not Windows desktop)', () {
      expect(PosPlatform.supportsServerManager, PosPlatform.isLinux);
      final drawer = File('lib/widgets/main_drawer.dart').existsSync()
          ? File('lib/widgets/main_drawer.dart')
          : File('../../packages/lani_pos/lib/widgets/main_drawer.dart');
      expect(drawer.readAsStringSync().contains('supportsServerManager'), isTrue);
    });

    test('version SoT aligned for Device Security pushes', () {
      expect(AppConstants.appVersion, isNotEmpty);
      expect(AppConstants.isRemoteVersionNewer('9.9.9', AppConstants.appVersion), isTrue);
    });
  });
}
