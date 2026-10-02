// File: lib/widgets/auth_bottom_sheet.dart
import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/input_validators.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/services/device_compat.dart';
import 'package:lanicenter/services/google_sign_in_service.dart';
import 'package:lanicenter/services/pending_navigation.dart';
import 'package:lanicenter/widgets/brand_logo.dart';
import 'package:lanicenter/widgets/forgot_password_sheet.dart';
import 'package:lanicenter/widgets/intl_phone_field.dart';

Future<bool> showAuthBottomSheet(
  BuildContext context, {
  required String reason,
}) async {
  // Kit frame supplies grey pill + close.
  final result = await showLaniSheet<bool>(
    context: context,
    useSafeArea: true,
    useRootNavigator: true,
    framed: true,
    title: null,
    expandBody: true,
    mainAxisMaxRatio: 0.92,
    builder: (_) => AuthBottomSheet(reason: reason),
  );
  if (result == true && context.mounted) {
    await PendingNavigation.goIfPending(context);
  }
  return result == true;
}

/// Auth sheet sized for real phones (keyboard + register form).
class AuthBottomSheet extends ConsumerStatefulWidget {
  const AuthBottomSheet({super.key, required this.reason});

  final String reason;

  @override
  ConsumerState<AuthBottomSheet> createState() => _AuthBottomSheetState();
}

class _AuthBottomSheetState extends ConsumerState<AuthBottomSheet> {
  final _loginId = TextEditingController();
  final _loginPass = TextEditingController();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = IntlPhoneController();
  final _loginPhoneCtrl = IntlPhoneController();
  final _regPass = TextEditingController();
  final _otp = TextEditingController();
  final _totp = TextEditingController();
  final _loginFormKey = GlobalKey<FormState>();
  final _registerFormKey = GlobalKey<FormState>();
  bool _busy = false;
  bool _otpSent = false;
  bool _loginPhoneMode = false;
  bool _loginOtpSent = false;
  bool _mfaStep = false;
  /// OTPIQ: Telegram preferred, WhatsApp fallback (server-side).
  String _verifyChannel = 'telegram';
  String _loginChannel = 'telegram';
  String? _loginError;
  String? _registerError;
  int _tabIndex = 0; // 0 = sign in, 1 = sign up.
  bool _switchingTabs = false;
  bool _showGoogleSignIn = false;

  @override
  void initState() {
    super.initState();
    _phone.lockIraq();
    _loginPhoneCtrl.lockIraq();
    unawaited(_probeGoogleSignIn());
  }

  Future<void> _probeGoogleSignIn() async {
    if (!GoogleSignInService.instance.isAvailable) {
      if (mounted) setState(() => _showGoogleSignIn = false);
      return;
    }
    final hasGms = await DeviceCompat.hasGooglePlayServices();
    if (!mounted) return;
    setState(() => _showGoogleSignIn = hasGms);
  }

  @override
  void dispose() {
    _loginId.dispose();
    _loginPass.dispose();
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _loginPhoneCtrl.dispose();
    _regPass.dispose();
    _otp.dispose();
    _totp.dispose();
    super.dispose();
  }

  void _toast(String msg) {
    showLaniToast(context, title: msg);
  }

