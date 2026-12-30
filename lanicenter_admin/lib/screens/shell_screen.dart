import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_admin/core/qa/qa_smoke_launch.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/models/platform_operator.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/services/push_bootstrap.dart';
import 'package:lanicenter_admin/widgets/admin_ease_drawer.dart';
import 'package:lanicenter_admin/widgets/admin_hover.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lanicenter_admin/widgets/app_update_gate.dart';

/// Platform ops destinations with section grouping + optional permission keys.
class AdminNavItem {
  const AdminNavItem({
    required this.id,
    required this.path,
    required this.icon,
    required this.labelKey,
    this.sectionKey,
    this.anyPermission,
    this.ownerOnly = false,
  });

  final String id;
  final String path;
  final IconData icon;
  final String labelKey;
  final String? sectionKey;

  /// If non-null, user needs OWNER or any of these permission strings.
  final List<String>? anyPermission;
  final bool ownerOnly;

  bool visibleFor(PlatformOperator? user) {
    if (user == null || !user.isActive) return false;
    return true;
  }
}

class AdminNav {
  AdminNav._();

  static const overview = 'nav_section_overview';
  static const marketplace = 'nav_section_marketplace';
  static const money = 'nav_section_money';
  static const catalog = 'nav_section_catalog';
  static const security = 'nav_section_security';
  static const system = 'nav_section_system';

  static List<AdminNavItem> all(AsyncValue<AppStrings> s) => [
        AdminNavItem(
          id: 'dashboard',
          path: '/',
          icon: FLucideIcons.layoutDashboard,
          labelKey: 'dashboard',
          sectionKey: overview,
        ),
        AdminNavItem(
          id: 'suppliers',
          path: '/suppliers',
          icon: FLucideIcons.store,
          labelKey: 'supporters',
          sectionKey: marketplace,
        ),
        AdminNavItem(
          id: 'orders',
          path: '/orders',
          icon: FLucideIcons.receiptText,
          labelKey: 'orders',
          sectionKey: marketplace,
          anyPermission: const ['orders.read', 'orders.write'],
        ),
        AdminNavItem(
          id: 'buyers',
          path: '/buyers',
          icon: FLucideIcons.users,
          labelKey: 'buyers',
          sectionKey: marketplace,
        ),
        AdminNavItem(
          id: 'supplier_apps',
          path: '/supplier-applications',
          icon: FLucideIcons.handshake,
          labelKey: 'supplier_apps',
          sectionKey: marketplace,
        ),
        AdminNavItem(
          id: 'kyc_review',
          path: '/kyc-review',
          icon: FLucideIcons.idCard,
          labelKey: 'kyc_review_title',
          sectionKey: marketplace,
          anyPermission: const ['kyc.review'],
        ),
        AdminNavItem(
          id: 'search',
          path: '/search',
          icon: FLucideIcons.search,
          labelKey: 'search',
          sectionKey: marketplace,
        ),
        AdminNavItem(
          id: 'people',
          path: '/people',
          icon: FLucideIcons.idCard,
          labelKey: 'people_desk',
          sectionKey: marketplace,
        ),
        AdminNavItem(
          id: 'finance',
          path: '/finance',
          icon: FLucideIcons.wallet,
          labelKey: 'finance',
          sectionKey: money,
          anyPermission: const ['money.read', 'money.write'],
        ),
        AdminNavItem(
          id: 'bank',
          path: '/bank',
          icon: FLucideIcons.landmark,
          labelKey: 'bank_title',
          sectionKey: money,
          anyPermission: const ['money.read', 'money.write'],
        ),
        AdminNavItem(
          id: 'monetization',
          path: '/monetization',
          icon: FLucideIcons.badgeDollarSign,
          labelKey: 'monetization',
          sectionKey: money,
          anyPermission: const ['money.write'],
        ),
        AdminNavItem(
          id: 'categories',
          path: '/categories',
          icon: FLucideIcons.layers,
          labelKey: 'categories',
          sectionKey: catalog,
          anyPermission: const ['catalog.read', 'catalog.write'],
        ),
        AdminNavItem(
          id: 'moderation',
          path: '/moderation',
          icon: FLucideIcons.package,
          labelKey: 'moderation',
          sectionKey: catalog,
          anyPermission: const ['catalog.write'],
        ),
        AdminNavItem(
          id: 'dropship',
          path: '/dropship',
          icon: FLucideIcons.truck,
          labelKey: 'dropship',
          sectionKey: catalog,
          anyPermission: const ['catalog.write'],
        ),
        AdminNavItem(
          id: 'security',
          path: '/security',
          icon: FLucideIcons.shield,
          labelKey: 'security',
          sectionKey: security,
          ownerOnly: true,
        ),
        AdminNavItem(
          id: 'audit_logs',
          path: '/audit-logs',
          icon: FLucideIcons.history,
          labelKey: 'audit_logs',
          sectionKey: security,
          ownerOnly: true,
        ),
        AdminNavItem(
          id: 'services',
          path: '/services',
          icon: FLucideIcons.wrench,
          labelKey: 'services',
          sectionKey: system,
        ),
        AdminNavItem(
          id: 'owners',
          path: '/owners',
          icon: FLucideIcons.shieldCheck,
          labelKey: 'owners',
          sectionKey: security,
          ownerOnly: true,
        ),
        AdminNavItem(
          id: 'support_desk',
          path: '/support-desk',
          icon: FLucideIcons.headset,
          labelKey: 'support_desk_links',
          sectionKey: system,
          ownerOnly: true,
        ),
        AdminNavItem(
          id: 'install_links',
          path: '/install-links',
          icon: FLucideIcons.download,
          labelKey: 'install_links',
          sectionKey: system,
          ownerOnly: true,
        ),
        AdminNavItem(
          id: 'inquiries',
          path: '/inquiries',
          icon: FLucideIcons.messageCircleQuestion,
          labelKey: 'inquiries',
          sectionKey: system,
        ),
        AdminNavItem(
          id: 'settings',
          path: '/settings',
          icon: FLucideIcons.settings,
          labelKey: 'settings',
          sectionKey: system,
          ownerOnly: true,
        ),
        AdminNavItem(
          id: 'health',
          path: '/health',
          icon: FLucideIcons.heartPulse,
          labelKey: 'health',
          sectionKey: system,
          ownerOnly: true,
        ),
        AdminNavItem(
          id: 'account',
          path: '/account',
          icon: FLucideIcons.user,
          labelKey: 'account',
          sectionKey: system,
        ),
      ];

