import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';
import 'package:provider/provider.dart';
import '../providers/bank_provider.dart';
import '../helpers/app_localizations.dart';
import '../widgets/row_skeleton.dart';
import '../helpers/safe_date_format.dart';

class BankScreen extends StatefulWidget {
  static const routeName = '/bank';
  final bool embedded;
  const BankScreen({super.key, this.embedded = false});

  @override
  State<BankScreen> createState() => _BankScreenState();
}

class _BankScreenState extends State<BankScreen> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final prov = Provider.of<BankProvider>(context, listen: false);
      await prov.init();
      if (!mounted) return;
      setState(() => _loading = false);
    });
  }

  Future<void> _showAddAccount() async {
    final nameCtrl = TextEditingController();
  final ok = await showDialog<bool>(context: context, builder: (ctx) {
    final loc = AppLocalizations.of(ctx);
    return AlertDialog(
      title: Text(loc?.translate('add_account') ?? 'Add account'),
      content: TextField(controller: nameCtrl, decoration: InputDecoration(labelText: loc?.translate('account_name') ?? 'Account name')),
      actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(loc?.translate('cancel') ?? 'Cancel')), ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(loc?.translate('save') ?? 'Save'))],
    );
  });
  if (!mounted) return;
  if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      await Provider.of<BankProvider>(context, listen: false).addAccount(nameCtrl.text.trim());
    }
  }

  Future<void> _record(String type, String accountId) async {
    final amtCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (ctx) {
      final loc = AppLocalizations.of(ctx);
      return AlertDialog(
        title: Text(type == 'receive'
            ? (loc?.translate('received_from_owner') ?? 'Received from owner')
            : type == 'deposit'
                ? (loc?.translate('till_deposit') ?? 'Deposit till cash to bank')
                : (loc?.translate('sent_to_owner') ?? 'Sent to owner')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: amtCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: loc?.translate('amount') ?? 'Amount')),
          TextField(controller: noteCtrl, decoration: InputDecoration(labelText: loc?.translate('note') ?? 'Note')),
        ]),
        actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(loc?.translate('cancel') ?? 'Cancel')), ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(loc?.translate('save') ?? 'Save'))],
      );
    });
    if (!mounted) return;
    if (ok == true) {
      final amt = double.tryParse(amtCtrl.text) ?? 0.0;
      if (amt > 0) {
        await Provider.of<BankProvider>(context, listen: false).recordTransaction(accountId, amt, type, note: noteCtrl.text.isEmpty ? null : noteCtrl.text);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final prov = Provider.of<BankProvider>(context);
    final scheme = Theme.of(context).colorScheme;
    final body = _loading
        ? const PosRowSkeleton()
        : LaniFadeRise(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Text(
                        '${loc?.translate('bank_balance') ?? 'Bank balance'}: ${prov.totalBalance.toStringAsFixed(0)}',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                          color: scheme.primary,
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: _showAddAccount,
                        icon: const Icon(Icons.add),
                        label: Text(loc?.translate('add_account') ?? 'Add'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: prov.accounts.length,
                    itemBuilder: (ctx, i) {
                      final a = prov.accounts[i];
                      return LaniPanel(
                        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        padding: EdgeInsets.zero,
                        child: ListTile(
                          title: Text(a.name),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${loc?.translate('account_balance') ?? 'Balance'}: ${a.balance.toStringAsFixed(0)}'),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 4,
                                children: [
                                  TextButton(
                                    onPressed: () => _record('receive', a.id),
                                    child: Text(loc?.translate('received_from_owner') ?? 'Receive'),
                                  ),
                                  TextButton(
                                    onPressed: () => _record('deposit', a.id),
                                    child: Text(loc?.translate('till_deposit') ?? 'Deposit till cash'),
                                  ),
                                  TextButton(
                                    onPressed: () => _record('send', a.id),
                                    child: Text(
                                      loc?.translate('sent_to_owner') ?? 'Send',
                                      style: const TextStyle(color: LaniOcean.danger),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          isThreeLine: true,
                        ),
                      );
                    },
                  ),
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: Text(
                    loc?.translate('recent_transactions') ?? 'Recent transactions',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: prov.transactions.length,
                    itemBuilder: (ctx, i) {
                      final t = prov.transactions[i];
                      final acc = prov.accounts.firstWhere(
                        (a) => a.id == t.accountId,
                        orElse: () => BankAccount(id: '', name: 'Unknown', balance: 0),
                      );
                      return ListTile(
                        title: Text(
                          '${t.type == 'receive' ? (loc?.translate('received_from_owner') ?? 'Received') : t.type == 'deposit' ? (loc?.translate('till_deposit') ?? 'Till deposit') : (loc?.translate('sent_to_owner') ?? 'Sent')} • ${acc.name}',
                        ),
                        subtitle: Text('${SafeDateFormat.date(t.date.toLocal())} • ${t.note ?? ''}'),
                        trailing: Text(
                          t.amount.toStringAsFixed(0),
                          style: TextStyle(
                            color: (t.type == 'receive' || t.type == 'deposit') ? LaniOcean.success : LaniOcean.danger,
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
        title: Text(loc?.translate('bank_balance') ?? 'Bank'),
      ),
      body: body,
    );
  }
}
