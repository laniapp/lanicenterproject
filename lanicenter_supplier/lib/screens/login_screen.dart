import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/models/staff_user.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';

/// Sign-in layout mirrors admin. Phone uses OTPIQ codes (no VerifySpeed).
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _id = TextEditingController();
  final _pass = TextEditingController();
  final _phone = TextEditingController();
  final _otp = TextEditingController();
  final _totp = TextEditingController();
  final _device = TextEditingController();
  bool _busy = false;
  bool _phoneMode = false;
  bool _otpSent = false;
  bool _mfaStep = false;
  bool _deviceStep = false;
  String _channel = 'telegram';
  String? _challengeId;
  String? _error;
  String? _debugHint;

  @override
  void dispose() {
    _id.dispose();
    _pass.dispose();
    _phone.dispose();
    _otp.dispose();
    _totp.dispose();
    _device.dispose();
    super.dispose();
  }

  Future<void> _handleLoginResult(LoginResult result) async {
    if (result.requires2FA) {
      setState(() {
        _challengeId = result.challengeId;
        _mfaStep = true;
        _deviceStep = false;
        _error = null;
      });
      return;
    }
    if (result.requiresDeviceVerification) {
      setState(() {
        _challengeId = result.challengeId;
        _deviceStep = true;
        _mfaStep = false;
        _error = null;
      });
      return;
    }
    if (result.user != null) {
      ref.read(authProvider.notifier).setUser(result.user!);
      if (mounted) context.go('/');
    }
  }

  Future<void> _submitPassword() async {
    final s = ref.read(stringsProvider).valueOrNull;
    setState(() {
      _busy = true;
      _error = null;
    });

    if (_deviceStep) {
      if ((_challengeId ?? '').isEmpty || _device.text.trim().isEmpty) {
        setState(() {
          _busy = false;
          _error = s?.tr('validation_2fa');
        });
        return;
      }
      try {
        final result = await ref.read(authProvider.notifier).verifyDevice(
              _challengeId!,
              _device.text.trim(),
            );
        await _handleLoginResult(result);
      } catch (e) {
        setState(() => _error = ApiErrors.message(e, s));
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      return;
    }

    if (_mfaStep) {
      if ((_challengeId ?? '').isEmpty || _totp.text.trim().length < 6) {
        setState(() {
          _busy = false;
          _error = s?.tr('validation_2fa') ?? 'Enter authenticator code';
        });
        return;
      }
      try {
        final result = await ref.read(authProvider.notifier).verify2fa(
              _challengeId!,
              _totp.text.trim(),
            );
        await _handleLoginResult(result);
      } catch (e) {
        setState(() => _error = ApiErrors.message(e, s));
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      return;
    }

    if (_id.text.trim().isEmpty) {
      setState(() {
        _busy = false;
        _error = s?.tr('validation_identifier');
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

    try {
      final result = await ref.read(authProvider.notifier).login(
            _id.text.trim(),
            _pass.text,
          );
      await _handleLoginResult(result);
    } catch (e) {
      setState(() => _error = ApiErrors.message(e, s));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitPhone() async {
    final s = ref.read(stringsProvider).valueOrNull;
    final phone = _phone.text.trim();
    if (phone.length < 8) {
      setState(() => _error = s?.tr('err_phone_required') ?? 'Phone required');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _debugHint = null;
    });
    try {
      if (_mfaStep && (_challengeId ?? '').isNotEmpty) {
        final result = await ref.read(authProvider.notifier).verify2fa(
              _challengeId!,
              _totp.text.trim(),
            );
        await _handleLoginResult(result);
        return;
      }
      if (_deviceStep && (_challengeId ?? '').isNotEmpty) {
        final result = await ref.read(authProvider.notifier).verifyDevice(
              _challengeId!,
              _device.text.trim(),
            );
        await _handleLoginResult(result);
        return;
      }

      final auth = ref.read(authServiceProvider);

      if (_otpSent || _otp.text.trim().isNotEmpty) {
        final result = await auth.completePhoneLogin(
          phoneNumber: phone,
          code: _otp.text.trim(),
        );
        await _handleLoginResult(result);
        return;
      }

      final started = await auth.startPhoneLogin(
        phoneNumber: phone,
        provider: _channel,
      );
      setState(() {
        _otpSent = true;
        if (kDebugMode && (started.debugCode ?? '').isNotEmpty) {
          _debugHint = started.debugCode;
          _otp.text = started.debugCode!;
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = ApiErrors.message(e, s));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _resetChallenge() {
    setState(() {
      _mfaStep = false;
      _deviceStep = false;
      _otpSent = false;
      _challengeId = null;
      _otp.clear();
      _totp.clear();
      _device.clear();
      _debugHint = null;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final stringsAsync = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    final theme = Theme.of(context);
    final challenge = _mfaStep || _deviceStep;

    return FScaffold(
      childPad: false,
      child: ColoredBox(
        color: context.theme.colors.background,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(LaniSpace.space6),
              child: LaniFadeRise(
                child: Column(
                  children: [
                    const LaniBrandWordmark(
                      height: 44,
                      maxWidth: 220,
                      brand: LaniAppBrand.supplier,
                      color: LaniSupplier.primary,
                    ),
                    const SizedBox(height: LaniSpace.space3),
                    Text(
                      stringsAsync.tr('app_name'),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: context.theme.colors.foreground,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      stringsAsync.tr('tagline'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: context.theme.colors.mutedForeground,
                      ),
                    ),
                    const SizedBox(height: LaniSpace.space8),
                    LaniPanel(
                      padding: const EdgeInsets.all(LaniSpace.space6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            stringsAsync.tr('sign_in'),
                            style: theme.textTheme.titleLarge,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            stringsAsync.tr('login_ops_subtitle'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: context.theme.colors.mutedForeground,
                            ),
                          ),
                          if (!challenge) ...[
                            const SizedBox(height: LaniSpace.space4),
                            Wrap(
                              spacing: 8,
                              children: [
                                LaniFilterChip(
                                  label: stringsAsync.tr('password'),
                                  selected: !_phoneMode,
                                  onSelected: (_) {
                                    if (_busy) return;
                                    setState(() {
                                      _phoneMode = false;
                                      _otpSent = false;
                                      _error = null;
                                    });
                                  },
                                ),
                                LaniFilterChip(
                                  label: stringsAsync.tr('sign_in_with_phone'),
                                  selected: _phoneMode,
                                  onSelected: (_) {
                                    if (_busy) return;
                                    setState(() {
                                      _phoneMode = true;
                                      _error = null;
                                    });
                                  },
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: LaniSpace.space5),
                          if (_deviceStep) ...[
                            Text(
                              stringsAsync.tr('device_verify_hint'),
                              style: theme.textTheme.bodySmall,
                            ),
                            const SizedBox(height: LaniSpace.space3),
                            LaniTextField(
                              controller: _device,
                              keyboardType: TextInputType.number,
                              label: stringsAsync.tr('otp_code'),
                            ),
                          ] else if (_mfaStep) ...[
                            Text(
                              stringsAsync.tr('totp_login_hint'),
                              style: theme.textTheme.bodySmall,
                            ),
                            const SizedBox(height: LaniSpace.space3),
                            LaniTextField(
                              controller: _totp,
                              keyboardType: TextInputType.number,
                              label: stringsAsync.tr('verify_2fa'),
                            ),
                          ] else if (_phoneMode) ...[
                            LaniTextField(
                              controller: _phone,
                              keyboardType: TextInputType.phone,
                              enabled: !_otpSent,
                              label: stringsAsync.tr('phone'),
                            ),
                            const SizedBox(height: LaniSpace.space3),
                            if (!_otpSent) ...[
                              Text(
                                stringsAsync.tr('otp_channel_label'),
                                style: theme.textTheme.labelMedium,
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final id in const [
                                    'telegram',
                                    'whatsapp'
                                  ])
                                    LaniFilterChip(
                                      label: stringsAsync.tr(
                                        id == 'telegram'
                                            ? 'otp_channel_telegram'
                                            : 'otp_channel_whatsapp',
                                      ),
                                      selected: _channel == id,
                                      onSelected: (_) {
                                        if (_busy) return;
                                        setState(() => _channel = id);
                                      },
                                    ),
                                ],
                              ),
                            ],
                            if (_otpSent) ...[
                              const SizedBox(height: LaniSpace.space3),
                              LaniTextField(
                                controller: _otp,
                                keyboardType: TextInputType.number,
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
                              controller: _id,
                              keyboardType: TextInputType.emailAddress,
                              label: stringsAsync.tr('identifier'),
                            ),
                            const SizedBox(height: LaniSpace.space3),
                            LaniTextField(
                              controller: _pass,
                              obscure: true,
                              label: stringsAsync.tr('password'),
                            ),
                          ],
                          if (_error != null) ...[
                            const SizedBox(height: LaniSpace.space3),
                            Text(
                              _error!,
                              style: TextStyle(
                                color: context.theme.colors.destructive,
                                fontSize: 13,
                              ),
                            ),
                          ],
                          const SizedBox(height: LaniSpace.space5),
                          LaniPrimaryButton(
                            onPress: _busy
                                ? null
                                : (_phoneMode && !challenge
                                    ? _submitPhone
                                    : _submitPassword),
                            label: challenge
                                ? stringsAsync.tr('verify')
                                : (_phoneMode && !_otpSent
                                    ? stringsAsync.tr('continue_with_messenger')
                                    : stringsAsync.tr('continue_btn')),
                          ),
                          if (challenge || (_phoneMode && _otpSent)) ...[
                            const SizedBox(height: 8),
                            LaniOutlineButton(
                              label: stringsAsync.tr('back'),
                              onPress: _busy ? null : _resetChallenge,
                            ),
                          ],
                          const SizedBox(height: LaniSpace.space5),
                          Text(
                            stringsAsync.tr('language'),
                            style: theme.textTheme.labelMedium,
                          ),
                          const SizedBox(height: LaniSpace.space2),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final l in AppLang.picker)
                                LaniSelectChip(
                                  label: l.nativeLabel,
                                  selected: lang == l,
                                  onTap: () => ref
                                      .read(localeProvider.notifier)
                                      .setLang(l),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
