import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Captures Flutter / zone errors so they show clearly in `flutter run`
/// / `adb logcat` and can be filtered into [debug/phone_errors.txt] via
/// `scripts/watch_phone_logs.sh`.
class DeviceLog {
  DeviceLog._();

  static const _tag = '[LANI_ERR]';
  static const _infoTag = '[LANI_LOG]';
  static final _recent = <String>[];
  static const _maxRecent = 80;

  static List<String> get recent => List.unmodifiable(_recent);

  static void install() {
    FlutterError.onError = (details) {
      final msg = details.exceptionAsString();
      final stack = details.stack?.toString() ?? '';
      error('FlutterError', msg, stack);
      // Still dump the Flutter-formatted report for IDE deep-links.
      FlutterError.presentError(details);
    };

    PlatformDispatcher.instance.onError = (error, stack) {
      DeviceLog.error('PlatformError', '$error', stack.toString());
      return true;
    };
  }

  static void info(String message) {
    final line = '$_infoTag $message';
    _remember(line);
    debugPrint(line);
  }

  static void error(String kind, String message, [String? stack]) {
    final buf = StringBuffer()
      ..writeln('$_tag ========== $kind ==========')
      ..writeln('$_tag $message');
    if (stack != null && stack.trim().isNotEmpty) {
      final short = stack.split('\n').take(18).join('\n');
      buf.writeln('$_tag --- stack ---');
      for (final line in short.split('\n')) {
        buf.writeln('$_tag $line');
      }
    }
    buf.writeln('$_tag ============================');
    final text = buf.toString().trimRight();
    _remember(text);
    // One print per line so adb/flutter logs stay readable.
    for (final line in text.split('\n')) {
      debugPrint(line);
    }
  }

  static void api(String method, String path, int? status, Object? err) {
    if (err == null && (status == null || status < 400)) return;
    error(
      'API',
      jsonEncode({
        'method': method,
        'path': path,
        'status': status,
        'error': '$err',
      }),
    );
  }

  static void _remember(String text) {
    _recent.add('${DateTime.now().toIso8601String()} $text');
    while (_recent.length > _maxRecent) {
      _recent.removeAt(0);
    }
  }
}
