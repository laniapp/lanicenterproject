import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:lanicenter_supplier/core/money/lani_money.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/models/order_item.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/screens/orders_screen.dart';
import 'package:lanicenter_supplier/widgets/async_body.dart';
import 'package:lanicenter_supplier/widgets/order_chat_section.dart';
import 'package:lanicenter_supplier/widgets/phone_verify_gate.dart';
import 'package:lanicenter_supplier/widgets/seller_top_bar.dart';
import 'package:lani_map/lani_map.dart';

/// Loads an order by id when navigating without an [OrderItem] extra.
class OrderDetailLoader extends ConsumerStatefulWidget {
  const OrderDetailLoader({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<OrderDetailLoader> createState() => _OrderDetailLoaderState();
}

class _OrderDetailLoaderState extends ConsumerState<OrderDetailLoader> {
  OrderItem? _order;
  Object? _error;
  var _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = widget.orderId.trim();
    if (id.isEmpty) {
      setState(() {
        _loading = false;
        _order = null;
        _error = null;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final order = await ref.read(sellerApiProvider).getOrder(id);
      if (!mounted) return;
      setState(() {
        _order = order;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);

    if (_loading) {
      return FScaffold(
        header: SellerTopBar(
          showBack: true,
          title: strings.tr('order_detail'),
        ),
        childPad: false,
        child: const LaniRowSkeleton(),
      );
    }

    if (_error != null) {
      return FScaffold(
        header: SellerTopBar(
          showBack: true,
          title: strings.tr('order_detail'),
        ),
        childPad: false,
        child: LaniErrorBody(
          message: ApiErrors.message(_error!, strings.valueOrNull),
          retryLabel: strings.tr('retry'),
          onRetry: _load,
        ),
      );
    }

    final order = _order;
    if (order == null) {
      return FScaffold(
        header: SellerTopBar(
          showBack: true,
          title: strings.tr('order_detail'),
        ),
        childPad: false,
        child: Center(
          child: Text(
            strings.tr('empty'),
            style: TextStyle(color: LaniColors.textSecondary),
          ),
        ),
      );
    }

    return OrderDetailScreen(order: order);
  }
}

class OrderDetailScreen extends ConsumerStatefulWidget {
  const OrderDetailScreen({super.key, required this.order});

  final OrderItem order;

  @override
  ConsumerState<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends ConsumerState<OrderDetailScreen> {
  late OrderItem _order;
  bool _changed = false;
  bool _allowPop = false;
  bool _closing = false;

  void _close({bool? changed}) {
    if (!mounted || _closing) return;
    _closing = true;
    final result = changed ?? _changed;
    final router = GoRouter.of(context);
    if (!router.canPop()) {
      router.go('/orders');
      return;
    }
    if (_allowPop) {
      router.pop(result);
      return;
    }
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (router.canPop()) {
        router.pop(result);
      } else {
        router.go('/orders');
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _order = widget.order;
  }

  Future<void> _pickStatus() async {
    final draft = await showOrderStatusSheet(context, ref, _order);
    if (draft == null || !mounted) return;
    final previous = _order;
    final wasChanged = _changed;
    setState(() {
      _changed = true;
      _order = OrderItem(
        id: _order.id,
        customerName: _order.customerName,
        phone: _order.phone,
        status: draft.status,
        governorate: _order.governorate,
        district: _order.district,
        landmark: _order.landmark,
        totalUsd: _order.totalUsd,
        codAmountIqd: _order.codAmountIqd,
        createdAt: _order.createdAt,
        trackingCode: draft.trackingCode,
        lines: _order.lines,
        timeline: _order.timeline,
        raw: _order.raw,
      );
    });
    try {
      await ref.read(sellerApiProvider).updateOrderStatus(
            previous.id,
            draft.status,
            note: draft.note,
            trackingCode: draft.trackingCode,
          );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _order = previous;
        _changed = wasChanged;
      });
      ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _confirmDelete() async {
    final strings = ref.read(stringsProvider);
    final ok = await showLaniConfirmSheet(
      context: context,
      title: strings.tr('delete_order'),
      message: strings.tr('confirm_delete_order'),
      confirmLabel: strings.tr('delete'),
      cancelLabel: strings.tr('cancel'),
      destructive: true,
    );
    if (ok != true) return;
    if (!mounted) return;
    if (!ensurePhoneVerified(context, ref)) return;
    try {
      await ref.read(sellerApiProvider).deleteOrder(_order.id);
      if (!mounted) return;
      _close(changed: true);
    } catch (e) {
      if (!mounted) return;
      ApiErrors.showSnack(context, ref, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final s = strings.valueOrNull;
    final money = ref.watch(moneyDisplayProvider);
    final dateFmt = DateFormat.yMMMd().add_Hm();

    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: FScaffold(
        header: SellerTopBar(
          showBack: true,
          title: strings.tr('order_detail'),
          onBack: _close,
          extraActions: [
            LaniTapScale(
              onTap: () async {
                final action = await showLaniOptionSheet<String>(
                  context: context,
                  title: strings.tr('order_detail'),
                  options: [
                    (
                      value: 'delete',
                      label: strings.tr('delete_order'),
                    ),
                  ],
                );
                if (action == 'delete') await _confirmDelete();
              },
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Icon(FLucideIcons.ellipsisVertical, color: LaniColors.textMuted),
              ),
            ),
          ],
        ),
        childPad: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            LaniPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LaniPanelHeader(title: strings.tr('update_status')),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final st in sellerOrderStatuses)
                        LaniFilterChip(
                          label: statusLabel(s, st),
                          selected: _order.status == st,
                          onSelected: (_) => _pickStatus(),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: LaniSpringTap(
                      onTap: _pickStatus,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 6,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              FLucideIcons.pencil,
                              size: 18,
                              color: LaniColors.primary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              strings.tr('update_status'),
                              style: const TextStyle(
                                color: LaniColors.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            LaniTgSection(
              header: strings.tr('customer'),
              children: [
                LaniTgCell(
                  title: _order.customerName.isEmpty
                      ? '—'
                      : _order.customerName,
                  subtitle: _order.phone,
                  leading: Icon(
                    FLucideIcons.user,
                    color: LaniColors.textMuted,
                    size: 22,
                  ),
                  trailing: LaniStatusBadge(
                    label: statusLabel(s, _order.status),
                    tone: orderStatusTone(_order.status),
                  ),
                  showDivider: _order.createdAt != null,
                ),
                if (_order.createdAt != null)
                  LaniTgCell(
                    title: strings.tr('created_at'),
                    subtitle: dateFmt.format(_order.createdAt!.toLocal()),
                    leading: Icon(
                      FLucideIcons.clock,
                      color: LaniColors.textMuted,
                      size: 22,
                    ),
                    showDivider: false,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            LaniTgSection(
              header: strings.tr('order_total'),
              children: [
                LaniTgCell(
                  title: strings.tr('cod_amount'),
                  subtitle: money.format(
                    _order.codAmountIqd > 0
                        ? _order.codAmountIqd
                        : _order.totalUsd,
                  ),
                  leading: Icon(
                    FLucideIcons.creditCard,
                    color: LaniColors.textMuted,
                    size: 22,
                  ),
                  showDivider: _order.totalUsd > 0 && _order.codAmountIqd > 0,
                ),
                if (_order.totalUsd > 0 && _order.codAmountIqd > 0)
                  LaniTgCell(
                    title: strings.tr('order_total'),
                    subtitle: money.format(_order.totalUsd),
                    leading: Icon(
                      FLucideIcons.receiptText,
                      color: LaniColors.textMuted,
                      size: 22,
                    ),
                    showDivider: false,
                  ),
              ],
            ),
            if (_order.addressLabel.isNotEmpty) ...[
              const SizedBox(height: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LaniTgSection(
                    header: strings.tr('location'),
                    margin: EdgeInsets.zero,
                    children: [
                      if (_order.governorate.isNotEmpty)
                        LaniTgCell(
                          title: strings.tr('governorate'),
                          subtitle: _order.governorate,
                          leading: Icon(
                            FLucideIcons.map,
                            color: LaniColors.textMuted,
                            size: 22,
                          ),
                          showDivider: _order.district.isNotEmpty ||
                              _order.landmark.isNotEmpty,
                        ),
                      if (_order.district.isNotEmpty)
                        LaniTgCell(
                          title: strings.tr('district'),
                          subtitle: _order.district,
                          leading: Icon(
                            FLucideIcons.mapPin,
                            color: LaniColors.textMuted,
                            size: 22,
                          ),
                          showDivider: _order.landmark.isNotEmpty,
                        ),
                      if (_order.landmark.isNotEmpty)
                        LaniTgCell(
                          title: strings.tr('landmark'),
                          subtitle: _order.landmark,
                          leading: Icon(
                            FLucideIcons.flag,
                            color: LaniColors.textMuted,
                            size: 22,
                          ),
                          showDivider: false,
                        ),
                    ],
                  ),
                  if (_order.hasCoords) ...[
                    const SizedBox(height: 8),
                    LaniStaticMapPreview(
                      point: GeoPoint(
                        latitude: _order.latitude!,
                        longitude: _order.longitude!,
                        label: _order.customerName,
                      ),
                      markerColor: LaniColors.primary,
                      queryFallback: _order.addressLabel,
                    ),
                  ] else if (_order.addressLabel.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    LaniSpringTap(
                      onTap: () => MapsLauncher.open(
                        query: _order.addressLabel,
                        label: _order.customerName,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              FLucideIcons.map,
                              size: 18,
                              color: LaniColors.primary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              strings.tr('open_in_maps'),
                              style: const TextStyle(
                                color: LaniColors.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
            if (_order.trackingCode.isNotEmpty) ...[
              const SizedBox(height: 10),
              LaniTgSection(
                header: strings.tr('tracking_code'),
                margin: EdgeInsets.zero,
                children: [
                  LaniTgCell(
                    title: strings.tr('tracking_code'),
                    subtitle: _order.trackingCode,
                    leading: Icon(
                      FLucideIcons.truck,
                      color: LaniColors.textMuted,
                      size: 22,
                    ),
                    showDivider: false,
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            if (_order.lines.isEmpty)
              Text(
                strings.tr('empty'),
                style: TextStyle(color: LaniColors.textMuted),
              )
            else
              LaniTgListSurface(
                margin: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: Text(
                        strings.tr('order_lines'),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: LaniColors.textMuted,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                    for (var i = 0; i < _order.lines.length; i++)
                      LaniTgCell(
                        title: _order.lines[i].name.isEmpty
                            ? '—'
                            : _order.lines[i].name,
                        subtitle: _order.lines[i].detailSubtitle,
                        showDivider: i < _order.lines.length - 1,
                      ),
                  ],
                ),
              ),
            if (_order.timeline.isNotEmpty) ...[
              const SizedBox(height: 16),
              LaniTgListSurface(
                margin: EdgeInsets.zero,
                child: Builder(
                  builder: (context) {
                    final items = _order.timeline.reversed.toList();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                          child: Text(
                            strings.tr('status_history'),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: LaniColors.textMuted,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                        for (var i = 0; i < items.length; i++)
                          LaniTgCell(
                            title: statusLabel(s, items[i].status),
                            subtitle: items[i].note,
                            trailing: LaniStatusBadge(
                              label: statusLabel(s, items[i].status),
                              tone: orderStatusTone(items[i].status),
                            ),
                            showDivider: i < items.length - 1,
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
            const SizedBox(height: 16),
            OrderChatSection(orderId: _order.id),
          ],
        ),
      ),
    );
  }
}
