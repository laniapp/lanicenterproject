import 'dart:io' show Platform;

import 'package:dio/dio.dart';
import 'package:lanicenter_supplier/core/constants/api_constants.dart';
import 'package:lanicenter_supplier/core/debug/device_log.dart';
import 'package:lanicenter_supplier/core/network/device_attest.dart';
import 'package:lanicenter_supplier/core/network/hardware_id.dart';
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

bool _isTransientDioError(DioException e) {
  switch (e.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.connectionError:
      return true;
    case DioExceptionType.unknown:
      // DNS blips / socket drops often arrive as unknown + SocketException.
      final blob = '${e.message ?? ''} ${e.error ?? ''}'.toLowerCase();
      return blob.contains('socketexception') ||
          blob.contains('failed host lookup') ||
          blob.contains('network is unreachable') ||
          blob.contains('connection refused') ||
          blob.contains('connection reset') ||
          blob.contains('software caused connection abort') ||
          blob.contains('broken pipe') ||
          blob.contains('timed out');
    case DioExceptionType.badResponse:
      final code = e.response?.statusCode ?? 0;
      return code == 408 || code == 429 || code >= 500;
    default:
      return false;
  }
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
        // Distant CF edges + flaky mobile DNS need more headroom than 20s.
        connectTimeout: const Duration(seconds: 45),
        receiveTimeout: const Duration(seconds: 60),
        sendTimeout: const Duration(seconds: 45),
        headers: {
          'Accept': 'application/json',
          'X-Client': 'lanicenter-supplier-flutter',
          'User-Agent': _clientUserAgent(),
        },
      ),
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          if (!ApiConstants.hasLaunchOverride) {
            final picked = ApiConstants.originFor(options.uri.path);
            if (picked.isNotEmpty) options.baseUrl = picked;
          }
          // Never send Content-Type on GET/HEAD — some WAFs / CF edges reject it.
          final m = options.method.toUpperCase();
          if (m == 'GET' || m == 'HEAD' || m == 'DELETE') {
            options.headers.remove(Headers.contentTypeHeader);
            options.contentType = null;
          } else {
            options.headers.putIfAbsent(
              Headers.contentTypeHeader,
              () => 'application/json',
            );
          }
          String? token;
          try {
            token = await _tokenStorage.accessToken;
          } catch (_) {}
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          final lang = languageCode?.call() ?? 'ckb';
          options.headers['Accept-Language'] = lang;
          // Keep UA on every request (some proxies strip defaults).
          options.headers['User-Agent'] = _clientUserAgent();
          options.headers['X-Client'] = 'lanicenter-supplier-flutter';
          String deviceId;
          try {
            deviceId = await _tokenStorage.deviceId();
          } catch (_) {
            deviceId = '';
          }
          if (deviceId.isNotEmpty) {
            options.headers['X-Device-Id'] = deviceId;
          }
          final hardware = await hardwareHeader();
          if (hardware != null && hardware.isNotEmpty) {
            options.headers['X-Hardware-Id'] = hardware;
          }
          final path = options.uri.path;
          final proving = path.contains('/device/attest') ||
              path.contains('/device/distribution');
          if (Platform.isAndroid) {
            options.headers['X-Platform'] = 'android';
          }
          if (!proving) {
            await ensureDeviceAttest(_dio, projectNumber: '810942201147');
            if (distributionBlocked) {
              handler.reject(
                DioException(
                  requestOptions: options,
                  type: DioExceptionType.badResponse,
                  message: 'distribution_blocked',
                ),
              );
              return;
            }
            final ticket = distributionTicket;
            if (ticket != null && ticket.isNotEmpty) {
              options.headers['X-Distribution'] = ticket;
            }
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          final status = error.response?.statusCode;
          final body = error.response?.data;
          if (status == 403 &&
              body is Map &&
              body['errorKey'] == 'distribution_blocked') {
            distributionBlocked = true;
          }
          final path = error.requestOptions.path;
          final method = error.requestOptions.method;
          final isAuthEndpoint = path.contains('/api/auth/login-pass') ||
              path.contains('/api/auth/2fa/verify') ||
              path.contains('/api/auth/send-otp') ||
              path.contains('/api/auth/verify-otp') ||
              path.contains('/api/auth/device/verify');
          if (!(status == 401 && isAuthEndpoint)) {
            final pathLower = path.toLowerCase();
            final isPushToken = pathLower.contains('/push-token');
            final isTimeout = error.type == DioExceptionType.connectionTimeout ||
                error.type == DioExceptionType.receiveTimeout ||
                error.type == DioExceptionType.connectionError;
            // Push unregister / offline noise — skip.
            if (!(isPushToken && isTimeout)) {
              DeviceLog.api(
                method,
                path,
                status,
                '${error.type} ${error.message} ${error.error}',
              );
            }
          }

          // Transient network / 5xx / DNS — retry before surfacing "کێشەی تۆڕ".
          final attempt =
              (error.requestOptions.extra['lani_retry'] as int?) ?? 0;
          final maxAttempts = status == 429 ? 2 : 3;
          if (attempt < maxAttempts &&
              _isTransientDioError(error) &&
              !isAuthEndpoint) {
            var waitMs = status == 429
                ? 1200 * (attempt + 1)
                : 450 * (attempt + 1);
            final ra = error.response?.headers.value('retry-after');
            final raSec = int.tryParse(ra ?? '');
            if (status == 429 && raSec != null && raSec > 0) {
              waitMs = (raSec * 1000).clamp(800, 8000);
            }
            await Future<void>.delayed(Duration(milliseconds: waitMs));
            try {
              final opts = error.requestOptions;
              opts.extra['lani_retry'] = attempt + 1;
              final clone = await _dio.fetch(opts);
              return handler.resolve(clone);
            } catch (_) {
              /* fall through */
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
