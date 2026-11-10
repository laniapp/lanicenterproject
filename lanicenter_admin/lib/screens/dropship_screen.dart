import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lani_design/lani_design.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/l10n/status_labels.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lanicenter_admin/widgets/async_body.dart';

final dropshipProductsProvider =
    FutureProvider.autoDispose.family<List<Map<String, dynamic>>, String>((
  ref,
  q,
) {
  return ref.watch(platformApiProvider).listDropshipProducts(
        q: q.isEmpty ? null : q,
      );
});

final dropshipJobsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  return ref.watch(platformApiProvider).listDropshipJobs();
});

/// Platform dropship: Gemini explore + catalog + auto-fulfillment jobs.
class DropshipScreen extends ConsumerStatefulWidget {
  const DropshipScreen({super.key});

  @override
  ConsumerState<DropshipScreen> createState() => _DropshipScreenState();
}

class _DropshipScreenState extends ConsumerState<DropshipScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final _q = TextEditingController();
  final _exploreQ = TextEditingController();
  final _url = TextEditingController();
  String _query = '';
  String _store = 'AMAZON';
  bool _exploring = false;
  bool _addingUrl = false;
  final Set<String> _addingUrls = {};
  List<Map<String, dynamic>> _hits = [];
  String? _exploreNote;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    _q.dispose();
    _exploreQ.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _runExplore() async {
    final q = _exploreQ.text.trim();
    if (q.isEmpty) return;
    setState(() {
      _exploring = true;
      _exploreNote = null;
    });
    try {
      final res = await ref.read(platformApiProvider).exploreDropship(
            query: q,
            store: _store,
          );
      final items = (res['items'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted) return;
      setState(() {
        _hits = items;
        _exploreNote = res['note']?.toString();
      });
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _exploring = false);
    }
  }

  Future<void> _addFromUrl(String url, {String? store}) async {
    final u = url.trim();
    if (u.isEmpty || _addingUrls.contains(u)) return;
    setState(() => _addingUrls.add(u));
    final s = ref.read(stringsProvider);
    try {
      await ref.read(platformApiProvider).addDropshipFromUrl(
            url: u,
            sourceStore: store,
          );
      ref.invalidate(dropshipProductsProvider(_query));
      if (mounted) {
        ApiErrors.showMessage(context, s.tr('dropship_added_ai'));
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _addingUrls.remove(u));
    }
  }

  Future<void> _pasteUrlAdd() async {
    final u = _url.text.trim();
    if (u.isEmpty) return;
    setState(() => _addingUrl = true);
    try {
      await _addFromUrl(u, store: _store);
      if (mounted) _url.clear();
    } finally {
      if (mounted) setState(() => _addingUrl = false);
    }
  }

  Future<void> _previewThenCreate({required bool ai}) async {
    final u = _url.text.trim();
    if (u.isEmpty) return;
    setState(() => _addingUrl = true);
    final s = ref.read(stringsProvider);
    try {
      final api = ref.read(platformApiProvider);
      final res = ai
          ? await api.importDropshipAi(url: u)
          : await api.importDropshipDraft(url: u);
      if (!mounted) return;

      final draft = Map<String, dynamic>.from(
        (res['draft'] as Map?) ?? res,
      );
      final localized = Map<String, dynamic>.from(
        (res['localized'] as Map?) ?? const {},
      );
      final name = '${localized['nameEn'] ?? draft['title'] ?? draft['name'] ?? u}';
      final price = (res['suggestedPriceIqd'] as num?)?.round() ??
          (draft['priceIqd'] as num?)?.round() ??
          0;
      final cost = (res['sourceCostIqd'] as num?)?.round() ??
          (draft['costIqd'] as num?)?.round();
      final image = '${draft['image'] ?? draft['imageUrl'] ?? ''}';
      final sourceUrl = '${draft['url'] ?? u}';
      final store = '${draft['store'] ?? _store}';

      final previewLines = <String>[
        name,
        sourceUrl,
        if (price > 0) '${s.tr('dropship_retail_price')}: $price IQD',
        if (cost != null) '${s.tr('dropship_source_cost')}: $cost IQD',
      ];
      final create = await showLaniConfirmSheet(
        context: context,
        title: s.tr('dropship_preview_title'),
        message: previewLines.join('\n'),
        confirmLabel: s.tr('dropship_create'),
        cancelLabel: s.tr('cancel'),
      );
      if (create != true || !mounted) return;

      await api.createDropshipProduct({
        'nameEn': name,
        'name': name,
        'nameCkb': ?localized['nameCkb'],
        'nameAr': ?localized['nameAr'],
        'retailPriceIqd': price > 0 ? price : 1000,
        'sourceCostIqd': ?cost,
        'sourceUrl': sourceUrl,
        'sourceStore': store,
        if (image.isNotEmpty) 'image': image,
        'dropshipStatus': 'READY',
        'autoLocalize': !ai,
      });
      ref.invalidate(dropshipProductsProvider(_query));
      if (mounted) {
        _url.clear();
        ApiErrors.showMessage(context, s.tr('dropship_created'));
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _addingUrl = false);
    }
  }

  Future<void> _manualCreate() async {
    final s = ref.read(stringsProvider);
    final name = TextEditingController();
    final price = TextEditingController();
    final url = TextEditingController();
    try {
      final ok = await showLaniSheet<bool>(
        context: context,
        title: s.tr('dropship_create'),
        expandBody: false,
        mainAxisMaxRatio: 0.55,
        builder: (ctx) {
          final bottom = laniSheetBottomInset(ctx, breath: 8);
          return Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LaniTextField(
                  controller: name,
                  label: s.tr('dropship_product_name'),
                ),
                const SizedBox(height: 8),
                LaniTextField(
                  controller: price,
                  label: s.tr('dropship_retail_price'),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 8),
                LaniTextField(
                  controller: url,
                  label: s.tr('dropship_source_url'),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: AdminPillButton(
                        label: s.tr('cancel'),
                        onPress: () => Navigator.pop(ctx, false),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: AdminPillButton(
                        filled: true,
                        label: s.tr('save'),
                        onPress: () => Navigator.pop(ctx, true),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      );
      if (ok != true || !mounted) return;
      final retail = int.tryParse(price.text.trim()) ?? 0;
      if (name.text.trim().isEmpty || retail <= 0) {
        ApiErrors.showMessage(context, s.tr('dropship_create_validation'));
        return;
      }
      await ref.read(platformApiProvider).createDropshipProduct({
        'name': name.text.trim(),
        'retailPriceIqd': retail,
        if (url.text.trim().isNotEmpty) 'sourceUrl': url.text.trim(),
        'sourceStore': _store,
        'dropshipStatus': 'READY',
      });
      ref.invalidate(dropshipProductsProvider(_query));
      if (mounted) {
        ApiErrors.showMessage(context, s.tr('dropship_created'));
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      name.dispose();
      price.dispose();
      url.dispose();
    }
  }

  Future<void> _repairTitlesBulk() async {
    final s = ref.read(stringsProvider);
    final jsonCtrl = TextEditingController();
    var dryRun = true;
    try {
      final ok = await showLaniSheet<bool>(
        context: context,
        title: s.tr('dropship_repair_titles'),
        expandBody: false,
        mainAxisMaxRatio: 0.72,
        builder: (ctx) {
          final bottom = laniSheetBottomInset(ctx, breath: 8);
          return StatefulBuilder(
            builder: (ctx, setLocal) {
              return Padding(
                padding: EdgeInsets.fromLTRB(16, 4, 16, bottom),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              s.tr('dropship_repair_titles_hint'),
                              style: TextStyle(
                                color: Theme.of(ctx).hintColor,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 12),
                            LaniTextField(
                              controller: jsonCtrl,
                              label: s.tr('dropship_repair_titles_json'),
                              maxLines: 8,
                            ),
                            const SizedBox(height: 12),
                            LaniFilterChip(
                              label: s.tr('dropship_repair_titles_dry'),
                              selected: dryRun,
                              onSelected: (_) =>
                                  setLocal(() => dryRun = !dryRun),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: AdminPillButton(
                            label: s.tr('cancel'),
                            onPress: () => Navigator.pop(ctx, false),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: AdminPillButton(
                            filled: true,
                            label: s.tr('dropship_repair_titles'),
                            onPress: () => Navigator.pop(ctx, true),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          );
        },
      );
      if (ok != true || !mounted) return;

      Map<String, dynamic> decoded;
      try {
        final raw = jsonDecode(jsonCtrl.text.trim());
        if (raw is! Map) {
          ApiErrors.showMessage(context, s.tr('dropship_repair_titles_invalid'));
          return;
        }
        decoded = Map<String, dynamic>.from(raw);
      } catch (_) {
        if (mounted) {
          ApiErrors.showMessage(context, s.tr('dropship_repair_titles_invalid'));
        }
        return;
      }

      final titles = <String, String>{};
      for (final e in decoded.entries) {
        final title = '${e.value}'.trim();
        if (title.isNotEmpty) titles[e.key.trim()] = title;
      }
      if (titles.isEmpty) {
        ApiErrors.showMessage(context, s.tr('dropship_repair_titles_invalid'));
        return;
      }

      final res = await ref.read(platformApiProvider).repairDropshipTitlesBulk(
            titles: titles,
            dryRun: dryRun,
          );
      if (!mounted) return;
      ref.invalidate(dropshipProductsProvider(_query));
      ApiErrors.showMessage(
        context,
        s.tr('dropship_repair_titles_done', {
          'matched': '${res['totalMatched'] ?? 0}',
          'updated': '${res['totalUpdated'] ?? 0}',
          'asins': '${res['asins'] ?? titles.length}',
        }),
      );
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      jsonCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final products = ref.watch(dropshipProductsProvider(_query));
    final jobs = ref.watch(dropshipJobsProvider);

    return AdminPage(
      title: s.tr('dropship'),
      onRefresh: () async {
        ref.invalidate(dropshipProductsProvider(_query));
        ref.invalidate(dropshipJobsProvider);
      },
      actions: [
        AdminHeaderAction(
          icon: const Icon(FLucideIcons.languages),
          tooltip: s.tr('dropship_repair_titles'),
          onPress: () async {
            await _repairTitlesBulk();
          },
        ),
        AdminHeaderAction(
          icon: const Icon(FLucideIcons.play),
          tooltip: s.tr('dropship_process_now'),
          onPress: () async {
            try {
              await ref.read(platformApiProvider).processDropshipQueue();
              ref.invalidate(dropshipJobsProvider);
              if (!context.mounted) return;
              ApiErrors.showMessage(context, s.tr('dropship_processed'));
            } catch (e) {
              if (!context.mounted) return;
              ApiErrors.showSnack(context, ref, e);
            }
          },
        ),
      ],
      child: Column(
        children: [
          TabBar(
            controller: _tabs,
            isScrollable: true,
            tabs: [
              Tab(text: s.tr('dropship_explore')),
              Tab(text: s.tr('dropship_catalog')),
              Tab(text: s.tr('dropship_jobs')),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _exploreTab(s),
                _catalogTab(s, products),
                _jobsTab(s, jobs),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _exploreTab(AsyncValue<AppStrings> s) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
            Text(
              s.tr('dropship_explore_hint'),
              style:
                  TextStyle(color: Theme.of(context).hintColor, height: 1.35),
            ),
            const SizedBox(height: 12),
            Text(
              s.tr('dropship_source_store'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            LaniChoiceGroup(
              children: [
                for (final store in const [
                  'AMAZON',
                  'EBAY',
                  'ALIEXPRESS',
                  'ALIBABA',
                  'OTHER',
                ])
                  LaniFilterChip(
                    label: switch (store) {
                      'AMAZON' => s.tr('dropship_store_amazon'),
                      'EBAY' => s.tr('dropship_store_ebay'),
                      'ALIEXPRESS' => s.tr('dropship_store_aliexpress'),
                      'ALIBABA' => s.tr('dropship_store_alibaba'),
                      _ => s.tr('dropship_store_other'),
                    },
                    selected: _store == store,
                    onSelected: (_) => setState(() => _store = store),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: LaniTextField(
                    controller: _exploreQ,
                    label: s.tr('dropship_explore_query'),
                    hint: s.tr('dropship_search_hint'),
                  ),
                ),
                const SizedBox(width: 8),
                AdminActionSlot(
                  child: LaniPrimaryButton(
                    expand: false,
                    label: _exploring ? '…' : s.tr('search'),
                    onPress: _exploring ? null : _runExplore,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              s.tr('dropship_or_paste_url'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 280,
                  child: LaniTextField(
                    controller: _url,
                    label: s.tr('dropship_source_url'),
                  ),
                ),
                AdminPillButton(
                  label: _addingUrl ? '…' : s.tr('dropship_preview'),
                  onPress:
                      _addingUrl ? null : () => _previewThenCreate(ai: false),
                ),
                AdminPillButton(
                  label: _addingUrl ? '…' : s.tr('dropship_preview_ai'),
                  onPress:
                      _addingUrl ? null : () => _previewThenCreate(ai: true),
                ),
                LaniPrimaryButton(
                  expand: false,
                  label: _addingUrl ? '…' : s.tr('dropship_add_ai'),
                  onPress: _addingUrl ? null : _pasteUrlAdd,
                ),
              ],
            ),
        if (_exploreNote != null && _exploreNote!.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            _exploreNote!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        const SizedBox(height: 12),
        if (_hits.isEmpty && !_exploring)
          Text(s.tr('dropship_explore_empty'))
        else
          LaniTgSection(
            margin: EdgeInsets.zero,
            children: [
              for (var i = 0; i < _hits.length; i++)
                Builder(
                  builder: (context) {
                    final h = _hits[i];
                    final url = '${h['url'] ?? ''}';
                    final busy = _addingUrls.contains(url);
                    return LaniFadeRise(
                      delay: Duration(milliseconds: 28 * i.clamp(0, 14)),
                      child: LaniTgCell(
                      title: '${h['title'] ?? url}',
                      subtitle:
                          '${h['store'] ?? ''} · ${h['priceHint'] ?? ''} ${h['currency'] ?? ''} · ${h['externalId'] ?? ''} · ${h['reason'] ?? ''}',
                      trailing: AdminActionSlot(
                        maxWidth: 160,
                        child: LaniPrimaryButton(
                          expand: false,
                          label: busy ? '…' : s.tr('dropship_add_ai'),
                          onPress: busy || url.isEmpty
                              ? null
                              : () {
                                  LaniMotion.lightHaptic();
                                  _addFromUrl(
                                    url,
                                    store: '${h['store'] ?? _store}',
                                  );
                                },
                        ),
                      ),
                      showDivider: i < _hits.length - 1,
                    ),
                    );
                  },
                ),
            ],
          ),
      ],
    );
  }

  Widget _catalogTab(
    AsyncValue<AppStrings> s,
    AsyncValue<List<Map<String, dynamic>>> products,
  ) {
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: LaniSearchField(
                controller: _q,
                hint: s.tr('search'),
                onChanged: (_) {},
                onSubmitted: (value) =>
                    setState(() => _query = value.trim()),
              ),
            ),
            const SizedBox(width: 8),
            AdminActionSlot(
              child: LaniPrimaryButton(
                expand: false,
                label: s.tr('dropship_create'),
                onPress: _manualCreate,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: AsyncBody(
            async: products,
            onRetry: () => ref.invalidate(dropshipProductsProvider(_query)),
            builder: (items) {
              if (items.isEmpty) {
                return Center(child: Text(s.tr('empty')));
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
                              final p = items[i];
                              final paused =
                                  '${p['dropshipStatus']}'.toUpperCase() ==
                                      'PAUSED';
                              return LaniFadeRise(
                                key: ValueKey('ds-cat-${p['id']}'),
                                delay: Duration(
                                  milliseconds: 28 * i.clamp(0, 14),
                                ),
                                child: LaniTgCell(
                                title:
                                    '${p['nameEn'] ?? p['nameCkb'] ?? p['id']}',
                                subtitle:
                                    '${p['sourceStore'] ?? ''} · '
                                    '${p['sourceExternalId'] ?? p['sourceUrl'] ?? ''} · '
                                    '${s.tr('amount_iqd_value', {'amount': '${p['retailPrice'] ?? ''}'})} · '
                                    '${dropshipStatusLabel(s, '${p['dropshipStatus'] ?? ''}')}',
                                trailing: LaniSpringTap(
                                  onTap: () async {
                                    LaniMotion.lightHaptic();
                                    try {
                                      await ref
                                          .read(platformApiProvider)
                                          .updateDropshipProduct(
                                        '${p['id']}',
                                        {
                                          'fulfillmentMode': 'DROPSHIP',
                                          'dropshipStatus':
                                              paused ? 'READY' : 'PAUSED',
                                          'sourceStore': p['sourceStore'],
                                          'sourceUrl': p['sourceUrl'],
                                          'sourceExternalId':
                                              p['sourceExternalId'],
                                        },
                                      );
                                      ref.invalidate(
                                        dropshipProductsProvider(_query),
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
                                      paused
                                          ? s.tr('dropship_resume')
                                          : s.tr('dropship_pause'),
                                      style: const TextStyle(
                                        color: LaniStaff.primary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                                showDivider: i < items.length - 1,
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
    );
  }

  Widget _jobsTab(
    AsyncValue<AppStrings> s,
    AsyncValue<List<Map<String, dynamic>>> jobs,
  ) {
    return AsyncBody(
      async: jobs,
      onRetry: () => ref.invalidate(dropshipJobsProvider),
      builder: (items) {
        if (items.isEmpty) {
          return Center(child: Text(s.tr('empty')));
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
                        final j = items[i];
                        final status = '${j['status'] ?? ''}';
                        final product = j['product'] is Map
                            ? Map<String, dynamic>.from(j['product'] as Map)
                            : <String, dynamic>{};
                        final order = j['order'] is Map
                            ? Map<String, dynamic>.from(j['order'] as Map)
                            : <String, dynamic>{};
                        final orderId =
                            '${order['id'] ?? j['orderId'] ?? ''}';
                        final shortOrder = orderId.length > 8
                            ? orderId.substring(0, 8)
                            : orderId;
                        return LaniTgCell(
                          title:
                              '${product['nameEn'] ?? product['nameCkb'] ?? j['sourceExternalId'] ?? j['id']}',
                          subtitle: [
                            dropshipJobStatusLabel(s, status),
                            if (shortOrder.isNotEmpty)
                              s.softMin(
                                'dropship_order_ref',
                                'Order #$shortOrder',
                                {'id': shortOrder},
                              ),
                            '${j['lastError'] ?? j['externalOrderId'] ?? ''}',
                          ].where((e) => e.toString().isNotEmpty).join(' · '),
                          trailing: status == 'FAILED'
                              ? LaniSpringTap(
                                  onTap: () async {
                                    LaniMotion.lightHaptic();
                                    try {
                                      await ref
                                          .read(platformApiProvider)
                                          .retryDropshipJob('${j['id']}');
                                      ref.invalidate(dropshipJobsProvider);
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
                                      s.tr('dropship_retry'),
                                      style: const TextStyle(
                                        color: LaniStaff.primary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                )
                              : null,
                          showDivider: i < items.length - 1,
                        );
                      },
                    ),
              ],
            ),
          ],
        );
      },
    );
  }
}
