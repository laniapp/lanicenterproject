import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:io';
import 'package:lani_design/lani_design.dart';
import 'package:window_manager/window_manager.dart';
import 'package:provider/provider.dart';
import '../helpers/app_localizations.dart';
import '../widgets/main_drawer.dart';
import '../widgets/language_selector.dart';
import '../sync/sync_engine.dart';
import './admin_panel_screen.dart';
import './cashier_screen.dart';
import './dashboard_screen.dart';
import './user_management_screen.dart';
import './sales_report_screen.dart';
import './category_management_screen.dart';
import './customer_management_screen.dart';
import './debt_management_screen.dart';
import '../providers/user_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/product_provider.dart';
import '../providers/category_provider.dart';
import '../providers/customer_provider.dart';
import '../providers/sale_invoice_provider.dart';
import '../providers/return_invoice_provider.dart';
import '../providers/invoice_provider.dart';
import '../providers/stock_ledger_provider.dart';
import '../providers/inventory_ops_provider.dart';
import '../providers/bank_provider.dart';
import '../providers/delivery_provider.dart';
import '../providers/expenditure_provider.dart';
import './accountant_screen.dart';
import './advanced_accountant_screen.dart';
import './settings_screen.dart';
import './delivery_screen.dart';
import './barcode_management_screen.dart';
import './price_label_printer_screen.dart';
import './reports/advanced_reports_screen.dart';
import './inventory_hub_screen.dart';
import './device_security_screen.dart';
import './server_manager_screen.dart';

class HomeScreen extends StatefulWidget {
  // --- FIX: This file was missing its own routeName ---
  static const routeName = '/home';
  
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _selectedScreenIdentifier = DashboardScreen.routeName;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final sync = Provider.of<SyncEngine>(context, listen: false);
      final products = Provider.of<ProductProvider>(context, listen: false);
      final categories = Provider.of<CategoryProvider>(context, listen: false);
      final customers = Provider.of<CustomerProvider>(context, listen: false);
      final sales = Provider.of<SaleInvoiceProvider>(context, listen: false);
      final returns = Provider.of<ReturnInvoiceProvider>(context, listen: false);
      final purchases = Provider.of<InvoiceProvider>(context, listen: false);
      final ledger = Provider.of<StockLedgerProvider>(context, listen: false);
      final inventory = Provider.of<InventoryOpsProvider>(context, listen: false);
      final banks = Provider.of<BankProvider>(context, listen: false);
      final deliveries = Provider.of<DeliveryProvider>(context, listen: false);
      final expenditures = Provider.of<ExpenditureProvider>(context, listen: false);
      final users = Provider.of<UserProvider>(context, listen: false);
      sync.onCatalogSynced = () async {
        await Future.wait([
          products.fetchAndSetProducts(),
          categories.fetchAndSetCategories(),
          customers.fetchAndSetCustomers(),
          customers.fetchAndSetTransactions(),
          sales.fetchAndSetSaleInvoices(),
          returns.fetchAndSetReturnInvoices(),
          purchases.fetchAndSetInvoices(),
          ledger.refresh(),
          inventory.refreshAll(),
          banks.fetchAccounts(),
          banks.fetchTransactions(),
          deliveries.loadDeliveries(),
          expenditures.fetchAndSet(),
          users.loadUsers(),
        ]);
      };
      bindDeviceSecurityCallbacks(context);

