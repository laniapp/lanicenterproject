import 'package:flutter_test/flutter_test.dart';
import 'package:lani_pos/helpers/debt_statement.dart';
import 'package:lani_pos/models/customer.dart';
import 'package:lani_pos/models/debt_transaction.dart';

DebtTransaction _tx({
  required String id,
  required TransactionType type,
  required double amount,
  required DateTime date,
}) {
  return DebtTransaction(
    id: id,
    customerId: 'c1',
    description: type == TransactionType.debt ? 'Sale' : 'Payment',
    amountIqd: amount,
    amountUsd: amount / 1500,
    exchangeRate: 1500,
    type: type,
    date: date,
  );
}

void main() {
  test('statement running balance ends at the stored customer balance', () {
    final statement = buildDebtStatement(
      currentBalance: -50000,
      transactions: [
        _tx(id: '2', type: TransactionType.payment, amount: 100000, date: DateTime(2026, 12, 2)),
        _tx(id: '1', type: TransactionType.debt, amount: 50000, date: DateTime(2026, 12, 1)),
      ],
    );

    expect(statement.opening, 0);
    expect(statement.lines, hasLength(2));
    expect(statement.lines.first.balance, 50000);
    expect(statement.lines.last.paymentOut, 100000);
    expect(statement.closing, -50000);
  });

  test('company position keeps receivables and shop credit apart', () {
    final position = buildCompanyDebtPosition([
      Customer(id: 'a', name: 'A', phone: '1', address: '', totalDebt: 80000),
      Customer(id: 'b', name: 'B', phone: '2', address: '', totalDebt: -20000),
      Customer(id: 'c', name: 'C', phone: '3', address: '', totalDebt: 0),
    ]);

    expect(position.customersOwe, 80000);
    expect(position.shopOwes, 20000);
    expect(position.net, 60000);
    expect(position.debtorCount, 1);
    expect(position.creditorCount, 1);
  });
}
