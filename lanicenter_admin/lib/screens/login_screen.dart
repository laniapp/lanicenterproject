import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/services/platform_auth_service.dart';
import 'package:lanicenter_admin/widgets/iraq_phone_field.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _phone = TextEditingController();
  final _otp = TextEditingController();
  final _totp = TextEditingController();
  bool _busy = false;
  bool _phoneMode = false;
  bool _otpSent = false;
  bool _mfaStep = false;
  static const _channel = 'whatsapp';
  String? _phoneMfaToken;
  String? _error;
  String? _debugHint;

  @override
  void dispose() {
    _email.dispose();
    _pass.dispose();
    _phone.dispose();
    _otp.dispose();
    _totp.dispose();
    super.dispose();
  }

  Future<void> _submitPassword() async {
    final s = ref.read(stringsProvider).valueOrNull;
    setState(() {
      _busy = true;
      _error = null;
    });

    if (!_mfaStep) {
      if (_email.text.trim().isEmpty) {
        setState(() {
          _busy = false;
          _error = s?.tr('validation_email');
        });
        return;
      }
      if (_pass.text.isEmpty) {
        setState(() {
          _busy = false;
          _error = s?.tr('validation_password');
        });
        return;
      }
    } else if (_totp.text.trim().length < 6) {
      setState(() {
        _busy = false;
        _error = s?.tr('validation_2fa') ?? 'Enter authenticator code';
      });
      return;
    }

    try {
      await ref.read(authProvider.notifier).login(
            _email.text.trim(),
            _pass.text,
            totpCode: _mfaStep ? _totp.text.trim() : null,
          );
      if (mounted) context.go('/');
    } on MfaRequiredException {
      setState(() {
        _mfaStep = true;
        _error = null;
      });
    } catch (e) {
      setState(() => _error = ApiErrors.message(e, s));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitPhone() async {
    final s = ref.read(stringsProvider).valueOrNull;
    final phone = iraqFullDigits(_phone.text);
    if (!iraqNationalOk(_phone.text)) {
      setState(() => _error = s?.tr('err_phone_required') ?? 'Phone required');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _debugHint = null;
    });
    try {
      if (_mfaStep && (_phoneMfaToken ?? '').isNotEmpty) {
        await ref.read(authProvider.notifier).completePhoneMfa(
              mfaToken: _phoneMfaToken!,
              code: _totp.text.trim(),
            );
        if (mounted) context.go('/');
        return;
      }

      if (_otpSent) {
        final result = await ref.read(authProvider.notifier).loginWithPhone(
              phone: phone,
              provider: _channel,
              smsCode: _otp.text.trim(),
              totpCode: _mfaStep ? _totp.text.trim() : null,
            );
        if (result.user != null) {
          if (mounted) context.go('/');
          return;
        }
        if (result.requires2FA) {
          setState(() {
            _mfaStep = true;
            _phoneMfaToken = result.mfaToken;
          });
          return;
        }
        return;
      }

      final result = await ref.read(authProvider.notifier).loginWithPhone(
            phone: phone,
            provider: _channel,
          );
      if (result.user != null) {
        if (mounted) context.go('/');
        return;
      }
      if (result.requires2FA) {
        setState(() {
          _mfaStep = true;
          _phoneMfaToken = result.mfaToken;
        });
      }
    } on PhoneOtpPending catch (e) {
      setState(() {
        _otpSent = true;
        if (kDebugMode && (e.start.debugCode ?? '').isNotEmpty) {
          _debugHint = e.start.debugCode;
          _otp.text = e.start.debugCode!;
        }
      });
    } catch (e) {
      setState(() => _error = ApiErrors.message(e, s));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final stringsAsync = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    final theme = Theme.of(context);
    final pendingError = _error;
    if (pendingError != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _error != pendingError) return;
        showLaniErrorToast(context, pendingError);
        setState(() => _error = null);
      });
    }

    return FScaffold(
      childPad: false,
      child: ColoredBox(
        color: context.theme.colors.background,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Align(
                  alignment: Alignment.centerLeft,
                  child: LaniBrandWordmark(
                    height: 32,
                    maxWidth: 180,
                    brand: LaniAppBrand.staff,
                    color: LaniStaff.primary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  stringsAsync.tr('tagline'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: context.theme.colors.mutedForeground,
                  ),
                ),
                const SizedBox(height: 18),
                if (!_mfaStep) ...[
                  Row(
                    children: [
                      Expanded(
                        child: LaniSelectChip(
                          expand: true,
                          label: stringsAsync.tr('password'),
                          selected: !_phoneMode,
                          leading: const Icon(FLucideIcons.keyRound),
                          onTap: () {
                            if (_busy) return;
                            setState(() {
                              _phoneMode = false;
                              _error = null;
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: LaniSelectChip(
                          expand: true,
                          label: stringsAsync.tr('phone'),
                          selected: _phoneMode,
                          leading: const Icon(FLucideIcons.smartphone),
                          onTap: () {
                            if (_busy) return;
                            setState(() {
                              _phoneMode = true;
                              _otpSent = false;
                              _error = null;
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                Expanded(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                          if (_mfaStep) ...[
                            Text(
                              stringsAsync.tr('totp_login_hint'),
                              style: theme.textTheme.bodySmall,
                            ),
                            const SizedBox(height: LaniTokens.space3),
                            LaniTextField(
                              controller: _totp,
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) {
                                if (!_busy) {
                                  _phoneMode ? _submitPhone() : _submitPassword();
                                }
                              },
                              label: stringsAsync.tr('otp_code'),
                            ),
                          ] else if (_phoneMode) ...[
                            IraqPhoneField(
                              controller: _phone,
                              enabled: !_otpSent,
                              label: stringsAsync.tr('phone'),
                            ),
                            const SizedBox(height: LaniTokens.space3),
                            Text(
                              stringsAsync.tr('login_otp_hint'),
                              style: theme.textTheme.bodySmall,
                            ),
                            if (_otpSent) ...[
                              const SizedBox(height: LaniTokens.space3),
                              LaniTextField(
                                controller: _otp,
                                keyboardType: TextInputType.number,
                                textInputAction: TextInputAction.done,
                                onSubmitted: (_) {
                                  if (!_busy) _submitPhone();
                                },
                                label: stringsAsync.tr('otp_code'),
                              ),
                              if (_debugHint != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    'debug: $_debugHint',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ),
                            ],
                          ] else ...[
                            LaniTextField(
                              controller: _email,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              label: stringsAsync.tr('email'),
                            ),
                            const SizedBox(height: LaniTokens.space3),
                            LaniTextField(
                              controller: _pass,
                              obscure: true,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) {
                                if (!_busy) _submitPassword();
                              },
                              label: stringsAsync.tr('password'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                LaniPrimaryButton(
                  onPress: _busy
                      ? null
                      : (_phoneMode ? _submitPhone : _submitPassword),
                  label: _mfaStep || (_phoneMode && _otpSent)
                      ? stringsAsync.tr('verify')
                      : stringsAsync.tr('continue_btn'),
                ),
                if (_mfaStep || (_phoneMode && _otpSent)) ...[
                  const SizedBox(height: 8),
                  LaniOutlineButton(
                    label: stringsAsync.tr('back'),
                    onPress: _busy
                        ? null
                        : () => setState(() {
                              _mfaStep = false;
                              _otpSent = false;
                              _phoneMfaToken = null;
                              _otp.clear();
                              _totp.clear();
                              _debugHint = null;
                            }),
                  ),
                ],
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final l in AppLang.picker)
                      LaniSelectChip(
                        label: l.nativeLabel,
                        selected: lang == l,
                        onTap: () =>
                            ref.read(localeProvider.notifier).setLang(l),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
