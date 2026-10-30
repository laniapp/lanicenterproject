import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/core/utils/formatters.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/services/marketplace_api.dart';
import 'package:lanicenter/widgets/auth_guard.dart';

final membershipPlusProvider = FutureProvider<Map<String, dynamic>?>((ref) async {
  if (!ref.watch(authProvider).isAuthenticated) return null;
  final dio = ref.watch(apiClientProvider).dio;
  return MarketplaceApi(dio).getPlus();
});

Future<void> showSubscriptionPlans(BuildContext context, WidgetRef ref) {
  return showLaniSheet<void>(
    context: context,
    title: ref.read(stringsProvider).tr('market_plus_title'),
    expandBody: true,
    mainAxisMaxRatio: 0.92,
    builder: (ctx) => const _PlanSheet(),
  );
}

/// Profile subscription: current plan, then Plus / Pro options and features.
class SubscriptionCard extends ConsumerWidget {
  const SubscriptionCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final auth = ref.watch(authProvider);
    final plus = ref.watch(membershipPlusProvider);
    final data = plus.valueOrNull;
    final tier = _tierOf(data);
    final until = _untilOf(data);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: LaniPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  FLucideIcons.sparkles,
                  color: Theme.of(context).colorScheme.primary,
                  size: 22,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.tr('sub_section'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                ),
                _TierBadge(label: _tierLabel(s, tier)),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              until == null
                  ? s.tr('market_plus_subtitle')
                  : s.tr('market_plus_active_until', {'date': until}),
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 13,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 10),
            for (final line in _featuresFor(s, tier))
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      FLucideIcons.check,
                      size: 16,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(line, style: const TextStyle(fontSize: 13)),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            LaniPrimaryButton(
              label: s.tr('market_plus_choose_plan'),
              onPress: () async {
                LaniMotion.lightHaptic();
                if (!auth.isAuthenticated) {
                  final ok = await requireAuth(
                    context,
                    ref,
                    reason: s.tr('market_plus_title'),
                  );
                  if (!ok || !context.mounted) return;
                }
                await _openPlans(context, ref);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openPlans(BuildContext context, WidgetRef ref) async {
    ref.invalidate(membershipPlusProvider);
    if (!context.mounted) return;
    await showSubscriptionPlans(context, ref);
  }
}

class _PlanSheet extends ConsumerStatefulWidget {
  const _PlanSheet();

  @override
  ConsumerState<_PlanSheet> createState() => _PlanSheetState();
}

class _PlanSheetState extends ConsumerState<_PlanSheet> {
  String? _planId;
  String? _methodId;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final async = ref.watch(membershipPlusProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(20),
        child: Text(ApiErrors.message(e, s.valueOrNull)),
      ),
      data: (data) {
        final plans = _plansOf(data, ref.watch(localeProvider));
        final plus = plans.where((p) => !p.id.startsWith('pro')).toList();
        final pro = plans.where((p) => p.id.startsWith('pro')).toList();
        _planId ??= (pro.isNotEmpty ? pro.first.id : plus.firstOrNull?.id);
        final methods = _methodsOf(data);
        _methodId ??= methods.isEmpty ? null : methods.first.id;
        final selected = plans.cast<_Plan?>().firstWhere(
          (p) => p?.id == _planId,
          orElse: () => plans.isEmpty ? null : plans.first,
        );
        final tier = selected == null
            ? 'free'
            : (selected.id.startsWith('pro') ? 'pro' : 'plus');
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Text(
              s.tr('sub_current'),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(_tierLabel(s, _tierOf(data))),
            const SizedBox(height: 16),
            Text(
              s.tr('market_plus_benefits_title'),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            for (final line in _featuresFor(s, tier))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('• $line'),
              ),
            const SizedBox(height: 8),
            if (plus.isNotEmpty) ...[
              Text(
                s.tr('market_plus'),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              for (final plan in plus) _planTile(context, plan),
            ],
            if (pro.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                s.tr('sub_pro_name'),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              for (final plan in pro) _planTile(context, plan),
            ],
            const SizedBox(height: 8),
            Text(
              s.tr('market_plus_choose_payment'),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            if (methods.isEmpty)
              Text(
                s.tr('err_payment_unavailable'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              )
            else
              for (final method in methods) _methodTile(context, method),
            const SizedBox(height: 8),
            Text(
              s.tr('market_plus_no_refund'),
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            LaniPrimaryButton(
              label: _busy ? s.tr('saving') : s.tr('market_plus_pay'),
              onPress: _busy || selected == null || _methodId == null
                  ? null
                  : () => _buy(context, selected.id, _methodId!),
            ),
          ],
        );
      },
    );
  }

  Widget _planTile(BuildContext context, _Plan plan) {
    final selected = plan.id == _planId;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected
            ? scheme.primary.withValues(alpha: 0.12)
            : scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => setState(() => _planId = plan.id),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(
                  selected ? FLucideIcons.circleCheck : FLucideIcons.circle,
                  color: scheme.primary,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    plan.label,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  Money.formatIqd(plan.priceIqd),
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: scheme.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _methodTile(BuildContext context, _PayMethod method) {
    final selected = method.id == _methodId;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected
            ? scheme.primary.withValues(alpha: 0.12)
            : scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => setState(() => _methodId = method.id),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(
                  selected ? FLucideIcons.circleCheck : FLucideIcons.circle,
                  color: scheme.primary,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(method.label)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _buy(BuildContext context, String planId, String methodId) async {
    final s = ref.read(stringsProvider);
    final api = MarketplaceApi(ref.read(apiClientProvider).dio);
    setState(() => _busy = true);
    try {
      final data = await api.checkoutPlus(
        planId: planId,
        paymentMethod: methodId,
      );
      final purchase = data['purchase'];
      final purchaseMap = purchase is Map
          ? Map<String, dynamic>.from(purchase)
          : <String, dynamic>{};
      final rawPay = data['payment'] ?? purchaseMap['payment'];
      final pay = rawPay is Map ? Map<String, dynamic>.from(rawPay) : null;
      final id = '${purchaseMap['id'] ?? ''}'.trim();
      final url = '${pay?['payUrl'] ?? pay?['personalAppLink'] ?? ''}'.trim();
      if (url.isNotEmpty) {
        final uri = Uri.tryParse(url);
        if (uri != null) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      }
      if (id.isEmpty) {
        throw StateError('payment');
      }
      for (var i = 0; i < 40; i++) {
        await Future<void>.delayed(const Duration(seconds: 3));
        if (!mounted) return;
        final status = await api.getPlusPurchase(id);
        final state = '${status['paymentStatus'] ?? ''}'.toUpperCase();
        if (state == 'PAID') {
          ref.invalidate(membershipPlusProvider);
          if (!context.mounted) return;
          showLaniToast(context, title: s.tr('market_plus_activated'));
          Navigator.of(context).pop();
          return;
        }
        if (state == 'FAILED' || state == 'EXPIRED' || state == 'CANCELLED') {
          if (!context.mounted) return;
          showLaniErrorToast(context, s.tr('market_plus_status_failed'));
          return;
        }
      }
      if (!context.mounted) return;
      showLaniErrorToast(context, s.tr('market_plus_pay_later'));
    } catch (e) {
      if (!context.mounted) return;
      showLaniErrorToast(context, ApiErrors.message(e, s.valueOrNull));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

class _TierBadge extends StatelessWidget {
  const _TierBadge({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: scheme.primary,
          fontWeight: FontWeight.w800,
          fontSize: 12,
        ),
      ),
    );
  }
}

class _PayMethod {
  const _PayMethod({required this.id, required this.label});
  final String id;
  final String label;
}

List<_PayMethod> _methodsOf(Map<String, dynamic>? data) {
  final raw = data?['paymentMethods'];
  if (raw is! List) return const [];
  final out = <_PayMethod>[];
  for (final row in raw) {
    if (row is! Map) continue;
    final id = '${row['id'] ?? ''}'.trim().toUpperCase();
    final type = '${row['type'] ?? ''}'.trim().toLowerCase();
    if (id.isEmpty || id == 'COD' || type == 'cod') continue;
    final label = '${row['label'] ?? id}'.trim();
    out.add(_PayMethod(id: id, label: label.isEmpty ? id : label));
  }
  return out;
}

class _Plan {
  const _Plan({
    required this.id,
    required this.label,
    required this.priceIqd,
    required this.days,
  });
  final String id;
  final String label;
  final int priceIqd;
  final int days;
}

List<_Plan> _plansOf(Map<String, dynamic>? data, AppLang lang) {
  final raw = data?['plans'];
  if (raw is! List) return const [];
  final out = <_Plan>[];
  for (final row in raw) {
    if (row is! Map) continue;
    final id = '${row['id'] ?? ''}'.trim();
    if (id.isEmpty) continue;
    final days = int.tryParse('${row['days']}') ?? 30;
    final price = int.tryParse('${row['priceIqd']}') ?? 0;
    final label = switch (lang) {
      AppLang.ar => '${row['labelAr'] ?? row['labelEn'] ?? id}',
      AppLang.en || AppLang.kmr => '${row['labelEn'] ?? row['labelCkb'] ?? id}',
      _ => '${row['labelCkb'] ?? row['labelEn'] ?? id}',
    };
    out.add(_Plan(id: id, label: label, priceIqd: price, days: days));
  }
  return out;
}

String _tierOf(Map<String, dynamic>? data) {
  if (data == null || data['active'] != true) return 'free';
  final membership = data['membership'];
  final plan = membership is Map ? '${membership['plan'] ?? ''}'.toUpperCase() : '';
  if (plan == 'PRO') return 'pro';
  return 'plus';
}

String? _untilOf(Map<String, dynamic>? data) {
  if (data == null || data['active'] != true) return null;
  final membership = data['membership'];
  if (membership is! Map) return null;
  final raw = '${membership['endsAt'] ?? ''}'.trim();
  if (raw.length < 10) return null;
  return raw.substring(0, 10);
}

String _tierLabel(AsyncValue<AppStrings> s, String tier) {
  switch (tier) {
    case 'pro':
      return s.tr('sub_pro_name');
    case 'plus':
      return s.tr('market_plus');
    default:
      return s.tr('sub_free_name');
  }
}

List<String> _featuresFor(AsyncValue<AppStrings> s, String tier) {
  switch (tier) {
    case 'pro':
      return [
        s.tr('sub_feat_ai_pro'),
        s.tr('sub_feat_photo'),
        s.tr('market_plus_benefit_free_shipping'),
        s.tr('market_plus_benefit_early_deals'),
        s.tr('market_plus_benefit_priority_support'),
      ];
    case 'plus':
      return [
        s.tr('sub_feat_ai_plus'),
        s.tr('sub_feat_photo'),
        s.tr('market_plus_benefit_free_shipping'),
        s.tr('market_plus_benefit_early_deals'),
        s.tr('market_plus_benefit_priority_support'),
      ];
    default:
      return [
        s.tr('sub_feat_ai_free'),
        s.tr('sub_feat_shop'),
      ];
  }
}
