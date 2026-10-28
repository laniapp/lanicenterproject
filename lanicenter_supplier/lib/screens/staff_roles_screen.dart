import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/core/utils/role_labels.dart';
import 'package:lanicenter_supplier/features/id_scan/id_card_scanner_screen.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/models/catalog_extra.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/widgets/async_body.dart';
import 'package:lanicenter_supplier/widgets/intl_phone_field.dart';
import 'package:lanicenter_supplier/widgets/otp_channel_picker.dart';
import 'package:lanicenter_supplier/widgets/phone_verify_gate.dart';
import 'package:lanicenter_supplier/widgets/seller_top_bar.dart';

final staffProvider = FutureProvider.autoDispose<List<StaffMember>>((ref) {
  return ref.watch(sellerApiProvider).listAdmins();
});

final rolesProvider = FutureProvider.autoDispose<List<OrgRole>>((ref) {
  return ref.watch(sellerApiProvider).listRoles();
});

final permissionSuggestionsProvider =
    FutureProvider.autoDispose<List<String>>((ref) {
  return ref.watch(sellerApiProvider).permissionSuggestions();
});

/// Staff status tones: ACTIVE=success, TEMP_BANNED=warning, PERM_BANNED=danger.
LaniTone staffStatusTone(String status) {
  switch (status.toUpperCase()) {
    case 'ACTIVE':
      return LaniTone.success;
    case 'TEMP_BANNED':
    case 'TEMP_BAN':
      return LaniTone.warning;
    case 'PERM_BANNED':
    case 'BANNED':
    case 'REMOVED':
      return LaniTone.danger;
    default:
      return LaniTone.muted;
  }
}

class StaffScreen extends ConsumerWidget {
  const StaffScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(staffProvider);
    final isOwner = ref.watch(authProvider).user?.isOwner == true;

