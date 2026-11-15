import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_admin/core/optimistic.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/l10n/status_labels.dart';
import 'package:lanicenter_admin/models/platform_operator.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lanicenter_admin/widgets/async_body.dart';

final ownersProvider =
    FutureProvider.autoDispose<List<PlatformOperator>>((ref) {
  return ref.watch(platformApiProvider).listOwners();
});

class OwnersScreen extends ConsumerStatefulWidget {
  const OwnersScreen({super.key});

  @override
  ConsumerState<OwnersScreen> createState() => _OwnersScreenState();
}

class _OwnersScreenState extends ConsumerState<OwnersScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _otp = TextEditingController();
  String _role = 'STAFF';
  static const _channel = 'whatsapp';
  bool _creating = false;
  bool _otpSent = false;
  String? _phoneCode;
  final Map<String, bool> _activeOverlay = {};

  bool _operatorActive(PlatformOperator o) =>
      _activeOverlay[o.id] ?? o.isActive;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    _otp.dispose();
    super.dispose();
  }

  Future<void> _sendPhoneOtp() async {
    final s = ref.read(stringsProvider).valueOrNull;
    final phone = _phone.text.trim();
    if (phone.length < 8) {
      ApiErrors.showMessage(
        context,
        s?.tr('err_phone_required') ?? 'Phone required',
      );
      return;
    }
    setState(() => _creating = true);
    try {
      final started = await ref.read(authServiceProvider).startSignupOtp(
            phone: phone,
            provider: _channel,
          );
      setState(() {
        _otpSent = true;
        if (kDebugMode && (started.debugCode ?? '').isNotEmpty) {
          _otp.text = started.debugCode!;
          _phoneCode = started.debugCode;
        }
      });
      if (mounted) {
        ApiErrors.showMessage(
          context,
          s?.tr('otp_sent') ?? 'OTP sent',
        );
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _create() async {
    final s = ref.read(stringsProvider).valueOrNull;
    if (_name.text.trim().isEmpty ||
        _email.text.trim().isEmpty ||
        _password.text.isEmpty) {
      ApiErrors.showMessage(
        context,
        s?.tr('err_name_email_password_required') ?? 'Required',
      );
      return;
    }
    final phone = _phone.text.trim();
    if (phone.isEmpty) {
      ApiErrors.showMessage(
        context,
        s?.tr('err_phone_required') ?? 'Phone required for signup verify',
      );
      return;
    }
    final code = (_otp.text.trim().isNotEmpty ? _otp.text.trim() : _phoneCode)?.trim();
    if (code == null || code.isEmpty) {
      ApiErrors.showMessage(
        context,
        s?.tr('err_otp_required') ?? 'Verify phone first',
      );
      return;
    }
    setState(() => _creating = true);
    try {
      await ref.read(platformApiProvider).createOwner(
            name: _name.text.trim(),
            email: _email.text.trim(),
            password: _password.text,
            phone: phone,
            code: code,
            role: _role,
          );
      _name.clear();
      _email.clear();
      _phone.clear();
      _password.clear();
      _otp.clear();
      setState(() {
        _role = 'STAFF';
        _otpSent = false;
        _phoneCode = null;
      });
      ref.invalidate(ownersProvider);
      if (mounted) {
        ApiErrors.showMessage(
          context,
          s?.tr('toast_platform_account_created') ?? 'Created',
        );
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _toggle(PlatformOperator o) async {
    final s = ref.read(stringsProvider).valueOrNull;
    final next = !_operatorActive(o);
    final hadKey = _activeOverlay.containsKey(o.id);
    final previous = _activeOverlay[o.id];
    await runOptimistic(
      apply: () => setState(() => _activeOverlay[o.id] = next),
      revert: () => setState(() {
        if (hadKey) {
          _activeOverlay[o.id] = previous!;
        } else {
          _activeOverlay.remove(o.id);
        }
      }),
      sync: () async {
        final pending = await ref
            .read(platformApiProvider)
            .setOwnerActive(o.id, isActive: next);
        ref.invalidate(ownersProvider);
        if (mounted) setState(() => _activeOverlay.remove(o.id));
        if (!mounted) return;
        if (pending != null && pending.isNotEmpty) {
          ApiErrors.showMessage(
            context,
            s?.tr('err_ops_reactivate_pending') ?? pending,
          );
        }
      },
      onError: (e) {
        if (mounted) ApiErrors.showSnack(context, ref, e);
      },
    );
  }

  Future<void> _resetPassword(PlatformOperator o) async {
    final s = ref.read(stringsProvider).valueOrNull;
    final ctrl = TextEditingController();
    final ok = await showAppFormSheetSave(
      context: context,
      title: Text(s?.tr('reset_password') ?? 'Reset'),
      cancelLabel: s?.tr('cancel') ?? 'Cancel',
      saveLabel: s?.tr('save') ?? 'Save',
      body: (ctx, _) => LaniTextField(
        controller: ctrl,
        obscure: true,
        label: s?.tr('new_password') ?? 'New password',
      ),
    );
    if (ok != true) return;
    try {
      await ref
          .read(platformApiProvider)
          .resetOwnerPassword(o.id, password: ctrl.text);
      if (mounted) {
        ApiErrors.showMessage(
          context,
          s?.tr('toast_password_changed') ?? 'Changed',
        );
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _editPermissions(PlatformOperator o) async {
    final s = ref.read(stringsProvider).valueOrNull;
    const keys = [
      'money.read',
      'money.write',
      'orders.read',
      'orders.write',
      'catalog.read',
      'catalog.write',
      'kyc.review',
    ];
    final selected = {...o.permissions};
    final ok = await showAppFormSheetSave(
      context: context,
      title: Text(s?.tr('edit_permissions') ?? 'Permissions'),
      cancelLabel: s?.tr('cancel') ?? 'Cancel',
      saveLabel: s?.tr('save') ?? 'Save',
      body: (ctx, setLocal) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final key in keys)
            LaniFilterChip(
              label: permissionLabel(
                ref.read(stringsProvider),
                key,
              ),
              selected: selected.contains(key),
              onSelected: (on) {
                setLocal(() {
                  if (on) {
                    selected.add(key);
                  } else {
                    selected.remove(key);
                  }
                });
              },
            ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(platformApiProvider).updateOwner(
            o.id,
            permissions: selected.toList()..sort(),
          );
      ref.invalidate(ownersProvider);
      if (mounted) {
        ApiErrors.showMessage(
          context,
          s?.tr('toast_permissions_updated') ?? 'Permissions updated',
        );
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(ownersProvider);
    final me = ref.watch(authProvider).user;
    final canOperate = me != null && me.isActive;

    return AdminPage(
      title: strings.tr('owners'),
      child: AsyncBody(
        async: async,
        onRetry: () => ref.invalidate(ownersProvider),
        builder: (list) {
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(ownersProvider),
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                if (canOperate)
                  LaniPanel(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                          Text(
                            strings.tr('create_owner'),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              SizedBox(
                                width: 200,
                                child: LaniTextField(
                                  controller: _name,
                                  label: strings.tr('owner_name'),
                                ),
                              ),
                              SizedBox(
                                width: 220,
                                child: LaniTextField(
                                  controller: _email,
                                  label: strings.tr('email'),
                                ),
                              ),
                              SizedBox(
                                width: 160,
                                child: LaniTextField(
                                  controller: _phone,
                                  label: strings.tr('supporter_phone'),
                                  enabled: !_otpSent,
                                ),
                              ),
                              SizedBox(
                                width: 180,
                                child: LaniTextField(
                                  controller: _password,
                                  label: strings.tr('password'),
                                  obscure: true,
                                ),
                              ),
                              SizedBox(
                                width: 220,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      strings.tr('owner_role'),
                                      style:
                                          Theme.of(context).textTheme.labelMedium,
                                    ),
                                    const SizedBox(height: 8),
                                    LaniChoiceGroup(
                                      children: [
                                        LaniFilterChip(
                                          label: strings.tr('role_staff'),
                                          selected: _role == 'STAFF',
                                          onSelected: (_) =>
                                              setState(() => _role = 'STAFF'),
                                        ),
                                        LaniFilterChip(
                                          label: strings.tr('role_owner'),
                                          selected: _role == 'OWNER',
                                          onSelected: (_) =>
                                              setState(() => _role = 'OWNER'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                strings.tr('login_otp_hint'),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              AdminPillButton(
                                label: strings.tr('continue_btn'),
                                onPress: _creating ? null : _sendPhoneOtp,
                              ),
                              if (_otpSent)
                                SizedBox(
                                  width: 140,
                                  child: LaniTextField(
                                    controller: _otp,
                                    label: strings.tr('otp_code'),
                                    keyboardType: TextInputType.number,
                                  ),
                                ),
                              LaniPrimaryButton(
                                expand: false,
                                label: strings.tr('create'),
                                onPress: _creating ? null : _create,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                const SizedBox(height: 16),
                if (list.isEmpty)
                  Center(child: Text(strings.tr('staff_no_owners')))
                else
                  LaniTgSection(
                    margin: EdgeInsets.zero,
                    children: [
                      for (var i = 0; i < list.length; i++)
                        LaniFadeRise(
                          delay: Duration(milliseconds: 28 * i.clamp(0, 14)),
                          child: LaniTgCell(
                            title: list[i].name,
                            subtitle: [
                              list[i].email,
                              '${list[i].phone ?? '—'} · ${list[i].role == 'OWNER' ? strings.tr('role_owner') : strings.tr('role_staff')}',
                              if (list[i].permissions.isNotEmpty)
                                list[i].permissions
                                    .map((p) => permissionLabel(strings, p))
                                    .join(', '),
                            ].join(' · '),
                            trailing: LaniStatusBadge(
                              label: _operatorActive(list[i])
                                  ? strings.tr('status_active')
                                  : strings.tr('status_off'),
                              tone: _operatorActive(list[i])
                                  ? LaniTone.success
                                  : LaniTone.muted,
                            ),
                            onTap: canOperate
                                ? () {
                                    LaniMotion.lightHaptic();
                                    final person = list[i];
                                    showLaniSheet<void>(
                                      context: context,
                                      title: person.name,
                                      expandBody: false,
                                      mainAxisMaxRatio: 0.45,
                                      builder: (ctx) => Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          16,
                                          8,
                                          16,
                                          24,
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            AdminPillButton(
                                              label: strings.tr(
                                                'edit_permissions',
                                              ),
                                              onPress: () {
                                                Navigator.pop(ctx);
                                                _editPermissions(person);
                                              },
                                            ),
                                            const SizedBox(height: 8),
                                            AdminPillButton(
                                              label: _operatorActive(person)
                                                  ? strings.tr('deactivate')
                                                  : strings.tr('activate'),
                                              onPress: () {
                                                Navigator.pop(ctx);
                                                _toggle(person);
                                              },
                                            ),
                                            const SizedBox(height: 8),
                                            AdminPillButton(
                                              label: strings.tr(
                                                'reset_password',
                                              ),
                                              onPress: () {
                                                Navigator.pop(ctx);
                                                _resetPassword(person);
                                              },
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  }
                                : null,
                            showDivider: i < list.length - 1,
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

