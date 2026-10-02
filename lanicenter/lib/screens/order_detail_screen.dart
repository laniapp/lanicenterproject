// File: lib/screens/order_detail_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/order_labels.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/services/app_rating.dart';
import 'package:lanicenter/widgets/lani_dialog.dart';
import 'package:lanicenter/widgets/order_tracking_timeline.dart';
import 'package:lanicenter/widgets/payment_pending_sheet.dart';
import 'package:lanicenter/widgets/price_text.dart';
import 'package:lanicenter/widgets/state_views.dart';
import 'package:lani_map/lani_map.dart';

class OrderDetailScreen extends ConsumerStatefulWidget {
  const OrderDetailScreen({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends ConsumerState<OrderDetailScreen> {
  Timer? _trackTimer;
  Timer? _payTimer;
  bool _mapSheetOpen = false;

  String get orderId => widget.orderId;

  @override
  void initState() {
    super.initState();
    _trackTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!mounted || _mapSheetOpen) return;
      ref.invalidate(orderDetailProvider(orderId));
    });
  }

  @override
  void dispose() {
    _trackTimer?.cancel();
    _payTimer?.cancel();
    super.dispose();
  }

  int _payFailStreak = 0;

  void _syncPaymentPoll({
    required bool awaiting,
    required bool alreadyFailed,
  }) {
    if (!awaiting || alreadyFailed) {
      _payTimer?.cancel();
      _payTimer = null;
      _payFailStreak = 0;
      return;
    }
    _payTimer ??= Timer.periodic(const Duration(seconds: 4), (_) async {
      if (!mounted) return;
      try {
        final pay =
            await ref.read(cartServiceProvider).fetchPaymentStatus(orderId);
        _payFailStreak = 0;
        final st =
            '${pay['paymentStatus'] ?? pay['status'] ?? ''}'.toUpperCase();
        if (st == 'PAID' || st == 'FAILED' || st == 'EXPIRED') {
          _payTimer?.cancel();
          _payTimer = null;
          if (!mounted) return;
          ref.invalidate(orderDetailProvider(orderId));
          ref.invalidate(ordersProvider);
        }
      } catch (_) {
        _payFailStreak++;
        if (_payFailStreak == 3 && mounted) {
          final s = ref.read(stringsProvider);
          showLaniErrorToast(context, s.tr('payment_poll_retry'));
        }
      }
    });
  }

  String _statusLabel(AppStrings? s, String status) =>
      OrderLabels.orderStatus(s, status);

  String _paymentStatusLabel(AppStrings? s, String payStatus) =>
      OrderLabels.paymentStatus(s, payStatus);

  Future<void> _cancel(AppStrings? s) async {
    final reasonCtrl = TextEditingController();
    final ok = await showLaniConfirmDialog(
      context,
      title: s?.t('cancel_order') ?? '',
      message: s?.t('cancel_order_confirm') ?? '',
      confirmLabel: s?.t('cancel_order') ?? '',
      cancelLabel: s?.t('profile_cancel') ?? '',
      destructive: true,
      fieldLabel: s?.t('cancel_reason_optional'),
      fieldController: reasonCtrl,
      fieldMaxLines: 2,
    );
    if (ok != true || !mounted) {
      reasonCtrl.dispose();
      return;
    }
    try {
      await ref.read(cartServiceProvider).cancelOrder(
            orderId,
            reason: reasonCtrl.text.trim(),
          );
      reasonCtrl.dispose();
      ref.invalidate(orderDetailProvider(orderId));
      ref.invalidate(ordersProvider);
      if (!mounted) return;
      showLaniToast(context, title: s?.t('cancel_order_done') ?? '');
    } catch (e) {
      reasonCtrl.dispose();
      if (!mounted) return;
      showLaniErrorToast(context, ApiErrors.message(e, s));
    }
  }

