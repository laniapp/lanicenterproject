import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lani_pos/helpers/google_drive_helper.dart';
import 'package:lani_pos/helpers/live_sync_drive_conflict.dart';

File _settingsSource() {
  final local = File('lib/screens/settings_screen.dart');
  if (local.existsSync()) return local;
  return File('../../packages/lani_pos/lib/screens/settings_screen.dart');
}

/// Phase E row E8 — Live sync ON + Drive signed-in → Bridge warn (no OAuth).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    GoogleDriveHelper().debugSetSignedInForTest(null);
  });

  group('E8 gate: cloudSyncEnabled + Drive signed-in', () {
    test('fake GoogleDriveHelper.isSignedIn works without OAuth', () {
      final drive = GoogleDriveHelper();
      expect(drive.isSignedIn, isFalse);
      drive.debugSetSignedInForTest(true);
      expect(drive.isSignedIn, isTrue);
      drive.debugSetSignedInForTest(false);
      expect(drive.isSignedIn, isFalse);
    });

    test('publish / import / counts all require confirm when sync+Drive', () {
      final drive = GoogleDriveHelper()..debugSetSignedInForTest(true);
      expect(drive.isSignedIn, isTrue);

      for (final action in BridgeDriveAction.values) {
        expect(
          LiveSyncDriveConflict.shouldConfirmBridgeWhileLiveSync(
            cloudSyncEnabled: true,
            driveSignedIn: drive.isSignedIn,
          ),
          isTrue,
          reason: '$action must warn while live sync owns the ledger',
        );
        expect(LiveSyncDriveConflict.actionLabelKey(action), isNotEmpty);
        expect(LiveSyncDriveConflict.actionLabelFallback(action), isNotEmpty);
      }
    });

    test('no confirm when sync OFF even if Drive signed in', () {
      final drive = GoogleDriveHelper()..debugSetSignedInForTest(true);
      expect(
        LiveSyncDriveConflict.shouldConfirmBridgeWhileLiveSync(
          cloudSyncEnabled: false,
          driveSignedIn: drive.isSignedIn,
        ),
        isFalse,
      );
    });

    test('no confirm when Drive not signed in even if sync ON', () {
      final drive = GoogleDriveHelper()..debugSetSignedInForTest(false);
      expect(
        LiveSyncDriveConflict.shouldConfirmBridgeWhileLiveSync(
          cloudSyncEnabled: true,
          driveSignedIn: drive.isSignedIn,
        ),
        isFalse,
      );
    });
  });

  group('E8 dialog: confirmBridgeAction path', () {
    testWidgets('sync ON shows conflict dialog for publish/import/counts labels',
        (tester) async {
      final drive = GoogleDriveHelper()..debugSetSignedInForTest(true);
      expect(
        LiveSyncDriveConflict.shouldConfirmBridgeWhileLiveSync(
          cloudSyncEnabled: true,
          driveSignedIn: drive.isSignedIn,
        ),
        isTrue,
      );

      for (final action in BridgeDriveAction.values) {
        final label = LiveSyncDriveConflict.actionLabelFallback(action);
        var confirmed = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) {
                return Scaffold(
                  body: TextButton(
                    key: Key('trigger_${action.name}'),
                    onPressed: () async {
                      confirmed =
                          await LiveSyncDriveConflict.confirmBridgeAction(
                        context: context,
                        cloudSyncEnabled: true,
                        actionLabel: label,
                      );
                    },
                    child: Text('Go ${action.name}'),
                  ),
                );
              },
            ),
          ),
        );

        await tester.tap(find.byKey(Key('trigger_${action.name}')));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.textContaining('Live sync'), findsWidgets);
        expect(find.textContaining(label), findsOneWidget);
        expect(find.text('Cancel'), findsOneWidget);
        expect(find.text('Continue'), findsOneWidget);

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(confirmed, isFalse);
        expect(find.byType(AlertDialog), findsNothing);

        await tester.tap(find.byKey(Key('trigger_${action.name}')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        expect(confirmed, isTrue);
      }
    });

    testWidgets('sync OFF skips dialog (proceeds immediately)', (tester) async {
      var confirmed = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: TextButton(
                  key: const Key('trigger_off'),
                  onPressed: () async {
                    confirmed = await LiveSyncDriveConflict.confirmBridgeAction(
                      context: context,
                      cloudSyncEnabled: false,
                      actionLabel: 'Publish this device to Drive',
                    );
                  },
                  child: const Text('Go'),
                ),
              );
            },
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('trigger_off')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(confirmed, isTrue);
    });
  });

  group('E8 Settings wiring contract', () {
    test('publish/import/counts call confirm after Drive signed-in gate', () {
      final text = _settingsSource().readAsStringSync();

      expect(text.contains('LiveSyncDriveConflict.confirmBridgeAction'), isTrue);
      expect(text.contains('_confirmDriveWhileLiveSync'), isTrue);

      for (final marker in [
        'Future<void> _handleBackupToCloud',
        'Future<void> _handleImportProductsFromCloud',
        'Future<void> _handleImportCountsFromCloud',
      ]) {
        final idx = text.indexOf(marker);
        expect(idx, greaterThan(0), reason: marker);
        final body = text.substring(
          idx,
          idx + 550 > text.length ? text.length : idx + 550,
        );
        expect(body.contains('isSignedIn'), isTrue, reason: '$marker signed-in');
        expect(
          body.contains('_confirmDriveWhileLiveSync'),
          isTrue,
          reason: '$marker confirm',
        );
      }
    });
  });
}
