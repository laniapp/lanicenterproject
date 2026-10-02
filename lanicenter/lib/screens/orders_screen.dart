// File: lib/screens/orders_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/order_labels.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/widgets/price_text.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';
import 'package:lanicenter/widgets/state_views.dart';

enum _OrdersFilter { all, active, delivered, cancelled }

class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key});

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen> {
  _OrdersFilter _filter = _OrdersFilter.all;

  String _statusLabel(AppStrings? s, String status) =>
      OrderLabels.orderStatus(s, status);

  String _payMethodLabel(AppStrings? s, String method) =>
      OrderLabels.paymentProvider(s, method);

  bool _matches(Map<String, dynamic> o) {
    final status = (o['status']?.toString() ?? '').toUpperCase();
    switch (_filter) {
      case _OrdersFilter.all:
        return true;
      case _OrdersFilter.active:
        return const {
          'PENDING',
          'AWAITING_PAYMENT',
          'PROCESSING',
          'CONFIRMED',
          'SHIPPED',
          'DISPATCHED',
          'PAID',
        }.contains(status);
      case _OrdersFilter.delivered:
        return status == 'DELIVERED';
      case _OrdersFilter.cancelled:
        return const {'CANCELLED', 'FAILED', 'RETURNED'}.contains(status);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(ordersProvider);
    final s = ref.watch(stringsProvider);
    final appStrings = s.valueOrNull;

    return LaniPage(
      nested: true,
      childPad: false,
      title: Text(s.tr('orders_title')),
      onBack: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/');
        }
      },
      child: async.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            children: [
              ShimmerBox(height: 88),
              SizedBox(height: 12),
              ShimmerBox(height: 88),
              SizedBox(height: 12),
              ShimmerBox(height: 88),
              SizedBox(height: 12),
              ShimmerBox(height: 88),
              SizedBox(height: 12),
              ShimmerBox(height: 88),
            ],
          ),
        ),
        error: (e, _) => AppErrorView(
          message: ApiErrors.message(e, appStrings),
          retryLabel: s.tr('retry'),
          onRetry: () => ref.invalidate(ordersProvider),
        ),
        data: (orders) {
          if (orders.isEmpty) {
            return EmptyState(
              message: s.tr('orders_empty'),
              icon: FLucideIcons.receipt,
              lottie: LaniLottieAsset.emptyOrders,
              actionLabel: s.tr('shop_now'),
              onAction: () => context.go('/'),
            );
          }
          final filtered = orders.where(_matches).toList();
          return Column(
            children: [
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final f in _OrdersFilter.values)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: LaniFilterChip(
                          label: switch (f) {
                            _OrdersFilter.all => s.tr('orders_filter_all'),
                            _OrdersFilter.active =>
                              s.tr('orders_filter_active'),
                            _OrdersFilter.delivered =>
                              s.tr('orders_filter_delivered'),
                            _OrdersFilter.cancelled =>
                              s.tr('orders_filter_cancelled'),
                          },
                          selected: _filter == f,
                          onSelected: (_) => setState(() => _filter = f),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? EmptyState(
                        message: s.tr('orders_empty'),
                        icon: FLucideIcons.funnelX,
                        lottie: LaniLottieAsset.emptyResults,
                        actionLabel: s.tr('orders_filter_all'),
                        onAction: () =>
                            setState(() => _filter = _OrdersFilter.all),
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        children: [
                          LaniFadeRise(
                            child: LaniTgSection(
                              children: [
                                for (var i = 0; i < filtered.length; i++)
                                  Builder(
                                    builder: (context) {
                                      final o = filtered[i];
                                      final total = (o['total'] is num)
                                          ? (o['total'] as num).toDouble()
                                          : double.tryParse('${o['total']}') ??
                                              0;
                                      final vip = o['vip'] == true;
                                      final status =
                                          o['status']?.toString() ?? '';
                                      final payMethod =
                                          o['paymentMethod']?.toString() ??
                                              'COD';
                                      final payStatus =
                                          o['paymentStatus']?.toString() ?? '';
                                      final id = o['id']?.toString() ?? '';
                                      final shortId = id.length > 8
                                          ? id.substring(0, 8).toUpperCase()
                                          : id;
                                      final created =
                                          o['createdAt']?.toString() ?? '';
                                      final date = created.length >= 10
                                          ? created.substring(0, 10)
                                          : created;
                                      final statusTone =
                                          orderStatusTone(status);
                                      final payBits = <String>[
                                        _payMethodLabel(
                                          appStrings,
                                          payMethod,
                                        ),
                                        if (payStatus == 'PENDING')
                                          appStrings?.t(
                                                'payment_status_pending',
                                              ) ??
                                              '',
                                        if (payStatus == 'PAID')
                                          appStrings?.t(
                                                'payment_status_paid',
                                              ) ??
                                              '',
                                        if (vip) s.tr('vip_delivery_badge'),
                                      ].where((e) => e.isNotEmpty).join(' · ');
                                      return LaniFadeRise(
                                        delay: Duration(
                                          milliseconds: 28 * i.clamp(0, 14),
                                        ),
                                        child: LaniTgCell(
                                        title: s.tr('order_id', {
                                          'id': '\u2066$shortId\u2069',
                                        }),
                                        subtitle: [
                                          if (date.isNotEmpty) date,
                                          if (payBits.isNotEmpty) payBits,
                                        ].join(' · '),
                                        leading: Container(
                                          width: 44,
                                          height: 44,
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                            color: laniToneBg(statusTone),
                                            borderRadius:
                                                BorderRadius.circular(22),
                                            boxShadow:
                                                LaniSurfaces.elevationSoft,
                                          ),
                                          child: Icon(
                                            FLucideIcons.receiptText,
                                            color: laniToneFg(statusTone),
                                            size: 22,
                                          ),
                                        ),
                                        trailing: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            Text(
                                              _statusLabel(appStrings, status),
                                              style: TextStyle(
                                                color: laniToneFg(statusTone),
                                                fontWeight: FontWeight.w700,
                                                fontSize: 12.5,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            PriceText(
                                              total,
                                              tight: true,
                                              convert: false,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                color: Theme.of(context).colorScheme.primary,
                                                fontSize: 13.5,
                                              ),
                                            ),
                                          ],
                                        ),
                                        onTap: id.isEmpty
                                            ? null
                                            : () =>
                                                context.push('/orders/$id'),
                                        showDivider: i < filtered.length - 1,
                                      ),
                                      );
                                    },
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
