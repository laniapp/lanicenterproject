class PlatformOperator {
  const PlatformOperator({
    required this.id,
    required this.email,
    required this.name,
    required this.role,
    required this.isActive,
    this.phone,
    this.createdAt,
    this.permissions = const [],
    this.mfaEnabled = false,
  });

  final String id;
  final String email;
  final String name;
  final String role;
  final bool isActive;
  final String? phone;
  final DateTime? createdAt;
  final List<String> permissions;
  final bool mfaEnabled;

  bool get isOwner => role.toUpperCase() == 'OWNER';

  factory PlatformOperator.fromJson(Map<String, dynamic> json) {
    final rawPerms = json['permissions'];
    return PlatformOperator(
      id: '${json['id'] ?? ''}',
      email: '${json['email'] ?? ''}',
      name: '${json['name'] ?? ''}',
      role: '${json['role'] ?? 'STAFF'}',
      isActive: json['isActive'] != false,
      phone: json['phone']?.toString(),
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse('${json['createdAt']}')
          : null,
      permissions: rawPerms is List
          ? rawPerms.map((e) => '$e').toList()
          : const [],
      mfaEnabled: json['mfaEnabled'] == true,
    );
  }
}
