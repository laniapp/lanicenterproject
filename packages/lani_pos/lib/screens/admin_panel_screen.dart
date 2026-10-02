import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';
import 'package:provider/provider.dart';
import '../providers/product_provider.dart';
import '../widgets/product_list_item.dart';
import './add_edit_product_screen.dart';
import '../helpers/app_localizations.dart';
import '../helpers/responsive.dart';
import '../widgets/elegant_logo_animation.dart';

class _MiniAdminButton extends StatelessWidget {
  final VoidCallback onPressed;
  final String label;
  final IconData icon;
  const _MiniAdminButton({required this.onPressed, required this.label, required this.icon});

  @override
  Widget build(BuildContext context) {
    final compact = AppResponsive.isCompact(context);
    return SizedBox(
      width: compact ? double.infinity : 220,
      child: LaniSpringTap(
        onTap: onPressed,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: LaniPos.primary,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: LaniPos.primary.withValues(alpha: 0.22),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: SizedBox(
            height: 44,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 18, color: Colors.white),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AdminPanelScreen extends StatefulWidget {
  static const String routeName = 'admin';

  const AdminPanelScreen({super.key});

  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshProducts());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshProducts() async {
    setState(() => _loading = true);
    await Provider.of<ProductProvider>(context, listen: false).fetchAndSetProducts();
    if (mounted) setState(() => _loading = false);
  }

  void _showCsvImportDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocalizations.of(context)?.importProductsFile ?? 'Import Products from File'),
        content: SizedBox(
          width: AppResponsive.dialogWidth(context),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  AppLocalizations.of(context)?.translate('csv_prepare_guidelines') ??
                      AppLocalizations.of(context)?.csvGuidelines ??
                      'Please prepare a CSV file according to these guidelines:',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                Text('1. ${AppLocalizations.of(context)?.csvFormatRequirement ?? 'Make sure the file is in CSV format.'}'),
                const SizedBox(height: 4),
                Text('2. ${AppLocalizations.of(context)?.firstRowColumns ?? 'The first row should contain column names.'}'),
                const SizedBox(height: 10),
                Text(
                  AppLocalizations.of(context)?.translate('required_columns') ??
                      AppLocalizations.of(context)?.requiredColumns ??
                      'Required columns (must exist):',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Text(AppLocalizations.of(context)?.requiredFields ??
                    ' - name\n - categoryname\n - price\n - wholesaleprice\n - wholesalerprice'),
                const SizedBox(height: 8),
                Text(
                  AppLocalizations.of(context)?.translate('barcode_optional_hint') ??
                      'Barcode is optional. Leave empty for products without barcode (auto NB-xxxxxx).',
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(AppLocalizations.of(context)?.cancel ?? 'Cancel'),
          ),
          LaniPrimaryButton(
            expand: false,
            label: AppLocalizations.of(context)?.chooseFile ?? 'Choose File',
            onPress: () {
              Navigator.of(ctx).pop();
              _pickAndImportCsv(context);
            },
          ),
        ],
      ),
    );
  }

  Future<void> _pickAndImportCsv(BuildContext context) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv'],
    );
    if (!context.mounted) return;

    if (result != null && result.files.single.path != null) {
      final filePath = result.files.single.path!;
      final productProvider = Provider.of<ProductProvider>(context, listen: false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)?.importingData ?? 'Importing data...')),
      );

      final String message = await productProvider.addProductsFromCsv(filePath);
      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: message.startsWith('Error') ? LaniOcean.danger : LaniOcean.success,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = AppResponsive.isCompact(context);
    final loc = AppLocalizations.of(context);
    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: LaniSearchField(
              controller: _searchCtrl,
              hint: loc?.translate('search_product_by_name') ?? 'Search by name or barcode…',
              onChanged: (v) => setState(() => _query = v),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _query = '');
                      },
                    ),
            ),
          ),
          Expanded(
            child: _loading
                ? Center(child: ElegantLogoAnimation(size: AppResponsive.splashLogoSize(context).clamp(100, 160)))
                : RefreshIndicator(
                    onRefresh: _refreshProducts,
                    child: Consumer<ProductProvider>(
                      builder: (ctx, productsData, child) {
                        final items = _query.trim().isEmpty
                            ? productsData.items
                            : productsData.searchProducts(_query, limit: 5000);
                        if (items.isEmpty) {
                          return ListView(
                            children: [
                              const SizedBox(height: 80),
                              Center(
                                child: Text(
                                  loc?.translate('no_products_found') ?? 'No products found',
                                  style: TextStyle(color: LaniOcean.muted),
                                ),
                              ),
                            ],
                          );
                        }
                        return LaniFadeRise(
                          child: ListView.builder(
                            padding: EdgeInsets.fromLTRB(8, 8, 8, compact ? 160 : 220),
                            itemCount: items.length,
                            itemBuilder: (_, i) => Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: ProductListItem(
                                id: items[i].id,
                                name: items[i].name,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
      floatingActionButtonLocation:
          compact ? FloatingActionButtonLocation.centerFloat : FloatingActionButtonLocation.endFloat,
      floatingActionButton: Padding(
        padding: EdgeInsets.symmetric(horizontal: compact ? 16 : 0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: compact ? CrossAxisAlignment.stretch : CrossAxisAlignment.end,
          children: [
            _MiniAdminButton(
              onPressed: () => _showCsvImportDialog(context),
              label: AppLocalizations.of(context)?.importFromFile ?? 'واردکردن لەڕێگەی فایلەوە',
              icon: Icons.file_upload,
            ),
            const SizedBox(height: 10),
            _MiniAdminButton(
              onPressed: () =>
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const AddEditProductScreen())),
              label: AppLocalizations.of(context)?.translate('new_item') ??
                  AppLocalizations.of(context)?.newBook ??
                  'New Item',
              icon: Icons.add_box_outlined,
            ),
          ],
        ),
      ),
    );
  }
}
