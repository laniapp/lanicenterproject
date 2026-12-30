enum TransactionType { debt, payment, returnCredit }

class DebtTransaction {
  final String id;
  final String customerId;
  final String description;
  final double amountIqd;
  final double amountUsd;
  final double exchangeRate;
  final TransactionType type;
  final DateTime date;

  DebtTransaction({
    required this.id,
    required this.customerId,
    required this.description,
    required this.amountIqd,
    required this.amountUsd,
    required this.exchangeRate,
    required this.type,
    required this.date,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'customerId': customerId,
      'description': description,
      'amountIqd': amountIqd,
      'amountUsd': amountUsd,
      'exchangeRate': exchangeRate,
      'type': type.toString(),
      'date': date.toIso8601String(),
    };
  }

  factory DebtTransaction.fromMap(Map<String, dynamic> map) {
    // For backward compatibility with old data
    double? amountIqd = map['amountIqd'] != null ? (map['amountIqd'] as num).toDouble() : null;
    double? amountUsd = map['amountUsd'] != null ? (map['amountUsd'] as num).toDouble() : null;
    double? exchangeRate = map['exchangeRate'] != null ? (map['exchangeRate'] as num).toDouble() : null;
    // If old data, fallback to 'amount' and assume current rate
    amountIqd ??= (map['amount'] as num?)?.toDouble();
    if (amountUsd == null && amountIqd != null && exchangeRate != null) {
      amountUsd = amountIqd / exchangeRate;
    }
    exchangeRate ??= 1.0; // fallback, should be set in migration

    final rawType = map['type']?.toString() ?? '';
    final normalizedType = rawType.contains('.') ? rawType.split('.').last : rawType;
    final parsedType = TransactionType.values.firstWhere(
      (e) => e.name == normalizedType,
      orElse: () => TransactionType.debt,
    );

    return DebtTransaction(
      id: map['id'],
      customerId: map['customerId'],
      description: map['description'],
      amountIqd: amountIqd ?? 0.0,
      amountUsd: amountUsd ?? 0.0,
      exchangeRate: exchangeRate,
      type: parsedType,
      date: DateTime.parse(map['date']),
    );
  }
}