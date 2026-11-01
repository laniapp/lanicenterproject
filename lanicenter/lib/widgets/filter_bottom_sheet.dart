// File: lib/widgets/filter_bottom_sheet.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/app_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/color_labels.dart';
import 'package:lanicenter/core/utils/formatters.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/category.dart';
import 'package:lanicenter/models/product_filter.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/widgets/native_glass/lani_liquid_glass_gate.dart';
import 'package:lanicenter/widgets/native_glass/liquid_glass_channel.dart';

Future<void> showFilterBottomSheet(BuildContext context) async {
  // Capture route while we are still under GoRouter — the sheet modal
  // context often cannot resolve [GoRouterState.of].
  String loc = '/browse';
  try {
    loc = GoRouterState.of(context).uri.path;
  } catch (_) {
    try {
      loc = GoRouter.of(context).routeInformationProvider.value.uri.path;
    } catch (_) {}
  }
  if (LaniLiquidGlassGate.useRealAppleGlass && LiquidGlassChannel.isIos) {
    await LiquidGlassChannel.preferGlassSheetChrome();
  }
  if (!context.mounted) return;
  return showLaniSheet(
    context: context,
    mainAxisMaxRatio: 0.92,
    framed: true,
    expandBody: true,
    useSafeArea: true,
    builder: (ctx) => FilterBottomSheet(hostPath: loc),
  );
}

class FilterBottomSheet extends ConsumerStatefulWidget {
  const FilterBottomSheet({super.key, this.hostPath = '/browse'});

  /// Path of the screen that opened this sheet (for post-apply navigation).
  final String hostPath;

  @override
  ConsumerState<FilterBottomSheet> createState() => _FilterBottomSheetState();
}

class _FilterBottomSheetState extends ConsumerState<FilterBottomSheet> {
  static const double _priceMax = 1000000;

  late ProductFilter _draft;
  late RangeValues _price;
  late final TextEditingController _minCtrl;
  late final TextEditingController _maxCtrl;

  static const _swatches = <String, Color>{
    'Black': Color(0xFF1A1A1A),
    'White': Color(0xFFF5F5F5),
    'Grey': Color(0xFF9E9E9E),
    'Brown': Color(0xFF8B5E3C),
    'Beige': Color(0xFFD7C4A8),
    'Green': Color(0xFF2D5A4A),
    'Blue': Color(0xFF3B5B8C),
    'Navy': Color(0xFF1B2A4A),
    'Red': Color(0xFFB42318),
    'Pink': Color(0xFFE8A0BF),
    'Gold': Color(0xFFC4A574),
    'Silver': Color(0xFFC0C0C0),
    'Yellow': Color(0xFFE8C547),
    'Orange': Color(0xFFE07A3D),
    'Purple': Color(0xFF6B4C9A),
    'Cream': Color(0xFFF5E6C8),
  };

  static const _quickPrices = <(double, double, String)>[
    (0, 50000, '0 – 50K'),
    (50000, 200000, '50K – 200K'),
    (200000, 500000, '200K – 500K'),
    (500000, 1000000, '500K – 1M'),
  ];

  /// Keep Latin/number ranges visually LTR inside RTL UI.
  String _ltrLabel(String raw) => '\u2066$raw\u2069';

  @override
  void initState() {
    super.initState();
    _draft = ref.read(filterProvider);
    _price = RangeValues(
      (_draft.minPrice ?? 0).clamp(0, _priceMax).toDouble(),
      (_draft.maxPrice ?? _priceMax).clamp(0, _priceMax).toDouble(),
    );
    if (_price.start > _price.end) {
      _price = RangeValues(_price.end, _price.start);
    }
    _minCtrl = TextEditingController(text: _price.start.round().toString());
    _maxCtrl = TextEditingController(text: _price.end.round().toString());
  }

  @override
  void dispose() {
    _minCtrl.dispose();
    _maxCtrl.dispose();
    super.dispose();
  }

  void _setPrice(RangeValues v, {bool syncFields = true}) {
    final start = v.start.clamp(0, _priceMax).toDouble();
    final end = v.end.clamp(0, _priceMax).toDouble();
    final next =
        start <= end ? RangeValues(start, end) : RangeValues(end, start);
    setState(() => _price = next);
    if (syncFields) {
      _minCtrl.text = next.start.round().toString();
      _maxCtrl.text = next.end.round().toString();
    }
  }

  void _commitPriceFields() {
    final min = double.tryParse(_minCtrl.text.replaceAll(',', '').trim()) ?? 0;
    final max =
        double.tryParse(_maxCtrl.text.replaceAll(',', '').trim()) ?? _priceMax;
    _setPrice(RangeValues(min, max));
  }

