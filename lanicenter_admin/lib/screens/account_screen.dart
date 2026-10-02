import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lani_kyant_glass/lani_kyant_glass.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _setupTotp() async {
    LaniMotion.lightHaptic();
    final s = ref.read(stringsProvider).valueOrNull;
    setState(() => _busy = true);
    try {
      final setup = await ref.read(platformApiProvider).totpSetup();
      if (!mounted) return;
      final codeCtrl = TextEditingController();
      final otpauthUrl =
          '${setup['otpauthUrl'] ?? setup['uri'] ?? ''}'.trim();
      final secret = '${setup['secret'] ?? ''}';
      final ok = await showAppFormSheetSave(
        context: context,
        title: Text(s?.tr('totp_enable') ?? 'Enable authenticator'),
        cancelLabel: s?.tr('cancel') ?? 'Cancel',
        saveLabel: s?.tr('verify') ?? 'Verify',
        body: (ctx, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              s?.tr('totp_setup_hint') ??
                  'Scan the QR code, then enter the 6-digit code.',
            ),
            if (otpauthUrl.isNotEmpty) ...[
              const SizedBox(height: 12),
              Center(
                child: QrImageView(
                  data: otpauthUrl,
                  size: 180,
                  backgroundColor: Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              LaniPrimaryButton(
                label: s?.tr('totp_open_authenticator') ?? 'Open authenticator',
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
            ],
            if (secret.isNotEmpty) ...[
              const SizedBox(height: 8),
              SelectableText('${s?.tr('secret_prefix') ?? 'Secret:'} $secret'),
              LaniOutlineButton(
                label: s?.tr('totp_copy_secret') ?? 'Copy secret',
                onPress: () async {
                  await Clipboard.setData(ClipboardData(text: secret));
                },
              ),
            ],
            const SizedBox(height: 8),
            LaniTextField(
              controller: codeCtrl,
              keyboardType: TextInputType.number,
              label: s?.tr('otp_code') ?? 'Authenticator code',
            ),
          ],
        ),
      );
      if (ok == true && codeCtrl.text.trim().isNotEmpty) {
        await ref.read(platformApiProvider).totpConfirm(codeCtrl.text.trim());
        await ref.read(authProvider.notifier).refreshUser();
        if (mounted) {
          ApiErrors.showMessage(context, s?.tr('toast_saved') ?? 'Saved');
        }
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disableTotp() async {
    LaniMotion.lightHaptic();
    final s = ref.read(stringsProvider).valueOrNull;
    final pwd = TextEditingController();
    final code = TextEditingController();
    final ok = await showAppFormSheetSave(
      context: context,
      title: Text(s?.tr('totp_disable') ?? 'Disable TOTP'),
      cancelLabel: s?.tr('cancel') ?? 'Cancel',
      saveLabel: s?.tr('save') ?? 'Save',
      body: (ctx, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LaniTextField(
            controller: pwd,
            obscure: true,
            label: s?.tr('current_password') ?? 'Password',
          ),
          const SizedBox(height: 8),
          LaniTextField(
            controller: code,
            keyboardType: TextInputType.number,
            label: s?.tr('totp_code') ?? 'Code',
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(platformApiProvider).totpDisable(
            password: pwd.text,
            code: code.text.trim(),
          );
      await ref.read(authProvider.notifier).refreshUser();
      if (mounted) {
        ApiErrors.showMessage(context, s?.tr('toast_saved') ?? 'Saved');
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changePassword() async {
    LaniMotion.lightHaptic();
    final s = ref.read(stringsProvider).valueOrNull;
    if (_current.text.isEmpty || _next.text.isEmpty) {
      ApiErrors.showMessage(
        context,
        s?.tr('validation_password') ?? 'Password',
      );
      return;
    }
    if (_next.text != _confirm.text) {
      ApiErrors.showMessage(
        context,
        s?.tr('validation_password_match') ?? 'Mismatch',
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(authServiceProvider).changePassword(
            currentPassword: _current.text,
            newPassword: _next.text,
          );
      _current.clear();
      _next.clear();
      _confirm.clear();
      if (mounted) {
        ApiErrors.showMessage(
          context,
          s?.tr('toast_password_changed') ?? 'Changed',
        );
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    final user = ref.watch(authProvider).user;
    final colors = context.theme.colors;

    return AdminPage(
      title: strings.tr('account'),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          if (user != null)
            LaniTgSection(
                header: strings.tr('signed_in_as'),
                children: [
                  LaniTgCell(
                    leading: Icon(
                      FLucideIcons.user,
                      color: colors.mutedForeground,
                      size: 22,
                    ),
                    title: user.name,
                    subtitle:
                        '${user.email}\n${strings.tr('platform_role')}: ${user.role}',
                    trailing: const SizedBox.shrink(),
                    showDivider: false,
                  ),
                ],
              ),
          LaniTgSection(
              header: strings.tr('language'),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                  child: LaniChoiceGroup(
                    children: [
                      for (final l in AppLang.picker)
                        LaniFilterChip(
                          label: l.nativeLabel,
                          selected: lang == l,
                          onSelected: (_) {
                            LaniMotion.lightHaptic();
                            ref.read(localeProvider.notifier).setLang(l);
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ),
          if (user != null)
            LaniTgSection(
                header: strings.tr('totp_title'),
                children: [
                  LaniTgCell(
                    title: user.mfaEnabled
                        ? strings.tr('totp_enabled')
                        : strings.tr('totp_disabled'),
                    onTap: _busy
                        ? null
                        : (user.mfaEnabled ? _disableTotp : _setupTotp),
                    trailing: Text(
                      user.mfaEnabled
                          ? strings.tr('totp_disable')
                          : strings.tr('totp_enable'),
                      style: TextStyle(
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    showDivider: false,
                  ),
                ],
              ),
          LaniTgSection(
              header: strings.tr('change_password'),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        LaniTextField(
                          controller: _current,
                          obscure: true,
                          label: strings.tr('current_password'),
                        ),
                        const SizedBox(height: 8),
                        LaniTextField(
                          controller: _next,
                          obscure: true,
                          label: strings.tr('new_password'),
                        ),
                        const SizedBox(height: 8),
                        LaniTextField(
                          controller: _confirm,
                          obscure: true,
                          label: strings.tr('confirm_password'),
                        ),
                        const SizedBox(height: 12),
                        LaniPrimaryButton(
                          onPress: _busy ? null : _changePassword,
                          label: strings.tr('save'),
                        ),
                        if (_busy) ...[
                          const SizedBox(height: 10),
                          const Center(
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: FCircularProgress(),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 8),
          LaniTgSection(
            header: 'Liquid Glass',
            children: [
              LaniTgCell(
                title: 'Liquid Glass Lab',
                subtitle: 'Kyant catalog — buttons, tabs, settings',
                onTap: () async {
                  LaniMotion.lightHaptic();
                  await LaniGlassLabLauncher.open();
                },
                showDivider: false,
              ),
            ],
          ),
          const SizedBox(height: 8),
          LaniSpringButton(
            expand: true,
            icon: FLucideIcons.logOut,
            label: strings.tr('logout'),
            onPress: () async {
              LaniMotion.lightHaptic();
              await ref.read(authProvider.notifier).logout();
              if (context.mounted) context.go('/login');
            },
          ),
        ],
      ),
    );
  }
}