  /// Cancel unpaid order, put items back in cart, open checkout to pick
  /// another wallet (same as Back on the payment sheet).
  Future<void> _changePaymentMethod(
    AppStrings? s,
    List<Map<String, dynamic>> lines, {
    bool alreadyCancelled = false,
    bool confirm = true,
  }) async {
    if (confirm) {
      final ok = await showLaniConfirmDialog(
        context,
        title: s?.t('payment_cancel_rechoose') ?? 'Choose another method',
        message: s?.t('payment_rechoose_hint') ??
            'Order cancelled — pick another payment method',
        confirmLabel: s?.t('payment_cancel_rechoose') ?? 'Choose another method',
        cancelLabel: s?.t('profile_cancel') ?? 'Cancel',
      );
      if (ok != true || !mounted) return;
    }
    try {
      if (!alreadyCancelled) {
        await ref.read(cartServiceProvider).cancelOrder(
              orderId,
              reason: 'Buyer changing payment method from order details',
            );
      }
      final cartN = ref.read(cartProvider.notifier);
      final catalog = ref.read(catalogServiceProvider);
      await cartN.refresh(showLoading: false);
      for (final line in lines) {
        final pid = '${line['productId'] ?? line['id'] ?? ''}'.trim();
        if (pid.isEmpty) continue;
        final qtyRaw = line['quantity'] ?? line['qty'] ?? 1;
        final qty = qtyRaw is num
            ? qtyRaw.toInt()
            : int.tryParse('$qtyRaw') ?? 1;
        if (qty <= 0) continue;
        final vid = '${line['variantId'] ?? ''}'.trim();
        try {
          final product = await catalog.fetchProduct(pid);
          // Absolute qty — never cartNotifier.add() (additive → doubles).
          await cartN.setQuantity(
            product,
            qty,
            variantId: vid.isEmpty ? null : vid,
          );
        } catch (e) {
          debugPrint('[order] restore line $pid failed: $e');
        }
      }
      await cartN.refresh(showLoading: false);
      ref.invalidate(orderDetailProvider(orderId));
      ref.invalidate(ordersProvider);
      if (!mounted) return;
      showLaniToast(
        context,
        title: s?.t('payment_rechoose_hint') ??
            'Order cancelled — pick another payment method',
      );
      context.go('/checkout');
    } catch (e) {
      if (!mounted) return;
      showLaniErrorToast(context, ApiErrors.message(e, s));
    }
  }

