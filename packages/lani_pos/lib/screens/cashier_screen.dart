import '../models/cart_item.dart' as model_cart;
import 'dart:ui' as ui;
import '../models/cashier_mode.dart';
import '../helpers/app_localizations.dart';
import '../helpers/responsive.dart';
import 'package:uuid/uuid.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/customer.dart';
import '../models/product.dart';
import '../providers/cart_provider.dart';
import '../providers/product_provider.dart';
import '../providers/invoice_provider.dart';
import '../providers/customer_provider.dart';
import '../providers/settings_provider.dart';
import '../helpers/auto_backup_service.dart';
import '../providers/sale_invoice_provider.dart';
import '../providers/user_provider.dart';
import '../widgets/role_display_widget.dart';
import '../widgets/product_image.dart';
import '../widgets/exchange_rates_board.dart';
import '../widgets/pos_register_motion.dart';

import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';
import 'dart:io';

import 'package:path/path.dart' as p;
import '../helpers/app_paths.dart';

import '../models/invoice_item.dart' as model_item;
import '../models/sale_invoice.dart';
import '../models/return_invoice.dart';
import '../models/debt_transaction.dart';
import '../helpers/cash_sell_pdf_invoice_helper.dart';
import '../helpers/debt_invoice_helper.dart';
import '../helpers/thermal_receipt_pdf_helper.dart';
import 'package:printing/printing.dart';
import '../helpers/currency_helper.dart';
import '../providers/accountant_close_provider.dart';
import '../providers/return_invoice_provider.dart';
import '../providers/category_provider.dart';
import '../models/category.dart';
import '../native_glass_slot.dart';

class CashierScreen extends StatefulWidget {
  static const String routeName = '/cashier';
  const CashierScreen({super.key});

  @override
  State<CashierScreen> createState() => _CashierScreenState();
}

enum _CashierPriceMode {
  retail,
  wholesale,
  wholesaler,
}

class _CashierScreenState extends State<CashierScreen> {
  final Map<String, List<model_cart.CartItem>> _heldCarts = {};

  /// Returns invoices subfolder under app storage (works on Windows + mobile).
  Future<String> _getInvoicesSubfolder(String subfolder) async {
    return AppPaths.invoicesSubfolder(subfolder);
  }

  /// Save the receipt, then open A4 or send the 80 mm slip to the printer.
  Future<void> _savePdfAndDeliver(
    Uint8List pdfBytes,
    String filename,
    String subfolder, {
    required bool thermal,
  }) async {
    try {
      final folder = await _getInvoicesSubfolder(subfolder);
      final filePath = p.join(folder, filename);
      final file = File(filePath);
      await file.writeAsBytes(pdfBytes);
      if (thermal) {
        await Printing.layoutPdf(
          name: filename,
          onLayout: (_) async => pdfBytes,
        );
      } else {
        await AppPaths.openFile(filePath);
      }
    } catch (e) {
      debugPrint('Error saving or printing receipt: $e');
    }
  }
  // --- STUB FIELDS FOR RETURN/KEYBOARD/STATE ---
  final TextEditingController _returnInvoiceController = TextEditingController();
  dynamic _foundReturnInvoice;
  final List<model_item.InvoiceItem> _itemsToReturn = [];
  List<model_cart.CartItem> _currentSortedItems = [];
  String _sortBy = 'name';
  bool _isAscending = true;
  bool _isFetchingRate = false;

  void _toggleSortDirection() {
    setState(() {
      _isAscending = !_isAscending;
    });
  }

  void _setSortBy(String sortBy) {
    setState(() {
      _sortBy = sortBy;
      _isAscending = true;
    });
  }
  final FocusNode _keyboardFocusNode = FocusNode();
  CashierMode _mode = CashierMode.sale;
  _CashierPriceMode _priceMode = _CashierPriceMode.retail;
  final TextEditingController _barcodeController = TextEditingController();
  final FocusNode _barcodeFocusNode = FocusNode();
  String? _selectedCartItemId;
  final _uuid = Uuid();
  bool _saleLoaderOpen = false;

