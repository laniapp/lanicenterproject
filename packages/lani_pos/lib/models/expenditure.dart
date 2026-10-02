class Expenditure {
  final String id;
  final DateTime date;
  final double amount;
  final String currency;
  final String vendor;
  final String? note;
  final bool isDeleted;

  Expenditure({
    required this.id,
    required this.date,
    required this.amount,
    this.currency = 'IQD',
    this.vendor = '',
    this.note,
    this.isDeleted = false,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'date': date.toIso8601String(),
    'amount': amount,
    'currency': currency,
    'vendor': vendor,
    'note': note,
    'isDeleted': isDeleted ? 1 : 0,
  };

  factory Expenditure.fromMap(Map<String, dynamic> m) => Expenditure(
    id: m['id'] as String,
    date: DateTime.parse(m['date'] as String),
    amount: (m['amount'] as num).toDouble(),
    currency: (m['currency'] as String?) ?? 'IQD',
    vendor: (m['vendor'] as String?) ?? '',
    note: m['note'] as String?,
    isDeleted: ((m['isDeleted'] ?? 0) as int) == 1,
  );
}
