import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:lani_design/lani_design.dart';

const _deviceCheck = MethodChannel('lanicenter/device_check');
const _integrity = MethodChannel('lanicenter/play_integrity');
const _installGrant = MethodChannel('lanicenter/install_grant');

bool _started = false;
Future<void>? _inflight;

/// Short-lived proof that this Android build is Play or the SSO installer.
String? distributionTicket;

/// True after the server refuses this build.
bool distributionBlocked = false;

/// Asks Apple or Google whether this phone is banned, and on Android asks
/// the server for a distribution ticket.
Future<void> ensureDeviceAttest(Dio dio, {required String projectNumber}) {
  if (kIsWeb) return Future<void>.value();
  if (defaultTargetPlatform != TargetPlatform.iOS &&
      defaultTargetPlatform != TargetPlatform.android) {
    return Future<void>.value();
  }
  if (distributionBlocked || distributionTicket != null) return Future<void>.value();
  if (_started && defaultTargetPlatform != TargetPlatform.android) {
    return Future<void>.value();
  }
  _inflight ??= _send(dio, projectNumber).whenComplete(() => _inflight = null);
  return _inflight!;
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
    _started = true;
    await dio.post<void>('/api/device/attest', data: {
      'deviceCheckToken': ? (hasCheck ? deviceCheck : null),
      'integrityToken': ? (hasIntegrity ? integrity : null),
      'nonce': ? (nonce != null && nonce.isNotEmpty ? nonce : null),
    });
    if (defaultTargetPlatform != TargetPlatform.android || nonce == null) return;
    if (integrity == null || integrity.isEmpty) return;
    var grant = await readLaniInstallGrant();
    try {
      final fromIntent = await _installGrant.invokeMethod<String>('consume');
      if (fromIntent != null && fromIntent.isNotEmpty) grant = fromIntent;
    } catch (_) {}
    final response = await dio.post<Object>('/api/device/distribution', data: {
      'integrityToken': integrity,
      'nonce': nonce,
      'installGrant': ? (grant != null && grant.isNotEmpty ? grant : null),
    });
    final body = response.data;
    if (body is Map && body['ticket'] is String && (body['ticket'] as String).isNotEmpty) {
      distributionTicket = body['ticket'] as String;
    }
  } on DioException catch (error) {
    if (error.response?.statusCode == 403) distributionBlocked = true;
  } catch (_) {}
}