  static List<AdminNavItem> visible(
    AsyncValue<AppStrings> s,
    PlatformOperator? user,
  ) =>
      all(s).where((e) => e.visibleFor(user)).toList();

  static int indexOfPath(List<AdminNavItem> items, String location) {
    for (var i = 0; i < items.length; i++) {
      final p = items[i].path;
      if (p == '/') {
        if (location == '/' || location.isEmpty) return i;
        continue;
      }
      if (location.startsWith(p)) return i;
    }
    // Suppliers aliases
    if (location.startsWith('/supporters') || location.startsWith('/sellers')) {
      final i = items.indexWhere((e) => e.id == 'suppliers');
      if (i >= 0) return i;
    }
    return 0;
  }

  /// Phone bottom: Dashboard · Orders · Suppliers · More
  static List<String> get phoneTabIds =>
      const ['dashboard', 'orders', 'suppliers'];
}

class ShellScreen extends ConsumerStatefulWidget {
  const ShellScreen({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends ConsumerState<ShellScreen> {
  bool _navOpen = false;

  void _openNav() => setState(() => _navOpen = true);

  void _closeNav() => setState(() => _navOpen = false);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (!mounted) return;
      await _syncPush();
      if (mounted && !QaSmokeLaunch.isActive) {
        await AppUpdateGate.checkAndPrompt(context, ref, throttle: true);
      }
    });
  }

  Future<void> _syncPush() async {
    final auth = ref.read(authProvider);
    if (auth.status != AuthStatus.authenticated) return;
    await PushBootstrap.instance.syncToken(
      api: ref.read(apiClientProvider),
      lang: ref.read(localeProvider).code,
    );
  }

  String _label(AsyncValue<AppStrings> s, AdminNavItem item) =>
      s.tr(item.labelKey);

  String _sectionLabel(AsyncValue<AppStrings> s, String? key) {
    if (key == null) return '';
    return s.tr(key);
  }

