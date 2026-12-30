import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../sync/pos_distribution.dart';

/// Marketplace → POS owner login against main API (`/api/auth/pos-login`).
class PosSupplierAuth {
  PosSupplierAuth({this.mainApiBase = 'https://api.lanicenter.com'});

  final String mainApiBase;

  Uri _u(String path) => Uri.parse('$mainApiBase$path');

  Future<Map<String, dynamic>> login({
    required String identifier,
    required String password,
  }) async {
    final ticket = await posDistributionTicket(mainApiBase);
    final res = await http.post(
      _u('/api/auth/pos-login'),
      headers: {
        'Content-Type': 'application/json',
        'X-Client': 'lani-pos',
        if (Platform.isAndroid) 'X-Platform': 'android',
        if (ticket != null && ticket.isNotEmpty) 'X-Distribution': ticket,
      },
      body: jsonEncode({'identifier': identifier, 'password': password}),
    );
    return _decode(res);
  }

  Future<Map<String, dynamic>> verify2fa({
    required String challengeId,
    required String code,
    String method = 'totp',
  }) async {
    final ticket = await posDistributionTicket(mainApiBase);
    final res = await http.post(
      _u('/api/auth/2fa/verify'),
      headers: {
        'Content-Type': 'application/json',
        'X-Client': 'lani-pos',
        if (Platform.isAndroid) 'X-Platform': 'android',
        if (ticket != null && ticket.isNotEmpty) 'X-Distribution': ticket,
      },
      body: jsonEncode({
        'challengeId': challengeId,
        'code': code,
        'method': method,
      }),
    );
    return _decode(res);
  }

  Map<String, dynamic> _decode(http.Response res) {
    Map<String, dynamic> body = {};
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map) body = Map<String, dynamic>.from(decoded);
    } catch (_) {
      body = {'error': res.body};
    }
    body['_httpStatus'] = res.statusCode;
    body['_ok'] = res.statusCode >= 200 && res.statusCode < 300;
    return body;
  }
}
