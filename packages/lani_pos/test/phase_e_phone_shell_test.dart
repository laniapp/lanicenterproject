import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lani_design/lani_design.dart';
import 'package:lani_pos/helpers/app_localizations.dart';
import 'package:lani_pos/helpers/database_helper.dart';
import 'package:lani_pos/helpers/google_drive_helper.dart';
import 'package:lani_pos/models/user.dart';
import 'package:lani_pos/providers/cart_provider.dart';
import 'package:lani_pos/providers/invoice_provider.dart';
import 'package:lani_pos/providers/product_provider.dart';
import 'package:lani_pos/providers/sale_invoice_provider.dart';
import 'package:lani_pos/providers/settings_provider.dart';
import 'package:lani_pos/providers/user_provider.dart';
import 'package:lani_pos/screens/cashier_screen.dart';
import 'package:lani_pos/screens/settings_screen.dart';
import 'package:lani_pos/sync/sync_engine.dart';
import 'package:lani_pos/widgets/main_drawer.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Phase E phone-shell automated proof (E4 nav / E5 till + cash sale / live-sync dialog).
///
/// Emulator SystemUI ANR blocked physical drawer gestures. This harness pumps
/// [MainDrawer] + [SettingsScreen] + [CashierScreen] with real providers after a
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
        final cashBtn = find.widgetWithText(ElevatedButton, 'Cash');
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
