import './invoice_item.dart';

enum InvoiceStatus {
  normal,
  flagged,
  verified,
}

String invoiceStatusToString(InvoiceStatus status) {
  return status.toString().split('.').last;
}

InvoiceStatus invoiceStatusFromString(String status) {
  return InvoiceStatus.values.firstWhere(
    (e) => e.toString().split('.').last == status,
    orElse: () => InvoiceStatus.normal,
  );
}

class Invoice {
  final String id;
  final String invoiceNumber;
  final String supplierId;
  final String supplierName;
  final DateTime date;
  final List<InvoiceItem> items;
  final String userId;
  final InvoiceStatus status;
  final String accountantNotes;

  double get totalAmount => items.fold(0.0, (sum, item) => sum + (item.purchasePrice * item.quantity));
  double get totalAmountUsd => items.fold(0.0, (sum, item) => sum + (item.purchasePriceUsd * item.quantity));

  Invoice({
    required this.id,
    required this.invoiceNumber,
    required this.supplierId,
    required this.supplierName,
    required this.date,
    required this.items,
    required this.userId,
    this.status = InvoiceStatus.normal,
    this.accountantNotes = '',
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'invoiceNumber': invoiceNumber,
      'supplierId': supplierId,
      'supplierName': supplierName,
      'date': date.toIso8601String(),
      'userId': userId,
      'status': invoiceStatusToString(status),
      'accountantNotes': accountantNotes,
    };
  }

  factory Invoice.fromMap(Map<String, dynamic> map, List<InvoiceItem> items) {
    return Invoice(
      id: map['id'],
      invoiceNumber: map['invoiceNumber'],
      supplierId: map['supplierId'] ?? '',
      supplierName: map['supplierName'] ?? '',
      date: DateTime.parse(map['date']),
      items: items,
      userId: map['userId'] ?? '',
      status: map['status'] != null ? invoiceStatusFromString(map['status']) : InvoiceStatus.normal,
      accountantNotes: map['accountantNotes'] ?? '',
    );
  }
}