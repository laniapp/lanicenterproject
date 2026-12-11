import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_supplier/core/money/lani_money.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/theme/layout.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/models/order_item.dart';
import 'package:lanicenter_supplier/models/product_item.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/providers/live_alarm_provider.dart';
import 'package:lanicenter_supplier/providers/shell_fab_provider.dart';
import 'package:lanicenter_supplier/widgets/async_body.dart';
import 'package:lanicenter_supplier/widgets/intl_phone_field.dart';
import 'package:lanicenter_supplier/widgets/phone_verify_gate.dart';
import 'package:lanicenter_supplier/widgets/seller_top_bar.dart';
import 'package:lani_map/lani_map.dart';

const _governorates = [
  ('Sulaymaniyah', 'gov_suly'),
  ('Erbil', 'gov_erbil'),
  ('Duhok', 'gov_duhok'),
  ('Baghdad', 'gov_baghdad'),
];

/// Status shown before the server answers. Removed if the save fails.
final orderStatusOverrideProvider =
    StateProvider<Map<String, String>>((ref) => const {});

final orderStatusFilterProvider = StateProvider.autoDispose<String>((_) => 'ALL');
final orderSearchProvider = StateProvider.autoDispose<String>((_) => '');
final orderPageProvider = StateProvider.autoDispose<int>((_) => 1);
final orderPageSizeProvider = StateProvider.autoDispose<int>((_) => 25);
final orderSortProvider =
    StateProvider.autoDispose<String>((_) => 'newest'); // newest | oldest | price_high | price_low | customer
final ordersMapViewProvider = StateProvider.autoDispose<bool>((_) => false);

const _orderPageSizeOptions = [10, 25, 50];

final ordersProvider = FutureProvider.autoDispose<OrdersPage>((ref) async {
  watchActiveSeller(ref);
  final status = ref.watch(orderStatusFilterProvider);
  final search = ref.watch(orderSearchProvider);
  final page = ref.watch(orderPageProvider);
  final pageSize = ref.watch(orderPageSizeProvider);
  final api = ref.watch(sellerApiProvider);
  if (status == 'ATTENTION') {
    final returned = await api.listOrders(
      status: 'RETURNED',
      search: search,
      page: page,
      pageSize: pageSize,
    );
    final failed = await api.listOrders(
      status: 'FAILED',
      search: search,
      page: 1,
      pageSize: pageSize,
    );
    final items = [...returned.items, ...failed.items];
    return OrdersPage(
      items: items,
      page: page,
      pageSize: items.length,
      totalPages: 1,
      total: items.length,
    );
  }
  return api.listOrders(
    status: status,
    search: search,
    page: page,
    pageSize: pageSize,
  );
});

/// Keep orders list fresh when another device/tab mutates via SSE.
final liveOrdersSyncProvider = Provider<void>((ref) {
  final sub = ref.watch(liveAlarmProvider).events.listen((ev) {
    if (ev.type == 'orders' || ev.type == 'dashboard') {
      ref.invalidate(ordersProvider);
    }
  });
  ref.onDispose(sub.cancel);
});

String statusLabel(AppStrings? s, String status) {
  final upper = status.toUpperCase();
  final alias = switch (upper) {
    'SHIPPED' => 'DISPATCHED',
    'CANCELED' => 'CANCELLED',
    _ => upper,
  };
  final key = 'status_$alias';
  final v = s?.tr(key);
  if (v != null && v != key) return v;
  final lowerKey = 'status_${alias.toLowerCase()}';
  final v2 = s?.tr(lowerKey);
  if (v2 != null && v2 != lowerKey) return v2;
  return status;
}

class OrderStatusDraft {
  const OrderStatusDraft({
    required this.status,
    required this.note,
    required this.trackingCode,
  });

  final String status;
  final String note;
  final String trackingCode;
}

