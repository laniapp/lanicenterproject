import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/features/counter/counter.dart';
import 'package:lanicenter_supplier/features/counter/counter_role.dart';
import 'package:lanicenter_supplier/features/counter/order/online_order.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/widgets/seller_top_bar.dart';
import 'package:lani_design/lani_design.dart';
import 'package:url_launcher/url_launcher.dart';

class DriverScreen extends ConsumerWidget {
  const DriverScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final counter = ref.watch(counterProvider);
    final theme = Theme.of(context);
    final orders = counter.onlineOrders
        .where((order) => order.status == 'ready' || order.status == 'out')
        .toList();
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
            SellerTopBar(
              title: strings.tr('counter_driver'),
              showBack: true,
              showNotifications: false,
            ),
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
    if (!counter.ready) return const _DriverSkeleton();
    if (counter.role != CounterRole.driver && counter.role != CounterRole.owner) {
      return LaniEmptyBody(
        message: strings.tr('counter_driver_only'),
        icon: FLucideIcons.lock,
      );
    }
    if (orders.isEmpty) {
      return LaniEmptyBody(
        message: strings.tr('counter_driver_empty'),
        icon: FLucideIcons.truck,
      );
    }
    return ListView.separated(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 24),
      itemCount: orders.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) => _DriverCard(order: orders[index]),
    );
  }
}

class _DriverCard extends ConsumerWidget {
  const _DriverCard({required this.order});

  final OnlineOrder order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final paid = order.paid
        ? strings.tr('counter_paid')
        : strings.tr('counter_pay_on_delivery');
    return LaniPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '#${order.id}',
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 20,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 6),
          Text(order.customerName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          InkWell(
            onTap: () => launchUrl(Uri.parse('tel:${order.phone}')),
            child: Text(
              order.phone,
              style: const TextStyle(
                color: LaniPos.primary,
                fontWeight: FontWeight.w800,
                fontSize: 18,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(order.address),
          const SizedBox(height: 4),
          Text(paid, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          LaniPrimaryButton(
            label: strings.tr('counter_handed'),
            onPress: () => ref.read(counterProvider.notifier).handOver(order.id),
          ),
        ],
      ),
    );
  }
}

class _DriverSkeleton extends StatelessWidget {
  const _DriverSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 16),
      children: [
        for (var i = 0; i < 3; i++)
          Container(
            height: 180,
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
