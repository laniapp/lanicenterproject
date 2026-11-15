import 'package:lanicenter_supplier/features/counter/sale/sale_draft.dart';

/// One buyer-app order on the same shelf as the counter.
class OnlineOrder {
  const OnlineOrder({
    required this.id,
    required this.customerName,
    required this.phone,
    required this.address,
    required this.paid,
    required this.lines,
    this.status = 'new',
  });

  final String id;
  final String customerName;
  final String phone;
  final String address;
  final bool paid;
  final List<SaleLine> lines;

  /// new, packing, ready, out, handed
  final String status;

  /// Packed goods stay off the shelf until the driver hands them over.
  bool get reservesStock => status != 'handed';

  OnlineOrder copyWith({String? status}) {
    return OnlineOrder(
      id: id,
      customerName: customerName,
      phone: phone,
      address: address,
      paid: paid,
      lines: lines,
      status: status ?? this.status,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'customerName': customerName,
        'phone': phone,
        'address': address,
        'paid': paid,
        'status': status,
        'lines': lines.map((line) => line.toJson()).toList(),
      };

  factory OnlineOrder.fromJson(Map<String, dynamic> json) {
    final raw = json['lines'];
    final lines = raw is List
        ? raw
            .whereType<Map>()
            .map((e) => SaleLine.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <SaleLine>[];
    return OnlineOrder(
      id: '${json['id'] ?? ''}',
      customerName: '${json['customerName'] ?? ''}',
      phone: '${json['phone'] ?? ''}',
      address: '${json['address'] ?? ''}',
      paid: json['paid'] == true,
      status: '${json['status'] ?? 'new'}',
      lines: lines,
    );
  }

  static List<OnlineOrder> demo() {
    return [
      OnlineOrder(
        id: '1042',
        customerName: 'لانە',
        phone: '+9647501112233',
        address: 'سلێمانی، سەروە',
        paid: true,
        status: 'new',
        lines: const [
          SaleLine(
            productId: 'fav-tea',
            name: 'چا',
            unitIqd: 100000,
            qty: 12,
            stock: 12,
          ),
        ],
      ),
      OnlineOrder(
        id: '1043',
        customerName: 'ئارام',
        phone: '+9647704445566',
        address: 'ھەولێر، ئیتاڵی شاری ١',
        paid: false,
        status: 'packing',
        lines: const [
          SaleLine(
            productId: 'fav-bread',
            name: 'نان',
            unitIqd: 1500,
            qty: 2,
            stock: 40,
          ),
        ],
      ),
      const OnlineOrder(
        id: '1048',
        customerName: 'شنیا',
        phone: '+9647509998877',
        address: 'دھۆک، نۆھەدرا',
        paid: false,
        status: 'ready',
        lines: [
          SaleLine(
            productId: 'fav-oil',
            name: 'ڕۆن',
            unitIqd: 2500000,
            qty: 1,
            stock: 0,
          ),
        ],
      ),
    ];
  }
}
