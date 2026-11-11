import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/features/counter/counter.dart';
import 'package:lanicenter_supplier/features/counter/money/counter_money.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lani_design/lani_design.dart';

class CloseDayScreen extends ConsumerStatefulWidget {
  const CloseDayScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  ConsumerState<CloseDayScreen> createState() => _CloseDayScreenState();
}

class _CloseDayScreenState extends ConsumerState<CloseDayScreen> {
  final _counted = TextEditingController();
  final _reason = TextEditingController();
  String _error = '';

  @override
  void dispose() {
    _counted.dispose();
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final counter = ref.watch(counterProvider);
    final day = counter.day;
    final lang = ref.watch(localeProvider).code;
    if (day == null) return const SizedBox.shrink();
    final expected = counter.expectedCashIqd(day);
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 32),
      children: [
        Text(
          strings.tr('counter_close'),
          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, height: 1.25),
        ),
        const SizedBox(height: 12),
        Text(
          strings.tr('counter_expected'),
          style: TextStyle(color: LaniOcean.ink2, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          CounterMoney.phrase(expected, lang),
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 16),
        LaniTextField(
          label: strings.tr('counter_counted'),
          controller: _counted,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        ),
        const SizedBox(height: 12),
        LaniTextField(
          label: strings.tr('counter_reason'),
          controller: _reason,
        ),
        if (_error.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(_error, style: TextStyle(color: LaniOcean.danger, fontWeight: FontWeight.w700)),
        ],
        const SizedBox(height: 20),
        LaniPrimaryButton(
          label: strings.tr('counter_close'),
          onPress: counter.busy
              ? null
              : () async {
                  final counted = int.tryParse(_counted.text.trim()) ?? 0;
                  final fail = await ref.read(counterProvider.notifier).closeDay(
                        countedIqd: counted,
                        reason: _reason.text,
                      );
                  if (!context.mounted) return;
                  if (fail == 'reason') {
                    setState(() => _error = strings.tr('counter_reason_needed'));
                    return;
                  }
                  widget.onDone();
                },
        ),
      ],
    );
  }
}
