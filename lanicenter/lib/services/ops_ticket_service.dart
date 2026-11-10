import 'dart:io' show Platform;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:lanicenter/core/constants/api_constants.dart';
import 'package:lanicenter/core/constants/app_info.dart';
import 'package:lanicenter/core/network/api_client.dart';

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
    List<String>? breadcrumbs,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.opsTickets,
      data: {
        'category': category,
        'originalText': message,
        'locale': locale,
        if (errorKey != null && errorKey.isNotEmpty) 'errorKey': errorKey,
        'breadcrumbs': breadcrumbs ?? [],
        'appVersion': AppInfo.version,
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
    List<String>? breadcrumbs,
    bool repairTried = false,
    bool repairOk = false,
    bool openTicket = true,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.opsDiagnose,
      data: {
        'category': category,
        'errorKey': errorKey,
        'locale': locale,
        if (message != null && message.isNotEmpty) 'originalText': message,
        'breadcrumbs': breadcrumbs ?? [],
        'repairTried': repairTried,
        'repairOk': repairOk,
        'openTicket': openTicket,
        'appVersion': AppInfo.version,
        'platform': _platform,
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  static bool isAuthRequired(Object e) {
    return e is DioException && e.response?.statusCode == 401;
  }
}
