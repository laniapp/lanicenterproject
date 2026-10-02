export 'package:lanicenter_supplier/models/category_models.dart'
    show CategoryItem, CategoryModel, CategoryAttribute, ProductAttributeValue;

class StaffMember {
  const StaffMember({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.status = '',
    this.sellerRoleName,
    this.sellerRoleId,
    this.phoneNumber = '',
    this.username = '',
    this.isActive = true,
  });

  final String id;
  final String name;
  final String email;
  final String role;
  final String status;
  final String? sellerRoleName;
  final String? sellerRoleId;
  final String phoneNumber;
  final String username;
  final bool isActive;

  factory StaffMember.fromJson(Map<String, dynamic> json) {
    final org = json['orgRole'] ?? json['sellerRole'];
    String? roleName;
    String? roleId;
    if (org is Map) {
      roleName = org['name']?.toString();
      roleId = org['id']?.toString();
    }
    roleId ??= json['sellerRoleId']?.toString();
    return StaffMember(
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? ''}',
      email: '${json['email'] ?? ''}',
      role: '${json['role'] ?? ''}',
      status: '${json['status'] ?? ''}',
      sellerRoleName: roleName,
      sellerRoleId: roleId,
      phoneNumber: '${json['phoneNumber'] ?? ''}',
      username: '${json['username'] ?? ''}',
      isActive: json['isActive'] != false,
    );
  }
}

class OrgRole {
  const OrgRole({
    required this.id,
    required this.name,
    this.fullAccess = false,
    this.permissions = const [],
    this.userCount = 0,
  });

  final String id;
  final String name;
  final bool fullAccess;
  final List<String> permissions;
  final int userCount;

  factory OrgRole.fromJson(Map<String, dynamic> json) {
    final perms = <String>[];
    final raw = json['permissions'];
    if (raw is List) {
      for (final p in raw) {
        final s = '$p'.trim();
        if (s.isNotEmpty) perms.add(s);
      }
    }
    return OrgRole(
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? ''}',
      fullAccess: json['fullAccess'] == true,
      permissions: perms,
      userCount: (json['userCount'] is num)
          ? (json['userCount'] as num).toInt()
          : int.tryParse('${json['userCount'] ?? 0}') ?? 0,
    );
  }

  OrgRole copyWith({
    String? id,
    String? name,
    bool? fullAccess,
    List<String>? permissions,
    int? userCount,
  }) {
    return OrgRole(
      id: id ?? this.id,
      name: name ?? this.name,
      fullAccess: fullAccess ?? this.fullAccess,
      permissions: permissions ?? this.permissions,
      userCount: userCount ?? this.userCount,
    );
  }
}

class SettingRow {
  const SettingRow({required this.key, required this.value});

  final String key;
  final String value;

  factory SettingRow.fromJson(Map<String, dynamic> json) {
    return SettingRow(
      key: '${json['key'] ?? ''}',
      value: '${json['value'] ?? ''}',
    );
  }
}

class CouponItem {
  const CouponItem({
    required this.id,
    required this.code,
    required this.type,
    required this.value,
    this.minOrderIqd = 0,
    this.maxUses,
    this.isActive = true,
    this.endsAt,
  });

  final String id;
  final String code;
  final String type;
  final int value;
  final int minOrderIqd;
  final int? maxUses;
  final bool isActive;
  final DateTime? endsAt;

  factory CouponItem.fromJson(Map<String, dynamic> json) {
    return CouponItem(
      id: '${json['id'] ?? ''}',
      code: '${json['code'] ?? ''}',
      type: '${json['type'] ?? 'PERCENT'}',
      value: (json['value'] is num)
          ? (json['value'] as num).toInt()
          : int.tryParse('${json['value']}') ?? 0,
      minOrderIqd: (json['minOrderIqd'] is num)
          ? (json['minOrderIqd'] as num).toInt()
          : int.tryParse('${json['minOrderIqd']}') ?? 0,
      maxUses: json['maxUses'] == null
          ? null
          : (json['maxUses'] is num)
              ? (json['maxUses'] as num).toInt()
              : int.tryParse('${json['maxUses']}'),
      isActive: json['isActive'] != false,
      endsAt: DateTime.tryParse('${json['endsAt'] ?? ''}'),
    );
  }
}

