import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/core/utils/formatters.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/services/marketplace_api.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';
import 'package:url_launcher/url_launcher.dart';

final buyerWalletProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final dio = ref.watch(apiClientProvider).dio;
  return MarketplaceApi(dio).wallet();
});

class WalletScreen extends ConsumerWidget {
  const WalletScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final async = ref.watch(buyerWalletProvider);
    final df = DateFormat('y-MM-dd HH:mm');
    return Scaffold(
      backgroundColor: LaniColors.canvasOf(context),
      appBar: LaniCompactBar.of(
        context,
        title: s.tr('wallet_title'),
        onBack: () => context.pop(),
      ),
      body: async.when(
        loading: () => const PageSkeleton(),
        error: (e, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(ApiErrors.message(e, s.valueOrNull)),
              const SizedBox(height: 12),
              LaniPrimaryButton(
                label: s.tr('retry'),
                onPress: () => ref.invalidate(buyerWalletProvider),
              ),
            ],
          ),
        ),
        data: (data) {
          final balance = (data['balanceIqd'] as num?)?.round() ?? 0;
          final entries = (data['entries'] as List? ?? [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              Text(
                s.tr('wallet_balance'),
                style: TextStyle(color: LaniColors.textMuted, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                Money.formatIqd(balance),
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 16),
              LaniPrimaryButton(
                label: s.tr('wallet_topup'),
                onPress: () => _openTopup(context, ref),
              ),
              const SizedBox(height: 20),
              Text(
                s.tr('wallet_history'),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              if (entries.isEmpty)
                Text(s.tr('wallet_empty'))
              else
                LaniTgSection(
                  margin: EdgeInsets.zero,
                  children: [
                    for (var i = 0; i < entries.length; i++)
                      LaniTgCell(
                        title: '${entries[i]['provider'] ?? ''} · ${entries[i]['direction'] == 'credit' ? '+' : '−'}${Money.formatIqd((entries[i]['amountIqd'] as num?)?.round() ?? 0)}',
                        subtitle: () {
                          final when = DateTime.tryParse('${entries[i]['createdAt']}');
                          final note = '${entries[i]['note'] ?? ''}'.trim();
                          final stamp = when == null ? '' : df.format(when.toLocal());
                          return [stamp, note].where((e) => e.isNotEmpty).join(' · ');
                        }(),
                        showDivider: i < entries.length - 1,
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openTopup(BuildContext context, WidgetRef ref) async {
    final s = ref.read(stringsProvider);
    final amount = TextEditingController();
    var method = 'FIB';
    final ok = await showLaniSheet<bool>(
      context: context,
      title: s.tr('wallet_topup'),
      expandBody: false,
      mainAxisMaxRatio: 0.55,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            return Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, laniSheetBottomInset(ctx, breath: 8)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LaniTextField(
                    controller: amount,
                    keyboardType: TextInputType.number,
                    label: s.tr('wallet_amount'),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final id in const ['FIB', 'FASTPAY', 'ZAIN', 'QI', 'ASIAPAY'])
                        LaniFilterChip(
                          label: id,
                          selected: method == id,
                          onSelected: (_) => setLocal(() => method = id),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  LaniPrimaryButton(
                    label: s.tr('wallet_topup'),
                    onPress: () => Navigator.pop(ctx, true),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    final iqd = int.tryParse(amount.text.trim()) ?? 0;
    amount.dispose();
    if (ok != true || !context.mounted) return;
    if (iqd < 1000) {
      showLaniErrorToast(context, s.tr('wallet_amount'));
      return;
    }
    try {
      final api = MarketplaceApi(ref.read(apiClientProvider).dio);
      final started = await api.walletTopup(amountIqd: iqd, paymentMethod: method);
      final topup = Map<String, dynamic>.from(started['topup'] as Map? ?? {});
      final payment = Map<String, dynamic>.from(topup['payment'] as Map? ?? {});
      final url = '${payment['payUrl'] ?? payment['personalAppLink'] ?? ''}'.trim();
      if (url.isNotEmpty) {
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      }
      final id = '${topup['id'] ?? ''}';
      if (id.isEmpty || !context.mounted) return;
      showLaniToast(context, title: s.tr('wallet_pending'));
      for (var i = 0; i < 12; i++) {
        await Future<void>.delayed(const Duration(seconds: 2));
        if (!context.mounted) return;
        final status = await api.walletTopupStatus(id);
        final row = Map<String, dynamic>.from(status['topup'] as Map? ?? {});
        if ('${row['paymentStatus']}' == 'PAID') {
          ref.invalidate(buyerWalletProvider);
          if (context.mounted) showLaniToast(context, title: s.tr('wallet_paid'));
          return;
        }
        if ('${row['paymentStatus']}' == 'FAILED' || '${row['paymentStatus']}' == 'EXPIRED') {
          if (context.mounted) showLaniErrorToast(context, s.tr('payment_failed'));
          return;
        }
      }
    } catch (e) {
      if (context.mounted) showLaniErrorToast(context, ApiErrors.message(e, s.valueOrNull));
    }
  }
}
