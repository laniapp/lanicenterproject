import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/network/api_client.dart';
import 'package:lanicenter_supplier/core/network/token_storage.dart';
import 'package:lanicenter_supplier/core/qa/qa_smoke_launch.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/models/staff_user.dart';
import 'package:lanicenter_supplier/services/auth_service.dart';
import 'package:lanicenter_supplier/services/seller_api.dart';

final tokenStorageProvider = Provider<TokenStorage>((_) => TokenStorage());

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(
    tokenStorage: ref.watch(tokenStorageProvider),
    languageCode: () => ref.read(localeProvider).code,
  );
});

final authServiceProvider = Provider<AuthService>((ref) {
  return AuthService(
    apiClient: ref.watch(apiClientProvider),
    tokenStorage: ref.watch(tokenStorageProvider),
  );
});

final sellerApiProvider = Provider<SellerApi>((ref) {
  return SellerApi(ref.watch(apiClientProvider));
});

enum AuthStatus { unknown, authenticated, unauthenticated }

class AuthState {
  const AuthState({
    required this.status,
    this.user,
    this.error,
  });

  final AuthStatus status;
  final StaffUser? user;
  final String? error;

  AuthState copyWith({
    AuthStatus? status,
    StaffUser? user,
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

  final AuthService _auth;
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

      final user = await _auth.me().timeout(const Duration(seconds: 10));
      if (user != null) {
        state = AuthState(status: AuthStatus.authenticated, user: user);
      } else {
        // me() returned null → 401/403 or no token → session invalid.
        state = const AuthState(status: AuthStatus.unauthenticated);
      }
    } catch (_) {
      // Network error or 5xx — me() re-threw, meaning the token may still be
      // valid. Preserve the session if a local token exists; only logout when
      // there truly is no token (e.g. first install with network down).
      final hasToken = await _auth
          .hasToken()
          .timeout(const Duration(seconds: 2), onTimeout: () => false);
      state = AuthState(
        status: hasToken
            ? AuthStatus.authenticated
            : AuthStatus.unauthenticated,
      );
    }
  }

  Future<LoginResult> login(String identifier, String password) async {
    state = state.copyWith(clearError: true);
    final result = await _auth.login(identifier: identifier, password: password);
    if (!result.requires2FA &&
        !result.requiresDeviceVerification &&
        result.user != null) {
      state = AuthState(status: AuthStatus.authenticated, user: result.user);
    }
    return result;
  }

  Future<LoginResult> verify2fa(String challengeId, String code) async {
    final result = await _auth.verify2fa(challengeId: challengeId, code: code);
    if (!result.requiresDeviceVerification && result.user != null) {
      state = AuthState(status: AuthStatus.authenticated, user: result.user);
    }
    return result;
  }

  Future<LoginResult> verifyDevice(String challengeId, String code) async {
    final result =
        await _auth.verifyDevice(challengeId: challengeId, code: code);
    if (result.user != null) {
      state = AuthState(status: AuthStatus.authenticated, user: result.user);
    }
    return result;
  }

  Future<void> logout() async {
    await _auth.logout();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  /// Local session clear after a 401 (token already wiped by ApiClient).
  void forceLogoutLocal() {
    if (state.status == AuthStatus.unauthenticated) return;
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  void setUser(StaffUser user) {
    state = AuthState(status: AuthStatus.authenticated, user: user);
  }
}

void watchActiveSeller(Ref ref) {
  ref.watch(authProvider.select((s) => s.user?.sellerId));
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  final notifier = AuthNotifier(
    ref.watch(authServiceProvider),
    ref.watch(tokenStorageProvider),
  );
  ref.read(apiClientProvider).onUnauthorized = notifier.forceLogoutLocal;
  return notifier;
});
