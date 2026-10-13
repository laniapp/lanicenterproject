import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_admin/core/qa/qa_smoke_launch.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/models/platform_operator.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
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
    if (user == null) return false;
    // Staff has no ops navigation. Only active OWNERS (server door: Rand/Shankar).
    if (!user.isOwner || !user.isActive) return false;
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
          id: 'search',
          path: '/search',
          icon: FLucideIcons.search,
          labelKey: 'search',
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
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (mounted && !QaSmokeLaunch.isActive) {
        await AppUpdateGate.checkAndPrompt(context, ref, throttle: true);
      }
    });
  }

  String _label(AsyncValue<AppStrings> s, AdminNavItem item) =>
      s.tr(item.labelKey);

  String _sectionLabel(AsyncValue<AppStrings> s, String? key) {
    if (key == null) return '';
    return s.tr(key);
  }

  List<Widget> _buildGroupedList({
    required List<AdminNavItem> items,
    required int selected,
    required AsyncValue<AppStrings> strings,
    required ColorScheme? ignored,
    required dynamic colors,
    required bool desktop,
    required bool compact,
    required void Function(int i) onSelect,
  }) {
    final out = <Widget>[];
    String? lastSection;
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      final section = item.sectionKey;
      if (desktop && section != null && section != lastSection) {
        lastSection = section;
        out.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 6),
            child: Text(
              _sectionLabel(strings, section).toUpperCase(),
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: colors.mutedForeground,
              ),
            ),
          ),
        );
      }
      final sel = i == selected;
      out.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 2, left: 6, right: 6),
          child: _RailNavTile(
            selected: sel,
            desktop: desktop,
            compact: compact,
            icon: item.icon,
            label: _label(strings, item),
            muted: colors.mutedForeground,
            foreground: colors.foreground,
            onTap: () => onSelect(i),
          ),
        ),
      );
    }
    return out;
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
        ColoredBox(
          color: selected ? LaniStaff.primarySoft : Colors.transparent,
          child: LaniTgCell(
            leading: Icon(
              item.icon,
              size: 22,
              color: selected ? LaniStaff.primary : LaniOcean.muted,
            ),
            title: _label(strings, item),
            trailing: selected
                ? const Icon(
                    FLucideIcons.check,
                    size: 18,
                    color: LaniStaff.primary,
                  )
                : const SizedBox.shrink(),
            showDivider: false,
            onTap: () {
              Navigator.pop(context);
              goItem(item);
            },
          ),
        ),
      );
    }
    flushDrawerSection();

    final drawer = Drawer(
      backgroundColor: LaniOcean.canvas,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  const LaniBrandMark(
                    size: 40,
                    brand: LaniAppBrand.staff,
                    color: LaniStaff.primary,
                    radius: 10,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          strings.tr('app_name'),
                          style: const TextStyle(
                            color: LaniOcean.ink,
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                        Text(
                          strings.tr('ops_badge'),
                          style: const TextStyle(
                            color: LaniStaff.primary,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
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
                      leading: const Icon(
                        FLucideIcons.badge,
                        size: 22,
                        color: LaniOcean.muted,
                      ),
                      title: user.name,
                      subtitle: user.role,
                      trailing: const SizedBox.shrink(),
                      showDivider: true,
                    ),
                  LaniTgCell(
                    leading: const Icon(
                      FLucideIcons.logOut,
                      size: 22,
                      color: LaniOcean.danger,
                    ),
                    title: strings.tr('logout'),
                    destructive: true,
                    showDivider: false,
                    onTap: () async {
                      Navigator.pop(context);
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

      return AdminShellScope(
        openDrawer: () => _scaffoldKey.currentState?.openDrawer(),
        child: Scaffold(
          key: _scaffoldKey,
          backgroundColor: colors.background,
          drawer: drawer,
          body: FScaffold(
            childPad: false,
            footer: LaniImpellerGlassGate.useGlassChrome
                ? LaniImpellerGlassDock(
                    selectedIndex: bottomIndex(),
                    accentColor: colors.primary,
                    onSelect: (bi) {
                      LaniMotion.lightHaptic();
                      if (bi == 3) {
                        _scaffoldKey.currentState?.openDrawer();
                        return;
                      }
                      final item = tabItem(tabIds[bi]);
                      if (item != null) goItem(item);
                    },
                    tabs: [
                      LaniGlassDockTab(
                        label: _label(
                          strings,
                          tabItem('dashboard') ??
                              AdminNavItem(
                                id: 'dashboard',
                                path: '/',
                                icon: FLucideIcons.layoutDashboard,
                                labelKey: 'dashboard',
                              ),
                        ),
                        icon: FLucideIcons.layoutDashboard,
                      ),
                      LaniGlassDockTab(
                        label: strings.tr('orders'),
                        icon: FLucideIcons.receiptText,
                      ),
                      LaniGlassDockTab(
                        label: strings.tr('supporters'),
                        icon: FLucideIcons.users,
                      ),
                      LaniGlassDockTab(
                        label: strings.tr('more'),
                        icon: FLucideIcons.ellipsis,
                      ),
                    ],
                  )
                : LaniGlassDock(
                    margin: EdgeInsets.fromLTRB(
                      14,
                      0,
                      14,
                      math.max(MediaQuery.viewPaddingOf(context).bottom, 8.0) +
                          10.0,
                    ),
                    child: FBottomNavigationBar(
                      safeAreaBottom: false,
                      index: bottomIndex(),
                      onChange: (bi) {
                        LaniMotion.lightHaptic();
                        if (bi == 3) {
                          _scaffoldKey.currentState?.openDrawer();
                          return;
                        }
                        final item = tabItem(tabIds[bi]);
                        if (item != null) goItem(item);
                      },
                      children: [
                        FBottomNavigationBarItem(
                          icon: const Icon(FLucideIcons.layoutDashboard),
                          label: Text(
                            _label(
                              strings,
                              tabItem('dashboard') ??
                                  AdminNavItem(
                                    id: 'dashboard',
                                    path: '/',
                                    icon: FLucideIcons.layoutDashboard,
                                    labelKey: 'dashboard',
                                  ),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        FBottomNavigationBarItem(
                          icon: const Icon(FLucideIcons.receiptText),
                          label: Text(
                            strings.tr('orders'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        FBottomNavigationBarItem(
                          icon: const Icon(FLucideIcons.store),
                          label: Text(
                            strings.tr('supporters'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        FBottomNavigationBarItem(
                          icon: const Icon(FLucideIcons.ellipsis),
                          label: Text(
                            strings.tr('more'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
            child: LaniTabSlideSwitch(
              index: bottomIndex(),
              child: widget.child,
            ),
          ),
        ),
      );
    }

    final railWidth = desktop ? 232.0 : 72.0;
    return Scaffold(
      backgroundColor: colors.background,
      body: Row(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: LaniOcean.surface,
              // `end` faces the content pane in both LTR and RTL.
              border: BorderDirectional(
                end: BorderSide(color: LaniOcean.line),
              ),
            ),
            child: SizedBox(
              width: railWidth,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
                    child: desktop
                        ? Row(
                            children: [
                              const LaniBrandMark(
                                size: 34,
                                brand: LaniAppBrand.staff,
                                color: LaniStaff.primary,
                                radius: 10,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      strings.tr('app_name'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: colors.foreground,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13.5,
                                        letterSpacing: -0.2,
                                      ),
                                    ),
                                    Text(
                                      strings.tr('ops_badge'),
                                      style: const TextStyle(
                                        color: LaniStaff.primary,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 11,
                                        letterSpacing: 0.35,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : Column(
                            children: [
                              const LaniBrandMark(
                                size: 36,
                                brand: LaniAppBrand.staff,
                                color: LaniStaff.primary,
                                radius: 10,
                              ),
                              const SizedBox(height: 10),
                              Container(
                                width: 28,
                                height: 3,
                                decoration: BoxDecoration(
                                  color: LaniStaff.primary,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                              ),
                            ],
                          ),
                  ),
                  Expanded(
                    child: ListView(
                      children: _buildGroupedList(
                        items: items,
                        selected: idx,
                        strings: strings,
                        ignored: null,
                        colors: colors,
                        desktop: desktop,
                        compact: !desktop,
                        onSelect: (i) => goItem(items[i]),
                      ),
                    ),
                  ),
                  Divider(color: colors.border, height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                    child: Column(
                      children: [
                        if (user != null) ...[
                          Text(
                            user.name,
                            style: TextStyle(
                              color: colors.foreground,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            user.role,
                            style: TextStyle(
                              color: colors.mutedForeground,
                              fontSize: 11,
                            ),
                          ),
                        ],
                        LaniSpringTap(
                          onTap: () async {
                            LaniMotion.lightHaptic();
                            await ref.read(authProvider.notifier).logout();
                            if (context.mounted) context.go('/login');
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Icon(
                              FLucideIcons.logOut,
                              color: colors.mutedForeground,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: ColoredBox(
              color: colors.background,
              child: LaniTabSlideSwitch(
                index: idx,
                child: widget.child,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Desktop rail row with hover + selected accent (staff rose).
class _RailNavTile extends StatefulWidget {
  const _RailNavTile({
    required this.selected,
    required this.desktop,
    required this.compact,
    required this.icon,
    required this.label,
    required this.muted,
    required this.foreground,
    required this.onTap,
  });

  final bool selected;
  final bool desktop;
  final bool compact;
  final IconData icon;
  final String label;
  final Color muted;
  final Color foreground;
  final VoidCallback onTap;

  @override
  State<_RailNavTile> createState() => _RailNavTileState();
}

class _RailNavTileState extends State<_RailNavTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final sel = widget.selected;
    final bg = sel
        ? LaniStaff.primarySoft
        : (_hover ? LaniStaff.primarySoft2.withValues(alpha: 0.55) : Colors.transparent);
    final iconColor = sel ? LaniStaff.primary : widget.muted;
    final textColor = sel ? widget.foreground : widget.muted;

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(LaniSpace.radiusMd),
        clipBehavior: Clip.antiAlias,
        child: LaniTapScale(
          onTap: widget.onTap,
          child: Stack(
            children: [
              if (sel)
                PositionedDirectional(
                  start: 0,
                  top: 8,
                  bottom: 8,
                  child: Container(
                    width: 3,
                    decoration: BoxDecoration(
                      color: LaniStaff.primary,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsetsDirectional.fromSTEB(
                  widget.desktop && !widget.compact ? 14 : 8,
                  widget.desktop ? 9 : 10,
                  widget.desktop && !widget.compact ? 12 : 8,
                  widget.desktop ? 9 : 10,
                ),
                child: Row(
                  children: [
                    Icon(widget.icon, color: iconColor, size: 21),
                    if (widget.desktop && !widget.compact) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          widget.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: textColor,
                            fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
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