/// Returns the seller's choice. The caller paints it before the save request.
Future<OrderStatusDraft?> showOrderStatusSheet(
  BuildContext context,
  WidgetRef ref,
  OrderItem order,
) async {
  if (!ensurePhoneVerified(context, ref)) return null;

  final strings = ref.read(stringsProvider);
  final s = strings.valueOrNull;
  final noteCtrl = TextEditingController();
  final trackCtrl = TextEditingController(text: order.trackingCode);
  String selected = order.status;

  final confirmed = await showAppFormSheetSave(
    context: context,
    title: Text(strings.tr('update_status')),
    cancelLabel: strings.tr('cancel'),
    saveLabel: strings.tr('save'),
    body: (ctx, setLocal) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...sellerOrderStatuses.asMap().entries.map(
          (entry) => LaniTgCell(
            title: statusLabel(s, entry.value),
            showDivider: entry.key < sellerOrderStatuses.length - 1,
            leading: Icon(
              selected == entry.value
                  ? FLucideIcons.circleDot
                  : FLucideIcons.circle,
              color: selected == entry.value
                  ? LaniColors.primary
                  : LaniColors.textMuted,
            ),
            trailing: const SizedBox.shrink(),
            onTap: () => setLocal(() => selected = entry.value),
          ),
        ),
        if (selected == 'DISPATCHED') ...[
          LaniTextField(
            controller: trackCtrl,
            label: strings.tr('tracking_code'),
          ),
          const SizedBox(height: 8),
        ],
        LaniTextField(
          controller: noteCtrl,
          label: strings.tr('status_note'),
        ),
      ],
    ),
  );

  if (confirmed != true) return null;
  final tracking = selected == 'DISPATCHED'
      ? trackCtrl.text.trim()
      : order.trackingCode;
  final note = noteCtrl.text.trim();
  if (selected == order.status &&
      tracking == order.trackingCode &&
      note.isEmpty) {
    return null;
  }
  return OrderStatusDraft(
    status: selected,
    note: note,
    trackingCode: tracking,
  );
}

Widget buildSellerOrderListCell({
  required BuildContext context,
  required WidgetRef ref,
  required OrderItem order,
  required int index,
  required int total,
  required AppStrings? strings,
  required AsyncValue<AppStrings> stringsAll,
  required MoneyDisplay money,
  required bool canWrite,
  required bool canDelete,
}) {
  final amount = money.format(
    order.codAmountIqd > 0 ? order.codAmountIqd : order.totalUsd,
  );
  final place = [
    if (order.governorate.isNotEmpty) order.governorate,
    if (order.district.isNotEmpty) order.district,
  ].join(' / ');
  final status = ref.watch(orderStatusOverrideProvider)[order.id] ?? order.status;
  final statusTone = orderStatusTone(status);
  final initial = order.customerName.trim().isNotEmpty
      ? order.customerName.trim().characters.first.toUpperCase()
      : '?';

  return LaniFadeRise(
    key: ValueKey('order-cell-${order.id}'),
    delay: Duration(milliseconds: 28 * index.clamp(0, 14)),
    child: LaniTgCell(
      title: order.customerName,
      subtitle: [
        order.phone,
        if (place.isNotEmpty) place,
        amount,
      ].join(' Â· '),
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: laniToneBg(statusTone),
          borderRadius: BorderRadius.circular(22),
        ),
        alignment: Alignment.center,
        child: Text(
          initial,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 17,
            color: laniToneFg(statusTone),
          ),
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          LaniStatusBadge(
            label: statusLabel(strings, status),
            tone: statusTone,
          ),
          if (canWrite)
            LaniSpringTap(
              onTap: () async {
                LaniMotion.lightHaptic();
                final draft = await showOrderStatusSheet(context, ref, order);
                if (draft == null || !context.mounted) return;
                final overrides = ref.read(orderStatusOverrideProvider.notifier);
                overrides.update((m) => {...m, order.id: draft.status});
                try {
                  await ref.read(sellerApiProvider).updateOrderStatus(
                        order.id,
                        draft.status,
                        note: draft.note,
                        trackingCode: draft.trackingCode,
                      );
                } catch (e) {
                  overrides.update((m) {
                    final next = Map<String, String>.of(m)..remove(order.id);
                    return next;
                  });
                  if (context.mounted) ApiErrors.showSnack(context, ref, e);
                }
              },
              child: Tooltip(
                message: stringsAll.tr('inline_status'),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Icon(
                    FLucideIcons.arrowLeftRight,
                    size: 20,
                    color: LaniColors.textSecondary,
                  ),
                ),
              ),
            ),
          if (canDelete)
            LaniSpringTap(
              onTap: () async {
                final action = await showLaniOptionSheet<String>(
                  context: context,
                  title: stringsAll.tr('delete_order'),
                  options: [
                    (
                      value: 'delete',
                      label: stringsAll.tr('delete_order'),
                    ),
                  ],
                );
                if (action != 'delete') return;
                if (!context.mounted) return;
                if (!ensurePhoneVerified(context, ref)) return;
                final ok = await showLaniConfirmSheet(
                  context: context,
                  title: stringsAll.tr('delete_order'),
                  message: stringsAll.tr('confirm_delete_order'),
                  confirmLabel: stringsAll.tr('delete'),
                  cancelLabel: stringsAll.tr('cancel'),
                  destructive: true,
                );
                if (ok != true) return;
                if (!context.mounted) return;
                try {
                  await ref.read(sellerApiProvider).deleteOrder(order.id);
                  ref.invalidate(ordersProvider);
                } catch (e) {
                  if (context.mounted) ApiErrors.showSnack(context, ref, e);
                }
              },
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(
                  FLucideIcons.ellipsisVertical,
                  size: 20,
                  color: LaniColors.textMuted,
                ),
              ),
            ),
          LaniDirectionalIcons.chevronForward(
            color: LaniColors.textMuted,
            size: 18,
          ),
        ],
      ),
      onTap: () async {
        LaniMotion.lightHaptic();
        final changed = await context.push<bool>(
          '/orders/${order.id}',
          extra: order,
        );
        if (changed == true) {
          ref.invalidate(ordersProvider);
        }
      },
      showDivider: index < total - 1,
    ),
  );
}

