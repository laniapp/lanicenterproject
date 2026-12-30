import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:intl/date_symbol_data_local.dart';
import 'package:window_manager/window_manager.dart';
import 'helpers/database_helper.dart';
import 'helpers/google_drive_helper.dart';
import 'helpers/platform_capabilities.dart';


import 'helpers/app_localizations.dart';
import 'helpers/pos_text_scaler.dart';
import 'providers/cart_provider.dart';
import 'providers/category_provider.dart';
import 'providers/customer_provider.dart';
import 'providers/invoice_provider.dart';
import 'providers/language_provider.dart';
import 'providers/product_provider.dart';
import 'providers/report_provider.dart';
import 'providers/return_invoice_provider.dart';
import 'providers/sale_invoice_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/user_provider.dart';
import 'providers/delivery_provider.dart';
import 'providers/expenditure_provider.dart';
import 'providers/bank_provider.dart';
import 'providers/accountant_close_provider.dart';
import 'providers/stock_ledger_provider.dart';
import 'providers/inventory_ops_provider.dart';
import 'providers/inventory_analytics_provider.dart';
import 'sync/sync_engine.dart';
import 'screens/expenditure_list_screen.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/bank_screen.dart';
import 'widgets/full_screen_toggle_wrapper.dart';
import 'screens/delivery_screen.dart';
import 'screens/barcode_management_screen.dart';
import 'screens/price_label_printer_screen.dart';
import 'screens/server_manager_screen.dart';
import 'package:ckb_localizations/ckb_localizations.dart';
import 'package:logging/logging.dart';

import 'theme/pos_theme.dart';

