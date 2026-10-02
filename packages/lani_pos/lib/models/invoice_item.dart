class InvoiceItem {
  final String productId;
  final String productName;
  final int quantity;
  final double purchasePrice;
  final double salePrice;
  final String? note;
  final double? wacAtSale;
  /// Path of the photo chosen for this line (optional; shows which color/variant).
  final String? selectedImagePath;
  final double purchasePriceUsd;
  final double purchasePriceIqd;
  final double salePriceUsd;
  final double salePriceIqd;

  InvoiceItem({
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.purchasePrice,
    required this.salePrice,
    this.note,
    this.wacAtSale,
    this.selectedImagePath,
    double? purchasePriceUsd,
    double? purchasePriceIqd,
    double? salePriceUsd,
    double? salePriceIqd,
  })  : purchasePriceUsd = purchasePriceUsd ?? 0.0,
        purchasePriceIqd = purchasePriceIqd ?? purchasePrice,
        salePriceUsd = salePriceUsd ?? 0.0,
        salePriceIqd = salePriceIqd ?? salePrice;

  String get displayName => productName;

  Map<String, dynamic> toMap() {
    return {
      'productId': productId,
      'productName': productName,
      'quantity': quantity,
      'purchasePrice': purchasePrice,
      'salePrice': salePrice,
      'note': note,
      'wacAtSale': wacAtSale,
      'selectedImagePath': selectedImagePath,
      'purchasePriceUsd': purchasePriceUsd,
      'purchasePriceIqd': purchasePriceIqd,
      'salePriceUsd': salePriceUsd,
      'salePriceIqd': salePriceIqd,
    };
  }

  factory InvoiceItem.fromMap(Map<String, dynamic> map) {
    final selectedImage = map['selectedImagePath']?.toString() ?? map['selectedColor']?.toString();
    return InvoiceItem(
      productId: map['productId'],
      productName: map['productName'],
      quantity: map['quantity'],
      purchasePrice: (map['purchasePrice'] as num).toDouble(),
      salePrice: (map['salePrice'] as num).toDouble(),
      note: map['note'],
      wacAtSale: map['wacAtSale'] != null ? (map['wacAtSale'] as num).toDouble() : null,
      selectedImagePath: (selectedImage == null || selectedImage.isEmpty) ? null : selectedImage,
      purchasePriceUsd: map['purchasePriceUsd'] != null ? (map['purchasePriceUsd'] as num).toDouble() : null,
      purchasePriceIqd: map['purchasePriceIqd'] != null ? (map['purchasePriceIqd'] as num).toDouble() : null,
      salePriceUsd: map['salePriceUsd'] != null ? (map['salePriceUsd'] as num).toDouble() : null,
      salePriceIqd: map['salePriceIqd'] != null ? (map['salePriceIqd'] as num).toDouble() : null,
    );
  }
}