  void _resetDraft() {
    HapticFeedback.selectionClick();
    setState(() {
      _draft = const ProductFilter();
      _price = const RangeValues(0, _priceMax);
      _minCtrl.text = '0';
      _maxCtrl.text = _priceMax.round().toString();
    });
  }

  void _apply() {
    HapticFeedback.mediumImpact();
    _commitPriceFields();
    final id = (_draft.categoryId ?? '').trim();
    final name = (_draft.category ?? '').trim();
    final sellers = _draft.effectiveSellerIds;
    final filterNotifier = ref.read(filterProvider.notifier);
    final loc = widget.hostPath;
    final onBrowse = loc == '/browse' || loc.startsWith('/browse');

    // Shop filters must not keep a previous AI/search id-lock.
    filterNotifier.apply(
      _draft.copyWith(
        sellerIds: sellers,
        sellerId: sellers.length == 1 ? sellers.first : null,
        clearSellerId: sellers.length != 1,
        minPrice: _price.start <= 0 ? null : _price.start,
        maxPrice: _price.end >= _priceMax ? null : _price.end,
        clearMin: _price.start <= 0,
        clearMax: _price.end >= _priceMax,
        clearAiIds: true,
        query: '',
      ),
    );

    Navigator.of(context).pop();

    final q = <String, String>{};
    if (id.isNotEmpty) q['categoryId'] = id;
    if (name.isNotEmpty) q['name'] = name;
    final browseUri = Uri(path: '/browse', queryParameters: q).toString();

    // Navigate from the root after the sheet route is gone.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final navCtx = rootNavigatorKey.currentContext;
      if (navCtx == null || !navCtx.mounted) return;
      final router = GoRouter.of(navCtx);
      if (onBrowse) {
        router.go(browseUri);
        return;
      }
      // Home / search → filtered results live on browse. When user taps Back,
      // clear filters so home isn't stuck with orphan category chips.
      await router.push(browseUri);
      filterNotifier.reset();
    });
  }

  @override
  Widget build(BuildContext context) {
    final cats = ref.watch(categoriesProvider).valueOrNull ?? const [];
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    ref.watch(displayCurrencyProvider);
    final bottom = laniSheetBottomInset(context, breath: 8);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.tr('filters'),
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      ),
                      LaniSpringTap(
                        onTap: _resetDraft,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          child: Text(
                            s.tr('reset'),
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _SectionTitle(s.tr('sort_label')),
                  const SizedBox(height: 8),
                  _ChipWrap(
                    children: [
                      for (final key in const [
                        'newest',
                        'price_asc',
                        'price_desc',
                        'discount',
                      ])
                        LaniFilterChip(
                          label: _sortLabel(key, s),
                          selected: _draft.sort == key,
                          onSelected: (_) {
                            HapticFeedback.selectionClick();
                            setState(
                              () => _draft = _draft.copyWith(sort: key),
                            );
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _SectionTitle(s.tr('categories')),
                  const SizedBox(height: 8),
                  _ChipWrap(
                    children: [
                      for (final c in flattenLeafCategories(cats).take(36))
                        LaniFilterChip(
                          label: c.localizedName(lang),
                          selected: _draft.categoryId == c.id ||
                              (_draft.categoryId == null &&
                                  (_draft.category == c.name ||
                                      _draft.category == c.nameEn ||
                                      _draft.category == c.nameCkb)),
                          onSelected: (v) {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _draft = _draft.copyWith(
                                category: v ? c.localizedName(lang) : null,
                                categoryId: v ? c.id : null,
                                clearCategory: !v,
                                clearCategoryId: !v,
                                clearAttributeFilters: true,
                              );
                            });
                          },
                        ),
                    ],
                  ),
                  if ((_draft.categoryId ?? '').isNotEmpty) ...[
                    const SizedBox(height: 14),
                    ..._buildAttributeFacets(),
                  ],
                  const SizedBox(height: 16),
                  _SectionTitle(s.tr('price_range')),
                  const SizedBox(height: 8),
                  _ChipWrap(
                    children: [
                      for (final qp in _quickPrices)
                        LaniFilterChip(
                          label: _ltrLabel(qp.$3),
                          selected: _price.start.round() == qp.$1.round() &&
                              _price.end.round() == qp.$2.round(),
                          onSelected: (_) {
                            HapticFeedback.selectionClick();
                            _setPrice(RangeValues(qp.$1, qp.$2));
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _PriceField(
                          label: s.tr('price_min'),
                          controller: _minCtrl,
                          onSubmitted: (_) => _commitPriceFields(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _PriceField(
                          label: s.tr('price_max'),
                          controller: _maxCtrl,
                          onSubmitted: (_) => _commitPriceFields(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  // Absorb vertical sheet-dismiss gestures so both thumbs stay live.
                  NotificationListener<ScrollNotification>(
                    onNotification: (_) => true,
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Listener(
                        behavior: HitTestBehavior.opaque,
                        onPointerDown: (_) {},
                        child: _DualPriceSlider(
                          values: _price,
                          max: _priceMax,
                          onChanged: _setPrice,
                        ),
                      ),
                    ),
                  ),
                  Text(
                    _ltrLabel(
                      '${Money.display(_price.start, tight: true)} – ${Money.display(_price.end, tight: true)}',
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _SectionTitle(s.tr('suppliers')),
                  const SizedBox(height: 8),
                  ref.watch(discoveryProvider).when(
                        loading: () => const Padding(
                          padding: EdgeInsets.symmetric(vertical: 10),
                          child: Center(
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child: FCircularProgress(size: .sm),
                            ),
                          ),
                        ),
                        error: (e, _) => Padding(
                           padding: const EdgeInsets.symmetric(vertical: 8),
                           child: Row(
                             children: [
                               Icon(
                                 FLucideIcons.alertCircle,
                                 size: 16,
                                 color: LaniColors.textMuted,
                               ),
                               const SizedBox(width: 6),
                               Expanded(
                                 child: Text(
                                   s.tr('error_loading_suppliers'),
                                   style: TextStyle(color: LaniColors.textMuted, fontSize: 12),
                                   maxLines: 2,
                                   overflow: TextOverflow.ellipsis,
                                 ),
                               ),
                             ],
                           ),
                         ),
                        data: (disc) {
                          final suppliers = disc.suppliers;
                          if (suppliers.isEmpty) {
                            return Text(
                              '—',
                              style: TextStyle(color: LaniColors.textMuted),
                            );
                          }
                          return _ChipWrap(
                            children: [
                              for (final sup in suppliers)
                                LaniFilterChip(
                                  label: (sup.name).trim().isEmpty
                                      ? 'Store'
                                      : (sup.name).trim(),
                                  selected: _draft.effectiveSellerIds
                                      .contains(sup.id),
                                  onSelected: (v) {
                                    HapticFeedback.selectionClick();
                                    final next = {
                                      ..._draft.effectiveSellerIds
                                    };
                                    if (v) {
                                      if (sup.id.isNotEmpty) next.add(sup.id);
                                    } else {
                                      next.remove(sup.id);
                                    }
                                    setState(() {
                                      _draft = _draft.copyWith(
                                        sellerIds: next,
                                        clearSellerIds: next.isEmpty,
                                        sellerId: next.length == 1
                                            ? next.first
                                            : null,
                                        clearSellerId: next.length != 1,
                                        clearBrand: true,
                                      );
                                    });
                                  },
                                ),
                            ],
                          );
                        },
                      ),
                  const SizedBox(height: 16),
                  _SectionTitle(s.tr('colors')),
                  const SizedBox(height: 8),
                  _ChipWrap(
                    children: [
                      for (final e in _swatches.entries)
                        LaniFilterChip(
                          label: localizeColorName(e.key, lang.code),
                          selected: _draft.colors.contains(e.key),
                          avatar: Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              color: e.value,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: e.key == 'White'
                                    ? LaniColors.border
                                    : e.value,
                              ),
                            ),
                          ),
                          onSelected: (v) {
                            HapticFeedback.selectionClick();
                            final next = {..._draft.colors};
                            if (v) {
                              next.add(e.key);
                            } else {
                              next.remove(e.key);
                            }
                            setState(
                              () => _draft = _draft.copyWith(colors: next),
                            );
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LaniSwitchTile(
                    title: s.tr('discounts_only'),
                    value: _draft.discountsOnly,
                    onChange: (v) => setState(
                      () => _draft = _draft.copyWith(discountsOnly: v),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(0, 8, 0, bottom),
            child: Semantics(
              button: true,
              label: s.tr('apply_filters'),
              child: LaniPrimaryButton(
                icon: FLucideIcons.slidersHorizontal,
                label: s.tr('apply_filters'),
                onPress: _apply,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _sortLabel(String sort, AsyncValue<AppStrings> strings) {
    switch (sort) {
      case 'price_asc':
        return strings.tr('sort_price_asc');
      case 'price_desc':
        return strings.tr('sort_price_desc');
      case 'discount':
        return strings.tr('sort_discount');
      case 'newest':
      default:
        return strings.tr('sort_newest');
    }
  }

  String _facetLabel(String raw, AsyncValue<AppStrings> s) {
    final k = raw.trim().toLowerCase();
    if (k == 'size' || k == 'sizes' || k == 'قەبارە' || k == 'القياس') {
      return s.tr('select_size');
    }
    if (k == 'color' ||
        k == 'colour' ||
        k == 'colors' ||
        k == 'colours' ||
        k == 'ڕەنگ' ||
        k == 'اللون') {
      return s.tr('select_color');
    }
    return raw;
  }

  List<Widget> _buildAttributeFacets() {
    final id = _draft.categoryId;
    if (id == null || id.isEmpty) return const [];
    final s = ref.watch(stringsProvider);
    final async = ref.watch(categoryAttributesProvider(id));
    return async.when(
      loading: () => [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: FCircularProgress(size: .sm),
            ),
          ),
        ),
      ],
      error: (_, _) => const <Widget>[],
      data: (attrs) {
        final facetable = attrs
            .where(
              (a) =>
                  a.attributeType == 'select' ||
                  a.attributeType == 'multiselect' ||
                  a.options.isNotEmpty,
            )
            .toList();
        if (facetable.isEmpty) return const [];
        return [
          _SectionTitle(s.tr('specifications')),
          const SizedBox(height: 8),
          for (final a in facetable) ...[
            Text(
              _facetLabel(a.attributeName, s),
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 6),
            _ChipWrap(
              children: [
                for (final opt in a.options)
                  LaniFilterChip(
                    label: opt,
                    selected: _draft.attributeFilters[a.id] == opt,
                    onSelected: (v) {
                      HapticFeedback.selectionClick();
                      final next = Map<String, String>.from(
                        _draft.attributeFilters,
                      );
                      if (v) {
                        next[a.id] = opt;
                      } else {
                        next.remove(a.id);
                      }
                      setState(
                        () =>
                            _draft = _draft.copyWith(attributeFilters: next),
                      );
                    },
                  ),
              ],
            ),
            const SizedBox(height: 10),
          ],
        ];
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
    );
  }
}

class _ChipWrap extends StatelessWidget {
  const _ChipWrap({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.start,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: children,
    );
  }
}

class _PriceField extends StatelessWidget {
  const _PriceField({
    required this.label,
    required this.controller,
    required this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    return LaniTextField(
      controller: controller,
      label: label,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      textInputAction: TextInputAction.done,
      onSubmitted: onSubmitted,
    );
  }
}

/// White elevated thumbs on the blue track — both ends stay visible + tappable.
/// Sheet dismiss is grabber-only so vertical drag never steals the end thumb.
class _DualPriceSlider extends StatelessWidget {
  const _DualPriceSlider({
    required this.values,
    required this.max,
    required this.onChanged,
  });

  final RangeValues values;
  final double max;
  final ValueChanged<RangeValues> onChanged;

  static const double _minSpan = 1000;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brand = scheme.primary;
    return SizedBox(
      height: 52,
      child: SliderTheme(
        data: SliderTheme.of(context).copyWith(
          trackHeight: 6,
          activeTrackColor: brand,
          inactiveTrackColor: scheme.secondaryContainer,
          thumbColor: Colors.white,
          overlappingShapeStrokeColor: brand,
          overlayColor: brand.withValues(alpha: 0.16),
          rangeThumbShape: const RoundRangeSliderThumbShape(
            enabledThumbRadius: 13,
            elevation: 3,
            pressedElevation: 6,
          ),
          overlayShape: const RoundSliderOverlayShape(overlayRadius: 24),
          rangeTrackShape: const RoundedRectRangeSliderTrackShape(),
          showValueIndicator: ShowValueIndicator.onDrag,
          valueIndicatorColor: scheme.inverseSurface,
          valueIndicatorTextStyle: TextStyle(
            color: scheme.onInverseSurface,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
          padding: EdgeInsets.zero,
        ),
        child: RangeSlider(
          values: values,
          min: 0,
          max: max,
          divisions: 200,
          labels: RangeLabels(
            Money.display(values.start, tight: true),
            Money.display(values.end, tight: true),
          ),
          onChanged: (v) {
            var start = v.start;
            var end = v.end;
            if (end - start < _minSpan) {
              if ((start - values.start).abs() >= (end - values.end).abs()) {
                start = (end - _minSpan).clamp(0, max);
              } else {
                end = (start + _minSpan).clamp(0, max);
              }
            }
            onChanged(RangeValues(start, end));
          },
        ),
      ),
    );
  }
}
