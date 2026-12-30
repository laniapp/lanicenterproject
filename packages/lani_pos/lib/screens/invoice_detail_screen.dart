import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:provider/provider.dart';
import 'package:path/path.dart' as p;
import 'dart:io';
import 'dart:typed_data';

import '../helpers/app_localizations.dart';
import '../helpers/pos_user_label.dart';
import '../widgets/row_skeleton.dart';
import '../helpers/app_paths.dart';
import '../helpers/safe_date_format.dart';
import '../helpers/advanced_reports_pdf_helper.dart';
import '../helpers/cash_sell_pdf_invoice_helper.dart';
import '../helpers/debt_invoice_helper.dart';
import '../models/invoice.dart';
import '../models/return_invoice.dart';
import '../models/sale_invoice.dart';
import '../models/invoice_item.dart';
import '../providers/accountant_close_provider.dart';
import '../providers/return_invoice_provider.dart';
import '../providers/sale_invoice_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/user_provider.dart';
import '../widgets/product_image.dart';


class InvoiceDetailScreen extends StatefulWidget {
  final String invoiceId;
  final String invoiceType;

  const InvoiceDetailScreen({
    super.key,
    required this.invoiceId,
    required this.invoiceType,
  });
  @override
  State<InvoiceDetailScreen> createState() => _InvoiceDetailScreenState();
}

class _InvoiceDetailScreenState extends State<InvoiceDetailScreen> {
  List<dynamic> _returnHistory = [];
  dynamic _originalSaleInvoice;
  dynamic _invoice;
  InvoiceStatus? _selectedStatus;
  final _notesController = TextEditingController();
  // Removed unused field _currentUser
  bool _isLoading = false;

  @override
  void initState() {
  super.initState();
  _loadInvoiceDetails();
  }

  Future<void> _loadInvoiceDetails() async {
    dynamic foundInvoice;
    try {
      switch (widget.invoiceType) {
        case 'sale':
          foundInvoice = Provider.of<SaleInvoiceProvider>(context, listen: false).findById(widget.invoiceId);
          break;
        case 'return':
          foundInvoice = Provider.of<ReturnInvoiceProvider>(context, listen: false)
              .returnInvoices.firstWhere((i) => i.id == widget.invoiceId);
          // Also load original sale invoice for context
          _originalSaleInvoice = Provider.of<SaleInvoiceProvider>(context, listen: false).findById(foundInvoice.originalSaleInvoiceId);
          break;
      }
      // Load return history for sale or return invoice
      final allReturns = Provider.of<ReturnInvoiceProvider>(context, listen: false).returnInvoices;
      if (widget.invoiceType == 'sale' && foundInvoice != null) {
        _returnHistory = allReturns.where((r) => r.originalSaleInvoiceId == foundInvoice.id).toList();
      } else if (widget.invoiceType == 'return' && foundInvoice != null) {
        _returnHistory = allReturns.where((r) => r.originalSaleInvoiceId == foundInvoice.originalSaleInvoiceId).toList();
      } else {
        _returnHistory = [];
      }
    } catch (e) {
      foundInvoice = null;
      _returnHistory = [];
    }

    if (mounted) {
      setState(() {
        _invoice = foundInvoice;
        if (_invoice != null) {
          _selectedStatus = _invoice!.status;
          _notesController.text = _invoice!.accountantNotes;
        }
      });
    }
  }