  Widget _phoneDock({
    required AsyncValue<AppStrings> strings,
    required int index,
    required ValueChanged<int> onSelect,
    required String dashboardLabel,
  }) {
    const navLabelStyle = TextStyle(fontSize: 11, fontWeight: FontWeight.w600);
    final tabs = <({IconData icon, String label})>[
      (icon: FLucideIcons.layoutDashboard, label: dashboardLabel),
      (icon: FLucideIcons.receiptText, label: strings.tr('orders')),
      (icon: FLucideIcons.store, label: strings.tr('supporters')),
      (icon: FLucideIcons.ellipsis, label: strings.tr('more')),
    ];
    if (LaniImpellerGlassGate.useGlassChrome) {
      return LaniImpellerGlassDock(
        selectedIndex: index,
        accentColor: LaniStaff.primary,
        onSelect: onSelect,
        tabs: [
          for (final tab in tabs)
            LaniGlassDockTab(label: tab.label, icon: tab.icon),
        ],
      );
    }
    return LaniGlassDock(
      margin: EdgeInsets.fromLTRB(
        14,
        0,
        14,
        math.max(MediaQuery.viewPaddingOf(context).bottom, 8.0) + 10.0,
      ),
      child: FBottomNavigationBar(
        safeAreaBottom: false,
        index: index,
        onChange: onSelect,
        children: [
          for (final tab in tabs)
            FBottomNavigationBarItem(
              icon: Icon(tab.icon),
              label: Text(
                tab.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: navLabelStyle,
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final user = ref.watch(authProvider).user;
    final location = GoRouterState.of(context).uri.toString();
    final width = MediaQuery.sizeOf(context).width;
    final phone = LaniBreakpoints.isPhone(width);
    final desktop = LaniBreakpoints.isDesktop(width);
    final items = AdminNav.visible(strings, user);
    final idx = AdminNav.indexOfPath(items, location);
    final colors = context.theme.colors;

    void goItem(AdminNavItem item) {
      LaniMotion.lightHaptic();
      context.go(item.path);
    }

    final drawerSections = <Widget>[];
    String? drawerSection;
    var sectionChildren = <Widget>[];
    void flushDrawerSection() {
      if (sectionChildren.isEmpty) return;
      drawerSections.add(
        LaniTgSection(
          header: drawerSection == null
              ? null
              : _sectionLabel(strings, drawerSection),
          margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          children: List<Widget>.from(sectionChildren),
        ),
      );
      sectionChildren = <Widget>[];
    }

    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      if (item.sectionKey != drawerSection) {
        flushDrawerSection();
        drawerSection = item.sectionKey;
      }
      final selected = i == idx;
      sectionChildren.add(
        _DrawerNavRow(
          key: ValueKey(item.id),
          selected: selected,
          muted: colors.mutedForeground,
          icon: item.icon,
          title: _label(strings, item),
          onTap: () {
            _closeNav();
            goItem(item);
          },
        ),
      );
    }
    flushDrawerSection();

    final Color navColor = colors.background;
    final navWidth = math.min(
      304.0,
      math.max(220.0, MediaQuery.sizeOf(context).width - 56),
    );
    final navPanel = SafeArea(
      child: ColoredBox(
        color: navColor,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: _OpsWordmark(strings: strings, showLabel: true),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 12),
                children: drawerSections,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: LaniTgSection(
                margin: EdgeInsets.zero,
                children: [
                  if (user != null)
                    LaniTgCell(
                      leading: Icon(
                        FLucideIcons.badge,
                        size: 22,
                        color: colors.mutedForeground,
                      ),
                      title: user.name,
                      subtitle: user.role,
                      trailing: const SizedBox.shrink(),
                      showDivider: true,
                    ),
                  LaniTgCell(
                    leading: Icon(
                      FLucideIcons.logOut,
                      size: 22,
                      color: colors.destructive,
                    ),
                    title: strings.tr('logout'),
                    destructive: true,
                    showDivider: false,
                    onTap: () async {
                      _closeNav();
                      await ref.read(authProvider.notifier).logout();
                      if (context.mounted) context.go('/login');
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    if (phone) {
      return _phoneShell(
        strings: strings,
        items: items,
        idx: idx,
        colors: colors,
        navPanel: navPanel,
        navColor: navColor,
        navWidth: navWidth,
        goItem: goItem,
      );
    }
    return _desktopShell(
      strings: strings,
      user: user,
      location: location,
      items: items,
      idx: idx,
      colors: colors,
      desktop: desktop,
      goItem: goItem,
    );
  }

  Widget _phoneShell({
    required AsyncValue<AppStrings> strings,
    required List<AdminNavItem> items,
    required int idx,
    required dynamic colors,
    required Widget navPanel,
    required Color navColor,
    required double navWidth,
    required void Function(AdminNavItem item) goItem,
  }) {
    final tabIds = AdminNav.phoneTabIds;
      int bottomIndex() {
        if (idx >= 0 && idx < items.length) {
          final id = items[idx].id;
          final ti = tabIds.indexOf(id);
          if (ti >= 0) return ti;
        }
        return 3; // More
      }

      AdminNavItem? tabItem(String id) {
        for (final e in items) {
          if (e.id == id) return e;
        }
        return null;
      }

      return PopScope(
        canPop: !_navOpen,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _navOpen) _closeNav();
        },
        child: AdminShellScope(
          openDrawer: _openNav,
          child: Scaffold(
            backgroundColor: colors.background,
            body: Stack(
              fit: StackFit.expand,
              children: [
                FScaffold(
                  childPad: false,
                  footer: _phoneDock(
                    strings: strings,
                    index: bottomIndex(),
                    onSelect: (bi) {
                      LaniMotion.lightHaptic();
                      if (bi == 3) {
                        _openNav();
                        return;
                      }
                      final item = tabItem(tabIds[bi]);
                      if (item != null) goItem(item);
                    },
                    dashboardLabel: _label(
                      strings,
                      tabItem('dashboard') ??
                          const AdminNavItem(
                            id: 'dashboard',
                            path: '/',
                            icon: FLucideIcons.layoutDashboard,
                            labelKey: 'dashboard',
                          ),
                    ),
                  ),
                  child: LaniTabSlideSwitch(
                    index: bottomIndex(),
                    child: widget.child,
                  ),
                ),
                AdminEaseDrawer(
                  open: _navOpen,
                  onClose: _closeNav,
                  panelWidth: navWidth,
                  background: navColor,
                  child: navPanel,
                ),
              ],
            ),
          ),
        ),
      );
  }

  Widget _desktopShell({
    required AsyncValue<AppStrings> strings,
    required PlatformOperator? user,
    required String location,
    required List<AdminNavItem> items,
    required int idx,
    required dynamic colors,
    required bool desktop,
    required void Function(AdminNavItem item) goItem,
  }) {
    final path = Uri.tryParse(location)?.path ?? location;
    final railWidth = desktop ? 248.0 : 72.0;
    return Scaffold(
      backgroundColor: LaniColors.canvas,
      body: Row(
        children: [
          AnimatedContainer(
            duration: LaniMotion.fast,
            curve: LaniMotion.easeOut,
            width: railWidth,
            color: Colors.white,
            child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(16, desktop ? 20 : 16, 16, 8),
                    child: _OpsWordmark(
                      strings: strings,
                      showLabel: desktop,
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      children: [
                        for (var i = 0; i < items.length; i++) ...[
                          if (desktop &&
                              items[i].sectionKey != null &&
                              (i == 0 ||
                                  items[i].sectionKey !=
                                      items[i - 1].sectionKey))
                            Padding(
                              padding: const EdgeInsetsDirectional.fromSTEB(
                                12,
                                14,
                                12,
                                4,
                              ),
                              child: Text(
                                _sectionLabel(strings, items[i].sectionKey),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: colors.mutedForeground,
                                ),
                              ),
                            ),
                          _SideItem(
                            key: ValueKey(items[i].id),
                            selected: i == idx,
                            showLabel: desktop,
                            icon: items[i].icon,
                            label: _label(strings, items[i]),
                            muted: colors.mutedForeground,
                            onTap: () => goItem(items[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Divider(color: colors.border, height: 1),
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 8, 12),
                    child: Row(
                      children: [
                        if (desktop && user != null)
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  user.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: colors.foreground,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  user.role == 'OWNER'
                                      ? strings.tr('role_owner')
                                      : strings.tr('role_staff'),
                                  style: TextStyle(
                                    color: colors.mutedForeground,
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
                            await ref.read(authProvider.notifier).logout();
                            if (!mounted) return;
                            context.go('/login');
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Icon(
                              FLucideIcons.logOut,
                              color: colors.mutedForeground,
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
          Expanded(
            child: ColoredBox(
              color: LaniColors.canvas,
              child: _DeskFade(
                path: path,
                child: widget.child,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OpsWordmark extends StatelessWidget {
  const _OpsWordmark({required this.strings, required this.showLabel});

  final AsyncValue<AppStrings> strings;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    // Same chip lockup as buyer profile — staff rose + white L + Latin brand type.
    if (!showLabel) {
      return const LaniBrandMark(
        size: 36,
        brand: LaniAppBrand.staff,
        color: LaniStaff.primary,
        radius: 12,
      );
    }
    return const LaniBrandWordmark(
      height: 32,
      maxWidth: 148,
      brand: LaniAppBrand.staff,
      color: LaniStaff.primary,
    );
  }
}

class _SideItem extends StatelessWidget {
  const _SideItem({
    super.key,
    required this.selected,
    required this.showLabel,
    required this.icon,
    required this.label,
    required this.muted,
    required this.onTap,
  });

  final bool selected;
  final bool showLabel;
  final IconData icon;
  final String label;
  final Color muted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: AdminHover(
        borderRadius: BorderRadius.circular(12),
        idleColor: selected ? LaniStaff.primarySoft : Colors.transparent,
        hoverColor: selected
            ? LaniStaff.primarySoft
            : LaniStaff.primarySoft.withValues(alpha: 0.55),
        child: LaniSpringTap(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: showLabel ? 12 : 0,
              vertical: 10,
            ),
            child: Row(
              mainAxisAlignment: showLabel
                  ? MainAxisAlignment.start
                  : MainAxisAlignment.center,
              children: [
                _AdminNavIcon(
                  icon: icon,
                  selected: selected,
                  muted: muted,
                  size: 20,
                ),
                if (showLabel) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: _AdminNavLabel(
                      label: label,
                      selected: selected,
                      muted: muted,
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

class _AdminNavIcon extends StatelessWidget {
  const _AdminNavIcon({
    required this.icon,
    required this.selected,
    required this.muted,
    this.size = 22,
  });

  final IconData icon;
  final bool selected;
  final Color muted;
  final double size;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<Color?>(
      duration: LaniMotion.fast,
      curve: LaniMotion.easeOut,
      tween: ColorTween(
        end: selected ? LaniStaff.primary : muted,
      ),
      builder: (context, color, _) =>
          Icon(icon, size: size, color: color ?? muted),
    );
  }
}

class _AdminNavLabel extends StatelessWidget {
  const _AdminNavLabel({
    required this.label,
    required this.selected,
    required this.muted,
    this.fontSize = 14,
  });

  final String label;
  final bool selected;
  final Color muted;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return AnimatedDefaultTextStyle(
      duration: LaniMotion.fast,
      curve: LaniMotion.easeOut,
      style: TextStyle(
        color: selected ? LaniStaff.primary : muted,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        fontSize: fontSize,
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _DrawerNavRow extends StatelessWidget {
  const _DrawerNavRow({
    super.key,
    required this.selected,
    required this.muted,
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final bool selected;
  final Color muted;
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: LaniMotion.fast,
      curve: LaniMotion.easeOut,
      decoration: BoxDecoration(
        color: selected ? LaniStaff.primarySoft : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
      ),
      child: LaniSpringTap(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: LaniTgFeel.cellMinHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                _AdminNavIcon(icon: icon, selected: selected, muted: muted),
                const SizedBox(width: 10),
                Expanded(
                  child: _AdminNavLabel(
                    label: title,
                    selected: selected,
                    muted: muted,
                    fontSize: 15,
                  ),
                ),
                AnimatedSwitcher(
                  duration: LaniMotion.fast,
                  switchInCurve: LaniMotion.easeOut,
                  switchOutCurve: LaniMotion.easeOut,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: Tween<double>(begin: 0.88, end: 1).animate(animation),
                      child: child,
                    ),
                  ),
                  child: selected
                      ? const Icon(
                          key: ValueKey('check'),
                          FLucideIcons.check,
                          size: 18,
                          color: LaniStaff.primary,
                        )
                      : const SizedBox(
                          key: ValueKey('empty'),
                          width: 18,
                          height: 18,
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Fades the current page in. Does not keep the previous page, so go_router
/// global keys stay unique.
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
    duration: LaniMotion.fast,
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
    final curve = LaniMotion.reduced(context)
        ? Curves.linear
        : LaniMotion.easeOut;
    return FadeTransition(
      opacity: CurvedAnimation(parent: _controller, curve: curve),
      child: widget.child,
    );
  }
}
