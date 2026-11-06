class StaffUser {
  const StaffUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.phoneNumber = '',
    this.username = '',
    this.avatarUrl = '',
    this.sellerId,
    this.businessType = 'JWMLA_SELLER',
    this.mfaEnabled = false,
    this.phoneVerified = false,
    this.permissions = const [],
    this.fullAccess = false,
    this.notifPrefs = const {'orders': true, 'chat': true, 'stock': true},
    this.storeVerified = false,
    this.storeTopRated = false,
    this.storeRole = '',
    this.stores = const [],
  });

  final String id;
  final String name;
  final String email;
  final String role;
  final String phoneNumber;
  final String username;
  final String avatarUrl;
  final String? sellerId;
  final String businessType;
  final bool mfaEnabled;
  final bool phoneVerified;
  final List<String> permissions;
  final bool fullAccess;
  final Map<String, bool> notifPrefs;
  final bool storeVerified;
  final bool storeTopRated;
  final String storeRole;
  final List<StaffStore> stores;

  bool get isOwner => role == 'SUPER_ADMIN';
  bool get canAdmin => role == 'SUPER_ADMIN' || role == 'ADMIN';
  bool get canLogistics =>
      canAdmin || role == 'LOGISTICS_DRIVER';
  bool get canWarehouse =>
      canAdmin || role == 'WAREHOUSE_STAFF' || role == 'LOGISTICS_DRIVER';

  /// Fine-grained org-role check. Empty permissions fall back to staff rank
  /// (matches server `adminAuthorize` until an org role is assigned).
  bool hasPermission(String key) {
    if (fullAccess || isOwner) return true;
    if (permissions.isEmpty) {
      if (canAdmin) return true;
      if (key.startsWith('orders.') && canLogistics) return true;
      if ((key.startsWith('products.') || key.startsWith('categories.')) &&
          canWarehouse) {
        return true;
      }
      if (key.startsWith('account.')) return true;
      return false;
    }
    return permissions.contains(key);
  }

  bool notifEnabled(String key) => notifPrefs[key] != false;

  factory StaffUser.fromJson(Map<String, dynamic> json) {
    final rawPerms = json['permissions'];
    final perms = <String>[];
    if (rawPerms is List) {
      for (final p in rawPerms) {
        final s = '$p'.trim();
        if (s.isNotEmpty) perms.add(s);
      }
    }
    final prefs = <String, bool>{
      'orders': true,
      'chat': true,
      'stock': true,
    };
    final rawPrefs = json['notifPrefs'];
    if (rawPrefs is Map) {
      for (final e in rawPrefs.entries) {
        prefs['${e.key}'] = e.value != false;
      }
    }
    return StaffUser(
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? ''}',
      email: '${json['email'] ?? ''}',
      role: '${json['role'] ?? ''}',
      phoneNumber: '${json['phoneNumber'] ?? ''}',
      username: '${json['username'] ?? ''}',
      avatarUrl: '${json['avatarUrl'] ?? ''}',
      sellerId: json['sellerId']?.toString(),
      businessType: '${json['businessType'] ?? 'JWMLA_SELLER'}',
      mfaEnabled: json['mfaEnabled'] == true,
      phoneVerified: json['phoneVerified'] == true,
      permissions: perms,
      fullAccess: json['fullAccess'] == true || json['role'] == 'SUPER_ADMIN',
      notifPrefs: prefs,
      storeVerified: json['storeVerified'] == true,
      storeTopRated: json['storeTopRated'] == true,
      storeRole: '${json['storeRole'] ?? ''}',
      stores: StaffStore.listFrom(json['stores']),
    );
  }

  StaffUser copyWith({
    String? name,
    String? email,
    String? phoneNumber,
    String? username,
    String? avatarUrl,
    bool? mfaEnabled,
    bool? phoneVerified,
    List<String>? permissions,
    bool? fullAccess,
    Map<String, bool>? notifPrefs,
  }) {
    return StaffUser(
      id: id,
      name: name ?? this.name,
      email: email ?? this.email,
      role: role,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      username: username ?? this.username,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      sellerId: sellerId,
      businessType: businessType,
      mfaEnabled: mfaEnabled ?? this.mfaEnabled,
      phoneVerified: phoneVerified ?? this.phoneVerified,
      permissions: permissions ?? this.permissions,
      fullAccess: fullAccess ?? this.fullAccess,
      notifPrefs: notifPrefs ?? this.notifPrefs,
      storeVerified: storeVerified,
      storeTopRated: storeTopRated,
      storeRole: storeRole,
      stores: stores,
    );
  }
}

class StaffStore {
  const StaffStore({
    required this.sellerId,
    required this.name,
    required this.storeRole,
    required this.active,
  });

  final String sellerId;
  final String name;
  final String storeRole;
  final bool active;

  static List<StaffStore> listFrom(Object? raw) {
    if (raw is! List) return const [];
    final out = <StaffStore>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final sellerId = '${item['sellerId'] ?? ''}'.trim();
      if (sellerId.isEmpty) continue;
      out.add(
        StaffStore(
          sellerId: sellerId,
          name: '${item['name'] ?? ''}',
          storeRole: '${item['storeRole'] ?? ''}',
          active: item['active'] == true,
        ),
      );
    }
    return out;
  }
}

class LoginResult {
  const LoginResult.success(this.token, this.user)
      : requires2FA = false,
        requiresDeviceVerification = false,
        challengeId = null,
        deviceChannel = null,
        maskedDestination = null,
        mfaEnrollment = null;

  const LoginResult.needs2FA(this.challengeId, {this.mfaEnrollment})
      : requires2FA = true,
        requiresDeviceVerification = false,
        token = null,
        user = null,
        deviceChannel = null,
        maskedDestination = null;

  const LoginResult.needsDevice({
    required this.challengeId,
    this.deviceChannel,
    this.maskedDestination,
    this.mfaEnrollment,
  })  : requires2FA = false,
        requiresDeviceVerification = true,
        token = null,
        user = null;

  final bool requires2FA;
  final bool requiresDeviceVerification;
  final String? challengeId;
  final String? deviceChannel;
  final String? maskedDestination;
  final Map<String, dynamic>? mfaEnrollment;
  final String? token;
  final StaffUser? user;
}
