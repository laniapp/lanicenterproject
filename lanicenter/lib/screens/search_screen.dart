// File: lib/screens/search_screen.dart
import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/core/utils/responsive.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/category.dart';
import 'package:lanicenter/models/product.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/core/utils/search_hints.dart';
import 'package:lanicenter/services/marketplace_api.dart';
import 'package:lanicenter/services/recent_search_service.dart';
import 'package:lanicenter/services/telemetry.dart';
import 'package:lanicenter/widgets/ai/ask_lani_suggest.dart';
import 'package:lanicenter/widgets/filter_bottom_sheet.dart';
import 'package:lanicenter/widgets/home/catalog_grid.dart';
import 'package:lanicenter/widgets/profile/subscription_card.dart';
import 'package:lanicenter/widgets/search/search_discover_section.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';
import 'package:lanicenter/widgets/state_views.dart';
import 'package:lanicenter/widgets/variations_quantity_sheet.dart';

/// Dedicated search page — home never hosts an editable search field.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, this.initialQuery});

  final String? initialQuery;

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  final _recentSvc = RecentSearchService();
  bool _aiSearching = false;
  String _mode = '';
  String _rewritten = '';
  List<String> _recent = const [];
  List<String> _suggestions = const [];
  Timer? _debounce;
  CancelToken? _cancel;
  int _gen = 0;
  bool _searchFailed = false;

  @override
  void initState() {
    super.initState();
    final q0 = (widget.initialQuery ?? '').trim();
    if (q0.isNotEmpty) _ctrl.text = q0;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final recent = await _recentSvc.load();
      if (!mounted) return;
      // Idle suggestions from category names (AI chips load after typing 2+ chars).
      final cats = ref.read(categoriesProvider).valueOrNull ?? const [];
      final lang = ref.read(localeProvider);
      final fromCats = flattenLeafCategories(cats)
          .map((c) => c.localizedName(lang).trim())
          .where((n) => n.length >= 2)
          .take(8)
          .toList();
      if (!mounted) return;
      setState(() {
        _recent = recent;
        if (_suggestions.isEmpty && fromCats.isNotEmpty) {
          _suggestions = fromCats;
        }
      });
      // Focus once after idle frame.
      // Do not also set autofocus on the field (double-focus races Gboard).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _focus.requestFocus();
      });
      if (q0.length >= 2) unawaited(_runAiSearch(q0, remember: false));
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _cancel?.cancel('dispose');
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _imageSearch() async {
    final s = ref.read(stringsProvider);
    final source = await showLaniOptionSheet<ImageSource>(
      context: context,
      title: s.tr('image_search'),
      options: [
        (value: ImageSource.camera, label: s.tr('image_search_camera')),
        (value: ImageSource.gallery, label: s.tr('image_search_gallery')),
      ],
    );
    if (source == null || !mounted) return;
    try {
      final shot = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1280,
        imageQuality: 75,
      );
      if (shot == null) return;
      setState(() => _aiSearching = true);
      final bytes = await shot.readAsBytes();
      final b64 = base64Encode(bytes);
      final data = await MarketplaceApi(
        ref.read(apiClientProvider).dio,
      ).imageSearch(imageBase64: b64);
      final raw = data['items'] as List? ?? const [];
      final products = raw
          .whereType<Map>()
          .map((e) => Product.fromMini(Map<String, dynamic>.from(e)))
          .where((p) => p.id.isNotEmpty)
          .toList();
      if (!mounted) return;
      setState(() {
        _aiSearching = false;
        _mode = 'visual';
      });
      if (products.isEmpty) {
        final key = data['errorKey']?.toString() ?? '';
        showLaniErrorToast(
          context,
          s.tr(key.isNotEmpty ? key : 'err_image_search_index'),
        );
        return;
      }
      unawaited(
        Telemetry.instance.logEvent('image_search', {'count': products.length}),
      );
      if (!mounted) return;
      // Drive the normal search grid (stable ProductCards) — avoid broken overlay lists.
      _ctrl.clear();
      ref
          .read(filterProvider.notifier)
          .setAiResult(
            query: s.tr('image_search'),
            ids: products.map((p) => p.id).toList(growable: false),
          );
      _focus.unfocus();
    } catch (e) {
      if (!mounted) return;
      setState(() => _aiSearching = false);
      final denied = e is DioException && e.response?.statusCode == 403;
      if (denied) {
        if (!mounted) return;
        await showSubscriptionPlans(context, ref);
        return;
      }
      showLaniErrorToast(context, ApiErrors.message(e, s.valueOrNull));
    }
  }

  Future<void> _clearAll() async {
    _debounce?.cancel();
    _cancel?.cancel('cleared');
    _cancel = null;
    _ctrl.clear();
    ref.read(filterProvider.notifier).setQuery('');
    setState(() {
      _aiSearching = false;
      _mode = '';
      _rewritten = '';
      _suggestions = const [];
    });
    _focus.requestFocus();
  }

  Future<void> _clearRecents() async {
    await _recentSvc.clear();
    if (mounted) setState(() => _recent = const []);
  }

  Future<void> _remember(String raw) async {
    final next = await _recentSvc.add(raw);
    if (mounted) setState(() => _recent = next);
  }

  void _onChanged(String raw) {
    _debounce?.cancel();
    final q = raw.trim();
    if (q.length < 2) {
      _cancel?.cancel('short');
      _cancel = null;
      ref.read(filterProvider.notifier).setQuery(q);
      setState(() {
        _aiSearching = false;
        _searchFailed = false;
        _mode = '';
        _rewritten = '';
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 180), () {
      unawaited(_runAiSearch(q, remember: false));
    });
  }

  Future<void> _runAiSearch(String raw, {bool remember = true}) async {
    final q = raw.trim();
    if (q.length < 2) {
      ref.read(filterProvider.notifier).setQuery(q);
      return;
    }
    if (remember) await _remember(q);

    _cancel?.cancel('superseded');
    final token = CancelToken();
    _cancel = token;
    final gen = ++_gen;

    if (mounted) {
      setState(() {
        _aiSearching = true;
        _searchFailed = false;
      });
    }
    // Keep prior catalog under the spinner — clearing ids to [] made
    // CatalogGrid flash "no results" over / after a working search (video).
    try {
      final result = await ref
          .read(catalogServiceProvider)
          .aiSearch(q, cancelToken: token);
      if (!mounted || gen != _gen || token.isCancelled) return;
      ref
          .read(filterProvider.notifier)
          .setAiResult(query: q, ids: result.productIds, related: false);
      setState(() {
        _mode = result.mode;
        _rewritten = result.rewrittenQuery;
        // Keep AI suggestions for empty-result follow-ups; idle chips stay separate.
        if (result.suggestions.isNotEmpty) {
          _suggestions = result.suggestions;
        }
      });
      unawaited(
        Telemetry.instance.logEvent('ai_search', {
          'mode': result.mode,
          'n': result.productIds.length,
          'tookMs': result.tookMs,
          'qLen': q.length,
          'page': 'search',
        }),
      );
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel || !mounted || gen != _gen) return;
      setState(() => _searchFailed = true);
    } catch (_) {
      if (!mounted || gen != _gen) return;
      setState(() => _searchFailed = true);
    } finally {
      if (mounted && gen == _gen) setState(() => _aiSearching = false);
    }
  }

  Future<void> _addToCart(Product product) async {
    final s = ref.read(stringsProvider);
    if (!product.isAvailable || !product.inStock) {
      if (!mounted) return;
      showLaniErrorToast(context, s.tr('err_out_of_stock'));
      return;
    }
    if (product.variants.length > 1) {
      await showVariationsQuantitySheet(context, product: product);
      return;
    }
    final lang = ref.read(localeProvider);
    try {
      await ref
          .read(cartProvider.notifier)
          .add(product, variantId: product.findVariant()?.id);
      if (!mounted) return;
      HapticFeedback.lightImpact();
      showLaniToast(
        context,
        title: s.tr('added_to_cart', {'name': product.localizedName(lang)}),
        description: s.tr('open_cart'),
      );
    } catch (e) {
      if (!mounted) return;
      showLaniErrorToast(context, ApiErrors.message(e, s.valueOrNull));
    }
  }

  void _applySuggestion(String q) {
    _ctrl.text = q;
    _ctrl.selection = TextSelection.collapsed(offset: q.length);
    _debounce?.cancel();
    unawaited(_runAiSearch(q, remember: true));
  }

  Future<void> _popHome() async {
    // Leaving search restores the home feed (no crushed keyboard gap).
    ref.read(filterProvider.notifier).setQuery('');
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  String _modeLabel(AsyncValue<AppStrings> s) {
    switch (_mode) {
      case 'exact':
        return s.tr('search_mode_exact');
      case 'hybrid':
        return s.tr('search_mode_smart');
      case 'fuzzy':
        return s.tr('search_mode_fuzzy');
      case 'keyword':
        return s.tr('search_mode_keyword');
      case 'empty':
        return s.tr('search_mode_empty');
      case 'visual':
        return s.tr('image_search');
      default:
        return s.tr('search_mode_smart');
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = Responsive.pagePadding(context);
    final cols = Responsive.productColumns(context);
    final catalog = ref.watch(catalogFeedProvider);
    final filter = ref.watch(filterProvider);
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    final cats = ref.watch(categoriesProvider).valueOrNull ?? const [];
    final topCats = flattenLeafCategories(cats).take(10).toList();
    final kb = MediaQuery.viewInsetsOf(context).bottom;
    final searching = filter.searchActive || _aiSearching;
    final showIdle =
        !searching && _ctrl.text.trim().length < 2 && !_aiSearching;
    final resultTotal = catalog.valueOrNull?.total ?? 0;
    final showResultsChrome = !showIdle && !_aiSearching;
    final allCatSelected =
        filter.categoryId == null &&
        (filter.category == null || filter.category!.trim().isEmpty);
    final cartCount = ref.watch(cartProvider).valueOrNull?.itemCount ?? 0;

    return PopScope(
      // Never allow a naked system-pop to kill the app from Search.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        unawaited(_popHome());
      },
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        backgroundColor: LaniColors.canvasOf(context),
        appBar: LaniCompactBar.of(
          context,
          title: s.tr('search_page_title'),
          onBack: () => unawaited(_popHome()),
          actions: [
            LaniBarIcon(
              tooltip: s.tr('image_search'),
              icon: FLucideIcons.camera,
              onTap: _aiSearching ? null : () => unawaited(_imageSearch()),
            ),
            LaniBarIcon(
              tooltip: s.tr('cart_title'),
              onTap: () => context.go('/cart'),
              child: LaniCountBadge(
                count: cartCount,
                child: Icon(
                  FLucideIcons.shoppingBag,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
            LaniBarIcon(
              tooltip: s.tr('filters'),
              onTap: () => unawaited(showFilterBottomSheet(context)),
              child: LaniCountBadge(
                dot: filter.hasActiveFilters && !filter.searchActive,
                child: Icon(FLucideIcons.listFilter, color: LaniColors.primary),
              ),
            ),
          ],
        ),
        body: Column(
          children: [
            LaniPopIn(
              duration: LaniMotion.normal,
              beginScale: 0.96,
              offset: 0.02,
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, 2, pad, 10),
                child: _SearchField(
                  controller: _ctrl,
                  focusNode: _focus,
                  hintText: SearchHints.forFilter(s, filter),
                  searching: _aiSearching,
                  onChanged: _onChanged,
                  onClear: _clearAll,
                  onSubmitted: (v) {
                    _debounce?.cancel();
                    unawaited(_runAiSearch(v, remember: true));
                  },
                ),
              ),
            ),
            AskLaniSuggest(
              suggestionKey: _ctrl.text.trim().length >= 2
                  ? 'ask_suggest_search_q'
                  : 'ask_suggest_search',
              vars: _ctrl.text.trim().length >= 2
                  ? {'query': askLaniClip(_ctrl.text)}
                  : null,
              padding: EdgeInsetsDirectional.fromSTEB(pad, 0, pad, 8),
            ),
            if (showIdle)
              Padding(
                padding: EdgeInsets.fromLTRB(pad, 0, pad, 8),
                child: Text(
                  s.tr('search_page_hint'),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 13.5,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            if (!showIdle && topCats.isNotEmpty)
              SizedBox(
                // Extra height so Kurdish chip glyphs are not clipped.
                height: 52,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(horizontal: pad),
                  children: [
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: LaniFilterChip(
                        label: s.tr('chip_all_products'),
                        selected: allCatSelected,
                        onSelected: (_) {
                          HapticFeedback.selectionClick();
                          ref
                              .read(filterProvider.notifier)
                              .setCategorySelection(name: null, id: null);
                          context.push('/browse');
                        },
                      ),
                    ),
                    for (final c in topCats)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: LaniFilterChip(
                          label: c.localizedName(lang),
                          selected:
                              filter.categoryId == c.id ||
                              (filter.categoryId == null &&
                                  (filter.category == c.name ||
                                      filter.category == c.nameEn ||
                                      filter.category ==
                                          c.localizedName(lang))),
                          onSelected: (_) {
                            HapticFeedback.selectionClick();
                            final name = c.localizedName(lang);
                            ref
                                .read(filterProvider.notifier)
                                .setCategorySelection(name: name, id: c.id);
                            context.push(
                              Uri(
                                path: '/browse',
                                queryParameters: {
                                  'categoryId': c.id,
                                  'name': name,
                                },
                              ).toString(),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            if (_mode.isNotEmpty &&
                (_mode == 'visual' || _ctrl.text.trim().length >= 2))
              Padding(
                padding: EdgeInsets.fromLTRB(pad, 0, pad, 6),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: LaniSurfaces.chipM3(
                        Theme.of(context).colorScheme,
                        selected: true,
                      ),
                      child: Text(
                        _modeLabel(s),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                    if (_rewritten.isNotEmpty &&
                        _rewritten.toLowerCase() !=
                            _ctrl.text.trim().toLowerCase()) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.tr('search_understood_as', {'q': _rewritten}),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            if (showResultsChrome && resultTotal > 0)
              Padding(
                padding: EdgeInsets.fromLTRB(pad, 0, pad, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.tr('search_result_count', {'count': '$resultTotal'}),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    LaniTapScale(
                      onTap: () async {
                        LaniMotion.lightHaptic();
                        await showFilterBottomSheet(context);
                      },
                      child: LaniMenuChip(
                        label: s.tr('filters'),
                        leading: Icon(FLucideIcons.listFilter),
                      ),
                    ),
                  ],
                ),
              ),
            // AI follow-up chips live in the Column (not the sliver tree) so
            // suggestion updates never deactivate scroll Elements.
            if (!showIdle && _suggestions.isNotEmpty)
              Padding(
                padding: EdgeInsets.fromLTRB(pad, 0, pad, 8),
                child: SizedBox(
                  height: 40,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final q in _suggestions)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: LaniFilterChip(
                            label: q,
                            selected: false,
                            avatar: Icon(FLucideIcons.sparkles, size: 16),
                            onSelected: (_) => _applySuggestion(q),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // Avoid SliverFillRemaining — CatalogGridSlivers uses fixed
                  // height fills; keep a stable scroll key (idle|ai|results).
                  // Keep the fill inside the visible area when the keyboard is open.
                  final fillH = constraints.maxHeight.clamp(0.0, 900.0);
                  final scrollKey = showIdle
                      ? 'idle'
                      : _aiSearching
                      ? 'ai'
                      : 'results';
                  return laniSwitchChild(
                    switchKey: scrollKey,
                    duration: LaniMotion.normal,
                    child: CustomScrollView(
                      key: ValueKey<String>(scrollKey),
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      slivers: [
                        if (showIdle && _recent.isNotEmpty)
                          SliverToBoxAdapter(
                            child: LaniPopIn(
                              duration: LaniMotion.normal,
                              beginScale: 0.97,
                              offset: 0.02,
                              child: Padding(
                                padding: EdgeInsets.fromLTRB(pad, 8, pad, 4),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        s.softMin(
                                          'recent_searches',
                                          s.tr('recent_searches'),
                                        ),
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    LaniLiquidPress(
                                      onTap: _clearRecents,
                                      child: Padding(
                                        padding: const EdgeInsets.all(6),
                                        child: Icon(
                                          FLucideIcons.trash2,
                                          size: 18,
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        if (showIdle && _recent.isNotEmpty)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(pad, 0, pad, 12),
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (var i = 0; i < _recent.length; i++)
                                    LaniPopIn(
                                      delay: Duration(
                                        milliseconds: 30 + i * 40,
                                      ),
                                      duration: LaniMotion.fast,
                                      beginScale: 0.88,
                                      offset: 0.04,
                                      child: LaniFilterChip(
                                        label: _recent[i],
                                        selected: false,
                                        onSelected: (_) =>
                                            _applySuggestion(_recent[i]),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        if (showIdle)
                          SliverToBoxAdapter(
                            child: SearchDiscoverSection(
                              onQuery: _applySuggestion,
                            ),
                          ),
                        if (_aiSearching)
                          SliverToBoxAdapter(
                            child: SizedBox(
                              height: fillH,
                              child: Padding(
                                padding: EdgeInsets.all(pad),
                                child: ProductGridShimmer(columns: cols),
                              ),
                            ),
                          )
                        else if (_searchFailed)
                          SliverToBoxAdapter(
                            child: SizedBox(
                              height: fillH,
                              child: AppErrorView(
                                message: s.tr('search_unavailable'),
                                retryLabel: s.tr('retry'),
                                onRetry: () => unawaited(
                                  _runAiSearch(_ctrl.text, remember: false),
                                ),
                              ),
                            ),
                          )
                        else if (!showIdle)
                          ...CatalogGridSlivers.build(
                            context: context,
                            ref: ref,
                            catalog: catalog,
                            pad: pad,
                            cols: cols,
                            lang: lang,
                            s: s,
                            onClearSearch: _clearAll,
                            onAddToCart: _addToCart,
                            showResultCount: false,
                            fillHeight: fillH,
                          ),
                        SliverToBoxAdapter(child: SizedBox(height: 24 + kb)),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.focusNode,
    required this.hintText,
    required this.onSubmitted,
    required this.onChanged,
    required this.onClear,
    this.searching = false,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hintText;
  final ValueChanged<String> onSubmitted;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final bool searching;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller, focusNode]),
      builder: (context, _) {
        final hasText = controller.text.isNotEmpty;
        Widget? suffix;
        if (searching) {
          suffix = const SizedBox(
            width: 18,
            height: 18,
            child: FCircularProgress(size: .sm),
          );
        } else if (hasText) {
          suffix = LaniLiquidPress(
            onTap: onClear,
            child: Icon(
              FLucideIcons.x,
              size: 18,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          );
        }
        return LaniSearchField(
          hint: hintText,
          controller: controller,
          focusNode: focusNode,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          suffixIcon: suffix,
        );
      },
    );
  }
}
