class StockMovement {
  const StockMovement({
    required this.id,
    required this.productId,
    required this.name,
    required this.previous,
    required this.counted,
    required this.at,
    this.reason = 'Counter Check',
    this.status = 'queued',
  });

  final String id;
  final String productId;
  final String name;
  final int previous;
  final int counted;
  final DateTime at;
  final String reason;
  final String status;

  int get difference => counted - previous;

  Map<String, dynamic> toJson() => {
        'id': id,
        'productId': productId,
        'name': name,
        'previous': previous,
        'counted': counted,
        'difference': difference,
        'reason': reason,
        'at': at.toIso8601String(),
        'status': status,
      };

  factory StockMovement.fromJson(Map<String, dynamic> json) {
    return StockMovement(
      id: '${json['id'] ?? ''}',
      productId: '${json['productId'] ?? ''}',
      name: '${json['name'] ?? ''}',
      previous: _int(json['previous']),
      counted: _int(json['counted']),
      at: DateTime.tryParse('${json['at']}') ?? DateTime.now(),
      reason: '${json['reason'] ?? 'Counter Check'}',
      status: '${json['status'] ?? 'queued'}',
    );
  }
}

int _int(Object? raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.round();
  return int.tryParse('$raw') ?? 0;
}
