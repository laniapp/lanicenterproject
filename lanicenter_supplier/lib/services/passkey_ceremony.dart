import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:passkeys/authenticator.dart';
import 'package:passkeys/types.dart';

/// Thin wrapper around Corbado [PasskeyAuthenticator] + our WebAuthn JSON API.
class PasskeyCeremony {
  PasskeyCeremony._();

  static final _auth = PasskeyAuthenticator();

  /// Normalize SimpleWebAuthn options so [RegisterRequestType.fromJson] never
  /// throws on missing `type` / `transports` (common with enrolled keys).
  static Map<String, dynamic> normalizeRegisterOptions(
    Map<String, dynamic> raw,
  ) {
    final options = Map<String, dynamic>.from(raw);

    final user = options['user'];
    if (user is Map) {
      final u = Map<String, dynamic>.from(user);
      final id = u['id'];
      if (id is! String) {
        // Some serializers emit byte arrays — encode as base64url.
        if (id is List) {
          u['id'] = base64Url
              .encode(
                Uint8List.fromList(
                  id.map((e) => (e as num).toInt()).toList(),
                ),
              )
              .replaceAll('=', '');
        }
      }
      options['user'] = u;
    }

    final exclude = options['excludeCredentials'];
    if (exclude is List) {
      options['excludeCredentials'] = exclude.map((e) {
        if (e is! Map) return e;
        final c = Map<String, dynamic>.from(e);
        c['type'] = c['type'] ?? 'public-key';
        final t = c['transports'];
        if (t is! List) {
          c['transports'] = <String>[];
        } else {
          c['transports'] = t.map((x) => '$x').toList();
        }
        return c;
      }).toList();
    } else {
      options['excludeCredentials'] = <dynamic>[];
    }

    final sel = options['authenticatorSelection'];
    if (sel is Map) {
      final s = Map<String, dynamic>.from(sel);
      s['requireResidentKey'] = s['requireResidentKey'] ?? false;
      s['userVerification'] = s['userVerification'] ?? 'preferred';
      s['residentKey'] = s['residentKey'] ??
          ((s['requireResidentKey'] == true) ? 'required' : 'preferred');
      options['authenticatorSelection'] = s;
    }

    return options;
  }

  static Map<String, dynamic> normalizeAuthOptions(Map<String, dynamic> raw) {
    final options = Map<String, dynamic>.from(raw);
    if (options['rpId'] == null && options['rpID'] != null) {
      options['rpId'] = options['rpID'];
    }
    final allow = options['allowCredentials'];
    if (allow is List) {
      options['allowCredentials'] = allow.map((e) {
        if (e is! Map) return e;
        final c = Map<String, dynamic>.from(e);
        c['type'] = c['type'] ?? 'public-key';
        final t = c['transports'];
        if (t is! List) {
          c['transports'] = <String>[];
        } else {
          c['transports'] = t.map((x) => '$x').toList();
        }
        return c;
      }).toList();
    }
    return options;
  }

  static String describeError(Object e) {
    if (e is PasskeyAuthCancelledException) return 'cancelled';
    if (e is DomainNotAssociatedException) return 'domain';
    if (e is DeviceNotSupportedException) return 'unsupported';
    if (e is MissingGoogleSignInException) return 'google';
    if (e is SyncAccountNotAvailableException) return 'sync';
    if (e is NoCreateOptionException) return 'no_create';
    if (e is PlatformException) {
      final blob = '${e.code} ${e.message} ${e.details}'.toLowerCase();
      if (e.code == 'channel-error' ||
          (e.message ?? '').contains('Unable to establish connection')) {
        return 'channel';
      }
      if (e.code == 'android-no-create-option' ||
          blob.contains('no create option')) {
        return 'no_create';
      }
      if (blob.contains('cancel') ||
          blob.contains('not_allowed') ||
          blob.contains('not allowed') ||
          blob.contains('type_not_allowed')) {
        return 'cancelled';
      }
      if (blob.contains('domain') ||
          blob.contains('asset link') ||
          blob.contains('rp_id') ||
          blob.contains('securityerror')) {
        return 'domain';
      }
      return e.message ?? e.code;
    }
    final s = e.toString().toLowerCase();
    if (s.contains('channel-error') ||
        s.contains('unable to establish connection on channel')) {
      return 'channel';
    }
    if (s.contains('no create option') || s.contains('nocreateoption')) {
      return 'no_create';
    }
    if (s.contains('cancel') ||
        s.contains('not_allowed') ||
        s.contains('not allowed')) {
      return 'cancelled';
    }
    return e.toString();
  }

  /// Runs platform / security-key create() and returns a credential map for
  /// `POST /api/auth/passkey/register/verify`.
  static Future<Map<String, dynamic>> register(
    Map<String, dynamic> options, {
    bool stripAttachment = false,
  }) async {
    final cleaned = normalizeRegisterOptions(options);
    // Strip Level-3 hints — break Android Credential Manager create().
    cleaned.remove('hints');
    final sel = cleaned['authenticatorSelection'];
    if (sel is Map) {
      final s = Map<String, dynamic>.from(sel);
      // Avoid over-constraining; empty create-options often come from this.
      if (s['residentKey'] == 'required') {
        s['residentKey'] = 'preferred';
        s['requireResidentKey'] = false;
      }
      s['userVerification'] = s['userVerification'] ?? 'preferred';
      if (stripAttachment) {
        s.remove('authenticatorAttachment');
      }
      cleaned['authenticatorSelection'] = s;
    }
    try {
      final request = RegisterRequestType.fromJson(cleaned);
      final res = await _auth.register(request);
      return Map<String, dynamic>.from(jsonDecode(res.toJsonString()) as Map);
    } catch (e) {
      // Retry once without attachment when Android has no platform create path.
      if (!stripAttachment && describeError(e) == 'no_create') {
        final sel2 = cleaned['authenticatorSelection'];
        if (sel2 is Map && sel2.containsKey('authenticatorAttachment')) {
          return register(options, stripAttachment: true);
        }
      }
      rethrow;
    }
  }

  /// Runs get() and returns a credential map for login verify.
  static Future<Map<String, dynamic>> authenticate(
    Map<String, dynamic> options,
  ) async {
    final normalized = normalizeAuthOptions(options);
    final request = AuthenticateRequestType.fromJson(
      normalized,
      mediation: MediationType.Optional,
      preferImmediatelyAvailableCredentials: false,
    );
    final res = await _auth.authenticate(request);
    return Map<String, dynamic>.from(jsonDecode(res.toJsonString()) as Map);
  }
}
