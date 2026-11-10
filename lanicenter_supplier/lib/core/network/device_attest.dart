import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _deviceCheck = MethodChannel('lanicenter/device_check');
const _integrity = MethodChannel('lanicenter/play_integrity');

bool _started = false;

/// Asks Apple or Google whether this phone is banned, once per launch.
Future<void> ensureDeviceAttest(Dio dio, {required String projectNumber}) {
  if (_started || kIsWeb) return Future<void>.value();
  if (defaultTargetPlatform != TargetPlatform.iOS &&
      defaultTargetPlatform != TargetPlatform.android) {
    return Future<void>.value();
  }
  _started = true;
  return _send(dio, projectNumber);
}

String _nonce() {
  final bytes = List<int>.generate(24, (_) => Random.secure().nextInt(256));
  return base64Url.encode(bytes).replaceAll('=', '');
}

Future<void> _send(Dio dio, String projectNumber) async {
  try {
    String? deviceCheck;
    String? integrity;
    String? nonce;
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      deviceCheck = await _deviceCheck.invokeMethod<String>('token');
    } else {
      nonce = _nonce();
      integrity = await _integrity.invokeMethod<String>('token', {
        'nonce': nonce,
        'projectNumber': projectNumber,
      });
    }
    final hasCheck = deviceCheck != null && deviceCheck.isNotEmpty;
    final hasIntegrity = integrity != null && integrity.isNotEmpty;
    if (!hasCheck && !hasIntegrity) return;
    await dio.post<void>('/api/device/attest', data: {
      'deviceCheckToken': ? (hasCheck ? deviceCheck : null),
      'integrityToken': ? (hasIntegrity ? integrity : null),
      'nonce': ? (nonce != null && nonce.isNotEmpty ? nonce : null),
    });
  } catch (_) {}
}
