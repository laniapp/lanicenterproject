import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/models/staff_user.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/widgets/intl_phone_field.dart';

/// Sign-in layout mirrors admin. Phone uses OTPIQ codes (no VerifySpeed).
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _id = TextEditingController();
  final _pass = TextEditingController();
  final _phoneCtrl = IntlPhoneController()..lockIraq();
  final _otp = TextEditingController();
  final _totp = TextEditingController();
  final _device = TextEditingController();
  final _contactName = TextEditingController();
  final _businessName = TextEditingController();
  final _categories = TextEditingController();
  bool _busy = false;
  bool _phoneMode = false;
  bool _createMode = false;
  bool _otpSent = false;
  bool _mfaStep = false;
  bool _deviceStep = false;
  String _channel = 'telegram';
  String _bizType = 'JWMLA_SELLER';
  String? _challengeId;
  String? _error;
  String? _debugHint;

  @override
  void dispose() {
    _id.dispose();
    _pass.dispose();
    _phoneCtrl.dispose();
    _otp.dispose();
    _totp.dispose();
    _device.dispose();
    _contactName.dispose();
    _businessName.dispose();
    _categories.dispose();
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

  bool _iraqPhoneOk() {
    final national = _phoneCtrl.national;
    return national.length == 10 && national.startsWith('7');
  }

  Future<void> _submitCreate() async {
    final s = ref.read(stringsProvider).valueOrNull;
    final name = _contactName.text.trim();
    final business = _businessName.text.trim();
    final categories = _categories.text.trim();
    final email = _id.text.trim();
    if (name.length < 2 || business.length < 2 || categories.length < 2) {
      setState(
        () => _error = s?.tr('err_generic') ?? 'Check the form and try again',
      );
      return;
    }
    if (!_iraqPhoneOk()) {
      setState(() => _error = s?.tr('err_phone_required') ?? 'Phone required');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(apiClientProvider).dio.post(
        '/api/storefront/supplier-applications',
        data: {
          'contactName': name,
          'businessName': business,
          'phone': _phoneCtrl.fullDigits,
          'email': email.isEmpty ? null : email,
          'categories': categories,
          'businessType': _bizType,
        },
      );
      if (!mounted) return;
      showLaniToast(
        context,
        title:
            s?.tr('account_request_sent') ?? 'We received your account request.',
      );
      setState(() {
        _createMode = false;
        _contactName.clear();
        _businessName.clear();
        _categories.clear();
      });
    } catch (e) {
      if (mounted) setState(() => _error = ApiErrors.message(e, s));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitPhone() async {
    final s = ref.read(stringsProvider).valueOrNull;
    final phone = _phoneCtrl.fullDigits;
    if (!_iraqPhoneOk()) {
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
    final showMethods = !challenge;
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
                    brand: LaniAppBrand.supplier,
                    color: LaniSupplier.primary,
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
                if (showMethods) ...[
                  Row(
                    children: [
                      Expanded(
                        child: LaniSelectChip(
                          expand: true,
                          label: stringsAsync.tr('password'),
                          selected: !_phoneMode && !_createMode,
                          leading: const Icon(FLucideIcons.keyRound),
                          onTap: () {
                            if (_busy) return;
                            setState(() {
                              _phoneMode = false;
                              _createMode = false;
                              _otpSent = false;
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
                          selected: _phoneMode && !_createMode,
                          leading: const Icon(FLucideIcons.smartphone),
                          onTap: () {
                            if (_busy) return;
                            setState(() {
                              _phoneMode = true;
                              _createMode = false;
                              _otpSent = false;
                              _error = null;
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LaniSelectChip(
                    expand: true,
                    label: stringsAsync.tr('create_account'),
                    selected: _createMode,
                    leading: const Icon(FLucideIcons.userPlus),
                    onTap: () {
                      if (_busy) return;
                      setState(() {
                        _createMode = true;
                        _phoneMode = false;
                        _otpSent = false;
                        _error = null;
                      });
                    },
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
                          ] else if (_createMode) ...[
                            LaniTextField(
                              controller: _contactName,
                              label: stringsAsync.tr('contact_name'),
                              textCapitalization: TextCapitalization.words,
                            ),
                            const SizedBox(height: LaniSpace.space3),
                            LaniTextField(
                              controller: _businessName,
                              label: stringsAsync.tr('business_name'),
                              textCapitalization: TextCapitalization.words,
                            ),
                            const SizedBox(height: LaniSpace.space3),
                            IntlPhoneField(
                              controller: _phoneCtrl,
                              iraqOnly: true,
                              label: stringsAsync.tr('phone'),
                            ),
                            const SizedBox(height: LaniSpace.space3),
                            LaniTextField(
                              controller: _id,
                              keyboardType: TextInputType.emailAddress,
                              label: stringsAsync.tr('identifier'),
                            ),
                            const SizedBox(height: LaniSpace.space3),
                            LaniTextField(
                              controller: _categories,
                              label: stringsAsync.tr('sell_what'),
                            ),
                            const SizedBox(height: LaniSpace.space3),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                LaniFilterChip(
                                  label: stringsAsync.tr('business_wholesale'),
                                  selected: _bizType == 'JWMLA_SELLER',
                                  avatar: const Icon(FLucideIcons.warehouse),
                                  onSelected: (_) {
                                    if (_busy) return;
                                    setState(() => _bizType = 'JWMLA_SELLER');
                                  },
                                ),
                                LaniFilterChip(
                                  label: stringsAsync.tr('business_divider'),
                                  selected: _bizType == 'DIVIDER',
                                  avatar: const Icon(FLucideIcons.store),
                                  onSelected: (_) {
                                    if (_busy) return;
                                    setState(() => _bizType = 'DIVIDER');
                                  },
                                ),
                              ],
                            ),
                          ] else if (_phoneMode) ...[
                            IntlPhoneField(
                              controller: _phoneCtrl,
                              iraqOnly: true,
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
                                      avatar: Image.asset(
                                        id == 'telegram'
                                            ? 'assets/icons/otp-telegram.png'
                                            : 'assets/icons/otp-whatsapp.png',
                                        width: 18,
                                        height: 18,
                                      ),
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
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                LaniPrimaryButton(
                  onPress: _busy
                      ? null
                      : (_createMode
                          ? _submitCreate
                          : (_phoneMode && !challenge
                              ? _submitPhone
                              : _submitPassword)),
                  label: _createMode
                      ? stringsAsync.tr('create_account')
                      : (challenge
                          ? stringsAsync.tr('verify')
                          : (_phoneMode && !_otpSent
                              ? stringsAsync.tr('continue_with_messenger')
                              : stringsAsync.tr('continue_btn'))),
                ),
                if (challenge || (_phoneMode && _otpSent)) ...[
                  const SizedBox(height: 8),
                  LaniOutlineButton(
                    label: stringsAsync.tr('back'),
                    onPress: _busy ? null : _resetChallenge,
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
