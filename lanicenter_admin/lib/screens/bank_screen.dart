import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lani_design/lani_design.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/l10n/status_labels.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lanicenter_admin/widgets/async_body.dart';

final bankProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  return ref.watch(platformApiProvider).bank();
});

class BankScreen extends ConsumerStatefulWidget {
  const BankScreen({super.key});

  @override
  ConsumerState<BankScreen> createState() => _BankScreenState();
}

class _BankScreenState extends ConsumerState<BankScreen> {
  Future<void> _adjust(BuildContext context) async {
    final s = ref.read(stringsProvider);
    final idCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    var kind = 'buyer';
    var direction = 'credit';
    var rail = 'OPS';
    final ok = await showLaniSheet<bool>(
      context: context,
      title: s.softMin('bank_adjust', 'جوڵاندنی پارە'),
      expandBody: false,
      mainAxisMaxRatio: 0.72,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            return Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, laniSheetBottomInset(ctx, breath: 8)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      LaniFilterChip(
                        label: s.softMin('bank_buyer', 'کڕیار'),
                        selected: kind == 'buyer',
                        onSelected: (_) => setLocal(() => kind = 'buyer'),
                      ),
                      LaniFilterChip(
                        label: s.softMin('bank_seller', 'فرۆشیار'),
                        selected: kind == 'seller',
                        onSelected: (_) => setLocal(() => kind = 'seller'),
                      ),
                      LaniFilterChip(
                        label: s.softMin('bank_credit', 'زیادکردن'),
                        selected: direction == 'credit',
                        onSelected: (_) => setLocal(() => direction = 'credit'),
                      ),
                      LaniFilterChip(
                        label: s.softMin('bank_debit', 'کەمکردن'),
                        selected: direction == 'debit',
                        onSelected: (_) => setLocal(() => direction = 'debit'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final id in const ['OPS', 'BANK', 'CASH', 'FIB', 'FASTPAY', 'ZAIN', 'QI', 'ASIAPAY'])
                        LaniFilterChip(
                          label: paymentMethodLabel(s, id),
                          selected: rail == id,
                          onSelected: (_) => setLocal(() => rail = id),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LaniTextField(
                    controller: idCtrl,
                    label: s.softMin('bank_account', 'ناسنامە'),
                  ),
                  const SizedBox(height: 8),
                  LaniTextField(
                    controller: amountCtrl,
                    keyboardType: TextInputType.number,
                    label: s.softMin('amount_iqd', 'بڕ IQD'),
                  ),
                  const SizedBox(height: 8),
                  LaniTextField(
                    controller: noteCtrl,
                    label: s.softMin('bank_note', 'تێبینی'),
                  ),
                  const SizedBox(height: 16),
                  LaniPrimaryButton(
                    label: s.softMin('save', 'پاشەکەوت'),
                    onPress: () => Navigator.pop(ctx, true),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    final id = idCtrl.text.trim();
    final amount = int.tryParse(amountCtrl.text.trim()) ?? 0;
    final note = noteCtrl.text.trim();
    idCtrl.dispose();
    amountCtrl.dispose();
    noteCtrl.dispose();
    if (ok != true || !context.mounted) return;
    if (id.isEmpty || amount <= 0 || note.isEmpty) {
      ApiErrors.showMessage(context, s.softMin('required', 'پێویستە'));
      return;
    }
    try {
      await ref.read(platformApiProvider).bankAdjust(
            kind: kind,
            id: id,
            direction: direction,
            amountIqd: amount,
            provider: rail,
            note: note,
          );
      ref.invalidate(bankProvider);
      if (context.mounted) {
        ApiErrors.showMessage(context, s.softMin('toast_saved', 'پاشەکەوت کرا'));
      }
    } catch (e) {
      if (context.mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final async = ref.watch(bankProvider);
    final nf = NumberFormat.decimalPattern();
    final df = DateFormat('y-MM-dd HH:mm');
    String money(dynamic raw) => '${nf.format((raw as num?)?.round() ?? 0)} IQD';
    return AdminPage(
      title: s.softMin('bank_title', 'بانکی Lani Center'),
      onRefresh: () async => ref.invalidate(bankProvider),
      actions: [
        AdminPillButton(
          filled: true,
          label: s.softMin('bank_adjust', 'جوڵاندنی پارە'),
          onPress: () => _adjust(context),
        ),
      ],
      child: AsyncBody(
        async: async,
        onRetry: () => ref.invalidate(bankProvider),
        builder: (data) {
          final buyers = (data['buyers'] as List? ?? [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .where((e) => ((e['balanceIqd'] as num?) ?? 0) != 0)
              .toList();
          final sellers = (data['sellers'] as List? ?? [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .where((e) => ((e['balanceIqd'] as num?) ?? 0) != 0)
              .toList();
          final recent = (data['recent'] as List? ?? [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          return ListView(
            padding: EdgeInsets.zero,
            children: [
              LaniTgSection(
                margin: EdgeInsets.zero,
                children: [
                  LaniTgCell(
                    title: s.softMin('bank_held_buyers', 'جزدانی کڕیاران'),
                    subtitle: money(data['buyerHeldIqd']),
                  ),
                  LaniTgCell(
                    title: s.softMin('bank_held_sellers', 'جزدانی فرۆشیاران'),
                    subtitle: money(data['sellerHeldIqd']),
                    showDivider: false,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(s.softMin('bank_buyers', 'کڕیاران'), style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              if (buyers.isEmpty)
                Text(s.softMin('empty', 'ھیچ نییە'))
              else
                LaniTgSection(
                  margin: EdgeInsets.zero,
                  children: [
                    for (var i = 0; i < buyers.length; i++)
                      LaniTgCell(
                        title: '${buyers[i]['publicId'] ?? ''} · ${buyers[i]['name'] ?? ''}',
                        subtitle: '${buyers[i]['phone'] ?? ''}',
                        trailing: Text(money(buyers[i]['balanceIqd'])),
                        showDivider: i < buyers.length - 1,
                      ),
                  ],
                ),
              const SizedBox(height: 16),
              Text(s.softMin('bank_sellers', 'فرۆشیاران'), style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              if (sellers.isEmpty)
                Text(s.softMin('empty', 'ھیچ نییە'))
              else
                LaniTgSection(
                  margin: EdgeInsets.zero,
                  children: [
                    for (var i = 0; i < sellers.length; i++)
                      LaniTgCell(
                        title: '${sellers[i]['publicId'] ?? ''} · ${sellers[i]['name'] ?? ''}',
                        trailing: Text(money(sellers[i]['balanceIqd'])),
                        showDivider: i < sellers.length - 1,
                      ),
                  ],
                ),
              const SizedBox(height: 16),
              Text(s.softMin('bank_recent', 'دوا جوڵەکان'), style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              if (recent.isEmpty)
                Text(s.softMin('empty', 'ھیچ نییە'))
              else
                LaniTgSection(
                  margin: EdgeInsets.zero,
                  children: [
                    for (var i = 0; i < recent.length; i++)
                      LaniTgCell(
                        title:
                            '${recent[i]['kind'] == 'buyer' ? s.softMin('bank_buyer', 'کڕیار') : s.softMin('bank_seller', 'فرۆشیار')} · ${recent[i]['provider'] ?? ''} · ${recent[i]['direction'] ?? ''}',
                        subtitle: () {
                          final when = DateTime.tryParse('${recent[i]['createdAt']}');
                          final note = '${recent[i]['note'] ?? ''}'.trim();
                          final stamp = when == null ? '' : df.format(when.toLocal());
                          return [stamp, note, money(recent[i]['amountIqd'])].where((e) => e.isNotEmpty).join(' · ');
                        }(),
                        showDivider: i < recent.length - 1,
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}
