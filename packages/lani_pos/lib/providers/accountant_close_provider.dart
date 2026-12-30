import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/app_localizations.dart';
import '../helpers/database_helper.dart';

bool guardOpenPeriod(BuildContext context, DateTime date) {
  final locked = Provider.of<AccountantCloseProvider>(context, listen: false).isPeriodLocked(date);
  if (!locked) return true;
  final loc = AppLocalizations.of(context);
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(loc?.translate('period_locked_hint') ?? 'Records in this month cannot be changed.')),
  );
  return false;
}

class DayCloseRecord {
  final String day;
  final double expectedCash;
  final double countedCash;
  final double difference;
  final String closedBy;
  final DateTime closedAt;
  final String? note;

  const DayCloseRecord({
    required this.day,
    required this.expectedCash,
    required this.countedCash,
    required this.difference,
    required this.closedBy,
    required this.closedAt,
    this.note,
  });
}

class AccountantCloseProvider with ChangeNotifier {
  final DatabaseHelper _db = DatabaseHelper();
  final Map<String, DayCloseRecord> _closes = {};
  final Set<String> _lockedPeriods = {};

  List<DayCloseRecord> get closes => _closes.values.toList()
    ..sort((a, b) => b.day.compareTo(a.day));

  static String dayKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  static String periodKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}';

  DayCloseRecord? closeFor(DateTime date) => _closes[dayKey(date)];

  bool isDayClosed(DateTime date) => _closes.containsKey(dayKey(date));

  bool isPeriodLocked(DateTime date) => _lockedPeriods.contains(periodKey(date));

  Future<void> load() async {
    final db = await _db.database;
    await _db.ensureAccountantCloseTables(db);
    final closeRows = await db.query('day_closes', orderBy: 'day DESC');
    _closes
      ..clear()
      ..addEntries(closeRows.map((row) {
        final record = DayCloseRecord(
          day: row['day'] as String,
          expectedCash: ((row['expectedCash'] ?? 0) as num).toDouble(),
          countedCash: ((row['countedCash'] ?? 0) as num).toDouble(),
          difference: ((row['difference'] ?? 0) as num).toDouble(),
          closedBy: (row['closedBy'] as String?) ?? '',
          closedAt: DateTime.parse(row['closedAt'] as String),
          note: row['note'] as String?,
        );
        return MapEntry(record.day, record);
      }));
    final lockRows = await db.query('period_locks');
    _lockedPeriods
      ..clear()
      ..addAll(lockRows.map((row) => row['period'] as String));
    notifyListeners();
  }

  Future<void> closeDay({
    required DateTime day,
    required double expectedCash,
    required double countedCash,
    required String closedBy,
    String? note,
  }) async {
    final db = await _db.database;
    await _db.ensureAccountantCloseTables(db);
    final record = DayCloseRecord(
      day: dayKey(day),
      expectedCash: expectedCash,
      countedCash: countedCash,
      difference: countedCash - expectedCash,
      closedBy: closedBy,
      closedAt: DateTime.now(),
      note: note,
    );
    await db.insert(
      'day_closes',
      {
        'day': record.day,
        'expectedCash': record.expectedCash,
        'countedCash': record.countedCash,
        'difference': record.difference,
        'closedBy': record.closedBy,
        'closedAt': record.closedAt.toIso8601String(),
        'note': record.note,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    _closes[record.day] = record;
    notifyListeners();
  }

  Future<void> lockPeriod(DateTime month, String lockedBy) async {
    final db = await _db.database;
    await _db.ensureAccountantCloseTables(db);
    final period = periodKey(month);
    await db.insert(
      'period_locks',
      {
        'period': period,
        'lockedBy': lockedBy,
        'lockedAt': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    _lockedPeriods.add(period);
    notifyListeners();
  }

  Future<void> unlockPeriod(DateTime month) async {
    final db = await _db.database;
    final period = periodKey(month);
    await db.delete('period_locks', where: 'period = ?', whereArgs: [period]);
    _lockedPeriods.remove(period);
    notifyListeners();
  }
}
