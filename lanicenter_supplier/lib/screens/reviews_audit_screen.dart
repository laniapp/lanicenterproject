import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/utils/audit_action_describe.dart';
import 'package:lanicenter_supplier/widgets/async_body.dart';
import 'package:lanicenter_supplier/widgets/seller_top_bar.dart';

final reviewsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  return ref.watch(sellerApiProvider).listSellerReviews();
});

final reviewSearchProvider = StateProvider.autoDispose<String>((_) => '');

class ReviewsScreen extends ConsumerWidget {
  const ReviewsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(reviewsProvider);
    final query = ref.watch(reviewSearchProvider).trim().toLowerCase();
    return FScaffold(
      header: SellerTopBar(
        showBack: true,
        title: strings.tr('reviews'),
      ),
      childPad: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: LaniSearchField(
              hint: strings.tr('search'),
              onChanged: (v) =>
                  ref.read(reviewSearchProvider.notifier).state = v,
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: LaniColors.primary,
              onRefresh: () async => ref.invalidate(reviewsProvider),
              child: AsyncBody(
                async: async,
                onRetry: () => ref.invalidate(reviewsProvider),
                builder: (items) {
                  final filtered = query.isEmpty
                      ? items
                      : items.where((r) {
                          final buyer =
                              '${r['buyerName'] ?? ''}'.toLowerCase();
                          final comment =
                              '${r['comment'] ?? ''}'.toLowerCase();
                          final product =
                              '${r['productName'] ?? r['product'] ?? ''}'
                                  .toLowerCase();
                          return buyer.contains(query) ||
                              comment.contains(query) ||
                              product.contains(query);
                        }).toList();
                  if (filtered.isEmpty) {
                    return EmptyState(
                      messageKey: query.isEmpty
                          ? 'reviews_empty'
                          : 'empty',
                      icon: FLucideIcons.star,
                      lottie: LaniLottieAsset.emptyBox,
                    );
                  }
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    children: [
                      LaniTgSection(
                          margin: EdgeInsets.zero,
                          children: [
                            for (var i = 0; i < filtered.length; i++)
                              LaniTgCell(
                                title: '${filtered[i]['buyerName'] ?? ''}',
                                subtitle:
                                    '${filtered[i]['comment'] ?? ''} · ★ ${filtered[i]['rating'] ?? ''}',
                                leading: Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: laniToneBg(LaniTone.warning),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    FLucideIcons.star,
                                    color: laniToneFg(LaniTone.warning),
                                    size: 20,
                                  ),
                                ),
                                showDivider: i < filtered.length - 1,
                              ),
                          ],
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

class AuditLogsScreen extends ConsumerStatefulWidget {
  const AuditLogsScreen({super.key});

  @override
  ConsumerState<AuditLogsScreen> createState() => _AuditLogsScreenState();
}

class _AuditLogsScreenState extends ConsumerState<AuditLogsScreen> {
  static const _kinds = [
    ('ALL', 'audit_kind_all'),
    ('LOGIN', 'audit_kind_login'),
    ('ORDERS', 'audit_kind_orders'),
    ('PRODUCTS', 'audit_kind_products'),
    ('CATEGORIES', 'audit_kind_categories'),
    ('TEAM', 'audit_kind_team'),
    ('SETTINGS', 'audit_kind_settings'),
    ('SECURITY', 'audit_kind_security'),
  ];

  static const _sorts = [
    ('timestamp:desc', 'sort_newest'),
    ('timestamp:asc', 'sort_oldest'),
    ('actorName:asc', 'audit_sort_user'),
    ('action:asc', 'audit_sort_action'),
  ];

  static const _pageSizes = [10, 25, 50];

  final _items = <Map<String, dynamic>>[];
  var _page = 1;
  var _pageSize = 10;
  var _totalPages = 1;
  var _kind = 'ALL';
  var _sort = 'timestamp:desc';
  var _search = '';
  var _loading = false;
  String? _error;
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }

  Future<void> _reload({int page = 1}) async {
    setState(() {
      _loading = true;
      _error = null;
      _page = page;
    });
    try {
      final result = await ref.read(sellerApiProvider).listAuditLogsPage(
            page: page,
            pageSize: _pageSize,
            kind: _kind,
            search: _search,
            sort: _sort,
          );
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(result.items);
        _totalPages = result.totalPages.clamp(1, 1 << 20);
        _page = result.page;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = ApiErrors.message(e, ref.read(stringsProvider).valueOrNull);
        _loading = false;
      });
    }
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      final next = value.trim();
      if (next == _search) return;
      _search = next;
      _reload();
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final appStrings = strings.valueOrNull ?? AppStrings(const {}, AppLang.ckb);
    final describe = AuditActionDescribe(appStrings);
    final title = strings.tr('title_audit');
    final titleResolved =
        title == 'title_audit' ? strings.tr('audit_logs') : title;

    return FScaffold(
      header: SellerTopBar(
        showBack: true,
        title: titleResolved,
      ),
      childPad: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text(
              strings.tr('audit_lead'),
              style: TextStyle(
                color: LaniColors.textSecondary,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              children: [
                LaniSearchField(
                  hint: strings.tr('ph_audit_search'),
                  onChanged: _onSearchChanged,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: LaniTapScale(
                        onTap: () async {
                          final next = await showLaniOptionSheet<String>(
                            context: context,
                            title: strings.tr('audit_kind_all'),
                            selected: _kind,
                            options: [
                              for (final k in _kinds)
                                (value: k.$1, label: strings.tr(k.$2)),
                            ],
                          );
                          if (next == null || next == _kind) return;
                          setState(() => _kind = next);
                          _reload();
                        },
                        child: LaniMenuChip(
                          label: strings.tr(
                            _kinds
                                .firstWhere(
                                  (k) => k.$1 == _kind,
                                  orElse: () => _kinds.first,
                                )
                                .$2,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: LaniTapScale(
                        onTap: () async {
                          final next = await showLaniOptionSheet<String>(
                            context: context,
                            title: strings.tr('sort_by'),
                            selected: _sort,
                            options: [
                              for (final k in _sorts)
                                (value: k.$1, label: strings.tr(k.$2)),
                            ],
                          );
                          if (next == null || next == _sort) return;
                          setState(() => _sort = next);
                          _reload();
                        },
                        child: LaniMenuChip(
                          label: strings.tr(
                            _sorts
                                .firstWhere(
                                  (k) => k.$1 == _sort,
                                  orElse: () => _sorts.first,
                                )
                                .$2,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    LaniTapScale(
                      onTap: () async {
                        final next = await showLaniOptionSheet<int>(
                          context: context,
                          title: strings.tr('page_size'),
                          selected: _pageSize,
                          options: [
                            for (final n in _pageSizes)
                              (value: n, label: '$n'),
                          ],
                        );
                        if (next == null || next == _pageSize) return;
                        setState(() => _pageSize = next);
                        _reload();
                      },
                      child: LaniMenuChip(label: '$_pageSize'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: LaniColors.primary,
              onRefresh: () => _reload(page: _page),
              child: _loading
                  ? ListView(
                      children: [
                        const SizedBox(height: 120),
                        Center(
                          child: CircularProgressIndicator(
                            color: LaniColors.primary,
                          ),
                        ),
                      ],
                    )
                  : _error != null
                      ? ListView(
                          children: [
                            const SizedBox(height: 48),
                            LaniErrorBody(
                              message: _error!,
                              retryLabel: strings.tr('retry'),
                              onRetry: () => _reload(page: _page),
                            ),
                          ],
                        )
                      : _items.isEmpty
                          ? ListView(
                              children: [
                                const SizedBox(height: 80),
                                Center(
                                  child: Text(
                                    strings.tr('audit_empty'),
                                    style: TextStyle(
                                      color: LaniColors.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : ListView(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 4, 16, 16),
                              children: [
                                LaniTgSection(
                                    margin: EdgeInsets.zero,
                                    children: [
                                      for (var i = 0; i < _items.length; i++)
                                        Builder(
                                          builder: (context) {
                                            final r = _items[i];
                                            final who =
                                                '${r['actorName'] ?? ''}'.trim();
                                            final email =
                                                '${r['actorEmail'] ?? ''}'
                                                    .trim();
                                            final whoLabel = who.isNotEmpty
                                                ? who
                                                : strings.tr(
                                                    'audit_unknown_user',
                                                  );
                                            final what = describe.describe(r);
                                            final when = describe.formatWhen(
                                              r['timestamp'] ??
                                                  r['createdAt'],
                                            );
                                            final loc =
                                                '${r['location'] ?? ''}'.trim();
                                            final ip =
                                                '${r['ipAddress'] ?? r['ip'] ?? ''}'
                                                    .trim();
                                            final where = [
                                              if (loc.isNotEmpty) loc,
                                              if (ip.isNotEmpty) ip,
                                            ].join(' · ');
                                            return LaniTgCell(
                                              title: whoLabel,
                                              subtitle: [
                                                if (email.isNotEmpty) email,
                                                what,
                                                when,
                                                if (where.isNotEmpty) where,
                                              ]
                                                  .where((e) => e.isNotEmpty)
                                                  .join(' · '),
                                              leading: Container(
                                                width: 40,
                                                height: 40,
                                                decoration: BoxDecoration(
                                                  color: laniToneBg(
                                                    LaniTone.muted,
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                ),
                                                child: Icon(
                                                  FLucideIcons.history,
                                                  color: laniToneFg(
                                                    LaniTone.muted,
                                                  ),
                                                  size: 20,
                                                ),
                                              ),
                                              showDivider:
                                                  i < _items.length - 1,
                                            );
                                          },
                                        ),
                                    ],
                                  ),
                              ],
                            ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: LaniOutlineButton(
                      label: strings.tr('btn_prev') == 'btn_prev'
                          ? strings.tr('prev_page')
                          : strings.tr('btn_prev'),
                      onPress: (!_loading && _page > 1)
                          ? () => _reload(page: _page - 1)
                          : null,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      strings.tr('page_of', {
                        'page': '$_page',
                        'total': '$_totalPages',
                      }),
                      style: TextStyle(
                        color: LaniColors.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  Expanded(
                    child: LaniOutlineButton(
                      label: strings.tr('btn_next') == 'btn_next'
                          ? strings.tr('next_page')
                          : strings.tr('btn_next'),
                      onPress: (!_loading && _page < _totalPages)
                          ? () => _reload(page: _page + 1)
                          : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