      final user = Provider.of<UserProvider>(context, listen: false);
      final phoneDataEntry = Provider.of<SettingsProvider>(context, listen: false).phoneDataEntryMode;
      if (user.isAdmin) {
        setState(() => _selectedScreenIdentifier =
            phoneDataEntry ? AdminPanelScreen.routeName : DashboardScreen.routeName);
      } else if (user.isStockCounter) {
        setState(() => _selectedScreenIdentifier = InventoryHubScreen.routeName);
      } else if (user.canManageItems) {
        setState(() => _selectedScreenIdentifier = AdminPanelScreen.routeName);
      } else if (user.isAccountant || user.isAccountantChecker) {
        setState(() => _selectedScreenIdentifier = AdvancedAccountantScreen.routeName);
      } else if (user.isCashier) {
        if (phoneDataEntry) {
          setState(() => _selectedScreenIdentifier = user.canManageItems
              ? AdminPanelScreen.routeName
              : (user.canSeeAccountantPanel
                  ? AdvancedAccountantScreen.routeName
                  : CustomerManagementScreen.routeName));
        } else {
          setState(() => _selectedScreenIdentifier = CashierScreen.routeName);
        }
      }
    });
  }

  void _selectScreen(String identifier) {
    if (_selectedScreenIdentifier != identifier) {
      setState(() {
        _selectedScreenIdentifier = identifier;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context)!;
    Widget activeScreen;
    String activeScreenTitle;

    switch (_selectedScreenIdentifier) {
      case CashierScreen.routeName:
        activeScreen = const CashierScreen();
        activeScreenTitle = localizations.cashier;
        break;
      case AdminPanelScreen.routeName:
        activeScreen = const AdminPanelScreen();
        activeScreenTitle = localizations.admin;
        break;
      case AdvancedAccountantScreen.routeName:
        activeScreen = const AdvancedAccountantScreen();
        activeScreenTitle = localizations.translate('advanced_accountant');
        break;
      case AdvancedReportsScreen.routeName:
        // Legacy route → new hub
        activeScreen = const AdvancedAccountantScreen();
        activeScreenTitle = localizations.translate('advanced_accountant');
        break;
      case SalesReportScreen.routeName:
        activeScreen = const AdvancedAccountantScreen();
        activeScreenTitle = localizations.translate('advanced_accountant');
        break;
      case AccountantScreen.routeName:
        activeScreen = const AdvancedAccountantScreen();
        activeScreenTitle = localizations.translate('advanced_accountant');
        break;
      case UserManagementScreen.routeName:
        activeScreen = const UserManagementScreen(embedded: true);
        activeScreenTitle = localizations.translate('user_management');
        break;
      case CategoryManagementScreen.routeName:
        activeScreen = const CategoryManagementScreen(embedded: true);
        activeScreenTitle = localizations.categories;
        break;
      case CustomerManagementScreen.routeName:
        activeScreen = const CustomerManagementScreen(embedded: true);
        activeScreenTitle = localizations.customers;
        break;
      case DebtManagementScreen.routeName:
        activeScreen = const DebtManagementScreen(embedded: true);
        activeScreenTitle = localizations.debt;
        break;
      case SettingsScreen.routeName:
        activeScreen = const SettingsScreen(embedded: true);
        activeScreenTitle = localizations.settings;
        break;
      case BarcodeManagementScreen.routeName:
        activeScreen = const BarcodeManagementScreen(embedded: true);
        activeScreenTitle = localizations.translate('barcode_printing');
        break;
      case PriceLabelPrinterScreen.routeName:
        activeScreen = const PriceLabelPrinterScreen(embedded: true);
        activeScreenTitle = localizations.translate('price_label_printing');
        break;
      case InventoryHubScreen.routeName:
        activeScreen = const InventoryHubScreen();
        activeScreenTitle = localizations.translate('inventory');
        break;
      case DeviceSecurityScreen.routeName:
        activeScreen = const DeviceSecurityScreen(embedded: true);
        activeScreenTitle = localizations.translate('device_security_title');
        break;
      case ServerManagerScreen.routeName:
        activeScreen = const ServerManagerScreen();
        activeScreenTitle =
            localizations.translate('server_manager_title');
        break;
      case 'delivery':
  activeScreen = const DeliveryScreen(embedded: true);
  activeScreenTitle = localizations.translate('delivery_management');
        break;
      default:
        activeScreen = DashboardScreen(onSelectScreen: _selectScreen);
        activeScreenTitle = localizations.translate('dashboard');
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final loc = AppLocalizations.of(context);
        final confirmed = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) {
            final isDark = Theme.of(ctx).brightness == Brightness.dark;
            final accent = Theme.of(ctx).colorScheme.primary;
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              backgroundColor: isDark ? const Color(0xFF111827) : Colors.white,
              title: Row(
                children: [
                  Icon(Icons.exit_to_app, color: accent, size: 28),
                  const SizedBox(width: 8),
                  Expanded(child: Text(loc?.confirmExit ?? 'Confirm Exit', style: TextStyle(color: accent, fontWeight: FontWeight.bold))),
                ],
              ),
              content: Text(loc?.areYouSureYouWantToExit ?? 'Are you sure you want to exit?', style: TextStyle(fontSize: 16, color: isDark ? Colors.white : Colors.black87)),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: Text(loc?.cancel ?? 'Cancel', style: TextStyle(color: isDark ? Colors.grey[300] : Colors.grey[700])),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () => Navigator.of(ctx).pop(true),
                  icon: const Icon(Icons.check),
                  label: Text(loc?.exit ?? 'Exit'),
                ),
              ],
            );
          },
        );
        
        // If user confirms exit, actually close the app
        if (confirmed == true) {
          // Force close the application
          if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
            // For desktop platforms, use window manager
            await windowManager.close();
          } else {
            // For mobile platforms, use SystemNavigator
            SystemNavigator.pop();
          }
        }
      },
      child: Scaffold(
        onDrawerChanged: (isOpened) {
          if (isOpened) LaniMotion.lightHaptic();
        },
        appBar: AppBar(
          backgroundColor: LaniBrandTokens.primary,
          foregroundColor: LaniPos.onPrimary,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: Text(
            activeScreenTitle,
            style: const TextStyle(
              color: LaniPos.onPrimary,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
          ),
          titleTextStyle: const TextStyle(
            color: LaniPos.onPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
          iconTheme: const IconThemeData(color: LaniPos.onPrimary),
          actionsIconTheme: const IconThemeData(color: LaniPos.onPrimary),
          actions: [
            Consumer2<SettingsProvider, SyncEngine>(
              builder: (ctx, settings, sync, _) {
                if (!settings.cloudSyncEnabled) return const SizedBox.shrink();
                final icon = switch (sync.state) {
                  SyncConnectionState.online => FLucideIcons.cloudCheck,
                  SyncConnectionState.syncing => FLucideIcons.cloudCog,
                  SyncConnectionState.error => FLucideIcons.cloudOff,
                  SyncConnectionState.offline => FLucideIcons.cloud,
                };
                final color = switch (sync.state) {
                  SyncConnectionState.online => const Color(0xFF86EFAC),
                  SyncConnectionState.syncing => const Color(0xFFFDE68A),
                  SyncConnectionState.error => const Color(0xFFFCA5A5),
                  SyncConnectionState.offline => LaniPos.onPrimary.withValues(
                      alpha: 0.72,
                    ),
                };
                return IconButton(
                  tooltip: sync.lastError ?? sync.state.name,
                  icon: Icon(icon, color: color, size: 22),
                  onPressed: () {
                    LaniMotion.lightHaptic();
                    sync.syncNow();
                  },
                );
              },
            ),
            const LanguageSelector(),
          ],
        ),
        drawer: MainDrawer(onSelectScreen: _selectScreen),
        body: SafeArea(
          top: false,
          child: LaniFadeRise(
            key: ValueKey(_selectedScreenIdentifier),
            duration: LaniMotion.pageSlide,
            offset: 0.018,
            child: activeScreen,
          ),
        ),
      ),
    );
  }
}