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
      debugPrint('admin phone sign-in failed: $e');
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
    final muted = context.theme.colors.mutedForeground;
    final badge = stringsAsync.tr('ops_badge');

    return ColoredBox(
      color: const Color(0xFFEDEDF0),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: LaniOcean.line),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 28,
                    offset: Offset(0, 10),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(28, 26, 28, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Image.asset(
                              'assets/brand/logo-mark.png',
                              width: 52,
                              height: 52,
                              filterQuality: FilterQuality.medium,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Lani Center',
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.4,
                                    color: LaniOcean.ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  badge == 'ops_badge' ? 'Staff' : badge,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: LaniStaff.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      stringsAsync.tr('tagline'),
                      style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                    ),
                    const SizedBox(height: 20),
                    if (!_mfaStep)
                      _DeskSegment(
                        leftLabel: stringsAsync.tr('password'),
                        leftIcon: FLucideIcons.keyRound,
                        leftSelected: !_phoneMode,
                        rightLabel: stringsAsync.tr('phone'),
                        rightIcon: FLucideIcons.smartphone,
                        rightSelected: _phoneMode,
                        onLeft: _busy
                            ? null
                            : () => setState(() {
                                  _phoneMode = false;
                                  _error = null;
                                }),
                        onRight: _busy
                            ? null
                            : () => setState(() {
                                  _phoneMode = true;
                                  _otpSent = false;
                                  _error = null;
                                }),
                      ),
                    const SizedBox(height: 18),
                    if (_mfaStep) ...[
                      Text(
                        stringsAsync.tr('totp_login_hint'),
                        style: theme.textTheme.bodySmall?.copyWith(color: muted),
                      ),
                      const SizedBox(height: 12),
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
                      const SizedBox(height: 10),
                      Text(
                        stringsAsync.tr('login_otp_hint'),
                        style: theme.textTheme.bodySmall?.copyWith(color: muted),
                      ),
                      if (_otpSent) ...[
                        const SizedBox(height: 12),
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
                      const SizedBox(height: 12),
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
                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: LaniStaff.primarySoft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          child: Text(
                            _error!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: LaniStaff.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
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
                                  _error = null;
                                }),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final l in AppLang.picker)
                          LaniSelectChip(
                            compact: true,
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
        ),
      ),
    );
  }
}

class _DeskSegment extends StatelessWidget {
  const _DeskSegment({
    required this.leftLabel,
    required this.leftIcon,
    required this.leftSelected,
    required this.rightLabel,
    required this.rightIcon,
    required this.rightSelected,
    required this.onLeft,
    required this.onRight,
  });

  final String leftLabel;
  final IconData leftIcon;
  final bool leftSelected;
  final String rightLabel;
  final IconData rightIcon;
  final bool rightSelected;
  final VoidCallback? onLeft;
  final VoidCallback? onRight;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFF3F3F5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          children: [
            Expanded(
              child: _DeskSegmentButton(
                label: leftLabel,
                icon: leftIcon,
                selected: leftSelected,
                onTap: onLeft,
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: _DeskSegmentButton(
                label: rightLabel,
                icon: rightIcon,
                selected: rightSelected,
                onTap: onRight,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DeskSegmentButton extends StatelessWidget {
  const _DeskSegmentButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? LaniStaff.primary : LaniOcean.muted;
    return Material(
      color: selected ? Colors.white : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      elevation: selected ? 1 : 0,
      shadowColor: const Color(0x22000000),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
