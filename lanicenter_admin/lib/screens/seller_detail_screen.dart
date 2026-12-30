import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/l10n/status_labels.dart';
import 'package:lanicenter_admin/models/organization.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/screens/sellers_screen.dart';
import 'package:lanicenter_admin/widgets/admin_optimistic_switch.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lanicenter_admin/widgets/async_body.dart';

final orgDetailProvider =
    FutureProvider.autoDispose.family<Organization, String>((ref, id) {
  return ref.watch(platformApiProvider).getOrganization(id);
});

final orgFinanceProvider =
    FutureProvider.autoDispose.family<Map<String, dynamic>, String>((ref, id) {
  return ref.watch(platformApiProvider).organizationFinance(id);
});

final orgRiskProvider =
    FutureProvider.autoDispose.family<Map<String, dynamic>, String>((ref, id) {
  return ref.watch(platformApiProvider).organizationRisk(id);
});

final orgOpsSummaryProvider =
    FutureProvider.autoDispose.family<Map<String, dynamic>, String>((ref, id) {
  return ref.watch(platformApiProvider).organizationOpsSummary(id);
});

final orgStoreSettingsProvider =
    FutureProvider.autoDispose.family<Map<String, dynamic>, String>((ref, id) {
  return ref.watch(platformApiProvider).organizationStoreSettings(id);
});

final orgTenantAuditProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, id) {
  return ref.watch(platformApiProvider).organizationTenantAudit(id);
});

final orgCatalogProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, id) {
  return ref.watch(platformApiProvider).listProducts(sellerId: id, pageSize: 50);
});

final orgOrdersProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, id) {
  return ref.watch(platformApiProvider).listOrders(sellerId: id, pageSize: 40);
});

final orgInquiriesProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, id) {
  return ref
      .watch(platformApiProvider)
      .listInquiries(sellerId: id, pageSize: 40);
});

class SellerDetailScreen extends ConsumerStatefulWidget {
  const SellerDetailScreen({super.key, required this.orgId});

  final String orgId;

  @override
  ConsumerState<SellerDetailScreen> createState() => _SellerDetailScreenState();
}

