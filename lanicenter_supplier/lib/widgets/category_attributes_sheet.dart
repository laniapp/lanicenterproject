import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/models/category_models.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/widgets/async_body.dart';

/// View platform leaf attributes (read-only for suppliers).
Future<void> showCategoryAttributesSheet({
  required BuildContext context,
  required WidgetRef ref,
  required CategoryModel category,
}) {
  final strings = ref.read(stringsProvider);
  final lang = ref.read(localeProvider);
  return showLaniSheet<void>(
    context: context,
    framed: false,
    mainAxisMaxRatio: 0.92,
    builder: (ctx) => LaniSheetFrame(
      title:
          '${strings.tr('manage_attributes')} · ${category.nameFor(lang)}',
      onClose: () => Navigator.pop(ctx),
      padding: EdgeInsets.zero,
      child: _CategoryAttributesSheet(category: category),
    ),
  );
}

class _CategoryAttributesSheet extends ConsumerStatefulWidget {
  const _CategoryAttributesSheet({required this.category});

  final CategoryModel category;

  @override
  ConsumerState<_CategoryAttributesSheet> createState() =>
      _CategoryAttributesSheetState();
}

class _CategoryAttributesSheetState
    extends ConsumerState<_CategoryAttributesSheet> {
  List<CategoryAttribute> _attrs = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() => _loading = true);
    try {
      final list = await ref
          .read(sellerApiProvider)
          .listCategoryAttributes(widget.category.id);
      if (!mounted) return;
      setState(() {
        _attrs = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ApiErrors.showSnack(context, ref, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final bottom = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.55,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              strings.tr('categories_platform_readonly'),
              style: TextStyle(color: LaniColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Expanded(
                child: LaniRowSkeleton(rows: 4, padding: EdgeInsets.zero),
              )
            else
              Expanded(
                child: _attrs.isEmpty
                    ? Center(
                        child: Text(
                          strings.tr('empty'),
                          style: TextStyle(color: LaniColors.textSecondary),
                        ),
                      )
                    : ListView(
                        children: [
                          for (final a in _attrs)
                            LaniListRow(
                              title: a.attributeName,
                              subtitle:
                                  '${a.attributeType}${a.isRequired ? ' · required' : ''}',
                              showDivider: a != _attrs.last,
                            ),
                        ],
                      ),
              ),
          ],
        ),
      ),
    );
  }
}
