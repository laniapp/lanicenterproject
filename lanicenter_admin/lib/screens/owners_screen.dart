import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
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
  String _channel = 'sms';
  bool _creating = false;
  bool _otpSent = false;
  String? _phoneCode;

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
        if ((started.debugCode ?? '').isNotEmpty) {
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
        _channel = 'sms';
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
    try {
      final pending = await ref
          .read(platformApiProvider)
          .setOwnerActive(o.id, isActive: !o.isActive);
      ref.invalidate(ownersProvider);
      if (!mounted) return;
      if (pending != null && pending.isNotEmpty) {
        ApiErrors.showMessage(
          context,
          s?.tr('err_ops_reactivate_pending') ?? pending,
        );
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    }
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
              label: key,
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
    final isOwner = me?.isOwner == true;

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
                if (isOwner)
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
                              Wrap(
                                spacing: 8,
                                children: [
                                  for (final id in const [
                                    'sms',
                                    'whatsapp',
                                    'telegram'
                                  ])
                                    LaniFilterChip(
                                      label: strings.tr(
                                        id == 'sms'
                                            ? 'otp_channel_sms'
                                            : id == 'telegram'
                                                ? 'otp_channel_telegram'
                                                : 'otp_channel_whatsapp',
                                      ),
                                      selected: _channel == id,
                                      onSelected: (_) {
                                        if (_creating || _otpSent) return;
                                        setState(() => _channel = id);
                                      },
                                    ),
                                ],
                              ),
                              LaniOutlineButton(
                                expand: false,
                                label: strings.tr('continue_with_messenger'),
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
                              '${list[i].phone ?? '—'} · ${list[i].role}',
                              if (list[i].permissions.isNotEmpty)
                                list[i].permissions.join(', '),
                            ].join(' · '),
                            trailing: Wrap(
                              spacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                _StatusBadge(
                                  label: list[i].isActive
                                      ? strings.tr('status_active')
                                      : strings.tr('status_off'),
                                  active: list[i].isActive,
                                ),
                                if (isOwner) ...[
                                  LaniOutlineButton(
                                    expand: false,
                                    label: strings.tr('edit_permissions'),
                                    onPress: () {
                                      LaniMotion.lightHaptic();
                                      _editPermissions(list[i]);
                                    },
                                  ),
                                  LaniOutlineButton(
                                    expand: false,
                                    label: list[i].isActive
                                        ? strings.tr('deactivate')
                                        : strings.tr('activate'),
                                    onPress: () {
                                      LaniMotion.lightHaptic();
                                      _toggle(list[i]);
                                    },
                                  ),
                                  LaniOutlineButton(
                                    expand: false,
                                    label: strings.tr('reset_password'),
                                    onPress: () {
                                      LaniMotion.lightHaptic();
                                      _resetPassword(list[i]);
                                    },
                                  ),
                                ],
                              ],
                            ),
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

/// Compact active/inactive badge — replaces Material Chip.
class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.active});

  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = active ? LaniOcean.success : LaniOcean.muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }
}
