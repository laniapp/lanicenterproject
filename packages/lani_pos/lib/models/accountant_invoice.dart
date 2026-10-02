import 'package:lani_pos/models/invoice.dart';

/// A unified view model for displaying different invoice types in the accountant panel.
class AccountantInvoice {
  final String id;
  final String type; // 'Purchase', 'Sale', 'Return'
  final DateTime date;
  final double totalAmount;
  final String customerName;
  final InvoiceStatus status;
  final String userId;
  final dynamic originalInvoice; // To hold the original typed invoice object

  AccountantInvoice({
    required this.id,
    required this.type,
    required this.date,
    required this.totalAmount,
    required this.customerName,
    required this.status,
    required this.userId,
    required this.originalInvoice,
  });
}