import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/money/sana_money.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/widgets/async_body.dart';
import 'package:lanicenter_supplier/widgets/phone_verify_gate.dart';
import 'package:lanicenter_supplier/widgets/promote_checkout_sheet.dart';
import 'package:lanicenter_supplier/widgets/seller_top_bar.dart';

/// Promo kinds that require a productId on the server.
const _kProductRequiredKinds = {
  'FEED_SPONSORED',
  'SEARCH_SPONSORED',
  'BUMP',
  'VIDEO_FEED',
  'DEALS_SLOT',
};

const _kPromoKinds = [
  'FEED_SPONSORED',
  'SEARCH_SPONSORED',
  'CATEGORY_PIN',
  'DEALS_SLOT',
  'BUMP',
  'VIDEO_FEED',
  'HERO_BANNER',
  'CITY_BOOST',
];

const _kDurationHours = {
  'BUMP': 24,
  'HERO_BANNER': 168,
};

final promotionsCatalogProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) {
  return ref.watch(sellerApiProvider).promotionsCatalog();
});

class PromoteProductScreen extends ConsumerWidget {
  const PromoteProductScreen({
    super.key,
    required this.productId,
    required this.productName,
    this.categoryId,
  });

  final String productId;
  final String productName;
  final String? categoryId;

  int _priceForKind(Map<String, dynamic> prices, String kind) {
    final key = switch (kind) {
      'FEED_SPONSORED' => 'sponsoredFeedIqd',
      'SEARCH_SPONSORED' => 'sponsoredSearchIqd',
      'CATEGORY_PIN' => 'categoryPinIqd',
      'DEALS_SLOT' => 'dealsSlotIqd',
      'BUMP' => 'bumpIqd',
      'VIDEO_FEED' => 'videoFeedIqd',
      'HERO_BANNER' => 'heroSlotIqd',
      'CITY_BOOST' => 'cityBoostIqd',
      _ => '',
    };
    if (key.isEmpty) return 0;
    final v = prices[key];
    if (v is num) return v.round();
    return int.tryParse('$v') ?? 0;
  }

  String _kindLabel(String Function(String key, [Map<String, String>? vars]) tr,
      String kind) {
    final key = 'promo_kind_${kind.toLowerCase()}';
    final t = tr(key);
    return t == key ? kind.replaceAll('_', ' ') : t;
  }

  String _durationLabel(
      String Function(String key, [Map<String, String>? vars]) tr, String kind) {
    final hours = _kDurationHours[kind] ?? 72;
    if (hours >= 24 && hours % 24 == 0) {
      final days = hours ~/ 24;
      return tr('promote_duration_days', {'days': '$days'});
    }
    return tr('promote_duration_hours', {'hours': '$hours'});
  }

