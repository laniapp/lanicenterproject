import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';

class ApiErrors {
  ApiErrors._();

  static const _fallback = {
    'err_network': 'Network problem. Please try again.',
    'err_timeout': 'The server took too long. Please try again.',
    'err_unauthorized': 'Please sign in again.',
    'err_forbidden': 'You do not have permission for this action.',
    'err_not_found': 'This could not be found. Try again later.',
    'err_generic': 'Something went wrong. Try again.',
    'err_validation': 'Please check the form and try again.',
    'err_payload_too_large':
        'Image is too large for upload. Try a smaller photo or fewer images.',
    'toast_login_invalid': 'Invalid email/phone or password.',
    'toast_user_not_found': 'User not found.',
  };

  /// True only for real connectivity failures — not cancel, not generic unknown.
  static bool _isConnectivityFailure(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionError:
        return true;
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

  static String _t(AppStrings? s, String key) {
    if (s != null) {
      final v = s.t(key);
      if (v != key) return v;
    }
    return _fallback[key] ?? key;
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

      if (status == 413 ||
          (serverMsg != null &&
              serverMsg.toLowerCase().contains('too large'))) {
        return _t(s, 'err_payload_too_large');
      }

      if (key != null && key.isNotEmpty) {
        final localized = _t(s, key);
        if (localized != key) return localized;
        if (serverMsg != null && serverMsg.isNotEmpty) return serverMsg;
      }

      if (status == 401) return _t(s, 'err_unauthorized');
      if (status == 403) {
        if (serverMsg != null && serverMsg.isNotEmpty) {
          if (s != null &&
              s.lang != AppLang.en &&
              RegExp(r'^[A-Za-z0-9 ,.\-_/]+$').hasMatch(serverMsg)) {
            return _t(s, 'err_forbidden');
          }
          return serverMsg;
        }
        return _t(s, 'err_forbidden');
      }
      if (status == 404) return _t(s, 'err_not_found');

      if (error.type == DioExceptionType.cancel) {
        return _t(s, 'err_generic');
      }
      if (_isConnectivityFailure(error)) {
        if (_isTimeout(error)) return _t(s, 'err_timeout');
        return _t(s, 'err_network');
      }

      if (serverMsg != null && serverMsg.isNotEmpty) {
        // Never surface raw Dio / HTML / plain "Not Found" blobs to users.
        final looksTechnical = RegExp(
          r'DioException|SocketException|HttpException|XMLHttpRequest|'
          r'^\s*Not Found\s*$|'
          r'<html',
          caseSensitive: false,
        ).hasMatch(serverMsg);
        if (looksTechnical) return _t(s, 'err_generic');
        if (s != null &&
            s.lang != AppLang.en &&
            RegExp(r'^[A-Za-z0-9 ,.\-_/]+$').hasMatch(serverMsg)) {
          return _t(s, 'err_generic');
        }
        return serverMsg;
      }
      if (status != null) {
        return _t(s, 'err_generic');
      }
      return _t(s, 'err_generic');
    }
    final raw = error.toString();
    if (raw.contains('DioException') || raw.contains('SocketException')) {
      return _t(s, 'err_generic');
    }
    return raw.isNotEmpty ? raw : _t(s, 'err_generic');
  }

  static bool isForbidden(Object error) =>
      error is DioException && error.response?.statusCode == 403;

  static bool isUnauthorized(Object error) =>
      error is DioException && error.response?.statusCode == 401;

  static Future<void> _showErrorSheet(
    BuildContext context, {
    required String title,
    required String text,
    required String okLabel,
  }) {
    return showLaniSheet<void>(
      context: context,
      title: title,
      mainAxisMaxRatio: 0.45,
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SelectableText(
                text,
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.4,
                  color: LaniOcean.muted,
                ),
              ),
              const SizedBox(height: 20),
              LaniSpringButton(
                label: okLabel,
                onPress: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
        );
      },
    );
  }

  static void showSnack(BuildContext context, WidgetRef ref, Object error) {
    final s = ref.read(stringsProvider).valueOrNull;
    final text = message(error, s);
    showLaniToast(
      context,
      title: text,
      variant: FToastVariant.destructive,
      icon: const Icon(FLucideIcons.circleAlert),
      actionLabel: s?.tr('details') ?? 'Details',
      onAction: () {
        _showErrorSheet(
          context,
          title: s?.tr('error') ?? 'Error',
          text: text,
          okLabel: s?.tr('cancel') ?? 'OK',
        );
      },
    );
  }

  static Future<void> showErrorDialog(
    BuildContext context,
    WidgetRef ref,
    Object error,
  ) async {
    final s = ref.read(stringsProvider).valueOrNull;
    final text = message(error, s);
    await _showErrorSheet(
      context,
      title: s?.tr('error') ?? 'Error',
      text: text,
      okLabel: s?.tr('cancel') ?? 'OK',
    );
  }

  static void showMessage(BuildContext context, String text) {
    showLaniToast(context, title: text);
  }
}

/// Back-compat for older call sites.
String apiErrorMessage(Object error, {String fallback = 'Something went wrong'}) {
  final msg = ApiErrors.message(error);
  return msg == 'err_generic' ? fallback : msg;
}

bool isForbidden(Object error) => ApiErrors.isForbidden(error);
