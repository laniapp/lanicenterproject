import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../helpers/app_localizations.dart';
import '../models/product.dart';
import '../providers/product_provider.dart';

/// Search products by name (or barcode). Ideal when most items have no barcode.
Future<Product?> showProductSearchPicker(
  BuildContext context, {
  String? title,
  String? hint,
  String? initialQuery,
}) async {
  return showModalBottomSheet<Product>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _ProductSearchSheet(
      title: title,
      hint: hint,
      initialQuery: initialQuery,
    ),
  );
}

class _ProductSearchSheet extends StatefulWidget {
  final String? title;
  final String? hint;
  final String? initialQuery;
  const _ProductSearchSheet({this.title, this.hint, this.initialQuery});

  @override
  State<_ProductSearchSheet> createState() => _ProductSearchSheetState();
}

class _ProductSearchSheetState extends State<_ProductSearchSheet> {
  final _ctrl = TextEditingController();
  List<Product> _results = [];

  @override
  void initState() {
    super.initState();
    final initial = widget.initialQuery?.trim() ?? '';
    if (initial.isNotEmpty) _ctrl.text = initial;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _results = context.read<ProductProvider>().searchProducts(initial);
      setState(() {});
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _runSearch(String q) {
    setState(() {
      _results = context.read<ProductProvider>().searchProducts(q);
    });
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final height = MediaQuery.of(context).size.height * 0.85;

    return SizedBox(
      height: height,
      child: Column(
        children: [
          const SizedBox(height: 8),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey.shade400,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title ??
                        loc?.translate('search_product_by_name') ??
                        'Search by name',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _ctrl,
              autofocus: true,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: widget.hint ??
                    loc?.translate('type_product_name') ??
                    'Type product name…',
                border: const OutlineInputBorder(),
                isDense: true,
                suffixIcon: _ctrl.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _ctrl.clear();
                          _runSearch('');
                        },
                      ),
              ),
              onChanged: _runSearch,
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _results.isEmpty
                ? Center(
                    child: Text(
                      loc?.translate('no_products_found') ?? 'No products found',
                    ),
                  )
                : ListView.separated(
                    itemCount: _results.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final p = _results[i];
                      final noBarcode =
                          p.barcode.isEmpty || p.barcode.toUpperCase().startsWith('NB-');
                      return ListTile(
                        leading: Icon(
                          noBarcode ? Icons.label_outline : Icons.qr_code_2,
                        ),
                        title: Text(p.name),
                        subtitle: Text(
                          [
                            if (p.barcode.isNotEmpty) p.barcode,
                            p.categoryName,
                            '${loc?.translate('stock') ?? 'Stock'}: ${p.stock}',
                          ].join(' · '),
                        ),
                        onTap: () => Navigator.pop(context, p),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
