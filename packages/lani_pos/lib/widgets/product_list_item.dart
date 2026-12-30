import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';

import '../screens/add_edit_product_screen.dart';
import '../providers/product_provider.dart';
import '../providers/invoice_provider.dart';
import '../providers/settings_provider.dart';
import '../helpers/app_localizations.dart';
import '../helpers/responsive.dart';

class ProductListItem extends StatelessWidget {
  final String id;
  final String name;
  const ProductListItem({super.key, required this.id, required this.name});

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final invoiceData = Provider.of<InvoiceProvider>(context);
    final sellPrice = invoiceData.getLatestSellPrice(id);
    final currencyFormat = NumberFormat("#,##0");
    final compact = AppResponsive.isCompact(context);
    final priceUnset = sellPrice == null;

    return LaniPanel(
      padding: EdgeInsets.zero,
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
        dense: true,
        contentPadding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 12,
          vertical: compact ? 2 : 0,
        ),
        leading: CircleAvatar(
          backgroundColor: LaniPos.primarySoft,
          child: Icon(Icons.inventory_2_outlined, color: LaniPos.primary, size: 18),
        ),
        title: Text(
          name,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          priceUnset
              ? (AppLocalizations.of(context)?.priceNotSet ?? 'Price not set')
              : '${currencyFormat.format(sellPrice)} ${settings.currencySymbol}',
          style: TextStyle(
            color: priceUnset ? LaniOcean.warning : LaniOcean.muted,
            fontWeight: FontWeight.w500,
            fontSize: 12.5,
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.edit_outlined, size: 20),
              tooltip: AppLocalizations.of(context)?.edit ??
                  AppLocalizations.of(context)?.translate('edit') ??
                  'Edit',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const AddEditProductScreen(),
                  settings: RouteSettings(arguments: id),
                ),
              ),
              color: LaniPos.primary,
              visualDensity: VisualDensity.compact,
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline, size: 20),
              tooltip: AppLocalizations.of(context)?.delete ??
                  AppLocalizations.of(context)?.translate('delete') ??
                  'Delete',
              color: LaniOcean.danger,
              visualDensity: VisualDensity.compact,
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text(AppLocalizations.of(context)?.areYouSure ?? 'Are you sure?'),
                    content: Text(
                      AppLocalizations.of(context)?.translate('delete_product_confirm') ??
                          'Are you sure you want to delete this product?',
                    ),
                    actions: [
                      TextButton(
                        child: Text(AppLocalizations.of(context)?.no ?? 'No'),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                      TextButton(
                        child: Text(
                          AppLocalizations.of(context)?.yes ?? 'Yes',
                          style: TextStyle(color: LaniOcean.danger),
                        ),
                        onPressed: () {
                          Provider.of<ProductProvider>(context, listen: false).deleteProduct(id);
                          Navigator.of(ctx).pop();
                        },
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
        ),
      ),
    );
  }
}
