import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lani_pos/constants/app_constants.dart';

/// Ensures Windows packaging knows about the POS app (phone + PC shell).
void main() {
  test('root packaging/apps.json defines pos with Windows + Linux outputs', () {
    final root = File('packaging/apps.json');
    // When running from packages/lani_pos, resolve repo root.
    final appsFile = root.existsSync()
        ? root
        : File('../../packaging/apps.json');
    expect(appsFile.existsSync(), isTrue, reason: 'packaging/apps.json missing');

    final apps = jsonDecode(appsFile.readAsStringSync()) as Map<String, dynamic>;
    expect(apps.containsKey('pos'), isTrue);
    final pos = apps['pos'] as Map<String, dynamic>;
    expect(pos['flutterDir'], 'lanicenter_pos');
    expect(pos['binary'], 'lanicenter_pos');
    expect(pos['outExe'], 'lanicenter-pos-windows.exe');
    expect(pos['displayName'], 'Lani POS');
    expect(pos['setupIcon'], contains('setup-pos.ico'));
  });

  test('windows apps.json mirror includes pos with same ids/paths as root', () {
    File resolve(String rel) {
      final f = File(rel);
      return f.existsSync() ? f : File('../../$rel');
    }

    final rootApps = jsonDecode(resolve('packaging/apps.json').readAsStringSync())
        as Map<String, dynamic>;
    final winApps =
        jsonDecode(resolve('packaging/windows/apps.json').readAsStringSync())
            as Map<String, dynamic>;
    expect(winApps.containsKey('pos'), isTrue);
    final rootPos = rootApps['pos'] as Map<String, dynamic>;
    final winPos = winApps['pos'] as Map<String, dynamic>;
    for (final key in [
      'flutterDir',
      'binary',
      'appId',
      'outExe',
      'outDeb',
      'displayName',
      'iconSrc',
      'winIcon',
      'setupIcon',
      'publishDir',
    ]) {
      expect(winPos[key], rootPos[key], reason: 'pos.$key mirror mismatch');
    }
    expect(winPos['appId'], 'com.lanicenter.pos');
  });

  test('POS packaging asset paths exist (Setup.exe build is Windows-only)', () {
    String resolvePath(String rel) {
      if (File(rel).existsSync() || Directory(rel).existsSync()) return rel;
      return '../../$rel';
    }

    bool existsFileOrDir(String rel) {
      final path = resolvePath(rel);
      return File(path).existsSync() || Directory(path).existsSync();
    }

    final appsFile = File(resolvePath('packaging/apps.json'));
    final apps = jsonDecode(appsFile.readAsStringSync()) as Map<String, dynamic>;
    final pos = apps['pos'] as Map<String, dynamic>;
    for (final key in ['iconSrc', 'winIcon', 'setupIcon']) {
      final path = pos[key] as String;
      expect(existsFileOrDir(path), isTrue, reason: '$key → $path');
    }
    expect(
      existsFileOrDir(pos['publishDir'] as String),
      isTrue,
      reason: 'publishDir must exist (Setup.exe itself is Windows-only)',
    );
  });

  test('host + package pubspec semver match AppConstants.appVersion', () {
    String semver(String path) {
      final f = File(path).existsSync() ? File(path) : File('../../$path');
      expect(f.existsSync(), isTrue, reason: path);
      final line = f
          .readAsLinesSync()
          .firstWhere((l) => l.startsWith('version:'));
      final raw = line.split(':').last.trim();
      return raw.split('+').first;
    }

    expect(semver('lanicenter_pos/pubspec.yaml'), AppConstants.appVersion);
    expect(semver('packages/lani_pos/pubspec.yaml'), AppConstants.appVersion);
  });

  test('AppConstants version compare treats build suffix as equal core', () {
    expect(AppConstants.isRemoteVersionNewer('2.0.2', '2.0.1'), isTrue);
    expect(AppConstants.isRemoteVersionNewer('2.0.1', '2.0.1+6'), isFalse);
    expect(AppConstants.isRemoteVersionNewer('2.0.1+9', '2.0.1+6'), isFalse);
    expect(AppConstants.isRemoteVersionNewer('1.9.9', '2.0.1'), isFalse);
  });
}
