import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/theme/layout.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/models/catalog_extra.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/widgets/async_body.dart';
import 'package:lanicenter_supplier/widgets/seller_top_bar.dart';

final categoriesProvider = FutureProvider.autoDispose<List<CategoryItem>>((ref) {
  // The platform tree rarely changes. Keep the last load for this session.
  final link = ref.keepAlive();
  final timer = Timer(const Duration(minutes: 30), link.close);
  ref.onDispose(timer.cancel);
  watchActiveSeller(ref);
  return ref.watch(sellerApiProvider).listCategories();
});

/// Platform-owned taxonomy — suppliers view the shared tree (read-only).
class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key});

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen> {
  String _query = '';
  final Set<String> _collapsedIds = {};

  bool _isRoot(CategoryItem c, Set<String> ids) {
    final p = c.parentId;
    if (p == null || p.isEmpty) return true;
    return !ids.contains(p);
  }

  String _label(CategoryItem c) => c.nameFor(ref.watch(localeProvider));

  Map<String, List<CategoryItem>> _childrenByParent(
    List<CategoryItem> items,
    Set<String> ids,
  ) {
    final map = <String, List<CategoryItem>>{};
    for (final c in items) {
      if (_isRoot(c, ids)) continue;
      final p = c.parentId!;
      (map[p] ??= []).add(c);
    }
    for (final entry in map.entries) {
      entry.value.sort(
        (a, b) => _label(a).toLowerCase().compareTo(_label(b).toLowerCase()),
      );
    }
    return map;
  }

  bool _subtreeMatches(
    CategoryItem node,
    String q,
    Map<String, List<CategoryItem>> byParent,
  ) {
    if (_label(node).toLowerCase().contains(q)) return true;
    for (final c in byParent[node.id] ?? const <CategoryItem>[]) {
      if (_subtreeMatches(c, q, byParent)) return true;
    }
    return false;
  }

  List<Widget> _buildBranch({
    required CategoryItem node,
    required Map<String, List<CategoryItem>> byParent,
    required String q,
    required int depth,
  }) {
    final kids = byParent[node.id] ?? const <CategoryItem>[];
    final label = _label(node);
    final matches = q.isEmpty || label.toLowerCase().contains(q);
    final childWidgets = <Widget>[];
    for (final c in kids) {
      childWidgets.addAll(
        _buildBranch(node: c, byParent: byParent, q: q, depth: depth + 1),
      );
    }
    if (!matches && childWidgets.isEmpty) return const [];

    final expanded = q.isNotEmpty || !_collapsedIds.contains(node.id);
    return [
      Padding(
        padding: EdgeInsetsDirectional.only(start: depth * 12.0, bottom: 6),
        child: LaniTgCell(
          title: label,
          subtitle: [
            if (node.slug.isNotEmpty) node.slug,
            'L${node.level}',
            if (node.isLeaf) ref.watch(stringsProvider).tr('leaf_category'),
          ].where((s) => s.toString().isNotEmpty).join(' · '),
          leading: Icon(
            node.isLeaf ? FLucideIcons.tag : FLucideIcons.folder,
            color: LaniColors.primary,
            size: 22,
          ),
          trailing: kids.isEmpty
              ? null
              : Icon(
                  expanded ? FLucideIcons.chevronUp : FLucideIcons.chevronDown,
                  color: LaniColors.textMuted,
                ),
          showDivider: false,
          onTap: kids.isEmpty
              ? null
              : () {
                  LaniMotion.lightHaptic();
                  setState(() {
                    if (_collapsedIds.contains(node.id)) {
                      _collapsedIds.remove(node.id);
                    } else {
                      _collapsedIds.add(node.id);
                    }
                  });
                },
        ),
      ),
      if (expanded) ...childWidgets,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(categoriesProvider);

    return FScaffold(
      header: SellerTopBar(
        title: strings.tr('nav_categories'),
      ),
      childPad: false,
      child: Column(
        children: [
          Padding(
              padding: LaniLayout.searchPadding,
              child: LaniSearchField(
                hint: strings.tr('search'),
                onChanged: (v) => setState(() => _query = v.trim()),
              ),
            ),
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  strings.tr('categories_platform_readonly'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: LaniColors.textSecondary,
                      ),
                ),
              ),
            ),
          const SizedBox(height: 8),
          Expanded(
            child: RefreshIndicator(
              color: LaniColors.primary,
              onRefresh: () async => ref.invalidate(categoriesProvider),
              child: AsyncBody(
                async: async,
                onRetry: () => ref.invalidate(categoriesProvider),
                builder: (items) {
                  if (items.isEmpty) {
                    return EmptyState(
                      messageKey: 'categories_empty',
                      icon: FLucideIcons.folderTree,
                    );
                  }
                  final ids = items.map((c) => c.id).toSet();
                  final byParent = _childrenByParent(items, ids);
                  final q = _query.toLowerCase();
                  final roots = items.where((c) => _isRoot(c, ids)).toList()
                    ..sort(
                      (a, b) => _label(a)
                          .toLowerCase()
                          .compareTo(_label(b).toLowerCase()),
                    );
                  final visibleRoots = q.isEmpty
                      ? roots
                      : roots
                          .where((r) => _subtreeMatches(r, q, byParent))
                          .toList();

                  if (visibleRoots.isEmpty) {
                    return EmptyState(
                      messageKey: 'empty',
                      icon: FLucideIcons.search,
                    );
                  }

                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    child: LaniTgListSurface(
                      margin: EdgeInsets.zero,
                      child: ListView.builder(
                        padding: EdgeInsets.zero,
                        itemCount: visibleRoots.length,
                        itemBuilder: (context, i) {
                          return LaniFadeRise(
                            key: ValueKey('cat-root-${visibleRoots[i].id}'),
                            delay: Duration(
                              milliseconds: 24 * i.clamp(0, 12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: _buildBranch(
                                node: visibleRoots[i],
                                byParent: byParent,
                                q: q,
                                depth: 0,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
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
