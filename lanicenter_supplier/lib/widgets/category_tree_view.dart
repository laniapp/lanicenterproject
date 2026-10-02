import 'package:flutter/material.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/models/category_models.dart';

/// Recursive category tree with Telegram [LaniTgCell] rows (no Material [ExpansionTile]).
class CategoryTreeView extends StatefulWidget {
  const CategoryTreeView({
    super.key,
    required this.nodes,
    required this.onLeafSelected,
    this.selectedId,
    this.labelOf,
    this.initiallyExpanded = true,
  });

  final List<CategoryModel> nodes;
  final ValueChanged<CategoryModel> onLeafSelected;
  final String? selectedId;
  final String Function(CategoryModel)? labelOf;
  final bool initiallyExpanded;

  @override
  State<CategoryTreeView> createState() => _CategoryTreeViewState();
}

class _CategoryTreeViewState extends State<CategoryTreeView> {
  late final Set<String> _expanded;

  @override
  void initState() {
    super.initState();
    _expanded = {};
    if (widget.initiallyExpanded) {
      _collectParentIds(widget.nodes, _expanded);
    }
  }

  void _collectParentIds(List<CategoryModel> nodes, Set<String> out) {
    for (final node in nodes) {
      if (node.children.isNotEmpty) {
        out.add(node.id);
        _collectParentIds(node.children, out);
      }
    }
  }

  String _label(CategoryModel n) => widget.labelOf?.call(n) ?? n.displayName;

  void _toggleBranch(String id) {
    LaniMotion.lightHaptic();
    setState(() {
      if (_expanded.contains(id)) {
        _expanded.remove(id);
      } else {
        _expanded.add(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.nodes.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final node in widget.nodes) _buildNode(context, node, depth: 0),
      ],
    );
  }

  Widget _buildNode(BuildContext context, CategoryModel node, {required int depth}) {
    final hasKids = node.children.isNotEmpty;
    final isLeaf = node.isLeaf || !hasKids;
    final selected = widget.selectedId != null && widget.selectedId == node.id;

    if (isLeaf && !hasKids) {
      return ColoredBox(
        color: selected
            ? LaniColors.primary.withValues(alpha: 0.08)
            : Colors.transparent,
        child: Padding(
          padding: EdgeInsetsDirectional.only(start: depth * 12.0),
          child: LaniTgCell(
            title: _label(node),
            showDivider: false,
            leading: Icon(
              FLucideIcons.tag,
              size: 20,
              color: selected ? LaniColors.primary : LaniColors.textSecondary,
            ),
            trailing: selected
                ? Icon(
                    FLucideIcons.circleCheck,
                    color: LaniColors.primary,
                    size: 20,
                  )
                : const SizedBox.shrink(),
            onTap: () => widget.onLeafSelected(node),
          ),
        ),
      );
    }

    final open = _expanded.contains(node.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsetsDirectional.only(start: depth * 12.0),
          child: LaniTgCell(
            title: _label(node),
            showDivider: false,
            leading: Icon(
              FLucideIcons.folder,
              size: 20,
              color: LaniColors.textSecondary,
            ),
            trailing: AnimatedRotation(
              duration: LaniMotion.fast,
              turns: open ? 0.25 : 0,
              child: LaniDirectionalIcons.chevronForward(
                size: 18,
                color: LaniColors.textMuted,
              ),
            ),
            onTap: () => _toggleBranch(node.id),
          ),
        ),
        AnimatedCrossFade(
          duration: LaniMotion.normal,
          crossFadeState:
              open ? CrossFadeState.showSecond : CrossFadeState.showFirst,
          firstChild: const SizedBox.shrink(),
          secondChild: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final child in node.children)
                _buildNode(context, child, depth: depth + 1),
            ],
          ),
        ),
      ],
    );
  }
}

/// Bottom sheet / dialog helper to pick a leaf category.
Future<CategoryModel?> showCategoryTreePicker({
  required BuildContext context,
  required List<CategoryModel> roots,
  String? selectedId,
  String title = 'Category',
  String Function(CategoryModel)? labelOf,
}) {
  return showLaniSheet<CategoryModel>(
    context: context,
    framed: false,
    mainAxisMaxRatio: 0.92,
    builder: (ctx) => LaniSheetFrame(
      title: title,
      onClose: () => Navigator.pop(ctx),
      padding: EdgeInsets.zero,
      child: SizedBox(
        height: MediaQuery.sizeOf(ctx).height * 0.7,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 24),
          child: CategoryTreeView(
            nodes: roots,
            selectedId: selectedId,
            labelOf: labelOf,
            onLeafSelected: (leaf) => Navigator.pop(ctx, leaf),
          ),
        ),
      ),
    ),
  );
}
