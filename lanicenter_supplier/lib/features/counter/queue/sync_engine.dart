import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/features/counter/counter.dart';
import 'package:lanicenter_supplier/features/counter/queue/sale_outbox.dart';

/// Sends the seller's waiting sales and shelf counts.
/// The HTTP call is mocked until the counter endpoint exists.
class CounterSync {
  static Future<String?> flush(WidgetRef ref) async {
    final sellerId = ref.read(counterProvider.notifier).sellerId;
    final sales = await SaleOutbox.getPendingSales(sellerId);
    final movements = await SaleOutbox.getPendingMovements(sellerId);
    if (sales.isEmpty && movements.isEmpty) return 'empty';
    await Future<void>.delayed(const Duration(seconds: 2));
    await SaleOutbox.removeSyncedSales(sellerId, sales.map((sale) => sale.id));
    await SaleOutbox.removeSyncedMovements(
      sellerId,
      movements.map((movement) => movement.id),
    );
    await ref.read(counterProvider.notifier).reloadQueue();
    return null;
  }
}