  Future<void> _return(AppStrings? s) async {
    final reasonCtrl = TextEditingController();
    final ok = await showLaniConfirmDialog(
      context,
      title: s?.t('return_order') ?? '',
      message: s?.t('return_order_confirm') ?? '',
      confirmLabel: s?.t('return_order') ?? '',
      cancelLabel: s?.t('profile_cancel') ?? '',
      fieldLabel: s?.t('return_reason'),
      fieldController: reasonCtrl,
      fieldMaxLines: 3,
    );
    if (ok != true || !mounted) {
      reasonCtrl.dispose();
      return;
    }
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (reason.length < 3) {
      showLaniErrorToast(context, s?.t('err_return_reason') ?? '');
      return;
    }
    try {
      await ref.read(cartServiceProvider).requestReturn(orderId, reason: reason);
      ref.invalidate(orderDetailProvider(orderId));
      ref.invalidate(ordersProvider);
      if (!mounted) return;
      showLaniToast(context, title: s?.t('return_order_done') ?? '');
    } catch (e) {
      if (!mounted) return;
      showLaniErrorToast(context, ApiErrors.message(e, s));
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(orderDetailProvider(orderId));
    final s = ref.watch(stringsProvider);

    return Scaffold(
      backgroundColor: LaniOcean.canvas,
      appBar: LaniCompactBar.of(
        context,
        title: s.tr('order_detail_title'),
        onBack: () {
          if (context.canPop()) {
            context.pop();
          } else {
            context.go('/orders');
          }
        },
      ),
      body: async.when(
        loading: () => const LoadingScaffold(),
        error: (e, _) => AppErrorView(
          message: ApiErrors.message(e, s.valueOrNull),
          retryLabel: s.tr('retry'),
          onRetry: () => ref.invalidate(orderDetailProvider(orderId)),
        ),
        data: (raw) {
          final order = raw['order'] is Map
              ? Map<String, dynamic>.from(raw['order'] as Map)
              : Map<String, dynamic>.from(raw);
          final status = '${order['status'] ?? ''}';
          final payStatus = '${order['paymentStatus'] ?? ''}';
          final total = (order['total'] is num)
              ? (order['total'] as num).toDouble()
              : double.tryParse('${order['total']}') ?? 0;
          final items = order['items'];
          final lines = items is List
              ? items
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList()
              : <Map<String, dynamic>>[];

          final awaiting = status.toUpperCase() == 'AWAITING_PAYMENT' ||
              payStatus.toUpperCase() == 'PENDING';
          final canCancel = order['canCancel'] == true ||
              status.toUpperCase() == 'PENDING' ||
              status.toUpperCase() == 'AWAITING_PAYMENT';
          final canReturn = order['canReturn'] == true ||
              status.toUpperCase() == 'DELIVERED';
          final alreadyFailed = status.toUpperCase() == 'FAILED' ||
              status.toUpperCase() == 'CANCELLED';
          final alreadyReturned = status.toUpperCase() == 'RETURNED';

          // Schedule payment poll after this frame (avoids setState during build).
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _syncPaymentPoll(
              awaiting: awaiting,
              alreadyFailed: alreadyFailed,
            );
          });

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(orderDetailProvider(orderId));
              await ref.read(orderDetailProvider(orderId).future);
            },
            child: ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              12,
              16,
              16 + MediaQuery.viewPaddingOf(context).bottom,
            ),
            children: [
              LaniStagger(
                step: const Duration(milliseconds: 40),
                children: [
              Text(
                s.tr('order_id', {
                  'id':
                      '\u2066${orderId.length > 8 ? orderId.substring(0, 8).toUpperCase() : orderId.toUpperCase()}\u2069',
                }),
                textAlign: TextAlign.start,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _statusLabel(s.valueOrNull, status),
                textAlign: TextAlign.start,
              ),
              if (payStatus.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  s.tr('payment_status_label', {
                    'status': _paymentStatusLabel(s.valueOrNull, payStatus),
                  }),
                  textAlign: TextAlign.start,
                  style: const TextStyle(color: LaniColors.textMuted),
                ),
              ],
              const SizedBox(height: 16),
              OrderTrackingTimeline(
                tracking: order['tracking'] is Map
                    ? Map<String, dynamic>.from(order['tracking'] as Map)
                    : {
                        'currentStatus': status,
                        'pipeline': status.toUpperCase() == 'AWAITING_PAYMENT'
                            ? [
                                'AWAITING_PAYMENT',
                                'PROCESSING',
                                'DISPATCHED',
                                'DELIVERED',
                              ]
                            : [
                                'PENDING',
                                'PROCESSING',
                                'DISPATCHED',
                                'DELIVERED',
                              ],
                        'timeline': const [],
                      },
                statusLabel: (st) => _statusLabel(s.valueOrNull, st),
                s: s,
              ),
              const SizedBox(height: 12),
              LaniTgSection(
                margin: EdgeInsets.zero,
                children: [
                  LaniTgCell(
                    title: s.tr('need_help'),
                    subtitle: s.tr('contact_support_team'),
                    leading: SizedBox(
                      width: 44,
                      height: 44,
                      child: DecoratedBox(
                        decoration: LaniSurfaces.compactM3(Theme.of(context).colorScheme, selected: true),
                        child: const Center(
                          child: Icon(
                            FLucideIcons.messageCircle,
                            color: Theme.of(context).colorScheme.primary,
                            size: 22,
                          ),
                        ),
                      ),
                    ),
                    onTap: () => context.push(
                      Uri(
                        path: '/support/chat',
                        queryParameters: {
                          'orderId': '${order['id'] ?? orderId}',
                          'source': 'order_detail',
                        },
                      ).toString(),
                    ),
                    showDivider: false,
                  ),
                ],
              ),

              const SizedBox(height: 16),
              LaniTgSection(
                header: s.tr('shipping_address'),
                margin: EdgeInsets.zero,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: laniToneBg(LaniTone.primary),
                            borderRadius: BorderRadius.circular(22),
                            boxShadow: LaniSurfaces.elevationSoft,
                          ),
                          child: Icon(
                            FLucideIcons.mapPin,
                            color: laniToneFg(LaniTone.primary),
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                '${order['customerName'] ?? ''}'
                                        .trim()
                                        .isNotEmpty
                                    ? '${order['customerName']}'
                                    : s.tr('shipping_address'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                  height: 1.35,
                                ),
                              ),
                              if ('${order['phone'] ?? ''}'
                                  .trim()
                                  .isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(
                                  '${order['phone']}',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    height: 1.4,
                                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                              Builder(
                                builder: (_) {
                                  final line = [
                                    order['governorate'],
                                    order['district'],
                                    order['landmark'],
                                  ]
                                      .where((e) => '$e'.trim().isNotEmpty)
                                      .map((e) => '$e'.trim())
                                      .join('\n');
                                  if (line.isEmpty) {
                                    return const SizedBox.shrink();
                                  }
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Text(
                                      line,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        height: 1.45,
                                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                                      ),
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
              ),
              Builder(
                builder: (context) {
                  final customer = GeoPoint.tryParse(
                    latitude: order['latitude'],
                    longitude: order['longitude'],
                    label: order['customerName']?.toString(),
                  );
                  final query = [
                    order['governorate'],
                    order['district'],
                    order['landmark'],
                  ].where((e) => '$e'.trim().isNotEmpty).join(' ');

                  // Lani hub (Sulaymaniyah) until sellers have storefront coords.
                  const warehouse = GeoPoint(
                    latitude: 35.5572,
                    longitude: 45.4356,
                    label: 'Lani',
                  );

                  final st = status.toUpperCase();
                  final showDriver = st == 'DISPATCHED' ||
                      st == 'OUT_FOR_DELIVERY' ||
                      st == 'SHIPPED';

                  final markers = <LaniMapMarker>[
                    const LaniMapMarker(
                      point: warehouse,
                      id: 'warehouse',
                      color: LaniSupplier.primary,
                      icon: FLucideIcons.warehouse,
                    ),
                    if (customer != null)
                      LaniMapMarker(
                        point: customer,
                        id: 'customer',
                        color: Theme.of(context).colorScheme.primary,
                        icon: FLucideIcons.house,
                      ),
                  ];

                  if (customer != null && showDriver) {
                    final driver = GeoPoint(
                      latitude: (warehouse.latitude + customer.latitude) / 2,
                      longitude: (warehouse.longitude + customer.longitude) / 2,
                    );
                    markers.add(
                      LaniMapMarker(
                        point: driver,
                        id: 'driver',
                        color: LaniStorefront.realEstate,
                        icon: FLucideIcons.truck,
                      ),
                    );
                  }

                  Future<void> expandMap() async {
                    if (!context.mounted) return;
                    if (markers.isEmpty) return;
                    setState(() => _mapSheetOpen = true);
                    await showLaniSheet<void>(
                      context: context,
                      useSafeArea: true,
                      framed: true,
                      title: s.tr('map_tracking_title'),
                      expandBody: true,
                      mainAxisMaxRatio: 0.72,
                      builder: (ctx) {
                        return SizedBox(
                          height: MediaQuery.sizeOf(ctx).height * 0.66,
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              12,
                              0,
                              12,
                              laniSheetBottomInset(ctx),
                            ),
                            child: LaniMapView(
                              markers: [
                                for (final m in markers)
                                  LaniMapMarker(
                                    point: m.point,
                                    id: m.id,
                                    color: m.color,
                                    icon: m.icon,
                                    label: m.id == 'warehouse'
                                        ? s.tr('map_warehouse')
                                        : m.id == 'driver'
                                            ? s.tr('map_driver')
                                            : s.tr('map_you'),
                                  ),
                              ],
                              fitBounds: true,
                              interactive: true,
                              markerColor: LaniColors.primary,
                            ),
                          ),
                        );
                      },
                    );
                    if (mounted) setState(() => _mapSheetOpen = false);
                  }

                  if (markers.isEmpty && query.isEmpty) {
                    return const SizedBox.shrink();
                  }

                  return Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          s.tr('map_tracking_title'),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        if (markers.isNotEmpty) ...[
                          LaniTapScale(
                            onTap: expandMap,
                            child: LaniMapView(
                              markers: [
                                for (final m in markers)
                                  LaniMapMarker(
                                    point: m.point,
                                    id: m.id,
                                    color: m.color,
                                    icon: m.icon,
                                    label: m.id == 'warehouse'
                                        ? s.tr('map_warehouse')
                                        : m.id == 'driver'
                                            ? s.tr('map_driver')
                                            : s.tr('map_you'),
                                  ),
                              ],
                              height: 280,
                              interactive: false,
                              fitBounds: true,
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 12,
                            runSpacing: 6,
                            children: [
                              _MapLegend(
                                color: LaniSupplier.primary,
                                icon: FLucideIcons.warehouse,
                                label: s.tr('map_warehouse'),
                              ),
                              if (customer != null)
                                _MapLegend(
                                  color: Theme.of(context).colorScheme.primary,
                                  icon: FLucideIcons.house,
                                  label: s.tr('map_you'),
                                ),
                              if (showDriver && customer != null)
                                _MapLegend(
                                  color: LaniStorefront.realEstate,
                                  icon: FLucideIcons.truck,
                                  label: s.tr('map_driver'),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),
              LaniTgSection(
                header: s.tr('order_items'),
                margin: EdgeInsets.zero,
                children: [
                  for (var i = 0; i < lines.length; i++)
                    Builder(
                      builder: (context) {
                        final line = lines[i];
                        final name = line['name']?.toString() ??
                            line['productName']?.toString() ??
                            '—';
                        final qty = line['quantity'] ?? line['qty'] ?? 1;
                        final variant =
                            '${line['variantLabel'] ?? line['variant'] ?? ''}'
                                .trim();
                        final showVariant = variant.isNotEmpty &&
                            variant != name &&
                            !name.contains(variant);
                        return LaniFadeRise(
                          delay: Duration(
                            milliseconds: 28 * i.clamp(0, 14),
                          ),
                          child: LaniTgCell(
                          title: name,
                          subtitle: showVariant ? variant : null,
                          leading: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: laniToneBg(LaniTone.muted),
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: LaniSurfaces.elevationSoft,
                            ),
                            child: Icon(
                              FLucideIcons.package,
                              color: laniToneFg(LaniTone.muted),
                              size: 22,
                            ),
                          ),
                          trailing: Text(
                            '×$qty',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                          ),
                          showDivider: i < lines.length - 1,
                        ),
                        );
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              const LaniDivider(),
              Row(
                children: [
                  Text(
                    s.tr('subtotal'),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const Spacer(),
                  PriceText(total, tight: true, convert: false),
                ],
              ),
              if (awaiting && !alreadyFailed) ...[
                const SizedBox(height: 16),
                LaniPrimaryButton(
                  label: s.tr('payment_cancel_rechoose'),
                  onPress: () => _changePaymentMethod(s.valueOrNull, lines),
                ),
                const SizedBox(height: 10),
                LaniOutlineButton(
                  label: s.tr('retry_payment'),
                  onPress: () async {
                    try {
                      final status = await ref
                          .read(cartServiceProvider)
                          .fetchPaymentStatus(orderId);
                      if (!context.mounted) return;
                      final nested = status['payment'];
                      final payment = nested is Map
                          ? Map<String, dynamic>.from(nested)
                          : Map<String, dynamic>.from(status);
                      final outcome = await PaymentPendingSheet.show(
                        context,
                        orderId: orderId,
                        total: total,
                        payment: payment,
                      );
                      if (!context.mounted) return;
                      if (outcome == 'CANCEL_RECHOOSE') {
                        await _changePaymentMethod(
                          s.valueOrNull,
                          lines,
                          alreadyCancelled: true,
                          confirm: false,
                        );
                        return;
                      }
                      if (outcome == null) {
                        await _changePaymentMethod(
                          s.valueOrNull,
                          lines,
                          confirm: false,
                        );
                        return;
                      }
                      ref.invalidate(orderDetailProvider(orderId));
                      ref.invalidate(ordersProvider);
                      if (outcome == 'PAID') {
                        showLaniToast(
                          context,
                          title: s.tr('payment_success'),
                        );
                      }
                    } catch (e) {
                      if (!context.mounted) return;
                      showLaniErrorToast(
                        context,
                        ApiErrors.message(e, s.valueOrNull),
                      );
                    }
                  },
                ),
              ],
              if (canCancel && !alreadyFailed) ...[
                const SizedBox(height: 10),
                LaniDestructiveButton(
                  label: s.tr('cancel_order'),
                  onPress: () => _cancel(s.valueOrNull),
                ),
              ],
              if (canReturn && !alreadyReturned) ...[
                const SizedBox(height: 10),
                LaniOutlineButton(
                  label: s.tr('return_order'),
                  onPress: () => _return(s.valueOrNull),
                ),
              ],
              if (status.toUpperCase() == 'DELIVERED') ...[
                const SizedBox(height: 16),
                const _RatePromptCard(),
              ],
              if (alreadyReturned) ...[
                const SizedBox(height: 12),
                Text(
                  s.tr('return_order_done'),
                  style: const TextStyle(color: LaniColors.textMuted),
                ),
              ],
                ],
              ),
            ],
          ),
          );
        },
      ),
    );
  }
}

class _MapLegend extends StatelessWidget {
  const _MapLegend({
    required this.color,
    required this.icon,
    required this.label,
  });

  final Color color;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _RatePromptCard extends ConsumerStatefulWidget {
  const _RatePromptCard();

  @override
  ConsumerState<_RatePromptCard> createState() => _RatePromptCardState();
}

class _RatePromptCardState extends ConsumerState<_RatePromptCard> {
  bool? _show;

  @override
  void initState() {
    super.initState();
    AppRating.shouldSoftPrompt().then((v) {
      if (mounted) setState(() => _show = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_show != true) return const SizedBox.shrink();
    final s = ref.watch(stringsProvider);
    return LaniPanel(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.tr('rate_prompt_title'),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const SizedBox(height: 4),
            Text(
              s.tr('rate_prompt_body'),
              style: const TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.35),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                LaniOutlineButton(
                  label: s.tr('rate_prompt_later'),
                  expand: false,
                  onPress: () async {
                    await AppRating.markPrompted();
                    if (mounted) setState(() => _show = false);
                  },
                ),
                const Spacer(),
                LaniPrimaryButton(
                  label: s.tr('rate_app'),
                  expand: false,
                  onPress: () async {
                    await AppRating.markPrompted();
                    await AppRating.openStore();
                    if (mounted) setState(() => _show = false);
                  },
                ),
              ],
            ),
          ],
        ),
    );
  }
}
