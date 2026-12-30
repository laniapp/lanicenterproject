import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';
import 'package:provider/provider.dart';
import 'package:lani_pos/helpers/app_localizations.dart';
import '../providers/customer_provider.dart';
import '../models/customer.dart';

class CustomerManagementScreen extends StatelessWidget {
  // FIX: Added {super.key}
  final bool embedded;
  const CustomerManagementScreen({super.key, this.embedded = false});

  static const String routeName = 'customers';


  void _showAddEditDialog(BuildContext context, {Customer? customer}) {
    final nameController = TextEditingController(text: customer?.name);
    final phoneController = TextEditingController(text: customer?.phone);
    final addressController = TextEditingController(text: customer?.address);
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
  title: Text(customer == null ? (AppLocalizations.of(context)?.translate('add_customer') ?? 'Add Customer') : (AppLocalizations.of(context)?.translate('edit_customer_info') ?? 'Edit Customer Info')),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
       
              children: [
                TextFormField(
                  controller: nameController,
                  decoration: InputDecoration(labelText: AppLocalizations.of(context)?.translate('customer_name') ?? 'Customer Name'),
                  validator: (v) => v!.isEmpty ? (AppLocalizations.of(context)?.translate('name_cannot_be_empty') ?? 'Name cannot be empty') : null,
       
                ),
                TextFormField(
                  controller: phoneController,
                  decoration: InputDecoration(labelText: AppLocalizations.of(context)?.translate('phone_number') ?? 'Phone Number'),
                  keyboardType: TextInputType.phone,
                  validator: (v) => v!.isEmpty ? (AppLocalizations.of(context)?.translate('phone_cannot_be_empty') ?? 'Phone cannot be empty') : null,
                ),
                TextFormField(
                  controller: addressController,
                  decoration: InputDecoration(labelText: AppLocalizations.of(context)?.translate('address') ?? 'Address'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(AppLocalizations.of(context)?.back ?? 'Back')),
          ElevatedButton(
            child: Text(AppLocalizations.of(context)?.save ?? 'Save'),
      
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              final customerProvider = Provider.of<CustomerProvider>(context, listen: false);
              try {
                if (customer == null) {
                  await customerProvider.addCustomer(nameController.text, phoneController.text, addressController.text);
                } else {
                  await customerProvider.updateCustomer(customer.id, nameController.text, phoneController.text, addressController.text);
                }
                if(ctx.mounted) Navigator.of(ctx).pop();
              } catch (e) {
                // Handle error
              }
            },
          )
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final customerProvider = Provider.of<CustomerProvider>(context);
    final scheme = Theme.of(context).colorScheme;
    final body = LaniFadeRise(
      child: RefreshIndicator(
        onRefresh: () => Provider.of<CustomerProvider>(context, listen: false).fetchAndSetCustomers(),
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 80),
          itemCount: customerProvider.customers.length,
          itemBuilder: (ctx, i) {
            final customer = customerProvider.customers[i];

            return LaniPanel(
              margin: const EdgeInsets.symmetric(vertical: 4),
              padding: EdgeInsets.zero,
              child: Material(
                color: Colors.transparent,
                child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: scheme.primary.withValues(alpha: 0.12),
                  child: Icon(Icons.person_outline, color: scheme.primary),
                ),
                title: Text(customer.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(customer.phone),
                trailing: IconButton(
                  icon: Icon(Icons.edit_outlined, color: scheme.primary),
                  tooltip: AppLocalizations.of(context)?.edit ?? AppLocalizations.of(context)?.translate('edit_customer') ?? 'Edit Customer',
                  onPressed: () => _showAddEditDialog(context, customer: customer),
                ),
              ),
              ),
            );
          },
        ),
      ),
    );
    final fab = FloatingActionButton(
      backgroundColor: scheme.primary,
      foregroundColor: LaniPos.onPrimary,
      child: const Icon(Icons.add),
      onPressed: () => _showAddEditDialog(context),
    );
    if (embedded) {
      return Scaffold(body: body, floatingActionButton: fab);
    }
    return Scaffold(
      appBar: AppBar(
        backgroundColor: scheme.primary,
        foregroundColor: LaniPos.onPrimary,
        title: Text(AppLocalizations.of(context)?.customerManagement ?? 'Customer Management'),
      ),
      body: body,
      floatingActionButton: fab,
    );
  }
}