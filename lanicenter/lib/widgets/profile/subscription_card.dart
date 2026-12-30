import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/core/utils/formatters.dart';
import 'package:lanicenter/core/utils/order_labels.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/services/marketplace_api.dart';
import 'package:lanicenter/widgets/auth_guard.dart';
import 'package:lanicenter/widgets/payment_pending_sheet.dart';
import 'package:lanicenter/widgets/payment_provider_logo.dart';
import 'package:lanicenter/widgets/lani_buyer_panel.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';

final membershipPlusProvider = FutureProvider<Map<String, dynamic>?>((ref) async {
  if (!ref.watch(authProvider).isAuthenticated) return null;
  final dio = ref.watch(apiClientProvider).dio;
  return MarketplaceApi(dio).getPlus();
});

Future<void> showSubscriptionPlans(BuildContext context, WidgetRef ref) async {
  // Open immediately. The sheet paints its own loading state. Waiting on
  // getPlus() made the button feel dead until the request finished.
  final cached = ref.read(membershipPlusProvider).valueOrNull;
  final active = cached != null && cached['active'] == true;
  final s = ref.read(stringsProvider);
  if (!context.mounted) return;
  await showLaniSheet<void>(
    context: context,
    title: active
        ? s.tr('market_plus_active')
        : s.tr('market_plus_title'),
    expandBody: true,
    mainAxisMaxRatio: 0.92,
    builder: (ctx) => const _PlusGate(),
  );
}

class _PlusGate extends ConsumerWidget {
  const _PlusGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(membershipPlusProvider).valueOrNull;
    if (data != null && data['active'] == true) {
      return const _ActivePlusSheet();
    }
    return const _PlanSheet();
  }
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
      child: LaniBuyerPanel(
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
              icon: FLucideIcons.sparkles,
              label: tier == 'free'
                  ? s.tr('market_plus_choose_plan')
                  : s.tr('market_plus_active'),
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
                if (!context.mounted) return;
                await showSubscriptionPlans(context, ref);
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Active members see status only — never a payment reset.
class _ActivePlusSheet extends ConsumerWidget {
  const _ActivePlusSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final data = ref.watch(membershipPlusProvider).valueOrNull;
    final until = _untilOf(data);
    final tier = _tierOf(data);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Text(
          s.tr('market_plus_active_until', {
            'date': until ?? '—',
          }),
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        const SizedBox(height: 8),
        Text(
          s.tr('market_plus_subtitle'),
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          s.tr('market_plus_benefits_title'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        for (final line in _featuresFor(s, tier))
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  FLucideIcons.check,
                  size: 16,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(line)),
              ],
            ),
          ),
        const SizedBox(height: 16),
        LaniOutlineButton(
          label: s.tr('market_plus_choose_plan'),
          onPress: () async {
            LaniMotion.lightHaptic();
            Navigator.of(context).pop();
            await Future<void>.delayed(Duration.zero);
            if (!context.mounted) return;
            await showLaniSheet<void>(
              context: context,
              title: s.tr('market_plus_title'),
              expandBody: true,
              mainAxisMaxRatio: 0.92,
              builder: (_) => const _PlanSheet(),
            );
          },
        ),
      ],
    );
  }
}

/// Plans only — selecting a plan opens the shared checkout payment plugin.
class _PlanSheet extends ConsumerStatefulWidget {
  const _PlanSheet();

  @override
  ConsumerState<_PlanSheet> createState() => _PlanSheetState();
}

