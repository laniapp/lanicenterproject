class DeliveryItem {
  final String productId;
  final String productName;
  final int quantity;
  final double salePriceIqd;
  final double salePriceUsd;
  final double discount;

  DeliveryItem({
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.salePriceIqd,
    required this.salePriceUsd,
    this.discount = 0.0,
  });

  double get totalIqd => (salePriceIqd * quantity) - discount;
  double get totalUsd => (salePriceUsd * quantity) - (discount > 0 ? discount : 0);

  Map<String, dynamic> toMap() => {
    'productId': productId,
    'productName': productName,
    'quantity': quantity,
    'salePriceIqd': salePriceIqd,
    'salePriceUsd': salePriceUsd,
    'discount': discount,
  };

  factory DeliveryItem.fromMap(Map<String, dynamic> map) => DeliveryItem(
    productId: map['productId'],
    productName: map['productName'],
    quantity: map['quantity'],
    salePriceIqd: map['salePriceIqd'],
    salePriceUsd: map['salePriceUsd'],
    discount: map['discount'] ?? 0.0,
  );
}
