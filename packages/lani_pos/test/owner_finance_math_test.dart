import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lani_pos/helpers/owner_finance_math.dart';
import 'package:lani_pos/models/customer.dart';
import 'package:lani_pos/models/debt_transaction.dart';
import 'package:lani_pos/models/expenditure.dart';
import 'package:lani_pos/models/invoice_item.dart';
import 'package:lani_pos/models/return_invoice.dart';
import 'package:lani_pos/models/sale_invoice.dart';
import 'package:lani_pos/providers/bank_provider.dart';

SaleInvoice _sale({
  required String id,
  required String method,
  required double total,
  double discount = 0,
  required DateTime date,
}) {
  return SaleInvoice(
    id: id,
    customerName: 'Walk-in',
    paymentMethod: method,
    items: const [],
    totalAmount: total,
    discount: discount,
    amountPaid: total - discount,
    changeDue: 0,
    date: date,
    userId: 'u1',
  );
}

ReturnInvoice _return({
  required String saleId,
  required double amount,
  required DateTime date,
}) {
  return ReturnInvoice(
    id: 'r-$saleId',
    returnInvoiceNumber: 'RET-1',
    originalSaleInvoiceId: saleId,
    date: date,
    items: [
      InvoiceItem(
        productId: 'p1',
        productName: 'Item',
        quantity: 1,
        purchasePrice: 0,
        salePrice: amount,
      ),
    ],
    userId: 'u1',
    reason: 'damaged',
  );
}

void main() {
  final day = DateTime(2026, 12, 15, 10);

  test('bank balance stays the account total and is not mixed with sales', () {
    final snap = computeOwnerFinance(
      sales: [
        _sale(id: 's1', method: 'cash', total: 100000, date: day),
      ],
      returns: const [],
      debtTransactions: const [],
      customers: const [],
      expenditures: const [],
      bankTransactions: const [],
      bankBalance: 25000,
    );

    expect(snap.bankBalance, 25000);
    expect(snap.cashSales, 100000);
    expect(snap.netSales, 100000);
    expect(snap.cashInHand, 100000);
    expect(snap.available, 125000);
    expect(snap.bankBalance, isNot(125000));
  });

  test('till deposit moves cash in hand into the bank without changing available', () {
    final snap = computeOwnerFinance(
      sales: [
        _sale(id: 's1', method: 'cash', total: 100000, date: day),
      ],
      returns: const [],
      debtTransactions: const [],
      customers: const [],
      expenditures: const [],
      bankTransactions: [
        BankTransaction(id: 'd1', accountId: 'a1', date: day, amount: 40000, type: 'deposit'),
      ],
      bankBalance: 40000,
    );

    expect(snap.tillDeposits, 40000);
    expect(snap.cashInHand, 60000);
    expect(snap.bankBalance, 40000);
    expect(snap.available, 100000);
  });

  test('card, mobile, debt, returns, and collections stay in their own totals', () {
    final snap = computeOwnerFinance(
      sales: [
        _sale(id: 'cash', method: 'cash', total: 50000, discount: 5000, date: day),
        _sale(id: 'card', method: 'card', total: 20000, date: day),
        _sale(id: 'mobile', method: 'mobile', total: 10000, date: day),
        _sale(id: 'debt', method: 'debt', total: 30000, date: day),
      ],
      returns: [
        _return(saleId: 'cash', amount: 4000, date: day),
        _return(saleId: 'debt', amount: 2000, date: day),
      ],
      debtTransactions: [
        DebtTransaction(
          id: 'd1',
          customerId: 'c1',
          description: 'Sale',
          amountIqd: 30000,
          amountUsd: 20,
          exchangeRate: 1500,
          type: TransactionType.debt,
          date: day,
        ),
        DebtTransaction(
          id: 'p1',
          customerId: 'c1',
          description: 'Payment',
          amountIqd: 8000,
          amountUsd: 5,
          exchangeRate: 1500,
          type: TransactionType.payment,
          date: day,
        ),
      ],
      customers: [
        Customer(id: 'c1', name: 'A', phone: '1', address: '', totalDebt: 22000),
        Customer(id: 'c2', name: 'B', phone: '2', address: '', totalDebt: -3000),
      ],
      expenditures: [
        Expenditure(id: 'e1', date: day, amount: 1500, vendor: 'Shop'),
      ],
      bankTransactions: [
        BankTransaction(id: 'b1', accountId: 'a1', date: day, amount: 7000, type: 'receive'),
        BankTransaction(id: 'b2', accountId: 'a1', date: day, amount: 2000, type: 'send'),
      ],
      bankBalance: 5000,
    );

    expect(snap.cashSales, 45000);
    expect(snap.cardSales, 20000);
    expect(snap.mobileSales, 10000);
    expect(snap.debtSales, 30000);
    expect(snap.totalReturns, 6000);
    expect(snap.cashReturns, 4000);
    expect(snap.netSales, 99000);
    expect(snap.debtCollections, 8000);
    expect(snap.customersOwe, 22000);
    expect(snap.shopOwesCustomers, 3000);
    expect(snap.expenditures, 1500);
    expect(snap.receivedFromOwner, 7000);
    expect(snap.sentToOwner, 2000);
    expect(snap.cashInHand, 47500);
    expect(snap.bankBalance, 5000);
    expect(snap.available, 52500);
  });

  test('date range includes the first and last calendar day', () {
    final snap = computeOwnerFinance(
      sales: [
        _sale(id: 'before', method: 'cash', total: 1000, date: DateTime(2026, 12, 9, 23, 59)),
        _sale(id: 'start', method: 'cash', total: 2000, date: DateTime(2026, 12, 10)),
        _sale(id: 'end', method: 'cash', total: 3000, date: DateTime(2026, 12, 12, 23, 50)),
        _sale(id: 'after', method: 'cash', total: 4000, date: DateTime(2026, 12, 13)),
      ],
      returns: const [],
      debtTransactions: const [],
      customers: const [],
      expenditures: [
        Expenditure(id: 'e-end', date: DateTime(2026, 12, 12, 18), amount: 500, vendor: 'Shop'),
      ],
      bankTransactions: const [],
      bankBalance: 9000,
      range: DateTimeRange(start: DateTime(2026, 12, 10), end: DateTime(2026, 12, 12)),
    );

    expect(snap.cashSales, 5000);
    expect(snap.expenditures, 500);
    expect(snap.cashInHand, 4500);
    expect(snap.bankBalance, 9000);
  });
}