  void _showSaleLoader() {
    if (_saleLoaderOpen || !mounted) return;
    _saleLoaderOpen = true;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (c) => const Center(child: CircularProgressIndicator()),
    );
  }

  void _hideSaleLoader() {
    if (!_saleLoaderOpen) return;
    _saleLoaderOpen = false;
    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _barcodeController.dispose();
    _barcodeFocusNode.dispose();
    super.dispose();
  }

  void _showExchangeRateOverrideDialog(Customer customer) {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final TextEditingController rateController = TextEditingController(
      text: settings.getCurrentExchangeRate().toStringAsFixed(2),
    );
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(AppLocalizations.of(context)?.translate('override_exchange_rate') ?? 'Override Exchange Rate'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(AppLocalizations.of(context)?.translate('enter_exchange_rate_for_this_sale') ?? 'Enter the exchange rate to use for this sale (IQD per 1 USD):'),
              const SizedBox(height: 12),
              TextField(
                controller: rateController,
                keyboardType: TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context)?.translate('exchange_rate_label') ?? 'Exchange Rate',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.currency_exchange),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                (AppLocalizations.of(context)?.translate('default_rate_is') ?? 'Default: ') + settings.getCurrentExchangeRate().toStringAsFixed(2),
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(AppLocalizations.of(context)?.cancel ?? 'Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                double? overrideRate = double.tryParse(rateController.text);
                if (overrideRate == null || overrideRate <= 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(AppLocalizations.of(context)?.translate('invalid_exchange_rate') ?? 'Invalid exchange rate'), backgroundColor: LaniOcean.danger),
                  );
                  return;
                }
                Navigator.of(ctx).pop();
                _processDebtSale(customer, overrideRate: overrideRate);
              },
              child: Text(AppLocalizations.of(context)?.ok ?? 'OK'),
            ),
          ],
        );
      },
    );
  }

  double? _resolveProductPrice(Product product, InvoiceProvider invoiceProvider) {
    final price = switch (_priceMode) {
      _CashierPriceMode.retail => product.price,
      _CashierPriceMode.wholesale => product.wholesalePrice,
      _CashierPriceMode.wholesaler => product.wholesalerPrice,
    };
    if (price > 0) {
      return price;
    }
    final latestSellPrice = invoiceProvider.getLatestSellPrice(product.id);
    if (latestSellPrice != null && latestSellPrice > 0) {
      return latestSellPrice;
    }
    return null;
  }

  void _applyPriceModeToCurrentCart() {
    final cart = Provider.of<CartProvider>(context, listen: false);
    final productProvider = Provider.of<ProductProvider>(context, listen: false);
    final invoiceProvider = Provider.of<InvoiceProvider>(context, listen: false);
    final updates = <String, double>{};

    for (final item in cart.items.values) {
      final product = productProvider.findById(item.productId);
      if (product == null) {
        continue;
      }
      final resolvedPrice = _resolveProductPrice(product, invoiceProvider);
      if (resolvedPrice != null && resolvedPrice != item.price) {
        updates[item.productId] = resolvedPrice;
      }
    }

    if (updates.isNotEmpty) {
      cart.updateItemPrices(updates);
    }
  }

  void _onBarcodeSubmitted(String input) {
    if (input.isEmpty) {
      _barcodeFocusNode.requestFocus();
      return;
    }
    PosNativeGlassSlot.haptic?.call();
    if (input.startsWith('*')) {
      _changeSelectedItemQuantity(input);
    } else {
      _addProductByBarcode(input);
    }
    _barcodeController.clear();
    // Ensure barcode field regains focus after scan
    Future.delayed(Duration(milliseconds: 100), () {
      if (mounted) _barcodeFocusNode.requestFocus();
    });
  }

  void _changeSelectedItemQuantity(String input) {
    final cart = Provider.of<CartProvider>(context, listen: false);
    if (cart.items.isEmpty) return;
    final quantityStr = input.substring(1);
    final quantity = int.tryParse(quantityStr);
    String? itemId = _selectedCartItemId ?? (cart.items.isNotEmpty ? cart.items.keys.last : null);
    if (quantity != null && quantity > 0 && itemId != null) {
      cart.updateQuantity(itemId, quantity);
      setState(() {
        _selectedCartItemId = null;
      });
    } else {
      _showErrorSnackBar(AppLocalizations.of(context)?.invalidQuantityAmount ?? 'Invalid quantity amount');
    }
  }

  void _addProductByBarcode(String barcode) {
    final productProvider = Provider.of<ProductProvider>(context, listen: false);
    final invoiceProvider = Provider.of<InvoiceProvider>(context, listen: false);
    final cart = Provider.of<CartProvider>(context, listen: false);
    final settings = Provider.of<SettingsProvider>(context, listen: false);

    final product = productProvider.findByBarcode(barcode);
    if (product == null) {
      _showErrorSnackBar(AppLocalizations.of(context)?.productWithBarcodeNotFound ?? 'Product with this barcode not found');
      return;
    }

    final sellPrice = _resolveProductPrice(product, invoiceProvider);
    if (sellPrice == null) {
      _showErrorSnackBar(AppLocalizations.of(context)?.translate('selected_price_mode_not_set') ?? 'The selected price for this mode is not set', isWarning: true);
      return;
    }

    _addProductToCart(product, sellPrice, cart, settings);
  }

  Future<void> _addProductToCart(
    Product product,
    double sellPrice,
    CartProvider cart,
    SettingsProvider settings,
  ) async {
    String? selectedImagePath;
    if (settings.enableProductImages && product.hasImage) {
      if (product.hasMultipleImages) {
        selectedImagePath = await _pickProductPhoto(product);
        if (selectedImagePath == null) return;
      } else {
        selectedImagePath = product.primaryImagePath == null
            ? null
            : p.basename(product.primaryImagePath!);
      }
    }

    cart.addItem(product.id, sellPrice, product.name, 0.0, selectedImagePath: selectedImagePath);
  }

  Future<String?> _pickProductPhoto(Product product) async {
    final loc = AppLocalizations.of(context);
    final paths = product.imagePaths;
    return showPosEaseDialog<String>(
      context: context,
      sheet: true,
      builder: (ctx) {
        final width = MediaQuery.sizeOf(ctx).width;
        final sheetWidth = width > 584 ? 560.0 : width - 24;
        return Padding(
          padding: EdgeInsets.fromLTRB(12, 0, 12, 12 + MediaQuery.viewInsetsOf(ctx).bottom),
          child: SizedBox(
            width: sheetWidth,
            child: Material(
              color: Theme.of(ctx).scaffoldBackgroundColor,
              borderRadius: BorderRadius.circular(20),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      loc?.translate('select_photo') ?? 'Select photo / color',
                      style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 12),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.46),
                      child: SingleChildScrollView(
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            for (var i = 0; i < paths.length; i++)
                              PosEaseIn(
                                delay: Duration(milliseconds: (i > 6 ? 6 : i) * 28),
                                child: LaniTapScale(
                                  onTap: () => Navigator.of(ctx).pop(p.basename(paths[i])),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: LaniSurfaces.raisedOf(ctx),
                                      borderRadius: BorderRadius.circular(12),
                                      boxShadow: LaniSurfaces.elevationSoft,
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: ProductImage(
                                        storedPath: paths[i],
                                        width: 100,
                                        height: 100,
                                        placeholder: const Icon(
                                          Icons.broken_image_outlined,
                                          color: LaniOcean.muted,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TextButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: Text(loc?.cancel ?? 'Cancel'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _showProductSearchDialog() {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    if (settings.phoneFriendlyMode) {
      _showPhoneProductBrowser();
      return;
    }
    final productProvider = Provider.of<ProductProvider>(context, listen: false);
    showPosEaseDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(AppLocalizations.of(context)?.searchForProduct ?? 'Search for Product'),
          content: Autocomplete<Product>(
            optionsBuilder: (TextEditingValue textEditingValue) {
              if (textEditingValue.text == '') {
                return const Iterable<Product>.empty();
              }
              return productProvider.items.where((Product option) {
                return option.name.toLowerCase().contains(textEditingValue.text.toLowerCase());
              });
            },
            displayStringForOption: (Product option) => option.name,
            onSelected: (Product selection) {
              _addProductByBarcode(selection.barcode);
              Navigator.of(ctx).pop();
            },
          ),
        );
      },
    );
  }

  Widget _catalog({required bool embedded, bool listen = true}) {
    final productProvider = Provider.of<ProductProvider>(context, listen: listen);
    final invoiceProvider = Provider.of<InvoiceProvider>(context, listen: false);
    final settings = Provider.of<SettingsProvider>(context, listen: listen);
    final cart = Provider.of<CartProvider>(context, listen: false);
    final loc = AppLocalizations.of(context);
    return _PosCatalogDialog(
      embedded: embedded,
      products: productProvider,
      settings: settings,
      priceOf: (product) => _resolveProductPrice(product, invoiceProvider),
      formatPrice: (amount) => CurrencyHelper.formatAmount(context, amount),
      onMissingPrice: () {
        _showErrorSnackBar(
          loc?.translate('selected_price_mode_not_set') ??
              'The selected price for this mode is not set',
          isWarning: true,
        );
      },
      onPicked: (product, price) => _addProductToCart(product, price, cart, settings),
    );
  }

  void _showPhoneProductBrowser() {
    showPosEaseDialog(
      context: context,
      sheet: true,
      builder: (ctx) {
        final mq = MediaQuery.of(ctx);
        final inner = mq.size.height - mq.padding.top - mq.padding.bottom;
        final h = (inner - 28).clamp(280.0, inner);
        return SizedBox(
          width: mq.size.width,
          height: h,
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            child: Material(
              color: Theme.of(ctx).scaffoldBackgroundColor,
              child: _catalog(embedded: false, listen: false),
            ),
          ),
        );
      },
    );
  }

  void _showPaymentOptions() {
    final cart = Provider.of<CartProvider>(context, listen: false);
    if (cart.items.isEmpty) return;
    showPosEaseDialog(
      context: context,
      sheet: true,
      builder: (ctx) => _PosTenderMethodSheet(
        onCash: () {
          Navigator.of(ctx).pop();
          _showCashPaymentDialog();
        },
        onCredit: () async {
          Navigator.of(ctx).pop();
          final customerProvider = Provider.of<CustomerProvider>(context, listen: false);
          if (customerProvider.customers.isEmpty) {
            try { await customerProvider.fetchAndSetCustomers(); } catch (_) {}
          }
          if (!mounted) return;
          _showCustomerSelectionForDebtDialog();
        },
      ),
    );
  }

  void _showCashPaymentDialog() {
    final cart = Provider.of<CartProvider>(context, listen: false);
    final salesInvoiceProvider = Provider.of<SaleInvoiceProvider>(context, listen: false);
    final userProvider = Provider.of<UserProvider>(context, listen: false);

    showPosEaseDialog(
      context: context,
      barrierDismissible: false,
      sheet: true,
      builder: (ctx) => _PaymentDialog(
        totalAmount: cart.totalAmount,
        onPaymentSuccess: (amountPaid, changeDue) async {
          Navigator.of(ctx).pop();

          _showSaleLoader();

          try {
            // Capture UI strings before any await (BuildContext safety).
            final loc = AppLocalizations.of(context);
            final invalidCartMsg = loc?.translate('invalid_cart_item_data') ??
                'Invalid cart item data (empty id/title or non-positive quantity).';
            final outOfStockMsg = loc?.translate('out_of_stock') ?? 'Not enough stock';
            final stockWord = loc?.translate('stock') ?? 'available';
            final cashCustomerName = loc?.cashCustomer ?? 'Cash Customer';
            final lowStockTitle = loc?.translate('low_stock') ?? 'Low stock';
            final overrideLabel = loc?.translate('override') ?? 'Override';
            final cancelLabel = loc?.cancel ?? 'Cancel';
            final overrideTemplate = loc?.translate('low_stock_admin_override') ??
                '{title}: need {qty}, available {available}. Override as admin?';

            // Validate cart items before proceeding
            final cartItems = cart.items.values.toList();
            for (final ci in cartItems) {
              if (ci.productId.isEmpty || ci.title.trim().isEmpty || ci.quantity <= 0) {
                throw Exception(invalidCartMsg);
              }
            }

            // Oversell guard: available = sellable − reserved
            final productProvider = Provider.of<ProductProvider>(context, listen: false);
            final isAdmin = userProvider.isAdmin;
            for (final ci in cartItems) {
              final available = await productProvider.availableQty(ci.productId);
              if (ci.quantity > available) {
                if (!isAdmin) {
                  throw Exception(
                    '${ci.title}: $outOfStockMsg ($available $stockWord)',
                  );
                }
                if (!mounted) {
                  _hideSaleLoader();
                  return;
                }
                final override = await showDialog<bool>(
                  context: context,
                  builder: (dCtx) {
                    final msg = overrideTemplate
                        .replaceAll('{title}', ci.title)
                        .replaceAll('{qty}', '${ci.quantity}')
                        .replaceAll('{available}', '$available');
                    return AlertDialog(
                      title: Text(lowStockTitle),
                      content: Text(msg),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dCtx, false),
                          child: Text(cancelLabel),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(dCtx, true),
                          child: Text(overrideLabel),
                        ),
                      ],
                    );
                  },
                );
                if (override != true) {
                  _hideSaleLoader();
                  return;
                }
              }
            }

            // Build invoice (ID will be regenerated in provider)
            final saleInvoiceToSave = SaleInvoice(
              id: _uuid.v4(),
              customerName: cashCustomerName,
              paymentMethod: 'cash',
              userId: userProvider.currentUser?.id ?? 'unknown',
              items: cartItems.map((ci) {
                final product = productProvider.findById(ci.productId);
                final wacAtSale = product?.currentWac ?? 0.0;
                return model_item.InvoiceItem(
                  productId: ci.productId,
                  productName: ci.title,
                  quantity: ci.quantity,
                  purchasePrice: 0.0,
                  salePrice: ci.price,
                  wacAtSale: wacAtSale,
                  selectedImagePath: ci.selectedImagePath,
                );
              }).toList(),
              totalAmount: cart.subtotal,
              discount: cart.discountAmount,
              amountPaid: amountPaid,
              changeDue: changeDue,
              date: DateTime.now(),
            );

            // Save invoice to DB and get the assigned ID
            final savedInvoiceId = await salesInvoiceProvider.addSaleInvoice(saleInvoiceToSave);
            // update the local object id so subsequent operations (PDF filename, display) use the DB-assigned id
            final saleInvoiceSaved = SaleInvoice(
              id: savedInvoiceId,
              customerId: saleInvoiceToSave.customerId,
              customerName: saleInvoiceToSave.customerName,
              paymentMethod: saleInvoiceToSave.paymentMethod,
              items: saleInvoiceToSave.items,
              totalAmount: saleInvoiceToSave.totalAmount,
              discount: saleInvoiceToSave.discount,
              amountPaid: saleInvoiceToSave.amountPaid,
              changeDue: saleInvoiceToSave.changeDue,
              date: saleInvoiceToSave.date,
              userId: saleInvoiceToSave.userId,
            );

            // Clear cart after save
            cart.clear();

            // Close blocking loader as soon as the sale is committed.
            _hideSaleLoader();

            // Generate and save PDF invoice (non-blocking for checkout UX)
            if (mounted) {
              try {
                final settings = Provider.of<SettingsProvider>(context, listen: false);
                final loc = AppLocalizations.of(context)!;

                final thermal = settings.cashierReceiptThermal;
                final pdfBytes = thermal
                    ? await ThermalReceiptPdfHelper.generateCashReceipt(
                        cartItems: saleInvoiceSaved.items,
                        subtotal: saleInvoiceSaved.totalAmount,
                        discountAmount: saleInvoiceSaved.discount,
                        totalAmount: saleInvoiceSaved.totalAmount - saleInvoiceSaved.discount,
                        amountPaid: saleInvoiceSaved.amountPaid,
                        changeDue: saleInvoiceSaved.changeDue,
                        settingsProvider: settings,
                        loc: loc,
                        cashierName: userProvider.currentUser?.name,
                        soldAt: saleInvoiceSaved.date,
                      )
                    : await PdfInvoiceHelper.generateInvoice(
                        invoiceId: saleInvoiceSaved.id,
                        cartItems: saleInvoiceSaved.items,
                        subtotal: saleInvoiceSaved.totalAmount,
                        discountAmount: saleInvoiceSaved.discount,
                        totalAmount: saleInvoiceSaved.totalAmount - saleInvoiceSaved.discount,
                        amountPaid: saleInvoiceSaved.amountPaid,
                        changeDue: saleInvoiceSaved.changeDue,
                        settingsProvider: settings,
                        loc: loc,
                        cashierName: userProvider.currentUser?.name,
                      );

                await _savePdfAndDeliver(
                  pdfBytes,
                  thermal
                      ? 'cash_receipt_${saleInvoiceSaved.id}.pdf'
                      : 'cash_invoice_${saleInvoiceSaved.id}.pdf',
                  'cash sells',
                  thermal: thermal,
                );

                // Trigger auto-backup on activity if configured
                try {
                  final autoBackup = AutoBackupService(settingsProvider: settings);
                  await autoBackup.notifyActivity();
                } catch (_) {}

                debugPrint('PDF invoice generated and saved successfully for cash sale: ${saleInvoiceToSave.id}, ${pdfBytes.length} bytes');
              } catch (pdfError) {
                debugPrint('Error generating PDF invoice: $pdfError');
                // Continue with success message even if PDF generation fails
              }
            }

            // Success feedback
            if (mounted) {
              final loc = AppLocalizations.of(context);
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(loc?.cashSaleCompleted ?? loc?.success ?? 'Success'),
                backgroundColor: LaniOcean.success,
                duration: const Duration(seconds: 2),
              ));
            }
          } catch (e) {
            debugPrint('Cash sale failed: $e');
            _hideSaleLoader();
            if (mounted) {
              await showDialog(
                context: context,
                builder: (c) => AlertDialog(
                  title: Text(AppLocalizations.of(context)?.translate('an_error_occurred_title') ?? AppLocalizations.of(context)?.anErrorOccurred ?? 'An Error Occurred'),
                  content: Text('${AppLocalizations.of(context)?.translate('sale_print_operation_failed') ?? 'Sale operation failed'}\n\n$e'),
                  actions: [TextButton(onPressed: () => Navigator.of(c).pop(), child: Text(AppLocalizations.of(context)?.ok ?? 'OK'))],
                ),
              );
            }
          } finally {
            _hideSaleLoader();
          }
        },
      ),
    );
  }

  void _showCustomerSelectionForDebtDialog() {
    String searchQuery = '';
    Customer? selectedCustomer;
    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dCtx, dSetState) {
            final customerProvider = Provider.of<CustomerProvider>(dCtx); // listen true
            final allCustomers = customerProvider.customers;
            if (allCustomers.isEmpty) {
              // Still loading initial fetch
              return const AlertDialog(
                content: SizedBox(height: 120, child: Center(child: CircularProgressIndicator())),
              );
            }
            final filteredCustomers = allCustomers.where((customer) {
              return customer.name.toLowerCase().contains(searchQuery.toLowerCase()) ||
                     customer.phone.toLowerCase().contains(searchQuery.toLowerCase());
            }).toList()
              ..sort((a, b) => a.name.compareTo(b.name));

            return AlertDialog(
              title: Row(
                children: [
                  Icon(Icons.person_add, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 8),
                  Text(AppLocalizations.of(context)?.selectCustomerForCredit ?? 'Select Customer for Credit'),
                ],
              ),
              content: SizedBox(
                width: double.maxFinite,
                height: AppResponsive.dialogMaxHeight(context, fraction: 0.55),
                child: Column(
                  children: [
                    TextField(
                      decoration: InputDecoration(
                        labelText: AppLocalizations.of(context)?.searchByNameOrPhone ?? 'Search by name or phone',
                        prefixIcon: const Icon(Icons.search),
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (value) => dSetState(() {
                        searchQuery = value;
                        if (selectedCustomer != null &&
                            !allCustomers.where((customer) {
                              return customer.name.toLowerCase().contains(searchQuery.toLowerCase()) ||
                                     customer.phone.toLowerCase().contains(searchQuery.toLowerCase());
                            }).contains(selectedCustomer)) {
                          selectedCustomer = null;
                        }
                      }),
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: filteredCustomers.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.person_off, size: 64, color: Colors.grey),
                                  const SizedBox(height: 16),
                                  Text(AppLocalizations.of(context)?.noCustomerFound ?? 'No customer found'),
                                ],
                              ),
                            )
                          : ListView.builder(
                              itemCount: filteredCustomers.length,
                              itemBuilder: (context, index) {
                                final customer = filteredCustomers[index];
                                final isSelected = selectedCustomer?.id == customer.id;
                                return Card(
                                  margin: const EdgeInsets.symmetric(vertical: 2),
                                  color: isSelected ? Theme.of(context).colorScheme.primary.withAlpha(50) : null,
                                  child: ListTile(
                                    selected: isSelected,
                                    leading: CircleAvatar(
                                      backgroundColor: isSelected
                                          ? Theme.of(context).colorScheme.primary
                                          : Theme.of(context).colorScheme.secondary,
                                      child: Text(
                                        customer.name.isNotEmpty ? customer.name[0].toUpperCase() : '?',
                                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                    title: Text(
                                      customer.name,
                                      style: TextStyle(fontWeight: isSelected ? FontWeight.bold : FontWeight.normal),
                                    ),
                                    subtitle: customer.phone.isNotEmpty
                                        ? Row(
                                            children: [
                                              const Icon(Icons.phone, size: 16, color: Colors.grey),
                                              const SizedBox(width: 4),
                                              Text(customer.phone),
                                            ],
                                          )
                                        : null,
                                    trailing: isSelected
                                        ? Icon(Icons.check_circle, color: Theme.of(context).colorScheme.primary)
                                        : null,
                                    onTap: () => dSetState(() => selectedCustomer = customer),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton.icon(
                  onPressed: () => Navigator.of(dCtx).pop(),
                  icon: const Icon(Icons.close),
                  label: Text(AppLocalizations.of(context)?.cancel ?? 'Cancel'),
                ),
                ElevatedButton.icon(
                  onPressed: selectedCustomer == null
                      ? null
                      : () {
                          Navigator.of(dCtx).pop();
                          // Call after dialog closes
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            _showExchangeRateOverrideDialog(selectedCustomer!);
                          });
                        },
                  icon: const Icon(Icons.credit_card),
                  label: Text(AppLocalizations.of(context)?.recordCredit ?? 'Record Credit'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // FIX: Rewrote this function for correct logic and safety.
  void _processDebtSale(Customer customer, {double? overrideRate}) async {
    // 1. Get all necessary providers and cart info
    final cart = Provider.of<CartProvider>(context, listen: false);
    if (cart.items.isEmpty) return;

    final saleInvoiceProvider = Provider.of<SaleInvoiceProvider>(context, listen: false);
    final customerProvider = Provider.of<CustomerProvider>(context, listen: false);
    final userProvider = Provider.of<UserProvider>(context, listen: false);

    // Safety validation
    if (customer.id.isEmpty || customer.name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(AppLocalizations.of(context)?.translate('customer_info_incomplete_incorrect') ?? 'Customer information is incomplete or incorrect'),
        backgroundColor: LaniOcean.danger,
      ));
      return;
    }

    _showSaleLoader();

    try {
      // 2. Create the new SaleInvoice object with a unique ID
      final cartItems = cart.items.values.toList();
      
      // Validate cart items
      for (var item in cartItems) {
        if (item.title.isEmpty || item.productId.isEmpty || item.quantity <= 0) {
          throw Exception(AppLocalizations.of(context)?.translate('product_incomplete_info') ?? 'There is a product with incomplete information');
        }
      }
      
      // 3. Fetch exchange rate before any await to avoid using context after async gap
      final exchangeRate = overrideRate ?? Provider.of<SettingsProvider>(context, listen: false).getCurrentExchangeRate();

      final newSaleInvoice = SaleInvoice(
        id: _uuid.v4(), // Generate unique ID
        customerId: customer.id, // Store customer ID for better tracking
        customerName: customer.name,
        paymentMethod: 'debt',
        userId: userProvider.currentUser?.id ?? 'unknown',
        items: cartItems.map((ci) {
          final currency = Provider.of<SettingsProvider>(context, listen: false).currency;
          return model_item.InvoiceItem(
            productId: ci.productId,
            productName: ci.title,
            quantity: ci.quantity,
            purchasePrice: 0.0,
            salePrice: currency == Currency.iqd ? ci.price : 0.0,
            salePriceUsd: currency == Currency.usd ? ci.price : 0.0,
            selectedImagePath: ci.selectedImagePath,
          );
        }).toList(),
        totalAmount: cart.subtotal,
        discount: cart.discountAmount,
        amountPaid: 0,
        changeDue: 0, // For debt, amount paid and change are 0
        date: DateTime.now(),
      );
      // 4. Save the new invoice to the database
      final newInvoiceId = await saleInvoiceProvider.addSaleInvoice(newSaleInvoice);
      // 5. Add the transaction to the customer's debt record
      await customerProvider.addTransaction(
        customer.id,
        cart.totalAmount,
        TransactionType.debt,
        'Sale #$newInvoiceId',
        exchangeRate
      );
      if (!mounted) {
        _hideSaleLoader();
        return;
      }

      // 5. Clear the cart *after* all operations are successful
      cart.clear();

      // Close blocking loader as soon as the debt sale is committed.
      _hideSaleLoader();

      // 6. Generate and show PDF invoice for the newly created sale (non-blocking for checkout UX)
      if (!mounted) return;
      try {
        final settings = Provider.of<SettingsProvider>(context, listen: false);
        final loc = AppLocalizations.of(context)!;

        // Use the DB-returned invoice id for PDF and filename
        final thermal = settings.cashierReceiptThermal;
        final pdfBytes = thermal
            ? await ThermalReceiptPdfHelper.generateDebtReceipt(
                cartItems: newSaleInvoice.items,
                subtotal: newSaleInvoice.totalAmount,
                discountAmount: newSaleInvoice.discount,
                totalAmount: newSaleInvoice.totalAmount - newSaleInvoice.discount,
                settingsProvider: settings,
                loc: loc,
                cashierName: userProvider.currentUser?.name,
                customerName: customer.name,
                customerPhone: customer.phone,
                soldAt: newSaleInvoice.date,
              )
            : await DebtInvoiceHelper.generateDebtInvoice(
                invoiceId: newInvoiceId,
                cartItems: newSaleInvoice.items,
                subtotal: newSaleInvoice.totalAmount,
                discountAmount: newSaleInvoice.discount,
                totalAmount: newSaleInvoice.totalAmount - newSaleInvoice.discount,
                amountPaid: 0, // Debt sale - no payment yet
                changeDue: 0,
                settingsProvider: settings,
                loc: loc,
                cashierName: userProvider.currentUser?.name,
                customerName: customer.name,
                customerPhone: customer.phone,
              );

        await _savePdfAndDeliver(
          pdfBytes,
          thermal ? 'debt_receipt_$newInvoiceId.pdf' : 'debt_invoice_$newInvoiceId.pdf',
          'debt sells',
          thermal: thermal,
        );

        // Trigger auto-backup on activity if configured
        try {
          final autoBackup = AutoBackupService(settingsProvider: settings);
          await autoBackup.notifyActivity();
        } catch (_) {}

        debugPrint('PDF invoice generated and saved successfully for debt sale: $newInvoiceId, ${pdfBytes.length} bytes');
      } catch (pdfError) {
        debugPrint('Error generating PDF invoice: $pdfError');
        // Continue with success message even if PDF generation fails
      }

      // 7. Show a single success message
      if (!mounted) return;
      final successMsg = AppLocalizations.of(context)?.translate('credit_recorded_successfully') ?? 'Credit has been successfully recorded.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(successMsg),
        backgroundColor: LaniOcean.success,
      ));
    } catch (e) {
      _hideSaleLoader();
      if (!mounted) return;
      await showDialog(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(AppLocalizations.of(context)?.translate('an_error_occurred_title') ?? AppLocalizations.of(context)?.translate('an_error_occurred') ?? 'An Error Occurred'),
          content: Text(AppLocalizations.of(context)?.translate('credit_recording_operation_failed') ?? 'Credit recording operation failed: \n\n${e.toString()}'),
          actions: [TextButton(onPressed: () => Navigator.of(c).pop(), child: Text(AppLocalizations.of(context)?.ok ?? 'OK'))],
        ),
      );
    } finally {
      _hideSaleLoader();
    }
  }


  void _showErrorSnackBar(String message, {bool isWarning = false}) {
    if (mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(message),
        backgroundColor: isWarning ? LaniOcean.warning : LaniOcean.danger,
      ));
    }
  }

  void _findInvoiceForReturn() {
    final invoiceId = _returnInvoiceController.text;
    if (invoiceId.isEmpty) return;
    final saleInvoiceProvider = Provider.of<SaleInvoiceProvider>(context, listen: false);
    final foundInvoice = saleInvoiceProvider.findById(invoiceId);
    setState(() {
      _foundReturnInvoice = foundInvoice;
      _itemsToReturn.clear();
    });
    if (foundInvoice == null) {
  _showErrorSnackBar(AppLocalizations.of(context)?.translate('invoice_not_found_number') ?? AppLocalizations.of(context)?.invoiceWithThisNumberNotFound ?? 'Invoice with this number not found');
    }
  }

  void _processReturn() async {
    if (_itemsToReturn.isEmpty) return;
    final TextEditingController reasonController = TextEditingController();
    String? selectedReason;
    // Capture localization and navigator before any await to avoid using BuildContext across async gaps
    final earlyLoc = AppLocalizations.of(context);
    final List<String> reasonOptions = [
      earlyLoc?.translate('reason_damaged') ?? 'Damaged',
      earlyLoc?.translate('reason_expired') ?? 'Expired',
      earlyLoc?.translate('reason_wrong_item') ?? 'Wrong Item',
      earlyLoc?.translate('reason_other') ?? 'Other',
    ];
    // Precompute total for the items to be returned and formatted label
  final preTotalAmount = _itemsToReturn.fold<double>(0.0, (sum, it) => sum + (it.salePrice * it.quantity));
    final totalLabelPre = earlyLoc?.translate('total_return_amount_label') ?? 'Total return amount';
    final totalFormattedPre = CurrencyHelper.formatForCashier(context, preTotalAmount);
  // navigatorPre captured earlier is no longer required after mounting check
    final returnCompletedTitlePre = earlyLoc?.translate('return_completed_title') ?? 'Return Completed';
    final okLabelPre = earlyLoc?.ok ?? 'OK';
  // Capture providers before awaiting any dialog to avoid using BuildContext after async gaps
  final returnProvider = Provider.of<ReturnInvoiceProvider>(context, listen: false);
  final userProvider = Provider.of<UserProvider>(context, listen: false);
  final settingsProvider = Provider.of<SettingsProvider>(context, listen: false);
  final customerProvider = Provider.of<CustomerProvider>(context, listen: false);

  await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dCtx, dSetState) {
            return AlertDialog(
              title: Text(AppLocalizations.of(dCtx)?.translate('reason_for_return') ?? 'Reason for Return'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButton<String>(
                    value: selectedReason,
                    hint: Text(AppLocalizations.of(dCtx)?.translate('select_reason') ?? 'Select reason'),
                    items: reasonOptions.map((reason) => DropdownMenuItem(
                      value: reason,
                      child: Text(reason),
                    )).toList(),
                    onChanged: (val) {
                      dSetState(() => selectedReason = val);
                    },
                  ),
                  if (selectedReason == reasonOptions.last)
                    TextField(
                      controller: reasonController,
                      decoration: InputDecoration(
                        labelText: AppLocalizations.of(dCtx)?.translate('enter_reason') ?? 'Enter reason',
                      ),
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text(AppLocalizations.of(dCtx)?.cancel ?? 'Cancel'),
                ),
                ElevatedButton(
                  onPressed: () {
                    if (selectedReason == null || (selectedReason == reasonOptions.last && reasonController.text.trim().isEmpty)) {
                      ScaffoldMessenger.of(dCtx).showSnackBar(
                        SnackBar(content: Text(AppLocalizations.of(dCtx)?.translate('please_select_reason') ?? 'Please select a reason'), backgroundColor: LaniOcean.danger),
                      );
                      return;
                    }
                    Navigator.of(ctx).pop();
                  },
                  child: Text(AppLocalizations.of(dCtx)?.ok ?? 'OK'),
                ),
              ],
            );
          },
        );
      },
    );
  String reason = selectedReason == reasonOptions.last ? reasonController.text.trim() : (selectedReason ?? '');
  if (reason.isEmpty) return;
    if (!mounted) return;
    if (!guardOpenPeriod(context, DateTime.now())) return;
    final original = _foundReturnInvoice;
    final returnInvoice = ReturnInvoice(
      id: _uuid.v4(),
      returnInvoiceNumber: '',
      originalSaleInvoiceId: original!.id,
      date: DateTime.now(),
      items: _itemsToReturn,
      userId: userProvider.currentUser?.id ?? 'unknown',
      reason: reason,
    );
    await returnProvider.addReturnInvoice(returnInvoice);
    if (!mounted) return;

    if (original is SaleInvoice &&
        original.customerId != null &&
        original.customerId!.isNotEmpty &&
        original.paymentMethod.toLowerCase().contains('debt')) {
      final returnedAmount = _itemsToReturn.fold<double>(
        0,
        (sum, item) => sum + (item.salePrice * item.quantity),
      );
      if (returnedAmount > 0) {
        await customerProvider.addTransaction(
          original.customerId!,
          returnedAmount,
          TransactionType.returnCredit,
          'Return ${original.id}',
          settingsProvider.getCurrentExchangeRate(),
        );
      }
    }

    if (!mounted) return;

    // Use the previously captured formatted strings; show dialog with current context (we've checked mounted)
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(returnCompletedTitlePre),
        content: Text('$totalLabelPre: $totalFormattedPre'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              if (!mounted) return;
              setState(() {
                _foundReturnInvoice = null;
                _itemsToReturn.clear();
                _returnInvoiceController.clear();
              });
            },
            child: Text(okLabelPre),
          )
        ],
      ),
    );
  }


  void _showDiscountDialog() {
    final cart = Provider.of<CartProvider>(context, listen: false);
    if (cart.items.isEmpty) return;
    final discountController = TextEditingController();
    bool isPercentage = true;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dCtx, dSetState) {
            return AlertDialog(
              title: Text(AppLocalizations.of(context)?.translate('discount_label') ?? 'Discount'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ToggleButtons(
                    isSelected: [isPercentage, !isPercentage],
                    onPressed: (index) {
                      dSetState(() {
                        isPercentage = index == 0;
                      });
                    },
                    borderRadius: BorderRadius.circular(8),
                    children: [
                      Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text(AppLocalizations.of(context)?.translate('percentage_symbol') ?? '%')),
                      const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Icon(Icons.money)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: discountController,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: AppLocalizations.of(context)?.discountAmount ?? 'Discount Amount',
                      suffixText: isPercentage ? '%' : Provider.of<SettingsProvider>(context, listen: false).currencySymbol,
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    cart.applyDiscount(0, false);
                    Navigator.of(dCtx).pop();
                  },
                  child: Text(AppLocalizations.of(context)?.translate('clear_discount_button') ?? 'Clear Discount'),
                ),
                ElevatedButton(
                  onPressed: () {
                    final value = double.tryParse(discountController.text) ?? 0;
                    cart.applyDiscount(value, isPercentage);
                    Navigator.of(dCtx).pop();
                  },
                  child: Text(AppLocalizations.of(context)?.translate('apply') ?? 'Apply'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _keyboardFocusNode,
      autofocus: true,
      onKeyEvent: (node, event) {
        // Mirror previous _handleKeyEvent, but return handled to stop focus traversal (arrow keys moving to menu)
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        if (ModalRoute.of(context)?.isCurrent != true) return KeyEventResult.ignored;

        // Guard: prevent Arrow Up/Down from reaching EditableText.
        // This avoids an intermittent framework assertion in editable caret movement.
        final key = event.logicalKey;
        if (key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.arrowDown) {
          return KeyEventResult.handled;
        }

        if (_barcodeFocusNode.hasFocus) {
          if (event.logicalKey == LogicalKeyboardKey.enter && _barcodeController.text.trim().isEmpty) {
            final cartTmp = Provider.of<CartProvider>(context, listen: false);
            if (_mode == CashierMode.sale && cartTmp.items.isNotEmpty) {
              _showPaymentOptions();
              return KeyEventResult.handled;
            }
          }
          return KeyEventResult.ignored; // let TextField handle other keys
        }
        final cart = Provider.of<CartProvider>(context, listen: false);
        if (_mode != CashierMode.sale || cart.items.isEmpty) return KeyEventResult.ignored;
        bool handled = false;
        if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
          setState(() {
            if (_currentSortedItems.isEmpty) return;
            if (_selectedCartItemId == null) {
              _selectedCartItemId = _currentSortedItems.first.cartKey;
            } else {
              final idx = _currentSortedItems.indexWhere((c) => c.cartKey == _selectedCartItemId);
              if (idx >= 0) {
                final next = (idx + 1) % _currentSortedItems.length;
                _selectedCartItemId = _currentSortedItems[next].cartKey;
              }
            }
          });
          handled = true;
        } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
          setState(() {
            if (_currentSortedItems.isEmpty) return;
            if (_selectedCartItemId == null) {
              _selectedCartItemId = _currentSortedItems.last.cartKey;
            } else {
              final idx = _currentSortedItems.indexWhere((c) => c.cartKey == _selectedCartItemId);
              if (idx >= 0) {
                final prev = (idx - 1) < 0 ? _currentSortedItems.length - 1 : idx - 1;
                _selectedCartItemId = _currentSortedItems[prev].cartKey;
              }
            }
          });
          handled = true;
        } else if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
          // Increase quantity
          if (_selectedCartItemId == null && _currentSortedItems.isNotEmpty) {
            setState(() => _selectedCartItemId = _currentSortedItems.first.cartKey);
          }
          if (_selectedCartItemId != null) {
            final selected = cart.items[_selectedCartItemId!];
            if (selected != null) {
              cart.addItem(selected.productId, selected.price, selected.title, 0.0, selectedImagePath: selected.selectedImagePath);
              handled = true;
            }
          }
        } else if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
          // Decrease quantity but not below 1
            if (_selectedCartItemId == null && _currentSortedItems.isNotEmpty) {
              setState(() => _selectedCartItemId = _currentSortedItems.first.cartKey);
            }
            if (_selectedCartItemId != null) {
              cart.removeSingleItem(_selectedCartItemId!); // now stops at 1
              handled = true;
            }
        } else if (event.logicalKey == LogicalKeyboardKey.delete) {
          if (_selectedCartItemId != null) {
            Provider.of<CartProvider>(context, listen: false).removeItem(_selectedCartItemId!);
            setState(() => _selectedCartItemId = null);
            handled = true;
          }
        } else if (event.character == '+') {
          if (_selectedCartItemId != null) {
            final selected = cart.items[_selectedCartItemId!];
            if (selected != null) {
              cart.addItem(selected.productId, selected.price, selected.title, 0.0, selectedImagePath: selected.selectedImagePath);
              handled = true;
            }
          }
        } else if (event.character == '-' || event.logicalKey == LogicalKeyboardKey.minus) {
          if (_selectedCartItemId != null) {
            cart.removeSingleItem(_selectedCartItemId!); // now stops at 1
            handled = true;
          }
        } else if (event.logicalKey == LogicalKeyboardKey.enter || event.logicalKey == LogicalKeyboardKey.f12) {
          _showPaymentOptions();
          handled = true;
        } else if (event.logicalKey == LogicalKeyboardKey.escape) {
          setState(() => _selectedCartItemId = null);
          handled = true;
        }
        return handled ? KeyEventResult.handled : KeyEventResult.ignored;
      },
      child: Column(
      children: [
        _buildCashierControlHeader(),
        Expanded(
          child: _mode == CashierMode.sale ? _buildSaleMode() : _buildReturnMode(),
        ),
      ],
    ),
  );
  }

  Widget _buildCashierControlHeader() {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: theme.colorScheme.outline.withValues(alpha: 0.20)),
          boxShadow: [
            BoxShadow(
              color: theme.colorScheme.shadow.withValues(alpha: 0.06),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          runAlignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 14,
          runSpacing: 10,
          children: [
            ToggleButtons(
              isSelected: [_mode == CashierMode.sale, _mode == CashierMode.returnMode],
              onPressed: (index) {
                setState(() {
                  _mode = index == 0 ? CashierMode.sale : CashierMode.returnMode;
                });
              },
              borderRadius: BorderRadius.circular(10),
              constraints: BoxConstraints(
                minHeight: 40.0,
                minWidth: AppResponsive.isCompact(context) ? 72.0 : 96.0,
              ),
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: AppResponsive.isCompact(context) ? 10.0 : 14.0),
                  child: Text(AppLocalizations.of(context)?.sale ?? 'Sale'),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: AppResponsive.isCompact(context) ? 10.0 : 14.0),
                  child: Text(AppLocalizations.of(context)?.returnText ?? 'Return'),
                ),
              ],
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppLocalizations.of(context)?.translate('cashier_price_mode_label') ?? 'Change Price Mode',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 6),
                ToggleButtons(
                  isSelected: [
                    _priceMode == _CashierPriceMode.retail,
                    _priceMode == _CashierPriceMode.wholesale,
                    _priceMode == _CashierPriceMode.wholesaler,
                  ],
                  onPressed: (index) {
                    final nextMode = switch (index) {
                      0 => _CashierPriceMode.retail,
                      1 => _CashierPriceMode.wholesale,
                      _ => _CashierPriceMode.wholesaler,
                    };
                    if (nextMode == _priceMode) {
                      return;
                    }
                    setState(() {
                      _priceMode = nextMode;
                    });
                    _applyPriceModeToCurrentCart();
                  },
                  borderRadius: BorderRadius.circular(10),
                  constraints: BoxConstraints(
                    minHeight: 40.0,
                    minWidth: AppResponsive.isCompact(context) ? 78.0 : 100.0,
                  ),
                  children: [
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: AppResponsive.isCompact(context) ? 6.0 : 10.0),
                      child: Text(
                        AppLocalizations.of(context)?.translate('retail_price_mode') ?? 'Retail Price',
                        style: TextStyle(fontSize: AppResponsive.isCompact(context) ? 12 : 14),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: AppResponsive.isCompact(context) ? 6.0 : 10.0),
                      child: Text(
                        AppLocalizations.of(context)?.translate('wholesale_price_mode') ?? 'Wholesale Price',
                        style: TextStyle(fontSize: AppResponsive.isCompact(context) ? 12 : 14),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: AppResponsive.isCompact(context) ? 6.0 : 10.0),
                      child: Text(
                        AppLocalizations.of(context)?.translate('wholesaler_price_mode') ?? 'Wholesaler Price',
                        style: TextStyle(fontSize: AppResponsive.isCompact(context) ? 12 : 14),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSaleMode() {
    final cart = Provider.of<CartProvider>(context);
    final sortedItems = _getSortedCartItems(cart.items.values.toList());
    _currentSortedItems = sortedItems;
    final wide = MediaQuery.sizeOf(context).width >= 1100 &&
        !AppResponsive.isCompact(context) &&
        !Provider.of<SettingsProvider>(context).phoneFriendlyMode;
    final ticket = Column(
      children: [
        Expanded(
          child: Column(
            children: [
              AnimatedSize(
                duration: LaniMotion.fast,
                curve: LaniMotion.easeOut,
                alignment: Alignment.topCenter,
                child: cart.items.isEmpty
                    ? const SizedBox(width: double.infinity)
                    : _buildCartHeader(),
              ),
              Expanded(
                child: PosReceiptMotionList<CartItem>(
                  items: sortedItems,
                  idOf: (item) => item.cartKey,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  empty: _buildEmptyCartWidget(),
                  itemBuilder: (context, item) {
                    final isSelected = _selectedCartItemId == item.cartKey;
                    return LaniSpringTap(
                      onTap: () {
                        setState(() {
                          if (_selectedCartItemId == item.cartKey) {
                            _selectedCartItemId = null;
                          } else {
                            _selectedCartItemId = item.cartKey;
                          }
                        });
                        _keyboardFocusNode.requestFocus();
                      },
                      child: _buildCartItemCard(item, isSelected: isSelected),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        _buildTotalsCard(
          cart.totalAmount,
          _showPaymentOptions,
          AppLocalizations.of(context)?.translate('payment') ?? 'Payment',
        ),
      ],
    );
    if (!wide) {
      return Column(
        children: [
          _buildTopBar(),
          _buildExchangeRateBar(),
          Expanded(child: ticket),
        ],
      );
    }
    return Column(
      children: [
        _buildTopBar(),
        _buildExchangeRateBar(),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 8, 8),
                  child: _catalog(embedded: true),
                ),
              ),
              Expanded(flex: 2, child: ticket),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildExchangeRateBar() {
    final settings = Provider.of<SettingsProvider>(context);
    final loc = AppLocalizations.of(context);
    final last = settings.usdToIqdUpdatedAt;
    String lastStr = '';
    if (last != null) {
      final now = DateTime.now();
      if (now.difference(last).inDays > 0) {
        lastStr = '${last.year}/${last.month.toString().padLeft(2,'0')}/${last.day.toString().padLeft(2,'0')}';
      } else {
        lastStr = '${last.hour.toString().padLeft(2,'0')}:${last.minute.toString().padLeft(2,'0')}';
      }
    }
    final dir = Directionality.of(context);
    final rtl = dir == ui.TextDirection.rtl;
    final usdLabel = loc?.usd ?? 'USD';
    final iqdLabel = loc?.iqd ?? 'IQD';
  final perUsdIqd = settings.usdToIqd;
    String fmtNum(num v, {int decimals = 0}) {
      String s = v.toStringAsFixed(decimals);
      if (decimals > 0 && s.contains('.')) {
        final parts = s.split('.');
        final intPart = parts[0];
        final decPart = parts[1];
        final formattedInt = intPart.replaceAll(RegExp(r'\B(?=(\d{3})+(?!\d))'), ',');
        return '$formattedInt.$decPart';
      }
      return s.replaceAll(RegExp(r'\B(?=(\d{3})+(?!\d))'), ',');
    }
    String oneUsdText;
    String hundredUsdText;
    if (perUsdIqd == null) {
      oneUsdText = rtl ? '— $iqdLabel = 1 $usdLabel' : '1 $usdLabel =. $iqdLabel';
      hundredUsdText = rtl ? '— $iqdLabel = 100 $usdLabel' : '100 $usdLabel =. $iqdLabel';
    } else {
      final perUsdIqdStr = fmtNum(perUsdIqd, decimals: 2);
      final perHundredIqd = perUsdIqd * 100;
      final perHundredIqdStr = perHundredIqd >= 1000 ? fmtNum(perHundredIqd) : fmtNum(perHundredIqd, decimals: 2);
      oneUsdText = rtl ? '$perUsdIqdStr $iqdLabel = 1 $usdLabel' : '1 $usdLabel = $perUsdIqdStr $iqdLabel';
      hundredUsdText = rtl ? '$perHundredIqdStr $iqdLabel = 100 $usdLabel' : '100 $usdLabel = $perHundredIqdStr $iqdLabel';
    }
  final lastUpdateLabel = () {
    if (lastStr.isEmpty) return '';
    final next = settings.minutesUntilNextRateRefresh;
    final nextPart = settings.autoRateEnabled && next != null
        ? ' · ${(loc?.translate('next_refresh_in_min') ?? 'Next refresh in {m} min').replaceAll('{m}', '$next')}'
        : '';
    return '${loc?.translate('app_refreshed') ?? loc?.lastUpdate ?? 'Updated'}: $lastStr$nextPart';
  }();
    Widget buildChip(String text, {bool accent = false}) {
      final theme = Theme.of(context);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        margin: const EdgeInsets.only(right: 6, bottom: 4),
            decoration: BoxDecoration(
              color: accent ? theme.colorScheme.primary.withValues(alpha: 0.18) : theme.colorScheme.primary.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(18),
              border: Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.35), width: 0.7),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: theme.colorScheme.primary,
          ),
          textDirection: rtl ? ui.TextDirection.rtl : ui.TextDirection.ltr,
        ),
      );
    }
    return InkWell(
      onTap: () => ExchangeRatesBoard.show(context),
      child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.07),
      ),
      child: Row(
        children: [
          Icon(Icons.currency_exchange, size: 18, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    buildChip(oneUsdText),
                    buildChip(hundredUsdText, accent: true),
                  ],
                ),
                if (lastUpdateLabel.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2.0, left: 4, right: 4),
                    child: Text(
                      lastUpdateLabel,
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.80),
                      ),
                      textDirection: rtl ? ui.TextDirection.rtl : ui.TextDirection.ltr,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: loc?.translate('all_currencies') ?? 'All currencies',
            icon: const Icon(Icons.public, size: 18),
            onPressed: () => ExchangeRatesBoard.show(context),
          ),
          IconButton(
            tooltip: loc?.updateRate ?? 'Update Rate',
            icon: _isFetchingRate
                ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Theme.of(context).colorScheme.primary))
                : const Icon(Icons.refresh, size: 18),
            onPressed: _isFetchingRate ? null : () async {
              setState(() => _isFetchingRate = true);
              final ok = await settings.fetchLatestUsdToIqdRate();
              if (mounted) {
                setState(() => _isFetchingRate = false);
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(ok
                      ? (loc?.translate('rate_updated') ?? loc?.rateUpdatedSuccessfully ?? 'Rate updated')
                      : (loc?.translate('update_failed') ?? loc?.rateUpdateFailed ?? 'Update failed')),
                  duration: const Duration(seconds: 2),
                ));
              }
            },
          ),
        ],
      ),
    ),
    );
  }

  // _handleKeyEvent removed; handled inline in Focus.onKey

  Widget _buildEmptyCartWidget() {
    return LayoutBuilder(
      builder: (ctx, constraints) {
        final content = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const Icon(
              Icons.shopping_cart_outlined,
              size: 64,
              color: LaniOcean.muted,
            ),
            const SizedBox(height: 12),
            Text(
              AppLocalizations.of(context)?.translate('cart_is_empty') ?? 'Cart is empty',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: LaniOcean.muted,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              AppLocalizations.of(context)?.translate('scan_or_add_product') ?? 'Scan a barcode or add a product',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: LaniOcean.muted,
              ),
            ),
          ],
        );

        // If vertical space is tight, allow scroll instead of overflow
        if (constraints.maxHeight < 170) {
          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            child: SizedBox(
              width: constraints.maxWidth,
              child: Center(child: content),
            ),
          );
        }
        return Center(child: content);
      },
    );
  }

  Widget _buildCartHeader() {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final compact = AppResponsive.isCompact(context);
  final baseColor = Theme.of(context).colorScheme.primary;
  final bgColor = isDark
      ? baseColor.withAlpha((0.15 * 255).toInt()) // subtler overlay for dark mode
      : baseColor.withAlpha((0.08 * 255).toInt());

  Widget sortLabel(String key, String label, {MainAxisAlignment align = MainAxisAlignment.start}) {
    return GestureDetector(
      onTap: () => _sortBy == key ? _toggleSortDirection() : _setSortBy(key),
      child: Row(
        mainAxisAlignment: align,
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: compact ? 12 : 14,
                color: _sortBy == key ? Theme.of(context).colorScheme.primary : null,
              ),
            ),
          ),
          if (_sortBy == key)
            Icon(
              _isAscending ? Icons.arrow_upward : Icons.arrow_downward,
              size: 16,
              color: Theme.of(context).colorScheme.primary,
            ),
        ],
      ),
    );
  }

  return Container(
    padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 16, vertical: compact ? 8 : 12),
    decoration: BoxDecoration(
      color: bgColor,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
    ),
    child: compact
        ? Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              sortLabel('name', AppLocalizations.of(context)?.product ?? 'Product'),
              sortLabel('price', AppLocalizations.of(context)?.translate('price') ?? 'Price'),
              sortLabel('quantity', AppLocalizations.of(context)?.translate('qty') ?? 'Qty'),
              sortLabel('total', AppLocalizations.of(context)?.total ?? 'Total'),
            ],
          )
        : Row(
            children: [
              Expanded(
                flex: 3,
                child: sortLabel('name', AppLocalizations.of(context)?.product ?? AppLocalizations.of(context)?.translate('product') ?? 'Product'),
              ),
              Expanded(
                flex: 2,
                child: sortLabel('price', AppLocalizations.of(context)?.translate('price') ?? 'Price'),
              ),
              Expanded(
                flex: 2,
                child: sortLabel('quantity', AppLocalizations.of(context)?.translate('qty') ?? 'Qty', align: MainAxisAlignment.center),
              ),
              Expanded(
                flex: 2,
                child: sortLabel('total', AppLocalizations.of(context)?.total ?? AppLocalizations.of(context)?.translate('total') ?? 'Total', align: MainAxisAlignment.end),
              ),
              const SizedBox(width: 48),
            ],
          ),
  );
  }

  // Removed duplicate _setSortBy and _toggleSortDirection methods

  List<CartItem> _getSortedCartItems(List<CartItem> items) {
    final sortedItems = List<CartItem>.from(items);
    
    switch (_sortBy) {
      case 'name':
        sortedItems.sort((a, b) {
          final comparison = (a.title).compareTo(b.title);
          return _isAscending ? comparison : -comparison;
        });
        break;
      case 'price':
        sortedItems.sort((a, b) {
          final comparison = (a.price).compareTo(b.price);
          return _isAscending ? comparison : -comparison;
        });
        break;
      case 'quantity':
        sortedItems.sort((a, b) {
          final comparison = (a.quantity).compareTo(b.quantity);
          return _isAscending ? comparison : -comparison;
        });
        break;
      case 'total':
        sortedItems.sort((a, b) {
          final totalA = (a.price) * (a.quantity);
          final totalB = (b.price) * (b.quantity);
          final comparison = totalA.compareTo(totalB);
          return _isAscending ? comparison : -comparison;
        });
        break;
    }
    
    return sortedItems;
  }

  Widget _buildReturnMode() {
    final totalReturnAmount = _itemsToReturn.fold<double>(0.0, (sum, item) => sum + (item.salePrice * item.quantity));
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(8.0),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _returnInvoiceController,
                  decoration: InputDecoration(labelText: AppLocalizations.of(context)?.translate('enter_sales_invoice_number') ?? AppLocalizations.of(context)?.enterSalesInvoiceNumber ?? 'Enter Sales Invoice Number', border: const OutlineInputBorder()),
                  onSubmitted: (_) => _findInvoiceForReturn(),
                ),
              ),
              const SizedBox(width: 8),
              LaniPrimaryButton(
                expand: false,
                label: AppLocalizations.of(context)?.translate('find_button') ?? 'Find',
                onPress: _findInvoiceForReturn,
              ),
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: _foundReturnInvoice == null ?
          Center(child: Text(AppLocalizations.of(context)?.translate('please_find_invoice_to_return') ?? 'Please find an invoice to return items.')) :
          ListView.builder(
            itemCount: _foundReturnInvoice!.items.length,
            itemBuilder: (ctx, i) {
              final item = _foundReturnInvoice!.items[i];
              // Find if item is selected for return and its selected quantity
              final selectedIndex = _itemsToReturn.indexWhere((ri) => ri.productId == item.productId);
              int selectedQty = selectedIndex != -1 ? _itemsToReturn[selectedIndex].quantity : 0;
              final isDark = Theme.of(context).brightness == Brightness.dark;
              final accent = Theme.of(context).colorScheme.primary;
              return LaniPanel(
                selected: selectedQty > 0,
                margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    ListTile(
                      leading: Checkbox(
                        value: selectedQty > 0,
                        activeColor: accent,
                        onChanged: (val) {
                          setState(() {
                            if (val == true) {
                              if (selectedIndex == -1) {
                                _itemsToReturn.add(model_item.InvoiceItem(
                                  productId: item.productId,
                                  productName: item.productName,
                                  quantity: 1,
                                  purchasePrice: 0.0,
                                  salePrice: item.salePrice,
                                  note: item.note,
                                  wacAtSale: item.wacAtSale,
                                  purchasePriceUsd: 0.0,
                                  purchasePriceIqd: 0.0,
                                  salePriceUsd: item.salePriceUsd,
                                  salePriceIqd: item.salePriceIqd,
                                ));
                              }
                            } else {
                              if (selectedIndex != -1) {
                                _itemsToReturn.removeAt(selectedIndex);
                              }
                            }
                          });
                        },
                      ),
                      title: Text(item.productName, style: TextStyle(color: isDark ? accent : null)),
                      subtitle: Text('${AppLocalizations.of(context)?.translate('qty') ?? 'Qty'}: ${item.quantity}', style: TextStyle(color: isDark ? Colors.white70 : null)),
                      trailing: Text(CurrencyHelper.formatForCashier(context, item.salePrice), style: TextStyle(color: isDark ? accent : null)),
                      onTap: () {
                        setState(() {
                          if (selectedQty > 0) {
                            _itemsToReturn.removeAt(selectedIndex);
                          } else {
                            _itemsToReturn.add(model_item.InvoiceItem(
                              productId: item.productId,
                              productName: item.productName,
                              quantity: 1,
                              purchasePrice: 0.0,
                              salePrice: item.salePrice,
                              note: item.note,
                              wacAtSale: item.wacAtSale,
                              purchasePriceUsd: 0.0,
                              purchasePriceIqd: 0.0,
                              salePriceUsd: item.salePriceUsd,
                              salePriceIqd: item.salePriceIqd,
                            ));
                          }
                        });
                      },
                    ),
                    if (selectedQty > 0)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
                        child: Row(
                          children: [
                            Text(AppLocalizations.of(context)?.translate('return_quantity') ?? 'Return Quantity:', style: TextStyle(color: isDark ? accent : null)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Row(
                                children: [
                                  IconButton(
                                    icon: Icon(Icons.remove_circle_outline, color: isDark ? accent : null),
                                    onPressed: selectedQty > 1
                                        ? () {
                                            setState(() {
                                              _itemsToReturn[selectedIndex] = model_item.InvoiceItem(
                                                productId: item.productId,
                                                productName: item.productName,
                                                quantity: selectedQty - 1,
                                                purchasePrice: 0.0,
                                                salePrice: item.salePrice,
                                                note: item.note,
                                                wacAtSale: item.wacAtSale,
                                                purchasePriceUsd: 0.0,
                                                purchasePriceIqd: 0.0,
                                                salePriceUsd: item.salePriceUsd,
                                                salePriceIqd: item.salePriceIqd,
                                              );
                                            });
                                          }
                                        : null,
                                  ),
                                  Text('$selectedQty', style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? accent : null)),
                                  IconButton(
                                    icon: Icon(Icons.add_circle_outline, color: isDark ? accent : null),
                                    onPressed: selectedQty < item.quantity
                                        ? () {
                                            setState(() {
                                              _itemsToReturn[selectedIndex] = model_item.InvoiceItem(
                                                productId: item.productId,
                                                productName: item.productName,
                                                quantity: selectedQty + 1,
                                                purchasePrice: 0.0,
                                                salePrice: item.salePrice,
                                                note: item.note,
                                                wacAtSale: item.wacAtSale,
                                                purchasePriceUsd: 0.0,
                                                purchasePriceIqd: 0.0,
                                                salePriceUsd: item.salePriceUsd,
                                                salePriceIqd: item.salePriceIqd,
                                              );
                                            });
                                          }
                                        : null,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
        if (_foundReturnInvoice != null)
          _buildTotalsCard(totalReturnAmount, _processReturn, AppLocalizations.of(context)?.translate('process_return_button') ?? 'Process Return'),
      ],
    );
  }

  Widget _buildTopBar() {
    final loc = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final settings = Provider.of<SettingsProvider>(context);
    final fieldRow = Row(
      children: [
        const Icon(Icons.barcode_reader, color: Colors.grey),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: _barcodeController,
            focusNode: _barcodeFocusNode,
            autofocus: true,
            maxLines: 1,
            cursorColor: const Color(0xFF4F46E5),
            decoration: InputDecoration.collapsed(
              hintText: loc?.translate('enter_barcode_hint') ?? 'Enter barcode or * to change quantity',
            ),
            onSubmitted: _onBarcodeSubmitted,
          ),
        ),
        IconButton(
          icon: Icon(
            Icons.search,
            color: Colors.grey,
            size: Provider.of<SettingsProvider>(context).phoneFriendlyMode ? 28 : 24,
          ),
          iconSize: Provider.of<SettingsProvider>(context).phoneFriendlyMode ? 36 : 24,
          onPressed: _showProductSearchDialog,
          tooltip: loc?.translate('browse_products') ?? loc?.searchForProduct ?? 'Search for Product',
        ),
        IconButton(
          icon: Icon(Icons.info_outline, color: LaniPos.primary),
          onPressed: _showItemResearchDialog,
          tooltip: loc?.translate('product_information') ?? loc?.productInfoTitle ?? 'Product Information',
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          posTillGlass(
            context: context,
            child: fieldRow,
            fallback: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: theme.colorScheme.outline.withValues(alpha: 0.20)),
              ),
              child: fieldRow,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(loc?.translate('receipt_paper') ?? 'Print paper', style: const TextStyle(fontSize: 13)),
                  const SizedBox(width: 8),
                  LaniFilterChip(
                    label: loc?.translate('receipt_paper_a4') ?? 'A4',
                    selected: !settings.cashierReceiptThermal,
                    onSelected: (_) => settings.setCashierReceiptPaper(
                      SettingsProvider.cashierReceiptPaperA4,
                    ),
                  ),
                  const SizedBox(width: 6),
                  LaniFilterChip(
                    label: loc?.translate('receipt_paper_thermal') ?? '80 mm receipt',
                    selected: settings.cashierReceiptThermal,
                    onSelected: (_) => settings.setCashierReceiptPaper(
                      SettingsProvider.cashierReceiptPaperThermal80,
                    ),
                  ),
                ],
              ),
              RoleDisplayWidget(),
            ],
          ),
        ],
      ),
    );
  }

  void _showItemResearchDialog() {
    final barcodeController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF23272E) : null,
          title: Text(AppLocalizations.of(context)?.translate('product_information') ?? AppLocalizations.of(context)?.translate('product_info_title') ?? 'Product Information', style: TextStyle(color: isDark ? LaniPos.primary : null)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: barcodeController,
                autofocus: true,
                style: TextStyle(color: isDark ? Colors.white : null),
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context)?.enterBarcodeLabel ?? AppLocalizations.of(context)?.translate('enter_barcode') ?? 'Enter barcode',
                  border: const OutlineInputBorder(),
                  filled: true,
                  fillColor: isDark ? const Color(0xFF23272E) : null,
                  labelStyle: TextStyle(color: isDark ? LaniPos.primary : null),
                ),
                onSubmitted: (barcode) async {
                  FocusScope.of(ctx).unfocus();
                  final productProvider = Provider.of<ProductProvider>(context, listen: false);
                  final categoryProvider = Provider.of<CategoryProvider>(context, listen: false);
                  final product = productProvider.findByBarcode(barcode);
                  if (product == null) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)?.translate('product_barcode_not_found') ?? 'Product not found')));
                    return;
                  }
                  // Resolve category display name using provider (handles id or name gracefully)
                  final categoryDisplayName = categoryProvider.getCategoryName(product.categoryName);
                  showDialog(
                    context: context,
                    builder: (ctx2) {
                      final isDark2 = Theme.of(ctx2).brightness == Brightness.dark;
                      final loc2 = AppLocalizations.of(ctx2);
                      return AlertDialog(
                        backgroundColor: isDark2 ? const Color(0xFF23272E) : LaniPos.primarySoft,
                        title: Row(
                          children: [
                            Icon(Icons.info_outline, color: LaniPos.primary),
                            const SizedBox(width: 8),
                            Expanded(child: Text(product.name, style: TextStyle(fontWeight: FontWeight.bold, color: isDark2 ? LaniPos.primary : null))),
                          ],
                        ),
                        content: SingleChildScrollView(
                          child: LaniPanel(
                            padding: const EdgeInsets.all(16.0),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _infoRow(Icons.category, loc2?.translate('category') ?? 'Category:', categoryDisplayName, isDark2),
                                  _infoRow(Icons.qr_code, loc2?.translate('barcode_colon') ?? loc2?.translate('barcode') ?? 'Barcode:', product.barcode, isDark2),
                                  if (product.size != null && product.size!.isNotEmpty)
                                    _infoRow(Icons.aspect_ratio, loc2?.translate('size') ?? 'Size:', product.size!, isDark2),
                                  _infoRow(Icons.inventory_2, loc2?.translate('stock') ?? 'Stock:', product.stock.toString(), isDark2),
                                  if (product.isLowStock || product.isOutOfStock)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 8),
                                      child: Chip(
                                        avatar: Icon(
                                          product.isOutOfStock ? Icons.remove_shopping_cart : Icons.warning_amber,
                                          size: 16,
                                          color: product.isOutOfStock ? LaniOcean.danger : LaniOcean.warning,
                                        ),
                                        label: Text(
                                          product.isOutOfStock
                                              ? (loc2?.translate('out_of_stock') ?? 'Out of stock')
                                              : (loc2?.translate('low_stock') ?? 'Low stock'),
                                        ),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                    ),
                                  if (product.summary != null && product.summary!.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 12.0),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(children: [Icon(Icons.description, color: isDark2 ? LaniPos.primary : LaniPos.primaryDeep), const SizedBox(width: 6), Text('${loc2?.translate('summary_label') ?? 'Summary'}:', style: TextStyle(fontWeight: FontWeight.bold, color: isDark2 ? LaniPos.primary : null))]),
                                          const SizedBox(height: 4),
                                          Text(product.summary!, style: TextStyle(fontSize: 15, color: isDark2 ? Colors.white : null)),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                          ),
                        ),
                        actions: [TextButton(onPressed: () => Navigator.of(ctx2).pop(), child: Text(loc2?.translate('ok') ?? 'OK', style: TextStyle(color: isDark2 ? LaniPos.primary : null)))],
                      );
                    },
                  );
                },
              ),
              const SizedBox(height: 12),
              Text(AppLocalizations.of(context)?.translate('enter_barcode_instruction') ?? 'Enter barcode and press Enter to display information', style: TextStyle(fontSize: 13, color: isDark ? LaniPos.primary : Colors.grey)),
            ],
          ),
          actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(AppLocalizations.of(context)?.close ?? 'Close', style: TextStyle(color: isDark ? LaniPos.primary : null)))],
        );
      },
    );
  }

  Widget _infoRow(IconData icon, String label, String value, [bool isDark = false]) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.0),
      child: Row(
        children: [
          Icon(icon, color: isDark ? LaniPos.primary : LaniPos.primaryDeep, size: 20),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? LaniPos.primary : null)),
          const SizedBox(width: 4),
          Expanded(child: Text(value, style: TextStyle(fontSize: 15, color: isDark ? Colors.white : null))),
        ],
      ),
    );
  }

  Widget _buildCartItemCard(CartItem item, {bool isSelected = false}) {
    final cart = Provider.of<CartProvider>(context, listen: false);
    final productProvider = Provider.of<ProductProvider>(context, listen: false);
    final settings = Provider.of<SettingsProvider>(context);
    final product = productProvider.findById(item.productId);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final totalPrice = item.price * item.quantity;
    final compact = AppResponsive.isCompact(context);
    final phone = settings.phoneFriendlyMode || compact;
    final btnSize = phone ? 28.0 : 20.0;
    final btnMin = phone ? 44.0 : 32.0;
    final showWholesaleQtyWarning =
      (_priceMode == _CashierPriceMode.wholesale || _priceMode == _CashierPriceMode.wholesaler) &&
      item.quantity < 12;

    final backgroundColor = isSelected
        ? (isDark
            ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.25)
            : LaniPos.primarySoft)
        : LaniSurfaces.raisedOf(context);

    final thumbPath = item.selectedImagePath ?? product?.primaryImagePath;
    final showThumb = settings.enableProductImages &&
        thumbPath != null &&
        thumbPath.trim().isNotEmpty;

    Widget qtyControls() => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: Icon(Icons.remove_circle, color: LaniOcean.danger, size: btnSize),
          tooltip: AppLocalizations.of(context)?.translate('decrease_quantity') ?? 'Decrease Quantity',
          onPressed: () => cart.removeSingleItem(item.cartKey),
          constraints: BoxConstraints(minWidth: btnMin, minHeight: btnMin),
          padding: EdgeInsets.zero,
        ),
        Container(
          constraints: const BoxConstraints(minWidth: 36),
          alignment: Alignment.center,
          child: PosCountSwap(
            value: item.quantity,
            child: Text(
              item.quantity.toString(),
              textAlign: TextAlign.center,
              style: posTabular(
                TextStyle(fontSize: phone ? 18 : 16, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ),
        IconButton(
          icon: Icon(Icons.add_circle, color: LaniOcean.success, size: btnSize),
          tooltip: AppLocalizations.of(context)?.translate('increase_quantity') ?? 'Increase Quantity',
          onPressed: () => cart.addItem(
            item.productId,
            item.price,
            item.title,
            0.0,
            selectedImagePath: item.selectedImagePath,
          ),
          constraints: BoxConstraints(minWidth: btnMin, minHeight: btnMin),
          padding: EdgeInsets.zero,
        ),
      ],
    );

    Widget deleteBtn() => IconButton(
      icon: Icon(Icons.delete_forever, color: LaniOcean.danger, size: btnSize),
      onPressed: () => _showDeleteConfirmation(item),
      tooltip: AppLocalizations.of(context)?.delete ?? 'Delete',
    );

    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          item.displayTitle,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: phone ? 16 : 16,
            color: isSelected ? Theme.of(context).colorScheme.primary : null,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        if (product != null && product.barcode.isNotEmpty)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  '${AppLocalizations.of(context)?.translate('barcode_colon') ?? 'Barcode'}: ${product.barcode}',
                  style: const TextStyle(fontSize: 12, color: LaniOcean.muted),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (showWholesaleQtyWarning) ...[
                const SizedBox(width: 6),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: LaniOcean.danger, shape: BoxShape.circle),
                ),
              ],
            ],
          ),
      ],
    );

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
        boxShadow: LaniSurfaces.elevationSoft,
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 16, vertical: phone ? 12 : 12),
        child: compact
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (showThumb) ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: ProductImage(storedPath: thumbPath, width: 48, height: 48),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(child: titleBlock),
                      deleteBtn(),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: PosCountSwap(
                          value: item.price,
                          child: Text(
                            CurrencyHelper.formatAmount(context, item.price),
                            style: posTabular(
                              const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                            ),
                          ),
                        ),
                      ),
                      qtyControls(),
                      const SizedBox(width: 8),
                      PosCountSwap(
                        value: totalPrice,
                        child: Text(
                          CurrencyHelper.formatAmount(context, totalPrice),
                          style: posTabular(
                            TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              )
            : Row(
                children: [
                  if (showThumb) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: ProductImage(
                        storedPath: thumbPath,
                        width: phone ? 48 : 40,
                        height: phone ? 48 : 40,
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(flex: 3, child: titleBlock),
                  Expanded(
                    flex: 2,
                    child: PosCountSwap(
                      value: item.price,
                      child: Text(
                        CurrencyHelper.formatAmount(context, item.price),
                        textAlign: TextAlign.center,
                        style: posTabular(
                          TextStyle(fontSize: phone ? 15 : 14, fontWeight: FontWeight.w500),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [qtyControls()],
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: PosCountSwap(
                      value: totalPrice,
                      child: Text(
                        CurrencyHelper.formatAmount(context, totalPrice),
                        textAlign: TextAlign.end,
                        style: posTabular(
                          TextStyle(
                            fontSize: phone ? 17 : 16,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: phone ? 52 : 48, child: deleteBtn()),
                ],
              ),
      ),
    );
  }

  void _showDeleteConfirmation(CartItem item) {
    showPosEaseDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocalizations.of(context)?.translate('delete_item_confirmation') ?? 'Delete Item'),
        content: Text('${AppLocalizations.of(context)?.translate('delete_item_confirmation') ?? 'Are you sure you want to delete'} "${item.displayTitle}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(AppLocalizations.of(context)?.cancel ?? 'Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              Provider.of<CartProvider>(context, listen: false)
                  .removeItem(item.cartKey);
              // Clear selection if deleted item was selected
              if (_selectedCartItemId == item.cartKey) {
                setState(() {
                  _selectedCartItemId = null;
                });
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: LaniOcean.danger,
              foregroundColor: Colors.white,
            ),
            child: Text(AppLocalizations.of(context)?.delete ?? 'Delete'),
          ),
        ],
      ),
    );
  }

  Widget _buildTotalsCard(double total, VoidCallback onButtonPressed, String buttonText) {
    final cart = Provider.of<CartProvider>(context);
    return LaniPanel(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(16.0),
      child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(AppLocalizations.of(context)?.translate('subtotal_label') ?? 'Subtotal', style: Theme.of(context).textTheme.bodyMedium),
                PosCountSwap(
                  value: cart.subtotal,
                  child: Text(
                    CurrencyHelper.formatForCashier(context, cart.subtotal),
                    style: posTabular(Theme.of(context).textTheme.bodyMedium),
                  ),
                ),
              ],
            ),
            AnimatedSize(
              duration: LaniMotion.fast,
              curve: LaniMotion.easeOut,
              alignment: AlignmentDirectional.topStart,
              child: cart.discountAmount > 0
                  ? Padding(
                      padding: const EdgeInsets.only(top: 4.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(AppLocalizations.of(context)?.translate('discount_label') ?? 'Discount', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: LaniOcean.success)),
                          Text(
                            '-${CurrencyHelper.formatAmount(context, cart.discountAmount)}',
                            style: posTabular(const TextStyle(color: LaniOcean.success)),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
            const Divider(),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(AppLocalizations.of(context)?.translate('final_total_label') ?? 'Final Total', style: Theme.of(context).textTheme.titleLarge),
                Chip(
                  label: PosCountSwap(
                    value: cart.totalAmount,
                    child: Text(
                      CurrencyHelper.formatForCashier(context, cart.totalAmount),
                      style: posTabular(const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  backgroundColor: LaniPos.primary,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: cart.items.isEmpty ? null : _showDiscountDialog,
                  icon: Icon(Icons.sell_outlined, color: LaniPos.primary),
                  label: Text(AppLocalizations.of(context)?.translate('discount_label') ?? 'Discount'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: LaniPos.primary,
                    side: BorderSide(color: LaniPos.primary),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: LaniPrimaryButton(
                    label: buttonText,
                    onPress: onButtonPressed,
                  ),
                ),
              ],
            ),
            if (_mode == CashierMode.sale)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  TextButton.icon(
                    icon: const Icon(Icons.pause_circle_outline),
                    label: Text(AppLocalizations.of(context)?.translate('hold') ?? 'Hold'),
                    onPressed: cart.items.isEmpty ?
                    null :
                    () {
                      final now = DateTime.now();
                      final holdId = 'hold_${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
                      setState(() {
                        _heldCarts[holdId] = cart.items.values.toList();
                      });
                      cart.clear();
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${AppLocalizations.of(context)?.translate('sale_held_message') ?? 'Sale held'}: $holdId')));
                    },
                  ),
                  Badge(
                    label: Text(_heldCarts.length.toString()),
                    isLabelVisible: _heldCarts.isNotEmpty,
                    child: TextButton.icon(
                      icon: const Icon(Icons.play_circle_outline),
                      label: Text(AppLocalizations.of(context)?.translate('restore') ?? 'Restore'),
                      onPressed: _heldCarts.isEmpty ? null : () {
                        showPosEaseDialog(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: Text(AppLocalizations.of(context)?.translate('restore_sale_title') ?? 'Restore Sale'),
                            content: SizedBox(
                              width: double.maxFinite,
                              child: ListView.builder(
                                shrinkWrap: true,
                                itemCount: _heldCarts.length,
                                itemBuilder: (ctx, i) {
                                  final holdId = _heldCarts.keys.elementAt(i);
                                  return ListTile(
                                    title: Text(holdId),
                                    onTap: () {
                                      cart.clear();
                                      for (var item in _heldCarts[holdId]!) {
                                        for (var j = 0; j < item.quantity; j++) {
                                          cart.addItem(item.productId, item.price, item.title, 0.0, selectedImagePath: item.selectedImagePath);
                                        }
                                      }
                                      setState(() {
                                        _heldCarts.remove(holdId);
                                      });
                                      Navigator.of(ctx).pop();
                                    },
                                  );
                                },
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  TextButton.icon(
                    icon: Icon(Icons.clear_all, color: LaniOcean.danger),
                    label: Text(AppLocalizations.of(context)?.translate('clear') ?? 'Clear', style: TextStyle(color: LaniOcean.danger)),
                    onPressed: cart.items.isEmpty ? null : () {
                      showPosEaseDialog(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: Text(AppLocalizations.of(context)?.translate('are_you_sure') ?? 'Are you sure?'),
                          content: Text(AppLocalizations.of(context)?.translate('clear_all_items_confirmation') ?? 'Are you sure you want to clear all items from the cart?'),
                          actions: [
                            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(AppLocalizations.of(context)?.no ?? 'No')),
                            TextButton(
                              onPressed: () {
                                cart.clear();
                                Navigator.of(ctx).pop();
                              },
                              child: Text(AppLocalizations.of(context)?.yes ?? 'Yes'),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
          ],
      ),
    );
  }
}

class _PaymentDialog extends StatefulWidget {
  final double totalAmount;
  final Function(double, double) onPaymentSuccess;
  const _PaymentDialog({required this.totalAmount, required this.onPaymentSuccess});

  @override
  __PaymentDialogState createState() => __PaymentDialogState();
}

class __PaymentDialogState extends State<_PaymentDialog> {
  final _amountController = TextEditingController();
  double _amountPaid = 0;
  final List<double> _denominations = [250, 500, 1000, 5000, 10000, 25000, 50000];
  final List<double> _usdButtons = [1, 5, 10, 25, 50, 100];

  @override
  void initState() {
  super.initState();
  _amountController.text = widget.totalAmount.toStringAsFixed(0);
  _amountPaid = widget.totalAmount;
  }

  @override
  void dispose() {
  _amountController.dispose();
  super.dispose();
  }

  @override
  Widget build(BuildContext context) {
  final settings = Provider.of<SettingsProvider>(context, listen: false);
  final usdToIqd = settings.usdToIqd ?? 0;
  final changeDue = _amountPaid - widget.totalAmount;

    final loc = AppLocalizations.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final sheetWidth = width > 584 ? 560.0 : width - 24;
    final changeShown = changeDue < 0 ? 0.0 : changeDue;

    void addAmount(double delta) {
      setState(() {
        _amountPaid += delta;
        _amountController.text = _amountPaid.toStringAsFixed(0);
      });
    }

    Widget moneyChip(String label, VoidCallback? onTap, {bool usd = false}) {
      return LaniTapScale(
        onTap: onTap,
        enabled: onTap != null,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: LaniSurfaces.raisedOf(context),
            borderRadius: BorderRadius.circular(12),
            boxShadow: onTap == null ? null : LaniSurfaces.elevationSoft,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Text(
              label,
              style: posTabular(
                TextStyle(
                  fontWeight: FontWeight.w700,
                  color: onTap == null
                      ? LaniOcean.muted
                      : (usd ? LaniPos.primary : LaniOcean.ink),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, 12 + MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        width: sheetWidth,
        child: Material(
          color: Theme.of(context).scaffoldBackgroundColor,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.86),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    loc?.translate('payment') ?? 'Payment',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${loc?.translate('total_amount_label') ?? 'Total'}: ${CurrencyHelper.formatForCashier(context, widget.totalAmount)}',
                    style: posTabular(Theme.of(context).textTheme.titleLarge),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    loc?.translate('amount_received_iqd') ?? loc?.amountReceived ?? 'Amount Received (IQD)',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 8),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: LaniSurfaces.raisedOf(context),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: LaniSurfaces.elevationSoft,
                    ),
                    child: TextField(
                      controller: _amountController,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      style: posTabular(
                        const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                      ),
                      decoration: const InputDecoration(
                        filled: false,
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                      onChanged: (value) {
                        setState(() {
                          _amountPaid = double.tryParse(value) ?? 0;
                        });
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  PosCountSwap(
                    value: changeShown,
                    child: Text(
                      '${loc?.translate('change_due_label') ?? 'Change'}: ${CurrencyHelper.formatForCashier(context, changeShown)}',
                      style: posTabular(
                        Theme.of(context).textTheme.titleMedium?.copyWith(color: LaniOcean.success),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(loc?.translate('quick_cash') ?? 'Quick Cash'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final d in _denominations)
                        moneyChip(
                          CurrencyHelper.formatAmount(context, d),
                          () => addAmount(d),
                        ),
                      for (final usd in _usdButtons)
                        moneyChip(
                          '\$${usd.toStringAsFixed(0)}',
                          usdToIqd > 0 ? () => addAmount(usd * usdToIqd) : null,
                          usd: true,
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => setState(() {
                          _amountPaid = 0;
                          _amountController.clear();
                        }),
                        child: Text(loc?.translate('clear') ?? 'Clear'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: Text(loc?.translate('close') ?? 'Close'),
                      ),
                    ],
                  ),
                  LaniPrimaryButton(
                    key: const Key('cashier_complete_sale'),
                    label: loc?.translate('complete_sale') ?? 'Complete Sale',
                    onPress: _amountPaid >= widget.totalAmount
                        ? () => widget.onPaymentSuccess(_amountPaid, changeDue)
                        : null,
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

class _PosCatTab {
  const _PosCatTab(this.id, this.name);

  final String id;
  final String name;
}

class _PosCatalogDialog extends StatefulWidget {
  const _PosCatalogDialog({
    required this.products,
    required this.settings,
    required this.priceOf,
    required this.formatPrice,
    required this.onMissingPrice,
    required this.onPicked,
    this.embedded = false,
  });

  final ProductProvider products;
  final SettingsProvider settings;
  final double? Function(Product product) priceOf;
  final String Function(double amount) formatPrice;
  final VoidCallback onMissingPrice;
  final Future<void> Function(Product product, double price) onPicked;
  final bool embedded;

  @override
  State<_PosCatalogDialog> createState() => _PosCatalogDialogState();
}

class _PosCatalogDialogState extends State<_PosCatalogDialog> {
  String _query = '';
  String? _categoryId;
  final Set<String> _seen = {};
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    if (!widget.embedded) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onQuery(String value) {
    setState(() {
      _query = value;
      _seen.clear();
    });
  }

  Widget _catalogSearchField(AppLocalizations? loc) {
    final hint = loc?.searchForProduct ?? 'Search for Product';
    final fallback = LaniTextField(
      controller: _search,
      focusNode: _searchFocus,
      hint: hint,
      prefix: const Icon(Icons.search),
      onChanged: _onQuery,
    );
    return posTillGlass(
      context: context,
      fallback: fallback,
      child: Row(
        children: [
          const Icon(Icons.search, color: Color(0xFF4F46E5)),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _search,
              focusNode: _searchFocus,
              maxLines: 1,
              cursorColor: const Color(0xFF4F46E5),
              onChanged: _onQuery,
              decoration: InputDecoration.collapsed(hintText: hint),
            ),
          ),
        ],
      ),
    );
  }

  List<_PosCatTab> _tabs(List<Category> categories) {
    final tabs = <_PosCatTab>[];
    final seen = <String>{};
    for (final category in categories) {
      if (category.name.trim().isEmpty) continue;
      if (seen.add(category.id)) {
        tabs.add(_PosCatTab(category.id, category.name));
      }
    }
    for (final product in widget.products.items) {
      final raw = product.categoryName.trim();
      if (raw.isEmpty) continue;
      final known = tabs.any(
        (tab) => tab.id == raw || tab.name.toLowerCase() == raw.toLowerCase(),
      );
      if (!known && seen.add('name:$raw')) {
        tabs.add(_PosCatTab(raw, raw));
      }
    }
    return tabs;
  }

  bool _inCategory(Product product, List<_PosCatTab> tabs) {
    final selected = _categoryId;
    if (selected == null) return true;
    _PosCatTab? tab;
    for (final candidate in tabs) {
      if (candidate.id == selected) {
        tab = candidate;
        break;
      }
    }
    if (tab == null) return true;
    final raw = product.categoryName.trim();
    return raw == tab.id || raw.toLowerCase() == tab.name.toLowerCase();
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    List<Category> categories = const [];
    try {
      categories = Provider.of<CategoryProvider>(context).categories;
    } on ProviderNotFoundException {
      categories = const [];
    }
    final tabs = _tabs(categories);
    final q = _query.trim().toLowerCase();
    final filtered = widget.products.items.where((product) {
      if (!_inCategory(product, tabs)) return false;
      if (q.isEmpty) return true;
      return product.name.toLowerCase().contains(q) || product.barcode.toLowerCase().contains(q);
    }).toList();
    final showImages = widget.settings.enableProductImages;
    final reduced = LaniMotion.reduced(context);
    final filtering = _categoryId != null || q.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.embedded)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    loc?.translate('browse_products') ?? 'Browse products',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 8),
          child: _catalogSearchField(loc),
        ),
        if (tabs.isNotEmpty)
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 0),
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: LaniFilterChip(
                    label: loc?.translate('all') ?? 'All',
                    selected: _categoryId == null,
                    onSelected: (_) {
                      if (_categoryId == null) return;
                      setState(() {
                        _categoryId = null;
                        _seen.clear();
                      });
                    },
                  ),
                ),
                for (final tab in tabs)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: LaniFilterChip(
                      label: tab.name,
                      selected: _categoryId == tab.id,
                      onSelected: (_) {
                        if (_categoryId == tab.id) return;
                        setState(() {
                          _categoryId = tab.id;
                          _seen.clear();
                        });
                      },
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        Expanded(
          child: AnimatedSwitcher(
            duration: reduced ? const Duration(milliseconds: 1) : LaniMotion.fast,
            switchInCurve: LaniMotion.easeOut,
            switchOutCurve: Curves.easeInCubic,
            child: filtered.isEmpty
                ? PosEaseIn(
                    key: ValueKey<String>('empty-${_categoryId ?? 'all'}-$q'),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              loc?.translate('no_products_found') ?? 'No products found',
                              textAlign: TextAlign.center,
                            ),
                            if (filtering) ...[
                              const SizedBox(height: 8),
                              TextButton(
                                onPressed: () => setState(() {
                                  _query = '';
                                  _categoryId = null;
                                  _search.clear();
                                  _seen.clear();
                                }),
                                child: Text(loc?.translate('all') ?? 'All'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  )
                : LayoutBuilder(
                    key: ValueKey<String>('grid-${_categoryId ?? 'all'}-$q'),
                    builder: (context, constraints) {
                      final width = constraints.maxWidth;
                      final cols = width >= 900 ? 4 : (width >= 520 ? 3 : 2);
                      return GridView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cols,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childAspectRatio: showImages ? 0.72 : 0.95,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (context, i) {
                          final product = filtered[i];
                          return PosEaseIn(
                            key: ValueKey<String>('catalog-${product.id}'),
                            skip: _seen.contains(product.id),
                            delay: Duration(milliseconds: i < 8 ? i * 24 : 0),
                            onSettled: () => _seen.add(product.id),
                            child: _PosCatalogTile(
                              product: product,
                              showImages: showImages,
                              priceLabel: _priceLabel(product),
                              stockLabel: '${loc?.translate('stock') ?? 'Stock'} ${product.stock}',
                              outOfStock: product.isOutOfStock,
                              photoCount: showImages && product.hasMultipleImages
                                  ? '${product.imagePaths.length} ${loc?.translate('photos') ?? 'photos'}'
                                  : null,
                              onTap: () {
                                final price = widget.priceOf(product);
                                if (price == null) {
                                  widget.onMissingPrice();
                                  return;
                                }
                                if (!widget.embedded) {
                                  Navigator.of(context).pop();
                                }
                                widget.onPicked(product, price);
                              },
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  String _priceLabel(Product product) {
    final price = widget.priceOf(product);
    if (price == null) return '—';
    return widget.formatPrice(price);
  }
}

class _PosCatalogTile extends StatelessWidget {
  const _PosCatalogTile({
    required this.product,
    required this.showImages,
    required this.priceLabel,
    required this.stockLabel,
    required this.outOfStock,
    required this.onTap,
    this.photoCount,
  });

  final Product product;
  final bool showImages;
  final String priceLabel;
  final String stockLabel;
  final bool outOfStock;
  final String? photoCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final primary = product.primaryImagePath;
    final hasImg = showImages && primary != null;
    return Semantics(
      button: true,
      label: product.name,
      child: LaniTapScale(
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: LaniSurfaces.raisedOf(context),
            borderRadius: BorderRadius.circular(16),
            boxShadow: LaniSurfaces.elevationSoft,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (showImages) ...[
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: hasImg
                            ? ProductImage(
                                storedPath: primary,
                                fit: BoxFit.cover,
                                placeholder: const Icon(
                                  Icons.inventory_2_outlined,
                                  size: 40,
                                  color: LaniPos.primary,
                                ),
                              )
                            : const Center(
                                child: Icon(
                                  Icons.inventory_2_outlined,
                                  size: 40,
                                  color: LaniPos.primary,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ] else
                    const Spacer(),
                  Text(
                    product.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    priceLabel,
                    style: posTabular(
                      TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                  Text(
                    stockLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: posTabular(
                      TextStyle(
                        fontSize: 12,
                        color: outOfStock ? LaniOcean.danger : LaniOcean.muted,
                      ),
                    ),
                  ),
                  if (photoCount case final count?)
                    Text(
                      count,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: LaniOcean.muted),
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

class _PosTenderMethodSheet extends StatefulWidget {
  const _PosTenderMethodSheet({
    required this.onCash,
    required this.onCredit,
  });

  final VoidCallback onCash;
  final VoidCallback onCredit;

  @override
  State<_PosTenderMethodSheet> createState() => _PosTenderMethodSheetState();
}

class _PosTenderMethodSheetState extends State<_PosTenderMethodSheet> {
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _focus.canRequestFocus) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final sheetWidth = width > 584 ? 560.0 : width - 24;
    return KeyboardListener(
      focusNode: _focus,
      onKeyEvent: (event) {
        if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.enter) {
          widget.onCash();
        }
      },
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, 0, 12, 12 + MediaQuery.viewInsetsOf(context).bottom),
        child: SizedBox(
          width: sheetWidth,
          child: Material(
            color: Theme.of(context).scaffoldBackgroundColor,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    loc?.selectPaymentMethod ?? 'Select Payment Method',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    loc?.translate('is_sale_cash_or_credit') ??
                        loc?.isSaleCashCredit ??
                        'Is this sale cash or credit?\n(Enter = Cash)',
                  ),
                  const SizedBox(height: 12),
                  LaniChoiceCard(
                    title: loc?.cash ?? 'Cash',
                    selected: false,
                    leading: const Icon(Icons.payments_outlined, color: LaniPos.primary),
                    onTap: widget.onCash,
                  ),
                  const SizedBox(height: 8),
                  LaniChoiceCard(
                    title: loc?.credit ?? 'Credit',
                    selected: false,
                    leading: Icon(Icons.receipt_long_outlined, color: LaniOcean.warning),
                    onTap: widget.onCredit,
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
