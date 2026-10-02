/// Minimal dart:io stand-ins so Android-only code compiles on Flutter web.
class File {
  File(this.path);
  final String path;
  Future<bool> exists() async => false;
  Future<File> delete() async => this;
}

class Platform {
  static bool get isAndroid => false;
  static bool get isIOS => false;
  static bool get isMacOS => false;
  static bool get isLinux => false;
  static bool get isWindows => false;
  static bool get isFuchsia => false;
  static String get operatingSystem => 'web';
}

enum ProcessStartMode { normal, inheritStdio, detached, detachedWithStdio }

class Process {
  static Future<Process> start(
    String executable,
    List<String> arguments, {
    ProcessStartMode mode = ProcessStartMode.normal,
  }) async {
    throw UnsupportedError('Process is not available on web');
  }
}
