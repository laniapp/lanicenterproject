class SaleLine {
  const SaleLine({
    required this.productId,
    required this.name,
    required this.unitIqd,
    required this.qty,
    required this.stock,
  });

  final String productId;
  final String name;
  final int unitIqd;
  final int qty;
  final int stock;

  int get lineIqd => unitIqd * qty;

  SaleLine copyWith({int? qty, int? stock}) {
    return SaleLine(
      productId: productId,
      name: name,
      unitIqd: unitIqd,
      qty: qty ?? this.qty,
      stock: stock ?? this.stock,
    );
  }

  Map<String, dynamic> toJson() => {
        'productId': productId,
        'name': name,
        'unitIqd': unitIqd,
        'qty': qty,
        'stock': stock,
      };

  factory SaleLine.fromJson(Map<String, dynamic> json) {
    return SaleLine(
      productId: '${json['productId'] ?? ''}',
      name: '${json['name'] ?? ''}',
      unitIqd: _int(json['unitIqd']),
      qty: _int(json['qty']),
      stock: _int(json['stock']),
    );
  }
}

class CounterProduct {
  const CounterProduct({
    required this.id,
    required this.nameCkb,
    required this.nameEn,
    required this.nameAr,
    required this.priceIqd,
    required this.stock,
  });

  final String id;
  final String nameCkb;
  final String nameEn;
  final String nameAr;
  final int priceIqd;
  final int stock;

  String nameFor(String lang) {
    if (lang == 'en' && nameEn.trim().isNotEmpty) return nameEn.trim();
    if (lang == 'ar' && nameAr.trim().isNotEmpty) return nameAr.trim();
    if (nameCkb.trim().isNotEmpty) return nameCkb.trim();
    if (nameEn.trim().isNotEmpty) return nameEn.trim();
    return nameAr.trim();
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'nameCkb': nameCkb,
        'nameEn': nameEn,
        'nameAr': nameAr,
        'priceIqd': priceIqd,
        'stock': stock,
      };

  factory CounterProduct.fromJson(Map<String, dynamic> json) {
    return CounterProduct(
      id: '${json['id'] ?? ''}',
      nameCkb: '${json['nameCkb'] ?? ''}',
      nameEn: '${json['nameEn'] ?? ''}',
      nameAr: '${json['nameAr'] ?? ''}',
      priceIqd: _int(json['priceIqd']),
      stock: _int(json['stock']),
    );
  }
}

class QueuedSale {
  const QueuedSale({
    required this.id,
    required this.dayId,
    required this.lines,
    required this.totalIqd,
    required this.at,
    this.status = 'queued',
    this.note = '',
  });

  final String id;
  final String dayId;
  final List<SaleLine> lines;
  final int totalIqd;
  final DateTime at;
  final String status;
  final String note;

  Map<String, dynamic> toJson() => {
        'id': id,
        'dayId': dayId,
        'lines': lines.map((e) => e.toJson()).toList(),
        'totalIqd': totalIqd,
        'at': at.toIso8601String(),
        'status': status,
        'note': note,
      };

  factory QueuedSale.fromJson(Map<String, dynamic> json) {
    final raw = json['lines'];
    final lines = raw is List
        ? raw
            .whereType<Map>()
            .map((e) => SaleLine.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <SaleLine>[];
    return QueuedSale(
      id: '${json['id'] ?? ''}',
      dayId: '${json['dayId'] ?? ''}',
      lines: lines,
      totalIqd: _int(json['totalIqd']),
      at: DateTime.tryParse('${json['at']}') ?? DateTime.now(),
      status: '${json['status'] ?? 'queued'}',
      note: '${json['note'] ?? ''}',
    );
  }
}

int _int(Object? raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.round();
  return int.tryParse('$raw') ?? 0;
}
