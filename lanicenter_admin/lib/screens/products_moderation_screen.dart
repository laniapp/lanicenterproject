import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/widgets/admin_desk_table.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lanicenter_admin/widgets/async_body.dart';

enum _ModerationFilter { all, available, hidden }

final productsModerationProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, q) {
  return ref.watch(platformApiProvider).listProducts(
        q: q.isEmpty ? null : q,
      );
});

class ProductsModerationScreen extends ConsumerStatefulWidget {
  const ProductsModerationScreen({super.key});

  @override
  ConsumerState<ProductsModerationScreen> createState() =>
      _ProductsModerationScreenState();
}

class _ProductsModerationScreenState
    extends ConsumerState<ProductsModerationScreen> {
  final _q = TextEditingController();
  String _query = '';
  _ModerationFilter _filter = _ModerationFilter.all;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _applyFilter(List<Map<String, dynamic>> items) {
    switch (_filter) {
      case _ModerationFilter.available:
        return items.where((p) => p['isAvailable'] != false).toList();
      case _ModerationFilter.hidden:
        return items.where((p) => p['isAvailable'] == false).toList();
      case _ModerationFilter.all:
        return items;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final async = ref.watch(productsModerationProvider(_query));

    return AdminPage(
      title: s.tr('moderation'),
      onRefresh: () async =>
          ref.invalidate(productsModerationProvider(_query)),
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
          LaniChoiceGroup(
            children: [
              LaniFilterChip(
                label: s.tr('filter_available'),
                selected: _filter == _ModerationFilter.available,
                onSelected: (_) {
                  LaniMotion.lightHaptic();
                  setState(() => _filter = _ModerationFilter.available);
                },
              ),
              LaniFilterChip(
                label: s.tr('hidden'),
                selected: _filter == _ModerationFilter.hidden,
                onSelected: (_) {
                  LaniMotion.lightHaptic();
                  setState(() => _filter = _ModerationFilter.hidden);
                },
              ),
              LaniFilterChip(
                label: s.tr('filter_all'),
                selected: _filter == _ModerationFilter.all,
                onSelected: (_) {
                  LaniMotion.lightHaptic();
                  setState(() => _filter = _ModerationFilter.all);
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: AsyncBody(
              async: async,
              onRetry: () =>
                  ref.invalidate(productsModerationProvider(_query)),
              builder: (items) {
                final filtered = _applyFilter(items);
                if (filtered.isEmpty) {
                  return LaniEmptyBody(
                    message: s.tr('empty'),
                    lottie: LaniLottieAsset.document,
                  );
                }
                if (adminIsDesktop(context)) {
                  return AdminDeskTable(
                    columns: [
                      AdminDeskColumn(s.tr('moderation'), flex: 3),
                      AdminDeskColumn(s.tr('supporters'), flex: 2),
                      AdminDeskColumn(s.tr('status')),
                    ],
                    rows: [
                      for (final p in filtered)
                        AdminDeskRowData(
                          onTap: () {
                            LaniMotion.lightHaptic();
                            final available = p['isAvailable'] != false;
                            final name =
                                '${p['nameEn'] ?? p['nameCkb'] ?? p['brand'] ?? p['id']}';
                            showLaniSheet<void>(
                              context: context,
                              title: name,
                              expandBody: false,
                              mainAxisMaxRatio: 0.5,
                              builder: (ctx) => Padding(
                                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Text('${p['sellerName'] ?? p['sellerId'] ?? ''}'),
                                    const SizedBox(height: 8),
                                    LaniOutlineButton(
                                      label: available ? s.tr('hide') : s.tr('unhide'),
                                      onPress: () async {
                                        Navigator.pop(ctx);
                                        try {
                                          await ref.read(platformApiProvider).hideProduct(
                                                '${p['id']}',
                                                hide: available,
                                              );
                                          ref.invalidate(
                                            productsModerationProvider(_query),
                                          );
                                        } catch (e) {
                                          if (context.mounted) {
                                            ApiErrors.showSnack(context, ref, e);
                                          }
                                        }
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                          cells: [
                            adminDeskText(
                              '${p['nameEn'] ?? p['nameCkb'] ?? p['brand'] ?? p['id']}',
                              strong: true,
                            ),
                            adminDeskText('${p['sellerName'] ?? p['sellerId'] ?? ''}'),
                            LaniStatusBadge(
                              label: p['isAvailable'] != false
                                  ? s.tr('status_active')
                                  : s.tr('hidden'),
                              tone: p['isAvailable'] != false
                                  ? LaniTone.success
                                  : LaniTone.muted,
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
                        for (var i = 0; i < filtered.length; i++)
                          Builder(
                            builder: (context) {
                              final p = filtered[i];
                              final available = p['isAvailable'] != false;
                              final name =
                                  '${p['nameEn'] ?? p['nameCkb'] ?? p['brand'] ?? p['id']}';
                              return LaniFadeRise(
                                key: ValueKey('admin-mod-${p['id']}'),
                                delay: Duration(
                                  milliseconds: 28 * i.clamp(0, 14),
                                ),
                                child: LaniTgCell(
                                title: name,
                                subtitle:
                                    '${p['sellerName'] ?? p['sellerId'] ?? ''} · '
                                    '${available ? s.tr('status_active') : s.tr('hidden')}',
                                showDivider: i < filtered.length - 1,
                                onTap: () {
                                  LaniMotion.lightHaptic();
                                  showLaniSheet<void>(
                                    context: context,
                                    title: name,
                                    expandBody: false,
                                    mainAxisMaxRatio: 0.5,
                                    builder: (ctx) => Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        16,
                                        8,
                                        16,
                                        24,
                                      ),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Text(
                                            '${p['sellerName'] ?? p['sellerId'] ?? ''}',
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            available
                                                ? s.tr('status_active')
                                                : s.tr('hidden'),
                                          ),
                                          if ('${p['retailPriceIqd'] ?? p['priceIqd'] ?? ''}'
                                              .isNotEmpty) ...[
                                            const SizedBox(height: 6),
                                            Text(
                                              s.tr('amount_iqd_value', {
                                                'amount':
                                                    '${p['retailPriceIqd'] ?? p['priceIqd']}',
                                              }),
                                            ),
                                          ],
                                          const SizedBox(height: 12),
                                          LaniOutlineButton(
                                            label: available
                                                ? s.tr('hide')
                                                : s.tr('unhide'),
                                            onPress: () async {
                                              Navigator.pop(ctx);
                                              try {
                                                await ref
                                                    .read(platformApiProvider)
                                                    .hideProduct(
                                                      '${p['id']}',
                                                      hide: available,
                                                    );
                                                ref.invalidate(
                                                  productsModerationProvider(
                                                    _query,
                                                  ),
                                                );
                                              } catch (e) {
                                                if (context.mounted) {
                                                  ApiErrors.showSnack(
                                                    context,
                                                    ref,
                                                    e,
                                                  );
                                                }
                                              }
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                                trailing: LaniSpringTap(
                                  onTap: () async {
                                    try {
                                      await ref
                                          .read(platformApiProvider)
                                          .hideProduct(
                                            '${p['id']}',
                                            hide: available,
                                          );
                                      ref.invalidate(
                                        productsModerationProvider(_query),
                                      );
                                    } catch (e) {
                                      if (context.mounted) {
                                        ApiErrors.showSnack(context, ref, e);
                                      }
                                    }
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    child: Text(
                                      available ? s.tr('hide') : s.tr('unhide'),
                                      style: const TextStyle(
                                        color: LaniStaff.primary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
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
