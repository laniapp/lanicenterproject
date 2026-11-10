import 'package:dio/dio.dart';
import 'package:lanicenter_supplier/core/constants/api_constants.dart';
import 'package:lanicenter_supplier/core/network/api_client.dart';
import 'package:lanicenter_supplier/core/network/token_storage.dart';
import 'package:lanicenter_supplier/models/catalog_extra.dart';
import 'package:lanicenter_supplier/models/staff_user.dart';
import 'package:lanicenter_supplier/services/phone_verify_flow.dart';

class AuthService {
  AuthService({required ApiClient apiClient, required TokenStorage tokenStorage})
      : _api = apiClient,
        _tokens = tokenStorage;

  final ApiClient _api;
  final TokenStorage _tokens;

  LoginResult _parseLoginPayload(Map<String, dynamic> data) {
    if (data['requires2FA'] == true) {
      return LoginResult.needs2FA(
        '${data['challengeId'] ?? ''}',
        mfaEnrollment: data['mfaEnrollment'] is Map
            ? Map<String, dynamic>.from(data['mfaEnrollment'] as Map)
            : null,
      );
    }
    if (data['requiresDeviceVerification'] == true) {
      return LoginResult.needsDevice(
        challengeId: '${data['challengeId'] ?? ''}',
        deviceChannel: data['channel']?.toString(),
        maskedDestination: data['maskedDestination']?.toString(),
        mfaEnrollment: data['mfaEnrollment'] is Map
            ? Map<String, dynamic>.from(data['mfaEnrollment'] as Map)
            : null,
      );
    }
    final token = '${data['token'] ?? ''}';
    final userMap = Map<String, dynamic>.from(data['user'] as Map);
    final user = StaffUser.fromJson(userMap);
    return LoginResult.success(token, user);
  }