  List<Map<String, dynamic>> _methods(Map<String, dynamic> catalog) {
    final raw = catalog['paymentMethods'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<void> _checkoutPromo(
    BuildContext context,
    WidgetRef ref, {
    required String kind,
    required int priceIqd,
    required int wallet,
    required List<Map<String, dynamic>> methods,
  }) async {
    if (!ensurePhoneVerified(context, ref)) return;
    final strings = ref.read(stringsProvider);
    final api = ref.read(sellerApiProvider);
    final ok = await showPromoteCheckoutSheet(
      context,
      title: _kindLabel(strings.tr, kind),
      subtitle: [
        productName.isEmpty ? strings.tr('promote_store') : productName,
        _durationLabel(strings.tr, kind),
      ].join(' · '),
      priceIqd: priceIqd,
      walletBalanceIqd: wallet,
      paymentMethods: methods.isEmpty
          ? [
              {
                'id': 'WALLET',
                'label': strings.tr('pay_with_lani_bank'),
                'type': 'wallet',
                'balanceIqd': wallet,
              },
            ]
          : methods,
      onPay: (method) => api.purchasePromotion(
            kind: kind,
            productId: productId.isEmpty ? null : productId,
            categoryId: (categoryId ?? '').trim().isEmpty
                ? null
                : categoryId!.trim(),
            paymentMethod: method,
          ),
      onPoll: api.promotionPurchaseStatus,
      onQiCharge: ({
        required purchaseId,
        required cardHolder,
        required pan,
        required expiry,
        required cvc,
      }) =>
          api.promotionQiCharge(
            purchaseId: purchaseId,
            cardHolder: cardHolder,
            pan: pan,
            expiry: expiry,
            cvc: cvc,
          ),
    );
    if (ok == true && context.mounted) {
      ref.invalidate(promotionsCatalogProvider);
      ApiErrors.showMessage(context, strings.tr('promote_success'));
    }
  }

  Future<void> _checkoutBadge(
    BuildContext context,
    WidgetRef ref, {
    required String badge,
    required int priceIqd,
    required int wallet,
    required List<Map<String, dynamic>> methods,
  }) async {
    if (!ensurePhoneVerified(context, ref)) return;
    final strings = ref.read(stringsProvider);
    final api = ref.read(sellerApiProvider);
    final label = badge == 'fast'
        ? strings.tr('badge_fast')
        : strings.tr('badge_verified');
    final ok = await showPromoteCheckoutSheet(
      context,
      title: label,
      subtitle: strings.tr('promote_badge_hint'),
      priceIqd: priceIqd,
      walletBalanceIqd: wallet,
      paymentMethods: methods.isEmpty
          ? [
              {
                'id': 'WALLET',
                'label': strings.tr('pay_with_lani_bank'),
                'type': 'wallet',
                'balanceIqd': wallet,
              },
            ]
          : methods,
      onPay: (method) => api.purchaseBadge(badge, paymentMethod: method),
      onPoll: api.promotionPurchaseStatus,
      onQiCharge: ({
        required purchaseId,
        required cardHolder,
        required pan,
        required expiry,
        required cvc,
      }) =>
          api.promotionQiCharge(
            purchaseId: purchaseId,
            cardHolder: cardHolder,
            pan: pan,
            expiry: expiry,
            cvc: cvc,
          ),
    );
    if (ok == true && context.mounted) {
      ref.invalidate(promotionsCatalogProvider);
      ApiErrors.showMessage(context, strings.tr('badge_success'));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(promotionsCatalogProvider);
    final hasProduct = productId.trim().isNotEmpty;

    return FScaffold(
      header: SellerTopBar(
        showBack: true,
        title: strings.tr('promote_product'),
      ),
      childPad: false,
      child: RefreshIndicator(
        color: LaniColors.primary,
        onRefresh: () async => ref.invalidate(promotionsCatalogProvider),
        child: AsyncBody(
          async: async,
          onRetry: () => ref.invalidate(promotionsCatalogProvider),
          builder: (catalog) {
            final prices = Map<String, dynamic>.from(
              catalog['prices'] as Map? ?? {},
            );
            final wallet = (catalog['walletBalanceIqd'] is num)
                ? (catalog['walletBalanceIqd'] as num).round()
                : int.tryParse('${catalog['walletBalanceIqd']}') ?? 0;
            final verifiedPrice = (prices['verifiedBadgeIqd'] is num)
                ? (prices['verifiedBadgeIqd'] as num).round()
                : int.tryParse('${prices['verifiedBadgeIqd']}') ?? 0;
            final fastPrice = (prices['fastBadgeIqd'] is num)
                ? (prices['fastBadgeIqd'] as num).round()
                : int.tryParse('${prices['fastBadgeIqd']}') ?? 0;
            final methods = _methods(catalog);
            final active = (catalog['paidStatus'] is Map)
                ? Map<String, dynamic>.from(catalog['paidStatus'] as Map)
                : const <String, dynamic>{};

            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 28),
              children: [
                LaniFadeRise(
                  child: LaniPanel(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(FLucideIcons.megaphone,
                                color: LaniColors.primary, size: 22),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                productName.isEmpty
                                    ? strings.tr('promote_store')
                                    : productName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: LaniOcean.ink,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: LaniColors.primarySoft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Icon(FLucideIcons.wallet,
                                  size: 18, color: LaniColors.primary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  strings.tr('pay_with_lani_bank'),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: LaniColors.primary,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              Text(
                                SanaMoney.formatIqd(wallet),
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: LaniColors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          strings.tr('promote_pay_methods_hint'),
                          style: const TextStyle(
                            color: LaniOcean.muted,
                            fontSize: 12.5,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (active.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  LaniFadeRise(
                    delay: const Duration(milliseconds: 40),
                    child: LaniPanel(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        strings.tr('promote_active_hint'),
                        style: const TextStyle(
                          color: LaniOcean.muted,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                LaniFadeRise(
                  delay: const Duration(milliseconds: 60),
                  child: LaniTgSection(
                    header: strings.tr('promo_placements'),
                    margin: EdgeInsets.zero,
                    children: [
                      for (var i = 0; i < _kPromoKinds.length; i++)
                        Builder(
                          builder: (_) {
                            final kind = _kPromoKinds[i];
                            final price = _priceForKind(prices, kind);
                            final needsProduct =
                                _kProductRequiredKinds.contains(kind);
                            final enabled = !needsProduct || hasProduct;
                            return LaniTgCell(
                              dense: true,
                              title: _kindLabel(strings.tr, kind),
                              subtitle: enabled
                                  ? '${SanaMoney.formatIqd(price)} · ${_durationLabel(strings.tr, kind)}'
                                  : strings.tr('promo_needs_product'),
                              trailing: Icon(
                                FLucideIcons.chevronLeft,
                                color: enabled
                                    ? LaniColors.primary
                                    : LaniColors.textMuted,
                                size: 18,
                              ),
                              showDivider: i < _kPromoKinds.length - 1,
                              onTap: !enabled
                                  ? null
                                  : () {
                                      LaniMotion.lightHaptic();
                                      _checkoutPromo(
                                        context,
                                        ref,
                                        kind: kind,
                                        priceIqd: price,
                                        wallet: wallet,
                                        methods: methods,
                                      );
                                    },
                            );
                          },
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                LaniFadeRise(
                  delay: const Duration(milliseconds: 90),
                  child: LaniTgSection(
                    header: strings.tr('store_badges'),
                    margin: EdgeInsets.zero,
                    children: [
                      LaniTgCell(
                        dense: true,
                        title: strings.tr('badge_verified'),
                        subtitle: SanaMoney.formatIqd(verifiedPrice),
                        trailing: Icon(
                          FLucideIcons.badgeCheck,
                          color: LaniColors.primary,
                        ),
                        onTap: () {
                          LaniMotion.lightHaptic();
                          _checkoutBadge(
                            context,
                            ref,
                            badge: 'verified',
                            priceIqd: verifiedPrice,
                            wallet: wallet,
                            methods: methods,
                          );
                        },
                      ),
                      LaniTgCell(
                        dense: true,
                        title: strings.tr('badge_fast'),
                        subtitle: SanaMoney.formatIqd(fastPrice),
                        trailing: Icon(
                          FLucideIcons.zap,
                          color: LaniColors.primary,
                        ),
                        showDivider: false,
                        onTap: () {
                          LaniMotion.lightHaptic();
                          _checkoutBadge(
                            context,
                            ref,
                            badge: 'fast',
                            priceIqd: fastPrice,
                            wallet: wallet,
                            methods: methods,
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
