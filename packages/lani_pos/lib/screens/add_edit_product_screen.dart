import 'package:file_picker/file_picker.dart' show FileType;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/product.dart';
import '../providers/product_provider.dart';
import '../providers/category_provider.dart';
import '../providers/settings_provider.dart';
import '../models/category.dart';
import '../helpers/app_localizations.dart';
import '../helpers/restore_products_helper.dart';
import '../helpers/image_optimizer.dart';
import '../helpers/picked_file_helper.dart';
import '../helpers/platform_capabilities.dart';
import '../widgets/product_image.dart';

class AddEditProductScreen extends StatefulWidget {
  const AddEditProductScreen({super.key});

  @override
  State<AddEditProductScreen> createState() => _AddEditProductScreenState();
}

class _AddEditProductScreenState extends State<AddEditProductScreen> {
  final _formKey = GlobalKey<FormState>();
  String? _selectedCategoryName;
  var _editedProduct = Product(id: '', barcode: '', name: '', categoryName: '');
  var _isInit = true;
  var _isLoading = false;
  final _nameController = TextEditingController();
  final _barcodeController = TextEditingController();
  final _summaryController = TextEditingController();
  final _sizeController = TextEditingController();
  final _stockController = TextEditingController();
  final _thresholdController = TextEditingController();
  final _unitsPerPackController = TextEditingController();
  final _priceController = TextEditingController();
  final _wholesalePriceController = TextEditingController();
  final _wholesalerPriceController = TextEditingController();
  List<String> _imagePaths = [];
  bool _trackLots = false;
  @override
  void didChangeDependencies() {
    if (_isInit) {
      final productId = ModalRoute.of(context)?.settings.arguments as String?;
      if (productId != null) {
        // --- FIX STARTS HERE ---
        final foundProduct = Provider.of<ProductProvider>(context, listen: false).findById(productId);
        if (foundProduct != null) {
          _editedProduct = foundProduct;
          _selectedCategoryName = _editedProduct.categoryName;
          _nameController.text = _editedProduct.name;
          _barcodeController.text = _editedProduct.barcode;
          _summaryController.text = _editedProduct.summary ?? '';
          _sizeController.text = _editedProduct.size ?? '';
          _stockController.text = _editedProduct.stock.toString();
          _thresholdController.text = _editedProduct.lowStockThreshold.toString();
          _unitsPerPackController.text = _editedProduct.unitsPerPack.toString();
          _trackLots = _editedProduct.trackLots;
          _priceController.text = _editedProduct.price.toString();
          _wholesalePriceController.text = _packPriceText(_editedProduct.wholesalePrice);
          _wholesalerPriceController.text = _packPriceText(_editedProduct.wholesalerPrice);
          _imagePaths = List<String>.from(_editedProduct.imagePaths);
        }
      } else {
  // Set default values for new products
  _stockController.text = '0';
  _thresholdController.text = '5';
  _unitsPerPackController.text = '12';
  _selectedCategoryName = null;
      }
    }
    _isInit = false;
    super.didChangeDependencies();
  }

  @override
  void dispose() {
  _nameController.dispose();
  _barcodeController.dispose();
  _summaryController.dispose();
  _sizeController.dispose();
  _stockController.dispose();
  _thresholdController.dispose();
  _unitsPerPackController.dispose();
  _priceController.dispose();
  _wholesalePriceController.dispose();
  _wholesalerPriceController.dispose();
  super.dispose();
  }

  /// Dropdown items use category ids. Products store the category name.
  String? _categoryIdForDropdown(List<Category> categories, String stored) {
    if (stored.isEmpty) return null;
    final byId = categories.where((c) => c.id == stored).toList();
    if (byId.length == 1) return byId.first.id;
    final byName = categories
        .where((c) => c.name.toLowerCase() == stored.toLowerCase())
        .toList();
    if (byName.isEmpty) return null;
    return byName.first.id;
  }

  /// Form fields always show 12-piece pack price (= stored per-piece × 12).
  String _packPriceText(double perPiece) {
    if (perPiece <= 0) return '';
    final pack = perPiece * 12.0;
    return pack == pack.roundToDouble() ? pack.toStringAsFixed(0) : pack.toStringAsFixed(2);
  }

  double _parsePrice(String value) => double.tryParse(value.replaceAll(',', '').trim()) ?? 0.0;

  String? _perPieceHint(TextEditingController controller) {
    final pack = _parsePrice(controller.text);
    if (pack <= 0) return null;
    final per = pack / 12.0;
    final perText = per == per.roundToDouble() ? per.toStringAsFixed(0) : per.toStringAsFixed(2);
    return '${AppLocalizations.of(context)?.translate('per_piece_after_save') ?? 'Per piece after save'}: $perText';
  }

