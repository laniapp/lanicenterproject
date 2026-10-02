class DashboardStats {
  const DashboardStats({
    required this.productCount,
    required this.orderCount,
    required this.customerCount,
    required this.totalRevenueIqd,
    required this.walletFib,
    required this.walletFastpay,
    required this.walletZain,
    required this.walletQi,
    this.message = '',
  });

  final int productCount;
  final int orderCount;
  final int customerCount;
  final double totalRevenueIqd;
  final double walletFib;
  final double walletFastpay;
  final double walletZain;
  final double walletQi;
  final String message;

  /// Back-compat alias used by older call sites.
  int get userCount => customerCount;

  /// Back-compat alias — value is IQD.
  double get totalRevenue => totalRevenueIqd;

  factory DashboardStats.fromJson(Map<String, dynamic> json) {
    final stats = Map<String, dynamic>.from(json['stats'] as Map? ?? {});
    final wallet = Map<String, dynamic>.from(stats['wallet'] as Map? ?? {});
    return DashboardStats(
      message: '${json['message'] ?? ''}',
      productCount: _asInt(stats['productCount']),
      orderCount: _asInt(stats['orderCount']),
      customerCount: _asInt(
        stats['customerCount'] ?? stats['userCount'],
      ),
      totalRevenueIqd: _asDouble(
        stats['totalRevenueIqd'] ?? stats['totalRevenue'],
      ),
      walletFib: _asDouble(wallet['fib']),
      walletFastpay: _asDouble(wallet['fastpay']),
      walletZain: _asDouble(wallet['zain']),
      walletQi: _asDouble(wallet['qi']),
    );
  }
}

int _asInt(dynamic v) => (v is num) ? v.toInt() : int.tryParse('$v') ?? 0;
double _asDouble(dynamic v) =>
    (v is num) ? v.toDouble() : double.tryParse('$v') ?? 0;