    return FScaffold(
      header: SellerTopBar(
        showBack: true,
        title: strings.tr('staff'),
        extraActions: [
          if (isOwner)
            FHeaderAction(
              semanticsTooltip: strings.tr('add_staff'),
              onPress: () => _editStaff(context, ref),
              icon: const Icon(FLucideIcons.userPlus),
            ),
        ],
      ),
      childPad: false,
      child: RefreshIndicator(
        color: LaniColors.primary,
        onRefresh: () async => ref.invalidate(staffProvider),
        child: AsyncBody(
          async: async,
          onRetry: () => ref.invalidate(staffProvider),
          builder: (items) {
            if (items.isEmpty) {
              return EmptyState(
                messageKey: 'staff_empty',
                icon: FLucideIcons.users,
                actionLabel: isOwner ? strings.tr('add_staff') : null,
                onAction: isOwner ? () => _editStaff(context, ref) : null,
              );
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                LaniTgSection(
                    children: [
                      for (var i = 0; i < items.length; i++)
                        Builder(
                          builder: (context) {
                            final u = items[i];
                            final status =
                                u.status.isNotEmpty ? u.status : 'ACTIVE';
                            final canManage =
                                isOwner && u.role != 'SUPER_ADMIN';
                            final isActive = status == 'ACTIVE';
                            final isBanned = status == 'PERM_BANNED' ||
                                status == 'TEMP_BANNED';
                            return LaniTgCell(
                              title: u.name,
                              subtitle: [
                                u.email,
                                staffDisplayRole(
                                  strings,
                                  role: u.role,
                                  sellerRoleName: u.sellerRoleName,
                                ),
                              ].join(' Â· '),
                              leading: Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: laniToneBg(LaniTone.primary),
                                  borderRadius: BorderRadius.circular(22),
                                ),
                                child: Icon(
                                  FLucideIcons.user,
                                  color: LaniColors.primary,
                                  size: 22,
                                ),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  LaniStatusBadge(
                                    label: status,
                                    tone: staffStatusTone(status),
                                  ),
                                  if (canManage)
                                    LaniSpringTap(
                                      onTap: () async {
                                        final options =
                                            <({String value, String label})>[
                                          (
                                            value: 'edit',
                                            label: strings.tr('edit'),
                                          ),
                                          if (isActive) ...[
                                            (
                                              value: 'temp_ban',
                                              label: strings.tr(
                                                'temp_ban_staff',
                                              ),
                                            ),
                                            (
                                              value: 'perm_ban',
                                              label: strings.tr('ban_staff'),
                                            ),
                                          ],
                                          if (isBanned)
                                            (
                                              value: 'reinstate',
                                              label: strings.tr(
                                                'reinstate_staff',
                                              ),
                                            ),
                                          (
                                            value: 'delete',
                                            label: strings.tr('delete'),
                                          ),
                                        ];
                                        final action =
                                            await showLaniOptionSheet<String>(
                                          context: context,
                                          title: u.name.isNotEmpty
                                              ? u.name
                                              : strings.tr('staff'),
                                          options: options,
                                        );
                                        if (action == null || !context.mounted) {
                                          return;
                                        }
                                        switch (action) {
                                          case 'edit':
                                            _editStaff(
                                              context,
                                              ref,
                                              existing: u,
                                            );
                                          case 'temp_ban':
                                            _setStatus(
                                              context,
                                              ref,
                                              u,
                                              'temp_ban',
                                            );
                                          case 'perm_ban':
                                            _setStatus(
                                              context,
                                              ref,
                                              u,
                                              'perm_ban',
                                            );
                                          case 'reinstate':
                                            _setStatus(
                                              context,
                                              ref,
                                              u,
                                              'reinstate',
                                            );
                                          case 'delete':
                                            _deleteStaff(context, ref, u);
                                        }
                                      },
                                      child: const Padding(
                                        padding: EdgeInsets.all(6),
                                        child: Icon(
                                          FLucideIcons.ellipsisVertical,
                                          color: LaniColors.textMuted,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              onTap: canManage
                                  ? () => _editStaff(
                                        context,
                                        ref,
                                        existing: u,
                                      )
                                  : null,
                              showDivider: i < items.length - 1,
                            );
                          },
                        ),
                    ],
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Matches seller-web staffStatusModal: temp_ban | perm_ban | reinstate.
  Future<void> _setStatus(
    BuildContext context,
    WidgetRef ref,
    StaffMember u,
    String action,
  ) async {
    if (!ensurePhoneVerified(context, ref)) return;
    final strings = ref.read(stringsProvider);
    final reasonCtrl = TextEditingController();
    var bannedUntil = DateTime.now().add(const Duration(days: 7));

    final isReinstate = action == 'reinstate';
    final isTemp = action == 'temp_ban';
    final title = isReinstate
        ? strings.tr('reinstate_staff')
        : isTemp
            ? strings.tr('temp_ban_staff')
            : strings.tr('ban_staff');

    final ok = await showAppFormSheetSave(
      context: context,
      title: Text(title),
      cancelLabel: strings.tr('cancel'),
      saveLabel: isReinstate
          ? strings.tr('reinstate_staff')
          : strings.tr('save'),
      body: (ctx, setLocal) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            isReinstate
                ? strings.tr('hint_staff_reinstate')
                : isTemp
                    ? strings.tr('hint_staff_temp_ban')
                    : strings.tr('hint_staff_perm_ban'),
            style: TextStyle(color: LaniColors.textSecondary),
          ),
          if (!isReinstate) ...[
            const LaniFieldGap(),
            LaniTextField(
              controller: reasonCtrl,
              maxLines: 3,
              label: strings.tr('ban_reason'),
            ),
          ],
          if (isTemp) ...[
            const LaniFieldGap(),
            LaniTgCell(
              title: strings.tr('ban_until'),
              subtitle: MaterialLocalizations.of(ctx).formatFullDate(bannedUntil),
              showDivider: false,
              trailing: Icon(
                FLucideIcons.calendar,
                color: LaniColors.primary,
              ),
              onTap: () async {
                final date = await showDatePicker(
                  context: ctx,
                  initialDate: bannedUntil,
                  firstDate: DateTime.now(),
                  lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
                );
                if (date == null) return;
                if (!ctx.mounted) return;
                final time = await showTimePicker(
                  context: ctx,
                  initialTime: TimeOfDay.fromDateTime(bannedUntil),
                );
                setLocal(() {
                  bannedUntil = DateTime(
                    date.year,
                    date.month,
                    date.day,
                    time?.hour ?? bannedUntil.hour,
                    time?.minute ?? bannedUntil.minute,
                  );
                });
              },
            ),
          ],
        ],
      ),
    );
    if (ok != true) return;

    if (!isReinstate && reasonCtrl.text.trim().isEmpty) {
      if (context.mounted) {
        ApiErrors.showMessage(
          context,
          strings.tr(
            isTemp ? 'err_reason_temp_ban' : 'err_reason_perm_ban',
          ),
        );
      }
      return;
    }
    if (isTemp && !bannedUntil.isAfter(DateTime.now())) {
      if (context.mounted) {
        ApiErrors.showMessage(context, strings.tr('err_ban_until_future'));
      }
      return;
    }

    try {
      await ref.read(sellerApiProvider).setStaffStatus(
            u.id,
            action: action,
            reason: reasonCtrl.text.trim(),
            bannedUntil: isTemp ? bannedUntil : null,
          );
      ref.invalidate(staffProvider);
    } catch (e) {
      if (context.mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _deleteStaff(
    BuildContext context,
    WidgetRef ref,
    StaffMember u,
  ) async {
    if (!ensurePhoneVerified(context, ref)) return;
    final strings = ref.read(stringsProvider);
    final ok = await showLaniConfirmSheet(
      context: context,
      title: strings.tr('delete'),
      message: strings.tr('confirm_delete'),
      confirmLabel: strings.tr('delete'),
      cancelLabel: strings.tr('cancel'),
      destructive: true,
    );
    if (ok != true) return;
    try {
      await ref.read(sellerApiProvider).deleteAdmin(u.id);
      ref.invalidate(staffProvider);
    } catch (e) {
      if (context.mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _editStaff(
    BuildContext context,
    WidgetRef ref, {
    StaffMember? existing,
  }) async {
    if (!ensurePhoneVerified(context, ref)) return;
    final strings = ref.read(stringsProvider);
    List<OrgRole> roles;
    try {
      roles = ref.read(rolesProvider).valueOrNull ??
          await ref.read(sellerApiProvider).listRoles();
    } catch (e) {
      if (context.mounted) ApiErrors.showSnack(context, ref, e);
      return;
    }
    if (!context.mounted) return;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final emailCtrl = TextEditingController(text: existing?.email ?? '');
    final usernameCtrl =
        TextEditingController(text: existing?.username ?? '');
    final phoneCtrl =
        IntlPhoneController(initialFull: existing?.phoneNumber ?? '');
    final phoneCodeCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    String? roleId = existing?.sellerRoleId;
    if (roleId != null && !roles.any((r) => r.id == roleId)) roleId = null;
    var otpSent = false;
    var sendingOtp = false;

    final saved = await showAppFormSheetSave(
      context: context,
      title: Text(
        existing == null
            ? strings.tr('add_staff')
            : strings.tr('edit_staff'),
      ),
      cancelLabel: strings.tr('cancel'),
      saveLabel: strings.tr('save'),
      body: (ctx, setLocal) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LaniOutlineButton(
            label: strings.tr('id_scan_cta'),
            onPress: () async {
              final scanned = await openIdCardScanner(ctx);
              if (scanned == null || !ctx.mounted) return;
              setLocal(() {
                if (scanned.preferredName.isNotEmpty) {
                  nameCtrl.text = scanned.preferredName;
                }
              });
              if (scanned.idNumber.isNotEmpty && ctx.mounted) {
                ApiErrors.showMessage(
                  ctx,
                  '${strings.tr('id_scan_id_number')}: ${scanned.idNumber}',
                );
              }
            },
          ),
          const LaniFieldGap(),
          LaniTextField(
            controller: nameCtrl,
            label: strings.tr('name'),
          ),
          const LaniFieldGap(),
          LaniTextField(
            controller: emailCtrl,
            keyboardType: TextInputType.emailAddress,
            label: strings.tr('email'),
          ),
          const LaniFieldGap(),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LaniTextField(
                controller: usernameCtrl,
                label: strings.tr('username'),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  strings.tr('err_username_format'),
                  style: TextStyle(
                    color: LaniColors.textSecondary,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          const LaniFieldGap(),
          IntlPhoneField(
            controller: phoneCtrl,
            label: strings.tr('phone'),
          ),
          const LaniFieldGap(),
          const OtpChannelPicker(),
          const LaniFieldGap(),
          LaniOutlineButton(
            label: strings.tr('send_code'),
            onPress: sendingOtp
                ? null
                : () async {
                    final phone = phoneCtrl.fullDigits;
                    if (phone.length < 8) {
                      ApiErrors.showMessage(
                        ctx,
                        strings.tr('err_phone_required'),
                      );
                      return;
                    }
                    setLocal(() => sendingOtp = true);
                    try {
                      await ref.read(authServiceProvider).requestStaffPhoneVerify(
                            phone,
                            provider: ref.read(otpChannelProvider),
                          );
                      if (!ctx.mounted) return;
                      setLocal(() {
                        otpSent = true;
                        sendingOtp = false;
                      });
                      ApiErrors.showMessage(ctx, strings.tr('code_sent'));
                    } catch (e) {
                      setLocal(() => sendingOtp = false);
                      if (ctx.mounted) ApiErrors.showSnack(ctx, ref, e);
                    }
                  },
          ),
          if (otpSent) ...[
            const LaniFieldGap(),
            LaniTextField(
              controller: phoneCodeCtrl,
              label: strings.tr('otp_code'),
              keyboardType: TextInputType.number,
            ),
          ],
          const LaniFieldGap(),
          LaniTextField(
            controller: passCtrl,
            obscure: true,
            label: existing == null
                ? strings.tr('password')
                : strings.tr('new_password_optional'),
          ),
          const LaniFieldGap(),
          LaniTapScale(
            onTap: () async {
              final next = await showLaniOptionSheet<String>(
                context: ctx,
                title: strings.tr('roles'),
                selected: roleId ?? '',
                options: [
                  (value: '', label: strings.tr('none')),
                  for (final r in roles) (value: r.id, label: r.name),
                ],
              );
              if (next == null) return;
              setLocal(() => roleId = next.isEmpty ? null : next);
            },
            child: LaniMenuChip(
              leading: const Icon(FLucideIcons.shield),
              label: () {
                if (roleId == null) return strings.tr('none');
                for (final r in roles) {
                  if (r.id == roleId) return r.name;
                }
                return strings.tr('none');
              }(),
            ),
          ),
        ],
      ),
    );
    final phone = phoneCtrl.fullDigits;
    final phoneCode = phoneCodeCtrl.text.trim();
    phoneCtrl.dispose();
    if (saved != true) return;
    final name = nameCtrl.text.trim();
    final email = emailCtrl.text.trim();
    final username = usernameCtrl.text.trim().toLowerCase();
    if (name.isEmpty || email.isEmpty) {
      if (context.mounted) {
        ApiErrors.showMessage(context, strings.tr('err_name_email_required'));
      }
      return;
    }
    try {
      final api = ref.read(sellerApiProvider);
      final body = <String, dynamic>{
        'name': name,
        'email': email,
        'username': username.isEmpty ? null : username,
        'sellerRoleId': roleId,
        if (passCtrl.text.isNotEmpty) 'password': passCtrl.text,
        // Phone is optional; always send so clear-on-edit reaches updateAdmin.
        'phoneNumber': phone.isEmpty ? null : phone,
        if (phoneCode.isNotEmpty) 'phoneCode': phoneCode,
      };
      if (existing == null) {
        await api.createAdmin(body);
      } else {
        await api.updateAdmin(existing.id, body);
      }
      ref.invalidate(staffProvider);
    } catch (e) {
      if (context.mounted) ApiErrors.showSnack(context, ref, e);
    }
  }
}

const _permModuleOrder = [
  'products',
  'categories',
  'orders',
  'admins',
  'roles',
  'settings',
  'account',
  'other',
];
const _permActionOrder = ['read', 'write', 'delete', 'import'];

/// Same catalog as seller-web / server PERMISSION_SUGGESTIONS.
const _kDefaultPermissionCatalog = <String>[
  'products.read',
  'products.write',
  'products.delete',
  'products.import',
  'categories.read',
  'categories.write',
  'categories.delete',
  'orders.read',
  'orders.write',
  'orders.delete',
  'admins.read',
  'admins.write',
  'admins.delete',
  'roles.read',
  'roles.write',
  'roles.delete',
  'settings.read',
  'settings.write',
  'account.read',
  'account.write',
];

IconData _permModuleIcon(String module) {
  switch (module) {
    case 'products':
      return FLucideIcons.package;
    case 'categories':
      return FLucideIcons.folder;
    case 'orders':
      return FLucideIcons.shoppingCart;
    case 'admins':
      return FLucideIcons.users;
    case 'roles':
      return FLucideIcons.shield;
    case 'settings':
      return FLucideIcons.settings;
    case 'account':
      return FLucideIcons.badgeCheck;
    default:
      return FLucideIcons.ellipsis;
  }
}

({String module, String action, String key})? _parsePermissionKey(String raw) {
  final key = raw.trim().toLowerCase();
  if (key.isEmpty) return null;
  final dot = key.indexOf('.');
  if (dot <= 0 || dot == key.length - 1) {
    return (module: 'other', action: key, key: key);
  }
  final module = key.substring(0, dot);
  return (
    module: _permModuleOrder.contains(module) ? module : 'other',
    action: key.substring(dot + 1),
    key: key,
  );
}

List<({String module, List<({String module, String action, String key})> actions})>
    _groupPermissionsCatalog(Iterable<String> keys) {
  final byModule =
      <String, List<({String module, String action, String key})>>{};
  for (final raw in keys) {
    final parsed = _parsePermissionKey(raw);
    if (parsed == null) continue;
    final list = byModule.putIfAbsent(parsed.module, () => []);
    if (!list.any((p) => p.key == parsed.key)) list.add(parsed);
  }
  int actionRank(String action) {
    final i = _permActionOrder.indexOf(action);
    return i == -1 ? 100 + action.codeUnitAt(0) : i;
  }

  return _permModuleOrder
      .where(byModule.containsKey)
      .map((module) {
        final actions = [...byModule[module]!]
          ..sort((a, b) {
            final d = actionRank(a.action) - actionRank(b.action);
            return d != 0 ? d : a.key.compareTo(b.key);
          });
        return (module: module, actions: actions);
      })
      .toList();
}

String _trOr(AsyncValue<AppStrings> strings, String key, String fallback) {
  final v = strings.tr(key);
  return v == key ? fallback : v;
}

String _permModuleLabel(AsyncValue<AppStrings> strings, String module) {
  return _trOr(
    strings,
    'perm_mod_$module',
    module.isEmpty
        ? module
        : '${module[0].toUpperCase()}${module.substring(1)}',
  );
}

String _permActionLabel(AsyncValue<AppStrings> strings, String key) {
  final safe = key.replaceAll('.', '_');
  final labeled = strings.tr('perm_label_$safe');
  if (labeled != 'perm_label_$safe') return labeled;
  final parsed = _parsePermissionKey(key);
  if (parsed == null) return key;
  return _trOr(
    strings,
    'perm_action_${parsed.action}',
    parsed.action.isEmpty
        ? key
        : '${parsed.action[0].toUpperCase()}${parsed.action.substring(1)}',
  );
}

/// Card list of roles â€” tap a card to edit that role's permissions.
class RolesScreen extends ConsumerStatefulWidget {
  const RolesScreen({super.key});

  @override
  ConsumerState<RolesScreen> createState() => _RolesScreenState();
}

class _RolesScreenState extends ConsumerState<RolesScreen> {
  List<OrgRole>? _roles;

  void _replaceRole(OrgRole next) {
    final list = _roles;
    if (list == null) return;
    final i = list.indexWhere((r) => r.id == next.id);
    if (i < 0) return;
    _roles = [
      for (var j = 0; j < list.length; j++)
        if (j == i) next else list[j],
    ];
  }

  Future<void> _deleteRole(OrgRole role) async {
    if (!ensurePhoneVerified(context, ref)) return;
    final strings = ref.read(stringsProvider);
    final ok = await showLaniConfirmSheet(
      context: context,
      title: strings.tr('delete'),
      message: _trOr(
        strings,
        'confirm_delete_role',
        strings.tr('confirm_delete'),
      ),
      confirmLabel: strings.tr('delete'),
      cancelLabel: strings.tr('cancel'),
      destructive: true,
    );
    if (ok != true) return;
    try {
      await ref.read(sellerApiProvider).deleteRole(role.id);
      ref.invalidate(rolesProvider);
      if (mounted) {
        setState(() {
          _roles = [...?_roles]..removeWhere((r) => r.id == role.id);
        });
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _renameRole(OrgRole existing) async {
    if (!ensurePhoneVerified(context, ref)) return;
    final strings = ref.read(stringsProvider);
    final nameCtrl = TextEditingController(text: existing.name);
    final saved = await showAppFormSheetSave(
      context: context,
      title: Text(strings.tr('edit_role')),
      cancelLabel: strings.tr('cancel'),
      saveLabel: strings.tr('save'),
      body: (ctx, setLocal) => LaniTextField(
        controller: nameCtrl,
        label: strings.tr('name'),
      ),
    );
    if (saved != true) return;
    final name = nameCtrl.text.trim();
    if (name.isEmpty) {
      if (mounted) {
        ApiErrors.showMessage(context, strings.tr('err_role_name_required'));
      }
      return;
    }
    try {
      final updated =
          await ref.read(sellerApiProvider).updateRole(existing.id, name: name);
      ref.invalidate(rolesProvider);
      if (mounted) setState(() => _replaceRole(updated));
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _addRole() async {
    if (!ensurePhoneVerified(context, ref)) return;
    final strings = ref.read(stringsProvider);
    final nameCtrl = TextEditingController();
    final saved = await showAppFormSheetSave(
      context: context,
      title: Text(strings.tr('add_role')),
      cancelLabel: strings.tr('cancel'),
      saveLabel: strings.tr('save'),
      body: (ctx, setLocal) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LaniTextField(
            controller: nameCtrl,
            label: strings.tr('name'),
          ),
          const SizedBox(height: 10),
          Text(
            _trOr(
              strings,
              'hint_role_after_create',
              'After saving, open the role card to set permissions.',
            ),
            style: TextStyle(
              fontSize: 12.5,
              color: LaniColors.textSecondary,
            ),
          ),
        ],
      ),
    );
    if (saved != true) return;
    final name = nameCtrl.text.trim();
    if (name.isEmpty) {
      if (mounted) {
        ApiErrors.showMessage(context, strings.tr('err_role_name_required'));
      }
      return;
    }
    try {
      final created = await ref.read(sellerApiProvider).createRole(
            name: name,
            fullAccess: false,
            permissions: const [],
          );
      ref.invalidate(rolesProvider);
      if (!mounted) return;
      setState(() => _roles = [...?_roles, created]);
      await _openRolePowers(created);
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _openRolePowers(OrgRole role) async {
    if (!ensurePhoneVerified(context, ref)) return;
    final isOwner = ref.read(authProvider).user?.isOwner == true;

    // Prefer cached suggestions; otherwise fetch (sheet also has local defaults).
    var suggestions =
        ref.read(permissionSuggestionsProvider).valueOrNull ?? const <String>[];
    if (suggestions.isEmpty) {
      try {
        suggestions = await ref.read(permissionSuggestionsProvider.future);
      } catch (_) {
        suggestions = const [];
      }
    }

    if (!mounted) return;
    await showLaniSheet<void>(
      context: context,
      framed: false,
      mainAxisMaxRatio: 0.92,
      builder: (ctx) {
        return LaniSheetFrame(
          title: role.name,
          onClose: () => Navigator.pop(ctx),
          padding: EdgeInsets.zero,
          child: _RolePowersSheet(
            role: role,
            suggestions: suggestions,
            canEdit: isOwner,
            onRoleChanged: (updated) {
              if (!mounted) return;
              setState(() => _replaceRole(updated));
            },
          ),
        );
      },
    );
    if (!mounted) return;
    ref.invalidate(rolesProvider);
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(rolesProvider);
    final isOwner = ref.watch(authProvider).user?.isOwner == true;

    ref.listen(rolesProvider, (prev, next) {
      next.whenData((data) {
        if (!mounted) return;
        setState(() => _roles = data);
      });
    });
    final roles = _roles ?? async.valueOrNull ?? const <OrgRole>[];

    return FScaffold(
      header: SellerTopBar(
        showBack: true,
        title: strings.tr('roles'),
        extraActions: [
          if (isOwner)
            FHeaderAction(
              semanticsTooltip: strings.tr('add_role'),
              onPress: _addRole,
              icon: const Icon(FLucideIcons.plus),
            ),
        ],
      ),
      childPad: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text(
              _trOr(
                strings,
                'hint_role_cards',
                'Tap a role card to change what it can do. Changes save instantly.',
              ),
              style: TextStyle(
                fontSize: 13,
                color: LaniColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: LaniColors.primary,
              onRefresh: () async {
                ref.invalidate(rolesProvider);
                ref.invalidate(permissionSuggestionsProvider);
                await ref.read(rolesProvider.future);
                if (mounted) {
                  setState(() {
                    _roles = ref.read(rolesProvider).valueOrNull;
                  });
                }
              },
              child: AsyncBody(
                async: async,
                onRetry: () => ref.invalidate(rolesProvider),
                builder: (_) {
                  if (roles.isEmpty) {
                    return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
                      children: [
                        LaniPanel(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 28),
                            child: Text(
                              _trOr(
                                strings,
                                'roles_empty',
                                strings.tr('empty'),
                              ),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: LaniColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  }
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                    children: [
                      LaniTgSection(
                          children: [
                            for (var i = 0; i < roles.length; i++)
                              Builder(
                                builder: (context) {
                                  final r = roles[i];
                                  final permCount = r.fullAccess
                                      ? null
                                      : r.permissions
                                          .map((e) => e.trim())
                                          .where((e) => e.isNotEmpty)
                                          .length;
                                  final tone = r.fullAccess
                                      ? LaniTone.success
                                      : LaniTone.primary;
                                  return LaniTgCell(
                                    title: r.name,
                                    subtitle: r.fullAccess
                                        ? strings.tr('full_access')
                                        : '${strings.tr('custom_role')} Â· ${permCount ?? 0}',
                                    leading: Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: laniToneBg(tone),
                                        borderRadius: BorderRadius.circular(22),
                                      ),
                                      child: Icon(
                                        r.fullAccess
                                            ? FLucideIcons.badgeCheck
                                            : FLucideIcons.shield,
                                        color: laniToneFg(tone),
                                        size: 22,
                                      ),
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        LaniStatusBadge(
                                          label: r.fullAccess
                                              ? strings.tr('full_access')
                                              : strings.tr('custom_role'),
                                          tone: r.fullAccess
                                              ? LaniTone.success
                                              : LaniTone.muted,
                                        ),
                                        if (isOwner)
                                          LaniSpringTap(
                                            onTap: () async {
                                              final action =
                                                  await showLaniOptionSheet<
                                                      String>(
                                                context: context,
                                                title: r.name,
                                                options: [
                                                  (
                                                    value: 'powers',
                                                    label: _trOr(
                                                      strings,
                                                      'edit_role_powers',
                                                      'Permissions',
                                                    ),
                                                  ),
                                                  (
                                                    value: 'rename',
                                                    label: strings.tr('edit'),
                                                  ),
                                                  (
                                                    value: 'delete',
                                                    label: strings.tr('delete'),
                                                  ),
                                                ],
                                              );
                                              if (action == null ||
                                                  !context.mounted) {
                                                return;
                                              }
                                              switch (action) {
                                                case 'powers':
                                                  _openRolePowers(r);
                                                case 'rename':
                                                  _renameRole(r);
                                                case 'delete':
                                                  _deleteRole(r);
                                              }
                                            },
                                            child: const Padding(
                                              padding: EdgeInsets.all(6),
                                              child: Icon(
                                                FLucideIcons.ellipsisVertical,
                                                color: LaniColors.textMuted,
                                              ),
                                            ),
                                          )
                                        else
                                          LaniDirectionalIcons.chevronForward(
                                            color: LaniColors.textMuted,
                                          ),
                                      ],
                                    ),
                                    onTap: () => _openRolePowers(r),
                                    showDivider: i < roles.length - 1,
                                  );
                                },
                              ),
                          ],
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet: edit one role's powers (full access + grouped permissions).
class _RolePowersSheet extends ConsumerStatefulWidget {
  const _RolePowersSheet({
    required this.role,
    required this.suggestions,
    required this.canEdit,
    required this.onRoleChanged,
  });

  final OrgRole role;
  final List<String> suggestions;
  final bool canEdit;
  final ValueChanged<OrgRole> onRoleChanged;

  @override
  ConsumerState<_RolePowersSheet> createState() => _RolePowersSheetState();
}

class _RolePowersSheetState extends ConsumerState<_RolePowersSheet> {
  late OrgRole _role;
  String? _busyKey;

  @override
  void initState() {
    super.initState();
    _role = widget.role;
  }

  void _commit(OrgRole next) {
    _role = next;
    widget.onRoleChanged(next);
  }

  Set<String> get _selected => {
        for (final p in _role.permissions) p.trim().toLowerCase(),
      }..remove('');

  Future<void> _setFullAccess(bool fullAccess) async {
    if (!widget.canEdit || _busyKey != null) return;
    final previous = _role;
    setState(() {
      _busyKey = 'full';
      _commit(
        _role.copyWith(
          fullAccess: fullAccess,
          permissions: fullAccess ? const [] : _role.permissions,
        ),
      );
    });
    try {
      final updated = await ref.read(sellerApiProvider).updateRole(
            previous.id,
            fullAccess: fullAccess,
            permissions: fullAccess ? const [] : previous.permissions,
          );
      if (mounted) setState(() => _commit(updated));
    } catch (e) {
      if (mounted) {
        setState(() => _commit(previous));
        ApiErrors.showSnack(context, ref, e);
      }
    } finally {
      if (mounted) setState(() => _busyKey = null);
    }
  }

  Future<void> _toggle(String permKey, bool enabled) async {
    if (!widget.canEdit || _role.fullAccess || _busyKey != null) return;
    final key = permKey.trim().toLowerCase();
    if (key.isEmpty) return;
    final parsed = _parsePermissionKey(key);
    // View stays on while create/edit/delete/import is on.
    if (!enabled &&
        parsed != null &&
        parsed.action == 'read' &&
        moduleHasElevatedPermission(_selected, parsed.module)) {
      return;
    }
    final previous = _role;
    final next = {..._selected};
    if (enabled) {
      next.add(key);
    } else {
      next.remove(key);
    }
    final nextList = withImpliedReadPermissions(next).toList();
    setState(() {
      _busyKey = key;
      _commit(_role.copyWith(fullAccess: false, permissions: nextList));
    });
    try {
      final updated = await ref.read(sellerApiProvider).updateRole(
            previous.id,
            fullAccess: false,
            permissions: nextList,
          );
      if (mounted) setState(() => _commit(updated));
    } catch (e) {
      if (mounted) {
        setState(() => _commit(previous));
        ApiErrors.showSnack(context, ref, e);
      }
    } finally {
      if (mounted) setState(() => _busyKey = null);
    }
  }

  Future<void> _setModule(List<String> keys, bool enabled) async {
    if (!widget.canEdit || _role.fullAccess || _busyKey != null) return;
    final previous = _role;
    final next = {..._selected};
    for (final k in keys) {
      final n = k.trim().toLowerCase();
      if (n.isEmpty) continue;
      if (enabled) {
        next.add(n);
      } else {
        next.remove(n);
      }
    }
    final nextList = withImpliedReadPermissions(next).toList();
    setState(() {
      _busyKey = 'mod';
      _commit(_role.copyWith(fullAccess: false, permissions: nextList));
    });
    try {
      final updated = await ref.read(sellerApiProvider).updateRole(
            previous.id,
            fullAccess: false,
            permissions: nextList,
          );
      if (mounted) setState(() => _commit(updated));
    } catch (e) {
      if (mounted) {
        setState(() => _commit(previous));
        ApiErrors.showSnack(context, ref, e);
      }
    } finally {
      if (mounted) setState(() => _busyKey = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final catalogKeys = <String>{
      ..._kDefaultPermissionCatalog,
      ...widget.suggestions.map((e) => e.trim()).where((e) => e.isNotEmpty),
      ..._role.permissions.map((e) => e.trim()).where((e) => e.isNotEmpty),
    };
    final groups = _groupPermissionsCatalog(catalogKeys);
    final selected = _selected;
    final locked = _role.fullAccess;
    final total = catalogKeys.length;
    final selectedCount = locked ? total : selected.length;
    final mq = MediaQuery.of(context);
    final maxHeight = mq.size.height * 0.92;
    final canTick = widget.canEdit && !locked;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _trOr(
                      strings,
                      'hint_role_manager',
                      'Tick what this role can do. Changes save instantly.',
                    ),
                    style: TextStyle(
                      fontSize: 12,
                      color: LaniColors.textSecondary,
                    ),
                  ),
                ),
                Text(
                  '$selectedCount / $total',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: LaniColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                LaniSwitchTile(
                  title: strings.tr('full_access'),
                  subtitle: _trOr(
                    strings,
                    'hint_full_access',
                    'Turn off to pick individual permissions below.',
                  ),
                  value: locked,
                  enabled: widget.canEdit,
                  leading: _busyKey == 'full'
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          FLucideIcons.badgeCheck,
                          color: locked
                              ? LaniColors.success
                              : LaniColors.textMuted,
                        ),
                  onChange: widget.canEdit ? _setFullAccess : null,
                ),
                if (locked)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      _trOr(
                        strings,
                        'hint_full_access_locked',
                        'Full access is on â€” turn it off to customize powers.',
                      ),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: LaniColors.textSecondary,
                      ),
                    ),
                  ),
                const SizedBox(height: 4),
                Text(
                  _trOr(strings, 'lbl_permissions', 'Permissions'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: LaniColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                for (final g in groups) ...[
                  const SizedBox(height: 6),
                  _ModuleHeader(
                    module: g.module,
                    strings: strings,
                    checkedCount: locked
                        ? g.actions.length
                        : g.actions
                            .where((a) => selected.contains(a.key))
                            .length,
                    total: g.actions.length,
                    busy: _busyKey == 'mod',
                    canEdit: canTick,
                    onToggleAll: (on) => _setModule(
                      g.actions.map((a) => a.key).toList(),
                      on,
                    ),
                  ),
                  for (final p in g.actions)
                    Builder(
                      builder: (context) {
                        final readLocked = !locked &&
                            p.action == 'read' &&
                            moduleHasElevatedPermission(selected, p.module);
                        final checked =
                            locked || selected.contains(p.key) || readLocked;
                        final interactive = canTick && !readLocked;
                        return LaniTgCell(
                          title: _permActionLabel(strings, p.key),
                          leading: _busyKey == p.key
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: FCircularProgress(),
                                )
                              : null,
                          trailing: FCheckbox(
                            value: checked,
                            enabled: interactive,
                            onChange: interactive
                                ? (v) => _toggle(p.key, v)
                                : null,
                          ),
                          onTap: interactive
                              ? () => _toggle(p.key, !checked)
                              : null,
                        );
                      },
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ModuleHeader extends StatelessWidget {
  const _ModuleHeader({
    required this.module,
    required this.strings,
    required this.checkedCount,
    required this.total,
    required this.busy,
    required this.canEdit,
    required this.onToggleAll,
  });

  final String module;
  final AsyncValue<AppStrings> strings;
  final int checkedCount;
  final int total;
  final bool busy;
  final bool canEdit;
  final ValueChanged<bool> onToggleAll;

  @override
  Widget build(BuildContext context) {
    final allOn = total > 0 && checkedCount == total;
    final someOn = checkedCount > 0 && checkedCount < total;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: LaniColors.background,
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: busy
                ? const Padding(
                    padding: EdgeInsets.all(4),
                    child: FCircularProgress(),
                  )
                : LaniSpringTap(
                    enabled: canEdit,
                    onTap: canEdit
                        ? () => onToggleAll(!(allOn || someOn))
                        : null,
                    child: Icon(
                      allOn
                          ? FLucideIcons.squareCheck
                          : (someOn
                              ? FLucideIcons.squareMinus
                              : FLucideIcons.square),
                      size: 22,
                      color: allOn || someOn
                          ? LaniColors.primary
                          : LaniColors.textMuted,
                    ),
                  ),
          ),
          const SizedBox(width: 6),
          Icon(_permModuleIcon(module), size: 16, color: LaniColors.primary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              _permModuleLabel(strings, module),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: LaniColors.text,
              ),
            ),
          ),
          Text(
            '$checkedCount/$total',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: LaniColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
