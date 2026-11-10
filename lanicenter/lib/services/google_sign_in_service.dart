import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Native Google Sign-In → OpenID ID token for storefront `/auth/google`.
///
/// Android Play / upload-signed builds use Firebase SHA from
/// `secrets/play-app-signing/FINGERPRINTS.md`. Debug installs need the Mac
/// debug SHA registered in Firebase (otherwise Google returns error 10).
class GoogleSignInService {
  GoogleSignInService._();

  static final GoogleSignInService instance = GoogleSignInService._();

  bool _initialized = false;

  String get _serverClientId =>
      (dotenv.env['GOOGLE_SERVER_CLIENT_ID'] ?? '').trim();

  /// False when Web OAuth client ID is not configured in `.env.example`.
  bool get isAvailable => _serverClientId.isNotEmpty;

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    final clientId = _serverClientId;
    if (clientId.isEmpty) {
      throw StateError('GOOGLE_SERVER_CLIENT_ID is not configured');
    }
    // serverClientId = Web client so the ID token audience matches our API
    // (GOOGLE_OAUTH_CLIENT_IDS). Do not pass a Cursor / Android client here.
    await GoogleSignIn.instance.initialize(serverClientId: clientId);
    _initialized = true;
  }

  /// Interactive sign-in; returns ID token (+ optional Google photo URL).
  Future<({String idToken, String? photoUrl})?> signInWithProfile() async {
    if (!isAvailable) {
      throw StateError('Google Sign-In is not configured');
    }
    try {
      await _ensureInitialized();
      // Drop any stale Google session so a previous cancel/fail cannot stick.
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
      final account = await GoogleSignIn.instance.authenticate(
        scopeHint: const ['email', 'profile', 'openid'],
      );
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw StateError('Google Sign-In returned no ID token');
      }
      final photo = account.photoUrl?.trim();
      return (
        idToken: idToken,
        photoUrl: (photo != null && photo.isNotEmpty) ? photo : null,
      );
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        return null;
      }
      if (e.code == GoogleSignInExceptionCode.interrupted ||
          e.code == GoogleSignInExceptionCode.uiUnavailable) {
        throw StateError('err_google_signin_interrupted');
      }
      if (e.code == GoogleSignInExceptionCode.clientConfigurationError ||
          e.code == GoogleSignInExceptionCode.providerConfigurationError) {
        throw StateError('err_google_signin_config');
      }
      final detail = (e.description ?? e.toString()).toLowerCase();
      if (detail.contains('10:') ||
          detail.contains('developer_error') ||
          detail.contains('api_exception: 10')) {
        throw StateError('err_google_signin_sha');
      }
      rethrow;
    }
  }

  /// Interactive sign-in; returns the ID token, or `null` if the user cancels.
  Future<String?> signInIdToken() async {
    final result = await signInWithProfile();
    return result?.idToken;
  }

  Future<void> signOut() async {
    try {
      if (!_initialized) {
        if (!isAvailable) return;
        await _ensureInitialized();
      }
      await GoogleSignIn.instance.signOut();
    } catch (e) {
      debugPrint('[google_sign_in] signOut failed: $e');
    }
  }
}