  Future<LoginResult> login({
    required String identifier,
    required String password,
  }) async {
    final deviceId = await _tokens.deviceId();
    final res = await _api.dio.post(
      ApiConstants.authLogin,
      data: {
        'identifier': identifier,
        'password': password,
        'deviceId': deviceId,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    final result = _parseLoginPayload(data);
    if (!result.requires2FA &&
        !result.requiresDeviceVerification &&
        result.token != null) {
      await _tokens.saveToken(result.token!);
    }
    return result;
  }

  Future<StaffUser> switchStore(String sellerId) async {
    final res = await _api.dio.post(
      ApiConstants.authSwitchStore,
      data: {'sellerId': sellerId},
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    final token = '${data['token'] ?? ''}';
    if (token.isNotEmpty) await _tokens.saveToken(token);
    return StaffUser.fromJson(Map<String, dynamic>.from(data['user'] as Map));
  }

  /// Phone sign-in via OTPIQ. WhatsApp first, SMS if WhatsApp does not deliver.
  Future<PhoneVerifyStart> startPhoneLogin({
    required String phoneNumber,
    required String provider,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.authSendOtp,
      data: {
        'phoneNumber': phoneNumber,
        'provider': provider,
        'app': 'supplier',
        'purpose': 'login',
      },
    );
    return PhoneVerifyStart.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<LoginResult> completePhoneLogin({
    required String phoneNumber,
    required String code,
  }) async {
    final deviceId = await _tokens.deviceId();
    final res = await _api.dio.post(
      ApiConstants.authVerifyOtp,
      data: {
        'phoneNumber': phoneNumber,
        'code': code,
        'deviceId': deviceId,
        'app': 'supplier',
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    final result = _parseLoginPayload(data);
    if (!result.requires2FA &&
        !result.requiresDeviceVerification &&
        result.token != null) {
      await _tokens.saveToken(result.token!);
    }
    return result;
  }

  Future<LoginResult> verify2fa({
    required String challengeId,
    required String code,
  }) async {
    final deviceId = await _tokens.deviceId();
    final res = await _api.dio.post(
      ApiConstants.authVerify2fa,
      data: {
        'challengeId': challengeId,
        'method': 'totp',
        'code': code,
        'deviceId': deviceId,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    final result = _parseLoginPayload(data);
    if (!result.requires2FA &&
        !result.requiresDeviceVerification &&
        result.token != null) {
      await _tokens.saveToken(result.token!);
    }
    return result;
  }

  Future<LoginResult> verifyDevice({
    required String challengeId,
    required String code,
  }) async {
    final deviceId = await _tokens.deviceId();
    final res = await _api.dio.post(
      ApiConstants.authDeviceVerify,
      data: {
        'challengeId': challengeId,
        'code': code,
        'deviceId': deviceId,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    final result = _parseLoginPayload(data);
    if (result.token != null) await _tokens.saveToken(result.token!);
    return result;
  }

  Future<void> resendDeviceCode({required String challengeId}) async {
    await _api.dio.post(
      ApiConstants.authDeviceResend,
      data: {'challengeId': challengeId},
    );
  }

  Future<StaffUser?> me() async {
    final token = await _tokens.accessToken;
    if (token == null || token.isEmpty) return null;
    try {
      final res = await _api.dio.get(ApiConstants.authMe);
      final data = Map<String, dynamic>.from(res.data as Map);
      return StaffUser.fromJson(Map<String, dynamic>.from(data['user'] as Map));
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      // Explicit auth rejection → session is invalid, signal logout.
      if (status == 401 || status == 403) return null;
      // Network/5xx → server unreachable; caller decides whether to preserve session.
      rethrow;
    }
  }

  /// Returns true if a local access token exists (does not validate with server).
  Future<bool> hasToken() async {
    final t = await _tokens.accessToken;
    return t != null && t.isNotEmpty;
  }

  Future<void> logout() async {
    try {
      await _api.dio
          .post(ApiConstants.authLogout)
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      // still clear local session
    }
    await _tokens.clear();
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    String? confirmPassword,
  }) async {
    await _api.dio.post(
      ApiConstants.authChangePassword,
      data: {
        'currentPassword': currentPassword,
        'newPassword': newPassword,
        'confirmPassword': ?confirmPassword,
      },
    );
  }

  Future<StaffUser> updateAccount({
    required String name,
    String? email,
    String? phoneNumber,
    String? phoneChallengeId,
    String? phoneCode,
    String? username,
    String? avatarUrl,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.authUpdateAccount,
      data: {
        'name': name,
        'email': ?email,
        'phoneNumber': ?phoneNumber,
        'phoneChallengeId': ?phoneChallengeId,
        'phoneCode': ?phoneCode,
        'username': ?username,
        'avatarUrl': ?avatarUrl,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    final userJson = data['user'] is Map
        ? Map<String, dynamic>.from(data['user'] as Map)
        : data;
    return StaffUser.fromJson(userJson);
  }

  Future<({String secret, String otpauthUrl})> totpSetupBegin() async {
    final res = await _api.dio.post(ApiConstants.authTotpSetup);
    final data = Map<String, dynamic>.from(res.data as Map);
    return (
      secret: '${data['secret'] ?? ''}',
      otpauthUrl: '${data['otpauthUrl'] ?? ''}',
    );
  }

  Future<void> totpSetupConfirm(String code) async {
    await _api.dio.post(
      ApiConstants.authTotpConfirm,
      data: {'code': code},
    );
  }

  Future<void> totpDisable(String code) async {
    await _api.dio.post(
      ApiConstants.authTotpDisable,
      data: {'code': code},
    );
  }

  Future<PhoneVerifyStart> requestPhoneChange(
    String phoneNumber, {
    String? provider,
  }) async {
    final flow = PhoneVerifyFlow(_api);
    return flow.start(
      endpoint: ApiConstants.authRequestPhoneChange,
      phoneNumber: phoneNumber,
      provider: provider ?? 'whatsapp',
    );
  }

  /// Authenticated OTPIQ for staff create/edit phone verification.
  Future<PhoneVerifyStart> requestStaffPhoneVerify(
    String phoneNumber, {
    String? provider,
  }) async {
    final flow = PhoneVerifyFlow(_api);
    return flow.start(
      endpoint: ApiConstants.authRequestStaffPhoneVerify,
      phoneNumber: phoneNumber,
      provider: provider ?? 'whatsapp',
    );
  }

  Future<({LoginSession current, List<LoginSession> sessions})>
      listSessionsDetailed() async {
    final res = await _api.dio.get(ApiConstants.authSessions);
    final data = Map<String, dynamic>.from(res.data as Map);
    final list = data['sessions'] as List? ?? [];
    final sessions = list
        .whereType<Map>()
        .map((e) => LoginSession.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final currentRaw = data['current'];
    final current = currentRaw is Map
        ? LoginSession.fromJson(Map<String, dynamic>.from(currentRaw))
        : LoginSession(
            id: 'current',
            isCurrent: true,
            device: sessions
                .where((s) => s.isCurrent)
                .map((s) => s.device)
                .followedBy(const [''])
                .first,
          );
    return (current: current.copyWith(isCurrent: true), sessions: sessions);
  }

  Future<List<LoginSession>> listSessions() async {
    final detailed = await listSessionsDetailed();
    // Current live session first, then other logins (not re-labeled as current).
    final others = detailed.sessions.where((s) => !s.isCurrent).toList();
    return [detailed.current, ...others];
  }

  Future<void> revokeOtherSessions() async {
    await _api.dio.post(ApiConstants.authRevokeOtherSessions);
  }

  /// GET `/api/auth/passkeys` — enrolled credentials for the current staff user.
  Future<List<PasskeyItem>> listPasskeys() async {
    final res = await _api.dio.get(ApiConstants.authPasskeys);
    final data = Map<String, dynamic>.from(res.data as Map);
    final list = data['passkeys'] as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => PasskeyItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// POST `/api/auth/passkey/register/options` — WebAuthn create options.
  /// [authenticatorAttachment]: `platform` (biometrics) or `cross-platform` (USB/NFC).
  Future<Map<String, dynamic>> beginPasskeyEnroll({
    String? authenticatorAttachment,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.authPasskeyRegisterOptions,
      data: {
        if (authenticatorAttachment != null &&
            authenticatorAttachment.isNotEmpty)
          'authenticatorAttachment': authenticatorAttachment,
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    final options = data['options'];
    if (options is Map) {
      return Map<String, dynamic>.from(options);
    }
    return data;
  }

  /// POST `/api/auth/passkey/register/verify` — pass a WebAuthn credential JSON.
  /// Platform authenticator ceremony is not implemented; callers should obtain
  /// [credential] from a future WebAuthn helper before invoking this.
  Future<void> finishPasskeyEnroll({
    required Map<String, dynamic> credential,
    String? label,
  }) async {
    await _api.dio.post(
      ApiConstants.authPasskeyRegisterVerify,
      data: {
        'credential': credential,
        if (label != null && label.trim().isNotEmpty) 'label': label.trim(),
      },
    );
  }

  /// DELETE `/api/auth/passkeys/:id` — no authenticator ceremony required.
  Future<void> deletePasskey(String id) async {
    await _api.dio.delete(ApiConstants.authPasskey(id));
  }

  /// POST `/api/auth/passkey/login/options` — WebAuthn get options (no ceremony).
  Future<Map<String, dynamic>> beginPasskeyLogin({String? identifier}) async {
    final res = await _api.dio.post(
      ApiConstants.authPasskeyLoginOptions,
      data: {
        if (identifier != null && identifier.trim().isNotEmpty)
          'identifier': identifier.trim(),
      },
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    final options = data['options'];
    if (options is Map) {
      return Map<String, dynamic>.from(options);
    }
    return data;
  }

  /// POST `/api/auth/passkey/login/verify` — pass a WebAuthn assertion JSON.
  /// Platform authenticator ceremony is not implemented; use [beginPasskeyLogin]
  /// for options, then call this once a credential map exists.
  Future<LoginResult> finishPasskeyLogin(
    Map<String, dynamic> credential,
  ) async {
    final deviceId = await _tokens.deviceId();
    final res = await _api.dio.post(
      ApiConstants.authPasskeyLoginVerify,
      data: {'credential': credential, 'deviceId': deviceId},
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    final result = _parseLoginPayload(data);
    if (!result.requires2FA &&
        !result.requiresDeviceVerification &&
        result.token != null) {
      await _tokens.saveToken(result.token!);
    }
    return result;
  }
}
