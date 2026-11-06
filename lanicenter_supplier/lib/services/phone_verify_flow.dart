import 'package:lanicenter_supplier/core/network/api_client.dart';

/// OTPIQ OTP start helper. WhatsApp, then SMS if WhatsApp does not deliver.
class PhoneVerifyFlow {
  PhoneVerifyFlow(this._api);

  final ApiClient _api;

  Future<PhoneVerifyStart> start({
    required String endpoint,
    required String phoneNumber,
    required String provider,
    Map<String, dynamic>? extra,
  }) async {
    final res = await _api.dio.post(
      endpoint,
      data: {
        'phoneNumber': phoneNumber,
        'phone': phoneNumber,
        'provider': provider,
        ...?extra,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return PhoneVerifyStart.fromJson(data);
  }
}

class PhoneVerifyStart {
  PhoneVerifyStart({
    required this.mode,
    this.challengeId,
    this.phoneNumber,
    this.debugCode,
    this.provider,
  });

  final String mode; // otp
  final String? challengeId;
  final String? phoneNumber;
  final String? debugCode;
  final String? provider;

  factory PhoneVerifyStart.fromJson(Map<String, dynamic> data) {
    return PhoneVerifyStart(
      mode: '${data['mode'] ?? 'otp'}',
      challengeId: data['challengeId']?.toString(),
      phoneNumber: data['phoneNumber']?.toString() ?? data['phone']?.toString(),
      debugCode: data['debugCode']?.toString(),
      provider: data['provider']?.toString(),
    );
  }
}
