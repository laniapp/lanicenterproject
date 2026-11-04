import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/l10n/status_labels.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/widgets/admin_desk_table.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lanicenter_admin/widgets/async_body.dart';

class OrdersFilter {
  const OrdersFilter({this.status, this.filter, this.q});
  final String? status;
  final String? filter;
  final String? q;

  @override
  bool operator ==(Object other) =>
      other is OrdersFilter &&
      other.status == status &&
      other.filter == filter &&
      other.q == q;

  @override
  int get hashCode => Object.hash(status, filter, q);
}

final ordersProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, OrdersFilter>((ref, f) {
  return ref.watch(platformApiProvider).listOrders(
        status: f.status,
        filter: f.filter,
        q: f.q,
      );
});

class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key, this.initialFilter, this.initialQuery});

  final String? initialFilter;
  final String? initialQuery;

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen> {
  String? _status;
  String? _filter;
  final _q = TextEditingController();

  @override
  void initState() {
    super.initState();
    _filter = widget.initialFilter;
    final q = (widget.initialQuery ?? '').trim();
    if (q.isNotEmpty) _q.text = q;
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  OrdersFilter get _f => OrdersFilter(
        status: _status,
        filter: _filter,
        q: _q.text.trim().isEmpty ? null : _q.text.trim(),
      );

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final async = ref.watch(ordersProvider(_f));
    final nf = NumberFormat.decimalPattern();

    return AdminPage(
      title: s.tr('orders'),
      onRefresh: () async => ref.invalidate(ordersProvider(_f)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 220,
                child: LaniTextField(
                  controller: _q,
                  label: s.tr('search'),
                  prefix: const Icon(FLucideIcons.search, size: 20),
                ),
              ),
              LaniTapScale(
                onTap: () async {
                  final next = await showLaniOptionSheet<String>(
                    context: context,
                    title: s.tr('status'),
                    selected: _status ?? '__all__',
                    options: [
                      (value: '__all__', label: s.tr('all')),
                      for (final st in const [
                        'PENDING',
                        'AWAITING_PAYMENT',
                        'PROCESSING',
                        'DISPATCHED',
                        'DELIVERED',
                        'RETURNED',
                        'FAILED',
                      ])
                        (
                          value: st,
                          label: orderStatusLabel(s, st),
                        ),
                    ],
                  );
                  if (next == null) return;
                  setState(() => _status = next == '__all__' ? null : next);
                },
                child: LaniMenuChip(
                  leading: const Icon(FLucideIcons.listFilter, size: 16),
                  label: _status == null
                      ? s.tr('status')
                      : orderStatusLabel(s, _status!),
                ),
              ),
              LaniTapScale(
                onTap: () async {
                  final next = await showLaniOptionSheet<String>(
                    context: context,
                    title: s.tr('queues'),
                    selected: _filter ?? '__all__',
                    options: [
                      (value: '__all__', label: s.tr('all')),
                      (
                        value: 'stuck_payment',
                        label: s.tr('stuck_payment'),
                      ),
                      (value: 'undelivered', label: s.tr('undelivered')),
                      (value: 'cod_risk', label: s.tr('cod_risk')),
                      (value: 'returns', label: s.tr('returns')),
                    ],
                  );
                  if (next == null) return;
                  setState(() => _filter = next == '__all__' ? null : next);
                },
                child: LaniMenuChip(
                  leading: const Icon(FLucideIcons.inbox, size: 16),
                  label: switch (_filter) {
                    'stuck_payment' => s.tr('stuck_payment'),
                    'undelivered' => s.tr('undelivered'),
                    'cod_risk' => s.tr('cod_risk'),
                    'returns' => s.tr('returns'),
                    _ => s.tr('queues'),
                  },
                ),
              ),
              LaniOutlineButton(
                expand: false,
                label: s.tr('search'),
                onPress: () => setState(() {}),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: AsyncBody(
              async: async,
              onRetry: () => ref.invalidate(ordersProvider(_f)),
              builder: (items) {
                if (items.isEmpty) {
                  return LaniEmptyBody(
                    message: s.tr('empty'),
                    lottie: LaniLottieAsset.emptyResults,
                  );
                }
                if (adminIsDesktop(context)) {
                  return AdminDeskTable(
                    columns: [
                      AdminDeskColumn(s.tr('buyers'), flex: 2),
                      AdminDeskColumn(s.tr('supporters'), flex: 2),
                      AdminDeskColumn(s.tr('status')),
                      AdminDeskColumn(s.tr('payment_mix')),
                      AdminDeskColumn(s.tr('amount_iqd'), numeric: true),
                    ],
                    rows: [
                      for (final o in items)
                        AdminDeskRowData(
                          onTap: '${o['id'] ?? ''}'.isEmpty
                              ? null
                              : () {
                                  LaniMotion.lightHaptic();
                                  context.go('/orders/${o['id']}');
                                },
                          cells: [
                            adminDeskText('${o['customerName'] ?? '—'}', strong: true),
                            adminDeskText('${o['sellerName'] ?? '—'}'),
                            adminDeskText(
                              orderStatusLabel(s, '${o['status'] ?? ''}'),
                            ),
                            adminDeskText(
                              [
                                if ('${o['paymentMethod'] ?? ''}'.isNotEmpty)
                                  paymentMethodLabel(s, '${o['paymentMethod']}'),
                                if ('${o['paymentStatus'] ?? ''}'.isNotEmpty)
                                  payStatusLabel(s, '${o['paymentStatus']}'),
                              ].join(' · '),
                            ),
                            adminDeskText(
                              nf.format(
                                ((o['totalIqd'] as num?)?.toDouble() ?? 0)
                                    .round(),
                              ),
                              strong: true,
                              numeric: true,
                            ),
                          ],
                        ),
                    ],
                  );
                }
                return ListView(
                  padding: const EdgeInsets.only(bottom: 16),
                  children: [
                    LaniTgSection(
                      margin: EdgeInsets.zero,
                      children: [
                        for (var i = 0; i < items.length; i++)
                          Builder(
                              builder: (context) {
                                final o = items[i];
                                final id = '${o['id'] ?? ''}';
                                final shortId = id.length > 8
                                    ? id.substring(0, 8)
                                    : id;
                                final statusRaw = '${o['status'] ?? ''}';
                                final payRaw = '${o['paymentStatus'] ?? ''}';
                                final method = '${o['paymentMethod'] ?? ''}';
                                final seller = '${o['sellerName'] ?? ''}';
                                final customer =
                                    '${o['customerName'] ?? '—'}';
                                return LaniFadeRise(
                                  key: ValueKey('admin-order-$id'),
                                  delay: Duration(
                                    milliseconds: 28 * i.clamp(0, 14),
                                  ),
                                  child: LaniTgCell(
                                  title:
                                      '$customer · ${orderStatusLabel(s, statusRaw)}',
                                  subtitle: [
                                    if (seller.isNotEmpty) seller,
                                    [
                                      if (method.isNotEmpty)
                                        paymentMethodLabel(s, method),
                                      if (payRaw.isNotEmpty)
                                        payStatusLabel(s, payRaw),
                                    ].where((e) => e.isNotEmpty).join(' / '),
                                    if (shortId.isNotEmpty)
                                      s.softMin(
                                        'order_id_short',
                                        '#$shortId',
                                        {'id': shortId},
                                      ),
                                  ].where((e) => e.isNotEmpty).join(' · '),
                                  trailing: Text(
                                    nf.format(
                                      ((o['totalIqd'] as num?)?.toDouble() ??
                                              0)
                                          .round(),
                                    ),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: LaniColors.text,
                                    ),
                                  ),
                                  showDivider: i < items.length - 1,
                                  onTap: id.isEmpty
                                      ? null
                                      : () {
                                          LaniMotion.lightHaptic();
                                          context.go('/orders/$id');
                                        },
                                ),
                                );
                              },
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