  Future<void> _saveChanges() async {
    if (_invoice == null || _selectedStatus == null) return;
    final invoiceDate = _invoice is SaleInvoice
        ? (_invoice as SaleInvoice).date
        : (_invoice is ReturnInvoice ? (_invoice as ReturnInvoice).date : DateTime.now());
    if (!guardOpenPeriod(context, invoiceDate)) return;
    setState(() { _isLoading = true; });
    try {
      switch (widget.invoiceType) {
        case 'sale':
          await Provider.of<SaleInvoiceProvider>(context, listen: false).updateSaleInvoiceStatus(widget.invoiceId, _selectedStatus!, _notesController.text);
          break;
        case 'return':
          await Provider.of<ReturnInvoiceProvider>(context, listen: false).updateReturnInvoiceStatus(widget.invoiceId, _selectedStatus!, _notesController.text);
          break;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)?.changesSavedSuccessfully ?? 'Changes saved successfully'), backgroundColor: Colors.green),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${AppLocalizations.of(context)?.anErrorOccurred ?? 'An error occurred'}: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) {
        setState(() { _isLoading = false; });
      }
    }
  }

  Widget _buildHeaderRow(String label, String value) {
    final loc = AppLocalizations.of(context);
    // Map hardcoded labels to localization keys
    final labelKeyMap = {
      'Invoice Number:': 'invoice_number_colon',
      'Date:': 'date',
      'Customer:': 'customer',
      'User:': 'user',
      'Total:': 'total',
    };
    final key = labelKeyMap[label] ?? label.toLowerCase().replaceAll(':','').replaceAll(' ','_');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        children: [
          Text(loc?.translate(key) ?? label, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(width: 8),
          Expanded(child: SelectableText(value)),
        ],
      ),
    );
  }

  Widget _buildInvoiceHeader() {
    final currencyFormat = NumberFormat("#,##0");
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final loc = AppLocalizations.of(context);
    return Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(
                loc?.translate(
                  widget.invoiceType == 'return' ? 'invoice_type_return' : 'invoice_type_sale',
                ) ??
                    'Invoice Type: ${widget.invoiceType}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text('${loc?.translate('status') ?? 'Status'}: ${loc?.translate(_getStatusKey(_invoice!.status)) ?? _getStatusText(_invoice!.status)}', style: TextStyle(color: _getStatusColor(_invoice!.status), fontWeight: FontWeight.bold)),
            ]),
            const Divider(),
            _buildHeaderRow('Invoice Number:', _invoice!.id),
            _buildHeaderRow('Date:', SafeDateFormat.dateTime(_invoice!.date)),
            if (_invoice is SaleInvoice)
              _buildHeaderRow('Customer:', (_invoice as SaleInvoice).customerName),
            _buildHeaderRow(
              'User:',
              posUserLabel(
                Provider.of<UserProvider>(context, listen: false),
                _invoice!.userId,
                loc: loc,
              ),
            ),
            if (_invoice.totalAmount != null)
              _buildHeaderRow('Total:', '${currencyFormat.format(_invoice!.totalAmount)} ${settings.currencySymbol}'),
          ],
        ),
      ),
    );
  }

  String _getStatusKey(InvoiceStatus? status) {
    switch (status) {
      case InvoiceStatus.normal:
        return 'normal';
      case InvoiceStatus.flagged:
        return 'flagged';
      case InvoiceStatus.verified:
        return 'verified';
      default:
        return 'unknown';
    }
  }

  String _getStatusText(InvoiceStatus? status) {
    switch (status) {
      case InvoiceStatus.normal:
        return 'Normal';
      case InvoiceStatus.flagged:
        return 'Flagged';
      case InvoiceStatus.verified:
        return 'Verified';
      default:
        return 'Unknown';
    }
  }

  Color _getStatusColor(InvoiceStatus status) {
    switch (status) {
      case InvoiceStatus.normal:
        return Colors.blue;
      case InvoiceStatus.flagged:
        return Colors.orange;
      case InvoiceStatus.verified:
        return Colors.green;
    }
  }

  Future<String> _getInvoicesSubfolder(String subfolder) async {
    return AppPaths.invoicesSubfolder(subfolder);
  }

  Future<void> _exportPdf() async {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final loc = AppLocalizations.of(context);
    final invoice = _invoice;
    if (invoice == null) return;

    // Lookup cashier's display name and role
    String? cashierDisplay;
    final userProvider = Provider.of<UserProvider>(context, listen: false);
    if (invoice is SaleInvoice) {
      cashierDisplay = posUserLabel(userProvider, invoice.userId, loc: loc);
    } else if (invoice is ReturnInvoice) {
      cashierDisplay = posUserLabel(userProvider, invoice.userId, loc: loc);
    }

    try {
      Uint8List pdfBytes;
      String filename;
      String subfolder = 'reports';
      if (invoice is SaleInvoice && invoice.paymentMethod == 'debt') {
        pdfBytes = await DebtInvoiceHelper.generateDebtInvoice(
          invoiceId: invoice.id,
          cartItems: invoice.items,
          subtotal: invoice.items.fold(0.0, (sum, item) => sum + (item.salePrice * item.quantity)),
          discountAmount: invoice.discount,
          totalAmount: invoice.totalAmount,
          amountPaid: invoice.amountPaid,
          changeDue: invoice.changeDue,
          settingsProvider: settings,
          loc: loc!,
          cashierName: cashierDisplay,
          customerName: invoice.customerName,
        );
        filename = 'debt_invoice_${invoice.id}.pdf';
        subfolder = 'debt sells';
      } else if (invoice is SaleInvoice) {
        pdfBytes = await PdfInvoiceHelper.generateInvoice(
          invoiceId: invoice.id,
          cartItems: invoice.items,
          subtotal: invoice.items.fold(0.0, (sum, item) => sum + (item.salePrice * item.quantity)),
          discountAmount: invoice.discount,
          totalAmount: invoice.totalAmount,
          amountPaid: invoice.amountPaid,
          changeDue: invoice.changeDue,
          settingsProvider: settings,
          loc: loc!,
          cashierName: cashierDisplay,
        );
        filename = 'invoice_${invoice.id}.pdf';
        subfolder = 'cash sells';
      } else if (invoice is ReturnInvoice) {
        final money = NumberFormat('#,##0');
        pdfBytes = await AdvancedReportsPdfHelper.generateReportForTable(
          loc: loc!,
          title: loc.translate('return'),
          headers: [
            loc.translate('product_name'),
            loc.translate('qty'),
            loc.translate('sale_price'),
            loc.translate('total'),
          ],
          rows: invoice.items
              .map((item) => [
                    item.productName,
                    item.quantity.toString(),
                    money.format(item.salePrice),
                    money.format(item.salePrice * item.quantity),
                  ])
              .toList(),
          preparedBy: cashierDisplay ?? '',
          settings: settings,
          summary: {
            loc.translate('invoice_number'): invoice.id,
            loc.translate('total'): money.format(invoice.totalAmount),
          },
        );
        filename = 'return_invoice_${invoice.id}.pdf';
        subfolder = 'returns';
      } else {
        throw Exception(AppLocalizations.of(context)?.translate('unsupported_invoice_type') ?? 'Unsupported invoice type for PDF export');
      }
      final folder = await _getInvoicesSubfolder(subfolder);
      final filePath = p.join(folder, filename);
      final file = File(filePath);
      await file.writeAsBytes(pdfBytes);
      await AppPaths.openFile(filePath);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${AppLocalizations.of(context)?.translate('failed_to_export_pdf') ?? 'Failed to export PDF'}: $e'), backgroundColor: Colors.red),
      );
    }
  }

  Widget _buildItemsTable() {
    final currencyFormat = NumberFormat("#,##0");
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final loc = AppLocalizations.of(context);
    final List<InvoiceItem> items = (_invoice.items as List?)?.whereType<InvoiceItem>().toList() ?? [];
    final rows = items.map<DataRow>((item) {
      final salePrice = item.salePrice;
      final path = item.selectedImagePath;
      final hasThumb = path != null && path.isNotEmpty;
      return DataRow(cells: [
        DataCell(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasThumb) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: ProductImage(storedPath: path, width: 36, height: 36),
                ),
                const SizedBox(width: 8),
              ],
              Flexible(child: Text(item.displayName)),
            ],
          ),
        ),
        DataCell(Text(item.quantity.toString())),
        DataCell(Text('${currencyFormat.format(salePrice)} ${settings.currencySymbol}')),
        DataCell(Text('${currencyFormat.format(item.quantity * salePrice)} ${settings.currencySymbol}')),
      ]);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DataTable(
          columns: [
            DataColumn(label: Text(loc?.product ?? 'Product')),
            DataColumn(label: Text(loc?.qty ?? 'Qty')),
            DataColumn(label: Text(loc?.translate('sale_price_iqd') ?? 'Sale Price (IQD)')),
            DataColumn(label: Text(loc?.translate('total_price') ?? 'Total (IQD)')),
          ],
          rows: rows,
        ),
      ],
    );
  }

  Widget _buildAccountantSection() {
    final loc = AppLocalizations.of(context);
    double totalIqd = 0.0;
    if (_invoice != null && _invoice.items != null) {
      for (var item in _invoice.items) {
        totalIqd += item.salePrice * item.quantity;
      }
    }
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(loc?.translate('accounting_section') ?? 'Accounting Section', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        DropdownButtonFormField<InvoiceStatus>(
          value: _selectedStatus,
          decoration: InputDecoration(
            labelText: loc?.translate('change_status') ?? 'Change Status',
            border: const OutlineInputBorder(),
          ),
          items: InvoiceStatus.values.map((status) {
            final locKey = _getStatusKey(status);
            return DropdownMenuItem<InvoiceStatus>(
              value: status,
              child: Text(loc?.translate(locKey) ?? _getStatusText(status)),
            );
          }).toList(),
          onChanged: (InvoiceStatus? newStatus) {
            setState(() {
              _selectedStatus = newStatus;
            });
          },
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _notesController,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: loc?.translate('accountant_notes') ?? 'تێبینیەکانی ئەژانس',
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(loc?.translate('total') ?? 'Total: ', style: Theme.of(context).textTheme.titleLarge),
            Text('${totalIqd.toStringAsFixed(0)} ${settings.currencySymbol}', style: Theme.of(context).textTheme.titleLarge?.copyWith(color: Colors.red)),
          ],
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: _isLoading ? null : _saveChanges,
          child: _isLoading
              ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(loc?.translate('save_changes') ?? 'Save Changes'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    if (_invoice == null) {
      return const PosRowSkeleton();
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(loc?.translate('invoice_details') ?? 'Invoice Details'),
        actions: [
          IconButton(
            icon: const Icon(Icons.picture_as_pdf),
            tooltip: loc?.translate('export_pdf') ?? 'Export PDF',
            onPressed: _exportPdf,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildInvoiceHeader(),
            const SizedBox(height: 16),
            _buildItemsTable(),
            if (widget.invoiceType == 'return' && _invoice != null) ...[
              const SizedBox(height: 16),
              Text(loc?.translate('return_details') ?? 'Return Details', style: Theme.of(context).textTheme.titleLarge),
              Card(
                margin: const EdgeInsets.symmetric(vertical: 8),
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${loc?.translate('date') ?? 'Date'}: ${SafeDateFormat.dateTime(_invoice.date)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                      Text('${loc?.translate('user') ?? 'User'}: ${posUserLabel(Provider.of<UserProvider>(context, listen: false), _invoice.userId, loc: loc)}'),
                      Text('${loc?.translate('reason_for_return') ?? 'Reason'}: ${_invoice.reason}'),
                      Text('${loc?.translate('items_returned') ?? 'Items Returned'}:'),
                      ..._invoice.items.map<Widget>((item) => Padding(
                        padding: const EdgeInsets.only(left: 12.0, top: 2.0),
                        child: Text('- ${item.displayName} (${loc?.qty ?? 'Qty'}: ${item.quantity})'),
                      )),
                    ],
                  ),
                ),
              ),
              if (_originalSaleInvoice != null) ...[
                const SizedBox(height: 16),
                Text(loc?.translate('original_sale_return_history') ?? 'Original Sale Return History', style: Theme.of(context).textTheme.titleMedium),
              ],
            ],
            if (_returnHistory.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(loc?.translate('return_history') ?? 'Return History', style: Theme.of(context).textTheme.titleLarge),
              ..._returnHistory.map((r) => Card(
                margin: const EdgeInsets.symmetric(vertical: 8),
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${loc?.translate('date') ?? 'Date'}: ${SafeDateFormat.dateTime(r.date)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                      Text('${loc?.translate('user') ?? 'User'}: ${posUserLabel(Provider.of<UserProvider>(context, listen: false), r.userId, loc: loc)}'),
                      Text('${loc?.translate('reason_for_return') ?? 'Reason'}: ${r.reason}'),
                      Text('${loc?.translate('items_returned') ?? 'Items Returned'}:'),
                      ...r.items.map<Widget>((item) => Padding(
                        padding: const EdgeInsets.only(left: 12.0, top: 2.0),
                        child: Text('- ${item.displayName} (${loc?.qty ?? 'Qty'}: ${item.quantity})'),
                      )),
                    ],
                  ),
                ),
              )),
            ],
            const SizedBox(height: 16),
            _buildAccountantSection(),
          ],
        ),
      ),
    );
  }
}