// File: lib/services/auth_service.dart
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:lanicenter/core/constants/api_constants.dart';
import 'package:lanicenter/core/network/api_client.dart';
import 'package:lanicenter/core/network/token_storage.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/models/buyer.dart';
import 'package:lanicenter/services/app_functions_session.dart';
import 'package:lanicenter/services/buyer_profile_cache.dart';

class AuthService {
  AuthService({
    required ApiClient apiClient,
    required TokenStorage tokenStorage,
    BuyerProfileCache? profileCache,
  }) : _api = apiClient,
       _tokens = tokenStorage,
       _profileCache = profileCache ?? BuyerProfileCache();

  final ApiClient _api;
  final TokenStorage _tokens;
  final BuyerProfileCache _profileCache;

  Future<BuyerLoginResult> login({
    required String identifier,
    required String password,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.login,
      data: {'identifier': identifier, 'password': password},
    );
    return _parseLoginResult(Map<String, dynamic>.from(res.data as Map));
  }

  Future<AuthSession> cancelDeletion({required String resumeToken}) async {
    final res = await _api.dio.post(
      ApiConstants.cancelDeletion,
      data: {'resumeToken': resumeToken},
    );
    final session = AuthSession.fromJson(Map<String, dynamic>.from(res.data));
    await _tokens.saveTokens(
      accessToken: session.accessToken,
      refreshToken: session.refreshToken,
    );
    await _persistBuyer(session.buyer);
    return session;
  }

  Future<BuyerLoginResult> loginWithGoogle({required String idToken}) async {
    final res = await _api.dio.post(
      ApiConstants.googleLogin,
      data: {'idToken': idToken},
    );
    return _parseLoginResult(Map<String, dynamic>.from(res.data as Map));
  }

  Future<AuthSession> register({
    required String name,
    String? email,
    String? phone,
    required String password,
    required String code,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.register,
      data: {
        'name': name,
        if (email != null && email.isNotEmpty) 'email': email,
        if (phone != null && phone.isNotEmpty) 'phone': phone,
        'password': password,
        'code': code,
      },
    );
    final session = AuthSession.fromJson(Map<String, dynamic>.from(res.data));
    await _tokens.saveTokens(
      accessToken: session.accessToken,
      refreshToken: session.refreshToken,
    );
    await _persistBuyer(session.buyer);
    return session;
  }

