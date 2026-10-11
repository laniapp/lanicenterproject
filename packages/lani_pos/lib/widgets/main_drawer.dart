import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';
import 'package:provider/provider.dart';
import '../providers/user_provider.dart';
import '../providers/settings_provider.dart';
import '../helpers/app_localizations.dart';
import '../screens/settings_screen.dart';
import '../screens/auth_screen.dart';
import '../screens/barcode_management_screen.dart';
import '../screens/price_label_printer_screen.dart';
import '../screens/dashboard_screen.dart';
import '../screens/cashier_screen.dart';
import '../screens/admin_panel_screen.dart';
import '../screens/category_management_screen.dart';
import '../screens/customer_management_screen.dart';
import '../screens/debt_management_screen.dart';
import '../screens/advanced_accountant_screen.dart';
import '../screens/user_management_screen.dart';
import '../screens/inventory_hub_screen.dart';
import '../screens/device_security_screen.dart';
import '../screens/server_manager_screen.dart';
import '../services/server_host_control.dart';
import '../helpers/platform_capabilities.dart';
import 'role_display_widget.dart';

class MainDrawer extends StatelessWidget {
  const MainDrawer({super.key, required this.onSelectScreen});
  final void Function(String identifier) onSelectScreen;

  Widget _icon(IconData icon, {Color? color}) {
    return Icon(
      icon,
      size: 20,
      color: color ?? LaniBrandTokens.primary,
    );
  }

