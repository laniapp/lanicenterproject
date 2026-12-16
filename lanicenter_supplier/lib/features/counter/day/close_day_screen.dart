import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/features/counter/counter.dart';
import 'package:lanicenter_supplier/features/counter/counter_role.dart';
import 'package:lanicenter_supplier/features/counter/money/counter_money.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/widgets/supplier_counter_motion.dart';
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

  @override
  void dispose() {
    _counted.dispose();
    _reason.dispose();
    super.dispose();
  }

  int _words(String value) {
    return value
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .length;
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final counter = ref.watch(counterProvider);
    final lang = ref.watch(localeProvider).code;
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        colorScheme: theme.colorScheme.copyWith(
          primary: LaniPos.primary,
          onPrimary: LaniPos.onPrimary,
        ),
      ),
      child: _body(strings, counter, lang),
    );
  }

  Widget _body(
    AsyncValue<AppStrings> strings,
    CounterState counter,
    String lang,
  ) {
    if (!counter.ready) return const _CloseSkeleton();
    if (!counterCanClose(counter.role)) {
      return LaniEmptyBody(
        message: strings.tr('counter_owner_only'),
        icon: FLucideIcons.lock,
      );
    }
    final day = counter.day;
    if (day == null) {
      return LaniEmptyBody(
        message: strings.tr('counter_day_closed'),
        icon: FLucideIcons.lock,
      );
    }
    final typed = _counted.text.trim().isNotEmpty;
    final counted = int.tryParse(_counted.text.trim()) ?? 0;
    final expected = counter.expectedCashIqd(day);
    final difference = counted - expected;
    final needsReason = typed && difference != 0;
    final canClose = typed && !counter.busy && (!needsReason || _words(_reason.text) >= 3);
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 32),
      children: [
        Text(
          strings.tr('counter_close'),
          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, height: 1.25),
        ),
        const SizedBox(height: 16),
        _line(strings.tr('counter_expected'), CounterMoney.phrase(expected, lang)),
        _line(strings.tr('counter_card_total'), CounterMoney.phrase(counter.cardTotalIqd(day), lang)),
        _line(strings.tr('counter_debt_added'), CounterMoney.phrase(counter.debtAddedIqd(day), lang)),
        const SizedBox(height: 8),
        LaniTextField(
          label: strings.tr('counter_counted'),
          controller: _counted,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (_) => setState(() {}),
        ),
        SupplierMotionReveal(
          visible: typed,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  CounterMoney.phrase(counted, lang),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '${strings.tr('counter_difference')} ${CounterMoney.phrase(difference, lang)}',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: difference == 0 ? LaniOcean.ink : LaniOcean.danger,
                  ),
                ),
              ],
            ),
          ),
        ),
        SupplierMotionReveal(
          visible: needsReason,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(top: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LaniTextField(
                  label: strings.tr('counter_reason'),
                  controller: _reason,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
                Text(
                  strings.tr('counter_reason_needed'),
                  style: const TextStyle(color: LaniOcean.ink2),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        LaniPrimaryButton(
          label: strings.tr('counter_close'),
          onPress: canClose
              ? () async {
                  final fail = await ref.read(counterProvider.notifier).closeDay(
                        countedIqd: counted,
                        reason: _reason.text,
                      );
                  if (!mounted || fail != null) return;
                  widget.onDone();
                }
              : null,
        ),
      ],
    );
  }

  Widget _line(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700))),
          Text(
            value,
            style: const TextStyle(
              fontFeatures: [FontFeature.tabularFigures()],
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _CloseSkeleton extends StatelessWidget {
  const _CloseSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 32),
      children: [
        for (final height in [28.0, 22.0, 22.0, 22.0, 48.0, 50.0])
          Container(
            height: height,
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: LaniOcean.surface,
              borderRadius: BorderRadius.circular(height > 40 ? 999 : 12),
              boxShadow: LaniSurfaces.elevationSoft,
            ),
          ),
      ],
    );
  }
}
