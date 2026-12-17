import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_supplier/core/constants/api_constants.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/theme/layout.dart';
import 'package:lanicenter_supplier/core/utils/network_image_headers.dart';
import 'package:lanicenter_supplier/core/utils/role_labels.dart';
import 'package:lanicenter_supplier/features/counter/counter_role.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_providers.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/providers/live_alarm_provider.dart';
import 'package:lanicenter_supplier/widgets/brand_logo.dart';
import 'package:lanicenter_supplier/widgets/seller_top_bar.dart';

/// More tab — Telegram-feel supplier kit menu ([LaniTgCell] / [LaniTgSection]).
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  static String? _resolveMediaUrl(String? url) {
    final raw = (url ?? '').trim();
    if (raw.isEmpty) return null;
    if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;
    if (raw.startsWith('/')) return '${ApiConstants.baseUrl}$raw';
    return raw;
  }

  Widget _profileAvatar(String? avatarUrl) {
    final resolved = _resolveMediaUrl(avatarUrl);
    const size = 40.0;
    Widget fallback() => const GuestAvatar(size: size);
    if (resolved == null) return fallback();
    return ClipOval(
      child: CachedNetworkImage(
        imageUrl: resolved,
        httpHeaders: networkImageHeadersFor(resolved),
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorWidget: (_, _, _) => fallback(),
      ),
    );
  }

  static Widget _icon(IconData icon, {Color? color}) => Icon(
        icon,
        size: 22,
        color: color ?? LaniColors.primary,
      );

  static List<Widget> _withLastNoDivider(List<Widget> cells) {
    if (cells.isEmpty) return cells;
    final out = <Widget>[];
    for (var i = 0; i < cells.length; i++) {
      final c = cells[i];
      if (c is! LaniTgCell) {
        out.add(c);
        continue;
      }
      out.add(
        LaniTgCell(
          leading: c.leading,
          title: c.title,
          subtitle: c.subtitle,
          trailing: c.trailing,
          onTap: c.onTap,
          destructive: c.destructive,
          showDivider: i < cells.length - 1,
        ),
      );
    }
    return out;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final user = ref.watch(authProvider).user;
    final phoneVerified = user?.phoneVerified == true;
    final isAdmin = user?.canAdmin == true;
    final canStaff =
        isAdmin || (user?.hasPermission('admins.read') ?? false);
    final canRoles =
        isAdmin || (user?.hasPermission('roles.read') ?? false);
    final canSettings =
        isAdmin || (user?.hasPermission('settings.read') ?? false);
    final canReports =
        isAdmin || (user?.hasPermission('reports.read') ?? false);
    final canEarnings =
        isAdmin || (user?.hasPermission('accounting.read') ?? false);
    final canCoupons =
        isAdmin || (user?.hasPermission('coupons.write') ?? false);
    final canInquiries = user?.hasPermission('orders.read') ?? true;
    final name = (user?.name ?? '').trim();
    final email = (user?.email ?? '').trim();
    final role = (user?.role ?? '').trim();
    final kycSnap = ref.watch(sellerKycProvider).asData?.value;
    final kycApproved = kycSnap?.isApproved == true;
    final kycSubtitle = kycApproved
        ? strings.tr('kyc_verified_badge')
        : switch (kycSnap?.verificationStatus) {
            'PENDING_REVIEW' => strings.tr('kyc_status_pending'),
            'REJECTED' => strings.tr('kyc_status_rejected'),
            'SUSPENDED' => strings.tr('kyc_status_suspended'),
            _ => strings.tr('kyc_status_title'),
          };

    final counterRole = counterRoleOf(user);
    final workspace = _withLastNoDivider([
      if (counterCanSell(counterRole))
        LaniTgCell(
          leading: _icon(FLucideIcons.store, color: LaniColors.primary),
          title: strings.tr('counter_title'),
          subtitle: strings.tr('counter_open_body'),
          onTap: () => context.push('/counter'),
        ),
      if (counterRole == CounterRole.owner || counterRole == CounterRole.shelf)
        LaniTgCell(
          leading: _icon(FLucideIcons.clipboardList, color: LaniColors.primary),
          title: strings.tr('counter_shelf'),
          subtitle: strings.tr('counter_shelf_body'),
          onTap: () => context.push('/counter/shelf'),
        ),
      if (counterCanSell(counterRole))
        LaniTgCell(
          leading: _icon(FLucideIcons.listOrdered, color: LaniColors.primary),
          title: strings.tr('counter_online'),
          subtitle: strings.tr('counter_online_body'),
          onTap: () => context.push('/counter/online'),
        ),
      if (counterRole == CounterRole.driver || counterRole == CounterRole.owner)
        LaniTgCell(
          leading: _icon(FLucideIcons.truck, color: LaniColors.primary),
          title: strings.tr('counter_driver'),
          subtitle: strings.tr('counter_driver_body'),
          onTap: () => context.push('/counter/driver'),
        ),
      if (counterRole != CounterRole.driver && canStaff)
        LaniTgCell(
          leading: _icon(FLucideIcons.users),
          title: strings.tr('nav_staff'),
          onTap: () => context.push('/staff'),
        ),
      if (counterRole != CounterRole.driver && canRoles)
        LaniTgCell(
          leading: _icon(FLucideIcons.badgeCheck),
          title: strings.tr('nav_roles'),
          onTap: () => context.push('/roles'),
        ),
      if (counterRole != CounterRole.driver && canSettings)
        LaniTgCell(
          leading: _icon(FLucideIcons.settings),
          title: strings.tr('nav_settings'),
          subtitle: strings.tr('store_logo_hint'),
          onTap: () => context.push('/settings'),
        ),
      if (counterRole != CounterRole.driver)
      LaniTgCell(
        leading: _icon(FLucideIcons.bug),
        title: strings.tr('report_bug_title'),
        subtitle: strings.tr('report_bug_settings_sub'),
        onTap: () => context.push('/report-bug'),
      ),
      if (counterRole != CounterRole.driver)
      LaniTgCell(
        leading: _icon(
          FLucideIcons.idCard,
          color: kycApproved ? LaniColors.success : null,
        ),
        title: strings.tr('kyc_title'),
        subtitle: kycSubtitle,
        trailing: kycApproved
            ? LaniStatusBadge(
                label: strings.tr('kyc_verified_badge'),
                tone: LaniTone.success,
              )
            : null,
        onTap: () {
          final st = kycSnap?.verificationStatus;
          final openFix = st == 'REJECTED' ||
              (st == 'DRAFT' && (kycSnap?.hasFixIssues ?? false));
          context.push(openFix ? '/kyc?fix=1' : '/kyc');
        },
      ),
    ]);

    final advanced = counterRole == CounterRole.driver
        ? <Widget>[]
        : _withLastNoDivider([
      if (canReports)
        LaniTgCell(
          leading: _icon(FLucideIcons.chartColumn),
          title: strings.tr('reports'),
          onTap: () => context.push('/reports'),
        ),
      if (canEarnings)
        LaniTgCell(
          leading: _icon(FLucideIcons.wallet),
          title: strings.tr('earnings'),
          onTap: () => context.push('/earnings'),
        ),
      if (canCoupons)
        LaniTgCell(
          leading: _icon(FLucideIcons.ticketPercent),
          title: strings.tr('coupons'),
          onTap: () => context.push('/coupons'),
        ),
      LaniTgCell(
        leading: _icon(FLucideIcons.star),
        title: strings.tr('reviews'),
        onTap: () => context.push('/reviews'),
      ),
      if (canInquiries)
        LaniTgCell(
          leading: _icon(FLucideIcons.mail),
          title: strings.tr('inquiries'),
          subtitle: strings.tr('inquiries_hint'),
          onTap: () => context.push('/inquiries'),
        ),
      if (canSettings)
        LaniTgCell(
          leading: _icon(FLucideIcons.history),
          title: strings.tr('audit_logs'),
          onTap: () => context.push('/audit-logs'),
        ),
    ]);

    return FScaffold(
      header: SellerTopBar(title: strings.tr('more')),
      childPad: false,
      child: ListView(
        padding: LaniLayout.listPadding(hasFab: false),
        children: [
          LaniFadeRise(
            child: LaniTgSection(
              margin: EdgeInsets.zero,
              children: [
                LaniTgCell(
                  leading: _profileAvatar(user?.avatarUrl),
                  title: name.isEmpty ? '—' : name,
                  subtitle: [
                    if (email.isNotEmpty) email,
                    if (role.isNotEmpty) formatSystemRoleLabel(strings, role),
                    if (phoneVerified) strings.tr('phone_verified'),
                  ].join('\n'),
                  onTap: () {
                    LaniMotion.lightHaptic();
                    context.push('/account');
                  },
                  showDivider: false,
                ),
              ],
            ),
          ),
          if (workspace.isNotEmpty)
            LaniFadeRise(
              delay: const Duration(milliseconds: 50),
              child: LaniTgSection(
                header: strings.tr('section_workspace'),
                margin: const EdgeInsets.only(top: 16),
                children: workspace,
              ),
            ),
          if (advanced.isNotEmpty)
            LaniFadeRise(
              delay: const Duration(milliseconds: 100),
              child: LaniTgSection(
                header: strings.tr('section_advanced'),
                margin: const EdgeInsets.only(top: 16),
                children: advanced,
              ),
            ),
          LaniFadeRise(
            delay: const Duration(milliseconds: 150),
            child: LaniTgSection(
              margin: const EdgeInsets.only(top: 12),
              children: [
                LaniTgCell(
                  leading: _icon(FLucideIcons.logOut, color: LaniColors.danger),
                  title: strings.tr('logout'),
                  destructive: true,
                  showDivider: false,
                  trailing: const SizedBox.shrink(),
                  onTap: () async {
                    LaniMotion.mediumHaptic();
                    await ref.read(liveAlarmProvider).stop();
                    await ref.read(authProvider.notifier).logout();
                    if (context.mounted) context.go('/login');
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