  void _selectTab(int idx) {
    if (_tabIndex == idx || _switchingTabs) return;
    _switchingTabs = true;
    // Avoid stuck keyboard/focus when switching the form.
    FocusScope.of(context).unfocus();
    setState(() => _tabIndex = idx);
    // Let MediaQuery/viewInsets settle before allowing another tab tap.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _switchingTabs = false;
    });
  }

  Future<void> _loginPhone() async {
    final s = ref.read(stringsProvider);
    final phoneDigits =
        InputValidators.normalizeIraqPhone(_loginPhoneCtrl.fullDigits);
    final phoneErr = InputValidators.iraqPhone(
      phoneDigits,
      s.tr('validation_phone'),
    );
    if (phoneErr != null) {
      setState(() => _loginError = phoneErr);
      return;
    }
    if (_loginOtpSent) {
      final otpErr = InputValidators.otpCode(_otp.text, s.tr('validation_otp'));
      if (otpErr != null) {
        setState(() => _loginError = otpErr);
        return;
      }
      setState(() {
        _busy = true;
        _loginError = null;
      });
      HapticFeedback.selectionClick();
      final ok = await ref.read(authProvider.notifier).verifyPhoneLoginOtp(
            phone: phoneDigits,
            code: _otp.text.trim(),
          );
      if (!mounted) return;
      setState(() => _busy = false);
      if (ok) {
        Navigator.of(context).pop(true);
      } else if (ref.read(authProvider).requires2FA) {
        setState(() {
          _mfaStep = true;
          _loginError = null;
        });
      } else {
        setState(() {
          _loginError = ref.read(authProvider).error ?? s.tr('login_failed');
        });
      }
      return;
    }
    setState(() {
      _busy = true;
      _loginError = null;
    });
    HapticFeedback.selectionClick();
    final ok = await ref.read(authProvider.notifier).sendPhoneLoginOtp(
          phone: phoneDigits,
          provider: _loginChannel,
        );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      setState(() => _loginOtpSent = true);
      _toast(s.tr('otp_sent'));
    } else {
      setState(() {
        _loginError = ref.read(authProvider).error ?? s.tr('login_failed');
      });
    }
  }

  Future<void> _login() async {
    final s = ref.read(stringsProvider);
    final idErr = InputValidators.requiredMin(
      _loginId.text,
      3,
      s.tr('validation_login_id'),
    );
    final passErr = InputValidators.requiredMin(
      _loginPass.text,
      6,
      s.tr('validation_password'),
    );
    if (idErr != null || passErr != null) {
      setState(() => _loginError = idErr ?? passErr);
      return;
    }
    setState(() {
      _busy = true;
      _loginError = null;
    });
    HapticFeedback.selectionClick();
    final ok = await ref.read(authProvider.notifier).login(
          _loginId.text.trim(),
          _loginPass.text,
        );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      TextInput.finishAutofillContext(shouldSave: true);
      Navigator.of(context).pop(true);
    } else if (ref.read(authProvider).requires2FA) {
      setState(() {
        _mfaStep = true;
        _loginError = null;
      });
    } else {
      setState(() {
        _loginError = ref.read(authProvider).error ?? s.tr('login_failed');
      });
    }
  }

  Future<void> _verifyTotp() async {
    final s = ref.read(stringsProvider);
    final code = _totp.text.trim();
    if (code.length < 6) {
      setState(() => _loginError = s.tr('validation_2fa'));
      return;
    }
    setState(() {
      _busy = true;
      _loginError = null;
    });
    final ok = await ref.read(authProvider.notifier).verifyLogin2fa(code);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      TextInput.finishAutofillContext(shouldSave: true);
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _loginError = ref.read(authProvider).error ?? s.tr('login_failed');
      });
    }
  }

  Future<void> _loginWithGoogle() async {
    setState(() {
      _busy = true;
      _loginError = null;
      _registerError = null;
    });
    HapticFeedback.selectionClick();
    final ok = await ref.read(authProvider.notifier).loginWithGoogle();
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      Navigator.of(context).pop(true);
    } else if (ref.read(authProvider).requires2FA) {
      setState(() {
        _mfaStep = true;
        _tabIndex = 0;
        _loginError = null;
      });
    } else {
      final err = ref.read(authProvider).error;
      if (err != null && err.isNotEmpty) {
        setState(() {
          if (_tabIndex == 0) {
            _loginError = err;
          } else {
            _registerError = err;
          }
        });
      }
    }
  }

  Widget _googleSignInFooter(AsyncValue<AppStrings> s) {
    final enabled = !_busy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 14),
        Row(
          children: [
            const Expanded(child: LaniDivider()),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                s.tr('or_divider'),
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const Expanded(child: LaniDivider()),
          ],
        ),
        const SizedBox(height: 12),
        LaniSpringTap(
          enabled: enabled,
          onTap: enabled ? _loginWithGoogle : null,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: enabled
                  ? LaniOcean.primarySoft2
                  : LaniColors.surfaceMuted,
              borderRadius: BorderRadius.circular(14),
              boxShadow: enabled ? LaniSurfaces.elevationSoft : null,
            ),
            child: SizedBox(
              height: 50,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Directionality(
                  // Brand buttons keep logo on the left (LTR), even in Kurdish RTL.
                  textDirection: TextDirection.ltr,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(right: 2),
                        child: _GoogleGMark(size: 22),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          s.tr('continue_with_google'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: DefaultTextStyle.of(context).style.copyWith(
                                color: enabled
                                    ? LaniColors.primary
                                    : LaniColors.textMuted,
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                                letterSpacing: -0.2,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _sendRegisterOtp() async {
    final s = ref.read(stringsProvider);
    final nameErr = InputValidators.requiredMin(
      _name.text,
      2,
      s.tr('validation_name'),
    );
    final phoneDigits =
        InputValidators.normalizeIraqPhone(_phone.fullDigits);
    final phoneErr = InputValidators.iraqPhone(
      phoneDigits,
      s.tr('validation_phone'),
    );
    final emailErr = InputValidators.optionalEmail(
      _email.text,
      s.tr('validation_email'),
    );
    final passErr = InputValidators.requiredMin(
      _regPass.text,
      6,
      s.tr('validation_password'),
    );
    if (nameErr != null ||
        phoneErr != null ||
        emailErr != null ||
        passErr != null) {
      setState(() => _registerError = nameErr ?? phoneErr ?? emailErr ?? passErr);
      return;
    }
    setState(() {
      _busy = true;
      _registerError = null;
    });
    HapticFeedback.selectionClick();
    try {
      final res = await ref.read(authServiceProvider).sendRegisterOtp(
            phoneDigits,
            provider: _verifyChannel,
          );
      if (!mounted) return;
      setState(() => _otpSent = true);
      final mockCode = kDebugMode ? res['debugCode']?.toString() : null;
      _toast(
        mockCode != null && mockCode.isNotEmpty
            ? '${s.tr('otp_sent')}: $mockCode'
            : s.tr('otp_sent'),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _registerError = ref.read(authServiceProvider).messageFromError(
              e,
              s.valueOrNull,
            );
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _register() async {
    if (!_otpSent) {
      await _sendRegisterOtp();
      return;
    }
    final s = ref.read(stringsProvider);
    final otpErr = InputValidators.otpCode(_otp.text, s.tr('validation_otp'));
    if (otpErr != null) {
      setState(() => _registerError = otpErr);
      return;
    }
    setState(() {
      _busy = true;
      _registerError = null;
    });
    HapticFeedback.selectionClick();
    final ok = await ref.read(authProvider.notifier).register(
          name: _name.text.trim(),
          email: _email.text.trim().isEmpty ? null : _email.text.trim(),
          phone: InputValidators.normalizeIraqPhone(_phone.fullDigits),
          password: _regPass.text,
          code: _otp.text.trim(),
        );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _registerError =
            ref.read(authProvider).error ?? s.tr('register_failed');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // sizeOf / not MediaQuery.of — keyboard inset must not rebuild this tree.
    final screenH = MediaQuery.sizeOf(context).height;
    final sheetH = (screenH * 0.82).clamp(300.0, screenH * 0.88);
    final s = ref.watch(stringsProvider);
    final colors = context.theme.colors;

    return _KeyboardBottomInset(
      child: SizedBox(
        height: sheetH,
        width: double.infinity,
        child: Material(
          color: Theme.of(context).colorScheme.surfaceContainerLowest,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 8, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const BrandWordmark(height: 28, maxWidth: 160),
                          const SizedBox(height: 4),
                          Text(
                            widget.reason,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.mutedForeground,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    LaniSpringTap(
                      onTap: () => Navigator.pop(context, false),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Icon(
                          FLucideIcons.x,
                          size: 20,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    8,
                    16,
                    laniSheetBottomInset(context, breath: 4),
                  ),
                  child: _AuthTabBody(
                    s: s,
                    tabIndex: _tabIndex,
                    onSelect: _selectTab,
                    loginTab: _loginTab(s, 0),
                    registerTab: _registerTab(s, 0),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _loginTab(AsyncValue<AppStrings> s, double keyboardInset) {
    return Form(
      key: _loginFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              keyboardDismissBehavior:
                  ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.only(
                top: 8,
                bottom: 12 + keyboardInset,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!_mfaStep)
                    _AuthSegmentBar(
                      index: _loginPhoneMode ? 1 : 0,
                      labels: [
                        s.tr('password'),
                        s.softMin(
                          'login_mode_phone',
                          s.tr('sign_in_with_phone'),
                        ),
                      ],
                      onSelect: (i) {
                        if (_busy) return;
                        setState(() {
                          _loginPhoneMode = i == 1;
                          _loginError = null;
                          if (i == 0) _loginOtpSent = false;
                        });
                      },
                    ),
                  if (!_mfaStep) const SizedBox(height: 14),
                  AnimatedSwitcher(
                    duration: LaniMotion.pageSlide,
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, anim) {
                      return FadeTransition(
                        opacity: anim,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: const Offset(0.04, 0),
                            end: Offset.zero,
                          ).animate(anim),
                          child: child,
                        ),
                      );
                    },
                    child: KeyedSubtree(
                      key: ValueKey<String>(
                        _mfaStep
                            ? 'mfa'
                            : (_loginPhoneMode ? 'phone' : 'password'),
                      ),
                      child: _mfaStep
                          ? Column(
                              key: const ValueKey('mfa-body'),
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  s.tr('totp_login_hint'),
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                LaniTextField(
                                  controller: _totp,
                                  keyboardType: TextInputType.number,
                                  textInputAction: TextInputAction.done,
                                  autofillHints: const [
                                    AutofillHints.oneTimeCode,
                                  ],
                                  label: s.tr('otp_code'),
                                ),
                              ],
                            )
                          : _loginPhoneMode
                              ? Column(
                                  key: const ValueKey('phone-body'),
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      s.tr('login_phone_otp_hint'),
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    IntlPhoneField(
                                      controller: _loginPhoneCtrl,
                                      iraqOnly: true,
                                      enabled: !_loginOtpSent,
                                      label: s.tr('phone_required'),
                                    ),
                                    if (!_loginOtpSent) ...[
                                      const SizedBox(height: 10),
                                      Text(
                                        s.tr('otp_channel_label'),
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      _OtpChannelChips(
                                        selected: _loginChannel,
                                        enabled: !_busy,
                                        onSelect: (id) => setState(
                                          () => _loginChannel = id,
                                        ),
                                        s: s,
                                      ),
                                    ] else ...[
                                      const SizedBox(height: 10),
                                      LaniTextField(
                                        controller: _otp,
                                        keyboardType: TextInputType.number,
                                        textInputAction: TextInputAction.done,
                                        autofillHints: const [
                                          AutofillHints.oneTimeCode,
                                        ],
                                        label: s.tr('otp_code'),
                                      ),
                                    ],
                                  ],
                                )
                              : Column(
                                  key: const ValueKey('password-body'),
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    AutofillGroup(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          LaniTextField(
                                            controller: _loginId,
                                            label: s.tr('email_or_phone'),
                                            textInputAction:
                                                TextInputAction.next,
                                            keyboardType:
                                                TextInputType.emailAddress,
                                            autofillHints: const [
                                              AutofillHints.username,
                                              AutofillHints.email,
                                              AutofillHints.telephoneNumber,
                                            ],
                                          ),
                                          const SizedBox(height: 12),
                                          LaniTextField(
                                            controller: _loginPass,
                                            label: s.tr('password'),
                                            obscure: true,
                                            textInputAction:
                                                TextInputAction.done,
                                            autofillHints: const [
                                              AutofillHints.password,
                                            ],
                                            onSubmitted: (_) {
                                              if (!_busy) {
                                                unawaited(_login());
                                              }
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                    Align(
                                      alignment:
                                          AlignmentDirectional.centerStart,
                                      child: LaniOutlineButton(
                                        label: s.tr('forgot_password'),
                                        expand: false,
                                        onPress: () =>
                                            showForgotPasswordSheet(context),
                                      ),
                                    ),
                                  ],
                                ),
                    ),
                  ),
                  if (_loginError != null) ...[
                    Text(
                      _loginError!,
                      style: TextStyle(
                        color: context.theme.colors.destructive,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              ),
            ),
          ),
          LaniPrimaryButton(
            label: _mfaStep
                ? s.tr('verify')
                : (_loginPhoneMode
                    ? (_loginOtpSent ? s.tr('verify') : s.tr('send_otp'))
                    : s.tr('continue')),
            onPress: _busy
                ? null
                : (_mfaStep
                    ? _verifyTotp
                    : (_loginPhoneMode ? _loginPhone : _login)),
          ),
          if (_mfaStep || (_loginPhoneMode && _loginOtpSent)) ...[
            const SizedBox(height: 4),
            LaniOutlineButton(
              label: s.tr('back'),
              onPress: _busy
                  ? null
                  : () {
                      if (_mfaStep) {
                        ref.read(authProvider.notifier).clearMfaChallenge();
                        setState(() {
                          _mfaStep = false;
                          _totp.clear();
                          _loginError = null;
                        });
                      } else {
                        setState(() {
                          _loginOtpSent = false;
                          _otp.clear();
                          _loginError = null;
                        });
                      }
                    },
            ),
          ],
          if (_showGoogleSignIn &&
              !_mfaStep &&
              !(_loginPhoneMode && _loginOtpSent))
            _googleSignInFooter(s),
          SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _registerTab(AsyncValue<AppStrings> s, double keyboardInset) {
    return Form(
      key: _registerFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              keyboardDismissBehavior:
                  ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.only(
                top: 8,
                bottom: 12 + keyboardInset,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        LaniTextField(
                          controller: _name,
                          label: s.tr('full_name'),
                          textInputAction: TextInputAction.next,
                          textCapitalization: TextCapitalization.words,
                          autofillHints: const [AutofillHints.name],
                        ),
                        const SizedBox(height: 10),
                        IntlPhoneField(
                          controller: _phone,
                          iraqOnly: true,
                          enabled: !_otpSent,
                          label: s.tr('phone_required'),
                        ),
                        if (!_otpSent) ...[
                          const SizedBox(height: 4),
                          Text(
                            s.tr('register_otp_hint'),
                            style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            s.tr('otp_channel_label'),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 8),
                          _OtpChannelChips(
                            selected: _verifyChannel,
                            enabled: !_busy,
                            onSelect: (id) => setState(() => _verifyChannel = id),
                            s: s,
                          ),
                        ],
                        const SizedBox(height: 10),
                        LaniTextField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.email],
                          label: s.tr('email_optional'),
                        ),
                        const SizedBox(height: 10),
                        LaniTextField(
                          controller: _regPass,
                          label: s.tr('password'),
                          obscure: true,
                          textInputAction: _otpSent
                              ? TextInputAction.next
                              : TextInputAction.done,
                          autofillHints: const [AutofillHints.newPassword],
                        ),
                        if (_otpSent) ...[
                          const SizedBox(height: 10),
                          LaniTextField(
                            controller: _otp,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.done,
                            autofillHints: const [AutofillHints.oneTimeCode],
                            label: s.tr('otp_code'),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (_registerError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _registerError!,
                      style: TextStyle(
                        color: context.theme.colors.destructive,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          LaniPrimaryButton(
            label: _otpSent ? s.tr('create_account') : s.tr('send_otp'),
            onPress: _busy ? null : _register,
          ),
          if (_otpSent)
            LaniOutlineButton(
              label: s.tr('resend_otp'),
              onPress: _busy ? null : _sendRegisterOtp,
            ),
          if (_showGoogleSignIn && !_otpSent) _googleSignInFooter(s),
          // Keyboard inset is already accounted for in the scroll view padding.
          SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _AuthTabBody extends StatefulWidget {
  const _AuthTabBody({
    required this.s,
    required this.tabIndex,
    required this.onSelect,
    required this.loginTab,
    required this.registerTab,
  });

  final AsyncValue<AppStrings> s;
  final int tabIndex;
  final ValueChanged<int> onSelect;
  final Widget loginTab;
  final Widget registerTab;

  @override
  State<_AuthTabBody> createState() => _AuthTabBodyState();
}

class _AuthTabBodyState extends State<_AuthTabBody> {
  late final PageController _pages;
  int _page = 0;
  bool _paging = false;

  @override
  void initState() {
    super.initState();
    _page = widget.tabIndex.clamp(0, 1);
    _pages = PageController(initialPage: _page);
  }

  @override
  void didUpdateWidget(covariant _AuthTabBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tabIndex != widget.tabIndex &&
        widget.tabIndex != _page &&
        !_paging) {
      _paging = true;
      final reduced = LaniMotion.reduced(context);
      if (reduced) {
        _pages.jumpToPage(widget.tabIndex);
        _page = widget.tabIndex;
        _paging = false;
        return;
      }
      _pages
          .animateToPage(
            widget.tabIndex,
            duration: LaniMotion.pageSlide,
            curve: Curves.easeOutCubic,
          )
          .whenComplete(() {
            if (mounted) _paging = false;
          });
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RepaintBoundary(
          child: _AuthSegmentBar(
            controller: _pages,
            index: widget.tabIndex,
            labels: [
              widget.s.tr('sign_in'),
              widget.s.tr('create_account'),
            ],
            onSelect: widget.onSelect,
            height: 44,
            indicatorColor: LaniColors.surface,
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: PageView(
            controller: _pages,
            // Clamping is cheaper than bouncing overscroll glow on Android.
            physics: const ClampingScrollPhysics(),
            allowImplicitScrolling: false,
            onPageChanged: (i) {
              _page = i;
              if (widget.tabIndex != i) widget.onSelect(i);
            },
            children: [
              _KeepAlivePage(
                key: const ValueKey('login'),
                child: widget.loginTab,
              ),
              _KeepAlivePage(
                key: const ValueKey('register'),
                child: widget.registerTab,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _KeepAlivePage extends StatefulWidget {
  const _KeepAlivePage({super.key, required this.child});
  final Widget child;

  @override
  State<_KeepAlivePage> createState() => _KeepAlivePageState();
}

class _KeepAlivePageState extends State<_KeepAlivePage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return RepaintBoundary(child: widget.child);
  }
}

/// Full-width 2-segment control — pill always slides (PageController or index).
class _AuthSegmentBar extends StatefulWidget {
  const _AuthSegmentBar({
    required this.index,
    required this.labels,
    required this.onSelect,
    this.controller,
    this.height = 42,
    this.indicatorColor,
  });

  final int index;
  final List<String> labels;
  final ValueChanged<int> onSelect;
  final PageController? controller;
  final double height;
  final Color? indicatorColor;

  @override
  State<_AuthSegmentBar> createState() => _AuthSegmentBarState();
}

class _AuthSegmentBarState extends State<_AuthSegmentBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _lerp;
  double _from = 0;
  double _to = 0;
  Listenable? _merged;

  @override
  void initState() {
    super.initState();
    _to = widget.index.clamp(0, 1).toDouble();
    _from = _to;
    _lerp = AnimationController(
      vsync: this,
      duration: LaniMotion.pageSlide,
    );
    _rebind();
  }

  @override
  void didUpdateWidget(covariant _AuthSegmentBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) _rebind();
    // Index-driven bars (password ↔ phone): animate pill — never teleport.
    if (widget.controller == null && oldWidget.index != widget.index) {
      final reduced = LaniMotion.reduced(context);
      if (_lerp.isAnimating) {
        _from = ui.lerpDouble(
              _from,
              _to,
              Curves.easeOutCubic.transform(_lerp.value),
            ) ??
            _to;
      } else {
        _from = oldWidget.index.clamp(0, 1).toDouble();
      }
      _to = widget.index.clamp(0, 1).toDouble();
      if (reduced || (_to - _from).abs() < 0.001) {
        _lerp.value = 1;
      } else {
        _lerp.forward(from: 0);
      }
    }
  }

  void _rebind() {
    final c = widget.controller;
    _merged = c == null ? _lerp : Listenable.merge([c, _lerp]);
  }

  double _currentT() {
    final page = widget.controller;
    if (page != null && page.hasClients) {
      return (page.page ?? page.initialPage.toDouble()).clamp(0.0, 1.0);
    }
    if (_lerp.isAnimating || (_lerp.value > 0 && _lerp.value < 1)) {
      return ui.lerpDouble(
            _from,
            _to,
            Curves.easeOutCubic.transform(_lerp.value),
          ) ??
          _to;
    }
    return widget.index.clamp(0, 1).toDouble();
  }

  @override
  void dispose() {
    _lerp.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    assert(widget.labels.length == 2);
    final pill = widget.indicatorColor ?? LaniColors.surface;
    final base = DefaultTextStyle.of(context).style;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final listenable = _merged ?? _lerp;

    return SizedBox(
      height: widget.height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: LaniOcean.primarySoft,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: AnimatedBuilder(
              animation: listenable,
              builder: (context, _) {
                final t = _currentT().clamp(0.0, 1.0);
                return LayoutBuilder(
                  builder: (context, constraints) {
                    final trackW = constraints.maxWidth;
                    final trackH = constraints.maxHeight;
                    // Half width; keep 0.5px inset so shadow never bleeds out.
                    final pillW = (trackW * 0.5).clamp(0.0, trackW);
                    // Physical left edge: LTR start=0, RTL start=right.
                    final left = (rtl ? (1.0 - t) : t) * (trackW - pillW);
                    final leftClamped =
                        left.clamp(0.0, (trackW - pillW).clamp(0.0, trackW));

                    return Stack(
                      clipBehavior: Clip.hardEdge,
                      // Physical top-left origin so RTL Directionality cannot
                      // park the pill at topStart (right) then translate past.
                      alignment: Alignment.topLeft,
                      children: [
                        Positioned(
                          left: leftClamped,
                          top: 0,
                          width: pillW,
                          height: trackH,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: pill,
                              borderRadius: BorderRadius.circular(11),
                              boxShadow: LaniSurfaces.elevationSoft,
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            for (var n = 0; n < 2; n++)
                              Expanded(
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    if (widget.index == n) return;
                                    LaniMotion.lightHaptic();
                                    widget.onSelect(n);
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                    child: Center(
                                      child: Text(
                                        widget.labels[n],
                                        textAlign: TextAlign.center,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: base.copyWith(
                                          fontWeight: FontWeight.lerp(
                                                FontWeight.w600,
                                                FontWeight.w800,
                                                (1.0 - (t - n).abs())
                                                    .clamp(0.0, 1.0),
                                              ) ??
                                              FontWeight.w600,
                                          fontSize: 13,
                                          height: 1.15,
                                          color: Color.lerp(
                                            LaniColors.textMuted,
                                            LaniColors.primary,
                                            (1.0 - (t - n).abs())
                                                .clamp(0.0, 1.0),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _KeyboardBottomInset extends StatelessWidget {
  const _KeyboardBottomInset({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final kb = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(padding: EdgeInsets.only(bottom: kb), child: child);
  }
}

class _GoogleGMark extends StatelessWidget {
  const _GoogleGMark({this.size = 18});

  final double size;

  @override
  Widget build(BuildContext context) {
    final px = (size * MediaQuery.devicePixelRatioOf(context)).round();
    return Image.asset(
      'assets/icons/otp-google.png',
      width: size,
      height: size,
      cacheWidth: px,
      cacheHeight: px,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => Icon(
        FLucideIcons.logIn,
        size: size,
        color: Theme.of(context).colorScheme.primary,
      ),
    );
  }
}

class _OtpChannelChips extends StatelessWidget {
  const _OtpChannelChips({
    required this.selected,
    required this.enabled,
    required this.onSelect,
    required this.s,
  });

  final String selected;
  final bool enabled;
  final ValueChanged<String> onSelect;
  final AsyncValue<AppStrings> s;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _BrandChannelChip(
            brand: _AuthBrand.telegram,
            label: s.tr('otp_channel_telegram'),
            selected: selected == 'telegram',
            onTap: enabled ? () => onSelect('telegram') : null,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _BrandChannelChip(
            brand: _AuthBrand.whatsapp,
            label: s.tr('otp_channel_whatsapp'),
            selected: selected == 'whatsapp',
            onTap: enabled ? () => onSelect('whatsapp') : null,
          ),
        ),
      ],
    );
  }
}

enum _AuthBrand { telegram, whatsapp }

class _BrandChannelChip extends StatelessWidget {
  const _BrandChannelChip({
    required this.brand,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final _AuthBrand brand;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  Color get _brandColor => switch (brand) {
        _AuthBrand.telegram => const Color(0xFF229ED9),
        _AuthBrand.whatsapp => const Color(0xFF25D366),
      };

  @override
  Widget build(BuildContext context) {
    final color = _brandColor;
    final textStyle = DefaultTextStyle.of(context).style;
    return LaniSpringTap(
      enabled: onTap != null,
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.14)
              : LaniColors.surfaceMuted,
          borderRadius: BorderRadius.circular(12),
          boxShadow: LaniSurfaces.elevationSoft,
        ),
        child: SizedBox(
          height: 46,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _BrandMark(brand: brand, size: 24),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textStyle.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: selected ? color : LaniColors.text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark({required this.brand, this.size = 22});

  final _AuthBrand brand;
  final double size;

  String get _asset => switch (brand) {
        _AuthBrand.telegram => 'assets/icons/otp-telegram.png',
        _AuthBrand.whatsapp => 'assets/icons/otp-whatsapp.png',
      };

  Color get _fallbackColor => switch (brand) {
        _AuthBrand.telegram => const Color(0xFF229ED9),
        _AuthBrand.whatsapp => const Color(0xFF25D366),
      };

  @override
  Widget build(BuildContext context) {
    final px = (size * MediaQuery.devicePixelRatioOf(context)).round();
    return Image.asset(
      _asset,
      width: size,
      height: size,
      cacheWidth: px,
      cacheHeight: px,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => Icon(
        FLucideIcons.messageCircle,
        size: size * 0.9,
        color: _fallbackColor,
      ),
    );
  }
}
