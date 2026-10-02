import './invoice_item.dart';
import './invoice.dart'; // For InvoiceStatus

class ReturnInvoice {
  final String id;
  final String returnInvoiceNumber;
  final String originalSaleInvoiceId;
  final DateTime date;
  final List<InvoiceItem> items;
  final String userId;
  final String reason;
  final InvoiceStatus status;
  final String accountantNotes;

  double get totalAmount => items.fold(0.0, (sum, item) => sum + (item.salePrice * item.quantity));
  double get totalAmountUsd => items.fold(0.0, (sum, item) => sum + (item.salePriceUsd * item.quantity));

  ReturnInvoice({
    required this.id,
    required this.returnInvoiceNumber,
    required this.originalSaleInvoiceId,
    required this.date,
    required this.items,
    required this.userId,
    required this.reason,
    this.status = InvoiceStatus.normal,
    this.accountantNotes = '',
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'returnInvoiceNumber': returnInvoiceNumber,
      'originalSaleInvoiceId': originalSaleInvoiceId,
      'date': date.toIso8601String(),
      'userId': userId,
      'reason': reason,
      'status': invoiceStatusToString(status),
      'accountantNotes': accountantNotes,
    };
  }

  factory ReturnInvoice.fromMap(Map<String, dynamic> map, List<InvoiceItem> items) {
    return ReturnInvoice(
      id: map['id'],
      returnInvoiceNumber: map['returnInvoiceNumber'],
      originalSaleInvoiceId: map['originalSaleInvoiceId'],
      date: DateTime.parse(map['date']),
      items: items,
      userId: map['userId'] ?? '',
      reason: map['reason'] ?? '',
      status: map['status'] != null ? invoiceStatusFromString(map['status']) : InvoiceStatus.normal,
      accountantNotes: map['accountantNotes'] ?? '',
    );
  }
}