class OrdersScreen extends ConsumerWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(liveOrdersSyncProvider);
    final strings = ref.watch(stringsProvider);
    final s = strings.valueOrNull;
    final async = ref.watch(ordersProvider);
    final filter = ref.watch(orderStatusFilterProvider);
    final sort = ref.watch(orderSortProvider);
    final page = ref.watch(orderPageProvider);
    final pageSize = ref.watch(orderPageSizeProvider);
    final money = ref.watch(moneyDisplayProvider);
    final user = ref.watch(authProvider).user;
    final canWrite = user?.hasPermission('orders.write') ?? false;
    final canDelete = user?.hasPermission('orders.delete') ?? false;
    final mapView = ref.watch(ordersMapViewProvider);

    return FScaffold(
      header: SellerTopBar(
        title: strings.tr('nav_orders'),
        extraActions: [
          FHeaderAction(
            semanticsTooltip: strings.tr('orders_map'),
            onPress: () {
              ref.read(ordersMapViewProvider.notifier).state = !mapView;
            },
            icon: Icon(
              mapView ? FLucideIcons.list : FLucideIcons.map,
            ),
          ),
        ],
      ),
      childPad: false,
      // FAB is owned by ShellScreen (IndexedStack hero-tag collisions).
      child: Column(
        children: [
          Padding(
              padding: LaniLayout.searchPadding,
              child: LaniSearchField(
                hint: strings.tr('search'),
                onChanged: (v) {
                  ref.read(orderSearchProvider.notifier).state = v.trim();
                  ref.read(orderPageProvider.notifier).state = 1;
                  ref.invalidate(ordersProvider);
                },
              ),
            ),
          if (!mapView)
            SizedBox(
            height: LaniLayout.filterStripHeight,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: LaniLayout.filterStripPadding,
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: LaniLayout.chipGap),
                  child: LaniFilterChip(
                    label: strings.tr('all'),
                    selected: filter == 'ALL',
                    onSelected: (selected) {
                      if (!selected) return;
                      ref.read(orderStatusFilterProvider.notifier).state = 'ALL';
                      ref.read(orderPageProvider.notifier).state = 1;
                      ref.invalidate(ordersProvider);
                    },
                  ),
                ),
                ...sellerOrderStatuses.map(
                  (st) => Padding(
                    padding: const EdgeInsetsDirectional.only(end: LaniLayout.chipGap),
                    child: LaniFilterChip(
                      label: statusLabel(s, st),
                      selected: filter == st,
                      onSelected: (selected) {
                        if (!selected) return;
                        ref.read(orderStatusFilterProvider.notifier).state = st;
                        ref.read(orderPageProvider.notifier).state = 1;
                        ref.invalidate(ordersProvider);
                      },
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: LaniLayout.chipGap),
                  child: LaniFilterChip(
                    avatar: Icon(
                      FLucideIcons.triangleAlert,
                      size: 16,
                      color: filter == 'ATTENTION'
                          ? LaniColors.primary
                          : LaniColors.textSecondary,
                    ),
                    label: strings.tr('needs_attention'),
                    selected: filter == 'ATTENTION',
                    onSelected: (selected) {
                      if (!selected) return;
                      ref.read(orderStatusFilterProvider.notifier).state =
                          'ATTENTION';
                      ref.read(orderPageProvider.notifier).state = 1;
                      ref.invalidate(ordersProvider);
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: LaniLayout.chipGap),
                  child: LaniTapScale(
                    onTap: () async {
                      final next = await showLaniOptionSheet<String>(
                        context: context,
                        title: strings.tr('sort_by'),
                        selected: sort,
                        options: [
                          (value: 'newest', label: strings.tr('sort_newest')),
                          (value: 'oldest', label: strings.tr('sort_oldest')),
                          (
                            value: 'price_high',
                            label: strings.tr('sort_price_desc')
                          ),
                          (
                            value: 'price_low',
                            label: strings.tr('sort_price_asc')
                          ),
                          (
                            value: 'customer',
                            label: strings.tr('sort_customer')
                          ),
                        ],
                      );
                      if (next != null) {
                        ref.read(orderSortProvider.notifier).state = next;
                      }
                    },
                    child: LaniMenuChip(
                      leading: const Icon(FLucideIcons.arrowUpDown),
                      label:
                          '${strings.tr('sort_by')}: ${strings.tr(_orderSortLabelKey(sort))}',
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: LaniLayout.chipGap),
                  child: LaniTapScale(
                    onTap: () async {
                      final next = await showLaniOptionSheet<int>(
                        context: context,
                        title: strings.tr('page_size'),
                        selected: pageSize,
                        options: [
                          for (final size in _orderPageSizeOptions)
                            (value: size, label: '$size'),
                        ],
                      );
                      if (next != null) {
                        ref.read(orderPageSizeProvider.notifier).state = next;
                        ref.read(orderPageProvider.notifier).state = 1;
                      }
                    },
                    child: LaniMenuChip(
                      leading: const Icon(FLucideIcons.list),
                      label: '$pageSize',
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: mapView
                ? const _OrdersMapBody()
                : RefreshIndicator(
              color: LaniColors.primary,
              onRefresh: () async => ref.invalidate(ordersProvider),
              child: AsyncBody(
                async: async,
                onRetry: () => ref.invalidate(ordersProvider),
                builder: (pageData) {
                  if (pageData.items.isEmpty) {
                    return EmptyState(
                      lottie: LaniLottieAsset.emptyOrders,
                      actionLabel: strings.tr('add_order'),
                      onAction: () => createManualOrder(context, ref),
                    );
                  }
                  final items = List<OrderItem>.from(pageData.items);
                  items.sort((a, b) {
                    int byCreatedAt(bool ascending) {
                      final aAt = a.createdAt;
                      final bAt = b.createdAt;
                      if (aAt != null && bAt != null) {
                        return ascending
                            ? aAt.compareTo(bAt)
                            : bAt.compareTo(aAt);
                      }
                      // Null createdAt: fall back to id so sort never throws.
                      return ascending
                          ? a.id.compareTo(b.id)
                          : b.id.compareTo(a.id);
                    }

                    switch (sort) {
                      case 'oldest':
                        return byCreatedAt(true);
                      case 'price_high':
                        final aAmt =
                            a.codAmountIqd > 0 ? a.codAmountIqd : a.totalUsd;
                        final bAmt =
                            b.codAmountIqd > 0 ? b.codAmountIqd : b.totalUsd;
                        return bAmt.compareTo(aAmt);
                      case 'price_low':
                        final aAmt =
                            a.codAmountIqd > 0 ? a.codAmountIqd : a.totalUsd;
                        final bAmt =
                            b.codAmountIqd > 0 ? b.codAmountIqd : b.totalUsd;
                        return aAmt.compareTo(bAmt);
                      case 'customer':
                        return a.customerName
                            .toLowerCase()
                            .compareTo(b.customerName.toLowerCase());
                      case 'newest':
                      default:
                        return byCreatedAt(false);
                    }
                  });
                  return Column(
                    children: [
                      Expanded(
                        child: Padding(
                          padding: LaniLayout.listPadding(hasFab: true),
                          child: LaniTgListSurface(
                            margin: EdgeInsets.zero,
                            child: ListView.builder(
                              itemCount: items.length,
                              itemBuilder: (context, i) => buildSellerOrderListCell(
                                context: context,
                                ref: ref,
                                order: items[i],
                                index: i,
                                total: items.length,
                                strings: s,
                                stringsAll: strings,
                                money: money,
                                canWrite: canWrite,
                                canDelete: canDelete,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (pageData.totalPages > 1)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              LaniSpringTap(
                                onTap: page <= 1
                                    ? null
                                    : () => ref
                                        .read(orderPageProvider.notifier)
                                        .state = page - 1,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  child: Text(
                                    strings.tr('prev_page'),
                                    style: TextStyle(
                                      color: page <= 1
                                          ? LaniColors.textMuted
                                          : LaniColors.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                              Text(
                                strings.tr('page_of', {
                                  'page': '$page',
                                  'total': '${pageData.totalPages}',
                                }),
                              ),
                              LaniSpringTap(
                                onTap: page >= pageData.totalPages
                                    ? null
                                    : () => ref
                                        .read(orderPageProvider.notifier)
                                        .state = page + 1,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  child: Text(
                                    strings.tr('next_page'),
                                    style: TextStyle(
                                      color: page >= pageData.totalPages
                                          ? LaniColors.textMuted
                                          : LaniColors.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrdersMapBody extends ConsumerWidget {
  const _OrdersMapBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(ordersProvider);
    return AsyncBody(
      async: async,
      onRetry: () => ref.invalidate(ordersProvider),
      builder: (pageData) {
        final withCoords =
            pageData.items.where((o) => o.hasCoords).toList(growable: false);
        if (withCoords.isEmpty) {
          return const EmptyState(
            messageKey: 'orders_map_empty',
            icon: FLucideIcons.map,
            lottie: LaniLottieAsset.delivery,
          );
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: LaniMapView(
            markers: [
              for (final o in withCoords)
                LaniMapMarker(
                  id: o.id,
                  point: GeoPoint(
                    latitude: o.latitude!,
                    longitude: o.longitude!,
                    label: o.customerName,
                  ),
                  onTap: () => context.push('/orders/${o.id}', extra: o),
                ),
            ],
            fitBounds: true,
            markerColor: LaniColors.primary,
          ),
        );
      },
    );
  }
}

String _orderSortLabelKey(String sort) {
  switch (sort) {
    case 'oldest':
      return 'sort_oldest';
    case 'price_high':
      return 'sort_price_desc';
    case 'price_low':
      return 'sort_price_asc';
    case 'customer':
      return 'sort_customer';
    case 'newest':
    default:
      return 'sort_newest';
  }
}

Future<void> createManualOrder(BuildContext context, WidgetRef ref) async {
  if (!ensurePhoneVerified(context, ref)) return;
  final strings = ref.read(stringsProvider);
  final money = ref.read(moneyDisplayProvider);
  ref.read(shellFabVisibleProvider.notifier).state = false;

  List<ProductItem> products;
  try {
    final all = await ref.read(sellerApiProvider).listProducts();
    products = all.where((p) => p.isAvailable).toList();
  } catch (e) {
    ref.read(shellFabVisibleProvider.notifier).state = true;
    if (context.mounted) ApiErrors.showSnack(context, ref, e);
    return;
  }
  if (!context.mounted) {
    ref.read(shellFabVisibleProvider.notifier).state = true;
    return;
  }

  final nameCtrl = TextEditingController();
  final phoneCtrl = IntlPhoneController();
  final districtCtrl = TextEditingController();
  final landmarkCtrl = TextEditingController();
  final qtyCtrl = TextEditingController(text: '1');
  final totalCtrl = TextEditingController(text: '0');

  ProductItem? selectedProduct;
  String governorate = _governorates.first.$1;
  double? latitude;
  double? longitude;

  void recalcTotal() {
    final unit = selectedProduct?.retailPriceUsd ?? 0;
    final q = int.tryParse(qtyCtrl.text.trim()) ?? 1;
    final qty = q < 1 ? 1 : q;
    totalCtrl.text = money.format(unit * qty);
  }

  int qtyValue() {
    final q = int.tryParse(qtyCtrl.text.trim()) ?? 1;
    return q < 1 ? 1 : q;
  }

  bool? ok;
  try {
    ok = await showAppFormSheetSave(
    context: context,
    title: Text(strings.tr('manual_order')),
    cancelLabel: strings.tr('cancel'),
    saveLabel: strings.tr('save'),
    body: (ctx, setLocal) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LaniTextField(
          controller: nameCtrl,
          label: strings.tr('customer_name'),
        ),
        const SizedBox(height: 8),
        IntlPhoneField(
          controller: phoneCtrl,
          label: strings.tr('customer_phone'),
        ),
          const SizedBox(height: 8),
          LaniTapScale(
            onTap: () async {
              final lang = ref.read(localeProvider);
              final next = await showLaniOptionSheet<String>(
                context: ctx,
                title: strings.tr('select_product'),
                selected: selectedProduct?.id ?? '',
                options: [
                  for (final p in products)
                    (
                      value: p.id,
                      label: p.nameFor(lang),
                    ),
                ],
              );
              if (next == null) return;
              setLocal(() {
                selectedProduct = null;
                for (final p in products) {
                  if (p.id == next) {
                    selectedProduct = p;
                    break;
                  }
                }
                recalcTotal();
              });
            },
            child: LaniMenuChip(
              leading: const Icon(FLucideIcons.package),
              label: selectedProduct?.nameFor(ref.read(localeProvider)) ??
                  strings.tr('select_product'),
            ),
          ),
          const SizedBox(height: 8),
          LaniTapScale(
            onTap: () async {
              final next = await showLaniOptionSheet<String>(
                context: ctx,
                title: strings.tr('governorate'),
                selected: governorate,
                options: [
                  for (final g in _governorates)
                    (value: g.$1, label: strings.tr(g.$2)),
                ],
              );
              if (next != null) setLocal(() => governorate = next);
            },
            child: LaniMenuChip(
              leading: const Icon(FLucideIcons.mapPin),
              label: strings.tr(
                _governorates
                    .firstWhere((g) => g.$1 == governorate,
                        orElse: () => _governorates.first)
                    .$2,
              ),
            ),
          ),
          const SizedBox(height: 8),
        LaniTextField(
          controller: districtCtrl,
          label: strings.tr('district'),
        ),
        const SizedBox(height: 8),
        LaniTextField(
          controller: landmarkCtrl,
          label: strings.tr('landmark'),
        ),
        const SizedBox(height: 8),
        if (latitude != null && longitude != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: LaniMapView(
              markers: [
                LaniMapMarker(
                  point: GeoPoint(latitude: latitude!, longitude: longitude!),
                ),
              ],
              initialCenter: GeoPoint(latitude: latitude!, longitude: longitude!),
              initialZoom: 15,
              height: 120,
              interactive: false,
              fitBounds: false,
              markerColor: LaniColors.primary,
            ),
          ),
        LaniOutlineButton(
          label: latitude == null
              ? strings.tr('pin_on_map')
              : strings.tr('edit_map_pin'),
          onPress: () async {
            final picked = await LaniPinPicker.open(
              ctx,
              initial: GeoPoint.tryParse(
                latitude: latitude,
                longitude: longitude,
              ),
              title: strings.tr('pin_location'),
              confirmLabel: strings.tr('confirm_location'),
              useMyLocationLabel: strings.tr('use_my_location'),
              hintLabel: strings.tr('map_pin_hint'),
              locationLabels: LaniLocationLabels(
                permissionRequired:
                    strings.tr('location_permission_required'),
                openSettings: strings.tr('open_settings'),
                locationDisabled: strings.tr('location_services_disabled'),
                enableLocation: strings.tr('enable_location'),
                locationFailed: strings.tr('location_failed'),
                locating: strings.tr('getting_location'),
              ),
              autoLocate: latitude == null || longitude == null,
              accentColor: LaniColors.primary,
            );
            if (picked == null) return;
            setLocal(() {
              latitude = picked.point.latitude;
              longitude = picked.point.longitude;
              if (picked.district?.isNotEmpty ?? false) {
                districtCtrl.text = picked.district!;
              }
              if (picked.landmark?.isNotEmpty ?? false) {
                landmarkCtrl.text = picked.landmark!;
              }
            });
          },
        ),
        const SizedBox(height: 8),
        LaniTextField(
          controller: qtyCtrl,
          keyboardType: TextInputType.number,
          label: strings.tr('quantity'),
          onChanged: (_) => setLocal(recalcTotal),
        ),
        const SizedBox(height: 8),
        LaniTextField(
          controller: totalCtrl,
          label: strings.tr('order_total'),
          enabled: false,
        ),
      ],
    ),
  );
  } finally {
    ref.read(shellFabVisibleProvider.notifier).state = true;
  }
  if (ok != true) {
    phoneCtrl.dispose();
    return;
  }

  final name = nameCtrl.text.trim();
  final phone = phoneCtrl.fullDigits;
  final district = districtCtrl.text.trim();
  final qty = qtyValue();
  final product = selectedProduct;
  phoneCtrl.dispose();

  if (name.isEmpty || phone.isEmpty || phone.length < 8) {
    if (context.mounted) {
      ApiErrors.showMessage(
        context,
        name.isEmpty
            ? strings.tr('validation_name')
            : strings.tr('err_phone_required'),
      );
    }
    return;
  }
  if (product == null) {
    if (context.mounted) {
      ApiErrors.showMessage(context, strings.tr('select_product'));
    }
    return;
  }
  if (district.isEmpty) {
    if (context.mounted) {
      ApiErrors.showMessage(context, strings.tr('district'));
    }
    return;
  }

  final unitIqd = product.retailPriceUsd;
  final totalIqd = unitIqd * qty;

  try {
    await ref.read(sellerApiProvider).createOrder({
      'customerName': name,
      'phone': phone,
      'governorate': governorate,
      'district': district,
      'landmark': landmarkCtrl.text.trim(),
      'latitude': ?latitude,
      'longitude': ?longitude,
      'parcelsCount': qty,
      'totalIqd': totalIqd,
      'displayCurrency': 'IQD',
      'items': [
        {
          'productId': product.id,
          'name': product.nameFor(ref.read(localeProvider)),
          'qty': qty,
          'unitIqd': unitIqd,
        },
      ],
    });
    ref.invalidate(ordersProvider);
    if (context.mounted) {
      showLaniToast(context, title: strings.tr('saved'));
    }
  } catch (e) {
    if (context.mounted) ApiErrors.showSnack(context, ref, e);
  }
}
