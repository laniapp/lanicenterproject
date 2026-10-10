import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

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
}
