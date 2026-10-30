// File: lib/providers/auth_providers.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/models/buyer.dart';
import 'package:lanicenter/providers/catalog_providers.dart';
import 'package:lanicenter/providers/core_providers.dart';
import 'package:lanicenter/services/app_functions_session.dart';
import 'package:lanicenter/services/auth_service.dart';
import 'package:lanicenter/services/cart_service.dart';
import 'package:lanicenter/services/google_sign_in_service.dart';

class AuthState {
  const AuthState({
    this.buyer,
    this.loading = true,
    this.error,
    this.mfaToken,
    this.deletionResumeToken,
    this.deletionEffectiveAt,
  });

  final Buyer? buyer;
  final bool loading;
  final String? error;
  /// Pending authenticator challenge after password/phone step.
  final String? mfaToken;
  final String? deletionResumeToken;
  final String? deletionEffectiveAt;

  bool get isAuthenticated => buyer != null;
  bool get requires2FA => mfaToken != null && mfaToken!.isNotEmpty;
  bool get deletionPending =>
      deletionResumeToken != null && deletionResumeToken!.isNotEmpty;

  AuthState copyWith({
    Buyer? buyer,
    bool? loading,
    String? error,
    String? mfaToken,
    String? deletionResumeToken,
    String? deletionEffectiveAt,
    bool clearBuyer = false,
    bool clearError = false,
    bool clearMfa = false,
    bool clearDeletion = false,
  }) {
    return AuthState(
      buyer: clearBuyer ? null : (buyer ?? this.buyer),
      loading: loading ?? this.loading,
      error: clearError ? null : (error ?? this.error),
      mfaToken: clearMfa ? null : (mfaToken ?? this.mfaToken),
      deletionResumeToken: clearDeletion
          ? null
          : (deletionResumeToken ?? this.deletionResumeToken),
      deletionEffectiveAt: clearDeletion
          ? null
          : (deletionEffectiveAt ?? this.deletionEffectiveAt),
    );
  }
}

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier(this._auth, this._cart, this._ref) : super(const AuthState()) {
    // Guests and PUBLIC buyers hide test fixtures. TEST sessions do not.
    // Server lane remains authoritative; this is a stale-payload defense.
    _ref.read(catalogServiceProvider).hideTestFixtures =
        () => state.buyer?.dataLane != 'TEST';
    restore();
  }

  final AuthService _auth;
  final CartService _cart;
  final Ref _ref;

  void _commit(AuthState next) {
    final before = state.buyer;
    state = next;
    final now = next.buyer;
    if (before?.id != now?.id || before?.dataLane != now?.dataLane) {
      invalidateStorefrontCatalog(_ref);
    }
  }

  AppStrings? get _strings => _ref.read(stringsProvider).asData?.value;

  Future<void> restore() async {
    _commit(state.copyWith(loading: true, clearError: true));
    final cached = await _auth.loadCachedProfile();
    if (cached != null) {
      _commit(AuthState(buyer: cached, loading: true));
      final token = await _ref.read(tokenStorageProvider).accessToken;
      await AppFunctionsSession.sync(accessToken: token, buyer: cached);
    }
    final buyer = await _auth.me();
    _commit(AuthState(buyer: buyer, loading: false));
  }

  /// Pull-to-refresh / foreground sync — updates local cache from server.
  Future<void> syncProfile() => restore();

  Future<bool> login(String identifier, String password) async {
    _commit(state.copyWith(loading: true, clearError: true));
    try {
      final guest = await _cart.loadGuestCart();
      final guestWish = await _cart.loadGuestWishlist();
      final result = await _auth.login(
        identifier: identifier,
        password: password,
      );
      if (_holdSpecialLogin(result)) return false;
      if (guest.isNotEmpty) {
        await _cart.syncGuestCartToServer(guest);
      }
      if (guestWish.isNotEmpty) {
        await _cart.syncGuestWishlistToServer(guestWish);
      }
      _commit(AuthState(buyer: result.session!.buyer, loading: false));
      return true;
    } catch (e) {
      _commit(AuthState(
        buyer: null,
        loading: false,
        error: _auth.messageFromError(e, _strings),
      ));
      return false;
    }
  }

  bool _holdSpecialLogin(BuyerLoginResult result) {
    if (result.requires2FA) {
      _commit(AuthState(
        buyer: null,
        loading: false,
        error: null,
        mfaToken: result.mfaToken,
      ));
      return true;
    }
    if (result.deletionPending) {
      _commit(AuthState(
        buyer: null,
        loading: false,
        deletionResumeToken: result.resumeToken,
        deletionEffectiveAt: result.deletionEffectiveAt,
      ));
      return true;
    }
    return false;
  }

  /// Google ID-token sign-in. Returns true on success; false on MFA, cancel, or error.
  Future<bool> loginWithGoogle() async {
    _commit(state.copyWith(loading: true, clearError: true));
    try {
      final google = GoogleSignInService.instance;
      if (!google.isAvailable) {
        _commit(AuthState(
          buyer: null,
          loading: false,
          error: _strings?.t('err_google_login_disabled') ??
              'Google Sign-In is not available.',
        ));
        return false;
      }
      final signed = await google.signInWithProfile();
      if (signed == null) {
        // User cancelled the Google sheet — soft no-op.
        _commit(state.copyWith(loading: false, clearError: true));
        return false;
      }
      final guest = await _cart.loadGuestCart();
      final guestWish = await _cart.loadGuestWishlist();
      final result = await _auth.loginWithGoogle(idToken: signed.idToken);
      if (_holdSpecialLogin(result)) return false;
      if (guest.isNotEmpty) {
        await _cart.syncGuestCartToServer(guest);
      }
      if (guestWish.isNotEmpty) {
        await _cart.syncGuestWishlistToServer(guestWish);
      }
      var buyer = result.session!.buyer;
      // Server usually persists claims.picture; client fallback if still empty.
      if (buyer.avatarUrl.trim().isEmpty &&
          signed.photoUrl != null &&
          signed.photoUrl!.isNotEmpty) {
        try {
          final synced = await _auth.syncRemoteAvatar(
            name: buyer.name,
            phone: buyer.phone,
            email: buyer.email,
            photoUrl: signed.photoUrl!,
          );
          buyer = synced;
        } catch (_) {
          // Soft-fail — phone/verify flow still works without PFP.
        }
      }
      _commit(AuthState(buyer: buyer, loading: false));
      return true;
    } catch (e) {
      _commit(AuthState(
        buyer: null,
        loading: false,
        error: _auth.messageFromError(e, _strings),
      ));
      return false;
    }
  }

  /// Phone sign-in via OTPIQ (Telegram → WhatsApp). Returns true when code was sent.
  Future<bool> sendPhoneLoginOtp({
    required String phone,
    required String provider,
  }) async {
    _commit(state.copyWith(loading: true, clearError: true));
    try {
      await _auth.startPhoneLogin(phone: phone, provider: provider);
      _commit(state.copyWith(loading: false));
      return true;
    } catch (e) {
      _commit(AuthState(
        buyer: null,
        loading: false,
        error: _auth.messageFromError(e, _strings),
      ));
      return false;
    }
  }

  /// Complete phone OTP sign-in.
  Future<bool> verifyPhoneLoginOtp({
    required String phone,
    required String code,
  }) async {
    _commit(state.copyWith(loading: true, clearError: true));
    try {
      final guest = await _cart.loadGuestCart();
      final guestWish = await _cart.loadGuestWishlist();
      final result = await _auth.verifyLoginOtp(phone: phone, code: code);
      if (_holdSpecialLogin(result)) return false;
      if (guest.isNotEmpty) {
        await _cart.syncGuestCartToServer(guest);
      }
      if (guestWish.isNotEmpty) {
        await _cart.syncGuestWishlistToServer(guestWish);
      }
      _commit(AuthState(buyer: result.session!.buyer, loading: false));
      return true;
    } catch (e) {
      _commit(AuthState(
        buyer: null,
        loading: false,
        error: _auth.messageFromError(e, _strings),
      ));
      return false;
    }
  }

  @Deprecated('Use sendPhoneLoginOtp + verifyPhoneLoginOtp')
  Future<bool> loginWithPhone({
    required String phone,
    required String provider,
  }) =>
      sendPhoneLoginOtp(phone: phone, provider: provider);

  Future<bool> verifyLogin2fa(String code) async {
    final token = state.mfaToken;
    if (token == null || token.isEmpty) return false;
    _commit(state.copyWith(loading: true, clearError: true));
    try {
      final guest = await _cart.loadGuestCart();
      final guestWish = await _cart.loadGuestWishlist();
      final session = await _auth.verifyLogin2fa(mfaToken: token, code: code);
      if (guest.isNotEmpty) {
        await _cart.syncGuestCartToServer(guest);
      }
      if (guestWish.isNotEmpty) {
        await _cart.syncGuestWishlistToServer(guestWish);
      }
      _commit(AuthState(buyer: session.buyer, loading: false));
      return true;
    } catch (e) {
      _commit(AuthState(
        buyer: null,
        loading: false,
        error: _auth.messageFromError(e, _strings),
        mfaToken: token,
      ));
      return false;
    }
  }

  void clearMfaChallenge() {
    if (state.mfaToken == null) return;
    _commit(state.copyWith(clearMfa: true));
  }

  Future<bool> register({
    required String name,
    String? email,
    String? phone,
    required String password,
    required String code,
  }) async {
    _commit(state.copyWith(loading: true, clearError: true));
    try {
      final guest = await _cart.loadGuestCart();
      final guestWish = await _cart.loadGuestWishlist();
      final session = await _auth.register(
        name: name,
        email: email,
        phone: phone,
        password: password,
        code: code,
      );
      if (guest.isNotEmpty) {
        await _cart.syncGuestCartToServer(guest);
      }
      if (guestWish.isNotEmpty) {
        await _cart.syncGuestWishlistToServer(guestWish);
      }
      _commit(AuthState(buyer: session.buyer, loading: false));
      return true;
    } catch (e) {
      _commit(AuthState(
        buyer: null,
        loading: false,
        error: _auth.messageFromError(e, _strings),
      ));
      return false;
    }
  }

  void clearDeletionPrompt() {
    _commit(state.copyWith(loading: false, clearDeletion: true));
  }

  Future<bool> cancelDeletion() async {
    final token = state.deletionResumeToken;
    if (token == null || token.isEmpty) return false;
    _commit(state.copyWith(loading: true, clearError: true));
    try {
      final session = await _auth.cancelDeletion(resumeToken: token);
      _commit(AuthState(buyer: session.buyer, loading: false));
      return true;
    } catch (e) {
      _commit(state.copyWith(
        loading: false,
        error: _auth.messageFromError(e, _strings),
      ));
      return false;
    }
  }

  Future<void> logout() async {
    await _auth.logout();
    _commit(const AuthState(loading: false));
  }

  Future<bool> updateProfile({
    required String name,
    String? email,
    String? phone,
    String? password,
    String? currentPassword,
    String? avatarUrl,
    List<int>? avatarBytes,
  }) async {
    _commit(state.copyWith(loading: true, clearError: true));
    try {
      final buyer = await _auth.updateMe(
        name: name,
        email: email,
        phone: phone,
        password: password,
        currentPassword: currentPassword,
        avatarUrl: avatarUrl,
        avatarBytes: avatarBytes,
      );
      _commit(AuthState(buyer: buyer, loading: false));
      return true;
    } catch (e) {
      _commit(state.copyWith(
        loading: false,
        error: _auth.messageFromError(e, _strings),
      ));
      return false;
    }
  }

  Future<bool> sendProfilePhoneOtp({
    required String phone,
    String provider = 'telegram',
  }) async {
    _commit(state.copyWith(loading: true, clearError: true));
    try {
      await _auth.sendProfilePhoneOtp(phone: phone, provider: provider);
      _commit(state.copyWith(loading: false));
      return true;
    } catch (e) {
      _commit(state.copyWith(
        loading: false,
        error: _auth.messageFromError(e, _strings),
      ));
      return false;
    }
  }

  Future<bool> confirmProfilePhone({
    required String phone,
    required String code,
  }) async {
    _commit(state.copyWith(loading: true, clearError: true));
    try {
      final buyer = await _auth.confirmProfilePhone(phone: phone, code: code);
      _commit(AuthState(buyer: buyer, loading: false));
      return true;
    } catch (e) {
      _commit(state.copyWith(
        loading: false,
        error: _auth.messageFromError(e, _strings),
      ));
      return false;
    }
  }

  Future<bool> deleteAccount() async {
    _commit(state.copyWith(loading: true, clearError: true));
    try {
      await _auth.deleteAccount();
      _commit(const AuthState(loading: false));
      return true;
    } catch (e) {
      _commit(state.copyWith(
        loading: false,
        error: _auth.messageFromError(e, _strings),
      ));
      return false;
    }
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(
    ref.watch(authServiceProvider),
    ref.watch(cartServiceProvider),
    ref,
  );
});
