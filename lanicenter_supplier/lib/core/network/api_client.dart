import 'dart:io' show Platform;

import 'package:dio/dio.dart';
import 'package:lanicenter_supplier/core/constants/api_constants.dart';
import 'package:lanicenter_supplier/core/debug/device_log.dart';
import 'package:lanicenter_supplier/core/network/token_storage.dart';

typedef LanguageCodeGetter = String Function();
typedef UnauthorizedHandler = void Function();

String _clientUserAgent() {
  final os = Platform.operatingSystem; // android | ios | …
  final ver = Platform.operatingSystemVersion.replaceAll('\n', ' ');
  final short = ver.length > 48 ? '${ver.substring(0, 48)}…' : ver;
  return 'LaniSupplier/${ApiConstants.appVersion} '
      '(Flutter; $os; $short)';
}

class ApiClient {
  ApiClient({
    required this._tokenStorage,
    this.languageCode,
    this.onUnauthorized,
  }) {
    _dio = Dio(
      BaseOptions(
        baseUrl: ApiConstants.baseUrl,
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 60),
        sendTimeout: const Duration(seconds: 60),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'X-Client': 'lanicenter-supplier-flutter',
          'User-Agent': _clientUserAgent(),
        },
      ),
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _tokenStorage.accessToken;
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          final lang = languageCode?.call() ?? 'ckb';
          options.headers['Accept-Language'] = lang;
          // Keep UA on every request (some proxies strip defaults).
          options.headers['User-Agent'] = _clientUserAgent();
          options.headers['X-Client'] = 'lanicenter-supplier-flutter';
          final deviceId = await _tokenStorage.deviceId();
          options.headers['X-Device-Id'] = deviceId;
          handler.next(options);
        },
        onError: (error, handler) async {
          final status = error.response?.statusCode;
          final path = error.requestOptions.path;
          final method = error.requestOptions.method;
          final isAuthEndpoint = path.contains('/api/auth/login-pass') ||
              path.contains('/api/auth/2fa/verify');
          if (!(status == 401 && isAuthEndpoint)) {
            final pathLower = path.toLowerCase();
            final isPushToken = pathLower.contains('/push-token');
            final isTimeout = error.type == DioExceptionType.connectionTimeout ||
                error.type == DioExceptionType.receiveTimeout ||
                error.type == DioExceptionType.connectionError;
            // Push unregister / offline noise — skip.
            if (!(isPushToken && isTimeout)) {
              DeviceLog.api(method, path, status, error.message);
            }
          }
          if (status == 401 && !isAuthEndpoint) {
            await _tokenStorage.clear();
            onUnauthorized?.call();
          }
          handler.next(error);
        },
      ),
    );
  }

  late final Dio _dio;
  final TokenStorage _tokenStorage;
  LanguageCodeGetter? languageCode;
  UnauthorizedHandler? onUnauthorized;

  Dio get dio => _dio;
}
