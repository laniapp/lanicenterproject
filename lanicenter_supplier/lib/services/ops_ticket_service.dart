import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:lanicenter_supplier/core/constants/api_constants.dart';
import 'package:lanicenter_supplier/core/network/api_client.dart';

class OpsTicketService {
  OpsTicketService(this._api);

  final ApiClient _api;

  String get _platform {
    if (kIsWeb) return 'web';
    try {
      if (Platform.isIOS) return 'ios';
      if (Platform.isAndroid) return 'android';
      if (Platform.isMacOS) return 'macos';
      if (Platform.isWindows) return 'windows';
      if (Platform.isLinux) return 'linux';
    } catch (_) {}
    return 'unknown';
  }

  Future<String> submitBug({
    required String category,
    required String message,
    required String locale,
    String? errorKey,
    String appVersion = '',
  }) async {
    final res = await _api.dio.post(
      ApiConstants.opsTickets,
      data: {
        'category': category,
        'originalText': message,
        'locale': locale,
        if (errorKey != null && errorKey.isNotEmpty) 'errorKey': errorKey,
        'appVersion': appVersion,
        'platform': _platform,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return '${data['ticketId'] ?? ''}';
  }

  Future<Map<String, dynamic>> diagnose({
    required String errorKey,
    required String locale,
    String category = 'crash',
    String? message,
    bool repairTried = false,
    bool repairOk = false,
    bool openTicket = true,
    String appVersion = '',
  }) async {
    final res = await _api.dio.post(
      ApiConstants.opsDiagnose,
      data: {
        'category': category,
        'errorKey': errorKey,
        'locale': locale,
        if (message != null && message.isNotEmpty) 'originalText': message,
        'repairTried': repairTried,
        'repairOk': repairOk,
        'openTicket': openTicket,
        'appVersion': appVersion,
        'platform': _platform,
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }
}
