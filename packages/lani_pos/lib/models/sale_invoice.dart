import '../models/invoice_item.dart';
import './invoice.dart'; // For InvoiceStatus

class SaleInvoice {
  final String id;
  final String? customerId;
  final String customerName;
  final String paymentMethod;
  final List<InvoiceItem> items;
  final double totalAmount;
  final double totalAmountUsd;
  final double discount; // <-- ADDED
  final double discountUsd;
  final double amountPaid;
  final double amountPaidUsd;
  final double changeDue;
  final double changeDueUsd;
  final DateTime date;
  final String userId;
  final InvoiceStatus status;
  final String accountantNotes;

  SaleInvoice({
    required this.id,
    this.customerId,
    required this.customerName,
    required this.paymentMethod,
    required this.items,
    required this.totalAmount,
    this.totalAmountUsd = 0.0,
    this.discount = 0.0, // <-- ADDED
    this.discountUsd = 0.0,
    required this.amountPaid,
    this.amountPaidUsd = 0.0,
    required this.changeDue,
    this.changeDueUsd = 0.0,
    required this.date,
    required this.userId,
    this.status = InvoiceStatus.normal,
    this.accountantNotes = '',
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'customerId': customerId,
      'customerName': customerName,
      'paymentMethod': paymentMethod,
      'totalAmount': totalAmount,
      'totalAmountUsd': totalAmountUsd,
      'discount': discount, // <-- ADDED
      'discountUsd': discountUsd,
      'amountPaid': amountPaid,
      'amountPaidUsd': amountPaidUsd,
      'changeDue': changeDue,
      'changeDueUsd': changeDueUsd,
      'date': date.toIso8601String(),
      'userId': userId,
      'status': invoiceStatusToString(status),
      'accountantNotes': accountantNotes,
    };
  }

  factory SaleInvoice.fromMap(Map<String, dynamic> map, List<InvoiceItem> items) {
    // Exchange rate for migration (you can update this value)
    const double exchangeRate = 1403.50; // 1 USD = 1403.50 IQD
    
    double totalAmountIqd = (map['totalAmount'] as num).toDouble();
    double discountIqd = (map['discount'] as num?)?.toDouble() ?? 0.0;
    double amountPaidIqd = (map['amountPaid'] as num).toDouble();
    double changeDueIqd = (map['changeDue'] as num).toDouble();
    
    return SaleInvoice(
      id: map['id'],
      customerId: map['customerId'],
      customerName: map['customerName'] ?? 'N/A',
      paymentMethod: map['paymentMethod'] ?? 'cash',
      items: items,
      totalAmount: totalAmountIqd,
      totalAmountUsd: (map['totalAmountUsd'] as num?)?.toDouble() ?? (totalAmountIqd / exchangeRate),
      discount: discountIqd,
      discountUsd: (map['discountUsd'] as num?)?.toDouble() ?? (discountIqd / exchangeRate),
      amountPaid: amountPaidIqd,
      amountPaidUsd: (map['amountPaidUsd'] as num?)?.toDouble() ?? (amountPaidIqd / exchangeRate),
      changeDue: changeDueIqd,
      changeDueUsd: (map['changeDueUsd'] as num?)?.toDouble() ?? (changeDueIqd / exchangeRate),
      date: 
      DateTime.parse(map['date']),
      userId: map['userId'] ?? '',
      status: map['status'] != null ? invoiceStatusFromString(map['status']) : InvoiceStatus.normal,
      accountantNotes: map['accountantNotes'] ?? '',
    );
  }
}