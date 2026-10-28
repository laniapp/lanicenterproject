// File: lib/services/telemetry.dart
import 'dart:async';
import 'package:lanicenter/core/io_compat.dart';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:lanicenter/core/constants/api_constants.dart';
import 'package:lanicenter/core/constants/app_info.dart';

/// Crash + analytics → POST `/api/storefront/telemetry` (homeserver only).
class Telemetry {
  Telemetry._();
  static final Telemetry instance = Telemetry._();

  Dio? _dio;
  bool _busy = false;
  final _queue = <Map<String, dynamic>>[];
  Timer? _flushTimer;

  void attachDio(Dio dio) => _dio = dio;

  Future<void> install() async {
    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      unawaited(
        recordError(
          details.exceptionAsString(),
          details.stack,
          fatal: false,
          name: 'flutter_error',
        ),
      );
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      unawaited(
        recordError('$error', stack, fatal: true, name: 'platform_error'),
      );
      return true;
    };
  }

  Future<void> logEvent(String name, [Map<String, dynamic>? meta]) {
    return _enqueue({
      'kind': 'event',
      'name': name,
      'meta': meta,
      'platform': _platform,
      'appVersion': AppInfo.version,
    });
  }

  Future<void> recordError(
    String message,
    StackTrace? stack, {
    bool fatal = false,
    String name = 'error',
  }) {
    return _enqueue({
      'kind': fatal ? 'crash' : 'error',
      'name': name,
      'message': message.length > 500 ? message.substring(0, 500) : message,
      'stack': stack == null
          ? null
          : (stack.toString().length > 3500
              ? stack.toString().substring(0, 3500)
              : stack.toString()),
      'platform': _platform,
      'appVersion': AppInfo.version,
    });
  }

  String get _platform {
    if (kIsWeb) return 'web';
    try {
      return Platform.operatingSystem;
    } catch (_) {
      return 'unknown';
    }
  }

  Future<void> _enqueue(Map<String, dynamic> payload) async {
    if (kDebugMode) {
      // ignore: avoid_print
      print('[telemetry] ${payload['kind']} ${payload['name'] ?? payload['message']}');
    }
    _queue.add(payload);
    if (_queue.length > 40) _queue.removeAt(0);
    // Debounce flushes — avoid a POST per UI event (hurts scroll + rate limits).
    _flushTimer?.cancel();
    final urgent = payload['kind'] == 'crash';
    if (urgent) {
      await _flush();
      return;
    }
    _flushTimer = Timer(const Duration(milliseconds: 750), () {
      unawaited(_flush());
    });
  }

  Future<void> _flush() async {
    if (_busy || _dio == null || _queue.isEmpty) return;
    _busy = true;
    try {
      while (_queue.isNotEmpty) {
        final item = _queue.removeAt(0);
        try {
          await _dio!.post(
            ApiConstants.telemetry,
            data: item,
            options: Options(
              sendTimeout: const Duration(seconds: 4),
              receiveTimeout: const Duration(seconds: 4),
              validateStatus: (c) => c != null && c < 500,
            ),
          );
        } catch (_) {
          break;
        }
      }
    } finally {
      _busy = false;
    }
  }
}
