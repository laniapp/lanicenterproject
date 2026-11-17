// File: lib/core/network/api_client.dart
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:lanicenter/core/constants/api_constants.dart';
import 'package:lanicenter/core/network/device_attest.dart';
import 'package:lanicenter/core/network/hardware_id.dart';
import 'package:lanicenter/core/network/token_storage.dart';

typedef TokenRefresher = Future<bool> Function();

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
  ApiClient({required this._tokenStorage, this._onRefresh}) {
    _dio = Dio(
      BaseOptions(
        baseUrl: ApiConstants.baseUrl,
        // Cloud emulators (Appetize) + distant CF edges need more headroom.
        connectTimeout: const Duration(seconds: 45),
        receiveTimeout: const Duration(seconds: 60),
        sendTimeout: const Duration(seconds: 45),
        headers: {
          'Accept': 'application/json',
          'X-Client': 'lanicenter-flutter',
          'Accept-Language': 'ckb',
          // Match the real OS — spoofing iPhone on Android confused device
          // detection / WAF and contributed to bad storefront responses.
          'User-Agent': defaultTargetPlatform == TargetPlatform.iOS
              ? 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) '
                  'AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 '
                  'LaniCenter/flutter'
              : defaultTargetPlatform == TargetPlatform.android
                  ? 'Mozilla/5.0 (Linux; Android 14; Mobile) '
                      'AppleWebKit/537.36 (KHTML, like Gecko) '
                      'Chrome/124.0.0.0 Mobile Safari/537.36 '
                      'LaniCenter/flutter'
                  : 'LaniCenter/flutter',
        },
      ),
    );
    // Use Dio's default TLS path. A prior custom connectionFactory returned a
    // plain Socket for https:// and Cloudflare answered
    // "400 The plain HTTP request was sent to HTTPS port".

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
          final token = await _tokenStorage.accessToken;
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          final deviceId = await _tokenStorage.deviceId();
          options.headers['X-Device-Id'] = deviceId;
          final hardware = await hardwareHeader();
          if (hardware != null && hardware.isNotEmpty) {
            options.headers['X-Hardware-Id'] = hardware;
          }
          final path = options.uri.path;
          final proving = path.contains('/device/attest') ||
              path.contains('/device/distribution');
          if (defaultTargetPlatform == TargetPlatform.android) {
            options.headers['X-Platform'] = 'android';
          }
          if (!proving) {
            await ensureDeviceAttest(_dio, projectNumber: '1044838992864');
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
          final isAuthCall =
              path.contains('/auth/login') ||
              path.contains('/auth/register') ||
              path.contains('/auth/refresh');

          if (kDebugMode) {
            final uri = error.requestOptions.uri;
            final body = error.response?.data;
            final snippet = body == null
                ? ''
                : (body.toString().length > 240
                    ? '${body.toString().substring(0, 240)}…'
                    : body.toString());
            debugPrint(
              '[api] FAIL ${error.requestOptions.method} $uri '
              'status=$status type=${error.type} body=$snippet',
            );
          }

          // Transient network / 5xx — retry a few times (Appetize cold start).
          // 429: fewer retries + longer backoff so we do not stampede the gateway.
          final attempt =
              (error.requestOptions.extra['lani_retry'] as int?) ?? 0;
          final maxAttempts = status == 429 ? 2 : 3;
          if (attempt < maxAttempts &&
              _isTransientDioError(error) &&
              !isAuthCall) {
            var waitMs = status == 429
                ? 1200 * (attempt + 1)
                : 400 * (attempt + 1);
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

          if (status == 401 && !isAuthCall && !_refreshing) {
            _refreshing = true;
            try {
              final ok = _onRefresh != null ? await _onRefresh() : false;
              if (ok) {
                final token = await _tokenStorage.accessToken;
                final opts = error.requestOptions;
                opts.headers['Authorization'] = 'Bearer $token';
                final clone = await _dio.fetch(opts);
                _refreshing = false;
                return handler.resolve(clone);
              }
            } catch (e) {
              debugPrint('[api] token refresh retry failed: $e');
            } finally {
              _refreshing = false;
            }
          }
          handler.next(error);
        },
      ),
    );
  }

  late final Dio _dio;
  final TokenStorage _tokenStorage;
  final TokenRefresher? _onRefresh;
  bool _refreshing = false;

  Dio get dio => _dio;

  void updateBaseUrl(String url) {
    _dio.options.baseUrl = url.replaceAll(RegExp(r'/$'), '');
  }
}