class LoginSession {
  const LoginSession({
    required this.id,
    this.at,
    this.ipAddress = '',
    this.device = '',
    this.location = '',
    this.isCurrent = false,
  });

  final String id;
  final DateTime? at;
  final String ipAddress;
  final String device;
  final String location;
  final bool isCurrent;

  LoginSession copyWith({
    String? id,
    DateTime? at,
    String? ipAddress,
    String? device,
    String? location,
    bool? isCurrent,
  }) {
    return LoginSession(
      id: id ?? this.id,
      at: at ?? this.at,
      ipAddress: ipAddress ?? this.ipAddress,
      device: device ?? this.device,
      location: location ?? this.location,
      isCurrent: isCurrent ?? this.isCurrent,
    );
  }

  factory LoginSession.fromJson(Map<String, dynamic> json) {
    return LoginSession(
      id: '${json['id'] ?? ''}',
      at: DateTime.tryParse('${json['at'] ?? ''}'),
      ipAddress: '${json['ipAddress'] ?? ''}',
      device: '${json['device'] ?? ''}',
      location: '${json['location'] ?? json['city'] ?? json['country'] ?? ''}',
      isCurrent: json['isCurrent'] == true,
    );
  }
}

class PasskeyItem {
  const PasskeyItem({
    required this.id,
    this.label = '',
    this.deviceType = '',
    this.backedUp = false,
    this.transports = const [],
    this.createdAt,
    this.lastUsedAt,
  });

  final String id;
  final String label;
  final String deviceType;
  final bool backedUp;
  final List<String> transports;
  final DateTime? createdAt;
  final DateTime? lastUsedAt;

  factory PasskeyItem.fromJson(Map<String, dynamic> json) {
    final transportsRaw = json['transports'];
    return PasskeyItem(
      id: '${json['id'] ?? ''}',
      label: '${json['label'] ?? ''}',
      deviceType: '${json['deviceType'] ?? ''}',
      backedUp: json['backedUp'] == true,
      transports: transportsRaw is List
          ? transportsRaw.map((e) => '$e').toList()
          : const [],
      createdAt: DateTime.tryParse('${json['createdAt'] ?? ''}'),
      lastUsedAt: DateTime.tryParse('${json['lastUsedAt'] ?? ''}'),
    );
  }
}

class ExchangeRateInfo {
  const ExchangeRateInfo({
    required this.usdToIqd,
    this.eurToIqd = 0,
    this.city = '',
    this.source = '',
    this.updatedAt,
  });

  final double usdToIqd;

  /// IQD per 1 EUR from the exchange-rate API. Zero if the server does not
  /// supply a EUR rate (caller should fall back to USD rate in that case).
  final double eurToIqd;
  final String city;
  final String source;
  final DateTime? updatedAt;

  factory ExchangeRateInfo.fromJson(Map<String, dynamic> json) {
    return ExchangeRateInfo(
      usdToIqd: (json['usdToIqd'] is num)
          ? (json['usdToIqd'] as num).toDouble()
          : double.tryParse('${json['usdToIqd']}') ?? 0,
      eurToIqd: (json['eurToIqd'] is num)
          ? (json['eurToIqd'] as num).toDouble()
          : double.tryParse('${json['eurToIqd'] ?? ''}') ?? 0,
      city: '${json['city'] ?? ''}',
      source: '${json['source'] ?? ''}',
      updatedAt: DateTime.tryParse('${json['updatedAt'] ?? ''}'),
    );
  }
}
