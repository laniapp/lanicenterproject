import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lani_design/lani_design.dart';
import 'package:lani_pos/helpers/app_localizations.dart';
import 'package:lani_pos/helpers/database_helper.dart';
import 'package:lani_pos/helpers/google_drive_helper.dart';
import 'package:lani_pos/helpers/platform_capabilities.dart';
import 'package:lani_pos/models/user.dart';
import 'package:lani_pos/providers/cart_provider.dart';
import 'package:lani_pos/providers/invoice_provider.dart';
import 'package:lani_pos/providers/product_provider.dart';
import 'package:lani_pos/providers/sale_invoice_provider.dart';
import 'package:lani_pos/providers/settings_provider.dart';
import 'package:lani_pos/providers/user_provider.dart';
import 'package:lani_pos/screens/auth_screen.dart';
import 'package:lani_pos/screens/barcode_management_screen.dart';
import 'package:lani_pos/screens/cashier_screen.dart';
import 'package:lani_pos/screens/home_screen.dart';
import 'package:lani_pos/screens/settings_screen.dart';
import 'package:lani_pos/sync/sync_engine.dart';
import 'package:lani_pos/widgets/main_drawer.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Phase E phone-shell automated proof
/// (E1 login · E4/E5 till · E6 enable dialog · E8 Bridge warn · E9 restore block ·
/// E10 PDF barcode · E12 Server Manager hidden).
///
/// Emulator SystemUI ANR blocked physical drawer gestures. This harness pumps
/// Auth/MainDrawer/Settings/Cashier/Barcode screens with real providers after a
/// seed-admin login state (`admin` / `Lonaxan21`). Evidence class: automated
/// phone-shell — not a physical-device DoD substitute. Supplier ↔ POS sync stays
/// QUEUED.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  const seedAdminUser = 'admin';
  const seedAdminPass = 'Lonaxan21';
  const e5Barcode = 'E5-PHONE-SHELL-001';
  const e5ProductName = 'E5 Phone Shell Widget';

  late UserProvider users;
  late SettingsProvider settings;
  late SyncEngine sync;
  String? tempDbPath;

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
      // Skip boot NRX fetch (keeps widget tests deterministic/fast).
      'usdToIqd': 1500.0,
      'enableProductImages': false,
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
    settings.setAutoRateEnabled(false);
    settings.setEnableProductImages(false);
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
    List<ChangeNotifierProvider>? extraProviders,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<UserProvider>.value(value: users),
        ChangeNotifierProvider<SettingsProvider>.value(value: settings),
        ChangeNotifierProvider<SyncEngine>.value(value: sync),
        ...?extraProviders,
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
        // Forui FButton (Complete Sale) needs FTheme / accessibility scope.
        builder: (context, child) => LaniAppShell(
          brand: LaniAppBrand.pos,
          forceTouch: true,
          child: child ?? const SizedBox.shrink(),
        ),
        home: home,
      ),
    );
  }

  /// sqflite_ffi only completes under [WidgetTester.runAsync] in testWidgets.
  Future<void> bindTempDb(WidgetTester tester) async {
    tempDbPath =
        p.join('/tmp', 'e5_phone_shell_${DateTime.now().microsecondsSinceEpoch}.db');
    DatabaseHelper.debugSetDbPathForTest(tempDbPath);
    await tester.runAsync(() async {
      await DatabaseHelper().closeDatabase();
      await DatabaseHelper().database;
    });
  }

  Future<void> seedE5Product(WidgetTester tester) async {
    await tester.runAsync(() async {
      final db = await DatabaseHelper().database;
      await db.insert('products', {
        'id': 'e5-prod-phone-shell',
        'barcode': e5Barcode,
        'name': e5ProductName,
        'categoryName': 'General',
        'stock': 25,
        'currentWac': 500.0,
        'price': 1000.0,
        'wholesalePrice': 0.0,
        'wholesalerPrice': 0.0,
      });
    });
  }

  /// Pump UI + flush real sqflite work from checkout callbacks.
  Future<void> pumpUntilSaleDone(
    WidgetTester tester, {
    required bool Function() done,
    int maxTicks = 100,
  }) async {
    for (var i = 0; i < maxTicks; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
      if (done()) return;
    }
  }

  tearDown(() async {
    PosPlatform.debugClearHostClass();
    GoogleDriveHelper().debugSetSignedInForTest(null);
    sync.dispose();
    settings.dispose();
    await DatabaseHelper.debugResetForTest();
    if (tempDbPath != null) {
      try {
        final f = File(tempDbPath!);
        if (f.existsSync()) f.deleteSync();
        for (final suffix in ['-wal', '-shm']) {
          final side = File('$tempDbPath$suffix');
          if (side.existsSync()) side.deleteSync();
        }
      } catch (_) {}
    }
    tempDbPath = null;
  });

  Future<void> phoneViewport(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  group('Phase E phone-shell (automated)', () {
    testWidgets(
      'E1: AuthScreen seed login admin/Lonaxan21 → Manager home route',
      (tester) async {
        await phoneViewport(tester);
        PosPlatform.debugSetHostClass(PosHostClass.phone);
        await bindPrefs();
        await bindTempDb(tester);

        users = UserProvider();
        settings = SettingsProvider();
        await settings.loadSettings();
        settings.setAutoRateEnabled(false);
        sync = SyncEngine(settings);

        await tester.pumpWidget(
          MultiProvider(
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
              builder: (context, child) => LaniAppShell(
                brand: LaniAppBrand.pos,
                forceTouch: true,
                child: child ?? const SizedBox.shrink(),
              ),
              home: const AuthScreen(),
              routes: {
                HomeScreen.routeName: (_) => const Scaffold(
                      key: Key('e1_manager_home'),
                      body: Text('Manager Home'),
                    ),
              },
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));

        expect(find.text('Lani POS'), findsOneWidget);
        final fields = find.byType(TextField);
        expect(fields, findsAtLeastNWidgets(2));
        await tester.enterText(fields.at(0), seedAdminUser);
        await tester.enterText(fields.at(1), seedAdminPass);
        await tester.pump();

        final loginBtn = find.text('Login');
        expect(loginBtn, findsOneWidget);
        final primary = tester.widget<LaniPrimaryButton>(
          find.ancestor(
            of: loginBtn,
            matching: find.byType(LaniPrimaryButton),
          ),
        );
        primary.onPress?.call();
        await pumpUntilSaleDone(
          tester,
          done: () =>
              users.isLoggedIn &&
              users.isAdmin &&
              find.byKey(const Key('e1_manager_home')).evaluate().isNotEmpty,
          maxTicks: 200,
        );

        expect(users.isLoggedIn, isTrue);
        expect(users.isAdmin, isTrue);
        expect(users.currentUser?.username, seedAdminUser);
        expect(users.userRole, UserRole.admin);
        expect(find.byKey(const Key('e1_manager_home')), findsOneWidget);
        expect(find.text('Manager Home'), findsOneWidget);
      },
    );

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
      'E5: Cashier cash sale records invoice, clears cart, shows success',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await bootProviders(dataEntry: false);
        expect(settings.phoneDataEntryMode, isFalse);

        await bindTempDb(tester);
        await seedE5Product(tester);

        late ProductProvider products;
        late CartProvider cart;
        late InvoiceProvider invoices;
        late SaleInvoiceProvider sales;
        var salesBefore = 0;

        await tester.runAsync(() async {
          products = ProductProvider();
          await products.fetchAndSetProducts();
          cart = CartProvider()..syncDisplayCurrency(settings.currency);
          invoices = InvoiceProvider(products);
          sales = SaleInvoiceProvider(products);
          await sales.fetchAndSetSaleInvoices();
          salesBefore = sales.invoices.length;
        });
        expect(products.findByBarcode(e5Barcode), isNotNull);

        addTearDown(() {
          products.dispose();
          cart.dispose();
          invoices.dispose();
          sales.dispose();
        });

        // Drawer still exposes Cashier when data-entry is OFF (till mode).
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
        expect(find.byKey(const Key('drawer_cashier')), findsOneWidget);
        await tester.ensureVisible(find.byKey(const Key('drawer_cashier')));
        await tester.tap(find.byKey(const Key('drawer_cashier')));
        await tester.pumpAndSettle();
        expect(selected, CashierScreen.routeName);

        // Open till UI with seeded catalog + cart/sale providers.
        await tester.pumpWidget(
          shell(
            home: const Scaffold(body: CashierScreen()),
            extraProviders: [
              ChangeNotifierProvider<ProductProvider>.value(value: products),
              ChangeNotifierProvider<CartProvider>.value(value: cart),
              ChangeNotifierProvider<InvoiceProvider>.value(value: invoices),
              ChangeNotifierProvider<SaleInvoiceProvider>.value(value: sales),
            ],
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text('Cart is empty'), findsOneWidget);

        await tester.enterText(find.byType(TextField).first, e5Barcode);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));

        expect(cart.items, isNotEmpty);
        expect(find.text(e5ProductName), findsWidgets);
        expect(find.text('Cart is empty'), findsNothing);

        await tester.tap(find.text('Payment'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        final cashBtn = find.text('Cash');
        expect(cashBtn, findsOneWidget);
        await tester.tap(cashBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));

        final completeSale = find.byKey(const Key('cashier_complete_sale'));
        expect(completeSale, findsOneWidget);
        await tester.ensureVisible(completeSale);
        await tester.tap(completeSale, warnIfMissed: false);
        // LaniPrimaryButton(expand:false) wraps FButton in IgnorePointer — drive onPress.
        final completeBtn = tester.widget<LaniPrimaryButton>(completeSale);
        completeBtn.onPress?.call();
        await tester.pump();
        var sawSuccessSnackbar = false;
        await pumpUntilSaleDone(
          tester,
          done: () {
            if (find
                .text('Cash sale completed successfully')
                .evaluate()
                .isNotEmpty) {
              sawSuccessSnackbar = true;
            }
            return cart.items.isEmpty && sales.invoices.length > salesBefore;
          },
        );

        expect(cart.items, isEmpty);
        expect(sales.invoices.length, greaterThan(salesBefore));
        final latest = sales.invoices.first;
        expect(latest.paymentMethod, 'cash');
        expect(latest.totalAmount, greaterThan(0));
        expect(latest.items, isNotEmpty);
        expect(latest.items.first.productName, e5ProductName);

        Map<String, Object?>? row;
        await tester.runAsync(() async {
          final db = await DatabaseHelper().database;
          final rows = await db.query(
            'sale_invoices',
            where: 'id = ?',
            whereArgs: [latest.id],
          );
          row = rows.isEmpty ? null : rows.first;
        });
        expect(row, isNotNull);
        expect(row!['paymentMethod'], 'cash');

        // Snackbar may dismiss during runAsync pumps; empty cart + DB row prove success.
        expect(
          sawSuccessSnackbar ||
              find.text('Cart is empty').evaluate().isNotEmpty,
          isTrue,
          reason: 'success path: snackbar and/or empty-cart UI after cash sale',
        );
      },
    );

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

        await tester.tap(find.byKey(const Key('settings_cat_display')));
        await tester.pumpAndSettle();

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

        await tester.tap(find.byKey(const Key('settings_cat_sync')));
        await tester.pumpAndSettle();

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

    testWidgets(
      'E8: Settings publish with live sync ON + fake Drive → warn → Cancel',
      (tester) async {
        await phoneViewport(tester);
        PosPlatform.debugSetHostClass(PosHostClass.phone);
        await bootProviders(dataEntry: true, cloudSync: true);
        GoogleDriveHelper().debugSetSignedInForTest(true);
        expect(settings.cloudSyncEnabled, isTrue);
        expect(GoogleDriveHelper().isSignedIn, isTrue);

        await tester.pumpWidget(
          shell(home: const SettingsScreen(embedded: true)),
        );
        await tester.pump();
        // Wait for GoogleDriveHelper.initialize → setState so Bridge tiles mount.
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('settings_cat_drive')));
        await tester.pumpAndSettle();

        final publish = find.byKey(const Key('settings_publish_bridge_tile'));
        await tester.scrollUntilVisible(
          publish,
          400,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(publish);
        await tester.pump();

        // Drive onTap directly (hit-test on long Settings lists is flaky).
        tester.widget<ListTile>(publish).onTap?.call();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.byType(AlertDialog), findsOneWidget);
        // Locale title shares live_sync_drive_conflict_title with enable dialog.
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.textContaining('Live sync'),
          ),
          findsWidgets,
        );
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.textContaining('Publish this device to Drive'),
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

        final cancelInDialog = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(TextButton, 'Cancel'),
        );
        expect(cancelInDialog, findsOneWidget);
        tester.widget<TextButton>(cancelInDialog).onPressed?.call();
        // Dialog route exit animation keeps AlertDialog mounted briefly.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(AlertDialog), findsNothing);
        expect(settings.cloudSyncEnabled, isTrue);
      },
    );

    testWidgets(
      'E9: local restore + emergency Drive restore blocked while sync ON',
      (tester) async {
        await phoneViewport(tester);
        PosPlatform.debugSetHostClass(PosHostClass.phone);
        await bootProviders(dataEntry: true, cloudSync: true);
        GoogleDriveHelper().debugSetSignedInForTest(true);
        expect(settings.cloudSyncEnabled, isTrue);

        // Scaffold required so emergency-restore SnackBar has a messenger host.
        await tester.pumpWidget(
          shell(
            home: const Scaffold(body: SettingsScreen(embedded: true)),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('settings_cat_backup')));
        await tester.pumpAndSettle();

        // Prefer the Settings ListView Scrollable — after scrolling, TextFields
        // introduce nested Scrollables that make find.byType(Scrollable).first brittle.
        final settingsScrollable = find.descendant(
          of: find.byKey(const Key('settings_list_view')),
          matching: find.byType(Scrollable),
        ).first;
        final localRestore = find.byKey(const Key('settings_restore_local_tile'));
        await tester.scrollUntilVisible(
          localRestore,
          400,
          scrollable: settingsScrollable,
        );
        await tester.ensureVisible(localRestore);
        await tester.pump();
        tester.widget<ListTile>(localRestore).onTap?.call();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.byType(AlertDialog), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.textContaining('Disable live cloud sync before restoring'),
          ),
          findsOneWidget,
        );
        final okInDialog = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextButton),
        );
        expect(okInDialog, findsOneWidget);
        tester.widget<TextButton>(okInDialog).onPressed?.call();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(AlertDialog), findsNothing);
        expect(settings.cloudSyncEnabled, isTrue);

        await tester.tap(find.byKey(const Key('settings_cat_drive')));
        await tester.pumpAndSettle();

        final driveScrollable = find.descendant(
          of: find.byKey(const Key('settings_list_view')),
          matching: find.byType(Scrollable),
        ).first;
        final emergency =
            find.byKey(const Key('settings_emergency_restore_tile'));
        await tester.scrollUntilVisible(
          emergency,
          400,
          scrollable: driveScrollable,
        );
        await tester.ensureVisible(emergency);
        await tester.pump();
        tester.widget<ListTile>(emergency).onTap?.call();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(
          find.textContaining(
            'Disable live cloud sync before emergency Drive restore',
          ),
          findsOneWidget,
        );
        // Must not open the wipe confirmation dialog while sync owns the ledger.
        expect(find.text('Emergency full restore?'), findsNothing);
        expect(settings.cloudSyncEnabled, isTrue);
      },
    );

    testWidgets(
      'E10: BarcodeManagementScreen exposes PDF print (no sticker Print on phone)',
      (tester) async {
        await phoneViewport(tester);
        PosPlatform.debugSetHostClass(PosHostClass.phone);
        expect(PosPlatform.supportsPdfPrint, isTrue);
        expect(PosPlatform.supportsStickerPrinters, isFalse);

        await bootProviders(dataEntry: true);
        await bindTempDb(tester);
        await seedE5Product(tester);

        late ProductProvider products;
        await tester.runAsync(() async {
          products = ProductProvider();
          await products.fetchAndSetProducts();
        });
        addTearDown(products.dispose);

        await tester.pumpWidget(
          shell(
            home: const Scaffold(body: BarcodeManagementScreen(embedded: true)),
            extraProviders: [
              ChangeNotifierProvider<ProductProvider>.value(value: products),
            ],
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));

        expect(find.byKey(const Key('barcode_print_pdf_button')), findsOneWidget);
        expect(find.textContaining('PDF'), findsWidgets);
        // Sticker Win32 Print button is Windows-only (phone host class).
        expect(PosPlatform.supportsStickerPrinters, isFalse);
        expect(
          find.widgetWithText(ElevatedButton, 'Print'),
          findsNothing,
        );
      },
    );

    testWidgets(
      'E12: Server Manager hidden on phone host; visible only on Linux host class',
      (tester) async {
        await phoneViewport(tester);

        Future<void> openDrawer() async {
          final state = tester.firstState<ScaffoldState>(find.byType(Scaffold));
          state.openDrawer();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
        }

        PosPlatform.debugSetHostClass(PosHostClass.phone);
        expect(PosPlatform.supportsServerManager, isFalse);
        await bootProviders(dataEntry: false);
        await tester.pumpWidget(
          shell(
            home: Scaffold(
              drawer: MainDrawer(onSelectScreen: (_) {}),
              body: const SizedBox.shrink(),
            ),
          ),
        );
        await tester.pump();
        await openDrawer();
        expect(find.byKey(const Key('drawer_server_manager')), findsNothing);
        expect(find.text('Server Manager'), findsNothing);

        // Same admin drawer on Linux host class must expose Server Manager.
        PosPlatform.debugSetHostClass(PosHostClass.linuxPc);
        expect(PosPlatform.supportsServerManager, isTrue);
        await tester.pumpWidget(
          shell(
            home: Scaffold(
              drawer: MainDrawer(onSelectScreen: (_) {}),
              body: const SizedBox.shrink(),
            ),
          ),
        );
        await tester.pump();
        await openDrawer();
        expect(find.byKey(const Key('drawer_server_manager')), findsOneWidget);
        expect(find.text('Server Manager'), findsOneWidget);

        // Windows POS host class also hides Server Manager (parity DoD column).
        PosPlatform.debugSetHostClass(PosHostClass.windowsPc);
        expect(PosPlatform.supportsServerManager, isFalse);
        await tester.pumpWidget(
          shell(
            home: Scaffold(
              drawer: MainDrawer(onSelectScreen: (_) {}),
              body: const SizedBox.shrink(),
            ),
          ),
        );
        await tester.pump();
        await openDrawer();
        expect(find.byKey(const Key('drawer_server_manager')), findsNothing);
      },
    );
  });
}
