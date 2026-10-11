import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lani_pos/helpers/app_localizations.dart';
import 'package:lani_pos/helpers/google_drive_helper.dart';
import 'package:lani_pos/models/user.dart';
import 'package:lani_pos/providers/settings_provider.dart';
import 'package:lani_pos/providers/user_provider.dart';
import 'package:lani_pos/screens/cashier_screen.dart';
import 'package:lani_pos/screens/settings_screen.dart';
import 'package:lani_pos/sync/sync_engine.dart';
import 'package:lani_pos/widgets/main_drawer.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Phase E phone-shell automated proof (E4 nav / E5 till entry / live-sync enable dialog).
///
/// Emulator SystemUI ANR blocked physical drawer gestures. This harness pumps
/// [MainDrawer] + [SettingsScreen] with real providers after a seed-admin login
/// state (`admin` / `Lonaxan21`). Evidence class: automated phone-shell — not a
/// physical-device DoD substitute. Supplier ↔ POS sync stays QUEUED.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const seedAdminUser = 'admin';
  const seedAdminPass = 'Lonaxan21';

  late UserProvider users;
  late SettingsProvider settings;
  late SyncEngine sync;

  User seedAdmin() => User(
        id: 'u1',
        username: seedAdminUser,
        password: seedAdminPass,
        role: UserRole.admin,
        name: 'شەنکار مەردان',
        phoneNumber: '07723853101',
        idNumber: 'B28107322',
        isHidden: true,
      );

  Future<void> bindPrefs({
    bool dataEntry = false,
    bool cloudSync = false,
  }) async {
    SharedPreferences.setMockInitialValues({
      'phoneDataEntryMode': dataEntry,
      'cloudSyncEnabled': cloudSync,
      // Avoid GoogleDriveHelper.initialize() → signOut upgrade path.
      'google_drive_scope_version': 3,
      'autoRateEnabled': false,
    });
  }

  Future<void> bootProviders({
    bool dataEntry = false,
    bool cloudSync = false,
  }) async {
    await bindPrefs(dataEntry: dataEntry, cloudSync: cloudSync);
    users = UserProvider();
    settings = SettingsProvider();
    await settings.loadSettings();
    settings.setPhoneDataEntryMode(dataEntry);
    if (cloudSync) {
      settings.setCloudSyncEnabled(true);
    } else if (settings.cloudSyncEnabled) {
      settings.setCloudSyncEnabled(false);
    }
    sync = SyncEngine(settings);
    // Seed offline login — same credentials as production SQLite seed.
    final admin = seedAdmin();
    expect(admin.username, seedAdminUser);
    expect(admin.password, seedAdminPass);
    users.debugSetCurrentUserForTest(admin);
    expect(users.isLoggedIn, isTrue);
    expect(users.isAdmin, isTrue);
  }

  Widget shell({
    required Widget home,
    String? Function(String id)? onSelect,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<UserProvider>.value(value: users),
        ChangeNotifierProvider<SettingsProvider>.value(value: settings),
        ChangeNotifierProvider<SyncEngine>.value(value: sync),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: home,
      ),
    );
  }

  tearDown(() {
    GoogleDriveHelper().debugSetSignedInForTest(null);
    sync.dispose();
    settings.dispose();
  });

  group('Phase E phone-shell (automated)', () {
    testWidgets('E4: data-entry ON hides Cashier in MainDrawer', (tester) async {
      await bootProviders(dataEntry: true);
      String? selected;
      await tester.pumpWidget(
        shell(
          home: Scaffold(
            drawer: MainDrawer(onSelectScreen: (id) => selected = id),
            body: Builder(
              builder: (ctx) => TextButton(
                key: const Key('open_drawer'),
                onPressed: () => Scaffold.of(ctx).openDrawer(),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('open_drawer')));
      await tester.pumpAndSettle();

      expect(settings.phoneDataEntryMode, isTrue);
      expect(find.byKey(const Key('drawer_cashier')), findsNothing);
      expect(find.text('Cashier'), findsNothing);
      expect(selected, isNull);
    });

    testWidgets('E5: data-entry OFF shows Cashier route entry', (tester) async {
      await bootProviders(dataEntry: false);
      String? selected;
      await tester.pumpWidget(
        shell(
          home: Scaffold(
            drawer: MainDrawer(onSelectScreen: (id) => selected = id),
            body: Builder(
              builder: (ctx) => TextButton(
                key: const Key('open_drawer'),
                onPressed: () => Scaffold.of(ctx).openDrawer(),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('open_drawer')));
      await tester.pumpAndSettle();

      expect(settings.phoneDataEntryMode, isFalse);
      expect(find.byKey(const Key('drawer_cashier')), findsOneWidget);
      expect(find.text('Cashier'), findsOneWidget);

      await tester.tap(find.byKey(const Key('drawer_cashier')));
      await tester.pumpAndSettle();
      expect(selected, CashierScreen.routeName);
    });

    testWidgets(
      'Settings: data-entry switch toggles provider (drawer rebuild covered above)',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await bootProviders(dataEntry: false);
        await tester.pumpWidget(
          shell(home: const SettingsScreen(embedded: true)),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        final dataEntrySwitch =
            find.byKey(const Key('settings_phone_data_entry_switch'));
        await tester.scrollUntilVisible(
          dataEntrySwitch,
          500,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(dataEntrySwitch);
        await tester.pumpAndSettle();

        expect(settings.phoneDataEntryMode, isFalse);
        await tester.tap(dataEntrySwitch, warnIfMissed: false);
        // SwitchListTile centers may still miss on long lists — drive onChanged.
        final tile = tester.widget<SwitchListTile>(dataEntrySwitch);
        tile.onChanged!(true);
        await tester.pumpAndSettle();
        expect(settings.phoneDataEntryMode, isTrue);

        tile.onChanged!(false);
        await tester.pumpAndSettle();
        expect(settings.phoneDataEntryMode, isFalse);
      },
    );

    testWidgets(
      'E6 UI: enabling live sync shows confirm dialog keys/text then dismiss',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await bootProviders(dataEntry: true, cloudSync: false);
        GoogleDriveHelper().debugSetSignedInForTest(false);

        await tester.pumpWidget(
          shell(home: const SettingsScreen(embedded: true)),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        final syncSwitch =
            find.byKey(const Key('settings_live_cloud_sync_switch'));
        await tester.scrollUntilVisible(
          syncSwitch,
          500,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(syncSwitch);
        await tester.pumpAndSettle();

        expect(settings.cloudSyncEnabled, isFalse);
        final syncTile = tester.widget<SwitchListTile>(syncSwitch);
        syncTile.onChanged!(true);
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('Live sync + Drive Bridge'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.textContaining('source of truth for sales and stock'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.textContaining('catalog/photo handoff'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Cancel'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Enable live cloud sync'),
          ),
          findsOneWidget,
        );

        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Cancel'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(settings.cloudSyncEnabled, isFalse);
      },
    );
  });
}
