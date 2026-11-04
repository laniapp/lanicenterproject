import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/models/organization.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/widgets/admin_desk_table.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lanicenter_admin/widgets/async_body.dart';

class OrgListQuery {
  const OrgListQuery({
    this.q = '',
    this.businessType,
    this.isActive,
    this.verifiedOnly = false,
  });

  final String q;
  final String? businessType;
  final bool? isActive;
  final bool verifiedOnly;

  @override
  bool operator ==(Object other) =>
      other is OrgListQuery &&
      other.q == q &&
      other.businessType == businessType &&
      other.isActive == isActive &&
      other.verifiedOnly == verifiedOnly;

  @override
  int get hashCode => Object.hash(q, businessType, isActive, verifiedOnly);
}

final organizationsProvider =
    FutureProvider.autoDispose.family<List<Organization>, OrgListQuery>(
        (ref, query) async {
  final list = await ref.watch(platformApiProvider).listOrganizations(
        q: query.q.isEmpty ? null : query.q,
        businessType: query.businessType,
        isActive: query.isActive,
        pageSize: 100,
      );
  if (!query.verifiedOnly) return list;
  return list.where((o) => o.verified).toList();
});

String bizLabel(AppStrings? s, String type) {
  return switch (type) {
    'JWMLA_SELLER' => s?.tr('biz_type_jwmla') ?? type,
    'MWFRED_SELLER' => s?.tr('biz_type_mwfred') ?? type,
    'DIVIDER' => s?.tr('biz_type_divider') ?? type,
    _ => type,
  };
}

class SellersScreen extends ConsumerStatefulWidget {
  const SellersScreen({super.key});

  @override
  ConsumerState<SellersScreen> createState() => _SellersScreenState();
}

