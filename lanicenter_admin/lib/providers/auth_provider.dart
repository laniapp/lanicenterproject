import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_admin/core/network/api_client.dart';
import 'package:lanicenter_admin/core/network/token_storage.dart';
import 'package:lanicenter_admin/core/qa/qa_smoke_launch.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/models/platform_operator.dart';
import 'package:lanicenter_admin/services/platform_api.dart';
import 'package:lanicenter_admin/services/platform_auth_service.dart';

final tokenStorageProvider = Provider<TokenStorage>((_) => TokenStorage());

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(
    ref.watch(tokenStorageProvider),
    languageCode: () => ref.read(localeProvider).code,
  );
});

final authServiceProvider = Provider<PlatformAuthService>((ref) {
  return PlatformAuthService(
    apiClient: ref.watch(apiClientProvider),
    tokenStorage: ref.watch(tokenStorageProvider),
  );
});

final platformApiProvider = Provider<PlatformApi>((ref) {
  return PlatformApi(ref.watch(apiClientProvider));
});

enum AuthStatus { unknown, authenticated, unauthenticated }

class AuthState {
  const AuthState({
    required this.status,
    this.user,
    this.error,
  });

  final AuthStatus status;
  final PlatformOperator? user;
  final String? error;

  AuthState copyWith({
    AuthStatus? status,
    PlatformOperator? user,
    String? error,
    bool clearError = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: user ?? this.user,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier(this._auth, this._tokens)
      : super(const AuthState(status: AuthStatus.unknown)) {
    bootstrap();
  }

  final PlatformAuthService _auth;
  final TokenStorage _tokens;

  Future<void> bootstrap() async {
    try {
      final qaUser = await QaSmokeLaunch.tryAdoptSession(
        auth: _auth,
        tokens: _tokens,
      );
      if (qaUser != null) {
        state = AuthState(status: AuthStatus.authenticated, user: qaUser);
        return;
      }

      final user = await _auth.me();
      if (user != null) {
        state = AuthState(status: AuthStatus.authenticated, user: user);
      } else {
        state = const AuthState(status: AuthStatus.unauthenticated);
      }
    } catch (_) {
      final token = await _auth.hasToken;
      if (!token) {
        state = const AuthState(status: AuthStatus.unauthenticated);
        return;
      }
      // Network blip with a stored token — enter app; refreshUser can heal.
      state = AuthState(
        status: AuthStatus.authenticated,
        user: state.user ??
            const PlatformOperator(
              id: '',
              email: '',
              name: '…',
              role: 'STAFF',
              isActive: true,
            ),
      );
    }
  }

  Future<void> login(String email, String password, {String? totpCode}) async {
    state = state.copyWith(clearError: true);
    final result = await _auth.login(
      email: email,
      password: password,
      totpCode: totpCode,
    );
    if (result.requires2FA) {
      throw const MfaRequiredException();
    }
    state = AuthState(status: AuthStatus.authenticated, user: result.user);
  }

  Future<PlatformLoginResult> loginWithPhone({
    required String phone,
    required String provider,
    String? smsCode,
    String? totpCode,
  }) async {
    state = state.copyWith(clearError: true);
    final result = await _auth.loginWithPhone(
      phone: phone,
      provider: provider,
      smsCode: smsCode,
      totpCode: totpCode,
    );
    if (result.user != null) {
      state = AuthState(status: AuthStatus.authenticated, user: result.user);
    }
    return result;
  }

  Future<void> completePhoneMfa({
    required String mfaToken,
    required String code,
  }) async {
    state = state.copyWith(clearError: true);
    final user = await _auth.verifyLoginMfa(mfaToken: mfaToken, code: code);
    state = AuthState(status: AuthStatus.authenticated, user: user);
  }

  Future<void> logout() async {
    await _auth.logout();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  Future<void> refreshUser() async {
    final user = await _auth.me();
    if (user != null) {
      state = AuthState(status: AuthStatus.authenticated, user: user);
    }
  }

  void forceLogoutLocal() {
    if (state.status == AuthStatus.unauthenticated) return;
    state = const AuthState(status: AuthStatus.unauthenticated);
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  final notifier = AuthNotifier(
    ref.watch(authServiceProvider),
    ref.watch(tokenStorageProvider),
  );
  ref.read(apiClientProvider).onUnauthorized = notifier.forceLogoutLocal;
  return notifier;
});

class MfaRequiredException implements Exception {
  const MfaRequiredException();
}