class _PlanSheetState extends ConsumerState<_PlanSheet> {
  String? _planId;
  bool _yearly = false;

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final async = ref.watch(membershipPlusProvider);
    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ShimmerBox(height: 22, width: 140, radius: 10),
            SizedBox(height: 16),
            ShimmerBox(height: 72, radius: 14),
            SizedBox(height: 12),
            ShimmerBox(height: 72, radius: 14),
          ],
        ),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(20),
        child: Text(ApiErrors.message(e, s.valueOrNull)),
      ),
      data: (data) {
        final plans = _plansOf(data, ref.watch(localeProvider));
        final shown = plans
            .where((p) => _yearly ? p.days >= 300 : p.days <= 40)
            .toList();
        final visible = shown.isNotEmpty ? shown : plans;
        _planId ??= _planInPeriod(plans, 'home', yearly: false);
        final selected = plans.cast<_Plan?>().firstWhere(
          (p) => p?.id == _planId,
          orElse: () => visible.isEmpty ? null : visible.first,
        );
        final scheme = Theme.of(context).colorScheme;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    s.tr('sub_current'),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    child: Text(
                      _tierLabel(s, _tierOf(data)),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              s.tr('market_plus_benefits_title'),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            for (final line in _featuresFor(s, _familyOf(selected?.id)))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      FLucideIcons.check,
                      size: 16,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        line,
                        style: const TextStyle(height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                LaniFilterChip(
                  label: s.tr('plan_monthly'),
                  selected: !_yearly,
                  onSelected: (_) => _pickPeriod(plans, yearly: false),
                ),
                const SizedBox(width: 8),
                LaniFilterChip(
                  label: s.tr('plan_yearly'),
                  selected: _yearly,
                  onSelected: (_) => _pickPeriod(plans, yearly: true),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (final plan in visible) _planTile(context, s, plan),
            const SizedBox(height: 8),
            Text(
              s.tr('market_plus_no_refund'),
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            LaniSpringButton(
              label: s.tr('continue'),
              icon: FLucideIcons.wallet,
              onPress: selected == null
                  ? null
                  : () => _openPaymentPlugin(context, selected),
            ),
          ],
        );
      },
    );
  }

  void _pickPeriod(List<_Plan> plans, {required bool yearly}) {
    LaniMotion.lightHaptic();
    setState(() {
      _yearly = yearly;
      _planId = _planInPeriod(plans, _familyOf(_planId), yearly: yearly);
    });
  }

  Widget _planTile(BuildContext context, AsyncValue<AppStrings> s, _Plan plan) {
    final selected = plan.id == _planId;
    final scheme = Theme.of(context).colorScheme;
    final days = latinDigits('${plan.days}');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: LaniTapScale(
        onTap: () {
          LaniMotion.lightHaptic();
          setState(() => _planId = plan.id);
        },
        child: AnimatedContainer(
          duration: LaniMotion.fast,
          curve: LaniMotion.easeOut,
          padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 14, 12),
          decoration: LaniSurfaces.card(
            selected: selected,
            color: selected ? null : scheme.surfaceContainerLowest,
          ),
          child: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: selected ? 0.16 : 0.08),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: SizedBox(
                  width: 52,
                  height: 52,
                  child: Center(
                    child: Text(
                      days,
                      style: TextStyle(
                        fontFeatures: const [FontFeature.tabularFigures()],
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                        height: 1,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _planTitle(s, plan),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        height: 1.2,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      Money.formatIqd(plan.priceIqd),
                      style: TextStyle(
                        fontFeatures: const [FontFeature.tabularFigures()],
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                Icon(
                  FLucideIcons.circleCheck,
                  color: scheme.primary,
                  size: 22,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openPaymentPlugin(BuildContext context, _Plan plan) async {
    LaniMotion.lightHaptic();
    final data = ref.read(membershipPlusProvider).valueOrNull;
    final methods = _methodsOf(data);
    if (!context.mounted) return;
    // Close plan sheet, then open the shared payment plugin.
    Navigator.of(context).pop();
    await Future<void>.delayed(Duration.zero);
    if (!context.mounted) return;
    await showLaniSheet<void>(
      context: context,
      title: ref.read(stringsProvider).tr('market_plus_choose_payment'),
      expandBody: true,
      mainAxisMaxRatio: 0.92,
      builder: (_) => _PlusPaymentPlugin(
        plan: plan,
        methods: methods,
      ),
    );
    ref.invalidate(membershipPlusProvider);
  }
}

/// Same wallet UI pattern as item checkout — method pick → PaymentPendingSheet.
class _PlusPaymentPlugin extends ConsumerStatefulWidget {
  const _PlusPaymentPlugin({
    required this.plan,
    required this.methods,
  });

  final _Plan plan;
  final List<_PayMethod> methods;

  @override
  ConsumerState<_PlusPaymentPlugin> createState() => _PlusPaymentPluginState();
}

class _PlusPaymentPluginState extends ConsumerState<_PlusPaymentPlugin> {
  String? _methodId;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _methodId = widget.methods.isEmpty ? null : widget.methods.first.id;
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final plan = widget.plan;
    final methods = widget.methods;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Text(
          plan.label,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        const SizedBox(height: 6),
        Text(
          Money.formatIqd(plan.priceIqd),
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w900,
            color: Theme.of(context).colorScheme.primary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          s.tr('payment_method'),
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        const SizedBox(height: 8),
        Text(
          s.tr('checkout_pick_payment_hint'),
          style: TextStyle(
            fontSize: 13,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 16),
        if (methods.isEmpty)
          Text(
            s.tr('err_payment_unavailable'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          )
        else
          for (final method in methods) ...[
            LaniChoiceCard(
              title: OrderLabels.paymentProvider(s.valueOrNull, method.id),
              subtitle: s.tr('payment_wallet_desc'),
              selected: _methodId == method.id,
              onTap: () {
                LaniMotion.lightHaptic();
                setState(() => _methodId = method.id);
              },
              leading: Icon(
                _methodId == method.id
                    ? FLucideIcons.circleDot
                    : FLucideIcons.circle,
                color: _methodId == method.id
                    ? LaniColors.primary
                    : LaniColors.textMuted,
                size: 24,
              ),
              trailing: PaymentProviderLogo(
                providerId: method.id,
                size: 56,
              ),
            ),
            const SizedBox(height: 12),
          ],
        const SizedBox(height: 8),
        Text(
          s.tr('market_plus_no_refund'),
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        LaniSpringButton(
          label: _busy ? s.tr('saving') : s.tr('market_plus_pay'),
          icon: FLucideIcons.wallet,
          onPress: _busy || _methodId == null
              ? null
              : () => _pay(context, _methodId!),
        ),
      ],
    );
  }

  Future<void> _pay(BuildContext context, String methodId) async {
    final s = ref.read(stringsProvider);
    final api = MarketplaceApi(ref.read(apiClientProvider).dio);
    setState(() => _busy = true);
    try {
      // Server buyPlus cancels unfinished PENDING rows only — never an active
      // membership. Do not call reset on sheet open.
      final data = await api.checkoutPlus(
        planId: widget.plan.id,
        paymentMethod: methodId,
      );
      final purchase = data['purchase'];
      final purchaseMap = purchase is Map
          ? Map<String, dynamic>.from(purchase)
          : <String, dynamic>{};
      final rawPay = data['payment'] ?? purchaseMap['payment'];
      final pay = rawPay is Map ? Map<String, dynamic>.from(rawPay) : null;
      final id = '${purchaseMap['id'] ?? ''}'.trim();
      if (id.isEmpty || pay == null) {
        throw StateError('payment');
      }
      if (!context.mounted) return;
      final outcome = await PaymentPendingSheet.show(
        context,
        orderId: id,
        total: widget.plan.priceIqd.toDouble(),
        payment: pay,
        shippingIqd: 0,
        subtotalIqd: widget.plan.priceIqd.toDouble(),
        fetchStatus: (paymentId) => api.getPlusPurchase(paymentId),
        // Do not call a “reset” that can start another checkout. The next
        // checkoutPlus cancels leftover PENDING rows server-side; membership stays.
        cancelUnpaid: (paymentId, {String? reason}) async {},
      );
      if (!mounted || !context.mounted) return;
      if (outcome == 'PAID') {
        ref.invalidate(membershipPlusProvider);
        showLaniToast(context, title: s.tr('market_plus_activated'));
        Navigator.of(context).pop();
        return;
      }
      if (outcome == 'FAILED' ||
          outcome == 'EXPIRED' ||
          outcome == 'CANCELLED') {
        showLaniErrorToast(context, s.tr('market_plus_status_failed'));
        return;
      }
      // Rechoose / dismiss — stay on method sheet; next Pay replaces PENDING.
      if (outcome == 'CANCEL_RECHOOSE' || outcome == null) {
        if (!mounted || !context.mounted) return;
        showLaniToast(context, title: s.tr('payment_rechoose_hint'));
      }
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
  const _PayMethod({required this.id});
  final String id;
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
    out.add(_PayMethod(id: id));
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
    out.add(
      _Plan(
        id: id,
        label: latinDigits(label),
        priceIqd: price,
        days: days,
      ),
    );
  }
  return out;
}

String _tierOf(Map<String, dynamic>? data) {
  if (data == null || data['active'] != true) return 'free';
  final membership = data['membership'];
  final plan =
      membership is Map ? '${membership['plan'] ?? ''}'.toUpperCase() : '';
  if (plan == 'PRO') return 'pro';
  if (plan == 'SHOP') return 'shop';
  return 'plus';
}

String? _untilOf(Map<String, dynamic>? data) {
  if (data == null || data['active'] != true) return null;
  final membership = data['membership'];
  if (membership is! Map) return null;
  final raw = '${membership['endsAt'] ?? ''}'.trim();
  if (raw.length < 10) return null;
  return latinDigits(raw.substring(0, 10));
}

String _familyOf(String? id) {
  final raw = (id ?? '').trim();
  final cut = raw.indexOf('_');
  final family = (cut < 0 ? raw : raw.substring(0, cut)).toLowerCase();
  if (family == 'care' || family == 'pro') return 'care';
  if (family == 'shop') return 'shop';
  if (family == 'home' || family == 'plus') return 'home';
  return 'home';
}

String? _planInPeriod(List<_Plan> plans, String family, {required bool yearly}) {
  final pool = plans.where((p) => yearly ? p.days >= 300 : p.days <= 40);
  final same = pool.where((p) => _familyOf(p.id) == family);
  final pick = same.isNotEmpty
      ? same.first
      : (pool.isNotEmpty ? pool.first : (plans.isEmpty ? null : plans.first));
  return pick?.id;
}

String _named(AsyncValue<AppStrings> s, String key, String fallback) {
  final value = s.tr(key);
  return value == key ? fallback : value;
}

String _planTitle(AsyncValue<AppStrings> s, _Plan plan) {
  switch (_familyOf(plan.id)) {
    case 'shop':
      return _named(s, 'plan_name_shop', plan.label);
    case 'care':
      return _named(s, 'plan_name_care', plan.label);
    case 'home':
      return _named(s, 'plan_name_home', plan.label);
    default:
      return plan.label;
  }
}

String _tierLabel(AsyncValue<AppStrings> s, String tier) {
  switch (tier) {
    case 'pro':
    case 'care':
      return _named(s, 'plan_name_care', s.tr('sub_pro_name'));
    case 'shop':
      return _named(s, 'plan_name_shop', s.tr('market_plus'));
    case 'plus':
    case 'home':
      return _named(s, 'plan_name_home', s.tr('market_plus'));
    default:
      return s.tr('sub_free_name');
  }
}

List<String> _featuresFor(AsyncValue<AppStrings> s, String tier) {
  switch (tier) {
    case 'care':
    case 'pro':
      return [
        s.tr('sub_feat_ai_pro'),
        s.tr('sub_feat_photo'),
        s.tr('market_plus_benefit_free_shipping'),
        s.tr('market_plus_benefit_early_deals'),
        s.tr('market_plus_benefit_priority_support'),
      ];
    case 'home':
    case 'plus':
      return [
        s.tr('sub_feat_ai_plus'),
        s.tr('sub_feat_photo'),
        s.tr('market_plus_benefit_free_shipping'),
        s.tr('market_plus_benefit_early_deals'),
      ];
    case 'shop':
      return [
        s.tr('market_plus_benefit_free_shipping'),
        s.tr('market_plus_benefit_early_deals'),
        s.tr('sub_feat_shop'),
      ];
    default:
      return [
        s.tr('sub_feat_ai_free'),
        s.tr('sub_feat_shop'),
      ];
  }
}
