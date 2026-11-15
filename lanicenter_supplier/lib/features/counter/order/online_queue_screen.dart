import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/features/counter/counter.dart';
import 'package:lanicenter_supplier/features/counter/counter_role.dart';
import 'package:lanicenter_supplier/features/counter/order/online_order.dart';
import 'package:lanicenter_supplier/features/counter/queue/sync_engine.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/widgets/seller_top_bar.dart';
import 'package:lani_design/lani_design.dart';

class OnlineQueueScreen extends ConsumerStatefulWidget {
  const OnlineQueueScreen({super.key});

  @override
  ConsumerState<OnlineQueueScreen> createState() => _OnlineQueueScreenState();
}

class _OnlineQueueScreenState extends ConsumerState<OnlineQueueScreen> {
  var _syncing = false;
  var _syncError = false;

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final counter = ref.watch(counterProvider);
    final theme = Theme.of(context);
    final orders = counter.onlineOrders.where((order) => order.status != 'handed').toList();
    return Theme(
      data: theme.copyWith(
        colorScheme: theme.colorScheme.copyWith(
          primary: LaniPos.primary,
          onPrimary: LaniPos.onPrimary,
        ),
      ),
      child: Scaffold(
        backgroundColor: LaniOcean.canvas,
        body: Column(
          children: [
            SellerTopBar(title: strings.tr('counter_online'), showBack: true),
            Expanded(child: _body(strings, counter, orders)),
          ],
        ),
      ),
    );
  }

  Widget _body(
    AsyncValue<AppStrings> strings,
    CounterState counter,
    List<OnlineOrder> orders,
  ) {
    if (!counter.ready) return const _QueueSkeleton();
    if (!counterCanSell(counter.role)) {
      return LaniEmptyBody(
        message: strings.tr('counter_not_role'),
        icon: FLucideIcons.lock,
      );
    }
    if (_syncError) {
      return LaniErrorBody(
        message: strings.tr('counter_sync_failed'),
        retryLabel: strings.tr('retry'),
        onRetry: _sync,
      );
    }
    if (orders.isEmpty) {
      return LaniEmptyBody(
        message: strings.tr('counter_online_empty'),
        icon: FLucideIcons.inbox,
        actionLabel: strings.tr('counter_sync'),
        onAction: _syncing ? null : _sync,
      );
    }
    return Column(
      children: [
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 12),
            itemCount: orders.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) => _OrderCard(order: orders[index]),
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 16),
          child: LaniPrimaryButton(
            label: strings.tr('counter_sync'),
            onPress: _syncing ? null : _sync,
          ),
        ),
      ],
    );
  }

  Future<void> _sync() async {
    setState(() {
      _syncing = true;
      _syncError = false;
    });
    try {
      await CounterSync.flush(ref);
      if (!mounted) return;
      setState(() => _syncing = false);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _syncing = false;
        _syncError = true;
      });
    }
  }
}

class _OrderCard extends ConsumerWidget {
  const _OrderCard({required this.order});

  final OnlineOrder order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final next = switch (order.status) {
      'new' => strings.tr('counter_status_packing'),
      'packing' => strings.tr('counter_status_ready'),
      _ => '',
    };
    return LaniPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '#${order.id}  ${order.customerName}',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
          ),
          const SizedBox(height: 4),
          Text(_statusLabel(strings, order.status)),
          const SizedBox(height: 4),
          for (final line in order.lines)
            Text('${line.qty}  ${line.name}', maxLines: 1, overflow: TextOverflow.ellipsis),
          if (next.isNotEmpty) ...[
            const SizedBox(height: 12),
            LaniPrimaryButton(
              label: next,
              onPress: () => ref.read(counterProvider.notifier).advanceOnline(order.id),
            ),
          ],
        ],
      ),
    );
  }

  String _statusLabel(AsyncValue<AppStrings> strings, String status) {
    return switch (status) {
      'new' => strings.tr('counter_status_new'),
      'packing' => strings.tr('counter_status_packing'),
      'ready' => strings.tr('counter_status_ready'),
      'out' => strings.tr('counter_status_out'),
      _ => status,
    };
  }
}

class _QueueSkeleton extends StatelessWidget {
  const _QueueSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 16),
      children: [
        for (var i = 0; i < 4; i++)
          Container(
            height: 96,
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: LaniOcean.surface,
              borderRadius: BorderRadius.circular(20),
              boxShadow: LaniSurfaces.elevationSoft,
            ),
          ),
      ],
    );
  }
}
