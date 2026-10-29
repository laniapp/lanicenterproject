import 'package:flutter/foundation.dart';

/// Client-only KYC funnel (no PII / no image bytes).
void kycLog(String event, {Map<String, Object?> extras = const {}}) {
  final payload = {
    'event': event,
    'ts': DateTime.now().toUtc().toIso8601String(),
    ...extras,
  };
  debugPrint('kyc_funnel $payload');
}
