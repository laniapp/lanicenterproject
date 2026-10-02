import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/core/utils/input_validators.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/widgets/profile_avatar.dart';
import 'package:lanicenter/widgets/intl_phone_field.dart';
import 'package:lanicenter/widgets/lani_dialog.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _name = TextEditingController();
  late final IntlPhoneController _phone;
  final _email = TextEditingController();
  final _currentPassword = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  String? _error;
  bool _saving = false;
  bool _changingPassword = false;
  bool _pickingAvatar = false;

  @override
  void initState() {
    super.initState();
    final buyer = ref.read(authProvider).buyer;
    _name.text = buyer?.name ?? '';
    _phone = IntlPhoneController(initialFull: buyer?.phone ?? '');
    _email.text = buyer?.email ?? '';
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _currentPassword.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    final s = ref.read(stringsProvider);
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      imageQuality: 88,
    );
    if (file == null) return;
    setState(() {
      _pickingAvatar = true;
      _error = null;
    });
    try {
      final bytes = await file.readAsBytes();
      final dataUrl = 'data:image/jpeg;base64,${base64Encode(bytes)}';
      final buyer = ref.read(authProvider).buyer;
      final ok = await ref.read(authProvider.notifier).updateProfile(
            name: buyer?.name ?? _name.text.trim(),
            phone: buyer?.phone ?? _phone.fullDigits,
            email: buyer?.email,
            avatarUrl: dataUrl,
            avatarBytes: bytes,
          );
      if (!mounted) return;
      if (!ok) {
        setState(() {
          _error = ref.read(authProvider).error ??
              ApiErrors.message('err_generic', s.valueOrNull);
        });
        return;
      }
      showLaniToast(context, title: s.tr('profile_photo_saved'));
    } catch (e) {
      if (mounted) {
        setState(() => _error = ApiErrors.message(e, s.valueOrNull));
      }
    } finally {
      if (mounted) setState(() => _pickingAvatar = false);
    }
  }

  Future<void> _save() async {
    final s = ref.read(stringsProvider);
    final nameErr = InputValidators.requiredMin(_name.text, 2, s.tr('required'));
    final phoneErr = InputValidators.iraqPhone(_phone.fullDigits, s.tr('required'));
    final emailErr = InputValidators.optionalEmail(
      _email.text,
      s.tr('validation_email'),
    );
    if (nameErr != null || phoneErr != null || emailErr != null) {
      setState(() => _error = nameErr ?? phoneErr ?? emailErr);
      return;
    }
    final pwd = _changingPassword ? _password.text.trim() : '';
    final current = _currentPassword.text.trim();
    final confirm = _confirmPassword.text.trim();
    if (pwd.isNotEmpty) {
      if (current.isEmpty) {
        setState(() => _error = s.tr('profile_current_password'));
        return;
      }
      if (pwd.length < 8 ||
          !RegExp(r'[A-Za-z]').hasMatch(pwd) ||
          !RegExp(r'\d').hasMatch(pwd)) {
        setState(() => _error = s.tr('validation_password_strong'));
        return;
      }
      if (pwd != confirm) {
        setState(() => _error = s.tr('validation_password_mismatch'));
        return;
      }
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final ok = await ref.read(authProvider.notifier).updateProfile(
          name: _name.text.trim(),
          phone: _phone.fullDigits,
          email: _email.text.trim().isEmpty ? null : _email.text.trim(),
          password: pwd.isEmpty ? null : pwd,
          currentPassword: pwd.isEmpty ? null : current,
        );
    if (!mounted) return;
    setState(() => _saving = false);
    if (!ok) {
      setState(() {
        _error = ref.read(authProvider).error ??
            ApiErrors.message('err_generic', s.valueOrNull);
      });
      return;
    }
    showLaniToast(context, title: s.tr('profile_saved'));
    context.pop();
  }

  Future<void> _setupTotp() async {
    final s = ref.read(stringsProvider);
    setState(() => _saving = true);
    try {
      final setup = await ref.read(authServiceProvider).totpSetup();
      if (!mounted) return;
      final codeCtrl = TextEditingController();
      final otpauthUrl = setup.otpauthUrl.trim();
      final ok = await showAppFormSheetSave(
        context: context,
        title: Text(s.tr('totp_enable')),
        cancelLabel: s.tr('cancel'),
        saveLabel: s.tr('verify'),
        maxHeightFactor: 0.78,
        forceFill: false,
        body: (ctx, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              s.tr('totp_setup_hint'),
              style: const TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
            if (otpauthUrl.isNotEmpty) ...[
              const SizedBox(height: 12),
              Center(
                child: QrImageView(
                  data: otpauthUrl,
                  size: 168,
                  backgroundColor: LaniOcean.surface,
                ),
              ),
              const SizedBox(height: 10),
              LaniSecondaryButton(
                label: s.tr('totp_open_authenticator'),
                onPress: () async {
                  final uri = Uri.tryParse(otpauthUrl);
                  if (uri != null) {
                    await launchUrl(
                      uri,
                      mode: LaunchMode.externalApplication,
                    );
                  }
                },
              ),
              const SizedBox(height: 8),
              LaniSecondaryButton(
                label: s.tr('totp_copy_secret'),
                onPress: () async {
                  await Clipboard.setData(ClipboardData(text: setup.secret));
                  if (ctx.mounted) {
                    showLaniToast(ctx, title: s.tr('copied'));
                  }
                },
              ),
            ],
            const SizedBox(height: 12),
            LaniTextField(
              label: s.tr('otp_code'),
              controller: codeCtrl,
              keyboardType: TextInputType.number,
            ),
          ],
        ),
      );
      if (ok == true && codeCtrl.text.trim().isNotEmpty) {
        await ref.read(authServiceProvider).totpConfirm(codeCtrl.text.trim());
        await ref.read(authProvider.notifier).restore();
        if (mounted) showLaniToast(context, title: s.tr('totp_enabled'));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = ApiErrors.message(e, s.valueOrNull));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _disableTotp() async {
    final s = ref.read(stringsProvider);
    final codeCtrl = TextEditingController();
    final ok = await showLaniConfirmDialog(
      context,
      title: s.tr('totp_disable'),
      message: '',
      confirmLabel: s.tr('confirm'),
      cancelLabel: s.tr('cancel'),
      fieldLabel: s.tr('otp_code'),
      fieldController: codeCtrl,
    );
    if (ok != true || codeCtrl.text.trim().isEmpty) return;
    setState(() => _saving = true);
    try {
      await ref.read(authServiceProvider).totpDisable(code: codeCtrl.text.trim());
      await ref.read(authProvider.notifier).restore();
      if (mounted) showLaniToast(context, title: s.tr('totp_disabled'));
    } catch (e) {
      if (mounted) {
        setState(() => _error = ApiErrors.message(e, s.valueOrNull));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final buyer = ref.watch(authProvider).buyer;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    return LaniPage(
      nested: true,
      childPad: false,
      title: Text(s.tr('edit_profile')),
      child: Column(
        children: [
          Expanded(
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              children: [
                LaniStagger(
                  step: const Duration(milliseconds: 45),
                  children: [
                LaniPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Column(
                          children: [
                            Stack(
                              alignment: AlignmentDirectional.bottomEnd,
                              children: [
                                CircleAvatar(
                                  radius: 48,
                                  backgroundColor: LaniColors.primarySoft,
                                  child: ProfileAvatar(
                                    source: buyer?.avatarDisplaySource ?? '',
                                    nameFallback: buyer?.name ?? _name.text,
                                    size: 96,
                                  ),
                                ),
                                LaniPrimaryIconButton(
                                  icon: FLucideIcons.camera,
                                  size: 34,
                                  iconSize: 18,
                                  busy: _pickingAvatar,
                                  onPress: (_saving || _pickingAvatar)
                                      ? null
                                      : _pickAvatar,
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            LaniSpringTap(
                              enabled: !(_saving || _pickingAvatar),
                              onTap: _pickAvatar,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Text(
                                  s.tr('profile_change_photo'),
                                  style: const TextStyle(
                                    color: Theme.of(context).colorScheme.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      LaniTextField(
                        label: s.tr('supplier_apply_contact'),
                        controller: _name,
                      ),
                      const SizedBox(height: 12),
                      IntlPhoneField(
                        controller: _phone,
                        iraqOnly: true,
                        label: s.tr('supplier_apply_phone'),
                      ),
                      const SizedBox(height: 12),
                      LaniTextField(
                        label: s.tr('supplier_apply_email'),
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: LaniSpringTap(
                          onTap: () {
                            LaniMotion.lightHaptic();
                            setState(() {
                              _changingPassword = !_changingPassword;
                              if (!_changingPassword) {
                                _currentPassword.clear();
                                _password.clear();
                                _confirmPassword.clear();
                              }
                            });
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Text(
                              _changingPassword
                                  ? s.tr('profile_cancel')
                                  : s.tr('profile_change_password'),
                              style: const TextStyle(
                                color: Theme.of(context).colorScheme.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (_changingPassword) ...[
                        const SizedBox(height: 8),
                        LaniTextField(
                          label: s.tr('profile_current_password'),
                          controller: _currentPassword,
                          obscure: true,
                        ),
                        const SizedBox(height: 12),
                        LaniTextField(
                          label: s.tr('profile_new_password'),
                          hint: s.tr('profile_new_password_hint'),
                          controller: _password,
                          obscure: true,
                        ),
                        const SizedBox(height: 12),
                        LaniTextField(
                          label: s.tr('profile_confirm_password'),
                          controller: _confirmPassword,
                          obscure: true,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                LaniPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        s.tr('totp_title'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        buyer?.mfaEnabled == true
                            ? s.tr('totp_enabled')
                            : s.tr('totp_disabled'),
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 12),
                      buyer?.mfaEnabled == true
                          ? LaniDestructiveButton(
                              label: s.tr('totp_disable'),
                              onPress: _saving ? null : _disableTotp,
                            )
                          : LaniPrimaryButton(
                              label: s.tr('totp_enable'),
                              onPress: _saving ? null : _setupTotp,
                            ),
                    ],
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: const TextStyle(
                      color: LaniColors.danger,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 12 + safeBottom + keyboard),
            child: LaniPrimaryButton(
              label: _saving ? s.tr('saving') : s.tr('save_profile'),
              onPress: _saving ? null : _save,
            ),
          ),
        ],
      ),
    );
  }
}
