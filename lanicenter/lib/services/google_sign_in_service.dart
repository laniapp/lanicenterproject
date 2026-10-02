import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Native Google Sign-In → OpenID ID token for storefront `/auth/google`.
class GoogleSignInService {
  GoogleSignInService._();

  static final GoogleSignInService instance = GoogleSignInService._();

  bool _initialized = false;

  String get _serverClientId =>
      (dotenv.env['GOOGLE_SERVER_CLIENT_ID'] ?? '').trim();

  /// False when Web OAuth client ID is not configured in `.env`.
  bool get isAvailable => _serverClientId.isNotEmpty;

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    final clientId = _serverClientId;
    if (clientId.isEmpty) {
      throw StateError('GOOGLE_SERVER_CLIENT_ID is not configured');
    }
    await GoogleSignIn.instance.initialize(serverClientId: clientId);
    _initialized = true;
  }

  /// Interactive sign-in; returns the ID token, or `null` if the user cancels.
  Future<String?> signInIdToken() async {
    if (!isAvailable) {
      throw StateError('Google Sign-In is not configured');
    }
    try {
      await _ensureInitialized();
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw StateError('Google Sign-In returned no ID token');
      }
      return idToken;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted ||
          e.code == GoogleSignInExceptionCode.uiUnavailable) {
        return null;
      }
      if (e.code == GoogleSignInExceptionCode.clientConfigurationError ||
          e.code == GoogleSignInExceptionCode.providerConfigurationError) {
        throw StateError(
          'Google Sign-In is misconfigured on this build (SHA / OAuth client).',
        );
      }
      final detail = (e.description ?? e.toString()).toLowerCase();
      if (detail.contains('10:') ||
          detail.contains('developer_error') ||
          detail.contains('api_exception: 10')) {
        throw StateError(
          'Google Sign-In is misconfigured on this build (SHA / OAuth client).',
        );
      }
      rethrow;
    }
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
