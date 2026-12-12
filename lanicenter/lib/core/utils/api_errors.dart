// File: lib/core/utils/api_errors.dart
import 'package:dio/dio.dart';
import 'package:lanicenter/l10n/app_locale.dart';

class ApiErrors {
  ApiErrors._();

  static const _fallback = {
    'err_network': 'Network problem. Please try again.',
    'err_timeout': 'The server took too long. Please try again.',
    'err_unauthorized': 'Please sign in again.',
    'err_device_banned': 'This device is blocked.',
    'err_generic': 'Something went wrong. Try again.',
    'err_open_orders': 'Finish open orders before closing the account.',
    'err_otp_invalid': 'Invalid or expired code.',
    'err_phone_verify_required':
        'Verify your phone number before continuing.',
    'err_phone_taken': 'Phone already registered.',
    'err_phone_registered': 'Phone already registered.',
    'err_phone_not_registered': 'This phone is not registered. Create an account.',
    'err_email_registered': 'Email already registered.',
    'err_invalid_credentials': 'Invalid credentials',
    'err_google_login_disabled': 'Google Sign-In is not available.',
    'err_google_token_invalid': 'Google sign-in failed. Try again.',
    'err_google_sign_in_cancelled': 'Google sign-in was cancelled.',
    'err_wrong_password': 'Current password is incorrect.',
    'err_out_of_stock': 'Some items are out of stock.',
    'err_product_not_found': 'Product not found.',
    'err_product_not_found_org': 'Product not found for your organization.',
    'err_insufficient_stock': 'Not enough stock for this item.',
    'validation_password_strong':
        'Password must be at least 8 characters and include a letter and a digit.',
    'err_inquiry_restricted':
        "Don't include phone numbers, locations, or account names.",
    'err_qi_card_holder': 'Enter the cardholder name.',
    'err_qi_card_number': 'Enter a valid card number.',
    'err_qi_card_cvc': 'Enter a valid CVC.',
    'err_qi_card_expiry': 'Enter a valid expiry (MM/YY).',
    'err_qi_card_declined':
        'Card was declined. Check details or try another card.',
    'err_qi_charge_failed': 'Payment failed. Please try again.',
    'err_qi_mark_paid':
        'Payment succeeded but order update failed. Contact support.',
    'err_qi_auth_required':
        'Additional authentication is required. Try again or pick another method.',
    'err_qi_mobile_config': 'SuperQi is not configured.',
    'err_payment_method': 'This order is not a SuperQi payment.',
    'err_payment_not_pending': 'Order is not awaiting payment.',
    'err_payment_unavailable': 'This payment method is not available.',
  };

  static String _t(AppStrings? s, String key) {
    if (s != null) {
      final v = s.t(key);
      if (v != key) return v;
    }
    return _fallback[key] ?? key;
  }

  /// The phone has no route to Lani: no link, a timeout, or the tunnel is down.
  static bool isUnreachable(Object error) {
    if (error is! DioException) return false;
    final status = error.response?.statusCode;
    if (status == 502 ||
        status == 503 ||
        status == 504 ||
        status == 520 ||
        status == 522 ||
        status == 523 ||
        status == 530) {
      return true;
    }
    return _isConnectivityFailure(error);
  }

