import 'package:flutter/foundation.dart';
import '../helpers/database_helper.dart';
import '../models/inventory_models.dart';
import 'product_provider.dart';

class InventoryAnalyticsProvider with ChangeNotifier {
  final ProductProvider products;
  bool _disposed = false;

  InventoryAnalyticsProvider(this.products);

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void ping() {
    if (!_disposed) notifyListeners();
  }

  Future<Map<String, dynamic>> periodAccuracyReport(String countId) async {
    final db = await DatabaseHelper().database;
    final countRows = await db.query('stock_counts', where: 'id = ?', whereArgs: [countId], limit: 1);
    if (countRows.isEmpty) return {};
    final lines = await db.query('stock_count_lines', where: 'countId = ?', whereArgs: [countId]);
    var perfect = 0, shortage = 0, surplus = 0, unchecked = 0;
    var lossQty = 0, surplusQty = 0;
    var lossValue = 0.0, surplusValue = 0.0;
    final lossLines = <Map<String, dynamic>>[];
    final perfectLines = <Map<String, dynamic>>[];
    final surplusLines = <Map<String, dynamic>>[];
    final uncheckedLines = <Map<String, dynamic>>[];

    for (final l in lines) {
      final status = l['matchStatus'] as String? ?? 'unchecked';
      final productId = l['productId'] as String;
      final p = products.findById(productId);
      final row = {
        ...l,
        'productName': p?.name ?? productId,
        'barcode': p?.barcode ?? '',
        'categoryName': p?.categoryName ?? '',
      };
      switch (status) {
        case 'perfect':
          perfect++;
          perfectLines.add(row);
          break;
        case 'shortage':
          shortage++;
          lossQty += (l['variance'] as num).abs().toInt();
          lossValue += (l['varianceValue'] as num?)?.toDouble() ?? 0;
          lossLines.add(row);
          break;
        case 'surplus':
          surplus++;
          surplusQty += (l['variance'] as num).abs().toInt();
          surplusValue += (l['varianceValue'] as num?)?.toDouble() ?? 0;
          surplusLines.add(row);
          break;
        default:
          unchecked++;
          uncheckedLines.add(row);
      }
    }
    final counted = perfect + shortage + surplus;
    final accuracy = counted == 0 ? 0.0 : (perfect / counted * 100);

    return {
      'count': countRows.first,
      'perfect': perfect,
      'shortage': shortage,
      'surplus': surplus,
      'unchecked': unchecked,
      'accuracyPct': accuracy,
      'lossQty': lossQty,
      'surplusQty': surplusQty,
      'lossValue': lossValue,
      'surplusValue': surplusValue,
      'netValue': surplusValue - lossValue,
      'lossLines': lossLines,
      'perfectLines': perfectLines,
      'surplusLines': surplusLines,
      'uncheckedLines': uncheckedLines,
    };
  }

