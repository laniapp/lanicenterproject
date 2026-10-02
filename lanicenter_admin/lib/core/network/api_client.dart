import 'package:dio/dio.dart';
import 'package:lanicenter_admin/core/constants/api_constants.dart';
import 'package:lanicenter_admin/core/network/token_storage.dart';

typedef LanguageCodeGetter = String Function();
typedef UnauthorizedHandler = void Function();

class ApiClient {
  ApiClient(
    this._tokenStorage, {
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
          'X-Client': 'lanicenter-admin-flutter',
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
          final lang = languageCode?.call() ?? 'en';
          options.headers['Accept-Language'] = lang;
          final deviceId = await _tokenStorage.deviceId();
          options.headers['X-Device-Id'] = deviceId;
          handler.next(options);
        },
        onError: (error, handler) async {
          final status = error.response?.statusCode;
          final path = error.requestOptions.path;
          final isAuthEndpoint = path.contains('/api/platform/login');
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
