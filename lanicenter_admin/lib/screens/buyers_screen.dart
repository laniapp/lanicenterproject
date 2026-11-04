import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/widgets/admin_desk_table.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lanicenter_admin/widgets/async_body.dart';

final buyersProvider =
    FutureProvider.autoDispose.family<List<Map<String, dynamic>>, String>(
        (ref, q) {
  return ref.watch(platformApiProvider).listBuyers(
        q: q.isEmpty ? null : q,
      );
});

class BuyersScreen extends ConsumerStatefulWidget {
  const BuyersScreen({super.key, this.initialQuery});

  final String? initialQuery;

  @override
  ConsumerState<BuyersScreen> createState() => _BuyersScreenState();
}

class _BuyersScreenState extends ConsumerState<BuyersScreen> {
  final _q = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    final q = (widget.initialQuery ?? '').trim();
    if (q.isNotEmpty) {
      _q.text = q;
      _query = q;
    }
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final async = ref.watch(buyersProvider(_query));

    return AdminPage(
      title: s.tr('buyers'),
      onRefresh: () async => ref.invalidate(buyersProvider(_query)),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: LaniTextField(
                  controller: _q,
                  label: s.tr('search'),
                  prefix: const Icon(FLucideIcons.search),
                ),
              ),
              const SizedBox(width: 8),
              AdminActionSlot(
                child: LaniOutlineButton(
                  expand: false,
                  label: s.tr('search'),
                  onPress: () => setState(() => _query = _q.text.trim()),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: AsyncBody(
              async: async,
              onRetry: () => ref.invalidate(buyersProvider(_query)),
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
                      AdminDeskColumn(s.tr('phone')),
                      AdminDeskColumn(s.tr('email'), flex: 2),
                      AdminDeskColumn(s.tr('orders'), numeric: true),
                      AdminDeskColumn(s.tr('status')),
                    ],
                    rows: [
                      for (final b in items)
                        AdminDeskRowData(
                          onTap: () {
                            LaniMotion.lightHaptic();
                            context.go('/buyers/${b['id']}');
                          },
                          cells: [
                            adminDeskText('${b['name'] ?? '—'}', strong: true),
                            adminDeskText('${b['phone'] ?? ''}', numeric: true),
                            adminDeskText('${b['email'] ?? ''}'),
                            adminDeskText('${b['orders'] ?? 0}', numeric: true),
                            LaniStatusBadge(
                              label: b['isActive'] != false
                                  ? s.tr('status_active')
                                  : s.tr('status_suspended'),
                              tone: b['isActive'] != false
                                  ? LaniTone.success
                                  : LaniTone.danger,
                            ),
                          ],
                        ),
                    ],
                  );
                }
                return ListView(
                  children: [
                    LaniTgSection(
                      children: [
                        for (var i = 0; i < items.length; i++)
                          Builder(
                            builder: (context) {
                              final b = items[i];
                              final id = '${b['id']}';
                              final active = b['isActive'] != false;
                              return LaniFadeRise(
                                key: ValueKey('admin-buyer-$id'),
                                delay: Duration(
                                  milliseconds: 28 * i.clamp(0, 14),
                                ),
                                child: LaniTgCell(
                                title: '${b['name'] ?? '—'}',
                                subtitle:
                                    '${b['phone'] ?? ''} · ${b['email'] ?? ''} · '
                                    '${s.tr('orders_count', {'n': '${b['orders'] ?? 0}'})}',
                                showDivider: i < items.length - 1,
                                trailing: LaniStatusBadge(
                                  label: active
                                      ? s.tr('status_active')
                                      : s.tr('status_suspended'),
                                  tone: active
                                      ? LaniTone.success
                                      : LaniTone.danger,
                                ),
                                onTap: () {
                                  LaniMotion.lightHaptic();
                                  context.go('/buyers/$id');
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
