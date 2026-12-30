import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/core/utils/role_labels.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/models/catalog_extra.dart';
import 'package:lanicenter_supplier/models/staff_user.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/services/passkey_ceremony.dart';
import 'package:lanicenter_supplier/widgets/async_body.dart';
import 'package:lanicenter_supplier/widgets/intl_phone_field.dart';
import 'package:lanicenter_supplier/widgets/otp_channel_picker.dart';
import 'package:lanicenter_supplier/widgets/seller_top_bar.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

final sessionsProvider = FutureProvider.autoDispose<List<LoginSession>>((ref) {
  return ref.watch(authServiceProvider).listSessions();
});

final passkeysProvider = FutureProvider.autoDispose<List<PasskeyItem>>((ref) {
  return ref.watch(authServiceProvider).listPasskeys();
});

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    return FScaffold(
      header: SellerTopBar(
        showBack: true,
        title: strings.tr('account'),
      ),
      childPad: false,
      child: const AccountBody(),
    );
  }
}

/// Account form content — used by [/account] and Settings → Profile tab.
class AccountBody extends ConsumerStatefulWidget {
  const AccountBody({
    super.key,
    this.embedded = false,
  });

  /// When true, skips its own [ListView] so a parent scroll view can host it.
  final bool embedded;

  @override
  ConsumerState<AccountBody> createState() => _AccountBodyState();
}

class _AccountBodyState extends ConsumerState<AccountBody> {
  late final TextEditingController _name;
  late final TextEditingController _email;
  late final IntlPhoneController _phone;
  late final TextEditingController _username;
  bool _busy = false;
  String? _phoneChallengeId;

