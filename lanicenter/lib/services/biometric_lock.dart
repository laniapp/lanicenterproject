// File: lib/services/biometric_lock.dart
import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart';
import 'package:local_auth_darwin/local_auth_darwin.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum BiometricCapability {
  unsupported,
  noHardware,
  notEnrolled,
  ready,
}

class BiometricAuthResult {
  const BiometricAuthResult({
    required this.success,
    this.canceled = false,
    this.errorKey,
    this.detail,
  });

  final bool success;
  final bool canceled;
  final String? errorKey;
  final String? detail;

  static const ok = BiometricAuthResult(success: true);
}

/// App lock via the phone system biometric / PIN / pattern / password.
class BiometricLock {
  BiometricLock({LocalAuthentication? auth})
      : _auth = auth ?? LocalAuthentication();

  static const _key = 'lani_biometric_lock_v1';
  final LocalAuthentication _auth;

  Future<bool> get enabled async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key) ?? false;
  }

  Future<void> setEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, value);
  }

  Future<BiometricCapability> capability() async {
    try {
      final supported = await _auth.isDeviceSupported();
      if (!supported) return BiometricCapability.unsupported;

      final canBio = await _auth.canCheckBiometrics;
      final enrolled = await _auth.getAvailableBiometrics();
      if (canBio && enrolled.isNotEmpty) return BiometricCapability.ready;

      // Device has screen lock (PIN/pattern) even without fingerprint enrolled.
      if (supported) {
        return enrolled.isEmpty
            ? BiometricCapability.notEnrolled
            : BiometricCapability.ready;
      }
      return BiometricCapability.noHardware;
    } catch (_) {
      return BiometricCapability.unsupported;
    }
  }

  Future<bool> get canUse async {
    final c = await capability();
    return c == BiometricCapability.ready ||
        c == BiometricCapability.notEnrolled;
  }

  /// Labels for enrolled sensors (fingerprint / face / iris…).
  Future<List<BiometricType>> enrolledTypes() async {
    try {
      return await _auth.getAvailableBiometrics();
    } catch (_) {
      return const [];
    }
  }

  String methodsSummary(List<BiometricType> types, {required bool rtl}) {
    if (types.isEmpty) {
      return rtl ? 'PIN / نەخشە / وشەی نھێنی' : 'PIN / pattern / password';
    }
    final labels = <String>{};
    for (final t in types) {
      switch (t) {
        case BiometricType.fingerprint:
          labels.add(rtl ? 'پەنجەمۆر' : 'Fingerprint');
        case BiometricType.face:
          labels.add(rtl ? 'دەموچاو' : 'Face');
        case BiometricType.iris:
          labels.add(rtl ? 'عنبیە' : 'Iris');
        case BiometricType.strong:
        case BiometricType.weak:
          labels.add(rtl ? 'بایۆمەتری' : 'Biometric');
      }
    }
    labels.add(rtl ? 'یان قوفڵی شاشە' : 'or screen lock');
    return labels.join(' · ');
  }

  /// Prompt system BiometricPrompt / LocalAuthentication.
  /// Allows fingerprint, face, **and** device PIN/pattern/password.
  Future<BiometricAuthResult> authenticate({
    required String reason,
    String? title,
    String? hint,
    String? cancel,
    String? fallbackTitle,
    bool force = false,
  }) async {
    if (!force && !await enabled) return BiometricAuthResult.ok;

    final cap = await capability();
    if (cap == BiometricCapability.unsupported ||
        cap == BiometricCapability.noHardware) {
      return BiometricAuthResult(
        success: false,
        errorKey: 'biometric_unavailable',
      );
    }

    try {
      final ok = await _auth.authenticate(
        localizedReason: reason,
        authMessages: <AuthMessages>[
          AndroidAuthMessages(
            signInTitle: title ?? 'Lani Center',
            signInHint: hint ?? 'Fingerprint, face, or device PIN',
            cancelButton: cancel ?? 'Cancel',
          ),
          IOSAuthMessages(
            cancelButton: cancel ?? 'Cancel',
            localizedFallbackTitle: fallbackTitle ?? 'Use passcode',
          ),
        ],
        // false → system may fall back to PIN / pattern / password
        biometricOnly: false,
        // smoother Face Unlock (no extra confirm dialog)
        sensitiveTransaction: false,
        persistAcrossBackgrounding: true,
      );
      return BiometricAuthResult(success: ok, canceled: !ok);
    } on LocalAuthException catch (e) {
      return _mapException(e);
    } catch (e) {
      if (kDebugMode) {
        // ignore: avoid_print
        if (kDebugMode) {
          // ignore: avoid_print
          print('[BiometricLock] $e');
        }
      }
      return BiometricAuthResult(
        success: false,
        errorKey: 'biometric_failed',
        detail: e.toString(),
      );
    }
  }

  BiometricAuthResult _mapException(LocalAuthException e) {
    switch (e.code) {
      case LocalAuthExceptionCode.userCanceled:
      case LocalAuthExceptionCode.systemCanceled:
      case LocalAuthExceptionCode.timeout:
      case LocalAuthExceptionCode.userRequestedFallback:
        return BiometricAuthResult(
          success: false,
          canceled: true,
          errorKey: 'biometric_canceled',
        );
      case LocalAuthExceptionCode.noBiometricHardware:
      case LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable:
      case LocalAuthExceptionCode.uiUnavailable:
      case LocalAuthExceptionCode.noCredentialsSet:
        return BiometricAuthResult(
          success: false,
          errorKey: 'biometric_unavailable',
          detail: e.description,
        );
      case LocalAuthExceptionCode.temporaryLockout:
      case LocalAuthExceptionCode.biometricLockout:
        return BiometricAuthResult(
          success: false,
          errorKey: 'biometric_lockout',
          detail: e.description,
        );
      case LocalAuthExceptionCode.noBiometricsEnrolled:
        return BiometricAuthResult(
          success: false,
          errorKey: 'biometric_not_enrolled',
          detail: e.description,
        );
      default:
        return BiometricAuthResult(
          success: false,
          errorKey: 'biometric_failed',
          detail: e.description,
        );
    }
  }

  /// Enable lock only after a successful system auth.
  Future<BiometricAuthResult> enableWithChallenge({
    required String reason,
    String? title,
    String? hint,
    String? cancel,
    String? fallbackTitle,
  }) async {
    final result = await authenticate(
      reason: reason,
      title: title,
      hint: hint,
      cancel: cancel,
      fallbackTitle: fallbackTitle,
      force: true,
    );
    if (result.success) {
      await setEnabled(true);
    }
    return result;
  }

  Future<void> disable() => setEnabled(false);
}
