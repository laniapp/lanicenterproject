// File: lib/providers/orders_providers.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/providers/core_providers.dart';

final ordersProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((
  ref,
) async {
  return ref.watch(cartServiceProvider).fetchOrders();
});

final orderDetailProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String>((ref, id) async {
  return ref.watch(cartServiceProvider).fetchOrder(id);
});