  Future<Map<String, dynamic>?> periodReportByKey(CountPeriodType type, String periodKey) async {
    final db = await DatabaseHelper().database;
    final rows = await db.query(
      'stock_counts',
      where: "periodType = ? AND periodKey = ? AND status = 'posted'",
      whereArgs: [type.name, periodKey],
      orderBy: 'postedAt DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return periodAccuracyReport(rows.first['id'] as String);
  }

  /// ABC by sellable inventory value (A = top ~80% cumulative value).
  Future<Map<String, String>> abcClassification() async {
    final items = products.items.where((p) => p.stock > 0).toList()
      ..sort((a, b) => (b.stock * b.currentWac).compareTo(a.stock * a.currentWac));
    final total = items.fold<double>(0, (s, p) => s + p.stock * p.currentWac);
    final map = <String, String>{};
    if (total <= 0) {
      for (final p in products.items) {
        map[p.id] = 'C';
      }
      return map;
    }
    var cum = 0.0;
    for (final p in items) {
      cum += p.stock * p.currentWac;
      final ratio = cum / total;
      map[p.id] = ratio <= 0.8 ? 'A' : (ratio <= 0.95 ? 'B' : 'C');
    }
    for (final p in products.items) {
      map.putIfAbsent(p.id, () => 'C');
    }
    return map;
  }

  Future<List<Map<String, dynamic>>> deadStock({int days = 90}) async {
    final db = await DatabaseHelper().database;
    final cutoff = DateTime.now().subtract(Duration(days: days)).toIso8601String();
    final rows = await db.rawQuery('''
      SELECT p.id, p.name, p.barcode, p.stock, p.currentWac, p.categoryName,
             MAX(s.date) AS lastSale
      FROM products p
      LEFT JOIN sale_invoice_items si ON si.productId = p.id
      LEFT JOIN sale_invoices s ON s.id = si.invoiceId
      WHERE p.stock > 0
      GROUP BY p.id
      HAVING lastSale IS NULL OR lastSale < ?
      ORDER BY p.stock * p.currentWac DESC
    ''', [cutoff]);
    return rows;
  }

  Future<List<Map<String, dynamic>>> reorderSuggestions({int leadDays = 14}) async {
    final db = await DatabaseHelper().database;
    final since = DateTime.now().subtract(const Duration(days: 30)).toIso8601String();
    final sales = await db.rawQuery('''
      SELECT si.productId, COALESCE(SUM(si.quantity),0) AS qty
      FROM sale_invoice_items si
      INNER JOIN sale_invoices s ON s.id = si.invoiceId
      WHERE s.date >= ?
      GROUP BY si.productId
    ''', [since]);
    final salesMap = <String, int>{
      for (final r in sales) r['productId'] as String: (r['qty'] as num).toInt(),
    };

    final result = <Map<String, dynamic>>[];
    for (final p in products.items) {
      final point = p.effectiveReorderPoint;
      if (p.stock > point) continue;
      final sold30 = salesMap[p.id] ?? 0;
      final avgDaily = sold30 / 30.0;
      final suggested = p.reorderQty ??
          ((avgDaily * leadDays) - p.stock).ceil().clamp(0, 999999);
      final daysCover = avgDaily <= 0 ? null : p.stock / avgDaily;
      result.add({
        'product': p,
        'available': p.stock,
        'reorderPoint': point,
        'avgDailySales': avgDaily,
        'suggestedQty': suggested < 1 ? 1 : suggested,
        'daysOfCover': daysCover,
      });
    }
    result.sort((a, b) => (a['available'] as int).compareTo(b['available'] as int));
    return result;
  }

  Future<Map<String, dynamic>> shrinkageForMonth(int year, int month) async {
    final db = await DatabaseHelper().database;
    final start = DateTime(year, month, 1).toIso8601String();
    final end = DateTime(year, month + 1, 1).toIso8601String();
    final key = '$year-${month.toString().padLeft(2, '0')}';

    final countLoss = await db.rawQuery('''
      SELECT COALESCE(SUM(l.varianceValue),0) AS v, COALESCE(SUM(ABS(l.variance)),0) AS q
      FROM stock_count_lines l
      INNER JOIN stock_counts c ON c.id = l.countId
      WHERE c.status = 'posted' AND c.periodKey = ? AND l.matchStatus = 'shortage'
    ''', [key]);

    final adjLoss = await db.rawQuery('''
      SELECT COALESCE(SUM(ABS(al.qtyChange) * p.currentWac),0) AS v
      FROM stock_adjustment_lines al
      INNER JOIN stock_adjustments a ON a.id = al.adjustmentId
      INNER JOIN products p ON p.id = al.productId
      WHERE a.status = 'posted' AND a.postedAt >= ? AND a.postedAt < ?
        AND a.reason IN ('damage','loss') AND al.qtyChange < 0
    ''', [start, end]);

    final sales = await db.rawQuery('''
      SELECT COALESCE(SUM(totalAmount - discount),0) AS v
      FROM sale_invoices WHERE date >= ? AND date < ?
    ''', [start, end]);

    final lossValue = ((countLoss.first['v'] as num?)?.toDouble() ?? 0) +
        ((adjLoss.first['v'] as num?)?.toDouble() ?? 0);
    final salesValue = (sales.first['v'] as num?)?.toDouble() ?? 0;
    return {
      'lossValue': lossValue,
      'lossQty': (countLoss.first['q'] as num?)?.toInt() ?? 0,
      'salesValue': salesValue,
      'shrinkagePct': salesValue <= 0 ? 0.0 : (lossValue / salesValue * 100),
    };
  }

  Future<List<Map<String, dynamic>>> counterPerformance() async {
    final db = await DatabaseHelper().database;
    return db.rawQuery('''
      SELECT countedBy AS userId,
             COUNT(*) AS linesCounted,
             SUM(CASE WHEN matchStatus = 'perfect' THEN 1 ELSE 0 END) AS perfect,
             SUM(CASE WHEN matchStatus = 'shortage' THEN 1 ELSE 0 END) AS shortages
      FROM stock_count_lines
      WHERE countedBy IS NOT NULL AND countedBy != ''
      GROUP BY countedBy
      ORDER BY linesCounted DESC
    ''');
  }

  Future<double> inventoryValuation({bool includeQuarantine = false}) async {
    final db = await DatabaseHelper().database;
    final rows = await db.rawQuery('''
      SELECT COALESCE(SUM(b.qty * p.currentWac),0) AS t
      FROM stock_balances b
      INNER JOIN products p ON p.id = b.productId
      INNER JOIN locations l ON l.id = b.locationId
      WHERE ${includeQuarantine ? '1=1' : 'l.isSellable = 1'}
    ''');
    return (rows.first['t'] as num?)?.toDouble() ?? 0;
  }
}
