import 'package:dio/dio.dart';
import 'package:lanicenter_admin/core/constants/api_constants.dart';
import 'package:lanicenter_admin/core/network/api_client.dart';
import 'package:lanicenter_admin/core/network/token_storage.dart';
import 'package:lanicenter_admin/models/platform_operator.dart';
import 'package:lanicenter_admin/services/phone_verify_flow.dart';

class PlatformLoginResult {
  const PlatformLoginResult.ok(this.user)
      : mfaToken = null,
        needsPasswordTotp = false;
  const PlatformLoginResult.mfaToken(this.mfaToken)
      : user = null,
        needsPasswordTotp = false;
  const PlatformLoginResult.passwordTotp()
      : user = null,
        mfaToken = null,
        needsPasswordTotp = true;

  final PlatformOperator? user;
  final String? mfaToken;
  final bool needsPasswordTotp;

  bool get requires2FA =>
      needsPasswordTotp || (mfaToken != null && mfaToken!.isNotEmpty);
}

class PlatformAuthService {
  PlatformAuthService({
    required ApiClient apiClient,
    required TokenStorage tokenStorage,
  })  : _api = apiClient,
        _tokens = tokenStorage;

  final ApiClient _api;
  final TokenStorage _tokens;

  Future<PlatformLoginResult> login({
    required String email,
    required String password,
    String? totpCode,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.platformLogin,
      data: {
        'email': email.trim().toLowerCase(),
        'password': password,
        if (totpCode != null && totpCode.isNotEmpty) 'totpCode': totpCode,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    if (data['status'] == 'mfa_required' || data['challenge'] == 'totp') {
      return const PlatformLoginResult.passwordTotp();
    }
    final token = '${data['token'] ?? ''}';
    final user = PlatformOperator.fromJson(
      Map<String, dynamic>.from(data['user'] as Map),
    );
    await _tokens.saveToken(token);
    return PlatformLoginResult.ok(user);
  }

  /// Admin phone sign-in: OTPIQ SMS / Telegram / WhatsApp codes.
  Future<PhoneVerifyStart> startLoginOtp({
    required String phone,
    required String provider,
  }) {
    return PhoneVerifyFlow(_api).start(
      endpoint: ApiConstants.platformSendLoginOtp,
      phoneNumber: phone,
      provider: provider,
      extra: {'app': 'admin'},
    );
  }

  Future<PlatformLoginResult> verifyLoginOtp({
    required String phone,
    String? code,
    String? verificationKey,
    String? totpCode,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.platformVerifyLoginOtp,
      data: {
        'phone': phone,
        if (code != null && code.isNotEmpty) 'code': code,
        if (verificationKey != null && verificationKey.isNotEmpty)
          'verificationKey': verificationKey,
        if (totpCode != null && totpCode.isNotEmpty) 'totpCode': totpCode,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    if (data['status'] == 'mfa_required') {
      final mfa = '${data['mfaToken'] ?? ''}';
      if (mfa.isEmpty) return const PlatformLoginResult.passwordTotp();
      return PlatformLoginResult.mfaToken(mfa);
    }
    final token = '${data['token'] ?? ''}';
    final user = PlatformOperator.fromJson(
      Map<String, dynamic>.from(data['user'] as Map),
    );
    await _tokens.saveToken(token);
    return PlatformLoginResult.ok(user);
  }

  Future<PlatformOperator> verifyLoginMfa({
    required String mfaToken,
    required String code,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.platformVerifyLoginMfa,
      data: {'mfaToken': mfaToken, 'code': code},
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    final token = '${data['token'] ?? ''}';
    final user = PlatformOperator.fromJson(
      Map<String, dynamic>.from(data['user'] as Map),
    );
    await _tokens.saveToken(token);
    return user;
  }

  Future<PlatformLoginResult> loginWithPhone({
    required String phone,
    required String provider,
    String? smsCode,
    String? totpCode,
  }) async {
    if (smsCode != null && smsCode.trim().isNotEmpty) {
      return verifyLoginOtp(
        phone: phone,
        code: smsCode.trim(),
        totpCode: totpCode,
      );
    }
    final started = await startLoginOtp(phone: phone, provider: provider);
    throw PhoneOtpPending(started);
  }

  Future<PhoneVerifyStart> startSignupOtp({
    required String phone,
    required String provider,
  }) {
    return PhoneVerifyFlow(_api).start(
      endpoint: ApiConstants.platformSendSignupOtp,
      phoneNumber: phone,
      provider: provider,
      extra: {'app': 'admin'},
    );
  }

  Future<bool> get hasToken async {
    final token = await _tokens.accessToken;
    return token != null && token.isNotEmpty;
  }

  Future<PlatformOperator?> me() async {
    final token = await _tokens.accessToken;
    if (token == null || token.isEmpty) return null;
    try {
      final res = await _api.dio.get(ApiConstants.platformMe);
      final data = Map<String, dynamic>.from(res.data as Map);
      return PlatformOperator.fromJson(
        Map<String, dynamic>.from(data['user'] as Map),
      );
    } on DioException catch (e) {
      // Only treat auth failures as logged-out; keep session on network blips.
      final code = e.response?.statusCode;
      if (code == 401 || code == 403) return null;
      rethrow;
    }
  }

  Future<void> logout() async {
    try {
      await _api.dio.post(ApiConstants.platformLogout);
    } catch (_) {
      // still clear local session
    }
    await _tokens.clear();
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _api.dio.post(
      ApiConstants.platformChangePassword,
      data: {
        'currentPassword': currentPassword,
        'newPassword': newPassword,
      },
    );
  }
}

class PhoneOtpPending implements Exception {
  PhoneOtpPending(this.start);
  final PhoneVerifyStart start;

  @override
  String toString() => 'Enter the SMS code to continue';
}
