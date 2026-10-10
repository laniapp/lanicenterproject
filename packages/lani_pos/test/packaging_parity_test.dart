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

  test('windows apps.json mirror includes pos', () {
    final candidate = File('../../packaging/windows/apps.json');
    final appsFile = File('packaging/windows/apps.json').existsSync()
        ? File('packaging/windows/apps.json')
        : candidate;
    expect(appsFile.existsSync(), isTrue);
    final apps = jsonDecode(appsFile.readAsStringSync()) as Map<String, dynamic>;
    expect(apps.containsKey('pos'), isTrue);
    expect(apps['pos']['flutterDir'], 'lanicenter_pos');
  });

  test('POS setup icon asset exists', () {
    final icon = File('../../packaging/windows/assets/setup-pos.ico').existsSync()
        ? File('../../packaging/windows/assets/setup-pos.ico')
        : File('packaging/windows/assets/setup-pos.ico');
    expect(icon.existsSync(), isTrue);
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
