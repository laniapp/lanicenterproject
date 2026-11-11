class DaySession {
  const DaySession({
    required this.id,
    required this.openedAt,
    required this.cashOpenIqd,
    required this.personName,
    this.note = '',
    this.closedAt,
    this.cashCloseIqd,
    this.reason = '',
  });

  final String id;
  final DateTime openedAt;
  final int cashOpenIqd;
  final String personName;
  final String note;
  final DateTime? closedAt;
  final int? cashCloseIqd;
  final String reason;

  bool get isOpen => closedAt == null;

  DaySession close({required int cashCloseIqd, required String reason}) {
    return DaySession(
      id: id,
      openedAt: openedAt,
      cashOpenIqd: cashOpenIqd,
      personName: personName,
      note: note,
      closedAt: DateTime.now(),
      cashCloseIqd: cashCloseIqd,
      reason: reason,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'openedAt': openedAt.toIso8601String(),
        'cashOpenIqd': cashOpenIqd,
        'personName': personName,
        'note': note,
        'closedAt': closedAt?.toIso8601String(),
        'cashCloseIqd': cashCloseIqd,
        'reason': reason,
      };

  factory DaySession.fromJson(Map<String, dynamic> json) {
    final closed = json['closedAt'];
    return DaySession(
      id: '${json['id'] ?? ''}',
      openedAt: DateTime.tryParse('${json['openedAt']}') ?? DateTime.now(),
      cashOpenIqd: _int(json['cashOpenIqd']),
      personName: '${json['personName'] ?? ''}',
      note: '${json['note'] ?? ''}',
      closedAt: closed == null ? null : DateTime.tryParse('$closed'),
      cashCloseIqd: json['cashCloseIqd'] == null ? null : _int(json['cashCloseIqd']),
      reason: '${json['reason'] ?? ''}',
    );
  }
}

int _int(Object? raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.round();
  return int.tryParse('$raw') ?? 0;
}
