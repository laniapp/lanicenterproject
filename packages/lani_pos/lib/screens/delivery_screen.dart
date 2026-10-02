import '../helpers/delivery_report_helper.dart';
import '../providers/settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';
import 'package:provider/provider.dart';
import '../helpers/app_localizations.dart';
import '../models/delivery.dart';
import '../models/delivery_item.dart';
import '../providers/delivery_provider.dart';
import '../providers/sale_invoice_provider.dart';
import 'dart:io';
import 'package:path/path.dart' as p;
import '../helpers/app_paths.dart';
import 'dart:typed_data';

Future<String> _getInvoicesSubfolder(String subfolder) async {
  return AppPaths.invoicesSubfolder(subfolder);
}

Future<void> _saveDeliveryPdfAndOpen(Uint8List pdfBytes, String filename) async {
  try {
    final folder = await _getInvoicesSubfolder('delivery invoice');
    final filePath = p.join(folder, filename);
    final file = File(filePath);
    await file.writeAsBytes(pdfBytes);
    await AppPaths.openFile(filePath);
  } catch (e) {
    debugPrint('Error saving or opening delivery PDF: $e');
  }
}

class DeliveryScreen extends StatelessWidget {
  static const String routeName = 'delivery';
  final bool embedded;
  const DeliveryScreen({super.key, this.embedded = false});

