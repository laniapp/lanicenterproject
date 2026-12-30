import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../helpers/safe_date_format.dart';

import '../helpers/app_localizations.dart';
import '../helpers/pos_user_label.dart';
import '../helpers/report_printing_helper.dart';
import '../providers/sale_invoice_provider.dart';
import '../providers/settings_provider.dart';
import '../models/sale_invoice.dart';
import '../providers/user_provider.dart';
// ...existing code...
import '../helpers/cash_sell_pdf_invoice_helper.dart' as cash_sell;


class SalesReportScreen extends StatefulWidget {
  // --- FIX: Add a static routeName for safe navigation ---
  static const String routeName = 'sales_report';

  const SalesReportScreen({super.key});
  @override
  State<SalesReportScreen> createState() => _SalesReportScreenState();
}


class _SalesReportScreenState extends State<SalesReportScreen> {
  String _getUserName(String userId) {
    final userProvider = Provider.of<UserProvider>(context, listen: false);
    return posUserLabel(
      userProvider,
      userId,
      loc: AppLocalizations.of(context),
    );
  }
  final _searchController = TextEditingController();
  DateTimeRange? _dateRange;
  List<SaleInvoice> _filteredInvoices = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final salesProvider = Provider.of<SaleInvoiceProvider>(context, listen: false);
      setState(() {
        _filteredInvoices = salesProvider.invoices;
      });
    });
    _searchController.addListener(_filterInvoices);
  }

  @override
  void dispose() {
    _searchController.removeListener(_filterInvoices);
    _searchController.dispose();
    super.dispose();
  }
  
  void _filterInvoices() {
    final salesProvider = Provider.of<SaleInvoiceProvider>(context, listen: false);
    List<SaleInvoice> results = salesProvider.invoices;
    final searchQuery = _searchController.text.toLowerCase();
    if (searchQuery.isNotEmpty) {
      results = results.where((invoice) => 
        invoice.id.toLowerCase().contains(searchQuery) || 
        invoice.customerName.toLowerCase().contains(searchQuery)
      ).toList();
    }

    if (_dateRange != null) {
      results = results.where((invoice) => 
        !invoice.date.isBefore(_dateRange!.start) && 
        invoice.date.isBefore(_dateRange!.end.add(const Duration(days: 1)))
      ).toList();
    }

    setState(() {
      _filteredInvoices = results;
    });
  }

  Future<void> _selectDateRange(BuildContext context) async {
    final newDateRange = await showDateRangePicker(
      context: context,
      initialDateRange: _dateRange,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (newDateRange != null) {
      setState(() {
        _dateRange = newDateRange;
      });
      _filterInvoices();
    }
  }



  @override
  Widget build(BuildContext context) {
  final settings = Provider.of<SettingsProvider>(context);
  final loc = AppLocalizations.of(context);
  // All invoices stored as IQD base amount - convert to USD for display when needed
  double totalSalesIqd = _filteredInvoices.fold(0, (sum, inv) => sum + inv.totalAmount);
    final currencyFormat = NumberFormat("#,##0");
    return Scaffold(
      appBar: AppBar(
        title: Text(loc?.translate('sales_reports_title') ?? 'Sales Reports'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${loc?.translate('total_sales_display') ?? 'Total Sales'}: ${totalSalesIqd.toStringAsFixed(0)} ${settings.currencySymbol}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: Column(
                    children: [
                      TextField(
         
                        controller: _searchController,
                        decoration: InputDecoration(
                          labelText: loc?.translate('search_invoice_customer') ?? loc?.searchInvoiceOrCustomer ?? loc?.search ?? 'Search (Invoice Number, Customer Name)',
                          prefixIcon: const Icon(Icons.search),
                          border: const OutlineInputBorder(),
  
                          suffixIcon: _searchController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear),
                                tooltip: loc?.clear ?? loc?.translate('clear') ?? 'Clear',
                                onPressed: () {
                                  _searchController.clear();
                                },
                              )
                            : null,
                        ),
                      ),
                      const SizedBox(height: 10),
 
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ElevatedButton.icon(
                            icon: const Icon(Icons.calendar_today_outlined),
   
              label: Text(_dateRange == null 
                ? (loc?.selectDateRange ?? 'Select Date Range') 
                : SafeDateFormat.range(_dateRange!.start, _dateRange!.end)),
                   
                            onPressed: () => _selectDateRange(context),
                          ),
                           if (_dateRange != null)
                            IconButton(
                              icon: const Icon(Icons.clear, color: Colors.red),
                              tooltip: loc?.clear ?? loc?.translate('clear_date_range') ?? 'Clear Date Range',
                              onPressed: () {
                                setState(() {
                                  _dateRange = null;
                                });
                                _filterInvoices();
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
        
          
                if (_filteredInvoices.isEmpty)
                  Center(child: Text(loc?.translate('no_sales_message') ?? 'No sales found'))
                else
                  ..._filteredInvoices.map((invoice) => Card(
  margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
  child: ExpansionTile(
    leading: const CircleAvatar(child: Icon(Icons.receipt_long_outlined, size: 20)),
    title: Text(invoice.id, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
    subtitle: Text(SafeDateFormat.dateTime(invoice.date)),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${currencyFormat.format(invoice.totalAmount - invoice.discount)} ${settings.currencySymbol}',
          style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold),
        ),
        const SizedBox(width: 8),
        IconButton(
          icon: const Icon(Icons.picture_as_pdf, color: Colors.deepOrange),
          tooltip: loc?.translate('export_pdf') ?? 'Export PDF',
          onPressed: () async {
            try {
              final pdfBytes = await cash_sell.PdfInvoiceHelper.generateInvoice(
                invoiceId: invoice.id,
                cartItems: invoice.items,
                subtotal: invoice.items.fold(0.0, (sum, item) => sum + (item.salePrice * item.quantity)),
                discountAmount: invoice.discount,
                totalAmount: invoice.totalAmount,
                amountPaid: invoice.amountPaid,
                changeDue: invoice.changeDue,
                settingsProvider: settings,
                loc: loc!,
                cashierName: _getUserName(invoice.userId),
              );
              await ReportPrintingHelper.printReport(
                baseName: 'invoice_${invoice.id}',
                subfolder: 'cash sells',
                buildPdf: () async => pdfBytes,
              );
            } catch (e) {
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('${loc?.translate('failed_to_export_pdf') ?? 'Failed to export PDF'}: $e'),
                  backgroundColor: Colors.red,
                ),
              );
            }
          },
        ),
      ],
    ),
    children: invoice.items.map((item) {
      return ListTile(
        title: Text(item.productName),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${loc?.translate('sale_price') ?? 'Sale Price'}: ${currencyFormat.format(item.salePrice)} ${settings.currencySymbol}'),
            Text('${loc?.qty ?? 'Qty'}: ${item.quantity}'),
          ],
        ),
        trailing: Text('${currencyFormat.format(item.salePrice * item.quantity)} ${settings.currencySymbol}'),
      );
    }).toList(),
  ),
)),
                Card(
                  margin: EdgeInsets.zero,
                  elevation: 4,
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
       
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('${loc?.translate('total_sales_display') ?? 'Total Sales'}:', style: Theme.of(context).textTheme.titleMedium),
                        Chip(
                  
                          label: Text(
                            '${currencyFormat.format(totalSalesIqd)} ${settings.currencySymbol}',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                          ),
                          backgroundColor: Theme.of(context).colorScheme.primary,
      
                        )
                      ],
                    ),
                  ),
                )
              ],
            ),
          ),
        ],
      ),
    );
  }
}