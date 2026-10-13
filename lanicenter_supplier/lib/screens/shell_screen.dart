import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/core/qa/qa_smoke_launch.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/providers/shell_fab_provider.dart';
import 'package:lanicenter_supplier/providers/theme_provider.dart';
import 'package:lanicenter_supplier/screens/orders_screen.dart';
import 'package:lanicenter_supplier/screens/products_screen.dart';
import 'package:lanicenter_supplier/services/product_media_recovery.dart';
import 'package:lanicenter_supplier/widgets/app_update_gate.dart';
import 'package:lanicenter_supplier/widgets/phone_verify_gate.dart';

class _SupplierNavItem {
  const _SupplierNavItem({
    required this.index,
    required this.icon,
    required this.labelKey,
  });

  final int index;
  final IconData icon;
  final String labelKey;
}

const _supplierNav = <_SupplierNavItem>[
  _SupplierNavItem(
    index: 0,
    icon: FLucideIcons.layoutDashboard,
    labelKey: 'nav_dashboard',
  ),
  _SupplierNavItem(
    index: 1,
    icon: FLucideIcons.package,
    labelKey: 'nav_products',
  ),
  _SupplierNavItem(
    index: 2,
    icon: FLucideIcons.receiptText,
    labelKey: 'nav_orders',
  ),
  _SupplierNavItem(
    index: 3,
    icon: FLucideIcons.folders,
    labelKey: 'nav_categories',
  ),
  _SupplierNavItem(
    index: 4,
    icon: FLucideIcons.ellipsis,
    labelKey: 'more',
  ),
];

class ShellScreen extends ConsumerStatefulWidget {
  const ShellScreen({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends ConsumerState<ShellScreen> {
  var _mediaRecoveryTried = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _tryRecoverProductMedia();
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (mounted && !QaSmokeLaunch.isActive) {
        await AppUpdateGate.checkAndPrompt(context, ref, throttle: true);
      }
    });
  }

  Future<void> _tryRecoverProductMedia() async {
    if (_mediaRecoveryTried || !mounted) return;
    _mediaRecoveryTried = true;
    for (var i = 0; i < 40; i++) {
      final status = ref.read(authProvider).status;
      if (status == AuthStatus.authenticated) break;
      if (status == AuthStatus.unauthenticated) return;
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (!mounted) return;
    }
    if (!mounted) return;
    if (ref.read(authProvider).status != AuthStatus.authenticated) return;

    final pending = await ProductMediaRecovery.hasPending();
    if (!mounted) return;
    if (pending && widget.navigationShell.currentIndex != 1) {
      widget.navigationShell.goBranch(1);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      if (!mounted) return;
    }
    await recoverProductMediaAfterCamera(context, ref);
  }

  void _goBranch(int i) {
    LaniMotion.lightHaptic();
    widget.navigationShell.goBranch(
      i,
      initialLocation: i == widget.navigationShell.currentIndex,
    );
  }

