import 'dart:io';

enum DesktopUninstallResult { started, missing, failed }

/// Removes a Lani desktop install. Only known install folders are touched.
class DesktopUninstaller {
  DesktopUninstaller._();

  static Future<DesktopUninstallResult> remove({
    required String appName,
    required String linuxSlug,
  }) async {
    try {
      if (Platform.isMacOS) return await _mac(appName);
      if (Platform.isWindows) return await _windows(appName);
      if (Platform.isLinux) return await _linux(appName, linuxSlug);
    } catch (_) {
      return DesktopUninstallResult.failed;
    }
    return DesktopUninstallResult.missing;
  }

  static String _quote(String path) => "'${path.replaceAll("'", r"'\''")}'";

  static Future<void> _detachRemove(List<String> paths) async {
    final script = File(
      '${Directory.systemTemp.path}/lani-uninstall-${paths.first.hashCode}.sh',
    );
    final body = StringBuffer('#!/bin/bash\nsleep 0.6\n');
    for (final path in paths) {
      body.writeln('rm -rf ${_quote(path)}');
    }
    await script.writeAsString(body.toString());
    await Process.run('chmod', ['u+x', script.path]);
    await Process.start(
      '/bin/bash',
      [script.path],
      mode: ProcessStartMode.detached,
    );
  }

  static Future<DesktopUninstallResult> _mac(String appName) async {
    final home = Platform.environment['HOME'] ?? '';
    final paths = <String>[
      '/Applications/$appName.app',
      if (home.isNotEmpty) '$home/Applications/$appName.app',
    ];
    final present = paths.where((p) => Directory(p).existsSync()).toList();
    if (present.isEmpty) return DesktopUninstallResult.missing;
    await _detachRemove(present);
    final exe = Platform.resolvedExecutable;
    if (present.any((p) => exe.startsWith('$p/'))) exit(0);
    return DesktopUninstallResult.started;
  }

  static Future<DesktopUninstallResult> _windows(String appName) async {
    final beside = File('${File(Platform.resolvedExecutable).parent.path}\\unins000.exe');
    if (beside.existsSync()) {
      await Process.start(
        beside.path,
        ['/VERYSILENT'],
        mode: ProcessStartMode.detached,
      );
      exit(0);
    }
    final roots = <String>[
      Platform.environment['ProgramFiles'] ?? r'C:\Program Files',
      Platform.environment['ProgramFiles(x86)'] ?? r'C:\Program Files (x86)',
      Platform.environment['LOCALAPPDATA'] ?? '',
    ].where((root) => root.isNotEmpty);
    for (final root in roots) {
      final unins = File('$root\\$appName\\unins000.exe');
      if (!unins.existsSync()) continue;
      await Process.start(
        unins.path,
        ['/VERYSILENT'],
        mode: ProcessStartMode.detached,
      );
      exit(0);
    }
    return DesktopUninstallResult.missing;
  }

  static Future<DesktopUninstallResult> _linux(
    String appName,
    String linuxSlug,
  ) async {
    final home = Platform.environment['HOME'] ?? '';
    final paths = <String>[
      '/opt/$linuxSlug',
      if (home.isNotEmpty) '$home/.local/share/$linuxSlug',
      if (home.isNotEmpty) '$home/Applications/$appName',
    ];
    final present = paths.where((p) => Directory(p).existsSync()).toList();
    if (present.isEmpty) return DesktopUninstallResult.missing;
    await _detachRemove(present);
    final exe = Platform.resolvedExecutable;
    if (present.any((p) => exe.startsWith('$p/'))) exit(0);
    return DesktopUninstallResult.started;
  }
}
