import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../helpers/safe_date_format.dart';
import 'package:provider/provider.dart';
import '../helpers/accountant_report_pdf_helper.dart';
import 'dart:io';
import 'package:path/path.dart' as p;
import '../helpers/app_localizations.dart';
import '../helpers/app_paths.dart';
import '../models/accountant_invoice.dart';
import '../models/invoice.dart';
import '../models/sale_invoice.dart';
import '../providers/return_invoice_provider.dart';
import '../providers/sale_invoice_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/user_provider.dart';
import './invoice_detail_screen.dart';

class AccountantScreen extends StatefulWidget {
  static const String routeName = 'accountant';
  final bool embedded;

  const AccountantScreen({super.key, this.embedded = false});

  @override
  State<AccountantScreen> createState() => _AccountantScreenState();
}

class _AccountantScreenState extends State<AccountantScreen> {
  List<AccountantInvoice> _allInvoices = [];
  List<AccountantInvoice> _filteredInvoices = [];
  String _searchQuery = '';
  String _invoiceTypeFilter = 'All'; // internal key: All | Sale | Return
  InvoiceStatus? _statusFilter;
  DateTimeRange? _dateRangeFilter;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadAllInvoices();
    });
  }
  // Resolve a readable user display name from either a userId string or an invoice-like object.
  String _resolveUserName(dynamic invoiceOrUserId) {
    final loc = AppLocalizations.of(context);
    final unknown = loc?.translate('unknown') ?? 'Unknown';
    try {
      final userProvider = Provider.of<UserProvider>(context, listen: false);

      // If a plain userId string was passed
      if (invoiceOrUserId is String) {
        final uid = invoiceOrUserId.trim();
        if (uid.isEmpty) return unknown;
        // First try treating it as an id
        final byId = userProvider.getUserById(uid);
        if (byId != null) {
          if (byId.name.isNotEmpty) return byId.name; // prefer full name
          return byId.username;
        }
        // If no user by id, try matching by username (some records stored username instead of id)
        try {
          // Try resolving username against full user list (includes hidden users like )
          final byUsername = Provider.of<UserProvider>(context, listen: false).getUserByUsername(uid);
          if (byUsername != null) return byUsername.name.isNotEmpty ? byUsername.name : byUsername.username;
        } catch (_) {
          // not found by username
        }
        // fallback to raw string
        return uid;
      }

      // Treat as invoice-like object and try several common fields
      final inv = invoiceOrUserId;
      if (inv == null) return unknown;

      // Preferred: resolve by userId field if present
      try {
        final dynamic possibleUserId = inv.userId;
        if (possibleUserId is String && possibleUserId.trim().isNotEmpty) {
          final user = userProvider.getUserById(possibleUserId);
          if (user != null && user.name.isNotEmpty) return user.name;
          return user?.username ?? possibleUserId;
        }
      } catch (_) {}

      // Fallback: check invoice-stored display fields
      try {
        final candidates = <dynamic>[
          inv.userName,
          inv.username,
          inv.name,
          inv.createdBy,
          inv.cashierName,
        ];
        for (final c in candidates) {
          if (c is String && c.trim().isNotEmpty) return c;
        }
      } catch (_) {}
    } catch (_) {}

    return unknown;
  }

  Future<void> _loadAllInvoices() async {
    if (!mounted) return;
    final saleProvider = Provider.of<SaleInvoiceProvider>(context, listen: false);
    final returnProvider = Provider.of<ReturnInvoiceProvider>(context, listen: false);
    await Future.wait([
      saleProvider.fetchAndSetSaleInvoices(),
      returnProvider.fetchAndSetReturnInvoices(),
    ]);
    if (!mounted) return;

    final List<AccountantInvoice> combinedList = [];
    combinedList.addAll(saleProvider.invoices.map((inv) => AccountantInvoice(
          id: inv.id,
          type: 'Sale',
          date: inv.date,
          totalAmount: inv.totalAmount - inv.discount,
          customerName: inv.customerName,
          status: inv.status,
          userId: _resolveUserName(inv.userId),
          originalInvoice: inv,
        )));
    combinedList.addAll(returnProvider.returnInvoices.map((inv) {
      // Try to get customer name from original sale invoice
      String customerName = 'N/A';
      final sale = saleProvider.invoices.firstWhere(
        (s) => s.id == inv.originalSaleInvoiceId,
        orElse: () => SaleInvoice(
          id: '',
          customerId: null,
          customerName: 'N/A',
          paymentMethod: 'cash',
          items: [],
          totalAmount: 0.0,
          totalAmountUsd: 0.0,
          discount: 0.0,
          discountUsd: 0.0,
          amountPaid: 0.0,
          amountPaidUsd: 0.0,
          changeDue: 0.0,
          changeDueUsd: 0.0,
          date: DateTime.now(),
          userId: '',
          status: InvoiceStatus.normal,
          accountantNotes: '',
        ),
      );
      customerName = sale.customerName;
      return AccountantInvoice(
        id: inv.id,
        type: 'Return',
        date: inv.date,
        totalAmount: inv.totalAmount,
        customerName: customerName,
        status: inv.status,
  userId: _resolveUserName(inv.userId),
        originalInvoice: inv,
      );
    }));
    combinedList.sort((a, b) => b.date.compareTo(a.date));
    setState(() {
      _allInvoices = combinedList;
    });
    _filterInvoices();
  }

  void _filterInvoices() {
    List<AccountantInvoice> results = _allInvoices;
  if (_invoiceTypeFilter != 'All') {
      results = results.where((inv) => inv.type == _invoiceTypeFilter).toList();
    }
    if (_statusFilter != null) {
      results = results.where((inv) => inv.status == _statusFilter).toList();
    }
    if (_dateRangeFilter != null) {
      results = results.where((inv) {
        final invDate = inv.date;
        return invDate.isAfter(_dateRangeFilter!.start.subtract(const Duration(days: 1))) &&
            invDate.isBefore(_dateRangeFilter!.end.add(const Duration(days: 1)));
      }).toList();
    }
    if (_searchQuery.isNotEmpty) {
      final query = _searchQuery.toLowerCase();
      results = results.where((inv) {
        return inv.id.toLowerCase().contains(query) ||
            inv.customerName.toLowerCase().contains(query) ||
            inv.userId.toLowerCase().contains(query);
      }).toList();
    }
    setState(() {
      _filteredInvoices = results;
    });
  }

  Future<void> _selectDateRange(BuildContext context) async {
    final newDateRange = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDateRange: _dateRangeFilter ?? DateTimeRange(start: DateTime.now().subtract(const Duration(days: 7)), end: DateTime.now()),
    );
    if (newDateRange != null) {
      setState(() => _dateRangeFilter = newDateRange);
      _filterInvoices();
    }
  }
  
  // CSV export helper still available via context menu; PDF export is handled by AppBar action.

  @override
  Widget build(BuildContext context) {
  final loc = AppLocalizations.of(context);
  double totalSales = 0;
    double totalReturns = 0;
    for (final inv in _filteredInvoices) {
      if (inv.type == 'Sale') totalSales += inv.totalAmount;
      if (inv.type == 'Return') totalReturns += inv.totalAmount;
    }

    final content = RefreshIndicator(
        onRefresh: _loadAllInvoices,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            _buildFilterBar(loc),
            if (_filteredInvoices.isEmpty)
              Center(
                  child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Text(loc?.noReceiptsFound ?? 'No receipts found'),
              ))
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: _buildDataTable(loc),
              ),
            _buildSummaryBar(totalSales, totalReturns, loc),
          ],
        ),
      );

    if (widget.embedded) {
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    loc?.translate('accounting_panel_title') ?? 'Invoices Audit',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.download_outlined),
                  onPressed: _filteredInvoices.isEmpty
                      ? null
                      : () async {
                          final settings = Provider.of<SettingsProvider>(context, listen: false);
                          final userProvider = Provider.of<UserProvider>(context, listen: false);
                          final preparedBy = userProvider.currentUser?.name ?? '';
                          final bytes = await AccountantReportPdfHelper.generateReport(
                            invoices: _filteredInvoices,
                            settings: settings,
                            loc: loc!,
                            dateRange: _dateRangeFilter,
                            preparedBy: preparedBy,
                          );
                          final folder = await AppPaths.invoicesSubfolder('accountant_reports');
                          final filename = 'accountant_report_${DateTime.now().toIso8601String().replaceAll(':', '-')}.pdf';
                          final filePath = p.join(folder, filename);
                          await File(filePath).writeAsBytes(bytes);
                          try {
                            await AppPaths.openFile(filePath);
                          } catch (_) {}
                        },
                  tooltip: loc?.translate('export') ?? 'Export',
                ),
              ],
            ),
          ),
          Expanded(child: content),
        ],
      );
    }


    return Scaffold(
      appBar: AppBar(
        title: Text(loc?.translate('accounting_panel_title') ?? 'Accounting Panel'),
        actions: [
          IconButton(
            icon: const Icon(Icons.download_outlined),
            onPressed: _filteredInvoices.isEmpty ? null : () async {
              // Generate a professional PDF and save to invoices folder
              final settings = Provider.of<SettingsProvider>(context, listen: false);
              final userProvider = Provider.of<UserProvider>(context, listen: false);
              final preparedBy = userProvider.currentUser?.name ?? '';
              final bytes = await AccountantReportPdfHelper.generateReport(
                invoices: _filteredInvoices,
                settings: settings,
                loc: loc!,
                dateRange: _dateRangeFilter,
                preparedBy: preparedBy,
              );

              final folder = await AppPaths.invoicesSubfolder('accountant_reports');
              final filename = 'accountant_report_${DateTime.now().toIso8601String().replaceAll(':','-')}.pdf';
              final filePath = p.join(folder, filename);
              final file = File(filePath);
              await file.writeAsBytes(bytes);
              try { await AppPaths.openFile(filePath); } catch (_) {}
            },
            tooltip: loc?.translate('export') ?? 'Export',
          ),
        ],
      ),
      body: content,
    );
  }

  Widget _buildSummaryBar(double sales, double returns, AppLocalizations? loc) {
    final currencyFormat = NumberFormat("#,##0");
    final settings = Provider.of<SettingsProvider>(context, listen: false);

    return Card(
      margin: EdgeInsets.zero,
      elevation: 4,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildSummaryItem(loc?.totalSales ?? 'Total Sales', sales, settings.currencySymbol, currencyFormat, Colors.green),
            _buildSummaryItem(loc?.translate('total_returns') ?? loc?.totalReturns ?? 'Total Returns', returns, settings.currencySymbol, currencyFormat, Colors.orange),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryItem(String label, double value, String symbol, NumberFormat format, Color color) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        Text(
          '${format.format(value)} $symbol',
          style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 16),
        ),
      ],
    );
  }

  Widget _buildFilterBar(AppLocalizations? loc) {
    return Padding(
      padding: const EdgeInsets.all(8.0),
      child: Column(
        children: [
          TextField(
            controller: _searchController,
            decoration: InputDecoration(
              labelText: loc?.search ?? 'Search',
            
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      tooltip: loc?.clear ?? loc?.translate('clear') ?? 'Clear',
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                        _filterInvoices();
                      },
                    )
                  : null,
            ),
            onChanged: (value) {
              setState(() => _searchQuery = value);
              _filterInvoices();
            },
       
           ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildFilterDropdown<String>(
   
                   value: _invoiceTypeFilter,
                  items: ['All', 'Sale', 'Return'], // internal values
                  onChanged: (value) {
                    setState(() => _invoiceTypeFilter = value!);
                    _filterInvoices();
                  },
                  label: loc?.translate('invoice_type_label') ?? 'Invoice Type',
                  itemBuilder: (val) => Text(_localizedInvoiceType(val, loc)),
                ),
                const SizedBox(width: 8),
                _buildFilterDropdown<InvoiceStatus?>(
                  value: _statusFilter,
          
                  items: [null, ...InvoiceStatus.values],
                  onChanged: (value) {
                    setState(() => _statusFilter = value);
                    _filterInvoices();
                  },
        
                   label: loc?.status ?? 'Status',
                  itemBuilder: (status) => Text(_getStatusText(status)),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  
                  icon: const Icon(Icons.date_range),
                  label: Text(_dateRangeFilter == null ? (loc?.selectDateRange ?? 'Select Date Range') : SafeDateFormat.range(_dateRangeFilter!.start, _dateRangeFilter!.end)),
                  onPressed: () => _selectDateRange(context),
                ),
                if (_dateRangeFilter != null)
              
                   IconButton(
                    icon: const Icon(Icons.clear, color: Colors.red),
                    tooltip: loc?.clear ?? loc?.translate('clear_date_range') ?? 'Clear Date Range',
                    onPressed: () {
                      setState(() => _dateRangeFilter = null);
                      _filterInvoices();
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterDropdown<T>({ required T value, required List<T> items, required ValueChanged<T?> onChanged, required String label, Widget Function(T)? itemBuilder}) {
    return DropdownButton<T>(
      value: value,
      hint: Text(label),
      items: items.map<DropdownMenuItem<T>>((T item) {
        return DropdownMenuItem<T>(
          value: item,
          child: itemBuilder != null ? itemBuilder(item) : Text(item.toString()),
        );
      }).toList(),
  
         onChanged: onChanged,
    );
  }

  Widget _buildDataTable(AppLocalizations? loc) {
  final currencyFormat = NumberFormat("#,##0");
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    return DataTable(
      columns: [
        DataColumn(label: Text(loc?.translate('invoice_number_colon') ?? loc?.invoiceNumber ?? 'Invoice Number')),
        DataColumn(label: Text(loc?.type ?? 'Type')),
        DataColumn(label: Text(loc?.date ?? 'Date')),
        DataColumn(label: Text(loc?.translate('customer') ?? 'Customer')),
        DataColumn(label: Text(loc?.total ?? 'Total')),
        DataColumn(label: Text(loc?.user ?? 'User')),
        DataColumn(label: Text(loc?.status ?? 'Status')),
        DataColumn(label: Text(loc?.actions ?? 'Actions')),
      ],
      rows: _filteredInvoices.map((inv) {
   
           return DataRow(cells: [
          DataCell(Text(inv.originalInvoice.id.toString())),
          DataCell(Text(_localizedInvoiceType(inv.type, loc))),
          DataCell(Text(SafeDateFormat.date(inv.date))),
          DataCell(Text(inv.customerName)),
          DataCell(Text('${currencyFormat.format(inv.totalAmount)} ${settings.currencySymbol}')),
          DataCell(Text(inv.userId)),
          DataCell(
            Container(
          
               padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(color: _getStatusColor(inv.status), borderRadius: BorderRadius.circular(10)),
              child: Text(_getStatusText(inv.status), style: const TextStyle(color: Colors.white)),
            ),
          ),
          DataCell(
            IconButton(
              icon: const Icon(Icons.visibility),
              tooltip: loc?.translate('view_details') ?? 'View Details',
              onPressed: () async {
                // Map type to lowercase for InvoiceDetailScreen
                String invoiceType;
                switch (inv.type) {
                  case 'Sale':
                    invoiceType = 'sale';
                    break;
                  case 'Return':
                    invoiceType = 'return';
                    break;
                  default:
                    invoiceType = inv.type.toLowerCase();
                }
                await Navigator.of(context).push(MaterialPageRoute(builder: (context) => InvoiceDetailScreen(invoiceId: inv.id, invoiceType: invoiceType)));
                _loadAllInvoices();
              },
            ),
          ),
        ]);
      }).toList(),
    );
  }

  String _getStatusText(InvoiceStatus? status) {
    final loc = AppLocalizations.of(context);
    switch (status) {
      case InvoiceStatus.normal:
        return loc?.normal ?? 'Normal';
      case InvoiceStatus.flagged:
        return loc?.flagged ?? 'Flagged';
      case InvoiceStatus.verified:
        return loc?.verified ?? 'Verified';
      default:
        return loc?.translate('all') ?? loc?.translate('all_time') ?? 'All';
    }
  }

  String _localizedInvoiceType(String type, AppLocalizations? loc) {
    switch (type) {
      case 'Sale':
        return loc?.sale ?? 'Sale';
      case 'Return':
        return loc?.returnText ?? loc?.translate('return') ?? 'Return';
      case 'All':
        return loc?.translate('all') ?? loc?.translate('all_time') ?? 'All';
      default:
        return type;
    }
  }

  Color _getStatusColor(InvoiceStatus status) {
    switch (status) {
      case InvoiceStatus.normal: return Colors.blue;
      case InvoiceStatus.flagged: return Colors.orange;
      case InvoiceStatus.verified: return Colors.green;
    }
  }
}