  Widget? _buildFab({
    required int idx,
    required bool canWriteProducts,
    required bool canWriteOrders,
    required bool fabVisible,
    required AsyncValue<AppStrings> strings,
  }) {
    VoidCallback? fabPress;
    String? fabLabel;
    if (idx == 1 && canWriteProducts && fabVisible) {
      fabPress = () {
        LaniMotion.mediumHaptic();
        openProductEditor(context, ref);
      };
      fabLabel = strings.tr('add_product');
    } else if (idx == 2 && canWriteOrders && fabVisible) {
      fabPress = () {
        LaniMotion.mediumHaptic();
        createManualOrder(context, ref);
      };
      fabLabel = strings.tr('add_order');
    }
    if (fabPress == null || fabLabel == null) return null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Align(
        alignment: AlignmentDirectional.centerEnd,
        child: LaniSpringButton(
          key: ValueKey('fab-$idx'),
          expand: false,
          icon: FLucideIcons.plus,
          label: fabLabel,
          onPress: fabPress,
        ),
      ),
    );
  }

  Widget _phoneShell({
    required AsyncValue<AppStrings> strings,
    required int idx,
    required bool showPhoneBanner,
    required Widget? fab,
  }) {
    const navLabelStyle = TextStyle(fontSize: 11, fontWeight: FontWeight.w600);
    final footerNav = LaniImpellerGlassGate.useGlassChrome
        ? LaniImpellerGlassDock(
            selectedIndex: idx,
            accentColor: LaniSupplier.primary,
            onSelect: _goBranch,
            tabs: [
              for (final item in _supplierNav)
                LaniGlassDockTab(
                  label: strings.tr(item.labelKey),
                  icon: item.icon,
                ),
            ],
          )
        : LaniGlassDock(
            margin: EdgeInsets.fromLTRB(
              14,
              0,
              14,
              math.max(MediaQuery.viewPaddingOf(context).bottom, 8.0) + 10.0,
            ),
            child: FBottomNavigationBar(
              safeAreaBottom: false,
              index: idx,
              onChange: _goBranch,
              children: [
                for (final item in _supplierNav)
                  FBottomNavigationBarItem(
                    icon: Icon(item.icon),
                    label: Text(
                      strings.tr(item.labelKey),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: navLabelStyle,
                    ),
                  ),
              ],
            ),
          );
    return FScaffold(
      childPad: false,
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (fab != null) fab,
          footerNav,
        ],
      ),
      child: Column(
        children: [
          const PhoneVerifyBanner(),
          Expanded(
            child: showPhoneBanner
                ? MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    child: widget.navigationShell,
                  )
                : widget.navigationShell,
          ),
        ],
      ),
    );
  }

  Widget _railShell({
    required AsyncValue<AppStrings> strings,
    required int idx,
    required bool desktop,
    required bool showPhoneBanner,
    required Widget? fab,
    required String? userName,
  }) {
    final railWidth = desktop ? 220.0 : 72.0;
    return Scaffold(
      backgroundColor: LaniColors.background,
      body: Row(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.9),
              border: Border(
                right: BorderSide(color: LaniGlass.hairline(0.7), width: 0.5),
              ),
            ),
            child: SizedBox(
              width: railWidth,
              child: Column(
                children: [
                  // Compact under LaniDesktopTitleBar — avoid triple brand chrome.
                  Padding(
                    padding: EdgeInsets.fromLTRB(12, desktop ? 10 : 12, 12, 8),
                    child: desktop
                        ? const Row(
                            children: [
                              LaniBrandMark(
                                size: 26,
                                brand: LaniAppBrand.supplier,
                                color: LaniSupplier.primary,
                                radius: 8,
                              ),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Supplier',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: LaniSupplier.primary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : Column(
                            children: [
                              const LaniBrandMark(
                                size: 36,
                                brand: LaniAppBrand.supplier,
                                color: LaniSupplier.primary,
                                radius: 10,
                              ),
                              const SizedBox(height: 10),
                              Container(
                                width: 28,
                                height: 3,
                                decoration: BoxDecoration(
                                  color: LaniSupplier.primary,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                              ),
                            ],
                          ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      children: [
                        for (final item in _supplierNav)
                          _RailNavTile(
                            icon: item.icon,
                            label: strings.tr(item.labelKey),
                            selected: idx == item.index,
                            desktop: desktop,
                            onTap: () => _goBranch(item.index),
                          ),
                      ],
                    ),
                  ),
                  if (userName != null) ...[
                    const Divider(color: LaniColors.border, height: 1),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
                      child: Text(
                        userName,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: LaniColors.textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Expanded(
            child: ColoredBox(
              color: LaniColors.background,
              child: Column(
                children: [
                  const PhoneVerifyBanner(),
                  Expanded(
                    child: showPhoneBanner
                        ? MediaQuery.removePadding(
                            context: context,
                            removeTop: true,
                            child: widget.navigationShell,
                          )
                        : widget.navigationShell,
                  ),
                  if (fab != null) fab,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final navigationShell = widget.navigationShell;
    final strings = ref.watch(stringsProvider);
    ref.watch(appThemeProvider);
    final user = ref.watch(authProvider).user;
    final showPhoneBanner = user != null && !user.phoneVerified;
    final idx = navigationShell.currentIndex;
    final canWriteProducts = user?.hasPermission('products.write') ?? false;
    final canWriteOrders = user?.hasPermission('orders.write') ?? false;
    final fabVisible = ref.watch(shellFabVisibleProvider);
    final width = MediaQuery.sizeOf(context).width;
    final phone = LaniBreakpoints.isPhone(width);
    final desktop = LaniBreakpoints.isDesktop(width);

    final fab = _buildFab(
      idx: idx,
      canWriteProducts: canWriteProducts,
      canWriteOrders: canWriteOrders,
      fabVisible: fabVisible,
      strings: strings,
    );

    if (phone) {
      return _phoneShell(
        strings: strings,
        idx: idx,
        showPhoneBanner: showPhoneBanner,
        fab: fab,
      );
    }

    return _railShell(
      strings: strings,
      idx: idx,
      desktop: desktop,
      showPhoneBanner: showPhoneBanner,
      fab: fab,
      userName: user?.name,
    );
  }
}

class _RailNavTile extends StatelessWidget {
  const _RailNavTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.desktop,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool desktop;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2, left: 6, right: 6),
      child: Material(
        color: selected ? LaniOcean.canvas : Colors.transparent,
        borderRadius: BorderRadius.circular(LaniSpace.radiusMd),
        clipBehavior: Clip.antiAlias,
        child: LaniSpringTap(
          onTap: onTap,
          child: Stack(
            children: [
              if (selected)
                PositionedDirectional(
                  start: 0,
                  top: 8,
                  bottom: 8,
                  child: Container(
                    width: 3,
                    decoration: BoxDecoration(
                      color: LaniSupplier.primary,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: desktop ? 12 : 8,
                  vertical: 10,
                ),
                child: Row(
                  mainAxisAlignment: desktop
                      ? MainAxisAlignment.start
                      : MainAxisAlignment.center,
                  children: [
                    Icon(
                      icon,
                      color:
                          selected ? LaniSupplier.primary : LaniColors.textMuted,
                      size: 22,
                    ),
                    if (desktop) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: selected
                                ? LaniColors.text
                                : LaniColors.textMuted,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
