import 'package:flutter_test/flutter_test.dart';
import 'package:lani_pos/helpers/accountant_books.dart';
import 'package:lani_pos/models/customer.dart';
import 'package:lani_pos/models/debt_transaction.dart';
import 'package:lani_pos/models/invoice.dart';
import 'package:lani_pos/models/invoice_item.dart';
import 'package:lani_pos/models/return_invoice.dart';
import 'package:lani_pos/models/sale_invoice.dart';

InvoiceItem _item({required double sale, required double wac, int qty = 1}) {
  return InvoiceItem(
    productId: 'p1',
    productName: 'Item',
    quantity: qty,
    purchasePrice: wac,
    salePrice: sale,
    wacAtSale: wac,
  );
}

void main() {
  test('gross profit uses stored cost and subtracts returns', () {
    final sales = [
      SaleInvoice(
        id: 's1',
        customerName: 'A',
        paymentMethod: 'cash',
        items: [_item(sale: 10000, wac: 6000, qty: 2)],
        totalAmount: 20000,
        discount: 0,
        amountPaid: 20000,
        changeDue: 0,
        date: DateTime(2026, 12, 1),
        userId: 'u1',
      ),
    ];
    final returns = [
      ReturnInvoice(
        id: 'r1',
        returnInvoiceNumber: 'RET-1',
        originalSaleInvoiceId: 's1',
        date: DateTime(2026, 12, 2),
        items: [_item(sale: 10000, wac: 6000)],
        userId: 'u1',
        reason: 'damaged',
      ),
    ];

    final snap = computeProfit(sales: sales, returns: returns);
    expect(snap.revenue, 20000);
    expect(snap.cost, 12000);
    expect(snap.returns, 10000);
    expect(snap.returnCost, 6000);
    expect(snap.grossProfit, 4000);
  });

  test('debt aging applies payments to the oldest debt first', () {
    final bucket = ageCustomerDebt(
      asOf: DateTime(2026, 12, 31),
      transactions: [
        DebtTransaction(
          id: '1',
          customerId: 'c1',
          description: 'Sale',
          amountIqd: 10000,
          amountUsd: 6,
          exchangeRate: 1500,
          type: TransactionType.debt,
          date: DateTime(2026, 9, 1),
        ),
        DebtTransaction(
          id: '2',
          customerId: 'c1',
          description: 'Sale',
          amountIqd: 8000,
          amountUsd: 5,
          exchangeRate: 1500,
          type: TransactionType.debt,
          date: DateTime(2026, 12, 20),
        ),
        DebtTransaction(
          id: '3',
          customerId: 'c1',
          description: 'Payment',
          amountIqd: 10000,
          amountUsd: 6,
          exchangeRate: 1500,
          type: TransactionType.payment,
          date: DateTime(2026, 12, 21),
        ),
      ],
    );

    expect(bucket.over90, 0);
    expect(bucket.current, 8000);
    expect(bucket.total, 8000);
  });

  test('supplier balance is purchases minus supplier returns', () {
    final rows = buildSupplierBalances(
      purchases: [
        Invoice(
          id: 'p1',
          invoiceNumber: 'P-1',
          supplierId: 'sup-1',
          supplierName: 'Store',
          date: DateTime(2026, 12, 1),
          items: [_item(sale: 0, wac: 5000, qty: 3)],
          userId: 'u1',
        ),
      ],
      returns: const [
        SupplierReturnCredit(supplierId: 'sup-1', supplierName: 'Store', amount: 5000),
      ],
    );

    expect(rows, hasLength(1));
    expect(rows.first.purchases, 15000);
    expect(rows.first.returns, 5000);
    expect(rows.first.balance, 10000);
  });

  test('aging list skips customers the shop owes', () {
    final rows = buildDebtAging(
      asOf: DateTime(2026, 12, 31),
      customers: [
        Customer(id: 'c1', name: 'A', phone: '1', address: '', totalDebt: 8000),
        Customer(id: 'c2', name: 'B', phone: '2', address: '', totalDebt: -1000),
      ],
      transactions: [
        DebtTransaction(
          id: '1',
          customerId: 'c1',
          description: 'Sale',
          amountIqd: 8000,
          amountUsd: 5,
          exchangeRate: 1500,
          type: TransactionType.debt,
          date: DateTime(2026, 12, 20),
        ),
      ],
    );
    expect(rows, hasLength(1));
    expect(rows.first.customer.id, 'c1');
  });
}
