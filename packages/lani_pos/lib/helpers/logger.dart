import 'package:flutter/foundation.dart';

/// A simple logger utility to replace print statements in production code
class Logger {
  /// Log a debug message
  static void debug(String message) {
    if (kDebugMode) {
      debugPrint('DEBUG: $message');
    }
  }

  /// Log an error message
  static void error(String message) {
    debugPrint('ERROR: $message');
  }

  /// Log an info message
  static void info(String message) {
    if (kDebugMode) {
      debugPrint('INFO: $message');
    }
  }
}
