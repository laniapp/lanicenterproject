class PlatformDashboard {
  const PlatformDashboard({
    required this.days,
    required this.totalOrgs,
    required this.activeOrgs,
    required this.suspendedOrgs,
    required this.newOrgs,
    required this.ordersInPeriod,
    required this.gmvIqd,
    required this.orgsOverTime,
    this.ordersOverTime = const [],
    this.ordersByStatus = const [],
    this.ordersByPaymentMethod = const [],
    this.topSellers = const [],
    this.previousPeriod,
    this.money,
  });

  final int days;
  final int totalOrgs;
  final int activeOrgs;
  final int suspendedOrgs;
  final int newOrgs;
  final int ordersInPeriod;
  final double gmvIqd;
  final List<OrgDayCount> orgsOverTime;
  final List<OrdersDayPoint> ordersOverTime;
  final List<StatusCount> ordersByStatus;
  final List<MethodCount> ordersByPaymentMethod;
  final List<TopSellerRow> topSellers;
  final DashboardPreviousPeriod? previousPeriod;
  final DashboardMoney? money;

  double deltaPct(num current, num previous) {
    if (previous == 0) return current == 0 ? 0 : 100;
    return ((current - previous) / previous) * 100;
  }

  double get ordersDeltaPct =>
      deltaPct(ordersInPeriod, previousPeriod?.ordersInPeriod ?? 0);
  double get gmvDeltaPct => deltaPct(gmvIqd, previousPeriod?.gmvIqd ?? 0);
  double get newOrgsDeltaPct =>
      deltaPct(newOrgs, previousPeriod?.newOrgs ?? 0);
  double get activeOrgsDeltaPct =>
      deltaPct(activeOrgs, previousPeriod?.activeOrgs ?? 0);

  factory PlatformDashboard.fromJson(Map<String, dynamic> json) {
    DashboardPreviousPeriod? prev;
    final rawPrev = json['previousPeriod'];
    if (rawPrev is Map) {
      prev = DashboardPreviousPeriod.fromJson(
        Map<String, dynamic>.from(rawPrev),
      );
    }
    DashboardMoney? money;
    final rawMoney = json['money'];
    if (rawMoney is Map) {
      money = DashboardMoney.fromJson(Map<String, dynamic>.from(rawMoney));
    }
    return PlatformDashboard(
      days: (json['days'] as num?)?.toInt() ?? 30,
      totalOrgs: (json['totalOrgs'] as num?)?.toInt() ?? 0,
      activeOrgs: (json['activeOrgs'] as num?)?.toInt() ?? 0,
      suspendedOrgs: (json['suspendedOrgs'] as num?)?.toInt() ?? 0,
      newOrgs: (json['newOrgs'] as num?)?.toInt() ?? 0,
      ordersInPeriod: (json['ordersInPeriod'] as num?)?.toInt() ?? 0,
      gmvIqd: (json['gmvIqd'] as num?)?.toDouble() ?? 0,
      orgsOverTime: (json['orgsOverTime'] as List? ?? [])
          .whereType<Map>()
          .map((e) => OrgDayCount.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      ordersOverTime: (json['ordersOverTime'] as List? ?? [])
          .whereType<Map>()
          .map((e) => OrdersDayPoint.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      ordersByStatus: (json['ordersByStatus'] as List? ?? [])
          .whereType<Map>()
          .map((e) => StatusCount.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      ordersByPaymentMethod: (json['ordersByPaymentMethod'] as List? ?? [])
          .whereType<Map>()
          .map((e) => MethodCount.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      topSellers: (json['topSellers'] as List? ?? [])
          .whereType<Map>()
          .map((e) => TopSellerRow.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      previousPeriod: prev,
      money: money,
    );
  }
}

class DashboardPreviousPeriod {
  const DashboardPreviousPeriod({
    required this.ordersInPeriod,
    required this.gmvIqd,
    required this.newOrgs,
    required this.activeOrgs,
  });

  final int ordersInPeriod;
  final double gmvIqd;
  final int newOrgs;
  final int activeOrgs;

  factory DashboardPreviousPeriod.fromJson(Map<String, dynamic> json) {
    return DashboardPreviousPeriod(
      ordersInPeriod: (json['ordersInPeriod'] as num?)?.toInt() ?? 0,
      gmvIqd: (json['gmvIqd'] as num?)?.toDouble() ?? 0,
      newOrgs: (json['newOrgs'] as num?)?.toInt() ?? 0,
      activeOrgs: (json['activeOrgs'] as num?)?.toInt() ?? 0,
    );
  }
}

class DashboardMoney {
  const DashboardMoney({
    required this.heldCount,
    required this.heldNetIqd,
    required this.releasableCount,
    required this.releasableNetIqd,
    required this.pendingPayoutCount,
    required this.pendingPayoutIqd,
    required this.feeRevenueIqd,
  });

  final int heldCount;
  final double heldNetIqd;
  final int releasableCount;
  final double releasableNetIqd;
  final int pendingPayoutCount;
  final double pendingPayoutIqd;
  final double feeRevenueIqd;

  factory DashboardMoney.fromJson(Map<String, dynamic> json) {
    double d(dynamic v) => (v is num) ? v.toDouble() : double.tryParse('$v') ?? 0;
    int i(dynamic v) => (v is num) ? v.toInt() : int.tryParse('$v') ?? 0;
    return DashboardMoney(
      heldCount: i(json['heldCount']),
      heldNetIqd: d(json['heldNetIqd']),
      releasableCount: i(json['releasableCount']),
      releasableNetIqd: d(json['releasableNetIqd']),
      pendingPayoutCount: i(json['pendingPayoutCount']),
      pendingPayoutIqd: d(json['pendingPayoutIqd']),
      feeRevenueIqd: d(json['feeRevenueIqd']),
    );
  }
}

class OrgDayCount {
  const OrgDayCount({required this.date, required this.count});

  final String date;
  final int count;

  factory OrgDayCount.fromJson(Map<String, dynamic> json) {
    return OrgDayCount(
      date: '${json['date'] ?? ''}',
      count: (json['count'] as num?)?.toInt() ?? 0,
    );
  }
}

class OrdersDayPoint {
  const OrdersDayPoint({
    required this.date,
    required this.count,
    required this.gmvIqd,
  });

  final String date;
  final int count;
  final double gmvIqd;

  factory OrdersDayPoint.fromJson(Map<String, dynamic> json) {
    return OrdersDayPoint(
      date: '${json['date'] ?? ''}',
      count: (json['count'] as num?)?.toInt() ?? 0,
      gmvIqd: (json['gmvIqd'] as num?)?.toDouble() ?? 0,
    );
  }
}

class StatusCount {
  const StatusCount({required this.status, required this.count});

  final String status;
  final int count;

  factory StatusCount.fromJson(Map<String, dynamic> json) {
    return StatusCount(
      status: '${json['status'] ?? ''}',
      count: (json['count'] as num?)?.toInt() ?? 0,
    );
  }
}

class MethodCount {
  const MethodCount({required this.method, required this.count});

  final String method;
  final int count;

  factory MethodCount.fromJson(Map<String, dynamic> json) {
    return MethodCount(
      method: '${json['method'] ?? ''}',
      count: (json['count'] as num?)?.toInt() ?? 0,
    );
  }
}

class TopSellerRow {
  const TopSellerRow({
    required this.sellerId,
    required this.sellerName,
    required this.orders,
    required this.gmvIqd,
  });

  final String sellerId;
  final String sellerName;
  final int orders;
  final double gmvIqd;

  factory TopSellerRow.fromJson(Map<String, dynamic> json) {
    return TopSellerRow(
      sellerId: '${json['sellerId'] ?? ''}',
      sellerName: '${json['sellerName'] ?? json['sellerId'] ?? ''}',
      orders: (json['orders'] as num?)?.toInt() ?? 0,
      gmvIqd: (json['gmvIqd'] as num?)?.toDouble() ?? 0,
    );
  }
}

class AuditLogEntry {
  const AuditLogEntry({
    required this.id,
    required this.action,
    required this.targetType,
    required this.createdAt,
    this.targetId,
    this.meta,
    this.ip,
    this.actorName,
    this.actorEmail,
  });

  final String id;
  final String action;
  final String targetType;
  final DateTime createdAt;
  final String? targetId;
  final dynamic meta;
  final String? ip;
  final String? actorName;
  final String? actorEmail;

  factory AuditLogEntry.fromJson(Map<String, dynamic> json) {
    final actor = json['actor'];
    Map<String, dynamic>? actorMap;
    if (actor is Map) {
      actorMap = Map<String, dynamic>.from(actor);
    }
    return AuditLogEntry(
      id: '${json['id'] ?? ''}',
      action: '${json['action'] ?? ''}',
      targetType: '${json['targetType'] ?? ''}',
      targetId: json['targetId']?.toString(),
      meta: json['meta'],
      ip: json['ip']?.toString(),
      createdAt:
          DateTime.tryParse('${json['createdAt']}') ?? DateTime.now(),
      actorName: actorMap?['name']?.toString(),
      actorEmail: actorMap?['email']?.toString(),
    );
  }
}
