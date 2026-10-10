import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import '../helpers/platform_capabilities.dart';

/// Controls the Lani POS Nest API from the Flutter desktop app.
class ServerHostControl {
  ServerHostControl._();
  static final ServerHostControl instance = ServerHostControl._();

  static const apiUnit = 'lanicenter-pos-api';
  static const localHealth = 'http://127.0.0.1:3000/health';
  static const publicHealth = 'https://api.lanicenter.com/api/pos/health';

  Future<String> unitState(String unit) async {
    final r = await Process.run('systemctl', ['is-active', unit]);
    final out = (r.stdout as String).trim();
    if (out.isNotEmpty) return out;
    return 'unknown';
  }

  Future<Map<String, dynamic>> snapshot() async {
    final api = await unitState(apiUnit);
    final local = await _probe(localHealth);
    final pub = await _probe(publicHealth);
    return {
      'api': api,
      'localOk': local['ok'] == true,
      'localBody': local['body'],
      'publicOk': pub['ok'] == true,
      'publicBody': pub['body'],
      'time': DateTime.now().toIso8601String(),
    };
  }

  Future<Map<String, dynamic>> _probe(String url) async {
    try {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
      final req = await client.getUrl(Uri.parse(url));
      final res = await req.close().timeout(const Duration(seconds: 5));
      final body = await res.transform(utf8.decoder).join();
      client.close(force: true);
      final ok = res.statusCode == 200 && body.contains('"status"');
      return {'ok': ok, 'body': body, 'code': res.statusCode};
    } catch (e) {
      return {'ok': false, 'body': e.toString()};
    }
  }

  Future<String> startAll() async => _systemctl(['start', apiUnit]);

  Future<String> stopAll() async => _systemctl(['stop', apiUnit]);

  Future<String> restartAll({bool rebuild = true}) async {
    final buf = StringBuffer();
    if (rebuild) {
      buf.writeln(await _rebuild());
    }
    buf.writeln(await _systemctl(['restart', apiUnit]));
    return buf.toString().trim();
  }

  Future<String> _rebuild() async {
    final serverDir = _serverDir();
    if (serverDir == null) return 'Rebuild skipped (pos-api folder not found).';
    final r = await Process.run(
      'npm',
      ['run', 'build'],
      workingDirectory: serverDir,
      runInShell: true,
    );
    if (r.exitCode == 0) return 'Build: OK';
    return 'Build failed:\n${r.stderr}';
  }

  String? _serverDir() {
    final candidates = <String>[
      '${Directory.current.path}/server/pos-api',
      '/home/adminuser/Documents/flutterprojects/lanicenterproject/server/pos-api',
    ];
    for (final c in candidates) {
      if (File('$c/package.json').existsSync()) return c;
    }
    return null;
  }

  /// Prefer graphical pkexec on Linux; fall back to sudo -n then plain systemctl.
  Future<String> _systemctl(List<String> args) async {
    final full = ['systemctl', ...args];
    if (Platform.isLinux) {
      final pk = await Process.run('pkexec', full);
      if (pk.exitCode == 0) {
        return '${args.join(' ')}: OK';
      }
      final sn = await Process.run('sudo', ['-n', ...full]);
      if (sn.exitCode == 0) {
        return '${args.join(' ')}: OK';
      }
      debugPrint('pkexec/sudo failed: ${pk.stderr} ${sn.stderr}');
      return '${args.join(' ')} failed — approve the system password dialog, or run:\n  sudo systemctl ${args.join(' ')}';
    }
    final r = await Process.run('systemctl', args);
    if (r.exitCode == 0) return '${args.join(' ')}: OK';
    return '${args.join(' ')} failed: ${r.stderr}';
  }

  /// Open Server Manager in a brand-new OS window (second app process).
  static Future<void> openInNewWindow() async {
    if (!PosPlatform.supportsServerManager) {
      throw UnsupportedError('Server Manager window is desktop-only');
    }
    final exe = Platform.resolvedExecutable;
    await Process.start(
      exe,
      const ['--server-manager'],
      mode: ProcessStartMode.detached,
      environment: Platform.environment,
    );
  }
}
