import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';

class ApiErrors {
  ApiErrors._();

  static const _fallback = {
    'err_network': 'Network problem. Please try again.',
    'err_timeout': 'The server took too long. Please try again.',
    'err_unauthorized': 'Please sign in again.',
    'err_forbidden': 'You do not have permission for this action.',
    'err_generic': 'Something went wrong. Try again.',
    'err_otp_delivery_failed': 'The code could not be sent. Try again.',
    'err_phone_not_registered': 'No operator account uses this phone.',
    'err_validation': 'Please check the form and try again.',
    'toast_login_invalid': 'Invalid email or password.',
    'err_platform_session_expired': 'Platform session expired.',
    'err_platform_signin_required': 'Platform sign-in required.',
    'err_only_platform_owner_staff': 'Only a platform OWNER can do this.',
    'err_suspend_reason_required': 'Suspension reason is required.',
    'err_email_password_required': 'Email and password are required.',
    'err_name_email_password_required': 'Name, email, and password required.',
    'err_password_min_6': 'Password must be at least 6 characters.',
    'err_current_password_invalid': 'Current password is incorrect.',
    'err_seller_name_required': 'Supporter name is required.',
    'err_seller_name_exists': 'Supporter name already exists.',
    'err_platform_email_in_use': 'Platform email already in use.',
    'err_email_in_use': 'Email already in use.',
    'err_cannot_deactivate_self': 'Cannot deactivate your own account.',
    'err_ops_owner_only': 'This operator account cannot sign in.',
    'err_ops_reactivate_pending':
        'Waiting for the other owner to approve reactivation. One approval is pending. This is not a successful sign-in.',
    'err_ops_cannot_delete_owner': 'Owners cannot delete each other.',
    'err_ops_cannot_demote_owner':
        'Ops owners cannot be demoted; deactivate instead.',
  };

  static String _t(AppStrings? s, String key) {
    if (s != null) {
      final v = s.t(key);
      if (v != key) return v;
    }
    return _fallback[key] ?? key;
  }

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
            blob.contains('connection failed') ||
            blob.contains('operation not permitted') ||
            blob.contains('software caused connection abort') ||
            blob.contains('broken pipe') ||
            blob.contains('handshake') ||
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

  static String message(Object error, [AppStrings? s]) {
    if (error is DioException) {
      final status = error.response?.statusCode;
      final data = error.response?.data;
      String? key;
      String? serverMsg;
      if (data is Map) {
        key = data['errorKey']?.toString();
        serverMsg = (data['error'] ?? data['message'])?.toString();
      } else if (data is String && data.trim().isNotEmpty) {
        serverMsg = data.trim();
      }

      if (key != null && key.isNotEmpty) {
        final localized = _t(s, key);
        if (localized != key) return localized;
        if (s != null && s.lang != AppLang.en) return _t(s, 'err_generic');
        if (serverMsg != null && serverMsg.isNotEmpty) return serverMsg;
      }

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
      if (status == 403) {
        if (serverMsg != null && serverMsg.isNotEmpty) return serverMsg;
        return _t(s, 'err_forbidden');
      }

      if (error.type == DioExceptionType.cancel) {
        return _t(s, 'err_generic');
      }
      if (_isConnectivityFailure(error)) {
        if (_isTimeout(error)) return _t(s, 'err_timeout');
        return _t(s, 'err_network');
      }

      if (serverMsg != null && serverMsg.isNotEmpty) return serverMsg;
      if (status != null) return '${_t(s, 'err_generic')} (HTTP $status)';
      return _t(s, 'err_generic');
    }
    final raw = error.toString();
    final key = raw.startsWith('Bad state: ')
        ? raw.substring('Bad state: '.length)
        : raw;
    final localized = _t(s, key);
    if (localized != key) return localized;
    return raw.isNotEmpty ? raw : _t(s, 'err_generic');
  }

  static bool isForbidden(Object error) =>
      error is DioException && error.response?.statusCode == 403;

  static bool isUnauthorized(Object error) =>
      error is DioException && error.response?.statusCode == 401;

  static void showSnack(BuildContext context, WidgetRef ref, Object error) {
    final s = ref.read(stringsProvider).valueOrNull;
    showLaniErrorToast(context, message(error, s));
  }

  static void showMessage(BuildContext context, String text) {
    showLaniToast(context, title: text);
  }
}
