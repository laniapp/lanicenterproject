import 'package:flutter_test/flutter_test.dart';
import 'package:lani_pos/helpers/backup_package_helper.dart';
import 'package:lani_pos/helpers/google_drive_helper.dart';
import 'package:lani_pos/helpers/platform_capabilities.dart';

void main() {
  group('PosPlatform capability contract', () {
    test('PDF print is available on every host', () {
      expect(PosPlatform.supportsPdfPrint, isTrue);
    });

    test('device display name is Phone or PC', () {
      expect(
        PosPlatform.deviceDisplayName,
        anyOf('Lani POS Phone', 'Lani POS PC'),
      );
    });

    test('camera, stickers, and Server Manager follow host class', () {
      if (PosPlatform.isMobile) {
        expect(PosPlatform.supportsCameraCapture, isTrue);
        expect(PosPlatform.supportsStickerPrinters, isFalse);
        expect(PosPlatform.supportsServerManager, isFalse);
        expect(PosPlatform.supportsWindowChrome, isFalse);
      } else if (PosPlatform.isDesktop) {
        expect(PosPlatform.supportsCameraCapture, isFalse);
        // Win32/TSPL stickers are Windows-only; Linux/macOS desktop still get PDF.
        expect(PosPlatform.supportsStickerPrinters, PosPlatform.isWindows);
        // Server Manager uses systemctl — Linux only (hidden on Windows POS).
        expect(PosPlatform.supportsServerManager, PosPlatform.isLinux);
        expect(PosPlatform.supportsWindowChrome, isTrue);
      }
    });
  });

  group('Drive Bridge phone ↔ PC file names', () {
    test('device and peer zips are distinct Lani bridge files', () {
      expect(
        GoogleDriveHelper.deviceBridgeFileName,
        anyOf(
          GoogleDriveHelper.phoneBridgeFileName,
          GoogleDriveHelper.pcBridgeFileName,
        ),
      );
      expect(
        GoogleDriveHelper.peerBridgeFileName,
        anyOf(
          GoogleDriveHelper.phoneBridgeFileName,
          GoogleDriveHelper.pcBridgeFileName,
        ),
      );
      expect(
        GoogleDriveHelper.deviceBridgeFileName,
        isNot(GoogleDriveHelper.peerBridgeFileName),
      );
    });

    test('folder and zip constants use Lani POS branding', () {
      expect(GoogleDriveHelper.driveFolderName, 'Lani POS');
      expect(GoogleDriveHelper.phoneBridgeFileName, 'Lani_POS_Bridge_phone.zip');
      expect(GoogleDriveHelper.pcBridgeFileName, 'Lani_POS_Bridge_pc.zip');
      expect(GoogleDriveHelper.backupFileName, 'Lani_POS_Backup.zip');
    });

    test('bridgeWorkflowSummary names this device and peer', () {
      final summary = GoogleDriveHelper.bridgeWorkflowSummary();
      expect(summary, contains(GoogleDriveHelper.deviceBridgeFileName));
      expect(summary, contains(GoogleDriveHelper.peerBridgeFileName));
      expect(summary.toLowerCase(), contains('phone'));
      expect(summary.toLowerCase(), contains('windows'));
    });

    test('mobile publishes phone zip; desktop publishes pc zip', () {
      if (PosPlatform.isMobile) {
        expect(GoogleDriveHelper.deviceBridgeFileName,
            GoogleDriveHelper.phoneBridgeFileName);
        expect(GoogleDriveHelper.peerBridgeFileName,
            GoogleDriveHelper.pcBridgeFileName);
      } else {
        expect(GoogleDriveHelper.deviceBridgeFileName,
            GoogleDriveHelper.pcBridgeFileName);
        expect(GoogleDriveHelper.peerBridgeFileName,
            GoogleDriveHelper.phoneBridgeFileName);
      }
    });

    test('bridge zip packs brand logo folder alongside product images', () {
      expect(BackupPackageHelper.imagesFolderInZip, 'product_images');
      expect(BackupPackageHelper.brandFolderInZip, 'brand');
      expect(BackupPackageHelper.dbEntryName, 'lanicenter_pos.db');
    });
  });
}
