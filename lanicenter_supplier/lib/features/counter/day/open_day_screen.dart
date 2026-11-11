import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/features/counter/counter.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lani_design/lani_design.dart';

class OpenDayScreen extends ConsumerStatefulWidget {
  const OpenDayScreen({super.key});

  @override
  ConsumerState<OpenDayScreen> createState() => _OpenDayScreenState();
}

class _OpenDayScreenState extends ConsumerState<OpenDayScreen> {
  final _cash = TextEditingController();
  final _person = TextEditingController();
  var _seeded = false;

  @override
  void dispose() {
    _cash.dispose();
    _person.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final counter = ref.watch(counterProvider);
    if (!_seeded) {
      _seeded = true;
      final name = ref.read(authName);
      if (name.isNotEmpty) _person.text = name;
    }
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
          style: TextStyle(color: LaniOcean.ink2, fontSize: 15, height: 1.45),
        ),
        const SizedBox(height: 20),
        LaniTextField(
          label: strings.tr('counter_cash'),
          controller: _cash,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        ),
        const SizedBox(height: 12),
        LaniTextField(
          label: strings.tr('counter_person'),
          controller: _person,
        ),
        const SizedBox(height: 20),
        LaniPrimaryButton(
          label: strings.tr('counter_open'),
          onPress: counter.busy
              ? null
              : () {
                  final cash = int.tryParse(_cash.text.trim()) ?? 0;
                  final person = _person.text.trim();
                  if (person.isEmpty) return;
                  ref.read(counterProvider.notifier).openDay(
                        cashIqd: cash,
                        person: person,
                      );
                },
        ),
      ],
    );
  }
}

final authName = Provider<String>((ref) {
  return (ref.watch(authProvider).user?.name ?? '').trim();
});
