import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/models/product_filter.dart';

/// Contextual / rotating search placeholders for Lani storefront.
class SearchHints {
  SearchHints._();

  static const _rotateKeys = <String>[
    'search_hint_products',
    'search_hint',
    'search_hint_ai',
  ];

  /// Prefer category-scoped hint when a browse/search filter is active.
  static String forFilter(
    AsyncValue<AppStrings> s,
    ProductFilter filter, {
    int rotateIndex = 0,
  }) {
    final name = (filter.category ?? '').trim();
    if (name.isNotEmpty) {
      final scoped = s.tr('search_hint_in_category', {'name': name});
      // If key missing, tr() often returns the key — fall back.
      if (scoped != 'search_hint_in_category' && scoped.trim().isNotEmpty) {
        return scoped;
      }
      return '${s.tr('search')} · $name';
    }
    return rotating(s, rotateIndex);
  }

  static String rotating(AsyncValue<AppStrings> s, int index) {
    if (_rotateKeys.isEmpty) return s.tr('search_hint_products');
    final key = _rotateKeys[index.abs() % _rotateKeys.length];
    final v = s.tr(key);
    if (v == key || v.trim().isEmpty) return s.tr('search_hint_products');
    return v;
  }
}
