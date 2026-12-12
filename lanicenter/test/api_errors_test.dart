// File: test/api_errors_test.dart
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/l10n/app_locale.dart';

void main() {
  final ckb = AppStrings({
    'err_network': 'کێشەی پەیوەندی',
    'err_unauthorized': 'بچۆ ژوورەوە',
    'err_generic': 'هەڵە',
    'err_otp_invalid': 'کۆد هەڵەیە',
  }, AppLang.ckb);

  test('maps 401 to unauthorized', () {
    final err = DioException(
      requestOptions: RequestOptions(path: '/x'),
      response: Response(
        requestOptions: RequestOptions(path: '/x'),
        statusCode: 401,
      ),
      type: DioExceptionType.badResponse,
    );
    expect(ApiErrors.message(err, ckb), 'بچۆ ژوورەوە');
  });

  test('maps errorKey', () {
    final err = DioException(
      requestOptions: RequestOptions(path: '/x'),
      response: Response(
        requestOptions: RequestOptions(path: '/x'),
        statusCode: 400,
        data: {'errorKey': 'err_otp_invalid', 'error': 'bad'},
      ),
      type: DioExceptionType.badResponse,
    );
    expect(ApiErrors.message(err, ckb), 'کۆد هەڵەیە');
  });

  test('tunnel 530 counts as unreachable', () {
    final err = DioException(
      requestOptions: RequestOptions(path: '/x'),
      response: Response(
        requestOptions: RequestOptions(path: '/x'),
        statusCode: 530,
      ),
      type: DioExceptionType.badResponse,
    );
    expect(ApiErrors.isUnreachable(err), isTrue);
    expect(ApiErrors.message(err, ckb), 'کێشەی پەیوەندی');
  });

  test('connection error uses network string', () {
    final err = DioException(
      requestOptions: RequestOptions(path: '/x'),
      type: DioExceptionType.connectionError,
    );
    expect(ApiErrors.message(err, ckb), 'کێشەی پەیوەندی');
  });
}
