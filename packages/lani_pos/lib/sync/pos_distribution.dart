import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

const _integrity = MethodChannel('lanicenter/play_integrity');
const _installGrant = MethodChannel('lanicenter/install_grant');

/// Same Play Cloud project as the buyer app. Play Console must link POS to it.
const posPlayProjectNumber = '1044838992864';

String? _ticket;

/// Play-licensed install, or the SSO grant for the official certificate.
/// Empty when this Android build is not allowed to connect.
Future<String?> posDistributionTicket(String baseUrl) async {
  if (!Platform.isAndroid) return null;
  final cached = _ticket;
  if (cached != null && cached.isNotEmpty) return cached;
  final nonce = _nonce();
  String? integrity;
  try {
    integrity = await _integrity.invokeMethod<String>('token', {
      'nonce': nonce,
      'projectNumber': posPlayProjectNumber,
    });
  } catch (_) {
    integrity = null;
  }
  if (integrity == null || integrity.isEmpty) return null;
  final parsed = Uri.parse(baseUrl);
  final origin = parsed.hasPort
      ? '${parsed.scheme}://${parsed.host}:${parsed.port}'
      : '${parsed.scheme}://${parsed.host}';
  final res = await http.post(
    Uri.parse('$origin/api/device/distribution'),
    headers: {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'X-Client': 'LaniCenter-POS',
      'X-Platform': 'android',
      'User-Agent': 'LaniCenter-POS',
    },
    body: jsonEncode({
      'integrityToken': integrity,
      'nonce': nonce,
      if (await _grant() case final grant?) 'installGrant': grant,
    }),
  );
  if (res.statusCode == 403) return null;
  try {
    final decoded = jsonDecode(res.body);
    if (decoded is Map && decoded['ticket'] is String) {
      final ticket = (decoded['ticket'] as String).trim();
      if (ticket.isNotEmpty) _ticket = ticket;
      return _ticket;
    }
  } catch (_) {}
  return null;
}

Future<String?> _grant() async {
  try {
    final grant = await _installGrant.invokeMethod<String>('consume');
    if (grant == null || grant.isEmpty) return null;
    return grant;
  } catch (_) {
    return null;
  }
}

String _nonce() {
  final bytes = List<int>.generate(24, (_) => Random.secure().nextInt(256));
  return base64Url.encode(bytes).replaceAll('=', '');
}
