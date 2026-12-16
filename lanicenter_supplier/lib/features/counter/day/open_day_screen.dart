import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/features/counter/counter.dart';
import 'package:lanicenter_supplier/features/counter/counter_role.dart';
import 'package:lanicenter_supplier/features/counter/money/counter_money.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/widgets/supplier_counter_motion.dart';
import 'package:lani_design/lani_design.dart';

class OpenDayScreen extends ConsumerStatefulWidget {
  const OpenDayScreen({super.key});

  @override
  ConsumerState<OpenDayScreen> createState() => _OpenDayScreenState();
}

class _OpenDayScreenState extends ConsumerState<OpenDayScreen> {
  final _cash = TextEditingController();
  final _person = TextEditingController();
  final _note = TextEditingController();
  var _error = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final name = (ref.read(authProvider).user?.name ?? '').trim();
      if (name.isNotEmpty && _person.text.isEmpty) {
        setState(() => _person.text = name);
      }
    });
  }

  @override
  void dispose() {
    _cash.dispose();
    _person.dispose();
    _note.dispose();
    super.dispose();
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
    if (!counter.ready) return const _OpenSkeleton();
    if (!counterCanSell(counter.role)) {
      return LaniEmptyBody(
        message: strings.tr('counter_not_role'),
        icon: FLucideIcons.lock,
      );
    }
    if (_error == 'save') {
      return LaniErrorBody(
        message: strings.tr('counter_load_failed'),
        retryLabel: strings.tr('retry'),
        onRetry: () => setState(() => _error = ''),
      );
    }
    final cash = int.tryParse(_cash.text.trim()) ?? 0;
    final person = _person.text.trim();
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 32),
      children: [
        Text(
          strings.tr('counter_open'),
          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, height: 1.25),
        ),
        const SizedBox(height: 8),
        Text(
          strings.tr('counter_open_body'),
          style: const TextStyle(color: LaniOcean.ink2, fontSize: 15, height: 1.45),
        ),
        const SizedBox(height: 20),
        LaniTextField(
          label: strings.tr('counter_cash'),
          controller: _cash,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (_) => setState(() => _error = ''),
        ),
        SupplierMotionReveal(
          visible: _cash.text.trim().isNotEmpty,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(top: 8),
            child: Text(
              CounterMoney.phrase(cash, lang),
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        LaniTextField(
          label: strings.tr('counter_person'),
          controller: _person,
          onChanged: (_) => setState(() => _error = ''),
        ),
        const SizedBox(height: 12),
        LaniTextField(
          label: strings.tr('counter_note'),
          controller: _note,
        ),
        SupplierMotionReveal(
          visible: _error == 'name',
          child: Padding(
            padding: const EdgeInsetsDirectional.only(top: 12),
            child: Text(
              strings.tr('counter_person_needed'),
              style: const TextStyle(color: LaniOcean.danger, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        const SizedBox(height: 20),
        LaniPrimaryButton(
          label: strings.tr('counter_open'),
          onPress: counter.busy
              ? null
              : () async {
                  if (person.isEmpty) {
                    setState(() => _error = 'name');
                    return;
                  }
                  try {
                    await ref.read(counterProvider.notifier).openDay(
                          cashIqd: cash,
                          person: person,
                          note: _note.text,
                        );
                  } catch (_) {
                    if (!mounted) return;
                    setState(() => _error = 'save');
                  }
                },
        ),
      ],
    );
  }
}

class _OpenSkeleton extends StatelessWidget {
  const _OpenSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 32),
      children: [
        for (final height in [28.0, 48.0, 48.0, 48.0, 50.0])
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
