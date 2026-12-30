import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';
import 'package:provider/provider.dart';
import '../providers/accountant_close_provider.dart';
import '../providers/expenditure_provider.dart';
import '../helpers/app_localizations.dart';
import '../widgets/row_skeleton.dart';
import '../helpers/safe_date_format.dart';
import 'add_expenditure_screen.dart';

class ExpenditureListScreen extends StatefulWidget {
  static const routeName = '/expenditures';
  final bool embedded;
  const ExpenditureListScreen({super.key, this.embedded = false});

  @override
  State<ExpenditureListScreen> createState() => _ExpenditureListScreenState();
}

class _ExpenditureListScreenState extends State<ExpenditureListScreen> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Provider.of<ExpenditureProvider>(context, listen: false).fetchAndSet();
      if (!mounted) return;
      setState(() => _loading = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final provider = Provider.of<ExpenditureProvider>(context);
    final scheme = Theme.of(context).colorScheme;
    final body = _loading
        ? const PosRowSkeleton()
        : LaniFadeRise(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${loc?.translate('total_expenditure') ?? 'Total Expenditure'}: ${provider.total.toStringAsFixed(0)}',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: scheme.primary),
                      ),
                      if (widget.embedded)
                        IconButton(
                          onPressed: () async {
                            await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AddExpenditureScreen()));
                            await provider.fetchAndSet();
                          },
                          icon: Icon(Icons.add, color: scheme.primary),
                          tooltip: loc?.translate('add_expenditure') ?? 'Add',
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: provider.items.length,
                    itemBuilder: (ctx, i) {
                      final e = provider.items[i];
                      return LaniPanel(
                        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        padding: EdgeInsets.zero,
                        child: ListTile(
                          title: Text(e.vendor.isNotEmpty ? e.vendor : (loc?.translate('vendor') ?? 'Vendor')),
                          subtitle: Text('${SafeDateFormat.date(e.date.toLocal())} • ${e.note ?? ''}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(e.amount.toStringAsFixed(0)),
                              const SizedBox(width: 8),
                              IconButton(
                                icon: Icon(Icons.edit, size: 20, color: scheme.primary),
                                onPressed: () async {
                                  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AddExpenditureScreen()));
                                  await provider.fetchAndSet();
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete, size: 20, color: LaniOcean.danger),
                                onPressed: () async {
                                  final ok = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: Text(loc?.translate('confirm_delete') ?? 'Are you sure?'),
                                      actions: [
                                        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(loc?.no ?? 'No')),
                                        ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(loc?.yes ?? 'Yes')),
                                      ],
                                    ),
                                  );
                                  if (ok == true) {
                                    if (!context.mounted) return;
                                    if (!guardOpenPeriod(context, e.date)) return;
                                    await provider.deleteExpenditure(e.id);
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          );

    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: scheme.primary,
        foregroundColor: LaniPos.onPrimary,
        title: Text(loc?.translate('expenditures') ?? 'Expenditures'),
        actions: [
          IconButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AddExpenditureScreen())),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: body,
    );
  }
}
