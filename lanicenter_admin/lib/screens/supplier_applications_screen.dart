import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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

class SupplierApplicationsScreen extends ConsumerWidget {
  const SupplierApplicationsScreen({super.key});

  Future<void> _setStatus(
    BuildContext context,
    WidgetRef ref,
    SupplierApplication app,
    String status,
  ) async {
    LaniMotion.lightHaptic();
    try {
      await ref.read(platformApiProvider).updateSupplierApplication(
            app.id,
            status: status,
          );
      ref.invalidate(supplierApplicationsProvider);
    } catch (e) {
      if (context.mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _showDetail(
    BuildContext context,
    WidgetRef ref,
    SupplierApplication app,
  ) async {
    final strings = ref.read(stringsProvider);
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
                          subtitle: applicationStatusLabel(
                            strings,
                            app.status,
                          ),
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
                      _setStatus(context, ref, app, 'REVIEWING');
                    },
                  ),
                  AdminPillButton(
                    filled: true,
                    label: strings.tr('status_approved'),
                    onPress: () {
                      Navigator.pop(ctx);
                      _setStatus(context, ref, app, 'APPROVED');
                    },
                  ),
                  AdminPillButton(
                    label: strings.tr('status_rejected'),
                    onPress: () {
                      Navigator.pop(ctx);
                      _setStatus(context, ref, app, 'REJECTED');
                    },
                  ),
                  if (app.status == 'APPROVED')
                    AdminPillButton(
                      label: strings.tr('provision'),
                      onPress: () {
                        Navigator.pop(ctx);
                        _provision(context, ref, app);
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
    WidgetRef ref,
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
    try {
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
    } catch (e) {
      if (context.mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(supplierApplicationsProvider);

    return AdminPage(
      title: strings.tr('supplier_apps'),
      onRefresh: () async => ref.invalidate(supplierApplicationsProvider),
      child: AsyncBody(
        async: async,
        onRetry: () => ref.invalidate(supplierApplicationsProvider),
        builder: (apps) {
          if (apps.isEmpty) {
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
                  for (var i = 0; i < apps.length; i++)
                    LaniFadeRise(
                      delay: Duration(milliseconds: 28 * i.clamp(0, 14)),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          LaniTgCell(
                            title: apps[i].businessName,
                            subtitle: [
                              apps[i].contactName,
                              apps[i].phone,
                              if ((apps[i].email ?? '').isNotEmpty)
                                apps[i].email!,
                              '${strings.tr('city')}: ${apps[i].city?.isNotEmpty == true ? apps[i].city : '—'}',
                              '${strings.tr('sells')}: ${apps[i].categories}',
                              if ((apps[i].message ?? '').isNotEmpty)
                                apps[i].message!,
                              if ((apps[i].adminNote ?? '').isNotEmpty)
                                '${strings.tr('admin_note')}: ${apps[i].adminNote}',
                            ].join(' · '),
                            trailing: LaniStatusBadge(
                              label: applicationStatusLabel(
                                strings,
                                apps[i].status,
                              ),
                              tone: orderStatusTone(apps[i].status),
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
                                    ref,
                                    apps[i],
                                  ),
                                ),
                                AdminPillButton(
                                  label: strings.tr('status_reviewing'),
                                  onPress: () => _setStatus(
                                    context,
                                    ref,
                                    apps[i],
                                    'REVIEWING',
                                  ),
                                ),
                                AdminPillButton(
                                  filled: true,
                                  label: strings.tr('status_approved'),
                                  onPress: () => _setStatus(
                                    context,
                                    ref,
                                    apps[i],
                                    'APPROVED',
                                  ),
                                ),
                                AdminPillButton(
                                  label: strings.tr('status_rejected'),
                                  onPress: () => _setStatus(
                                    context,
                                    ref,
                                    apps[i],
                                    'REJECTED',
                                  ),
                                ),
                                AdminPillButton(
                                  label: strings.tr('provision'),
                                  onPress: () =>
                                      _provision(context, ref, apps[i]),
                                ),
                              ],
                            ),
                          ),
                          if (i < apps.length - 1)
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
