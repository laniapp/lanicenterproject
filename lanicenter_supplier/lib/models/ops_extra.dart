class SellerNotificationItem {
  const SellerNotificationItem({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    this.readAt,
    this.createdAt,
    this.payload = const {},
  });

  final String id;
  final String type;
  final String title;
  final String body;
  final DateTime? readAt;
  final DateTime? createdAt;
  final Map<String, dynamic> payload;

  bool get isUnread => readAt == null;

  String? get orderId {
    final v = payload['orderId'] ?? payload['id'];
    final s = '$v'.trim();
    return s.isEmpty || s == 'null' ? null : s;
  }

  factory SellerNotificationItem.fromJson(Map<String, dynamic> json) {
    final payload = json['payload'];
    return SellerNotificationItem(
      id: '${json['id'] ?? ''}',
      type: '${json['type'] ?? ''}',
      title: '${json['title'] ?? ''}',
      body: '${json['body'] ?? ''}',
      readAt: DateTime.tryParse('${json['readAt'] ?? ''}'),
      createdAt: DateTime.tryParse('${json['createdAt'] ?? ''}'),
      payload: payload is Map
          ? Map<String, dynamic>.from(payload)
          : const <String, dynamic>{},
    );
  }
}

class NotificationsPage {
  const NotificationsPage({
    required this.items,
    required this.total,
    required this.unread,
  });

  final List<SellerNotificationItem> items;
  final int total;
  final int unread;

  factory NotificationsPage.fromJson(dynamic data) {
    final map = Map<String, dynamic>.from(data as Map);
    final raw = map['items'] as List? ?? [];
    return NotificationsPage(
      items: raw
          .whereType<Map>()
          .map((e) => SellerNotificationItem.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      total: (map['total'] is num)
          ? (map['total'] as num).toInt()
          : int.tryParse('${map['total']}') ?? 0,
      unread: (map['unread'] is num)
          ? (map['unread'] as num).toInt()
          : int.tryParse('${map['unread']}') ?? 0,
    );
  }
}

class OrderChatMessage {
  const OrderChatMessage({
    required this.id,
    required this.senderType,
    required this.senderId,
    required this.body,
    this.createdAt,
  });

  final String id;
  final String senderType;
  final String senderId;
  final String body;
  final DateTime? createdAt;

  bool get isStaff => senderType == 'SELLER_STAFF';

  factory OrderChatMessage.fromJson(Map<String, dynamic> json) {
    return OrderChatMessage(
      id: '${json['id'] ?? ''}',
      senderType: '${json['senderType'] ?? ''}',
      senderId: '${json['senderId'] ?? ''}',
      body: '${json['body'] ?? ''}',
      createdAt: DateTime.tryParse('${json['createdAt'] ?? ''}'),
    );
  }
}