  Widget _header(BuildContext context, {required String title}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [
                  LaniPos.primaryDeep.withValues(alpha: 0.55),
                  LaniOcean.darkSurface,
                ]
              : [
                  LaniPos.primarySoft,
                  LaniPos.primarySoft2,
                  LaniOcean.surface,
                ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border(
          bottom: BorderSide(
            color: LaniBrandTokens.primary.withValues(alpha: 0.12),
          ),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const LaniBrandMark(
                  size: 44,
                  brand: LaniAppBrand.pos,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: isDark
                              ? LaniPos.darkPrimary
                              : LaniBrandTokens.primary,
                          letterSpacing: -0.3,
                        ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const RoleDisplayWidget(
              useCard: true,
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = Provider.of<UserProvider>(context);
    final hideCashier = Provider.of<SettingsProvider>(context).phoneDataEntryMode;
    final loc = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final canvas = isDark ? LaniOcean.darkCanvas : LaniOcean.surface2;

    void navigate(String identifier) {
      Navigator.of(context).pop();
      onSelectScreen(identifier);
    }

    // Phone counter role: only stocktaking + logout.
    if (user.isStockCounter) {
      return Drawer(
        backgroundColor: canvas,
        child: Column(
          children: [
            _header(
              context,
              title: loc?.translate('stock_counter') ?? 'Stock Counter',
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                children: [
                  LaniTgSection(
                    children: [
                      LaniTgCell(
                        leading: _icon(FLucideIcons.clipboardCheck),
                        title: loc?.translate('stocktaking') ?? 'Stocktaking',
                        showDivider: false,
                        onTap: () => navigate(InventoryHubScreen.routeName),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: LaniTgSection(
                margin: EdgeInsets.zero,
                children: [
                  LaniTgCell(
                    leading: _icon(
                      FLucideIcons.logOut,
                      color: LaniOcean.danger,
                    ),
                    title: loc?.logout ?? 'Logout',
                    destructive: true,
                    showDivider: false,
                    onTap: () {
                      Navigator.of(context).pop();
                      Provider.of<UserProvider>(context, listen: false).logout();
                      Navigator.of(context)
                          .pushReplacementNamed(AuthScreen.routeName);
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final mainCells = <Widget>[
      if (user.isAdmin)
        LaniTgCell(
          leading: _icon(FLucideIcons.layoutDashboard),
          title: loc?.dashboard ?? 'Dashboard',
          onTap: () => navigate(DashboardScreen.routeName),
        ),
      if (!hideCashier && (user.isCashier || user.isAdmin))
        LaniTgCell(
          key: const Key('drawer_cashier'),
          leading: _icon(FLucideIcons.calculator),
          title: loc?.cashier ?? 'Cashier',
          onTap: () => navigate(CashierScreen.routeName),
        ),
      if (user.canManageItems)
        LaniTgCell(
          leading: _icon(FLucideIcons.package),
          title: loc?.productManagement ?? 'Product Management',
          onTap: () => navigate(AdminPanelScreen.routeName),
        ),
      if (user.canSeeInventoryHub)
        LaniTgCell(
          leading: _icon(FLucideIcons.warehouse),
          title: loc?.translate('inventory') ?? 'Inventory',
          onTap: () => navigate(InventoryHubScreen.routeName),
        ),
      if (user.canManageItems)
        LaniTgCell(
          leading: _icon(FLucideIcons.folders),
          title: loc?.categoryManagement ?? 'Category Management',
          onTap: () => navigate(CategoryManagementScreen.routeName),
        ),
      LaniTgCell(
        leading: _icon(FLucideIcons.truck),
        title: loc?.translate('delivery_management') ?? 'Delivery Management',
        onTap: () => navigate('delivery'),
      ),
      if (user.isAdmin || user.isCashier)
        LaniTgCell(
          leading: _icon(FLucideIcons.users),
          title: loc?.customerManagement ?? 'Customer Management',
          onTap: () => navigate(CustomerManagementScreen.routeName),
        ),
      if (user.isAdmin || user.isCashier)
        LaniTgCell(
          leading: _icon(FLucideIcons.bookOpen),
          title: loc?.debtManagement ?? 'Debt Management',
          showDivider: false,
          onTap: () => navigate(DebtManagementScreen.routeName),
        ),
    ];
    if (mainCells.isNotEmpty) {
      final last = mainCells.last;
      if (last is LaniTgCell && last.showDivider) {
        mainCells[mainCells.length - 1] = LaniTgCell(
          key: last.key,
          leading: last.leading,
          title: last.title,
          subtitle: last.subtitle,
          trailing: last.trailing,
          onTap: last.onTap,
          showDivider: false,
          destructive: last.destructive,
          dense: last.dense,
        );
      }
    }

    final adminCells = <Widget>[
      if (user.canSeeAccountantPanel || user.isAdmin)
        LaniTgCell(
          leading: _icon(FLucideIcons.wallet),
          title: loc?.translate('advanced_accountant') ?? 'Advanced Accountant',
          onTap: () => navigate(AdvancedAccountantScreen.routeName),
        ),
      if (user.isAdmin)
        LaniTgCell(
          leading: _icon(FLucideIcons.users),
          title: loc?.userManagement ?? 'User Management',
          onTap: () => navigate(UserManagementScreen.routeName),
        ),
      if (user.isAdmin)
        LaniTgCell(
          leading: _icon(FLucideIcons.shield),
          title: loc?.translate('device_security_title') ?? 'Device Security',
          onTap: () => navigate(DeviceSecurityScreen.routeName),
        ),
      if (user.isAdmin && PosPlatform.supportsServerManager)
        LaniTgCell(
          key: const Key('drawer_server_manager'),
          leading: _icon(FLucideIcons.server),
          title: loc?.translate('server_manager_title') ?? 'Server Manager',
          subtitle: loc?.translate('server_manager_sub') ??
              'Open in a new window',
          onTap: () async {
            Navigator.of(context).pop();
            try {
              await ServerHostControl.openInNewWindow();
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Could not open Server Manager: $e')),
                );
                onSelectScreen(ServerManagerScreen.routeName);
              }
            }
          },
        ),
      if (user.canManageItems)
        LaniTgCell(
          leading: _icon(FLucideIcons.scanBarcode),
          title: loc?.translate('barcode_printing') ?? 'Barcode Printing',
          onTap: () => navigate(BarcodeManagementScreen.routeName),
        ),
      if (user.canManageItems)
        LaniTgCell(
          leading: _icon(FLucideIcons.tag),
          title: loc?.translate('price_label_printing') ?? 'Price Label Studio',
          showDivider: false,
          onTap: () => navigate(PriceLabelPrinterScreen.routeName),
        ),
    ];
    if (adminCells.isNotEmpty) {
      final last = adminCells.last;
      if (last is LaniTgCell && last.showDivider) {
        adminCells[adminCells.length - 1] = LaniTgCell(
          key: last.key,
          leading: last.leading,
          title: last.title,
          subtitle: last.subtitle,
          trailing: last.trailing,
          onTap: last.onTap,
          showDivider: false,
          destructive: last.destructive,
          dense: last.dense,
        );
      }
    }

    final footerCells = <Widget>[
      if (user.isAdmin || user.isCashier || user.canManageItems)
        LaniTgCell(
          leading: _icon(FLucideIcons.settings),
          title: loc?.settings ?? 'Settings',
          onTap: () {
            Navigator.of(context).pop();
            Navigator.of(context).push(
              MaterialPageRoute(builder: (ctx) => const SettingsScreen()),
            );
          },
        ),
      LaniTgCell(
        leading: _icon(FLucideIcons.logOut, color: LaniOcean.danger),
        title: loc?.logout ?? 'Logout',
        destructive: true,
        showDivider: false,
        onTap: () {
          Navigator.of(context).pop();
          Provider.of<UserProvider>(context, listen: false).logout();
          Navigator.of(context).pushReplacementNamed(AuthScreen.routeName);
        },
      ),
    ];

    return Drawer(
      backgroundColor: canvas,
      child: Column(
        children: [
          _header(context, title: 'Lani POS'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              children: [
                if (mainCells.isNotEmpty) LaniTgSection(children: mainCells),
                if (adminCells.isNotEmpty) LaniTgSection(children: adminCells),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: LaniTgSection(
              margin: EdgeInsets.zero,
              children: footerCells,
            ),
          ),
        ],
      ),
    );
  }
}