  Future<Map<String, dynamic>> sendRegisterOtp(
    String phone, {
    String provider = 'telegram',
  }) async {
    final res = await _api.dio.post(
      ApiConstants.sendRegisterOtp,
      data: {'phone': phone, 'provider': provider, 'app': 'buyer'},
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> sendLoginOtp({
    required String phone,
    required String provider,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.sendLoginOtp,
      data: {'phone': phone, 'provider': provider, 'app': 'buyer'},
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<BuyerLoginResult> verifyLoginOtp({
    required String phone,
    required String code,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.verifyLoginOtp,
      data: {'phone': phone, 'code': code},
    );
    return _parseLoginResult(Map<String, dynamic>.from(res.data as Map));
  }

  /// OTPIQ phone login: send code (Telegram → WhatsApp on server), then verify.
  Future<Map<String, dynamic>> startPhoneLogin({
    required String phone,
    required String provider,
  }) {
    return sendLoginOtp(phone: phone, provider: provider);
  }

  Future<AuthSession> verifyLogin2fa({
    required String mfaToken,
    required String code,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.verifyLogin2fa,
      data: {'mfaToken': mfaToken, 'code': code},
    );
    final session = AuthSession.fromJson(Map<String, dynamic>.from(res.data as Map));
    await _tokens.saveTokens(
      accessToken: session.accessToken,
      refreshToken: session.refreshToken,
    );
    await _persistBuyer(session.buyer);
    return session;
  }

  Future<({String secret, String otpauthUrl})> totpSetup() async {
    final res = await _api.dio.post(ApiConstants.totpSetup, data: {});
    final data = Map<String, dynamic>.from(res.data as Map);
    return (
      secret: '${data['secret'] ?? ''}',
      otpauthUrl: '${data['otpauthUrl'] ?? ''}',
    );
  }

  Future<void> totpConfirm(String code) async {
    await _api.dio.post(ApiConstants.totpConfirm, data: {'code': code});
  }

  Future<void> totpDisable({required String code, String? password}) async {
    await _api.dio.post(
      ApiConstants.totpDisable,
      data: {
        'code': code,
        if (password != null && password.isNotEmpty) 'password': password,
      },
    );
  }

  Future<BuyerLoginResult> _parseLoginResult(Map<String, dynamic> data) async {
    if (data['deletionPending'] == true &&
        '${data['resumeToken'] ?? ''}'.isNotEmpty) {
      return BuyerLoginResult.deletion(
        resumeToken: '${data['resumeToken']}',
        deletionEffectiveAt: data['deletionEffectiveAt']?.toString(),
      );
    }
    if (data['requires2FA'] == true &&
        '${data['mfaToken'] ?? ''}'.isNotEmpty) {
      return BuyerLoginResult.mfa('${data['mfaToken']}');
    }
    final session = AuthSession.fromJson(data);
    await _tokens.saveTokens(
      accessToken: session.accessToken,
      refreshToken: session.refreshToken,
    );
    await _persistBuyer(session.buyer);
    return BuyerLoginResult.session(session);
  }

  Future<bool> refresh() async {
    final refresh = await _tokens.refreshToken;
    if (refresh == null || refresh.isEmpty) return false;
    try {
      final res = await _api.dio.post(
        ApiConstants.refresh,
        data: {'refreshToken': refresh},
      );
      final session = AuthSession.fromJson(Map<String, dynamic>.from(res.data));
      await _tokens.saveTokens(
        accessToken: session.accessToken,
        refreshToken: session.refreshToken,
      );
      return true;
    } on DioException {
      await _tokens.clear();
      return false;
    }
  }

  Future<Buyer> updateMe({
    required String name,
    String? email,
    String? phone,
    String? password,
    String? currentPassword,
    String? avatarUrl,
    List<int>? avatarBytes,
  }) async {
    final res = await _api.dio.patch(
      ApiConstants.me,
      data: {
        'name': name,
        'email': email,
        'phone': phone,
        'avatarUrl': ?avatarUrl,
        if (password != null && password.isNotEmpty) 'password': password,
        if (password != null &&
            password.isNotEmpty &&
            currentPassword != null &&
            currentPassword.isNotEmpty)
          'currentPassword': currentPassword,
      },
    );
    final buyerJson = res.data['buyer'];
    if (buyerJson is Map<String, dynamic>) {
      final buyer = Buyer.fromJson(buyerJson);
      await _persistBuyer(buyer, avatarBytes: avatarBytes);
      return await _profileCache.load() ?? buyer;
    }
    final fallback = Buyer(id: '', name: name, email: email, phone: phone);
    await _persistBuyer(fallback, avatarBytes: avatarBytes);
    return fallback;
  }

  /// Download a remote profile photo (e.g. Google) and save via updateMe.
  Future<Buyer> syncRemoteAvatar({
    required String name,
    String? email,
    String? phone,
    required String photoUrl,
  }) async {
    final res = await Dio().get<List<int>>(
      photoUrl,
      options: Options(
        responseType: ResponseType.bytes,
        receiveTimeout: const Duration(seconds: 8),
        sendTimeout: const Duration(seconds: 8),
      ),
    );
    final bytes = res.data;
    if (bytes == null || bytes.length < 64) {
      throw StateError('empty google avatar');
    }
    final b64 = base64Encode(bytes);
    final dataUrl = 'data:image/jpeg;base64,$b64';
    return updateMe(
      name: name,
      email: email,
      phone: phone,
      avatarUrl: dataUrl,
      avatarBytes: bytes,
    );
  }

  /// Send OTP to prove a new/current phone (authenticated).
  Future<Map<String, dynamic>> sendProfilePhoneOtp({
    required String phone,
    String provider = 'telegram',
  }) async {
    final res = await _api.dio.post(
      ApiConstants.sendProfilePhoneOtp,
      data: {'phone': phone, 'provider': provider, 'app': 'buyer'},
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  /// Confirm OTP and mark phone verified on the buyer account.
  Future<Buyer> confirmProfilePhone({
    required String phone,
    required String code,
  }) async {
    final res = await _api.dio.post(
      ApiConstants.confirmProfilePhone,
      data: {'phone': phone, 'code': code},
    );
    final buyerJson = res.data['buyer'];
    if (buyerJson is Map<String, dynamic>) {
      final buyer = Buyer.fromJson(buyerJson);
      await _persistBuyer(buyer);
      return buyer;
    }
    throw StateError('confirm-phone missing buyer');
  }

  Future<void> deleteAccount() async {
    await _api.dio.delete(
      ApiConstants.me,
      data: {'confirm': 'DELETE'},
    );
    await _tokens.clear();
    await _profileCache.clear();
  }

  Future<Buyer?> loadCachedProfile() => _profileCache.load();

  Future<Buyer?> me() async {
    final access = await _tokens.accessToken;
    if (access == null || access.isEmpty) {
      await _profileCache.clear();
      return null;
    }
    final cached = await _profileCache.load();
    try {
      final res = await _api.dio.get(ApiConstants.me);
      final buyerJson = res.data['buyer'];
      if (buyerJson is Map<String, dynamic>) {
        final remote = Buyer.fromJson(buyerJson);
        final merged = _profileCache.mergeWithCachedAvatar(remote, cached);
        await _profileCache.save(merged);
        return merged;
      }
      return cached;
    } on DioException {
      return cached;
    }
  }

  Future<void> logout() async {
    final refresh = await _tokens.refreshToken;
    try {
      await _api.dio.post(
        ApiConstants.logout,
        data: {'refreshToken': ?refresh},
      );
    } catch (e) {
      debugPrint('[auth] logout request failed: $e');
    }
    await _tokens.clear();
    await _profileCache.clear();
  }

  Future<void> _persistBuyer(Buyer buyer, {List<int>? avatarBytes}) async {
    final cached = await _profileCache.load();
    final merged = _profileCache.mergeWithCachedAvatar(buyer, cached);
    await _profileCache.save(merged, avatarBytes: avatarBytes);
    final access = await _tokens.accessToken;
    await AppFunctionsSession.sync(accessToken: access, buyer: merged);
  }

  Future<Map<String, dynamic>> forgotPassword(String phone) async {
    final res = await _api.dio.post(
      ApiConstants.forgotPassword,
      data: {'phone': phone},
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<void> resetPassword({
    required String phone,
    required String code,
    required String password,
  }) async {
    await _api.dio.post(
      ApiConstants.resetPassword,
      data: {'phone': phone, 'code': code, 'password': password},
    );
  }

  String messageFromError(Object error, [AppStrings? s]) {
    return ApiErrors.message(error, s);
  }
}