class _SellerDetailScreenState extends ConsumerState<SellerDetailScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  Timer? _refresh;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 9, vsync: this);
    _refresh = Timer.periodic(const Duration(seconds: 45), (_) {
      if (!mounted) return;
      ref.invalidate(orgOpsSummaryProvider(widget.orgId));
    });
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _edit(Organization org) async {
    final s = ref.read(stringsProvider).valueOrNull;
    final name = TextEditingController(text: org.name);
    final phone = TextEditingController(text: org.phone);
    var biz = org.businessType;
    final ok = await showAppFormSheetSave(
      context: context,
      title: Text(s?.tr('edit_supporter') ?? 'Edit'),
      cancelLabel: s?.tr('cancel') ?? 'Cancel',
      saveLabel: s?.tr('save') ?? 'Save',
      body: (ctx, setLocal) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LaniTextField(
            controller: name,
            label: s?.tr('supporter_name'),
          ),
          const LaniFieldGap(),
          LaniTextField(
            controller: phone,
            label: s?.tr('supporter_phone'),
          ),
          const LaniFieldGap(),
          Text(
            s?.tr('business_type') ?? 'Business type',
            style: Theme.of(ctx).textTheme.labelMedium,
          ),
          const SizedBox(height: 8),
          LaniChoiceGroup(
            children: [
              for (final t in const [
                'MWFRED_SELLER',
                'JWMLA_SELLER',
                'DIVIDER',
              ])
                LaniFilterChip(
                  label: bizLabel(s, t),
                  selected: biz == t,
                  onSelected: (_) => setLocal(() => biz = t),
                ),
            ],
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(platformApiProvider).updateOrganization(
            widget.orgId,
            name: name.text.trim(),
            phone: phone.text.trim(),
            businessType: biz,
          );
      ref.invalidate(orgDetailProvider(widget.orgId));
      ref.invalidate(organizationsProvider);
      if (mounted) {
        ApiErrors.showMessage(context, s?.tr('toast_saved') ?? 'Saved');
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _editSettlement(Organization org) async {
    final s = ref.read(stringsProvider).valueOrNull;
    final feeCtrl =
        TextEditingController(text: org.platformFeePercent.toStringAsFixed(1));
    final delayCtrl =
        TextEditingController(text: '${org.settlementDelayDays}');
    final minCtrl = TextEditingController(text: '${org.payoutMinIqd}');
    final cronCtrl =
        TextEditingController(text: org.settlementScheduleCron ?? '0 2 * * *');
    var mode = org.settlementMode;
    final ok = await showAppFormSheetSave(
      context: context,
      title: Text(s?.tr('settlement') ?? 'Settlement'),
      cancelLabel: s?.tr('cancel') ?? 'Cancel',
      saveLabel: s?.tr('save') ?? 'Save',
      body: (ctx, setLocal) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LaniTextField(
            controller: feeCtrl,
            keyboardType: TextInputType.number,
            label: s?.tr('platform_fee_percent') ?? 'Platform fee %',
          ),
          const LaniFieldGap(),
          Text(
            s?.tr('settlement_mode') ?? 'Mode',
            style: Theme.of(ctx).textTheme.labelMedium,
          ),
          const SizedBox(height: 8),
          LaniChoiceGroup(
            children: [
              LaniFilterChip(
                label: s?.tr('settlement_on_delivered') ?? 'On delivered',
                selected: mode == 'ON_DELIVERED',
                onSelected: (_) => setLocal(() => mode = 'ON_DELIVERED'),
              ),
              LaniFilterChip(
                label: s?.tr('settlement_scheduled') ?? 'Scheduled',
                selected: mode == 'SCHEDULED',
                onSelected: (_) => setLocal(() => mode = 'SCHEDULED'),
              ),
              LaniFilterChip(
                label: s?.tr('settlement_both') ?? 'Both',
                selected: mode == 'BOTH',
                onSelected: (_) => setLocal(() => mode = 'BOTH'),
              ),
            ],
          ),
          const LaniFieldGap(),
          LaniTextField(
            controller: delayCtrl,
            keyboardType: TextInputType.number,
            label: s?.tr('settlement_delay_days') ?? 'Delay days',
          ),
          const LaniFieldGap(),
          LaniTextField(
            controller: cronCtrl,
            label: s?.tr('settlement_cron') ?? 'Cron (UTC)',
          ),
          const LaniFieldGap(),
          LaniTextField(
            controller: minCtrl,
            keyboardType: TextInputType.number,
            label: s?.tr('payout_min_iqd') ?? 'Min payout IQD',
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(platformApiProvider).updateOrganization(
            widget.orgId,
            platformFeePercent: double.tryParse(feeCtrl.text.trim()) ?? 8,
            settlementMode: mode,
            settlementScheduleCron: cronCtrl.text.trim(),
            settlementDelayDays: int.tryParse(delayCtrl.text.trim()) ?? 0,
            payoutMinIqd: int.tryParse(minCtrl.text.trim()) ?? 0,
          );
      ref.invalidate(orgDetailProvider(widget.orgId));
      ref.invalidate(orgFinanceProvider(widget.orgId));
      if (mounted) {
        ApiErrors.showMessage(context, s?.tr('toast_saved') ?? 'Saved');
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _createPayout(Organization org, double payable) async {
    final s = ref.read(stringsProvider).valueOrNull;
    final amountCtrl = TextEditingController(
      text: payable > 0 ? payable.round().toString() : '',
    );
    final ok = await showAppFormSheetSave(
      context: context,
      title: Text(s?.tr('create_payout') ?? 'Create payout'),
      cancelLabel: s?.tr('cancel') ?? 'Cancel',
      saveLabel: s?.tr('save') ?? 'Save',
      body: (ctx, _) => LaniTextField(
        controller: amountCtrl,
        keyboardType: TextInputType.number,
        label: s?.tr('amount_iqd') ?? 'Amount IQD',
      ),
    );
    if (ok != true) return;
    final amount = int.tryParse(amountCtrl.text.trim()) ?? 0;
    if (amount <= 0) return;
    try {
      await ref.read(platformApiProvider).createPayout(
            sellerId: widget.orgId,
            amountIqd: amount,
          );
      ref.invalidate(orgFinanceProvider(widget.orgId));
      if (mounted) {
        ApiErrors.showMessage(context, s?.tr('toast_saved') ?? 'Saved');
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _addOwner(Organization org) async {
    final s = ref.read(stringsProvider).valueOrNull;
    final email = TextEditingController();
    final password = TextEditingController();
    final name = TextEditingController(
      text: s?.tr('default_owner_name') ?? 'Owner',
    );
    var storeRole = 'OWNER';
    final ok = await showAppFormSheetSave(
      context: context,
      title: Text(s?.tr('staff_add_supporter_owner') ?? 'Add owner'),
      cancelLabel: s?.tr('cancel') ?? 'Cancel',
      saveLabel: s?.tr('create') ?? 'Create',
      body: (ctx, setLocal) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LaniTextField(
            controller: name,
            label: s?.tr('owner_name'),
          ),
          const LaniFieldGap(),
          LaniTextField(
            controller: email,
            label: s?.tr('owner_email'),
          ),
          const LaniFieldGap(),
          LaniTextField(
            controller: password,
            obscure: true,
            label: s?.tr('owner_password'),
          ),
          const SizedBox(height: 6),
          Text(s?.softMin('people_password_hint', 'Leave blank to keep the current password') ??
              'Leave blank to keep the current password'),
          const LaniFieldGap(),
          LaniChoiceGroup(
            children: [
              for (final role in const ['OWNER', 'CO_OWNER', 'STAFF'])
                LaniFilterChip(
                  label: s?.softMin(
                        role == 'OWNER'
                            ? 'store_role_owner'
                            : role == 'CO_OWNER'
                                ? 'store_role_co_owner'
                                : 'store_role_staff',
                        role == 'OWNER'
                            ? 'Owner'
                            : role == 'CO_OWNER'
                                ? 'Co-owner'
                                : 'Staff',
                      ) ??
                      role,
                  selected: storeRole == role,
                  onSelected: (_) => setLocal(() => storeRole = role),
                ),
            ],
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(platformApiProvider).addStoreOwner(
            org.id,
            email: email.text.trim(),
            password: password.text,
            storeRole: storeRole,
            name: name.text.trim().isEmpty
                ? (s?.tr('default_owner_name') ?? 'Owner')
                : name.text.trim(),
          );
      ref.invalidate(orgDetailProvider(widget.orgId));
      if (mounted) {
        ApiErrors.showMessage(
          context,
          s?.tr('toast_supporter_owner_created') ?? 'Created',
        );
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(orgDetailProvider(widget.orgId));
    final nf = NumberFormat.decimalPattern();

    return AdminPage(
      title: strings.tr('details'),
      nested: true,
      onBack: () => context.go('/suppliers'),
      child: Column(
        children: [
          TabBar(
            controller: _tabs,
            isScrollable: true,
            tabs: [
              Tab(text: strings.tr('tab_overview')),
              Tab(text: strings.tr('tab_ops_today')),
              Tab(text: strings.tr('tab_catalog')),
              Tab(text: strings.tr('tab_orders')),
              Tab(text: strings.tr('tab_inquiries')),
              Tab(text: strings.tr('tab_team')),
              Tab(text: strings.tr('tab_money')),
              Tab(text: strings.tr('tab_audit')),
              Tab(text: strings.tr('tab_settings')),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: AsyncBody(
              async: async,
              onRetry: () => ref.invalidate(orgDetailProvider(widget.orgId)),
              builder: (org) {
                return TabBarView(
                  controller: _tabs,
                  children: [
                    _OverviewTab(
                      org: org,
                      nf: nf,
                      onEdit: () => _edit(org),
                      onAddOwner: () => _addOwner(org),
                    ),
                    _OpsTodayTab(orgId: widget.orgId, nf: nf),
                    _CatalogTab(orgId: widget.orgId),
                    _OrdersTab(orgId: widget.orgId, nf: nf),
                    _InquiriesTab(orgId: widget.orgId),
                    _TeamTab(org: org, onAddOwner: () => _addOwner(org)),
                    _MoneyTab(
                      org: org,
                      nf: nf,
                      onEditSettlement: () => _editSettlement(org),
                      onCreatePayout: (payable) => _createPayout(org, payable),
                    ),
                    _AuditTab(orgId: widget.orgId),
                    _SettingsTab(orgId: widget.orgId),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _OverviewTab extends ConsumerWidget {
  const _OverviewTab({
    required this.org,
    required this.nf,
    required this.onEdit,
    required this.onAddOwner,
  });

  final Organization org;
  final NumberFormat nf;
  final VoidCallback onEdit;
  final VoidCallback onAddOwner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final s = strings.valueOrNull;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        LaniPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      org.name,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                  AdminPillButton(
                    label: strings.tr('edit_supporter'),
                    onPress: onEdit,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (org.publicId.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    children: [
                      SelectableText(
                        org.publicId,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.4,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 12),
                      AdminPillButton(
                        label: strings.softMin('copy_id', 'کۆپی'),
                        onPress: () async {
                          await Clipboard.setData(ClipboardData(text: org.publicId));
                          if (!context.mounted) return;
                          ApiErrors.showMessage(context, strings.tr('copied'));
                        },
                      ),
                    ],
                  ),
                ),
              LaniTgSection(
                margin: EdgeInsets.zero,
                children: [
                  LaniTgCell(
                    title: strings.tr('business_type'),
                    subtitle: bizLabel(s, org.businessType),
                  ),
                  LaniTgCell(
                    title: strings.tr('phone'),
                    subtitle: org.phone,
                  ),
                  LaniTgCell(
                    title: strings.tr('status'),
                    subtitle: org.isActive
                        ? strings.tr('status_active')
                        : strings.tr('status_suspended'),
                  ),
                  if (org.suspendedReason != null &&
                      org.suspendedReason!.isNotEmpty)
                    LaniTgCell(
                      title: strings.tr('suspend_reason'),
                      subtitle: knownStoredReason(
                        strings,
                        org.suspendedReason!,
                      ),
                    ),
                  LaniTgCell(
                    title: strings.tr('tab_team'),
                    subtitle: strings.tr('staff_count', {'n': '${org.users}'}),
                  ),
                  LaniTgCell(
                    title: strings.tr('tab_catalog'),
                    subtitle:
                        strings.tr('products_count', {'n': '${org.products}'}),
                  ),
                  LaniTgCell(
                    title: strings.tr('orders'),
                    subtitle:
                        strings.tr('orders_count', {'n': '${org.orders}'}),
                    showDivider: false,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              AdminOptimisticSwitch(
                title: strings.tr('verified'),
                value: org.verified,
                onSync: (v) => ref
                    .read(platformApiProvider)
                    .setSupplierFlags(org.id, verified: v),
                onSynced: () => ref.invalidate(orgDetailProvider(org.id)),
                onError: (e) {
                  if (context.mounted) ApiErrors.showSnack(context, ref, e);
                },
              ),
              AdminOptimisticSwitch(
                title: strings.tr('top_rated'),
                value: org.topRated,
                onSync: (v) => ref
                    .read(platformApiProvider)
                    .setSupplierFlags(org.id, topRated: v),
                onSynced: () => ref.invalidate(orgDetailProvider(org.id)),
                onError: (e) {
                  if (context.mounted) ApiErrors.showSnack(context, ref, e);
                },
              ),
              AdminOptimisticSwitch(
                title: strings.tr('pos_access'),
                value: org.posEnabled,
                onSync: (v) => ref
                    .read(platformApiProvider)
                    .setSupplierFlags(org.id, posEnabled: v),
                onSynced: () => ref.invalidate(orgDetailProvider(org.id)),
                onError: (e) {
                  if (context.mounted) ApiErrors.showSnack(context, ref, e);
                },
              ),
              const SizedBox(height: 12),
              Text(
                strings.tr('risk'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              Consumer(
                builder: (context, ref, _) {
                  final riskAsync = ref.watch(orgRiskProvider(org.id));
                  return riskAsync.when(
                    data: (r) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Wrap(
                      spacing: 8,
                      runSpacing: 10,
                      children: [
                        LaniStatusBadge(
                          label: strings.tr('orders_chip', {
                            'count': '${r['ordersTotal'] ?? 0}',
                          }),
                          tone: LaniTone.info,
                        ),
                        LaniStatusBadge(
                          label: strings.tr('risk_cancel_return', {
                            'count': '${r['cancelledOrReturned'] ?? 0}',
                          }),
                          tone: LaniTone.warning,
                        ),
                        LaniStatusBadge(
                          label: strings.tr('risk_cancel_rate', {
                            'rate': ((r['cancelRate'] as num?)?.toDouble() ?? 0)
                                .toStringAsFixed(2),
                          }),
                        ),
                        LaniStatusBadge(
                          label: strings.tr('risk_rating', {
                            'avg': '${r['ratingAvg'] ?? '—'}',
                            'count': '${r['ratingCount'] ?? 0}',
                          }),
                          tone: LaniTone.success,
                        ),
                      ],
                    ),
                    ),
                    loading: () => const Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: FCircularProgress(),
                ),
              ),
                    error: (e, _) => Text(
                      ApiErrors.message(e, strings.valueOrNull),
                      style: const TextStyle(height: 1.35),
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  AdminPillButton(
                    label: strings.tr('staff_add_supporter_owner'),
                    onPress: onAddOwner,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _OpsTodayTab extends ConsumerWidget {
  const _OpsTodayTab({required this.orgId, required this.nf});

  final String orgId;
  final NumberFormat nf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(orgOpsSummaryProvider(orgId));
    return async.when(
      loading: () => const LaniRowSkeleton(),
      error: (e, _) => Center(
        child: Text(ApiErrors.message(e, strings.valueOrNull)),
      ),
      data: (sum) {
        final tiles = <(String, String)>[
          (strings.tr('ops_orders_today'), '${sum['ordersToday'] ?? 0}'),
          (
            strings.tr('ops_gmv_today'),
            nf.format(((sum['gmvTodayIqd'] as num?) ?? 0).round())
          ),
          (strings.tr('ops_open_orders'), '${sum['openActionOrders'] ?? 0}'),
          (strings.tr('ops_low_stock'), '${sum['lowStockSkus'] ?? 0}'),
          (strings.tr('ops_open_inquiries'), '${sum['openInquiries'] ?? 0}'),
          (strings.tr('ops_held'), '${sum['heldSettlements'] ?? 0}'),
          (strings.tr('ops_releasable'), '${sum['releasableSettlements'] ?? 0}'),
          (strings.tr('ops_staff_active'), '${sum['staffActive'] ?? 0}'),
        ];
        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            if (sum['lastOrderAt'] != null)
              Text(
                '${strings.tr('last_order_at')}: ${sum['lastOrderAt']}',
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final t in tiles)
                  SizedBox(
                    width: 180,
                    child: LaniPanel(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t.$1,
                            style: Theme.of(context).textTheme.labelMedium,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            t.$2,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              strings.tr('orders_queue_summary', {
                'pending': '${sum['pending'] ?? 0}',
                'processing': '${sum['processing'] ?? 0}',
                'dispatched': '${sum['dispatched'] ?? 0}',
                'awaiting': '${sum['awaitingPayment'] ?? 0}',
              }),
            ),
          ],
        );
      },
    );
  }
}

class _CatalogTab extends ConsumerWidget {
  const _CatalogTab({required this.orgId});

  final String orgId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(orgCatalogProvider(orgId));
    return async.when(
      loading: () => const LaniRowSkeleton(),
      error: (e, _) => Center(
        child: Text(ApiErrors.message(e, strings.valueOrNull)),
      ),
      data: (items) {
        if (items.isEmpty) {
          return Center(child: Text(strings.tr('empty')));
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            LaniTgSection(
              margin: EdgeInsets.zero,
              children: [
                for (var i = 0; i < items.length; i++)
                  Builder(
                    builder: (context) {
                      final p = items[i];
                      final available = p['isAvailable'] != false;
                      return LaniTgCell(
                        title: '${p['nameEn'] ?? p['nameCkb'] ?? p['id']}',
                        subtitle:
                            '${p['brand'] ?? ''} · ${available ? strings.tr('status_active') : strings.tr('status_off')}',
                        trailing: LaniSpringTap(
                          onTap: () async {
                            LaniMotion.lightHaptic();
                            try {
                              await ref.read(platformApiProvider).hideProduct(
                                    '${p['id']}',
                                    hide: available,
                                  );
                              ref.invalidate(orgCatalogProvider(orgId));
                            } catch (e) {
                              if (context.mounted) {
                                ApiErrors.showSnack(context, ref, e);
                              }
                            }
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            child: Text(
                              available
                                  ? strings.tr('hide_product')
                                  : strings.tr('unhide_product'),
                              style: const TextStyle(
                                color: LaniStaff.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        showDivider: i < items.length - 1,
                      );
                    },
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _OrdersTab extends ConsumerWidget {
  const _OrdersTab({required this.orgId, required this.nf});

  final String orgId;
  final NumberFormat nf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(orgOrdersProvider(orgId));
    return async.when(
      loading: () => const LaniRowSkeleton(),
      error: (e, _) => Center(
        child: Text(ApiErrors.message(e, strings.valueOrNull)),
      ),
      data: (items) {
        if (items.isEmpty) {
          return Center(child: Text(strings.tr('empty')));
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            LaniTgSection(
              margin: EdgeInsets.zero,
              children: [
                for (var i = 0; i < items.length; i++)
                  LaniTgCell(
                    title: '${items[i]['customerName'] ?? items[i]['id']}',
                    subtitle:
                        '${orderStatusLabel(strings, '${items[i]['status'] ?? ''}')} · ${items[i]['phone'] ?? ''}',
                    trailing: Text(
                      nf.format(((items[i]['totalIqd'] as num?) ?? 0).round()),
                    ),
                    showDivider: i < items.length - 1,
                    onTap: () {
                      LaniMotion.lightHaptic();
                      context.go('/orders/${items[i]['id']}');
                    },
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _InquiriesTab extends ConsumerWidget {
  const _InquiriesTab({required this.orgId});

  final String orgId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(orgInquiriesProvider(orgId));
    return async.when(
      loading: () => const LaniRowSkeleton(),
      error: (e, _) => Center(
        child: Text(ApiErrors.message(e, strings.valueOrNull)),
      ),
      data: (items) {
        if (items.isEmpty) {
          return Center(child: Text(strings.tr('empty')));
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            LaniTgSection(
              margin: EdgeInsets.zero,
              children: [
                for (var i = 0; i < items.length; i++)
                  LaniTgCell(
                    title:
                        '${inquiryStatusLabel(strings, '${items[i]['status'] ?? ''}')} · ${items[i]['city'] ?? ''}',
                    subtitle: '${items[i]['message'] ?? ''}',
                    trailing: Text('${items[i]['createdAt'] ?? ''}'),
                    showDivider: i < items.length - 1,
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _TeamTab extends ConsumerWidget {
  const _TeamTab({required this.org, required this.onAddOwner});

  final Organization org;
  final VoidCallback onAddOwner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AdminPillButton(
            label: strings.tr('staff_add_supporter_owner'),
            onPress: onAddOwner,
          ),
        ),
        const SizedBox(height: 12),
        if (org.staff.isEmpty)
          Text(strings.tr('empty'))
        else
          LaniTgSection(
            margin: EdgeInsets.zero,
            children: [
              for (var i = 0; i < org.staff.length; i++)
                LaniTgCell(
                  title: org.staff[i].name,
                  subtitle:
                      '${org.staff[i].email} · ${accountRoleLabel(strings, org.staff[i].role, store: true)}',
                  trailing: Text(
                    org.staff[i].isActive
                        ? strings.tr('status_active')
                        : strings.tr('status_off'),
                  ),
                  showDivider: i < org.staff.length - 1,
                ),
            ],
          ),
      ],
    );
  }
}

class _MoneyTab extends ConsumerWidget {
  const _MoneyTab({
    required this.org,
    required this.nf,
    required this.onEditSettlement,
    required this.onCreatePayout,
  });

  final Organization org;
  final NumberFormat nf;
  final VoidCallback onEditSettlement;
  final void Function(double payable) onCreatePayout;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                strings.tr('settlement'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            AdminPillButton(
              label: strings.tr('edit_supporter'),
              onPress: onEditSettlement,
            ),
          ],
        ),
        const SizedBox(height: 8),
        LaniTgSection(
          children: [
            LaniTgCell(
              title: strings.tr('fee_split', {
                'fee': org.platformFeePercent.toStringAsFixed(1),
                'supplier': (100 - org.platformFeePercent).toStringAsFixed(1),
              }),
              subtitle: strings.tr('settlement_brief', {
                'mode': org.settlementMode == 'SCHEDULED'
                    ? strings.tr('settlement_scheduled')
                    : strings.tr('settlement_on_delivered'),
                'days': '${org.settlementDelayDays}',
                'min': nf.format(org.payoutMinIqd),
              }),
              trailing: const SizedBox.shrink(),
              showDivider: false,
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          strings.tr('tab_money'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Consumer(
          builder: (context, ref, _) {
            final finAsync = ref.watch(orgFinanceProvider(org.id));
            return finAsync.when(
              data: (data) {
                final f = OrgFinance.fromJson(
                  Map<String, dynamic>.from(data['finance'] as Map? ?? {}),
                );
                final settlements = (data['settlements'] as List? ?? [])
                    .whereType<Map>()
                    .map((e) => Map<String, dynamic>.from(e))
                    .toList();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        LaniStatusBadge(
                          label: strings.tr('finance_held_summary', {
                            'amount': nf.format(f.heldNetIqd.round()),
                            'count': '${f.heldCount}',
                          }),
                          tone: LaniTone.warning,
                        ),
                        LaniStatusBadge(
                          label: strings.tr('org_finance_released', {
                            'amount': nf.format(f.releasedNetIqd.round()),
                          }),
                          tone: LaniTone.success,
                        ),
                        LaniStatusBadge(
                          label: strings.tr('org_finance_fee_revenue', {
                            'amount': nf.format(f.feeRevenueIqd.round()),
                          }),
                        ),
                        LaniStatusBadge(
                          label: strings.tr('org_finance_payable', {
                            'amount': nf.format(f.sellerPayableIqd.round()),
                          }),
                          tone: LaniTone.primary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: LaniPrimaryButton(
                        expand: false,
                        onPress: f.sellerPayableIqd > 0
                            ? () => onCreatePayout(f.sellerPayableIqd)
                            : null,
                        label: strings.tr('create_payout'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    LaniTgSection(
                      margin: EdgeInsets.zero,
                      children: [
                        for (var i = 0; i < settlements.take(15).length; i++)
                          Builder(
                            builder: (context) {
                              final row = settlements[i];
                              return LaniTgCell(
                                title:
                                    '${settlementStatusLabel(strings, '${row['status'] ?? ''}')} · ${row['orderId']}',
                                subtitle: strings.tr('settlement_amounts', {
                                  'gross': '${row['grossIqd']}',
                                  'fee': '${row['feeIqd']}',
                                  'net': '${row['netSellerIqd']}',
                                }),
                                trailing: row['status'] == 'HELD' ||
                                        row['status'] == 'RELEASABLE'
                                    ? LaniSpringTap(
                                        onTap: () async {
                                          LaniMotion.lightHaptic();
                                          try {
                                            await ref
                                                .read(platformApiProvider)
                                                .releaseSettlement(
                                                  '${row['id']}',
                                                );
                                            ref.invalidate(
                                              orgFinanceProvider(org.id),
                                            );
                                          } catch (e) {
                                            if (context.mounted) {
                                              ApiErrors.showSnack(
                                                context,
                                                ref,
                                                e,
                                              );
                                            }
                                          }
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          child: Text(
                                            strings.tr('release'),
                                            style: const TextStyle(
                                              color: LaniStaff.primary,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      )
                                    : null,
                                showDivider: i < settlements.take(15).length - 1,
                              );
                            },
                          ),
                      ],
                    ),
                  ],
                );
              },
              loading: () => const Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: FCircularProgress(),
                ),
              ),
              error: (e, _) => Text(ApiErrors.message(e, strings.valueOrNull)),
            );
          },
        ),
      ],
    );
  }
}

class _AuditTab extends ConsumerWidget {
  const _AuditTab({required this.orgId});

  final String orgId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(orgTenantAuditProvider(orgId));
    return async.when(
      loading: () => const LaniRowSkeleton(),
      error: (e, _) => Center(
        child: Text(ApiErrors.message(e, strings.valueOrNull)),
      ),
      data: (items) {
        if (items.isEmpty) {
          return Center(child: Text(strings.tr('tenant_audit_empty')));
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            LaniTgSection(
              margin: EdgeInsets.zero,
              children: [
                for (var i = 0; i < items.length; i++)
                  LaniTgCell(
                    title: auditActionLabel(strings, '${items[i]['action']}'),
                    subtitle:
                        '${items[i]['staffName'] ?? items[i]['staffEmail'] ?? ''} · ${items[i]['ipAddress'] ?? ''}',
                    trailing: Text('${items[i]['timestamp'] ?? ''}'),
                    showDivider: i < items.length - 1,
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

Future<void> _editStoreSettings(
  BuildContext context,
  WidgetRef ref,
  String orgId,
  Map<String, dynamic> settings,
  Map<String, dynamic> data,
) async {
  final s = ref.read(stringsProvider).valueOrNull;
  final name = TextEditingController(text: '${settings['companyName'] ?? data['name'] ?? ''}');
  final phone = TextEditingController(text: '${settings['sysSupportPhone'] ?? data['phone'] ?? ''}');
  final logo = TextEditingController(text: '${settings['companyLogo'] ?? ''}');
  var verified = '${settings['publicVerified'] ?? ''}'.toLowerCase() == 'true';
  final ok = await showAppFormSheetSave(
    context: context,
    title: Text(s?.tr('edit_supporter') ?? 'Edit'),
    cancelLabel: s?.tr('cancel') ?? 'Cancel',
    saveLabel: s?.tr('save') ?? 'Save',
    body: (ctx, setLocal) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LaniTextField(controller: name, label: s?.tr('supporter_name')),
        const LaniFieldGap(),
        LaniTextField(controller: phone, label: s?.tr('supporter_phone')),
        const LaniFieldGap(),
        LaniTextField(controller: logo, label: s?.tr('logo')),
        const LaniFieldGap(),
        LaniFilterChip(
          label: s?.softMin('people_verified_store', 'Verified store') ?? 'Verified store',
          selected: verified,
          onSelected: (_) => setLocal(() => verified = !verified),
        ),
      ],
    ),
  );
  if (ok != true) return;
  try {
    await ref.read(platformApiProvider).updateStoreSettings(
          orgId,
          settings: {
            'companyName': name.text.trim(),
            'sysSupportPhone': phone.text.trim(),
            if (logo.text.trim().isNotEmpty) 'companyLogo': logo.text.trim(),
            'publicVerified': verified ? 'true' : 'false',
          },
          verified: verified,
        );
    ref.invalidate(orgStoreSettingsProvider(orgId));
    ref.invalidate(orgDetailProvider(orgId));
    if (context.mounted) {
      ApiErrors.showMessage(context, s?.tr('toast_saved') ?? 'Saved');
    }
  } catch (e) {
    if (context.mounted) ApiErrors.showSnack(context, ref, e);
  }
}

class _SettingsTab extends ConsumerWidget {
  const _SettingsTab({required this.orgId});

  final String orgId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(orgStoreSettingsProvider(orgId));
    return async.when(
      loading: () => const LaniRowSkeleton(),
      error: (e, _) => Center(
        child: Text(ApiErrors.message(e, strings.valueOrNull)),
      ),
      data: (data) {
        final settings =
            Map<String, dynamic>.from(data['settings'] as Map? ?? {});
        final paused =
            '${settings['sysStorePaused'] ?? ''}'.toLowerCase() == 'true';
        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            LaniTgSection(
              header: paused
                  ? strings.tr('store_paused')
                  : strings.tr('store_live'),
              children: [
                LaniTgCell(
                  title: strings.tr('supporter_name'),
                  subtitle:
                      '${settings['companyName'] ?? data['name'] ?? ''}',
                  trailing: const SizedBox.shrink(),
                ),
                LaniTgCell(
                  title: strings.tr('supporter_phone'),
                  subtitle:
                      '${settings['sysSupportPhone'] ?? data['phone'] ?? ''}',
                  trailing: const SizedBox.shrink(),
                ),
                LaniTgCell(
                  title: strings.tr('whatsapp'),
                  subtitle: '${settings['sysSupportWhatsapp'] ?? '—'}',
                  trailing: const SizedBox.shrink(),
                ),
                LaniTgCell(
                  title: strings.tr('logo'),
                  subtitle: '${settings['companyLogo'] ?? '—'}',
                  trailing: const SizedBox.shrink(),
                  showDivider: false,
                ),
              ],
            ),
            const SizedBox(height: 16),
            LaniPrimaryButton(
              label: strings.tr('edit_supporter'),
              onPress: () => _editStoreSettings(context, ref, orgId, settings, data),
            ),
            const SizedBox(height: 16),
            Text(strings.tr('managed_in_supplier_app')),
          ],
        );
      },
    );
  }
}
