import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_admin/core/optimistic.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/l10n/status_labels.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/services/platform_api.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lanicenter_admin/widgets/async_body.dart';

final supplierApplicationsProvider =
    FutureProvider.autoDispose<List<SupplierApplication>>((ref) {
  return ref.watch(platformApiProvider).listSupplierApplications();
});

class SupplierApplicationsScreen extends ConsumerStatefulWidget {
  const SupplierApplicationsScreen({super.key});

  @override
  ConsumerState<SupplierApplicationsScreen> createState() =>
      _SupplierApplicationsScreenState();
}

class _SupplierApplicationsScreenState
    extends ConsumerState<SupplierApplicationsScreen> {
  final Map<String, String> _statusOverlay = {};
  final Set<String> _removedIds = {};

  String _appStatus(SupplierApplication app) =>
      _statusOverlay[app.id] ?? app.status;

  Future<void> _setStatus(
    BuildContext context,
    SupplierApplication app,
    String status,
  ) async {
    LaniMotion.lightHaptic();
    final hadKey = _statusOverlay.containsKey(app.id);
    final previous = _statusOverlay[app.id];
    await runOptimistic(
      apply: () => setState(() => _statusOverlay[app.id] = status),
      revert: () => setState(() {
        if (hadKey) {
          _statusOverlay[app.id] = previous!;
        } else {
          _statusOverlay.remove(app.id);
        }
      }),
      sync: () async {
        await ref.read(platformApiProvider).updateSupplierApplication(
              app.id,
              status: status,
            );
        ref.invalidate(supplierApplicationsProvider);
        if (mounted) setState(() => _statusOverlay.remove(app.id));
      },
      onError: (e) {
        if (context.mounted) ApiErrors.showSnack(context, ref, e);
      },
    );
  }

  Future<void> _showDetail(
    BuildContext context,
    SupplierApplication app,
  ) async {
    final strings = ref.read(stringsProvider);
    final status = _appStatus(app);
    await showLaniSheet<void>(
      context: context,
      title: app.businessName,
      expandBody: false,
      mainAxisMaxRatio: 0.72,
      builder: (ctx) {
        final bottom = laniSheetBottomInset(ctx, breath: 8);
        return Padding(
          padding: EdgeInsets.fromLTRB(16, 4, 16, bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  children: [
                    LaniTgSection(
                      margin: EdgeInsets.zero,
                      children: [
                        LaniTgCell(
                          title: strings.tr('owner_name'),
                          subtitle: app.contactName,
                        ),
                        LaniTgCell(
                          title: strings.tr('phone'),
                          subtitle: app.phone,
                        ),
                        if ((app.email ?? '').isNotEmpty)
                          LaniTgCell(
                            title: strings.tr('owner_email'),
                            subtitle: app.email!,
                          ),
                        LaniTgCell(
                          title: strings.tr('city'),
                          subtitle: app.city?.isNotEmpty == true
                              ? app.city!
                              : '—',
                        ),
                        LaniTgCell(
                          title: strings.tr('sells'),
                          subtitle: app.categories,
                        ),
                        if ((app.message ?? '').isNotEmpty)
                          LaniTgCell(
                            title: strings.tr('supplier_app_message'),
                            subtitle: app.message!,
                          ),
                        if ((app.adminNote ?? '').isNotEmpty)
                          LaniTgCell(
                            title: strings.tr('admin_note'),
                            subtitle: app.adminNote!,
                          ),
                        LaniTgCell(
                          title: strings.tr('status'),
                          subtitle: applicationStatusLabel(strings, status),
                          showDivider: false,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  AdminPillButton(
                    label: strings.tr('status_reviewing'),
                    onPress: () {
                      Navigator.pop(ctx);
                      _setStatus(context, app, 'REVIEWING');
                    },
                  ),
                  AdminPillButton(
                    filled: true,
                    label: strings.tr('status_approved'),
                    onPress: () {
                      Navigator.pop(ctx);
                      _setStatus(context, app, 'APPROVED');
                    },
                  ),
                  AdminPillButton(
                    label: strings.tr('status_rejected'),
                    onPress: () {
                      Navigator.pop(ctx);
                      _setStatus(context, app, 'REJECTED');
                    },
                  ),
                  if (status == 'APPROVED')
                    AdminPillButton(
                      label: strings.tr('provision'),
                      onPress: () {
                        Navigator.pop(ctx);
                        _provision(context, app);
                      },
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _provision(
    BuildContext context,
    SupplierApplication app,
  ) async {
    LaniMotion.lightHaptic();
    final s = ref.read(stringsProvider).valueOrNull;
    final email = TextEditingController(text: app.email ?? '');
    final password = TextEditingController();
    final name = TextEditingController(text: app.contactName);
    final ok = await showAppFormSheetSave(
      context: context,
      title: Text(s?.tr('provision') ?? 'Provision'),
      cancelLabel: s?.tr('cancel') ?? 'Cancel',
      saveLabel: s?.tr('provision') ?? 'Provision',
      body: (ctx, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LaniTextField(
            controller: email,
            label: s?.tr('owner_email') ?? 'Owner email',
          ),
          const SizedBox(height: 8),
          LaniTextField(
            controller: password,
            obscure: true,
            label: s?.tr('owner_password') ?? 'Owner password',
          ),
          const SizedBox(height: 8),
          LaniTextField(
            controller: name,
            label: s?.tr('owner_name') ?? 'Owner name',
          ),
        ],
      ),
    );
    if (ok != true) return;

    final wasRemoved = _removedIds.contains(app.id);
    await runOptimistic(
      apply: () => setState(() => _removedIds.add(app.id)),
      revert: () => setState(() {
        if (!wasRemoved) _removedIds.remove(app.id);
      }),
      sync: () async {
        final res = await ref.read(platformApiProvider).provisionApplication(
              app.id,
              ownerEmail: email.text.trim(),
              ownerPassword: password.text,
              ownerName: name.text.trim(),
            );
        ref.invalidate(supplierApplicationsProvider);
        if (context.mounted) {
          ApiErrors.showMessage(context, s?.tr('toast_saved') ?? 'Saved');
          final orgMap = res['organization'];
          final sellerId =
              '${res['sellerId'] ?? (orgMap is Map ? orgMap['id'] : '')}';
          if (sellerId.isNotEmpty) {
            context.go('/suppliers/$sellerId');
          }
        }
      },
      onError: (e) {
        if (context.mounted) ApiErrors.showSnack(context, ref, e);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(supplierApplicationsProvider);

    return AdminPage(
      title: strings.tr('supplier_apps'),
      onRefresh: () async => ref.invalidate(supplierApplicationsProvider),
      child: AsyncBody(
        async: async,
        onRetry: () => ref.invalidate(supplierApplicationsProvider),
        builder: (apps) {
          final visible = apps.where((a) => !_removedIds.contains(a.id)).toList();
          if (visible.isEmpty) {
            return LaniEmptyBody(
              message: strings.tr('supplier_apps_empty'),
              lottie: LaniLottieAsset.document,
            );
          }
          return ListView(
            padding: const EdgeInsets.only(bottom: 16),
            children: [
              LaniTgSection(
                margin: EdgeInsets.zero,
                children: [
                  for (var i = 0; i < visible.length; i++)
                    LaniFadeRise(
                      delay: Duration(milliseconds: 28 * i.clamp(0, 14)),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          LaniTgCell(
                            title: visible[i].businessName,
                            subtitle: [
                              visible[i].contactName,
                              visible[i].phone,
                              if ((visible[i].email ?? '').isNotEmpty)
                                visible[i].email!,
                              '${strings.tr('city')}: ${visible[i].city?.isNotEmpty == true ? visible[i].city : '—'}',
                              '${strings.tr('sells')}: ${visible[i].categories}',
                              if ((visible[i].message ?? '').isNotEmpty)
                                visible[i].message!,
                              if ((visible[i].adminNote ?? '').isNotEmpty)
                                '${strings.tr('admin_note')}: ${visible[i].adminNote}',
                            ].join(' · '),
                            trailing: LaniStatusBadge(
                              label: applicationStatusLabel(
                                strings,
                                _appStatus(visible[i]),
                              ),
                              tone: orderStatusTone(_appStatus(visible[i])),
                            ),
                            showDivider: false,
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                AdminPillButton(
                                  label: strings.tr('supplier_app_view'),
                                  onPress: () => _showDetail(
                                    context,
                                    visible[i],
                                  ),
                                ),
                                AdminPillButton(
                                  label: strings.tr('status_reviewing'),
                                  onPress: () => _setStatus(
                                    context,
                                    visible[i],
                                    'REVIEWING',
                                  ),
                                ),
                                AdminPillButton(
                                  filled: true,
                                  label: strings.tr('status_approved'),
                                  onPress: () => _setStatus(
                                    context,
                                    visible[i],
                                    'APPROVED',
                                  ),
                                ),
                                AdminPillButton(
                                  label: strings.tr('status_rejected'),
                                  onPress: () => _setStatus(
                                    context,
                                    visible[i],
                                    'REJECTED',
                                  ),
                                ),
                                if (_appStatus(visible[i]) == 'APPROVED')
                                  AdminPillButton(
                                    label: strings.tr('provision'),
                                    onPress: () =>
                                        _provision(context, visible[i]),
                                  ),
                              ],
                            ),
                          ),
                          if (i < visible.length - 1)
                            const Divider(height: 1, indent: 14, color: LaniOcean.line),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
