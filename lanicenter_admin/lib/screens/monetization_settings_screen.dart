import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/l10n/status_labels.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lanicenter_admin/widgets/async_body.dart';

final monetizationSettingsProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) {
  return ref.watch(platformApiProvider).getMonetizationSettings();
});

final activePromotionsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  return ref
      .watch(platformApiProvider)
      .listMonetizationPromotions(activeOnly: true);
});

/// Recent Market Plus purchases (paid + pending + failed) for the admin panel.
final marketPlusMembershipsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  return ref.watch(platformApiProvider).listMonetizationMemberships();
});

class MonetizationSettingsScreen extends ConsumerStatefulWidget {
  const MonetizationSettingsScreen({super.key});

  @override
  ConsumerState<MonetizationSettingsScreen> createState() =>
      _MonetizationSettingsScreenState();
}

class _MonetizationSettingsScreenState
    extends ConsumerState<MonetizationSettingsScreen> {
  final _ctrls = <String, TextEditingController>{};
  bool _hydrated = false;
  bool _saving = false;
  bool _bnplEnabled = true;
  bool _creatingCoupon = false;

  static const _priceKeys = [
    'verifiedBadgeIqd',
    'fastBadgeIqd',
    'bumpIqd',
    'heroSlotIqd',
    'dealsSlotIqd',
    'sponsoredFeedIqd',
    'sponsoredSearchIqd',
    'categoryPinIqd',
    'videoFeedIqd',
    'cityBoostIqd',
  ];

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _ctrl(String key, [String initial = '']) {
    return _ctrls.putIfAbsent(
      key,
      () => TextEditingController(text: initial),
    );
  }

  void _hydrate(Map<String, dynamic> data) {
    if (_hydrated) return;
    _hydrated = true;
    final prices = Map<String, dynamic>.from(data['prices'] as Map? ?? {});
    final marketPlus =
        Map<String, dynamic>.from(data['marketPlus'] as Map? ?? {});
    final bnpl = Map<String, dynamic>.from(data['bnpl'] as Map? ?? {});

    _ctrl('freeShippingThresholdIqd', '${data['freeShippingThresholdIqd'] ?? ''}');
    _ctrl('marketPlusPriceIqd', '${marketPlus['priceIqd'] ?? ''}');
    _ctrl('marketPlusDays', '${marketPlus['days'] ?? ''}');

    final plans = (marketPlus['plans'] as List?)
            ?.whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList() ??
        const [];
    Map<String, dynamic> planFor(String id, int fallbackDays, int fallbackPrice) {
      final found = plans.where((p) => p['id'] == id).toList();
      if (found.isNotEmpty) return found.first;
      return {'days': fallbackDays, 'priceIqd': fallbackPrice};
    }

    final plan90 = planFor('plus_90', 90, 40000);
    final plan365 = planFor('plus_365', 365, 120000);
    _ctrl('plan90Days', '${plan90['days'] ?? 90}');
    _ctrl('plan90PriceIqd', '${plan90['priceIqd'] ?? 40000}');
    _ctrl('plan365Days', '${plan365['days'] ?? 365}');
    _ctrl('plan365PriceIqd', '${plan365['priceIqd'] ?? 120000}');

    for (final k in _priceKeys) {
      _ctrl(k, '${prices[k] ?? ''}');
    }
    final slots = Map<String, dynamic>.from(data['slots'] as Map? ?? {});
    final otpLimits =
        Map<String, dynamic>.from(data['otpDailyLimits'] as Map? ?? {});
    _ctrl('heroSlotMax', '${slots['heroMax'] ?? 3}');
    _ctrl('otpDailyLimitIp', '${otpLimits['ip'] ?? 80}');
    _ctrl('otpDailyLimitPhone', '${otpLimits['phone'] ?? 5}');
    _ctrl('otpDailyLimitDevice', '${otpLimits['device'] ?? 8}');
    _ctrl('bnplPartnerFeePercent', '${bnpl['partnerFeePercent'] ?? ''}');
    _ctrl('bnplDefaultMonths', '${bnpl['defaultMonths'] ?? ''}');
    _bnplEnabled = bnpl['enabled'] != false;
  }

  num _num(String key) {
    final raw = (_ctrls[key]?.text ?? '').trim().replaceAll(',', '');
    return num.tryParse(raw) ?? 0;
  }

  Future<void> _save() async {
    LaniMotion.lightHaptic();
    final s = ref.read(stringsProvider).valueOrNull;
    setState(() => _saving = true);
    try {
      final plan30Days = _num('marketPlusDays').round();
      final plan30Price = _num('marketPlusPriceIqd').round();
      final plan90Days = _num('plan90Days').round();
      final plan90Price = _num('plan90PriceIqd').round();
      final plan365Days = _num('plan365Days').round();
      final plan365Price = _num('plan365PriceIqd').round();
      await ref.read(platformApiProvider).saveMonetizationSettings({
        'freeShippingThresholdIqd': _num('freeShippingThresholdIqd'),
        'marketPlus': {
          'priceIqd': plan30Price,
          'days': plan30Days,
          'plans': [
            {
              'id': 'plus_30',
              'days': plan30Days,
              'priceIqd': plan30Price,
              'labelEn': '$plan30Days days',
              'labelCkb': '$plan30Days ڕۆژ',
              'labelAr': '$plan30Days يومًا',
            },
            {
              'id': 'plus_90',
              'days': plan90Days,
              'priceIqd': plan90Price,
              'labelEn': '$plan90Days days',
              'labelCkb': '$plan90Days ڕۆژ',
              'labelAr': '$plan90Days يومًا',
            },
            {
              'id': 'plus_365',
              'days': plan365Days,
              'priceIqd': plan365Price,
              'labelEn': '$plan365Days days',
              'labelCkb': '$plan365Days ڕۆژ',
              'labelAr': '$plan365Days يومًا',
            },
          ],
        },
        'prices': {
          for (final k in _priceKeys) k: _num(k),
        },
        'slots': {
          'heroMax': _num('heroSlotMax').round(),
        },
        'otpDailyLimits': {
          'ip': _num('otpDailyLimitIp').round(),
          'phone': _num('otpDailyLimitPhone').round(),
          'device': _num('otpDailyLimitDevice').round(),
        },
        'bnpl': {
          'enabled': _bnplEnabled,
          'partnerFeePercent': _num('bnplPartnerFeePercent'),
          'defaultMonths': _num('bnplDefaultMonths').round(),
        },
      });
      _hydrated = false;
      ref.invalidate(monetizationSettingsProvider);
      if (mounted) {
        ApiErrors.showMessage(context, s?.tr('toast_saved') ?? 'Saved');
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _createCoupon() async {
    final s = ref.read(stringsProvider).valueOrNull;
    final codeCtrl = TextEditingController();
    final valueCtrl = TextEditingController(text: '10');
    final minCtrl = TextEditingController(text: '0');
    var type = 'PERCENT';

    final ok = await showAppFormSheetSave(
      context: context,
      title: Text(s?.tr('create_platform_coupon') ?? 'Create coupon'),
      cancelLabel: s?.tr('cancel') ?? 'Cancel',
      saveLabel: s?.tr('create') ?? 'Create',
      body: (ctx, setLocal) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LaniTextField(
            controller: codeCtrl,
            label: s?.tr('coupon_code') ?? 'Code',
          ),
          const SizedBox(height: 8),
          Text(
            s?.tr('coupon_type') ?? 'Type',
            style: Theme.of(ctx).textTheme.labelMedium,
          ),
          const SizedBox(height: 8),
          LaniChoiceGroup(
            children: [
              LaniFilterChip(
                label: s?.tr('coupon_type_percent') ?? 'Percent',
                selected: type == 'PERCENT',
                onSelected: (_) => setLocal(() => type = 'PERCENT'),
              ),
              LaniFilterChip(
                label: s?.tr('coupon_type_fixed_iqd') ?? 'Fixed IQD',
                selected: type == 'FIXED_IQD',
                onSelected: (_) => setLocal(() => type = 'FIXED_IQD'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LaniTextField(
            controller: valueCtrl,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
            ),
            label: s?.tr('coupon_value') ?? 'Value',
          ),
          const SizedBox(height: 8),
          LaniTextField(
            controller: minCtrl,
            keyboardType: TextInputType.number,
            label: s?.tr('min_order_iqd') ?? 'Min order IQD',
          ),
        ],
      ),
    );

    final code = codeCtrl.text.trim();
    final value = num.tryParse(valueCtrl.text.trim()) ?? 0;
    final minOrder = num.tryParse(minCtrl.text.trim()) ?? 0;
    codeCtrl.dispose();
    valueCtrl.dispose();
    minCtrl.dispose();

    if (ok != true || !mounted) return;
    if (code.length < 2) {
      ApiErrors.showMessage(context, s?.tr('coupon_code_required') ?? 'Code required');
      return;
    }

    setState(() => _creatingCoupon = true);
    try {
      await ref.read(platformApiProvider).createPlatformCoupon(
            code: code,
            type: type,
            value: value,
            minOrderIqd: minOrder,
          );
      if (mounted) {
        ApiErrors.showMessage(
          context,
          s?.tr('coupon_created') ?? 'Coupon created',
        );
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _creatingCoupon = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final settingsAsync = ref.watch(monetizationSettingsProvider);
    final promosAsync = ref.watch(activePromotionsProvider);
    final membershipsAsync = ref.watch(marketPlusMembershipsProvider);
    final df = DateFormat.yMMMd().add_Hm();
    final nf = NumberFormat.decimalPattern();

    return AdminPage(
      title: s.tr('monetization'),
      onRefresh: () async {
        _hydrated = false;
        ref.invalidate(monetizationSettingsProvider);
        ref.invalidate(activePromotionsProvider);
        ref.invalidate(marketPlusMembershipsProvider);
      },
      actions: [
        LaniBarIcon(
          icon: FLucideIcons.tag,
          tooltip: s.tr('create_platform_coupon'),
          onTap: _creatingCoupon ? null : _createCoupon,
        ),
      ],
      child: ListView(
        children: [
          Text(
              s.tr('monetization_settings'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          const SizedBox(height: 8),
          AsyncBody(
            async: settingsAsync,
            onRetry: () {
              _hydrated = false;
              ref.invalidate(monetizationSettingsProvider);
            },
            builder: (data) {
              _hydrate(data);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LaniTextField(
                    controller: _ctrl('freeShippingThresholdIqd'),
                    label: s.tr('free_shipping_threshold_iqd'),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    s.tr('market_plus_help'),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: LaniOcean.muted,
                        ),
                  ),
                  const SizedBox(height: 8),
                  LaniTextField(
                    controller: _ctrl('marketPlusPriceIqd'),
                    label: s.tr('market_plus_price_iqd'),
                  ),
                  const SizedBox(height: 8),
                  LaniTextField(
                    controller: _ctrl('marketPlusDays'),
                    label: s.tr('market_plus_days'),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    s.tr('market_plus_plan_90'),
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: LaniTextField(
                          controller: _ctrl('plan90Days'),
                          label: s.tr('market_plus_days'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: LaniTextField(
                          controller: _ctrl('plan90PriceIqd'),
                          label: s.tr('market_plus_price_iqd'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    s.tr('market_plus_plan_365'),
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: LaniTextField(
                          controller: _ctrl('plan365Days'),
                          label: s.tr('market_plus_days'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: LaniTextField(
                          controller: _ctrl('plan365PriceIqd'),
                          label: s.tr('market_plus_price_iqd'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    s.tr('promo_prices'),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final k in _priceKeys)
                        SizedBox(
                          width: 280,
                          child: LaniTextField(
                            controller: _ctrl(k),
                            label: s.tr('price_$k'),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    s.tr('promo_slot_caps'),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  LaniTextField(
                    controller: _ctrl('heroSlotMax'),
                    label: s.tr('hero_slot_max'),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    s.tr('otp_daily_limits'),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  LaniTextField(
                    controller: _ctrl('otpDailyLimitIp'),
                    label: s.tr('otp_daily_limit_ip'),
                  ),
                  const SizedBox(height: 8),
                  LaniTextField(
                    controller: _ctrl('otpDailyLimitPhone'),
                    label: s.tr('otp_daily_limit_phone'),
                  ),
                  const SizedBox(height: 8),
                  LaniTextField(
                    controller: _ctrl('otpDailyLimitDevice'),
                    label: s.tr('otp_daily_limit_device'),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    s.tr('bnpl'),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    s.tr('bnpl_help'),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: LaniOcean.muted,
                        ),
                  ),
                  const SizedBox(height: 8),
                  LaniSwitchTile(
                    title: s.tr('bnpl_enabled'),
                    value: _bnplEnabled,
                    onChange: (v) => setState(() => _bnplEnabled = v),
                  ),
                  LaniTextField(
                    controller: _ctrl('bnplPartnerFeePercent'),
                    label: s.tr('bnpl_fee_percent'),
                  ),
                  const SizedBox(height: 8),
                  LaniTextField(
                    controller: _ctrl('bnplDefaultMonths'),
                    label: s.tr('bnpl_months'),
                  ),
                  const SizedBox(height: 12),
                  LaniPrimaryButton(
                    label: s.tr('save'),
                    onPress: _saving ? null : _save,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 28),
          LaniTgSection(
            header: s.tr('active_promotions'),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: LaniSpringTap(
                    onTap: _creatingCoupon ? null : _createCoupon,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Text(
                        s.tr('create_platform_coupon'),
                        style: const TextStyle(
                          color: LaniStaff.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              AsyncBody(
                async: promosAsync,
                onRetry: () => ref.invalidate(activePromotionsProvider),
                builder: (items) {
                  if (items.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
                      child: LaniEmptyBody(message: s.tr('empty')),
                    );
                  }
                  return Column(
                    children: [
                      for (var i = 0; i < items.length; i++)
                        LaniTgCell(
                          title: s.softMin(
                            'promo_kind_${'${items[i]['kind'] ?? ''}'.toLowerCase()}',
                            '${items[i]['kind'] ?? ''}',
                          ),
                          subtitle: [
                            if ('${items[i]['sellerId'] ?? ''}'.isNotEmpty)
                              s.tr('promo_seller', {'id': '${items[i]['sellerId']}'}),
                            if ('${items[i]['productId'] ?? ''}'.isNotEmpty)
                              s.tr('promo_product', {'id': '${items[i]['productId']}'}),
                            if (items[i]['amountIqd'] != null)
                              s.tr('amount_iqd_value', {
                                'amount': nf.format(
                                  (items[i]['amountIqd'] as num?)?.round() ?? 0,
                                ),
                              }),
                            if (items[i]['endsAt'] != null)
                              s.tr('promo_ends', {'date': '${items[i]['endsAt']}'}),
                          ].join(' · '),
                          trailing: const SizedBox.shrink(),
                          showDivider: i < items.length - 1,
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
          LaniTgSection(
            header: s.tr('market_plus_recent_purchases'),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: LaniSpringTap(
                    onTap: () =>
                        ref.invalidate(marketPlusMembershipsProvider),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Text(
                        s.tr('refresh'),
                        style: const TextStyle(
                          color: LaniStaff.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              AsyncBody(
                async: membershipsAsync,
                onRetry: () => ref.invalidate(marketPlusMembershipsProvider),
                builder: (items) {
                  if (items.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
                      child: LaniEmptyBody(
                        message: s.tr('market_plus_history_empty'),
                      ),
                    );
                  }
                  return Column(
                    children: [
                      for (var i = 0; i < items.length; i++)
                        LaniTgCell(
                          title: [
                            '${items[i]['buyerName'] ?? items[i]['buyerId'] ?? ''}',
                            if ('${items[i]['buyerPhone'] ?? ''}'.isNotEmpty)
                              '${items[i]['buyerPhone']}',
                          ].where((e) => e.isNotEmpty).join(' · '),
                          subtitle: [
                            if ('${items[i]['planId'] ?? ''}'.isNotEmpty)
                              monetizationPlanLabel(
                                s,
                                '${items[i]['planId']}',
                              ),
                            if (items[i]['planDays'] != null)
                              s.tr('promo_days', {'n': '${items[i]['planDays']}'}),
                            if (items[i]['amountIqd'] != null)
                              s.tr('amount_iqd_value', {
                                'amount': nf.format(
                                  (items[i]['amountIqd'] as num?)?.round() ?? 0,
                                ),
                              }),
                            if ('${items[i]['paymentMethod'] ?? ''}'.isNotEmpty)
                              paymentMethodLabel(
                                s,
                                '${items[i]['paymentMethod']}',
                              ),
                            if ('${items[i]['paymentStatus'] ?? ''}'.isNotEmpty)
                              payStatusLabel(
                                s,
                                '${items[i]['paymentStatus']}',
                              ),
                            if (items[i]['createdAt'] != null &&
                                DateTime.tryParse(
                                      '${items[i]['createdAt']}',
                                    ) !=
                                    null)
                              df.format(
                                DateTime.parse('${items[i]['createdAt']}')
                                    .toLocal(),
                              ),
                            if (items[i]['membershipEndsAt'] != null &&
                                DateTime.tryParse(
                                      '${items[i]['membershipEndsAt']}',
                                    ) !=
                                    null)
                              s.tr('promo_ends', {
                                'date': df.format(
                                  DateTime.parse(
                                    '${items[i]['membershipEndsAt']}',
                                  ).toLocal(),
                                ),
                              }),
                          ].where((e) => e.isNotEmpty).join(' · '),
                          trailing: LaniStatusBadge(
                            label: payStatusLabel(
                              s,
                              '${items[i]['paymentStatus'] ?? items[i]['membershipStatus'] ?? ''}',
                            ),
                            tone: switch (
                                '${items[i]['paymentStatus'] ?? ''}'
                                    .toUpperCase()) {
                              'PAID' => LaniTone.success,
                              'PENDING' => LaniTone.warning,
                              'FAILED' ||
                              'EXPIRED' ||
                              'CANCELLED' =>
                                LaniTone.danger,
                              _ => LaniTone.muted,
                            },
                          ),
                          showDivider: i < items.length - 1,
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

