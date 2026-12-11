import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/models/platform_category.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lanicenter_admin/widgets/async_body.dart';

final platformCategoriesProvider =
    FutureProvider.autoDispose<List<PlatformCategory>>((ref) {
  return ref.watch(platformApiProvider).listCategories();
});

class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key});

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen> {
  String _query = '';
  final Set<String> _expanded = {};

  bool _isRoot(PlatformCategory c, Set<String> ids) {
    final p = c.parentId;
    if (p == null || p.isEmpty) return true;
    return !ids.contains(p);
  }

  String _label(PlatformCategory c) {
    final lang = ref.read(localeProvider);
    return c.label(lang.code);
  }

  Map<String, List<PlatformCategory>> _childrenByParent(
    List<PlatformCategory> items,
    Set<String> ids,
  ) {
    final map = <String, List<PlatformCategory>>{};
    for (final c in items) {
      if (_isRoot(c, ids)) continue;
      final p = c.parentId!;
      (map[p] ??= []).add(c);
    }
    for (final entry in map.entries) {
      entry.value.sort(
        (a, b) => a.nameEn.toLowerCase().compareTo(b.nameEn.toLowerCase()),
      );
    }
    return map;
  }

  Future<void> _promptName({
    required String title,
    String initial = '',
    required Future<void> Function(String name) onSave,
  }) async {
    final ctrl = TextEditingController(text: initial);
    final strings = ref.read(stringsProvider);
    final ok = await showAppFormSheetSave(
      context: context,
      title: Text(title),
      cancelLabel: strings.tr('cancel'),
      saveLabel: strings.tr('save'),
      body: (ctx, _) => LaniTextField(
        controller: ctrl,
        label: strings.tr('category_name'),
      ),
    );
    if (ok != true) return;
    final name = ctrl.text.trim();
    if (name.isEmpty) return;
    try {
      await onSave(name);
      ref.invalidate(platformCategoriesProvider);
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _addRoot() async {
    final s = ref.read(stringsProvider);
    await _promptName(
      title: s.tr('add_category'),
      onSave: (name) => ref.read(platformApiProvider).createCategory(name: name),
    );
  }

  Future<void> _addChild(PlatformCategory parent) async {
    final s = ref.read(stringsProvider);
    await _promptName(
      title: s.tr('add_child_category'),
      onSave: (name) => ref
          .read(platformApiProvider)
          .createCategory(name: name, parentId: parent.id),
    );
    setState(() => _expanded.add(parent.id));
  }

  Future<void> _rename(PlatformCategory c) async {
    final s = ref.read(stringsProvider);
    await _promptName(
      title: s.tr('rename_category'),
      initial: _label(c),
      onSave: (name) => ref.read(platformApiProvider).updateCategory(
            c.id,
            name: name,
          ),
    );
  }

  Future<void> _translate(PlatformCategory c) async {
    final s = ref.read(stringsProvider);
    try {
      final label = _label(c);
      final loc = await ref.read(platformApiProvider).translateCategory(
            name: label,
            force: true,
          );
      await ref.read(platformApiProvider).updateCategory(
            c.id,
            name: label,
            nameEn: loc.nameEn,
            nameCkb: loc.nameCkb,
            nameAr: loc.nameAr,
          );
      ref.invalidate(platformCategoriesProvider);
      if (mounted) {
        ApiErrors.showMessage(context, s.tr('toast_translated'));
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _delete(PlatformCategory c) async {
    final s = ref.read(stringsProvider);
    final ok = await showLaniConfirmSheet(
      context: context,
      title: s.tr('delete_category'),
      message: s.tr('delete_category_confirm'),
      confirmLabel: s.tr('delete'),
      cancelLabel: s.tr('cancel'),
      destructive: true,
    );
    if (ok != true) return;
    try {
      await ref.read(platformApiProvider).deleteCategory(c.id);
      ref.invalidate(platformCategoriesProvider);
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _seed() async {
    final s = ref.read(stringsProvider);
    final ok = await showLaniConfirmSheet(
      context: context,
      title: s.tr('seed_standard_categories'),
      message: s.tr('seed_standard_confirm'),
      confirmLabel: s.tr('import'),
      cancelLabel: s.tr('cancel'),
    );
    if (ok != true) return;
    try {
      final result =
          await ref.read(platformApiProvider).seedStandardCategories();
      ref.invalidate(platformCategoriesProvider);
      if (mounted) {
        ApiErrors.showMessage(
          context,
          s.tr('seed_standard_done', {
            'created': '${result.created}',
            'skipped': '${result.skipped}',
          }),
        );
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _manageAttributes(PlatformCategory c) async {
    if (!c.isLeaf) {
      final s = ref.read(stringsProvider);
      ApiErrors.showMessage(context, s.tr('attrs_leaf_only'));
      return;
    }
    final s = ref.read(stringsProvider);
    await showLaniSheet<void>(
      context: context,
      framed: false,
      builder: (ctx) => LaniSheetFrame(
        title: s.tr('manage_attributes'),
        onClose: () => Navigator.pop(ctx),
        padding: EdgeInsets.zero,
        child: _AttributesSheet(category: c),
      ),
    );
  }

  List<Widget> _buildBranch({
    required PlatformCategory node,
    required Map<String, List<PlatformCategory>> byParent,
    required AsyncValue<AppStrings> strings,
    required bool canWrite,
    required String q,
    required int depth,
  }) {
    final kids = byParent[node.id] ?? const <PlatformCategory>[];
    final label = _label(node);
    final matches =
        q.isEmpty || label.toLowerCase().contains(q.toLowerCase());
    final childWidgets = <Widget>[];
    for (final c in kids) {
      childWidgets.addAll(
        _buildBranch(
          node: c,
          byParent: byParent,
          strings: strings,
          canWrite: canWrite,
          q: q,
          depth: depth + 1,
        ),
      );
    }
    if (!matches && childWidgets.isEmpty) return const [];

    final expanded = q.isNotEmpty || _expanded.contains(node.id);
    Future<void> openMenu() async {
      final options = <({String value, String label})>[
        (value: 'child', label: strings.tr('add_child_category')),
        (value: 'rename', label: strings.tr('rename_category')),
        (value: 'translate', label: strings.tr('translate_category')),
        if (node.isLeaf)
          (value: 'attrs', label: strings.tr('manage_attributes')),
        (value: 'delete', label: strings.tr('delete')),
      ];
      final v = await showLaniOptionSheet<String>(
        context: context,
        title: label,
        options: options,
      );
      if (v == null) return;
      switch (v) {
        case 'child':
          await _addChild(node);
        case 'rename':
          await _rename(node);
        case 'translate':
          await _translate(node);
        case 'attrs':
          await _manageAttributes(node);
        case 'delete':
          await _delete(node);
      }
    }

    return [
      Padding(
        padding: EdgeInsetsDirectional.only(start: depth * 12.0),
        child: LaniTgCell(
          title: label,
          subtitle: [
            if (node.slug.isNotEmpty) node.slug,
            'L${node.level}',
            if (node.isLeaf) strings.tr('leaf'),
          ].where((s) => s.toString().isNotEmpty).join(' · '),
          leading: Icon(
            node.isLeaf ? FLucideIcons.tag : FLucideIcons.folder,
            color: LaniStaff.primary,
            size: 22,
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (kids.isNotEmpty)
                Icon(
                  expanded ? FLucideIcons.chevronUp : FLucideIcons.chevronDown,
                  color: LaniColors.textMuted,
                  size: 18,
                ),
              if (canWrite) ...[
                const SizedBox(width: 4),
                LaniTapScale(
                  onTap: openMenu,
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Icon(
                      FLucideIcons.ellipsisVertical,
                      color: LaniColors.textMuted,
                      size: 18,
                    ),
                  ),
                ),
              ],
            ],
          ),
          showDivider: false,
          onTap: kids.isEmpty && !canWrite
              ? null
              : () {
                  LaniMotion.lightHaptic();
                  if (kids.isEmpty) {
                    if (canWrite) openMenu();
                    return;
                  }
                  setState(() {
                    if (_expanded.contains(node.id)) {
                      _expanded.remove(node.id);
                    } else {
                      _expanded.add(node.id);
                    }
                  });
                },
        ),
      ),
      if (expanded) ...[
        ...childWidgets,
        if (childWidgets.isEmpty && canWrite)
          Padding(
            padding: EdgeInsetsDirectional.only(start: (depth + 1) * 12.0),
            child: LaniTgCell(
              title: strings.tr('add_child_category'),
              showDivider: false,
              leading: const Icon(FLucideIcons.plus),
              trailing: const SizedBox.shrink(),
              onTap: () => _addChild(node),
            ),
          ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(platformCategoriesProvider);
    final me = ref.watch(authProvider).user;
    final canWrite = me != null;

    return AdminPage(
      title: strings.tr('categories'),
      onRefresh: () async => ref.invalidate(platformCategoriesProvider),
      actions: [
        if (canWrite) ...[
          LaniBarIcon(
            tooltip: strings.tr('seed_standard_categories'),
            icon: FLucideIcons.gitBranch,
            onTap: _seed,
          ),
          LaniBarIcon(
            tooltip: strings.tr('add_category'),
            icon: FLucideIcons.plus,
            onTap: _addRoot,
          ),
        ],
      ],
      toolbar: AdminToolbar(
        search: LaniSearchField(
          hint: strings.tr('search'),
          onChanged: (v) => setState(() => _query = v.trim()),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!canWrite)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  strings.tr('categories_read_only_staff'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: LaniColors.textMuted,
                      ),
                ),
              ),
            ),
          Expanded(
            child: AsyncBody(
              async: async,
              onRetry: () => ref.invalidate(platformCategoriesProvider),
              builder: (items) {
                if (items.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(strings.tr('empty')),
                        if (canWrite) ...[
                          const SizedBox(height: 12),
                          LaniPrimaryButton(
                            expand: false,
                            label: strings.tr('seed_standard_categories'),
                            onPress: _seed,
                          ),
                        ],
                      ],
                    ),
                  );
                }
                final ids = items.map((c) => c.id).toSet();
                final byParent = _childrenByParent(items, ids);
                final q = _query;
                final roots = items.where((c) => _isRoot(c, ids)).toList()
                  ..sort(
                    (a, b) => a.nameEn
                        .toLowerCase()
                        .compareTo(b.nameEn.toLowerCase()),
                  );
                final visibleRoots = q.isEmpty
                    ? roots
                    : roots.where((r) {
                        bool match(PlatformCategory n) {
                          if (_label(n)
                              .toLowerCase()
                              .contains(q.toLowerCase())) {
                            return true;
                          }
                          for (final c
                              in byParent[n.id] ?? const <PlatformCategory>[]) {
                            if (match(c)) return true;
                          }
                          return false;
                        }

                        return match(r);
                      }).toList();

                if (visibleRoots.isEmpty) {
                  return Center(child: Text(strings.tr('empty')));
                }

                return LaniTgListSurface(
                  margin: EdgeInsets.zero,
                  child: ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: visibleRoots.length,
                    itemBuilder: (context, i) {
                      return LaniFadeRise(
                        key: ValueKey('admin-cat-${visibleRoots[i].id}'),
                        delay: Duration(milliseconds: 24 * i.clamp(0, 12)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: _buildBranch(
                            node: visibleRoots[i],
                            byParent: byParent,
                            strings: strings,
                            canWrite: canWrite,
                            q: q,
                            depth: 0,
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AttributesSheet extends ConsumerStatefulWidget {
  const _AttributesSheet({required this.category});

  final PlatformCategory category;

  @override
  ConsumerState<_AttributesSheet> createState() => _AttributesSheetState();
}

class _AttributesSheetState extends ConsumerState<_AttributesSheet> {
  late Future<List<PlatformCategoryAttribute>> _future;
  final _name = TextEditingController();
  String _type = 'text';
  bool _required = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _future = ref.read(platformApiProvider).listCategoryAttributes(
          widget.category.id,
        );
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    setState(() {
      _future = ref
          .read(platformApiProvider)
          .listCategoryAttributes(widget.category.id);
    });
  }

  Future<void> _add() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    setState(() => _saving = true);
    try {
      await ref.read(platformApiProvider).createCategoryAttribute(
            widget.category.id,
            attributeName: name,
            attributeType: _type,
            isRequired: _required,
          );
      _name.clear();
      _required = false;
      await _reload();
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete(PlatformCategoryAttribute a) async {
    try {
      await ref
          .read(platformApiProvider)
          .deleteCategoryAttribute(widget.category.id, a.id);
      await _reload();
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _edit(PlatformCategoryAttribute a) async {
    final strings = ref.read(stringsProvider);
    final ctrl = TextEditingController(text: a.attributeName);
    final ok = await showAppFormSheetSave(
      context: context,
      title: Text(strings.tr('edit_attribute')),
      cancelLabel: strings.tr('cancel'),
      saveLabel: strings.tr('save'),
      body: (ctx, _) => LaniTextField(
        controller: ctrl,
        label: strings.tr('attribute_name'),
      ),
    );
    if (ok != true) return;
    final name = ctrl.text.trim();
    if (name.isEmpty) return;
    try {
      await ref.read(platformApiProvider).updateCategoryAttribute(
            widget.category.id,
            a.id,
            attributeName: name,
          );
      await _reload();
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final me = ref.watch(authProvider).user;
    final canWrite = me != null;
    final bottom = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.category.label(ref.watch(localeProvider).code),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: LaniOcean.muted,
                  ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: FutureBuilder(
                future: _future,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const LaniRowSkeleton(rows: 4);
                  }
                  if (snap.hasError) {
                    return Text(
                      ApiErrors.message(snap.error!, strings.valueOrNull),
                    );
                  }
                  final list = snap.data ?? const <PlatformCategoryAttribute>[];
                  if (list.isEmpty) {
                    return Text(strings.tr('empty'));
                  }
                  return LaniTgSection(
                      margin: EdgeInsets.zero,
                      children: [
                        for (var i = 0; i < list.length; i++)
                          LaniTgCell(
                          title: list[i].attributeName,
                          subtitle: [
                            list[i].attributeType,
                            if (list[i].isRequired) strings.tr('required'),
                          ].join(' · '),
                          showDivider: i < list.length - 1,
                          trailing: canWrite
                              ? Wrap(
                                  spacing: 4,
                                  children: [
                                    LaniBarIcon(
                                      tooltip: strings.tr('edit_attribute'),
                                      icon: FLucideIcons.pencil,
                                      onTap: () => _edit(list[i]),
                                    ),
                                    LaniBarIcon(
                                      tooltip: strings.tr('delete'),
                                      icon: FLucideIcons.trash2,
                                      color: LaniOcean.danger,
                                      onTap: () => _delete(list[i]),
                                    ),
                                  ],
                                )
                              : const SizedBox.shrink(),
                          ),
                      ],
                    );
                },
              ),
            ),
            if (canWrite) ...[
              const Divider(),
              LaniTextField(
                controller: _name,
                label: strings.tr('attribute_name'),
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          strings.tr('attribute_type'),
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const SizedBox(height: 8),
                        LaniChoiceGroup(
                          children: [
                            for (final t in const [
                              'text',
                              'number',
                              'select',
                              'multiselect',
                            ])
                              LaniFilterChip(
                                label: switch (t) {
                                  'text' => strings.tr('attr_type_text'),
                                  'number' => strings.tr('attr_type_number'),
                                  'select' => strings.tr('attr_type_select'),
                                  _ => strings.tr('attr_type_multiselect'),
                                },
                                selected: _type == t,
                                onSelected: (_) {
                                  LaniMotion.lightHaptic();
                                  setState(() => _type = t);
                                },
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Padding(
                    padding: const EdgeInsets.only(top: 28),
                    child: LaniFilterChip(
                      label: strings.tr('required'),
                      selected: _required,
                      onSelected: (v) {
                        LaniMotion.lightHaptic();
                        setState(() => _required = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LaniPrimaryButton(
                label: strings.tr('add_attribute'),
                onPress: _saving ? null : _add,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
