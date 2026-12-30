import '../models/customer.dart';
import '../models/debt_transaction.dart';

class DebtStatementLine {
  final DateTime date;
  final String description;
  final double debtIn;
  final double paymentOut;
  final double balance;

  const DebtStatementLine({
    required this.date,
    required this.description,
    required this.debtIn,
    required this.paymentOut,
    required this.balance,
  });
}

class DebtStatement {
  final double opening;
  final double closing;
  final List<DebtStatementLine> lines;

  const DebtStatement({
    required this.opening,
    required this.closing,
    required this.lines,
  });
}

class CompanyDebtPosition {
  final double customersOwe;
  final double shopOwes;
  final double net;
  final int debtorCount;
  final int creditorCount;

  const CompanyDebtPosition({
    required this.customersOwe,
    required this.shopOwes,
    required this.net,
    required this.debtorCount,
    required this.creditorCount,
  });
}

/// Builds a passbook-style statement. Opening is chosen so
/// opening + debts − payments equals the stored customer balance.
DebtStatement buildDebtStatement({
  required double currentBalance,
  required List<DebtTransaction> transactions,
}) {
  final chrono = [...transactions]..sort((a, b) => a.date.compareTo(b.date));
  var delta = 0.0;
  for (final tx in chrono) {
    if (tx.type == TransactionType.debt) {
      delta += tx.amountIqd;
    } else {
      delta -= tx.amountIqd.abs();
    }
  }
  final opening = currentBalance - delta;
  var running = opening;
  final lines = <DebtStatementLine>[];
  for (final tx in chrono) {
    final debtIn = tx.type == TransactionType.debt ? tx.amountIqd : 0.0;
    final paymentOut = tx.type == TransactionType.payment ? tx.amountIqd.abs() : 0.0;
    running += debtIn - paymentOut;
    lines.add(
      DebtStatementLine(
        date: tx.date,
        description: tx.description,
        debtIn: debtIn,
        paymentOut: paymentOut,
        balance: running,
      ),
    );
  }
  return DebtStatement(opening: opening, closing: running, lines: lines);
}

CompanyDebtPosition buildCompanyDebtPosition(List<Customer> customers) {
  var customersOwe = 0.0;
  var shopOwes = 0.0;
  var debtorCount = 0;
  var creditorCount = 0;
  for (final customer in customers) {
    if (customer.totalDebt > 0) {
      customersOwe += customer.totalDebt;
      debtorCount += 1;
    } else if (customer.totalDebt < 0) {
      shopOwes += customer.totalDebt.abs();
      creditorCount += 1;
    }
  }
  return CompanyDebtPosition(
    customersOwe: customersOwe,
    shopOwes: shopOwes,
    net: customersOwe - shopOwes,
    debtorCount: debtorCount,
    creditorCount: creditorCount,
  );
}