class _SellersScreenState extends ConsumerState<SellersScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _ownerEmail = TextEditingController();
  final _ownerPassword = TextEditingController();
  final _ownerName = TextEditingController();
  final _search = TextEditingController();
  String _bizType = 'JWMLA_SELLER';
  bool _creating = false;
  String? _filterType;
  bool? _filterActive;
  bool _verifiedOnly = false;
  Timer? _debounce;
  OrgListQuery _query = const OrgListQuery();

  @override
  void dispose() {
    _debounce?.cancel();
    _name.dispose();
    _phone.dispose();
    _ownerEmail.dispose();
    _ownerPassword.dispose();
    _ownerName.dispose();
    _search.dispose();
    super.dispose();
  }

  void _applySearch(String raw) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      setState(() {
        _query = OrgListQuery(
          q: raw.trim(),
          businessType: _filterType,
          isActive: _filterActive,
          verifiedOnly: _verifiedOnly,
        );
      });
    });
  }

  void _setFilters({String? type, bool? active, bool? verified}) {
    setState(() {
      if (type != null) _filterType = type.isEmpty ? null : type;
      if (active != null) {
        _filterActive = active;
      }
      if (verified != null) _verifiedOnly = verified;
      _query = OrgListQuery(
        q: _search.text.trim(),
        businessType: _filterType,
        isActive: _filterActive,
        verifiedOnly: _verifiedOnly,
      );
    });
  }

  Future<void> _openCreateSheet() async {
    final s = ref.read(stringsProvider).valueOrNull;
    final name = TextEditingController(text: _name.text);
    final phone = TextEditingController(text: _phone.text);
    final ownerEmail = TextEditingController(text: _ownerEmail.text);
    final ownerPassword = TextEditingController(text: _ownerPassword.text);
    final ownerName = TextEditingController(text: _ownerName.text);
    var bizType = _bizType;
    try {
      final ok = await showAppFormSheetSave(
        context: context,
        title: Text(s?.tr('create_supporter') ?? 'Create seller'),
        cancelLabel: s?.tr('cancel') ?? 'Cancel',
        saveLabel: s?.tr('create') ?? 'Create',
        body: (ctx, setLocal) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LaniTextField(
              controller: name,
              label: s?.tr('supporter_name') ?? 'Name',
            ),
            const SizedBox(height: 10),
            LaniTextField(
              controller: phone,
              label: s?.tr('supporter_phone') ?? 'Phone',
            ),
            const SizedBox(height: 10),
            Text(
              s?.tr('business_type') ?? 'Business type',
              style: Theme.of(ctx).textTheme.labelMedium,
            ),
            const SizedBox(height: 8),
            LaniChoiceGroup(
              children: [
                for (final type in const [
                  'MWFRED_SELLER',
                  'JWMLA_SELLER',
                  'DIVIDER',
                ])
                  LaniFilterChip(
                    label: bizLabel(s, type),
                    selected: bizType == type,
                    onSelected: (_) => setLocal(() => bizType = type),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            LaniTextField(
              controller: ownerEmail,
              label: s?.tr('owner_email') ?? 'Owner email',
            ),
            const SizedBox(height: 10),
            LaniTextField(
              controller: ownerPassword,
              obscure: true,
              label: s?.tr('owner_password') ?? 'Owner password',
            ),
            const SizedBox(height: 10),
            LaniTextField(
              controller: ownerName,
              label: s?.tr('owner_name') ?? 'Owner name',
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      if (name.text.trim().isEmpty) {
        ApiErrors.showMessage(context, s?.tr('validation_name') ?? 'Name');
        return;
      }
      setState(() => _creating = true);
      await ref.read(platformApiProvider).createOrganization(
            name: name.text.trim(),
            phone: phone.text.trim().isEmpty ? null : phone.text.trim(),
            businessType: bizType,
            ownerEmail:
                ownerEmail.text.trim().isEmpty ? null : ownerEmail.text.trim(),
            ownerPassword:
                ownerPassword.text.isEmpty ? null : ownerPassword.text,
            ownerName:
                ownerName.text.trim().isEmpty ? null : ownerName.text.trim(),
          );
      _name.clear();
      _phone.clear();
      _ownerEmail.clear();
      _ownerPassword.clear();
      _ownerName.clear();
      setState(() => _bizType = 'JWMLA_SELLER');
      ref.invalidate(organizationsProvider);
      if (mounted) {
        ApiErrors.showMessage(
          context,
          s?.tr('toast_supporter_created') ?? 'OK',
        );
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      name.dispose();
      phone.dispose();
      ownerEmail.dispose();
      ownerPassword.dispose();
      ownerName.dispose();
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _toggleActive(Organization org) async {
    final s = ref.read(stringsProvider).valueOrNull;
    final next = !org.isActive;
    String? reason;
    if (!next) {
      final ctrl = TextEditingController();
      reason = await showAppFormSheetValue(
        context: context,
        title: Text(s?.tr('suspend_reason') ?? 'Reason'),
        cancelLabel: s?.tr('cancel') ?? 'Cancel',
        saveLabel: s?.tr('staff_btn_suspend') ?? 'Suspend',
        value: () => ctrl.text.trim(),
        body: (ctx, _) => LaniTextField(
          controller: ctrl,
          label: s?.tr('suspend_reason') ?? 'Reason',
        ),
      );
      if (reason == null) return;
      if (reason.isEmpty) {
        if (!mounted) return;
        ApiErrors.showMessage(
          context,
          s?.tr('err_suspend_reason_required') ?? 'Reason required',
        );
        return;
      }
    }
    try {
      await ref.read(platformApiProvider).setOrganizationActive(
            org.id,
            isActive: next,
            reason: reason,
          );
      ref.invalidate(organizationsProvider);
      if (mounted) {
        ApiErrors.showMessage(
          context,
          next
              ? (s?.tr('toast_supporter_activated') ?? 'Activated')
              : (s?.tr('toast_supporter_suspended') ?? 'Suspended'),
        );
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(organizationsProvider(_query));
    final s = strings.valueOrNull;

    return AdminPage(
      title: strings.tr('supporters'),
      onRefresh: () async => ref.invalidate(organizationsProvider(_query)),
      actions: [
        AdminHeaderAction(
          icon: const Icon(FLucideIcons.plus),
          tooltip: strings.tr('create_supporter'),
          onPress: _creating ? null : _openCreateSheet,
        ),
      ],
      child: AsyncBody(
        async: async,
        onRetry: () => ref.invalidate(organizationsProvider(_query)),
        builder: (list) {
          final jwmla =
              list.where((o) => o.businessType == 'JWMLA_SELLER').toList();
          final mwfred =
              list.where((o) => o.businessType == 'MWFRED_SELLER').toList();
          final divider =
              list.where((o) => o.businessType == 'DIVIDER').toList();
          final other = list
              .where((o) => ![
                    'JWMLA_SELLER',
                    'MWFRED_SELLER',
                    'DIVIDER',
                  ].contains(o.businessType))
              .toList();

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              LaniSearchField(
                controller: _search,
                hint: strings.tr('search_hint'),
                onChanged: _applySearch,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  LaniFilterChip(
                    label: strings.tr('filter_all'),
                    selected: _filterType == null &&
                        _filterActive == null &&
                        !_verifiedOnly,
                    onSelected: (_) {
                      LaniMotion.lightHaptic();
                      setState(() {
                        _filterType = null;
                        _filterActive = null;
                        _verifiedOnly = false;
                        _query = OrgListQuery(q: _search.text.trim());
                      });
                    },
                  ),
                  LaniFilterChip(
                    label: bizLabel(s, 'JWMLA_SELLER'),
                    selected: _filterType == 'JWMLA_SELLER',
                    onSelected: (v) {
                      LaniMotion.lightHaptic();
                      _setFilters(type: v ? 'JWMLA_SELLER' : '');
                    },
                  ),
                  LaniFilterChip(
                    label: bizLabel(s, 'MWFRED_SELLER'),
                    selected: _filterType == 'MWFRED_SELLER',
                    onSelected: (v) {
                      LaniMotion.lightHaptic();
                      _setFilters(type: v ? 'MWFRED_SELLER' : '');
                    },
                  ),
                  LaniFilterChip(
                    label: bizLabel(s, 'DIVIDER'),
                    selected: _filterType == 'DIVIDER',
                    onSelected: (v) {
                      LaniMotion.lightHaptic();
                      _setFilters(type: v ? 'DIVIDER' : '');
                    },
                  ),
                  LaniFilterChip(
                    label: strings.tr('status_active'),
                    selected: _filterActive == true,
                    onSelected: (v) {
                      LaniMotion.lightHaptic();
                      setState(() {
                        _filterActive = v ? true : null;
                        _query = OrgListQuery(
                          q: _search.text.trim(),
                          businessType: _filterType,
                          isActive: _filterActive,
                          verifiedOnly: _verifiedOnly,
                        );
                      });
                    },
                  ),
                  LaniFilterChip(
                    label: strings.tr('status_suspended'),
                    selected: _filterActive == false,
                    onSelected: (v) {
                      LaniMotion.lightHaptic();
                      setState(() {
                        _filterActive = v ? false : null;
                        _query = OrgListQuery(
                          q: _search.text.trim(),
                          businessType: _filterType,
                          isActive: _filterActive,
                          verifiedOnly: _verifiedOnly,
                        );
                      });
                    },
                  ),
                  LaniFilterChip(
                    label: strings.tr('filter_verified'),
                    selected: _verifiedOnly,
                    onSelected: (v) {
                      LaniMotion.lightHaptic();
                      _setFilters(verified: v);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (list.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(
                    child: Text(strings.tr('staff_no_supporters')),
                  ),
                )
              else if (adminIsDesktop(context))
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final group in [
                      (strings.tr('staff_section_jwmla'), jwmla),
                      (strings.tr('staff_section_mwfred'), mwfred),
                      (strings.tr('biz_type_divider'), divider),
                      (strings.tr('staff_section_other'), other),
                    ])
                      if (group.$2.isNotEmpty) ...[
                        Text(
                          group.$1,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 8),
                        AdminDeskTable(
                          columns: [
                            AdminDeskColumn(strings.tr('supporters'), flex: 2),
                            AdminDeskColumn(strings.tr('phone')),
                            AdminDeskColumn(strings.tr('business_type')),
                            AdminDeskColumn(strings.tr('orders'), numeric: true),
                            AdminDeskColumn(strings.tr('status')),
                          ],
                          rows: [
                            for (final org in group.$2)
                              AdminDeskRowData(
                                onTap: () => context.go('/suppliers/${org.id}'),
                                cells: [
                                  adminDeskText(org.name, strong: true),
                                  adminDeskText(org.phone, numeric: true),
                                  adminDeskText(bizLabel(s, org.businessType)),
                                  adminDeskText('${org.orders}', numeric: true),
                                  LaniStatusBadge(
                                    label: org.isActive
                                        ? strings.tr('status_active')
                                        : strings.tr('status_suspended'),
                                    tone: org.isActive
                                        ? LaniTone.success
                                        : LaniTone.danger,
                                  ),
                                ],
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                      ],
                  ],
                )
              else
                Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (jwmla.isNotEmpty)
                        LaniTgSection(
                          header: strings.tr('staff_section_jwmla'),
                          children: [
                            for (var i = 0; i < jwmla.length; i++)
                              _orgCell(
                                jwmla[i],
                                index: i,
                                showDivider: i < jwmla.length - 1,
                              ),
                          ],
                        ),
                      if (mwfred.isNotEmpty)
                        LaniTgSection(
                          header: strings.tr('staff_section_mwfred'),
                          children: [
                            for (var i = 0; i < mwfred.length; i++)
                              _orgCell(
                                mwfred[i],
                                index: i,
                                showDivider: i < mwfred.length - 1,
                              ),
                          ],
                        ),
                      if (divider.isNotEmpty)
                        LaniTgSection(
                          header: strings.tr('biz_type_divider'),
                          children: [
                            for (var i = 0; i < divider.length; i++)
                              _orgCell(
                                divider[i],
                                index: i,
                                showDivider: i < divider.length - 1,
                              ),
                          ],
                        ),
                      if (other.isNotEmpty)
                        LaniTgSection(
                          header: strings.tr('staff_section_other'),
                          children: [
                            for (var i = 0; i < other.length; i++)
                              _orgCell(
                                other[i],
                                index: i,
                                showDivider: i < other.length - 1,
                              ),
                          ],
                        ),
                    ],
                  ),
            ],
          );
        },
      ),
    );
  }

  Widget _orgCell(
    Organization org, {
    required int index,
    required bool showDivider,
  }) {
    final strings = ref.watch(stringsProvider);
    final s = strings.valueOrNull;
    final meta =
        '${bizLabel(s, org.businessType)} · ${org.phone} · '
        '${strings.tr('staff_count', {'n': '${org.users}'})} · '
        '${strings.tr('products_count', {'n': '${org.products}'})} · '
        '${strings.tr('orders_count', {'n': '${org.orders}'})}'
        '${org.suspendedReason != null && org.suspendedReason!.isNotEmpty ? ' · ${org.suspendedReason}' : ''}';
    return LaniFadeRise(
      key: ValueKey('admin-org-${org.id}'),
      delay: Duration(milliseconds: 28 * index.clamp(0, 14)),
      child: LaniTgCell(
      title: org.name,
      subtitle: meta,
      showDivider: showDivider,
      onTap: () => context.go('/suppliers/${org.id}'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (org.verified)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: LaniStatusBadge(
                label: strings.tr('verified'),
                tone: LaniTone.info,
              ),
            ),
          if (org.topRated)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: LaniStatusBadge(
                label: strings.tr('top_rated'),
                tone: LaniTone.primary,
              ),
            ),
          LaniStatusBadge(
            label: org.isActive
                ? strings.tr('status_active')
                : strings.tr('status_suspended'),
            tone: org.isActive ? LaniTone.success : LaniTone.danger,
          ),
          LaniBarIcon(
            tooltip: org.isActive
                ? strings.tr('staff_btn_suspend')
                : strings.tr('staff_btn_activate'),
            icon: org.isActive
                ? FLucideIcons.ban
                : FLucideIcons.circleCheck,
            color: org.isActive ? LaniOcean.danger : LaniOcean.success,
            padding: const EdgeInsets.all(4),
            onTap: () => _toggleActive(org),
          ),
        ],
      ),
    ),
    );
  }
}
