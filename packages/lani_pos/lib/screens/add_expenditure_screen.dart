import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../models/expenditure.dart';
import '../providers/accountant_close_provider.dart';
import '../providers/expenditure_provider.dart';
import '../helpers/app_localizations.dart';
import '../helpers/safe_date_format.dart';

class AddExpenditureScreen extends StatefulWidget {
  const AddExpenditureScreen({super.key});

  @override
  State<AddExpenditureScreen> createState() => _AddExpenditureScreenState();
}

class _AddExpenditureScreenState extends State<AddExpenditureScreen> {
  final _form = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _vendorCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _amountCtrl.dispose();
    _vendorCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final id = const Uuid().v4();
    final exp = Expenditure(
      id: id,
      date: _date,
      amount: double.tryParse(_amountCtrl.text) ?? 0.0,
      vendor: _vendorCtrl.text,
      note: _noteCtrl.text.isEmpty ? null : _noteCtrl.text,
    );
    if (!guardOpenPeriod(context, _date)) return;
    await Provider.of<ExpenditureProvider>(context, listen: false).addExpenditure(exp);
  if (!mounted) return;
  Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(loc?.translate('add_expenditure') ?? 'Add Expenditure')),
      body: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Form(
          key: _form,
          child: Column(
            children: [
              TextFormField(
                controller: _amountCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: loc?.translate('amount') ?? 'Amount'),
                validator: (v) => (v == null || v.isEmpty) ? (loc?.translate('required') ?? 'Required') : null,
              ),
              const SizedBox(height: 8),
              // Date picker
              Row(
                children: [
                  Expanded(child: Text('${loc?.translate('date') ?? 'Date'}: ${SafeDateFormat.date(_date.toLocal())}')),
                  TextButton(onPressed: () async {
                    final picked = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2000), lastDate: DateTime.now().add(const Duration(days: 365)));
                    if (picked != null) setState(() { _date = picked; });
                  }, child: Text(loc?.translate('change') ?? 'Change'))
                ],
              ),
              TextFormField(controller: _vendorCtrl, decoration: InputDecoration(labelText: loc?.translate('vendor') ?? 'Vendor')),
              TextFormField(controller: _noteCtrl, decoration: InputDecoration(labelText: loc?.translate('note') ?? 'Note')),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: _save, child: Text(loc?.translate('save') ?? 'Save')),
            ],
          ),
        ),
      ),
    );
  }
}
