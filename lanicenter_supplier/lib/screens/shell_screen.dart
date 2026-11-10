import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/core/qa/qa_smoke_launch.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/providers/live_alarm_provider.dart';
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
          ?fab,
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
    required int idx,
    required bool desktop,
    required bool showPhoneBanner,
    required Widget? fab,
  }) {
    final page = showPhoneBanner
        ? MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: widget.navigationShell,
          )
        : widget.navigationShell;
    return Scaffold(
      backgroundColor: LaniColors.background,
      body: Row(
        children: [
          SupplierSideRail(
            selectedIndex: idx,
            desktop: desktop,
            onSelect: _goBranch,
          ),
          Expanded(
            child: ColoredBox(
              color: LaniColors.background,
              child: Column(
                children: [
                  const PhoneVerifyBanner(),
                  Expanded(
                    child: _DeskFade(
                      path: '$idx',
                      child: page,
                    ),
                  ),
                  ?fab,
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
      idx: idx,
      desktop: desktop,
      showPhoneBanner: showPhoneBanner,
      fab: fab,
    );
  }
}

/// Desktop and tablet pages that sit above the tab shell (settings, orders,
/// staff) keep the same rail as Lani OPS.
class SupplierDeskFrame extends StatelessWidget {
  const SupplierDeskFrame({
    super.key,
    required this.path,
    required this.child,
  });

  final String path;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (LaniBreakpoints.isPhone(width)) return child;
    final desktop = LaniBreakpoints.isDesktop(width);
    return Scaffold(
      backgroundColor: LaniColors.background,
      body: Row(
        children: [
          SupplierSideRail(
            selectedIndex: supplierRailIndexForPath(path),
            desktop: desktop,
            onSelect: (index) {
              LaniMotion.lightHaptic();
              context.go(_supplierPaths[index]);
            },
          ),
          Expanded(
            child: ColoredBox(
              color: LaniColors.background,
              child: Column(
                children: [
                  const PhoneVerifyBanner(),
                  Expanded(
                    child: _DeskFade(path: path, child: child),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

const _supplierPaths = <String>[
  '/',
  '/products',
  '/orders',
  '/categories',
  '/more',
];

int supplierRailIndexForPath(String path) {
  if (path == '/' || path.isEmpty) return 0;
  if (path.startsWith('/products') || path.startsWith('/promote')) return 1;
  if (path.startsWith('/orders')) return 2;
  if (path.startsWith('/categories')) return 3;
  return 4;
}

class SupplierSideRail extends ConsumerWidget {
  const SupplierSideRail({
    super.key,
    required this.selectedIndex,
    required this.desktop,
    required this.onSelect,
  });

  final int selectedIndex;
  final bool desktop;
  final void Function(int index) onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final user = ref.watch(authProvider).user;
    final userName = user?.name;
    final roleLabel = _storeRoleLabel(strings, user?.storeRole);
    final railWidth = desktop ? 248.0 : 72.0;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: BorderDirectional(
          end: BorderSide(color: LaniOcean.line),
        ),
      ),
      child: SizedBox(
        width: railWidth,
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(16, desktop ? 20 : 16, 16, 8),
              child: desktop
                  ? const _SupplierBrandChip()
                  : const LaniBrandMark(
                      size: 36,
                      brand: LaniAppBrand.supplier,
                      color: LaniSupplier.primary,
                      radius: 12,
                    ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: [
                  for (final item in _supplierNav)
                    _RailNavTile(
                      icon: item.icon,
                      label: strings.tr(item.labelKey),
                      selected: selectedIndex == item.index,
                      desktop: desktop,
                      onTap: () => onSelect(item.index),
                    ),
                ],
              ),
            ),
            const Divider(color: LaniColors.border, height: 1),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 8, 12),
              child: Row(
                children: [
                  if (desktop && userName != null)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            userName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: LaniColors.text,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (roleLabel.isNotEmpty)
                            Text(
                              roleLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: LaniColors.textMuted,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    )
                  else
                    const Spacer(),
                  LaniSpringTap(
                    onTap: () async {
                      LaniMotion.lightHaptic();
                      await ref.read(liveAlarmProvider).stop();
                      await ref.read(authProvider.notifier).logout();
                      if (!context.mounted) return;
                      context.go('/login');
                    },
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(
                        FLucideIcons.logOut,
                        color: LaniColors.textMuted,
                        size: 18,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _storeRoleLabel(AsyncValue<AppStrings> strings, String? role) {
  return switch (role) {
    'OWNER' => strings.tr('store_role_owner'),
    'CO_OWNER' => strings.tr('store_role_co_owner'),
    'STAFF' => strings.tr('store_role_staff'),
    _ => '',
  };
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
    final color = selected ? LaniSupplier.primary : LaniColors.textMuted;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: _RailHover(
        borderRadius: BorderRadius.circular(12),
        idleColor: selected ? LaniSupplier.primarySoft : Colors.transparent,
        hoverColor: selected
            ? LaniSupplier.primarySoft
            : LaniSupplier.primarySoft.withValues(alpha: 0.55),
        child: LaniSpringTap(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: desktop ? 12 : 0,
              vertical: 10,
            ),
            child: Row(
              mainAxisAlignment: desktop
                  ? MainAxisAlignment.start
                  : MainAxisAlignment.center,
              children: [
                Icon(icon, color: color, size: 20),
                if (desktop) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: color,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SupplierBrandChip extends StatelessWidget {
  const _SupplierBrandChip();

  @override
  Widget build(BuildContext context) {
    const h = 32.0;
    final scale = h / 64;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: LaniSupplier.primary,
          borderRadius: BorderRadius.circular(14 * scale),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(11 * scale, 0, 12 * scale, 0),
          child: SizedBox(
            height: h,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 18,
                  height: 22,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      _glyphPill(0, 1.5, 4.5, 19, 2.4),
                      _glyphPill(7, 14.5, 11, 4.5, 2.4),
                      _glyphPill(7.2, 8.2, 4.3, 4.3, 1.2),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Lani Supplier',
                  style: TextStyle(
                    fontFamily: LaniUiFont.ubuntu.packageFamily,
                    fontFamilyFallback: LaniUiFont.ubuntu.fallbackFamilies(),
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: LaniOcean.onPrimary,
                    height: 1.0,
                    letterSpacing: -0.35,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Widget _glyphPill(
    double x,
    double y,
    double w,
    double h,
    double rx,
  ) {
    return Positioned(
      left: x,
      top: y,
      child: Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
          color: LaniOcean.onPrimary,
          borderRadius: BorderRadius.circular(rx),
        ),
      ),
    );
  }
}

class _RailHover extends StatefulWidget {
  const _RailHover({
    required this.child,
    required this.idleColor,
    required this.hoverColor,
    required this.borderRadius,
  });

  final Widget child;
  final Color idleColor;
  final Color hoverColor;
  final BorderRadius borderRadius;

  @override
  State<_RailHover> createState() => _RailHoverState();
}

class _RailHoverState extends State<_RailHover> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: LaniMotion.fast,
        curve: LaniMotion.easeOut,
        decoration: BoxDecoration(
          color: _hover ? widget.hoverColor : widget.idleColor,
          borderRadius: widget.borderRadius,
        ),
        child: widget.child,
      ),
    );
  }
}

class _DeskFade extends StatefulWidget {
  const _DeskFade({required this.path, required this.child});

  final String path;
  final Widget child;

  @override
  State<_DeskFade> createState() => _DeskFadeState();
}

class _DeskFadeState extends State<_DeskFade>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  )..forward();

  @override
  void didUpdateWidget(covariant _DeskFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: CurvedAnimation(parent: _controller, curve: Curves.easeOut),
      child: widget.child,
    );
  }
}
