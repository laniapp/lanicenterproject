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
    });

    test('E6 live sync registers Phone/PC display names', () {
      final sync = File('lib/sync/sync_engine.dart').existsSync()
          ? File('lib/sync/sync_engine.dart')
          : File('../../packages/lani_pos/lib/sync/sync_engine.dart');
      final text = sync.readAsStringSync();
      expect(text.contains('PosPlatform.deviceDisplayName'), isTrue);
      expect(text.contains('latestRelease'), isTrue);
      expect(text.contains('AppConstants.appVersion'), isTrue);
    });

    test('E7 Drive Bridge peer zips are distinct', () {
      expect(
        GoogleDriveHelper.deviceBridgeFileName,
        isNot(GoogleDriveHelper.peerBridgeFileName),
      );
      expect(BackupPackageHelper.brandFolderInZip, 'brand');
      expect(BackupPackageHelper.imagesFolderInZip, 'product_images');
    });

    test('E8/E9 live-sync vs Drive/local restore conflict UX is present in Settings', () {
      final settings = File('lib/screens/settings_screen.dart').existsSync()
          ? File('lib/screens/settings_screen.dart')
          : File('../../packages/lani_pos/lib/screens/settings_screen.dart');
      final text = settings.readAsStringSync();
      expect(text.contains('_confirmDriveWhileLiveSync'), isTrue);
      expect(text.contains('live_sync_drive_conflict'), isTrue);
      expect(text.contains('live_sync_enable_confirm'), isTrue);
      expect(text.contains('disable_live_sync_before_drive_restore'), isTrue);
      expect(text.contains('disable_live_sync_before_local_restore'), isTrue);
      expect(text.contains('_handleRestoreLocalBackup'), isTrue);
      final locales = File('lib/helpers/app_localizations.dart').existsSync()
          ? File('lib/helpers/app_localizations.dart')
          : File('../../packages/lani_pos/lib/helpers/app_localizations.dart');
      final localeText = locales.readAsStringSync();
      expect(
        RegExp(r"'live_sync_enable_confirm'").allMatches(localeText).length,
        greaterThanOrEqualTo(3),
      );
      expect(
        RegExp(r"'disable_live_sync_before_local_restore'")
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