  @override
  Widget build(BuildContext context) {
  final loc = AppLocalizations.of(context);
  final deliveryProvider = Provider.of<DeliveryProvider>(context);
  final saleInvoiceProvider = Provider.of<SaleInvoiceProvider>(context);

    void showAddDeliveryDialog() {
      showDialog(
        context: context,
        builder: (ctx) {
          // Use real sell invoices
          final invoices = saleInvoiceProvider.invoices;
          String? selectedInvoiceId = invoices.isNotEmpty ? invoices.last.id : '';
          String customerName = '';
          String address = '';
          String phone = '';
          double deliveryFee = 0.0;
          double subtotal = 0.0;
          double discount = 0.0;
          double total = 0.0;
          List<DeliveryItem> deliveryItems = [];
          // Optionally prefill customer fields from the last sell invoice
          if (invoices.isNotEmpty) {
            final inv = invoices.last;
            customerName = inv.customerName;
            address = '';
            phone = '';
            // Map sell invoice items to delivery items
            deliveryItems = inv.items.map((item) => DeliveryItem(
              productId: item.productId,
              productName: item.productName,
              quantity: item.quantity,
              salePriceIqd: item.salePriceIqd,
              salePriceUsd: item.salePriceUsd,
            )).toList();
            subtotal = deliveryItems.fold(0.0, (sum, i) => sum + (i.salePriceIqd * i.quantity));
            discount = inv.discount;
            total = subtotal - discount + deliveryFee;
          }
          return StatefulBuilder(
            builder: (context, setState) {
              void fillCustomerFields(String? invoiceId) {
                if (invoiceId == null) return;
                final inv = invoices.firstWhere((i) => i.id == invoiceId, orElse: () => invoices.last);
                setState(() {
                  customerName = inv.customerName;
                  address = '';
                  phone = '';
                  deliveryItems = inv.items.map((item) => DeliveryItem(
                    productId: item.productId,
                    productName: item.productName,
                    quantity: item.quantity,
                    salePriceIqd: item.salePriceIqd,
                    salePriceUsd: item.salePriceUsd,
                  )).toList();
                  subtotal = deliveryItems.fold(0.0, (sum, i) => sum + (i.salePriceIqd * i.quantity));
                  discount = inv.discount;
                  total = subtotal - discount + deliveryFee;
                });
              }
              return AlertDialog(
                title: Text(loc?.translate('create_delivery') ?? 'Create Delivery'),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DropdownButtonFormField<String>(
                        decoration: InputDecoration(labelText: loc?.translate('select_invoice') ?? 'Select Invoice'),
                        items: invoices.map((inv) => DropdownMenuItem(
                          value: inv.id,
                          child: Text(inv.id), // Show SALE-... number
                        )).toList(),
                        onChanged: (val) {
                          setState(() => selectedInvoiceId = val);
                          fillCustomerFields(val);
                        },
                      ),
                      TextFormField(
                        decoration: InputDecoration(labelText: loc?.translate('customer_name') ?? 'Customer Name'),
                        initialValue: customerName,
                        onChanged: (val) => setState(() => customerName = val),
                      ),
                      TextFormField(
                        decoration: InputDecoration(labelText: loc?.translate('address') ?? 'Address'),
                        initialValue: address,
                        onChanged: (val) => setState(() => address = val),
                      ),
                      TextFormField(
                        decoration: InputDecoration(labelText: loc?.translate('phone') ?? 'Phone'),
                        initialValue: phone,
                        onChanged: (val) => setState(() => phone = val),
                      ),
                      // Delivery fee input
                      TextFormField(
                        decoration: InputDecoration(labelText: loc?.translate('delivery_fee') ?? 'Delivery Fee'),
                        initialValue: deliveryFee.toString(),
                        keyboardType: TextInputType.number,
                        onChanged: (val) {
                          deliveryFee = double.tryParse(val) ?? 0.0;
                          setState(() {
                            total = subtotal - discount + deliveryFee;
                          });
                        },
                      ),
                      const SizedBox(height: 8),
                      // Subtotal, Discount, Total
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(loc?.translate('subtotal') ?? 'Subtotal'),
                          Text(subtotal.toStringAsFixed(2)),
                        ],
                      ),
                      if (discount > 0)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(loc?.translate('discount') ?? 'Discount'),
                            Text('-${discount.toStringAsFixed(2)}'),
                          ],
                        ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(loc?.translate('total') ?? 'Total', style: const TextStyle(fontWeight: FontWeight.bold)),
                          Text(total.toStringAsFixed(2), style: const TextStyle(fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    child: Text(loc?.translate('cancel') ?? 'Cancel'),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                  ElevatedButton(
                    child: Text(loc?.translate('create') ?? 'Create'),
                    onPressed: () {
                      if (selectedInvoiceId != null) {
                        deliveryProvider.addDelivery(Delivery(
                          id: DateTime.now().toIso8601String(),
                          customerName: customerName,
                          address: address,
                          phone: phone,
                          status: 'Pending',
                          deliveredDate: null,
                          items: deliveryItems,
                          deliveryFee: deliveryFee,
                          subtotal: subtotal,
                          discount: discount,
                          total: total,
                        ));
                        Navigator.of(ctx).pop();
                      }
                    },
                  ),
                ],
              );
            },
          );
        },
      );
    }

    void showDeliveryDetails(Delivery delivery) {
      showDialog(
        context: context,
        builder: (ctx) {
          String status = delivery.status;
          return StatefulBuilder(
            builder: (context, setState) {
              Future<void> printDeliverySlip() async {
                final settings = Provider.of<SettingsProvider>(context, listen: false);
                final loc = AppLocalizations.of(context)!;
                final pdfBytes = await DeliveryReportHelper.generateDeliveryReport(
                  delivery: delivery,
                  settingsProvider: settings,
                  loc: loc,
                );
                // Save PDF to invoices folder with a unique filename
                // Sanitize filename for Windows (remove forbidden characters)
                String safeId = delivery.id
                  .replaceAll(':', '_')
                  .replaceAll('/', '_')
                  .replaceAll('\\', '_')
                  .replaceAll('?', '_')
                  .replaceAll('*', '_')
                  .replaceAll('<', '_')
                  .replaceAll('>', '_')
                  .replaceAll('|', '_')
                  .replaceAll('"', '_');
                final filename = 'DELIVERY-$safeId.pdf';
                await _saveDeliveryPdfAndOpen(pdfBytes, filename);
                // Optionally, still allow printing if needed:
                // await Printing.layoutPdf(onLayout: (format) async => pdfBytes);
              }
              return AlertDialog(
                title: Text(loc?.translate('delivery_details') ?? 'Delivery Details'),
                content: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${loc?.translate('customer') ?? 'Customer'}: ${delivery.customerName}'),
                      Text('${loc?.translate('address') ?? 'Address'}: ${delivery.address}'),
                      Text('${loc?.translate('phone') ?? 'Phone'}: ${delivery.phone}'),
                      Text('${loc?.translate('items') ?? 'Items'}: ${delivery.items.join(', ')}'),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        value: status,
                        decoration: InputDecoration(labelText: loc?.translate('status') ?? 'Status'),
                        items: ['Pending', 'Out for Delivery', 'Delivered', 'Cancelled']
                            .map((s) => DropdownMenuItem(
                                  value: s,
                                  child: Text(loc?.translate(s.toLowerCase().replaceAll(' ', '_')) ?? s),
                                ))
                            .toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => status = val);
                        },
                      ),
                      const SizedBox(height: 8),
                      if (delivery.deliveredDate != null)
                        Text('${loc?.translate('delivered_on') ?? 'Delivered on'}: ${delivery.deliveredDate}'),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    child: Text(loc?.translate('close') ?? 'Close'),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                  ElevatedButton(
                    child: Text(loc?.translate('update_status') ?? 'Update Status'),
                    onPressed: () {
                      deliveryProvider.updateDeliveryStatus(delivery.id, status,
                        deliveredDate: status == 'Delivered' ? DateTime.now() : null,
                      );
                      Navigator.of(ctx).pop();
                    },
                  ),
                  OutlinedButton(
                    onPressed: printDeliverySlip,
                    child: Text(loc?.translate('print_slip') ?? 'Print Slip'),
                  ),
                ],
              );
            },
          );
        },
      );
    }

  String searchQuery = '';
    final body = Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // --- Reserved for future delivery reports ---
          // --- Search/Filter Bar ---
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8.0),
            child: TextField(
              decoration: InputDecoration(
                labelText: loc?.translate('search') ?? 'Search',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
              onChanged: (val) {
                searchQuery = val.toLowerCase();
                // setState would be needed if this was a StatefulWidget
              },
            ),
          ),
          Text(loc?.translate('active_deliveries') ?? 'Active Deliveries', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          Expanded(
            child: ListView.builder(
              itemCount: deliveryProvider.activeDeliveries.length,
              itemBuilder: (ctx, i) {
                final delivery = deliveryProvider.activeDeliveries[i];
                if (searchQuery.isNotEmpty &&
                    !delivery.customerName.toLowerCase().contains(searchQuery) &&
                    !delivery.address.toLowerCase().contains(searchQuery) &&
                    !delivery.status.toLowerCase().contains(searchQuery)) {
                  return const SizedBox.shrink();
                }
                return LaniPanel(
                  margin: const EdgeInsets.symmetric(vertical: 8),
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    leading: Icon(Icons.delivery_dining, color: LaniOcean.warning),
                    title: Text(delivery.customerName),
                    subtitle: Text('${loc?.translate('status') ?? 'Status'}: ${loc?.translate(delivery.status.toLowerCase().replaceAll(' ', '_')) ?? delivery.status}'),
                    trailing: IconButton(
                      icon: Icon(Icons.info_outline, color: Theme.of(context).colorScheme.primary),
                      onPressed: () => showDeliveryDetails(delivery),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 24),
          Text(loc?.translate('delivery_history') ?? 'Delivery History', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          Expanded(
            child: ListView.builder(
              itemCount: deliveryProvider.completedDeliveries.length,
              itemBuilder: (ctx, i) {
                final delivery = deliveryProvider.completedDeliveries[i];
                if (searchQuery.isNotEmpty &&
                    !delivery.customerName.toLowerCase().contains(searchQuery) &&
                    !delivery.address.toLowerCase().contains(searchQuery) &&
                    !delivery.status.toLowerCase().contains(searchQuery)) {
                  return const SizedBox.shrink();
                }
                return LaniPanel(
                  margin: const EdgeInsets.symmetric(vertical: 8),
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    leading: const Icon(Icons.check_circle, color: LaniOcean.success),
                    title: Text(delivery.customerName),
                    subtitle: Text('${loc?.translate('delivered_on') ?? 'Delivered on'}: ${delivery.deliveredDate}'),
                    trailing: IconButton(
                      icon: Icon(Icons.info_outline, color: Theme.of(context).colorScheme.primary),
                      onPressed: () => showDeliveryDetails(delivery),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );

    if (embedded) {
      return Scaffold(
        body: LaniFadeRise(child: body),
        floatingActionButton: FloatingActionButton(
          backgroundColor: Theme.of(context).colorScheme.primary,
          foregroundColor: LaniPos.onPrimary,
          tooltip: loc?.translate('add_delivery') ?? 'Add Delivery',
          onPressed: showAddDeliveryDialog,
          child: const Icon(Icons.add),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: LaniPos.onPrimary,
        title: Text(loc?.translate('delivery_management') ?? 'Delivery Management'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: loc?.translate('add_delivery') ?? 'Add Delivery',
            onPressed: showAddDeliveryDialog,
          ),
        ],
      ),
      body: LaniFadeRise(child: body),
    );
  }
}