  Future<String?> _optimizeIntoProductImages(String sourcePath) async {
    return ImageOptimizer.optimizeToProductImages(sourcePath);
  }

  Future<void> _pickProductImages() async {
    final paths = await PickedFileHelper.pickAndMaterialize(
      type: FileType.image,
      allowMultiple: true,
    );
    if (paths.isEmpty) return;
    final added = <String>[];
    for (final path in paths) {
      final dest = await _optimizeIntoProductImages(path);
      if (dest != null) added.add(dest);
    }
    if (!mounted || added.isEmpty) return;
    setState(() => _imagePaths = [..._imagePaths, ...added]);
  }

  Future<bool> _ensureCameraPermission() async {
    if (!PosPlatform.supportsCameraCapture) return true;

    var status = await Permission.camera.status;
    if (status.isGranted || status.isLimited) return true;

    if (status.isDenied) {
      status = await Permission.camera.request();
      if (status.isGranted || status.isLimited) return true;
    }

    if (!mounted) return false;
    final loc = AppLocalizations.of(context);

    if (status.isPermanentlyDenied || status.isRestricted) {
      final openSettings = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(loc?.translate('camera_permission_title') ?? 'Camera Permission'),
          content: Text(
            loc?.translate('camera_permission_denied') ??
                'Camera access is required to take product photos. Please enable it in Settings.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(loc?.cancel ?? 'Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(loc?.translate('open_settings') ?? 'Open Settings'),
            ),
          ],
        ),
      );
      if (openSettings == true) {
        await openAppSettings();
      }
      return false;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          loc?.translate('camera_permission_needed') ??
              'Camera permission is needed to take a photo.',
        ),
      ),
    );
    return false;
  }

  Future<void> _takeProductPhoto() async {
    try {
      final allowed = await _ensureCameraPermission();
      if (!allowed) return;

      final picker = ImagePicker();
      final shot = await picker.pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.rear,
        imageQuality: 90,
        maxWidth: 1920,
      );
      if (shot == null) return;
      final dest = await _optimizeIntoProductImages(shot.path);
      if (!mounted || dest == null) return;
      setState(() => _imagePaths = [..._imagePaths, dest]);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)?.translate('camera_unavailable') ??
                'Camera is not available: $e',
          ),
        ),
      );
    }
  }

  Future<void> _saveForm() async {
    final isValid = _formKey.currentState!.validate();
    if (!isValid) {
      return;
    }
    _formKey.currentState!.save();
    setState(() => _isLoading = true);
    double parsePrice(String value) => double.tryParse(value.replaceAll(',', '').trim()) ?? 0.0;
    final wholesalePackInput = parsePrice(_wholesalePriceController.text);
    final wholesalerPackInput = parsePrice(_wholesalerPriceController.text);

    // Wholesale / wholesaler fields are always entered as 12-piece pack prices.
    // Store per-piece so cashier sells 1 pc at pack÷12.
    final wholesalePerPiece = wholesalePackInput > 0 ? (wholesalePackInput / 12.0) : 0.0;
    final wholesalerPerPiece = wholesalerPackInput > 0 ? (wholesalerPackInput / 12.0) : 0.0;

    final productProvider = Provider.of<ProductProvider>(context, listen: false);
    final categoryProvider = Provider.of<CategoryProvider>(context, listen: false);
    var barcode = _barcodeController.text.trim();
    if (barcode.isEmpty) {
      barcode = await productProvider.nextInternalBarcode();
    }
    if (!mounted) return;
    final newProduct = Product(
      id: _editedProduct.id,
      name: _nameController.text,
      barcode: barcode,
      categoryName: categoryProvider.getCategoryName(_selectedCategoryName!),
      summary: _summaryController.text,
      size: _sizeController.text,
      stock: int.tryParse(_stockController.text) ?? 0,
      price: parsePrice(_priceController.text),
      wholesalePrice: wholesalePerPiece,
      wholesalerPrice: wholesalerPerPiece,
      imagePaths: _imagePaths,
      lowStockThreshold: int.tryParse(_thresholdController.text) ?? 5,
      unitsPerPack: int.tryParse(_unitsPerPackController.text) ?? 1,
      trackLots: _trackLots,
      reorderPoint: _editedProduct.reorderPoint,
      reorderQty: _editedProduct.reorderQty,
    );
    try {
      if (newProduct.id.isEmpty) {
        // Before adding new product, ensure barcode is not already used
        final existing = productProvider.findByBarcode(newProduct.barcode);
        if (existing != null) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(AppLocalizations.of(context)?.translate('this_item_already_exists') ?? AppLocalizations.of(context)?.itemAlreadyExists ?? 'This item already exists'), backgroundColor: Theme.of(context).colorScheme.primary),
            );
          }
          setState(() => _isLoading = false);
          return;
        }
        await productProvider.addProduct(newProduct);
      } else {
        await productProvider.updateProduct(newProduct.id, newProduct);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context)?.translate('success') ?? 'Saved successfully'), backgroundColor: Colors.green),
        );
        // Clear all fields for next entry
        _formKey.currentState!.reset();
        _nameController.clear();
        _barcodeController.clear();
        _summaryController.clear();
        _sizeController.clear();
        _stockController.text = '0';
        _priceController.clear();
        _wholesalePriceController.clear();
        _wholesalerPriceController.clear();
        _selectedCategoryName = null;
        _imagePaths = [];
        _editedProduct = Product(id: '', barcode: '', name: '', categoryName: '');
        setState(() {}); // Refresh UI
      }
    } catch (error) {
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(AppLocalizations.of(context)?.translate('an_error_occurred') ?? 'An Error Occurred'),
            content: Text(AppLocalizations.of(context)?.translate('problem_occurred_saving') ?? 'A problem occurred while saving'),
            actions: <Widget>[
              TextButton(
                child: Text(AppLocalizations.of(context)?.ok ?? 'OK'),
                onPressed: () {
                  Navigator.of(ctx).pop();
                },
              )
            ],
          ),
        );
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = Provider.of<CategoryProvider>(context).categories;
    final settings = Provider.of<SettingsProvider>(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(_editedProduct.id.isEmpty ?
            (AppLocalizations.of(context)?.translate('add_new_book') ?? 'Add New Item') :
            (AppLocalizations.of(context)?.translate('edit_book') ?? 'Edit Item')),
      ),
      body: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Form(
                key: _formKey,
                child: ListView(
                  children: <Widget>[
                    TextFormField(
                        controller: _nameController,
                        decoration: InputDecoration(
                            labelText: AppLocalizations.of(context)?.translate('product_name_label') ?? 'Product Name'),
                        validator: (v) => v!.isEmpty
                            ? (AppLocalizations.of(context)?.translate('please_fill_field_validation') ?? 'Please fill in this field')
                            : null),
                    const SizedBox(height: 8),
                    TextFormField(
                        controller: _barcodeController,
                        decoration: InputDecoration(
                            labelText: AppLocalizations.of(context)?.translate('barcode_label') ?? 'Barcode',
                            helperText: AppLocalizations.of(context)?.translate('barcode_optional_hint') ??
                                'Optional. Leave empty if product has no barcode (auto code NB-xxxxxx)'),
                        // Barcode is optional for products without a shop barcode.
                        ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: _categoryIdForDropdown(categories, _selectedCategoryName ?? ''),
                      hint: Text(AppLocalizations.of(context)?.translate('select_category_hint') ?? 'Select a category'),
                      items: () {
                        // Deduplicate by id in case of unexpected duplicates from DB
                        final seen = <String>{};
                        return categories.where((c) => seen.add(c.id)).map((Category category) {
                          return DropdownMenuItem<String>(
                            value: category.id,
                            child: Text(category.name),
                          );
                        }).toList();
                      }(),
                      onChanged: (newValue) {
                        setState(() {
                          _selectedCategoryName = newValue;
                        });
                      },
                      validator: (value) => value == null
                          ? (AppLocalizations.of(context)?.translate('please_select_category_validation') ?? 'Please select a category')
                          : null,
                    ),
                    const Divider(height: 24, thickness: 1),
                    // ...existing code...
                    TextFormField(
                      controller: _priceController,
                      decoration: InputDecoration(labelText: AppLocalizations.of(context)?.price ?? 'Price'),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      validator: (v) => v == null || v.trim().isEmpty ? (AppLocalizations.of(context)?.pleaseFillField ?? AppLocalizations.of(context)?.translate('please_fill_field') ?? 'Please fill in this field') : null),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _wholesalePriceController,
                      decoration: InputDecoration(
                        labelText: '${AppLocalizations.of(context)?.translate('wholesale_price_label') ?? 'Wholesale Price'} (12 pcs)',
                        helperText: _perPieceHint(_wholesalePriceController) ??
                            (AppLocalizations.of(context)?.translate('wholesale_12pcs_helper') ??
                                'Enter price for 12 pcs; saved as per-piece (÷12) for selling.'),
                      ),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      validator: (v) => v == null || v.trim().isEmpty ? (AppLocalizations.of(context)?.pleaseFillField ?? AppLocalizations.of(context)?.translate('please_fill_field') ?? 'Please fill in this field') : null),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _wholesalerPriceController,
                      decoration: InputDecoration(
                        labelText: '${AppLocalizations.of(context)?.translate('wholesaler_price_label') ?? 'Wholesaler Price'} (12 pcs)',
                        helperText: _perPieceHint(_wholesalerPriceController) ??
                            (AppLocalizations.of(context)?.translate('wholesale_12pcs_helper') ??
                                'Enter price for 12 pcs; saved as per-piece (÷12) for selling.'),
                      ),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      validator: (v) => v == null || v.trim().isEmpty ? (AppLocalizations.of(context)?.pleaseFillField ?? AppLocalizations.of(context)?.translate('please_fill_field') ?? 'Please fill in this field') : null),
                    const Divider(height: 24, thickness: 1),
                    if (settings.enableProductImages) ...[
                      Text(AppLocalizations.of(context)?.translate('product_photos') ?? 'Product Photos', style: const TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text(
                        AppLocalizations.of(context)?.translate('product_photos_hint') ??
                            'Add one photo per color. When selling, tap the photo that was ordered.',
                        style: TextStyle(color: Colors.grey[600], fontSize: 12),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (var i = 0; i < _imagePaths.length; i++)
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: ProductImage(
                                    storedPath: _imagePaths[i],
                                    width: 72,
                                    height: 72,
                                    placeholder: Icon(Icons.broken_image_outlined, color: Colors.grey.shade600),
                                  ),
                                ),
                                Positioned(
                                  top: -8,
                                  right: -8,
                                  child: IconButton(
                                    visualDensity: VisualDensity.compact,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                    icon: const Icon(Icons.cancel, color: Colors.red, size: 22),
                                    onPressed: () => setState(() => _imagePaths.removeAt(i)),
                                  ),
                                ),
                              ],
                            ),
                          if (PosPlatform.supportsCameraCapture)
                            OutlinedButton.icon(
                              onPressed: _takeProductPhoto,
                              icon: const Icon(Icons.photo_camera),
                              label: Text(AppLocalizations.of(context)?.translate('take_photo') ?? 'Take Photo'),
                            ),
                          OutlinedButton.icon(
                            onPressed: _pickProductImages,
                            icon: const Icon(Icons.photo_library_outlined),
                            label: Text(AppLocalizations.of(context)?.translate('choose_from_gallery') ?? 'Choose from Gallery'),
                          ),
                        ],
                      ),
                      const Divider(height: 24, thickness: 1),
                    ],
                    // Collapsible optional fields
                    Theme(
                      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        title: Text(AppLocalizations.of(context)?.translate('optionals') ?? 'Optionals'),
                        initiallyExpanded: false,
                        children: [
                          TextFormField(
                              controller: _stockController,
                              decoration: InputDecoration(
                                  labelText: AppLocalizations.of(context)?.translate('stock_quantity') ?? 'Stock (opening)'),
                              keyboardType: TextInputType.number),
                          const SizedBox(height: 8),
                          TextFormField(
                              controller: _thresholdController,
                              decoration: InputDecoration(
                                  labelText: AppLocalizations.of(context)?.translate('low_stock') ?? 'Low stock threshold'),
                              keyboardType: TextInputType.number),
                          const SizedBox(height: 8),
                          TextFormField(
                              controller: _unitsPerPackController,
                              decoration: const InputDecoration(labelText: 'Units per pack'),
                              keyboardType: TextInputType.number),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Track lots / expiry'),
                            value: _trackLots,
                            onChanged: (v) => setState(() => _trackLots = v),
                          ),
                          TextFormField(
                              controller: _sizeController,
                              decoration: InputDecoration(
                                  labelText: AppLocalizations.of(context)?.translate('book_size_optional') ?? 'Size / Dimension (Optional)')),
                          const SizedBox(height: 8),
                          TextFormField(
                              controller: _summaryController,
                              decoration: InputDecoration(
                                  labelText: AppLocalizations.of(context)?.translate('summary_optional') ?? 'Details / Notes (Optional)'),
                              maxLines: 3),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                icon: _isLoading
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white))
                    : const Icon(Icons.save),
                label: Text(AppLocalizations.of(context)?.save ?? 'Save'),
                onPressed: _isLoading ? null : _saveForm,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.restore),
                label: Text(AppLocalizations.of(context)?.translate('restore_products') ?? 'Recover deleted products'),
                onPressed: () async {
                  // Localize messages before awaiting to avoid using context across async gaps
                  final successLabel = AppLocalizations.of(context)?.translate('import_success') ?? 'Import complete';
                  final productProvider = Provider.of<ProductProvider>(context, listen: false);
                  // Run restore flow (helper no longer needs BuildContext)
                  final messenger = ScaffoldMessenger.of(context);
                  final summary = await RestoreProductsHelper.importProductsFromBackup();
                  // Refresh products
                  await productProvider.fetchAndSetProducts();
                  if (!mounted) return;
                  messenger.showSnackBar(
                    SnackBar(content: Text('$successLabel. Added: ${summary['added']}, Skipped: ${summary['skipped']}')),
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