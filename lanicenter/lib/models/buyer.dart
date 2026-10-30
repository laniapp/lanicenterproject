// File: lib/models/buyer.dart
import 'dart:io';

class Buyer {
  const Buyer({
    required this.id,
    required this.name,
    this.email,
    this.phone,
    this.phoneVerified = false,
    this.avatarUrl = '',
    this.mfaEnabled = false,
    this.localAvatarPath,
    this.dataLane = 'PUBLIC',
  });

  final String id;
  final String name;
  final String? email;
  final String? phone;
  final bool phoneVerified;
  final String avatarUrl;
  final bool mfaEnabled;

  /// `PUBLIC` or `TEST`. Guests and omitted JSON stay `PUBLIC`.
  final String dataLane;

  /// Device-local avatar file (not from API) for offline display.
  final String? localAvatarPath;

  factory Buyer.fromJson(Map<String, dynamic> json) {
    return Buyer(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Customer',
      email: json['email']?.toString(),
      phone: json['phone']?.toString(),
      phoneVerified: json['phoneVerified'] == true,
      avatarUrl: json['avatarUrl']?.toString() ?? '',
      mfaEnabled: json['mfaEnabled'] == true,
      localAvatarPath: json['localAvatarPath']?.toString(),
      dataLane: () {
        final raw = json['dataLane']?.toString().trim().toUpperCase() ?? '';
        return raw == 'TEST' ? 'TEST' : 'PUBLIC';
      }(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        if (email != null && email!.isNotEmpty) 'email': email,
        if (phone != null && phone!.isNotEmpty) 'phone': phone,
        'phoneVerified': phoneVerified,
        'avatarUrl': avatarUrl,
        'mfaEnabled': mfaEnabled,
        'dataLane': dataLane == 'TEST' ? 'TEST' : 'PUBLIC',
        if (localAvatarPath != null && localAvatarPath!.isNotEmpty)
          'localAvatarPath': localAvatarPath,
      };

  /// Best source for UI: cached file, then remote/data URL.
  String get avatarDisplaySource {
    final local = localAvatarPath?.trim() ?? '';
    if (local.isNotEmpty) {
      final path = local.startsWith('file://')
          ? local.replaceFirst('file://', '')
          : local;
      if (File(path).existsSync()) return path;
    }
    return avatarUrl.trim();
  }

  Buyer copyWith({
    String? name,
    String? email,
    String? phone,
    bool? phoneVerified,
    String? avatarUrl,
    bool? mfaEnabled,
    String? localAvatarPath,
    String? dataLane,
    bool clearLocalAvatarPath = false,
  }) {
    return Buyer(
      id: id,
      name: name ?? this.name,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      phoneVerified: phoneVerified ?? this.phoneVerified,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      mfaEnabled: mfaEnabled ?? this.mfaEnabled,
      dataLane: dataLane ?? this.dataLane,
      localAvatarPath:
          clearLocalAvatarPath ? null : (localAvatarPath ?? this.localAvatarPath),
    );
  }
}

class AuthSession {
  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.buyer,
  });

  final String accessToken;
  final String refreshToken;
  final Buyer buyer;

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    return AuthSession(
      accessToken: json['accessToken']?.toString() ?? '',
      refreshToken: json['refreshToken']?.toString() ?? '',
      buyer: Buyer.fromJson(
        (json['buyer'] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }
}

/// Password / phone sign-in may require authenticator before issuing tokens.
class BuyerLoginResult {
  const BuyerLoginResult.session(this.session)
      : mfaToken = null,
        resumeToken = null,
        deletionEffectiveAt = null;
  const BuyerLoginResult.mfa(this.mfaToken)
      : session = null,
        resumeToken = null,
        deletionEffectiveAt = null;
  const BuyerLoginResult.deletion({
    required this.resumeToken,
    this.deletionEffectiveAt,
  }) : session = null,
       mfaToken = null;

  final AuthSession? session;
  final String? mfaToken;
  final String? resumeToken;
  final String? deletionEffectiveAt;

  bool get requires2FA => mfaToken != null && mfaToken!.isNotEmpty;
  bool get deletionPending => resumeToken != null && resumeToken!.isNotEmpty;
}