  @override
  void initState() {
    super.initState();
    final u = ref.read(authProvider).user;
    _name = TextEditingController(text: u?.name ?? '');
    _email = TextEditingController(text: u?.email ?? '');
    _phone = IntlPhoneController(initialFull: u?.phoneNumber ?? '');
    _username = TextEditingController(text: u?.username ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _username.dispose();
    super.dispose();
  }

  Future<void> _save({String? phoneCode}) async {
    final strings = ref.read(stringsProvider);
    if (_name.text.trim().isEmpty) {
      ApiErrors.showMessage(context, strings.tr('validation_name'));
      return;
    }
    setState(() => _busy = true);
    try {
      final user = await ref.read(authServiceProvider).updateAccount(
            name: _name.text.trim(),
            email: _email.text.trim(),
            phoneNumber: _phone.fullDigits,
            username: _username.text.trim().isEmpty
                ? null
                : _username.text.trim(),
            phoneChallengeId: _phoneChallengeId,
            phoneCode: phoneCode,
          );
      ref.read(authProvider.notifier).setUser(user);
      _phoneChallengeId = null;
      if (mounted) {
        ApiErrors.showMessage(context, strings.tr('saved'));
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changeAvatar() async {
    final strings = ref.read(stringsProvider);
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      imageQuality: 88,
    );
    if (file == null) return;
    setState(() => _busy = true);
    try {
      final bytes = await file.readAsBytes();
      final dataUrl = 'data:image/jpeg;base64,${base64Encode(bytes)}';
      final user = await ref.read(authServiceProvider).updateAccount(
            name: _name.text.trim(),
            email: _email.text.trim(),
            phoneNumber: _phone.fullDigits,
            username: _username.text.trim().isEmpty
                ? null
                : _username.text.trim(),
            avatarUrl: dataUrl,
          );
      ref.read(authProvider.notifier).setUser(user);
      if (mounted) {
        ApiErrors.showMessage(context, strings.tr('saved'));
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveProfile() async {
    final user = ref.read(authProvider).user;
    final savedPhone = (user?.phoneNumber ?? '').replaceAll(RegExp(r'\D'), '');
    final nextPhone = _phone.fullDigits.replaceAll(RegExp(r'\D'), '');
    final phoneChanged = nextPhone.isNotEmpty && nextPhone != savedPhone;
    final needsVerify = user != null && !user.phoneVerified && nextPhone.isNotEmpty;
    if (phoneChanged || needsVerify) {
      await _requestPhoneOtpAndSave();
      return;
    }
    await _save();
  }

  Future<void> _changePassword() async {
    final strings = ref.read(stringsProvider);
    final currentCtrl = TextEditingController();
    final nextCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    final ok = await showAppFormSheetSave(
      context: context,
      title: Text(strings.tr('change_password')),
      cancelLabel: strings.tr('cancel'),
      saveLabel: strings.tr('change_password'),
      body: (ctx, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            strings.tr('hint_change_password'),
            style: TextStyle(color: LaniColors.textMuted, height: 1.35),
          ),
          const SizedBox(height: 12),
          LaniTextField(
            controller: currentCtrl,
            obscure: true,
            label: strings.tr('current_password'),
          ),
          const SizedBox(height: 10),
          LaniTextField(
            controller: nextCtrl,
            obscure: true,
            label: strings.tr('new_password'),
          ),
          const SizedBox(height: 10),
          LaniTextField(
            controller: confirmCtrl,
            obscure: true,
            label: strings.tr('confirm_password'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final currentPassword = currentCtrl.text;
    final newPassword = nextCtrl.text;
    final confirmPassword = confirmCtrl.text;
    if (!mounted) return;
    if (currentPassword.isEmpty || newPassword.isEmpty) {
      ApiErrors.showMessage(context, strings.tr('err_password_required'));
      return;
    }
    if (newPassword.length < 6) {
      ApiErrors.showMessage(context, strings.tr('err_password_min_6'));
      return;
    }
    if (newPassword != confirmPassword) {
      ApiErrors.showMessage(context, strings.tr('err_password_mismatch'));
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(authServiceProvider).changePassword(
            currentPassword: currentPassword,
            newPassword: newPassword,
            confirmPassword: confirmPassword,
          );
      if (mounted) {
        ApiErrors.showMessage(context, strings.tr('toast_password_changed'));
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _requestPhoneOtpAndSave() async {
    final strings = ref.read(stringsProvider);
    final phone = _phone.fullDigits;
    if (phone.length < 8) {
      ApiErrors.showMessage(context, strings.tr('err_phone_required'));
      return;
    }
    setState(() => _busy = true);
    try {
      final channel = ref.read(otpChannelProvider);
      final result = await ref.read(authServiceProvider).requestPhoneChange(
            phone,
            provider: channel,
          );
      _phoneChallengeId = result.challengeId;
      if (!mounted) return;

      String? code;
      final codeCtrl = TextEditingController();
      code = await showAppFormSheetValue(
        context: context,
        title: Text(strings.tr('verify_phone')),
        cancelLabel: strings.tr('cancel'),
        saveLabel: strings.tr('verify'),
        value: () => codeCtrl.text.trim(),
        body: (ctx, _) => LaniTextField(
          controller: codeCtrl,
          keyboardType: TextInputType.number,
          label: strings.tr('otp_code'),
        ),
      );
      if (code == null || code.isEmpty) return;
      await _save(phoneCode: code);
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openOtpAuth(String otpauthUrl) async {
    final strings = ref.read(stringsProvider);
    final uri = Uri.tryParse(otpauthUrl);
    if (uri == null) {
      ApiErrors.showMessage(context, strings.tr('totp_open_failed'));
      return;
    }
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        ApiErrors.showMessage(context, strings.tr('totp_open_failed'));
      }
    } catch (_) {
      if (mounted) {
        ApiErrors.showMessage(context, strings.tr('totp_open_failed'));
      }
    }
  }

  Future<void> _setupTotp() async {
    final strings = ref.read(stringsProvider);
    setState(() => _busy = true);
    try {
      final setup = await ref.read(authServiceProvider).totpSetupBegin();
      if (!mounted) return;
      final codeCtrl = TextEditingController();
      final otpauthUrl = setup.otpauthUrl.trim();
      final confirmed = await showAppFormSheetSave(
        context: context,
        title: Text(strings.tr('enable_2fa')),
        cancelLabel: strings.tr('cancel'),
        saveLabel: strings.tr('verify'),
        body: (ctx, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(strings.tr('totp_setup_hint')),
            if (otpauthUrl.isNotEmpty) ...[
              const SizedBox(height: 14),
              Center(
                child: LaniSpringTap(
                  onTap: () => _openOtpAuth(otpauthUrl),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: LaniColors.border),
                    ),
                    child: QrImageView(
                        data: otpauthUrl,
                        version: QrVersions.auto,
                        size: 200,
                        gapless: true,
                        backgroundColor: Colors.white,
                        eyeStyle: const QrEyeStyle(
                          eyeShape: QrEyeShape.square,
                          color: LaniColors.text,
                        ),
                        dataModuleStyle: const QrDataModuleStyle(
                          dataModuleShape: QrDataModuleShape.square,
                          color: LaniColors.text,
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              LaniPrimaryButton(
                label: strings.tr('totp_open_authenticator'),
                onPress: () => _openOtpAuth(otpauthUrl),
              ),
              const SizedBox(height: 8),
              LaniOutlineButton(
                label: strings.tr('totp_copy_link'),
                onPress: () async {
                  await Clipboard.setData(ClipboardData(text: otpauthUrl));
                  if (ctx.mounted) {
                    ApiErrors.showMessage(ctx, strings.tr('copied'));
                  }
                },
              ),
              const SizedBox(height: 10),
              Text(
                strings.tr('totp_manual_link'),
                style: TextStyle(
                  fontSize: 12.5,
                  color: LaniColors.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              LaniSpringTap(
                onTap: () => _openOtpAuth(otpauthUrl),
                child: Text(
                  otpauthUrl,
                  style: TextStyle(
                    fontSize: 12,
                    color: LaniColors.primary,
                    decoration: TextDecoration.underline,
                    decorationColor: LaniColors.primary,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            SelectableText(
              setup.secret,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 15),
            ),
            LaniSpringTap(
              onTap: () async {
                await Clipboard.setData(ClipboardData(text: setup.secret));
                if (ctx.mounted) {
                  ApiErrors.showMessage(ctx, strings.tr('copied'));
                }
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  strings.tr('copy_secret'),
                  style: const TextStyle(
                    color: LaniColors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            LaniTextField(
              controller: codeCtrl,
              keyboardType: TextInputType.number,
              label: strings.tr('verify_2fa'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      await ref.read(authServiceProvider).totpSetupConfirm(codeCtrl.text.trim());
      final me = await ref.read(authServiceProvider).me();
      if (me != null) ref.read(authProvider.notifier).setUser(me);
      if (mounted) {
        ApiErrors.showMessage(context, strings.tr('saved'));
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disableTotp() async {
    final strings = ref.read(stringsProvider);
    final codeCtrl = TextEditingController();
    final code = await showAppFormSheetValue(
      context: context,
      title: Text(strings.tr('disable_2fa')),
      cancelLabel: strings.tr('cancel'),
      saveLabel: strings.tr('verify'),
      value: () => codeCtrl.text.trim(),
      body: (ctx, _) => LaniTextField(
        controller: codeCtrl,
        keyboardType: TextInputType.number,
        label: strings.tr('verify_2fa'),
      ),
    );
    if (code == null || code.isEmpty) return;
    setState(() => _busy = true);
    try {
      await ref.read(authServiceProvider).totpDisable(code);
      final me = await ref.read(authServiceProvider).me();
      if (me != null) ref.read(authProvider.notifier).setUser(me);
      if (mounted) {
        ApiErrors.showMessage(context, strings.tr('saved'));
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addPasskey(String? attachment) async {
    final strings = ref.read(stringsProvider);
    final defaultLabel = attachment == 'cross-platform'
        ? strings.tr('passkey_label_security_key')
        : strings.tr('passkey_label_device');
    final labelCtrl = TextEditingController(text: defaultLabel);
    final label = await showAppFormSheetValue(
      context: context,
      title: Text(strings.tr('add_passkey')),
      cancelLabel: strings.tr('cancel'),
      saveLabel: strings.tr('continue'),
      value: () => labelCtrl.text.trim(),
      body: (ctx, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            attachment == 'cross-platform'
                ? strings.tr('passkey_hint_usb_nfc')
                : attachment == 'platform'
                    ? strings.tr('passkey_hint_device')
                    : strings.tr('passkey_hint_any'),
            style: TextStyle(color: LaniColors.textSecondary, height: 1.35),
          ),
          const SizedBox(height: 12),
          LaniTextField(
            controller: labelCtrl,
            label: strings.tr('passkey_name'),
          ),
        ],
      ),
    );
    if (label == null) return;
    setState(() => _busy = true);
    try {
      Future<Map<String, dynamic>> enroll(String? attach) async {
        final options = await ref.read(authServiceProvider).beginPasskeyEnroll(
              authenticatorAttachment: attach,
            );
        return PasskeyCeremony.register(options);
      }

      Map<String, dynamic> credential;
      try {
        // Forcing authenticatorAttachment=platform often yields Android
        // TYPE_NOT_ALLOWED on this phone; unconstrained create still prefers it.
        final prefer =
            attachment == 'platform' ? null : attachment;
        credential = await enroll(prefer);
      } catch (e) {
        if (attachment != null &&
            PasskeyCeremony.describeError(e) == 'no_create') {
          credential = await enroll(null);
        } else {
          rethrow;
        }
      }
      await ref.read(authServiceProvider).finishPasskeyEnroll(
            credential: credential,
            label: label.isEmpty ? defaultLabel : label,
          );
      ref.invalidate(passkeysProvider);
      if (mounted) {
        ApiErrors.showMessage(context, strings.tr('passkey_added'));
      }
    } catch (e) {
      if (!mounted) return;
      final kind = PasskeyCeremony.describeError(e);
      if (kind == 'cancelled') {
        ApiErrors.showMessage(context, strings.tr('passkey_cancelled'));
      } else if (kind == 'domain') {
        ApiErrors.showMessage(context, strings.tr('passkey_domain_error'));
      } else if (kind == 'unsupported') {
        ApiErrors.showMessage(context, strings.tr('passkey_unsupported'));
      } else if (kind == 'google' || kind == 'sync') {
        ApiErrors.showMessage(context, strings.tr('passkey_google_required'));
      } else if (kind == 'no_create') {
        ApiErrors.showMessage(context, strings.tr('passkey_no_create'));
      } else if (kind == 'channel' ||
          e.toString().contains('channel-error') ||
          e.toString().contains('Unable to establish connection on channel')) {
        ApiErrors.showMessage(context, strings.tr('passkey_channel_error'));
      } else {
        ApiErrors.showSnack(context, ref, e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showAddPasskeySheet() {
    final strings = ref.read(stringsProvider);
    showLaniSheet<void>(
      context: context,
      framed: false,
      builder: (ctx) => LaniSheetFrame(
        title: strings.tr('add_passkey'),
        onClose: () => Navigator.pop(ctx),
        padding: EdgeInsets.zero,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                strings.tr('passkey_choose_method'),
                style: TextStyle(color: LaniColors.textSecondary, height: 1.35),
              ),
            ),
            LaniTgCell(
              title: strings.tr('passkey_method_any'),
              subtitle: strings.tr('passkey_hint_any'),
              leading: Icon(FLucideIcons.fingerprint, color: LaniColors.primary),
              onTap: () {
                Navigator.pop(ctx);
                _addPasskey(null);
              },
            ),
            LaniTgCell(
              title: strings.tr('passkey_method_device'),
              subtitle: strings.tr('passkey_hint_device'),
              leading: Icon(FLucideIcons.smartphone, color: LaniColors.primary),
              onTap: () {
                Navigator.pop(ctx);
                _addPasskey('platform');
              },
            ),
            LaniTgCell(
              title: strings.tr('passkey_method_usb_nfc'),
              subtitle: strings.tr('passkey_hint_usb_nfc'),
              leading: Icon(FLucideIcons.usb, color: LaniColors.primary),
              showDivider: false,
              onTap: () {
                Navigator.pop(ctx);
                _addPasskey('cross-platform');
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deletePasskey(PasskeyItem item) async {
    final strings = ref.read(stringsProvider);
    final ok = await showLaniConfirmSheet(
      context: context,
      title: strings.tr('passkey'),
      message: strings.tr('confirm_passkey_remove'),
      confirmLabel: strings.tr('delete'),
      cancelLabel: strings.tr('cancel'),
      destructive: true,
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(authServiceProvider).deletePasskey(item.id);
      ref.invalidate(passkeysProvider);
      if (mounted) {
        ApiErrors.showMessage(context, strings.tr('saved'));
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _storeRoleLabel(String role) {
    final strings = ref.read(stringsProvider);
    return switch (role) {
      'OWNER' => strings.tr('store_role_owner'),
      'CO_OWNER' => strings.tr('store_role_co_owner'),
      'STAFF' => strings.tr('store_role_staff'),
      _ => role,
    };
  }

  Future<void> _switchStore(String sellerId) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final user = await ref.read(authServiceProvider).switchStore(sellerId);
      ref.read(authProvider.notifier).setUser(user);
      if (!mounted) return;
      context.go('/');
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final user = ref.watch(authProvider).user;
    final sessions = ref.watch(sessionsProvider);
    final passkeys = ref.watch(passkeysProvider);

    final panels = <Widget>[
      LaniPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LaniPanelHeader(
              title: strings.tr('profile'),
              badge: LaniStatusBadge(
                label: user?.storeRole == 'CO_OWNER'
                    ? strings.tr('store_role_co_owner')
                    : user?.storeRole == 'STAFF'
                        ? strings.tr('store_role_staff')
                        : formatSystemRoleLabel(strings, user?.role),
                tone: LaniTone.primary,
              ),
            ),
            if ((user?.stores.length ?? 0) > 1) ...[
              const LaniFieldGap(),
              Text(
                strings.tr('stores'),
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final store in user?.stores ?? const <StaffStore>[])
                    LaniFilterChip(
                      label:
                          '${store.name} · ${_storeRoleLabel(store.storeRole)}',
                      selected: store.active,
                      onSelected: (_) {
                        if (store.active || _busy) return;
                        _switchStore(store.sellerId);
                      },
                    ),
                ],
              ),
            ],
            LaniSpringTap(
              onTap: _busy ? null : _changeAvatar,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      FLucideIcons.camera,
                      size: 18,
                      color: LaniColors.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      strings.tr('change_avatar'),
                      style: const TextStyle(
                        color: LaniColors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const LaniFieldGap(),
            LaniOutlineButton(
              label: strings.tr('kyc_open_verification'),
              onPress: _busy ? null : () => context.push('/kyc'),
            ),
            const LaniFieldGap(),
            LaniTextField(
              controller: _name,
              label: strings.tr('name'),
            ),
            const LaniFieldGap(),
            LaniTextField(
              controller: _email,
              label: strings.tr('email'),
            ),
            const LaniFieldGap(),
            LaniTextField(
              controller: _username,
              label: strings.tr('username'),
            ),
            const LaniFieldGap(),
            if (user?.phoneVerified == true)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: LaniStatusBadge(
                    label: strings.tr('phone_verified'),
                    tone: LaniTone.success,
                  ),
                ),
              ),
            IntlPhoneField(
              controller: _phone,
              label: strings.tr('phone'),
              enabled: !_busy,
            ),
            const SizedBox(height: 12),
            OtpChannelPicker(enabled: !_busy),
            const SizedBox(height: 12),
            LaniPrimaryButton(
              label: strings.tr('save'),
              onPress: _busy ? null : _saveProfile,
            ),
            if (user != null && !user.phoneVerified) ...[
              const SizedBox(height: 8),
              LaniOutlineButton(
                label: strings.tr('phone_verify_cta'),
                onPress: _busy ? null : _requestPhoneOtpAndSave,
              ),
            ],
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                strings.tr('account_save_hint'),
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  color: LaniColors.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      LaniTgSection(
        header: strings.tr('security'),
        children: [
          LaniTgCell(
            title: strings.tr('change_password'),
            subtitle: strings.tr('hint_change_password'),
            showDivider: true,
            onTap: _busy ? null : _changePassword,
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: laniToneBg(LaniTone.primary),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                FLucideIcons.lock,
                color: laniToneFg(LaniTone.primary),
                size: 20,
              ),
            ),
          ),
          LaniTgCell(
            title: strings.tr('authenticator_2fa'),
            subtitle: user?.mfaEnabled == true
                ? strings.tr('enabled')
                : strings.tr('disabled'),
            showDivider: true,
            onTap: _busy
                ? null
                : (user?.mfaEnabled == true ? _disableTotp : _setupTotp),
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: laniToneBg(
                  user?.mfaEnabled == true
                      ? LaniTone.success
                      : LaniTone.muted,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                user?.mfaEnabled == true
                    ? FLucideIcons.badgeCheck
                    : FLucideIcons.shield,
                color: laniToneFg(
                  user?.mfaEnabled == true
                      ? LaniTone.success
                      : LaniTone.muted,
                ),
                size: 20,
              ),
            ),
            trailing: Text(
              user?.mfaEnabled == true
                  ? strings.tr('disable_2fa')
                  : strings.tr('enable_2fa'),
              style: const TextStyle(
                color: LaniColors.primary,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ),
          LaniTgCell(
            title: strings.tr('add_passkey'),
            subtitle: strings.tr('passkey_choose_method'),
            showDivider: passkeys.maybeWhen(
              data: (list) => list.isNotEmpty,
              orElse: () => false,
            ),
            onTap: _busy ? null : _showAddPasskeySheet,
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: laniToneBg(LaniTone.primary),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                FLucideIcons.keyRound,
                color: laniToneFg(LaniTone.primary),
                size: 20,
              ),
            ),
          ),
          passkeys.when(
            data: (list) {
              if (list.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                  child: Text(
                    strings.tr('passkey_empty'),
                    style: TextStyle(
                      color: LaniColors.textMuted,
                      height: 1.35,
                    ),
                  ),
                );
              }
              return Column(
                children: [
                  for (var i = 0; i < list.length; i++)
                    LaniTgCell(
                      title: list[i].label.isEmpty
                          ? strings.tr('passkey')
                          : list[i].label,
                      subtitle: [
                        if (list[i].deviceType.isNotEmpty) list[i].deviceType,
                        if (list[i].createdAt != null)
                          list[i].createdAt!.toLocal().toString(),
                      ].join(' · '),
                      showDivider: i < list.length - 1,
                      leading: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: laniToneBg(LaniTone.primary),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          FLucideIcons.keyRound,
                          color: laniToneFg(LaniTone.primary),
                          size: 20,
                        ),
                      ),
                      trailing: LaniBarIcon(
                        tooltip: strings.tr('delete'),
                        icon: FLucideIcons.trash2,
                        color: LaniColors.danger,
                        onTap: _busy ? null : () => _deletePasskey(list[i]),
                      ),
                    ),
                ],
              );
            },
            loading: () => const LaniRowSkeleton(
              rows: 2,
              padding: EdgeInsets.symmetric(vertical: 12),
            ),
            error: (e, _) => Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: Text(
                ApiErrors.message(e, strings.valueOrNull),
                style: TextStyle(color: LaniColors.danger),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      LaniTgSection(
        header: strings.tr('sessions'),
        children: [
          LaniTgCell(
            title: strings.tr('revoke_other_sessions'),
            showDivider: sessions.maybeWhen(
              data: (list) => list.isNotEmpty,
              orElse: () => false,
            ),
            onTap: _busy
                ? null
                : () async {
                    try {
                      await ref.read(authServiceProvider).revokeOtherSessions();
                      ref.invalidate(sessionsProvider);
                      if (context.mounted) {
                        ApiErrors.showMessage(context, strings.tr('saved'));
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ApiErrors.showSnack(context, ref, e);
                      }
                    }
                  },
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: laniToneBg(LaniTone.warning),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                FLucideIcons.logOut,
                color: laniToneFg(LaniTone.warning),
                size: 20,
              ),
            ),
          ),
          sessions.when(
            data: (list) {
              if (list.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                  child: Text(
                    strings.tr('empty'),
                    style: TextStyle(color: LaniColors.textMuted),
                  ),
                );
              }
              String formatWhen(DateTime? at) {
                if (at == null) return '';
                final local = at.toLocal();
                final y = local.year.toString().padLeft(4, '0');
                final m = local.month.toString().padLeft(2, '0');
                final d = local.day.toString().padLeft(2, '0');
                final hh = local.hour.toString().padLeft(2, '0');
                final mm = local.minute.toString().padLeft(2, '0');
                return '$y-$m-$d $hh:$mm';
              }

              return Column(
                children: [
                  for (var i = 0; i < list.length; i++)
                    LaniTgCell(
                      title: list[i].isCurrent
                          ? strings.tr('current_session_label')
                          : (list[i].device.isEmpty ? '—' : list[i].device),
                      subtitle: [
                        if (list[i].isCurrent && list[i].device.isNotEmpty)
                          list[i].device,
                        if (list[i].location.isNotEmpty &&
                            list[i].location != 'Unknown')
                          list[i].location
                        else if (list[i].location == 'Unknown')
                          strings.tr('location_unknown'),
                        if (list[i].ipAddress.isNotEmpty) list[i].ipAddress,
                        formatWhen(list[i].at),
                      ]
                          .where((e) => e.toString().trim().isNotEmpty)
                          .join(' · '),
                      showDivider: i < list.length - 1,
                      leading: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: laniToneBg(
                            list[i].isCurrent
                                ? LaniTone.primary
                                : LaniTone.muted,
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          list[i].isCurrent
                              ? FLucideIcons.smartphone
                              : FLucideIcons.history,
                          color: laniToneFg(
                            list[i].isCurrent
                                ? LaniTone.primary
                                : LaniTone.muted,
                          ),
                          size: 20,
                        ),
                      ),
                      trailing: list[i].isCurrent
                          ? LaniStatusBadge(
                              label: strings.tr('current_session'),
                              tone: LaniTone.success,
                            )
                          : const SizedBox.shrink(),
                    ),
                ],
              );
            },
            loading: () => const LaniRowSkeleton(
              rows: 2,
              padding: EdgeInsets.symmetric(vertical: 12),
            ),
            error: (e, _) => Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: Text(
                ApiErrors.message(e, strings.valueOrNull),
                style: TextStyle(color: LaniColors.danger),
              ),
            ),
          ),
        ],
      ),
    ];

    if (widget.embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: panels,
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: panels,
    );
  }
}