Future<void> main(List<String> args) async {
  LaniBrandTokens.install(LaniAppBrand.pos);
  // Initialize logging to show all logs in the terminal
    Logger.root.level = Level.ALL;
    Logger.root.onRecord.listen((record) {
      // Log to console in a readable format

      // ignore_for_file: avoid_print
      // This is the only allowed print for logging output

      print('[${record.level.name}] ${record.loggerName}: ${record.time}: ${record.message}');
  });
  WidgetsFlutterBinding.ensureInitialized();

  final serverManagerOnly = args.contains(ServerManagerScreen.argFlag) ||
      args.contains('--server_manager');

  // Edge-to-edge on mobile; desktop prefers landscape till layout.
  if (PosPlatform.isMobile) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  } else {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  if (PosPlatform.supportsWindowChrome) {
    await windowManager.ensureInitialized();

    final WindowOptions windowOptions = serverManagerOnly
        ? const WindowOptions(
            size: Size(1080, 720),
            minimumSize: Size(860, 560),
            center: true,
            backgroundColor: Colors.transparent,
            skipTaskbar: false,
            titleBarStyle: TitleBarStyle.normal,
            windowButtonVisibility: true,
            title: 'Lani POS Server Manager',
          )
        : const WindowOptions(
            size: Size(1280, 800),
            center: true,
            backgroundColor: Colors.transparent,
            skipTaskbar: false,
            titleBarStyle: TitleBarStyle.hidden,
            windowButtonVisibility: false,
            title: 'Lani POS',
          );

    await windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.setSkipTaskbar(false);
      await windowManager.show();
      await windowManager.focus();
      await windowManager.setTitle(
        serverManagerOnly ? 'Lani POS Server Manager' : 'Lani POS',
      );
      await windowManager.setAlwaysOnBottom(false);
      await windowManager.setPreventClose(false);

      if (!serverManagerOnly) {
        Future.delayed(const Duration(milliseconds: 500), () async {
          if (!await windowManager.isFullScreen()) {
            await windowManager.setFullScreen(true);
          }
        });
      }
    });
  }

  if (serverManagerOnly) {
    runApp(const ServerManagerApp());
    return;
  }
  
  // Initialize Intl with safe, supported locales for date formatting
  // Note: 'en' alone is not a valid date symbols locale, use 'en_US'.
  try {
    await initializeDateFormatting('en_US', null);
    await initializeDateFormatting('ar', null);
  } catch (_) {
    // Best-effort; continue even if initialization fails (e.g., platform provides ICU)
  }
  // Set a safe default to avoid "Invalid locale 'en'"
  Intl.defaultLocale = 'en_US';
  
  // Seed all categories into the database (only runs once)
  try {
    await DatabaseHelper().seedAllCategories();
  } catch (e) {
    debugPrint('Category seeding error: ${e.toString()}');
  }
  // Restore Google Drive session early (offline refresh tokens).
  GoogleDriveHelper().initialize();
  // Windows AXTree spam is a known Flutter engine bug. Keep a simple runApp;
  // ExcludeSemantics + TooltipVisibility are applied in MaterialApp.builder.
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (ctx) => LanguageProvider()),
        ChangeNotifierProvider(create: (ctx) => SettingsProvider()),
        ChangeNotifierProxyProvider<SettingsProvider, CartProvider>(
          create: (ctx) => CartProvider(),
          update: (ctx, settings, previous) {
            final cart = previous ?? CartProvider();
            cart.syncDisplayCurrency(settings.currency);
            return cart;
          },
        ),
        ChangeNotifierProxyProvider<SettingsProvider, SyncEngine>(
          create: (ctx) {
            final settings = Provider.of<SettingsProvider>(ctx, listen: false);
            final engine = SyncEngine(settings);
            engine.start();
            return engine;
          },
          update: (ctx, settings, previous) {
            final engine = previous ?? SyncEngine(settings);
            if (previous == null) engine.start();
            return engine;
          },
        ),
        ChangeNotifierProvider(create: (ctx) => UserProvider()),
  ChangeNotifierProvider(create: (ctx) => ExpenditureProvider()),
  ChangeNotifierProvider(create: (ctx) => BankProvider()),
  ChangeNotifierProvider(create: (ctx) => AccountantCloseProvider()..load()),
        ChangeNotifierProvider(create: (ctx) => CategoryProvider()),
        ChangeNotifierProvider(create: (ctx) => CustomerProvider()),
        ChangeNotifierProvider(create: (ctx) => ProductProvider()),
        ChangeNotifierProxyProvider<ProductProvider, StockLedgerProvider>(
          create: (ctx) {
            final products = Provider.of<ProductProvider>(ctx, listen: false);
            final ledger = StockLedgerProvider(products);
            products.attachLedger(ledger);
            return ledger;
          },
          update: (ctx, products, previous) {
            final ledger = previous ?? StockLedgerProvider(products);
            products.attachLedger(ledger);
            return ledger;
          },
        ),
        ChangeNotifierProxyProvider2<StockLedgerProvider, ProductProvider, InventoryOpsProvider>(
          create: (ctx) => InventoryOpsProvider(
            Provider.of<StockLedgerProvider>(ctx, listen: false),
            Provider.of<ProductProvider>(ctx, listen: false),
          ),
          update: (ctx, ledger, products, previous) =>
              previous ?? InventoryOpsProvider(ledger, products),
        ),
        ChangeNotifierProxyProvider<ProductProvider, InventoryAnalyticsProvider>(
          create: (ctx) => InventoryAnalyticsProvider(
            Provider.of<ProductProvider>(ctx, listen: false),
          ),
          update: (ctx, products, previous) => previous ?? InventoryAnalyticsProvider(products),
        ),
        ChangeNotifierProvider(create: (ctx) => DeliveryProvider()),
        ChangeNotifierProxyProvider<ProductProvider, InvoiceProvider>(
          create: (ctx) => InvoiceProvider(Provider.of<ProductProvider>(ctx, listen: false)),
          update: (ctx, productProvider, previousInvoiceProvider) => InvoiceProvider(productProvider),
        ),
        ChangeNotifierProxyProvider<ProductProvider, SaleInvoiceProvider>(
          create: (ctx) => SaleInvoiceProvider(Provider.of<ProductProvider>(ctx, listen: false)),
          update: (ctx, productProvider, previousSaleInvoiceProvider) => SaleInvoiceProvider(productProvider),
        ),
        ChangeNotifierProxyProvider<ProductProvider, ReturnInvoiceProvider>(
          create: (ctx) => ReturnInvoiceProvider(Provider.of<ProductProvider>(ctx, listen: false)),
          update: (ctx, productProvider, previousReturnInvoiceProvider) => ReturnInvoiceProvider(productProvider),
        ),
        ChangeNotifierProxyProvider4<SaleInvoiceProvider, ReturnInvoiceProvider, InvoiceProvider, ProductProvider, ReportProvider>(
          create: (ctx) => ReportProvider(
            Provider.of<SaleInvoiceProvider>(ctx, listen: false),
            Provider.of<ReturnInvoiceProvider>(ctx, listen: false),
            Provider.of<InvoiceProvider>(ctx, listen: false),
            Provider.of<ProductProvider>(ctx, listen: false),
          ),
          update: (ctx, sales, returns, purchases, products, previousReportProvider) => ReportProvider(
            sales,
            returns,
            purchases,
            products,
          ),
        ),
      ],
      child: Consumer2<SettingsProvider, LanguageProvider>(
        builder: (context, settings, languageProvider, child) {
          // Map app language to a supported Intl locale for DateFormat
          switch (languageProvider.locale.languageCode) {
            case 'ar':
              Intl.defaultLocale = 'ar';
              break;
            case 'en':
              Intl.defaultLocale = 'en_US';
              break;
            case 'ckb':
            default:
              // CKB is not provided by intl date symbols; use a safe fallback
              Intl.defaultLocale = 'en_US';
          }
          // Use the appropriate font based on user settings
          final selectedFont = settings.appFont.fontFamily;
          final fontFallback = [
            'NotoKufiArabic',
            ...LaniUiFont.fallbacksForFamily(selectedFont),
          ];
          return MaterialApp(
            title: 'Lani POS',
            debugShowCheckedModeBanner: false,
            locale: languageProvider.locale,
            localizationsDelegates: [
              AppLocalizations.delegate,
              ...CkbLocalizations.localizationsDelegates,
              const _PosForuiLocalizationsDelegate(),
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [
              Locale('ckb'), // Central Kurdish (default)
              Locale('ar'),  // Arabic
              Locale('en'),  // English
            ],
            localeResolutionCallback: (locale, supportedLocales) {
              // Check if our custom AppLocalizations supports this locale
              if (locale != null) {
                for (final supportedLocale in supportedLocales) {
                  if (supportedLocale.languageCode == locale.languageCode) {
                    return supportedLocale;
                  }
                }
              }
              // Fallback to Central Kurdish for our custom localizations
              return const Locale('ckb');
            },
            builder: (context, child) {
              TextDirection getTextDirection(String languageCode) {
                if (languageCode == 'ar' || languageCode == 'ckb') {
                  return TextDirection.rtl;
                } else {
                  return TextDirection.ltr;
                }
              }
              Widget content = Directionality(
                textDirection: getTextDirection(languageProvider.locale.languageCode),
                child: FullScreenToggleWrapper(child: child!),
              );
              // Avoid Windows AXTree spam from Tooltip overlays / semantics.
              if (PosPlatform.isWindows) {
                content = TooltipVisibility(
                  visible: false,
                  child: ExcludeSemantics(child: content),
                );
              }
              final media = MediaQuery.of(context);
              return MediaQuery(
                data: media.copyWith(
                  textScaler: PosTextScaler(
                    media.textScaler,
                    PosTextScaler.clampFactor(settings.textScaleFactor),
                  ),
                ),
                child: LaniAppShell(
                  brand: LaniAppBrand.pos,
                  brightness: Theme.of(context).brightness,
                  fontFamily: selectedFont,
                  child: content,
                ),
              );
            },
            themeMode: settings.themeMode,
            theme: PosTheme.lightFor(
              fontFamily: selectedFont,
              fontFamilyFallback: fontFallback,
            ),
            darkTheme: PosTheme.darkFor(
              fontFamily: selectedFont,
              fontFamilyFallback: fontFallback,
            ),
            home: const SplashScreen(),
            routes: {
              AuthScreen.routeName: (ctx) => const AuthScreen(),
              HomeScreen.routeName: (ctx) => const HomeScreen(),
              BarcodeManagementScreen.routeName: (ctx) => const BarcodeManagementScreen(),
              PriceLabelPrinterScreen.routeName: (ctx) => const PriceLabelPrinterScreen(),
              'delivery': (ctx) => const DeliveryScreen(),
              ExpenditureListScreen.routeName: (ctx) => const ExpenditureListScreen(),
              '/bank': (ctx) => const BankScreen(),
            },
          );
        },
      ),
    );
  }
}

/// Forui has no `ckb` strings. Load Arabic Forui copy for Sorani so the
/// locale delegate warning does not fire on every POS frame.
class _PosForuiLocalizationsDelegate extends LocalizationsDelegate<FLocalizations> {
  const _PosForuiLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) =>
      locale.languageCode == 'ckb' || FLocalizations.delegate.isSupported(locale);

  @override
  Future<FLocalizations> load(Locale locale) {
    final resolved = locale.languageCode == 'ckb' ? const Locale('ar') : locale;
    return FLocalizations.delegate.load(resolved);
  }

  @override
  bool shouldReload(covariant LocalizationsDelegate<FLocalizations> old) => false;
}
