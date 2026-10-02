class OrderLineItem {
  const OrderLineItem({
    required this.name,
    required this.qty,
    this.sku = '',
    this.variantId = '',
    this.unitPrice = 0,
  });

  final String name;
  final int qty;
  final String sku;
  final String variantId;
  final double unitPrice;

  String get detailSubtitle {
    final parts = <String>['× $qty'];
    if (sku.trim().isNotEmpty) parts.add('SKU ${sku.trim()}');
    return parts.join(' · ');
  }

  factory OrderLineItem.fromJson(Map<String, dynamic> json) {
    return OrderLineItem(
      name: '${json['name'] ?? json['productName'] ?? json['title'] ?? ''}',
      qty: _i(json['qty'] ?? json['quantity']),
      sku: '${json['sku'] ?? ''}',
      variantId: '${json['variantId'] ?? ''}',
      unitPrice: _d(json['unitPrice'] ?? json['price'] ?? json['priceIqd']),
    );
  }
}

class OrderTimelineEntry {
  const OrderTimelineEntry({
    required this.status,
    this.note = '',
    this.trackingCode = '',
    this.at,
    this.by = '',
  });

  final String status;
  final String note;
  final String trackingCode;
  final DateTime? at;
  final String by;

  factory OrderTimelineEntry.fromJson(Map<String, dynamic> json) {
    return OrderTimelineEntry(
      status: '${json['status'] ?? ''}',
      note: '${json['note'] ?? ''}',
      trackingCode: '${json['trackingCode'] ?? ''}',
      at: DateTime.tryParse('${json['at'] ?? json['timestamp'] ?? ''}'),
      by: '${json['by'] ?? ''}',
    );
  }
}

class OrderItem {
  const OrderItem({
    required this.id,
    required this.customerName,
    required this.phone,
    required this.status,
    this.governorate = '',
    this.district = '',
    this.landmark = '',
    this.latitude,
    this.longitude,
    this.totalUsd = 0,
    this.codAmountIqd = 0,
    this.createdAt,
    this.trackingCode = '',
    this.lines = const [],
    this.timeline = const [],
    this.raw = const {},
  });

  final String id;
  final String customerName;
  final String phone;
  final String status;
  final String governorate;
  final String district;
  final String landmark;
  final double? latitude;
  final double? longitude;
  final double totalUsd;
  final double codAmountIqd;
  final DateTime? createdAt;
  final String trackingCode;
  final List<OrderLineItem> lines;
  final List<OrderTimelineEntry> timeline;
  final Map<String, dynamic> raw;

  String get addressLabel {
    final parts = [
      if (governorate.isNotEmpty) governorate,
      if (district.isNotEmpty) district,
      if (landmark.isNotEmpty) landmark,
    ];
    return parts.join(' · ');
  }

  bool get hasCoords =>
      latitude != null &&
      longitude != null &&
      latitude!.isFinite &&
      longitude!.isFinite;

  factory OrderItem.fromJson(Map<String, dynamic> json) {
    final meta = Map<String, dynamic>.from(
      (json['paymentMeta'] is Map)
          ? json['paymentMeta'] as Map
          : const <String, dynamic>{},
    );
    final itemsRaw = meta['items'] ?? meta['lines'] ?? json['items'] ?? json['lines'];
    final lines = <OrderLineItem>[];
    if (itemsRaw is List) {
      for (final e in itemsRaw) {
        if (e is Map) {
          lines.add(OrderLineItem.fromJson(Map<String, dynamic>.from(e)));
        }
      }
    }
    final timelineRaw = meta['timeline'] ?? meta['history'];
    final timeline = <OrderTimelineEntry>[];
    if (timelineRaw is List) {
      for (final e in timelineRaw) {
        if (e is Map) {
          timeline.add(
            OrderTimelineEntry.fromJson(Map<String, dynamic>.from(e)),
          );
        }
      }
    }
    String tracking = '${meta['trackingCode'] ?? json['trackingCode'] ?? ''}';
    if (tracking.isEmpty && timeline.isNotEmpty) {
      for (final t in timeline.reversed) {
        if (t.trackingCode.isNotEmpty) {
          tracking = t.trackingCode;
          break;
        }
      }
    }
    return OrderItem(
      id: '${json['id'] ?? ''}',
      customerName: '${json['customerName'] ?? ''}',
      phone: '${json['phone'] ?? ''}',
      status: '${json['status'] ?? ''}',
      governorate: '${json['governorate'] ?? ''}',
      district: '${json['district'] ?? ''}',
      landmark: '${json['landmark'] ?? ''}',
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      totalUsd: _d(json['totalUsd']),
      codAmountIqd: _d(json['codAmountIqd']),
      createdAt: DateTime.tryParse('${json['createdAt'] ?? ''}'),
      trackingCode: tracking,
      lines: lines,
      timeline: timeline,
      raw: Map<String, dynamic>.from(json),
    );
  }
}

class OrdersPage {
  const OrdersPage({
    required this.items,
    required this.total,
    required this.page,
    required this.pageSize,
    required this.totalPages,
  });

  final List<OrderItem> items;
  final int total;
  final int page;
  final int pageSize;
  final int totalPages;

  factory OrdersPage.fromJson(dynamic data) {
    if (data is List) {
      final items = data
          .whereType<Map>()
          .map((e) => OrderItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      return OrdersPage(
        items: items,
        total: items.length,
        page: 1,
        pageSize: items.length,
        totalPages: 1,
      );
    }
    final map = Map<String, dynamic>.from(data as Map);
    final raw = map['items'];
    final items = (raw is List)
        ? raw
            .whereType<Map>()
            .map((e) => OrderItem.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <OrderItem>[];
    return OrdersPage(
      items: items,
      total: _i(map['total']),
      page: _i(map['page']),
      pageSize: _i(map['pageSize']),
      totalPages: _i(map['totalPages']),
    );
  }
}

const sellerOrderStatuses = [
  'PENDING',
  'AWAITING_PAYMENT',
  'PROCESSING',
  'DISPATCHED',
  'DELIVERED',
  'RETURNED',
  'FAILED',
];

double _d(dynamic v) => (v is num) ? v.toDouble() : double.tryParse('$v') ?? 0;
int _i(dynamic v) => (v is num) ? v.toInt() : int.tryParse('$v') ?? 0;
