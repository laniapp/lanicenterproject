// File: lib/widgets/forgot_password_sheet.dart
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/core/utils/input_validators.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/widgets/intl_phone_field.dart';

Future<void> showForgotPasswordSheet(BuildContext context) {
  return showLaniSheet<void>(
    context: context,
    useSafeArea: true,
    framed: true,
    expandBody: false,
    // Title set inside sheet body (localized); frame only adds grabber + close.
    mainAxisMaxRatio: 0.52,
    builder: (_) => const ForgotPasswordSheet(),
  );
}

class ForgotPasswordSheet extends ConsumerStatefulWidget {
  const ForgotPasswordSheet({super.key});

  @override
  ConsumerState<ForgotPasswordSheet> createState() =>
      _ForgotPasswordSheetState();
}

class _ForgotPasswordSheetState extends ConsumerState<ForgotPasswordSheet> {
  final _phone = IntlPhoneController();
  final _code = TextEditingController();
  final _pass = TextEditingController();
  bool _sent = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _phone.lockIraq();
  }

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    _pass.dispose();
    super.dispose();
  }

  String get _phoneDigits =>
      InputValidators.normalizeIraqPhone(_phone.fullDigits);

  String? _validatePhone(AsyncValue<AppStrings> s) =>
      InputValidators.iraqPhone(_phoneDigits, s.tr('validation_phone'));

  String? _validatePassword(AsyncValue<AppStrings> s) {
    final base = InputValidators.requiredMin(
      _pass.text,
      8,
      s.tr('validation_password_strong'),
    );
    if (base != null) return base;
    final value = _pass.text;
    if (!RegExp(r'[A-Za-z]').hasMatch(value) ||
        !RegExp(r'\d').hasMatch(value)) {
      return s.tr('validation_password_strong');
    }
    return null;
  }

  Future<void> _send() async {
    final s = ref.read(stringsProvider);
    final phoneErr = _validatePhone(s);
    if (phoneErr != null) {
      setState(() => _error = phoneErr);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res =
          await ref.read(authServiceProvider).forgotPassword(_phoneDigits);
      if (!mounted) return;
      setState(() => _sent = true);
      final mockCode = kDebugMode ? res['debugCode']?.toString() : null;
      showLaniToast(
        context,
        title: mockCode != null && mockCode.isNotEmpty
            ? '${s.tr('otp_sent')}: $mockCode'
            : s.tr('otp_sent'),
      );
    } catch (e) {
      if (!mounted) return;
      showLaniErrorToast(context, ApiErrors.message(e, s.valueOrNull));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset() async {
    final s = ref.read(stringsProvider);
    final phoneErr = _validatePhone(s);
    final otpErr = InputValidators.otpCode(_code.text, s.tr('validation_otp'));
    final passErr = _validatePassword(s);
    final err = phoneErr ?? otpErr ?? passErr;
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authServiceProvider).resetPassword(
            phone: _phoneDigits,
            code: _code.text.trim(),
            password: _pass.text.trim(),
          );
      if (!mounted) return;
      showLaniToast(context, title: s.tr('password_reset_ok'));
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      showLaniErrorToast(context, ApiErrors.message(e, s.valueOrNull));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    return LayoutBuilder(
      builder: (context, constraints) {
        final kb = MediaQuery.viewInsetsOf(context).bottom;
        final screen = MediaQuery.sizeOf(context).height;
        final lifted = constraints.maxHeight.isFinite &&
            constraints.maxHeight <= screen - kb + 8;
        return Padding(
      padding: EdgeInsets.only(bottom: lifted ? 0 : kb),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  s.tr('reset_password_title'),
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 16),
                IntlPhoneField(
                  controller: _phone,
                  iraqOnly: true,
                  enabled: !_sent,
                  label: s.tr('phone'),
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                ),
                if (_sent) ...[
                  const SizedBox(height: 4),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: LaniSpringTap(
                      onTap: _busy
                          ? null
                          : () {
                              setState(() {
                                _sent = false;
                                _code.clear();
                                _pass.clear();
                                _error = null;
                              });
                            },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 4,
                          horizontal: 8,
                        ),
                        child: Text(
                          s.tr('change_phone'),
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  LaniTextField(
                    controller: _code,
                    label: s.tr('otp_code'),
                    keyboardType: TextInputType.number,
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                  ),
                  const SizedBox(height: 12),
                  LaniTextField(
                    controller: _pass,
                    label: s.tr('new_password'),
                    obscure: true,
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: context.theme.colors.destructive,
                      fontSize: 13,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: _busy
                ? Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: FCircularProgress(),
                    ),
                  )
                : LaniPrimaryButton(
                    icon: _sent ? FLucideIcons.check : FLucideIcons.send,
                    label: _sent ? s.tr('done') : s.tr('send_otp'),
                    onPress: _sent ? _reset : _send,
                  ),
          ),
        ],
      ),
    );
      },
    );
  }
}