  /// True only for real connectivity failures — not cancel, not generic unknown.
  static bool _isConnectivityFailure(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionError:
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.sendTimeout:
        return true;
      case DioExceptionType.cancel:
        return false;
      case DioExceptionType.unknown:
        final blob = '${error.message ?? ''} ${error.error ?? ''}'.toLowerCase();
        return blob.contains('socketexception') ||
            blob.contains('failed host lookup') ||
            blob.contains('network is unreachable') ||
            blob.contains('connection refused') ||
            blob.contains('connection reset') ||
            blob.contains('software caused connection abort') ||
            blob.contains('broken pipe') ||
            blob.contains('timed out') ||
            blob.contains('os error');
      default:
        return false;
    }
  }

  static bool _isTimeout(DioException error) {
    return error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        '${error.message ?? ''} ${error.error ?? ''}'
            .toLowerCase()
            .contains('timed out');
  }

  static String? _keyFromMap(Map data) {
    final raw = data['errorKey'] ?? data['error_key'] ?? data['code'];
    final key = raw?.toString().trim() ?? '';
    if (key.isEmpty) return null;
    if (_fallback.containsKey(key) || key.startsWith('err_')) return key;
    return null;
  }

  /// Infer a specific payment errorKey from English / Qi error text.
  static String? _qiKeyFromText(String raw) {
    final t = raw.toLowerCase();
    if (t.contains('payment system by pan') ||
        t.contains('invalid pan') ||
        t.contains('invalid card') ||
        t.contains('card number') ||
        t.contains('unknown pan')) {
      return 'err_qi_card_number';
    }
    if (t.contains('cvv') || t.contains('cvc') || t.contains('security code')) {
      return 'err_qi_card_cvc';
    }
    if (t.contains('expir') || t.contains('exp date')) {
      return 'err_qi_card_expiry';
    }
    if (t.contains('cardholder') || t.contains('holder name')) {
      return 'err_qi_card_holder';
    }
    if (t.contains('declin') ||
        t.contains('do not honor') ||
        t.contains('insufficient') ||
        t.contains('authentication_failed')) {
      return 'err_qi_card_declined';
    }
    if (t.contains('qi create failed') || t.contains('superqi')) {
      return 'err_qi_charge_failed';
    }
    return null;
  }

  static String? _flattenServerMsg(Object? data) {
    if (data == null) return null;
    if (data is String) return data;
    if (data is Map) {
      final err = data['error'];
      if (err is Map) {
        final desc = err['description'] ?? err['message'];
        if (desc != null) return desc.toString();
      }
      final msg = data['error'] ?? data['message'] ?? data['errorMessage'];
      if (msg is Map) {
        return (msg['description'] ?? msg['message'] ?? msg).toString();
      }
      if (msg != null) return msg.toString();
    }
    return data.toString();
  }

  static String message(Object error, [AppStrings? s]) {
    if (error is StateError) {
      final raw = error.message.trim();
      if (raw.startsWith('err_')) {
        return _t(s, raw);
      }
      final m = raw.toLowerCase();
      if (m.contains('not available') || m.contains('product')) {
        return _t(s, 'err_product_not_found');
      }
      if (m.contains('google') || m.contains('sha-1') || m.contains('sha1')) {
        return _t(s, 'err_google_signin_interrupted');
      }
    }
    if (error is DioException) {
      final status = error.response?.statusCode;
      final data = error.response?.data;
      String? key;
      String? serverMsg;

      if (data is Map) {
        key = _keyFromMap(Map<dynamic, dynamic>.from(data));
        serverMsg = _flattenServerMsg(data);
      } else if (data is String) {
        serverMsg = data;
      }

      // Prefer explicit API errorKey (localized).
      if (key != null && key.isNotEmpty) {
        return _t(s, key);
      }

      // Infer specific Qi/card failures from text before generic fallback.
      final inferred = _qiKeyFromText(serverMsg ?? error.message ?? '');
      if (inferred != null) return _t(s, inferred);

      if (status == 502 ||
          status == 503 ||
          status == 504 ||
          status == 520 ||
          status == 522 ||
          status == 523 ||
          status == 530) {
        return _t(s, 'err_network');
      }
      if (status == 401) return _t(s, 'err_unauthorized');
      if (status == 403) return _t(s, 'err_unauthorized');
      if (status == 402) return _t(s, 'err_qi_card_declined');
      if (error.type == DioExceptionType.cancel) {
        return _t(s, 'err_generic');
      }
      if (_isConnectivityFailure(error)) {
        if (_isTimeout(error)) return _t(s, 'err_timeout');
        return _t(s, 'err_network');
      }
      if (serverMsg != null && serverMsg.trim().isNotEmpty) {
        final m = serverMsg.trim();
        // Machine codes → generic.
        if (RegExp(r'^[a-z][a-z0-9_]{2,60}$').hasMatch(m) && m.contains('_')) {
          return _t(s, 'err_generic');
        }
        // Keep non-English / non-ASCII server text (already localized upstream).
        if (RegExp(r'[^\x00-\x7F]').hasMatch(m)) {
          return m;
        }
        return _t(s, 'err_generic');
      }
      return _t(s, 'err_generic');
    }
    final inferred = _qiKeyFromText(error.toString());
    if (inferred != null) return _t(s, inferred);
    return _t(s, 'err_generic');
  }
}
