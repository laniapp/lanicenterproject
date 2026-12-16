import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/features/counter/counter.dart';
import 'package:lanicenter_supplier/features/counter/money/counter_money.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/widgets/supplier_counter_motion.dart';
import 'package:lani_design/lani_design.dart';

const counterDebtCustomers = <String>['ئارام', 'شنیا', 'ھێمن'];

Future<void> showCounterPaySheet(BuildContext context, WidgetRef ref) {
  return showLaniSheet<void>(
    context: context,
    title: ref.read(stringsProvider).tr('counter_pay'),
    expandBody: false,
    mainAxisMaxRatio: 0.72,
    builder: (sheetContext) => const _PaySheet(),
  );
}

class _PaySheet extends ConsumerStatefulWidget {
  const _PaySheet();

  @override
  ConsumerState<_PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends ConsumerState<_PaySheet> {
  String _method = 'cash';
  String _customer = '';
  var _saving = false;

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final counter = ref.watch(counterProvider);
    final lang = ref.watch(localeProvider).code;
    final debtReady = _method != 'debt' || _customer.isNotEmpty;
    final canPay = !_saving && !counter.payBlocked && debtReady;
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 24),
      children: [
        SupplierAnimatedMoneyText(
          text: CounterMoney.phrase(counter.totalIqd, lang),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            LaniFilterChip(
              label: strings.tr('counter_method_cash'),
              selected: _method == 'cash',
              onSelected: (_) => setState(() => _method = 'cash'),
            ),
            LaniFilterChip(
              label: strings.tr('counter_method_card'),
              selected: _method == 'card',
              onSelected: (_) => setState(() => _method = 'card'),
            ),
            LaniFilterChip(
              label: strings.tr('counter_method_debt'),
              selected: _method == 'debt',
              onSelected: (_) => setState(() => _method = 'debt'),
            ),
          ],
        ),
        AnimatedSize(
          duration: LaniMotion.fast,
          curve: LaniMotion.easeOut,
          alignment: AlignmentDirectional.topCenter,
          child: _method == 'debt'
              ? LaniFadeRise(
                  duration: LaniMotion.fast,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 16),
                      Text(
                        strings.tr('counter_customer'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      SupplierMotionReveal(
                        visible: _customer.isEmpty,
                        child: Text(
                          strings.tr('counter_customer_needed'),
                          style: const TextStyle(
                            color: LaniOcean.danger,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final name in counterDebtCustomers)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: LaniFilterChip(
                            label: name,
                            selected: _customer == name,
                            onSelected: (_) => setState(() => _customer = name),
                          ),
                        ),
                    ],
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
        const SizedBox(height: 20),
        LaniPrimaryButton(
          label: strings.tr('counter_confirm_pay'),
          onPress: canPay
              ? () async {
                  setState(() => _saving = true);
                  await ref.read(counterProvider.notifier).finalizeSale(
                        method: _method,
                        customerName: _method == 'debt' ? _customer : '',
                      );
                  if (!context.mounted) return;
                  Navigator.of(context).pop();
                }
              : null,
        ),
      ],
    );
  }
}
