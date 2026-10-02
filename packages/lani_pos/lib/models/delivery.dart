import 'delivery_item.dart';

class Delivery {
  final String id;
  final String customerName;
  final String address;
  final String phone;
  final String status; // e.g. 'Pending', 'In Transit', 'Delivered'
  final DateTime? deliveredDate;
  final List<DeliveryItem> items;
  final double deliveryFee;
  final double subtotal;
  final double discount;
  final double total;

  Delivery({
    required this.id,
    required this.customerName,
    required this.address,
    required this.phone,
    required this.status,
    this.deliveredDate,
    required this.items,
    this.deliveryFee = 0.0,
    this.subtotal = 0.0,
    this.discount = 0.0,
    this.total = 0.0,
  });
}
