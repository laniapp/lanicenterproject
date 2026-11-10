class Organization {
  const Organization({
    required this.id,
    this.publicId = '',
    required this.name,
    required this.phone,
    required this.businessType,
    required this.isActive,
    required this.createdAt,
    this.users = 0,
    this.products = 0,
    this.orders = 0,
    this.suspendedAt,
    this.suspendedReason,
    this.staff = const [],
    this.recentOrders = const [],
    this.platformFeePercent = 8,
    this.settlementMode = 'ON_DELIVERED',
    this.settlementScheduleCron,
    this.settlementDelayDays = 0,
    this.payoutMinIqd = 0,
    this.verified = false,
    this.topRated = false,
    this.posEnabled = false,
  });

  final String id;
  final String publicId;
  final String name;
  final String phone;
  final String businessType;
  final bool isActive;
  final DateTime createdAt;
  final int users;
  final int products;
  final int orders;
  final DateTime? suspendedAt;
  final String? suspendedReason;
  final List<OrgStaffMember> staff;
  final List<OrgRecentOrder> recentOrders;
  final double platformFeePercent;
  final String settlementMode;
  final String? settlementScheduleCron;
  final int settlementDelayDays;
  final int payoutMinIqd;
  final bool verified;
  final bool topRated;
  final bool posEnabled;

  Organization copyWith({
    bool? isActive,
    String? suspendedReason,
    bool? verified,
    bool? topRated,
    bool? posEnabled,
    double? platformFeePercent,
    String? settlementMode,
    String? settlementScheduleCron,
    int? settlementDelayDays,
    int? payoutMinIqd,
  }) {
    return Organization(
      id: id,
      publicId: publicId,
      name: name,
      phone: phone,
      businessType: businessType,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt,
      users: users,
      products: products,
      orders: orders,
      suspendedAt: suspendedAt,
      suspendedReason: suspendedReason ?? this.suspendedReason,
      staff: staff,
      recentOrders: recentOrders,
      platformFeePercent: platformFeePercent ?? this.platformFeePercent,
      settlementMode: settlementMode ?? this.settlementMode,
      settlementScheduleCron:
          settlementScheduleCron ?? this.settlementScheduleCron,
      settlementDelayDays: settlementDelayDays ?? this.settlementDelayDays,
      payoutMinIqd: payoutMinIqd ?? this.payoutMinIqd,
      verified: verified ?? this.verified,
      topRated: topRated ?? this.topRated,
      posEnabled: posEnabled ?? this.posEnabled,
    );
  }

  factory Organization.fromJson(Map<String, dynamic> json) {
    return Organization(
      id: '${json['id'] ?? ''}',
      publicId: '${json['publicId'] ?? ''}',
      name: '${json['name'] ?? ''}',
      phone: '${json['phone'] ?? ''}',
      businessType: '${json['businessType'] ?? ''}',
      isActive: json['isActive'] != false,
      createdAt:
          DateTime.tryParse('${json['createdAt']}') ?? DateTime.now(),
      users: _asInt(json['users']),
      products: _asInt(json['products']),
      orders: _asInt(json['orders']),
      suspendedAt: json['suspendedAt'] != null
          ? DateTime.tryParse('${json['suspendedAt']}')
          : null,
      suspendedReason: json['suspendedReason']?.toString(),
      staff: (json['staff'] as List? ?? [])
          .whereType<Map>()
          .map((e) => OrgStaffMember.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      recentOrders: (json['recentOrders'] as List? ?? [])
          .whereType<Map>()
          .map((e) => OrgRecentOrder.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      platformFeePercent: _asDouble(json['platformFeePercent'], 8),
      settlementMode: '${json['settlementMode'] ?? 'ON_DELIVERED'}',
      settlementScheduleCron: json['settlementScheduleCron']?.toString(),
      settlementDelayDays: _asInt(json['settlementDelayDays']),
      payoutMinIqd: _asInt(json['payoutMinIqd']),
      verified: json['verified'] == true,
      topRated: json['topRated'] == true,
      posEnabled: json['posEnabled'] == true,
    );
  }

  static int _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('$v') ?? 0;
  }

  static double _asDouble(dynamic v, [double fallback = 0]) {
    if (v is num) return v.toDouble();
    return double.tryParse('$v') ?? fallback;
  }
}

class OrgStaffMember {
  const OrgStaffMember({
    required this.id,
    required this.email,
    required this.name,
    required this.role,
    required this.isActive,
  });

  final String id;
  final String email;
  final String name;
  final String role;
  final bool isActive;

  factory OrgStaffMember.fromJson(Map<String, dynamic> json) {
    return OrgStaffMember(
      id: '${json['id'] ?? ''}',
      email: '${json['email'] ?? ''}',
      name: '${json['name'] ?? ''}',
      role: '${json['role'] ?? ''}',
      isActive: json['isActive'] != false,
    );
  }
}

class OrgRecentOrder {
  const OrgRecentOrder({
    required this.id,
    required this.status,
    required this.customerName,
    required this.totalIqd,
    required this.createdAt,
    this.phone,
    this.paymentMethod,
    this.paymentStatus,
  });

  final String id;
  final String status;
  final String customerName;
  final double totalIqd;
  final DateTime createdAt;
  final String? phone;
  final String? paymentMethod;
  final String? paymentStatus;

  factory OrgRecentOrder.fromJson(Map<String, dynamic> json) {
    return OrgRecentOrder(
      id: '${json['id'] ?? ''}',
      status: '${json['status'] ?? ''}',
      customerName: '${json['customerName'] ?? ''}',
      totalIqd: (json['totalIqd'] as num?)?.toDouble() ?? 0,
      createdAt:
          DateTime.tryParse('${json['createdAt']}') ?? DateTime.now(),
      phone: json['phone']?.toString(),
      paymentMethod: json['paymentMethod']?.toString(),
      paymentStatus: json['paymentStatus']?.toString(),
    );
  }
}

class OrgFinance {
  const OrgFinance({
    required this.heldCount,
    required this.heldGrossIqd,
    required this.heldNetIqd,
    required this.releasedCount,
    required this.releasedNetIqd,
    required this.feeRevenueIqd,
    required this.paidOutIqd,
    required this.sellerPayableIqd,
  });

  final int heldCount;
  final double heldGrossIqd;
  final double heldNetIqd;
  final int releasedCount;
  final double releasedNetIqd;
  final double feeRevenueIqd;
  final double paidOutIqd;
  final double sellerPayableIqd;

  factory OrgFinance.fromJson(Map<String, dynamic> json) {
    double d(dynamic v) => (v is num) ? v.toDouble() : double.tryParse('$v') ?? 0;
    int i(dynamic v) => (v is num) ? v.toInt() : int.tryParse('$v') ?? 0;
    return OrgFinance(
      heldCount: i(json['heldCount']),
      heldGrossIqd: d(json['heldGrossIqd']),
      heldNetIqd: d(json['heldNetIqd']),
      releasedCount: i(json['releasedCount']),
      releasedNetIqd: d(json['releasedNetIqd']),
      feeRevenueIqd: d(json['feeRevenueIqd']),
      paidOutIqd: d(json['paidOutIqd']),
      sellerPayableIqd: d(json['sellerPayableIqd']),
    );
  }
}
