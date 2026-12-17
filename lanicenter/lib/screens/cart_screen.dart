// File: lib/screens/cart_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/constants/cart_limits.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/cart_models.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/widgets/ai/ask_lani_suggest.dart';
import 'package:lanicenter/widgets/buyer_frost_pane.dart';
import 'package:lanicenter/widgets/buyer_qty_stepper.dart';
import 'package:lanicenter/widgets/app_network_image.dart';
import 'package:lanicenter/widgets/auth_guard.dart';
import 'package:lanicenter/widgets/free_ship_meter.dart';
import 'package:lanicenter/widgets/home/hero_banners.dart';
import 'package:lanicenter/widgets/native_glass/native_glass_tab_bar.dart';
import 'package:lanicenter/widgets/price_text.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';
import 'package:lanicenter/widgets/state_views.dart';

class CartScreen extends ConsumerWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    final chrome = ref.watch(chromeProvider).valueOrNull;
    final monetization = ref.watch(monetizationProvider).valueOrNull;

    final canPop = Navigator.of(context).canPop();
    return Scaffold(
      backgroundColor: LaniColors.canvasOf(context),
      appBar: LaniCompactBar.of(
        context,
        title: s.tr('shopping_cart_title'),
        onBack: canPop ? () => context.pop() : null,
      ),
      body: SafeArea(
        // Shell carves status bar + dock; don't double-pad.
        top: false,
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: cart.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            children: [
              ShimmerBox(height: 88),
              SizedBox(height: 12),
              ShimmerBox(height: 88),
            ],
          ),
        ),
        error: (e, _) => AppErrorView(
          message: ApiErrors.message(e, s.valueOrNull),
          retryLabel: s.tr('retry'),
          onRetry: () => ref.read(cartProvider.notifier).refresh(),
        ),
        data: (snap) {
          if (snap.items.isEmpty) {
            return Column(
              children: [
                const Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(16, 12, 16, 0),
                  child: AskLaniSuggest(
                    suggestionKey: 'ask_suggest_cart_empty',
                  ),
                ),
                Expanded(
                  child: EmptyState(
                    message: '${s.tr('cart_empty')}\n${s.tr('cart_empty_hint')}',
                    icon: FLucideIcons.shoppingBag,
                    lottie: LaniLottieAsset.emptyCart,
                    actionLabel: s.tr('browse_products'),
                    onAction: () => context.go('/'),
                  ),
                ),
              ],
            );
          }

          final groups = <String, List<CartLine>>{};
          for (final line in snap.items) {
            final key = line.sellerId ?? line.sellerName ?? 'store';
            groups.putIfAbsent(key, () => []).add(line);
          }
          final sections = groups.entries.toList();

          final plusActive = monetization?['active'] == true ||
              monetization?['plusActive'] == true ||
              monetization?['membership']?['active'] == true;
          final threshold =
              (chrome?['freeShippingThresholdIqd'] ?? 150000).toDouble();
          final freeShip =
              plusActive || (threshold > 0 && snap.subtotal >= threshold);

          return Column(
            children: [
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  itemCount:
                      1 +
                      sections.fold<int>(0, (n, e) => n + 1 + e.value.length),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return Column(
                        children: [
                          const AskLaniSuggest(
                            suggestionKey: 'ask_suggest_cart',
                          ),
                          const SizedBox(height: 10),
                          LaniFadeRise(
                            child: FreeShipMeter(cartTotalIqd: snap.subtotal),
                          ),
                        ],
                      );
                    }
                    index -= 1;
                    var cursor = 0;
                    for (final section in sections) {
                      final lines = section.value;
                      if (index == cursor) {
                        final name =
                            lines.first.sellerName ?? s.tr('supplier_title');
                        return LaniFadeRise(
                          delay: Duration(milliseconds: 30 + cursor * 25),
                          child: Padding(
                            padding: const EdgeInsets.only(top: 8, bottom: 6),
                            child: Text(
                              s.tr('sold_by', {'name': name}),
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                          ),
                        );
                      }
                      cursor++;
                      if (index < cursor + lines.length) {
                        final line = lines[index - cursor];
                        final p = line.product;
                        // Mode B: status-only — allow buy up to kMaxBuyQuantity.
                        // Mode A: clamp to availableStock / stockTotal.
                        final int maxQty;
                        if (!p.tracksInventory) {
                          maxQty = (p.isAvailable && p.inStock)
                              ? kMaxBuyQuantity
                              : 0;
                        } else {
                          final stockCap = line.variant?.availableStock ??
                              (p.inStock ? p.stockTotal : 0);
                          maxQty = (p.isAvailable && stockCap > 0)
                              ? kMaxBuyQuantity
                              : 0;
                        }
                        return LaniFadeRise(
                          delay: Duration(milliseconds: 35 + index * 22),
                          child: Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: DecoratedBox(
                            decoration: LaniSurfaces.cardM3(
                              Theme.of(context).colorScheme,
                            ),
                            child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    AppTheme.radiusSm,
                                  ),
                                  child: SizedBox(
                                    width: 72,
                                    height: 72,
                                    child: AppNetworkImage(
                                      url: line.thumbUrl,
                                      fit: BoxFit.cover,
                                      width: 72,
                                      height: 72,
                                      memCacheWidth: 144,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              p.localizedName(lang),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 14,
                                                color: Theme.of(context).colorScheme.onSurface,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      if ((line.variantLabel ?? '')
                                              .isNotEmpty ||
                                          line.variant != null) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          line.variant?.attrsLabel(
                                                langCode: lang.code,
                                                colorOptions:
                                                    line.product.colorOptions,
                                              ) ??
                                              line.variantLabel!,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 6),
                                      BuyerSwap(
                                        swapKey:
                                            '${line.effectiveUnit}-${line.effectiveTier}',
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            PriceText(
                                              line.effectiveUnit,
                                              tight: true,
                                              style: TextStyle(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .primary,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 15,
                                              ),
                                            ),
                                            if (line.effectiveTier !=
                                                'retail') ...[
                                              const SizedBox(height: 2),
                                              Text(
                                                s.tr(
                                                  line.effectiveTier ==
                                                          'divider'
                                                      ? 'tier_divider'
                                                      : 'tier_wholesale',
                                                ),
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                                  fontFeatures: const [
                                                    FontFeature.tabularFigures(),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      if (maxQty <= 0) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          s.tr('out_of_stock'),
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: Theme.of(context).colorScheme.error,
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 10),
                                      Align(
                                        alignment:
                                            AlignmentDirectional.centerEnd,
                                        child: _CartQty(
                                          quantity: line.quantity,
                                          maxQuantity: maxQty,
                                          quantityLabel: s.tr('quantity'),
                                          cancelLabel: s.tr('cancel'),
                                          okLabel: s.tr('ok'),
                                          removeTitle: s.tr('cart_remove_title'),
                                          removeBody: s.tr('cart_remove_body'),
                                          removeLabel: s.tr('cart_remove'),
                                          removeAllLabel:
                                              s.tr('cart_remove_all'),
                                          onChanged: (q) {
                                            HapticFeedback.selectionClick();
                                            ref
                                                .read(cartProvider.notifier)
                                                .setQuantity(
                                                  p,
                                                  q,
                                                  variantId: line.variantId,
                                                );
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ),
                          ),
                        );
                      }
                      cursor += lines.length;
                    }
                    return const SizedBox.shrink();
                  },
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLowest,
                  boxShadow: LaniSurfaces.elevationSoft,
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    14,
                    16,
                    // Shell overlays the dock and zeroes padding — keep
                    // trust row + checkout fully above the floating bar.
                    12 + NativeGlassTabBar.contentBottomPadding(context),
                  ),
                  child: Column(
                    children: [
                      _SummaryRow(
                        label: s.tr('subtotal'),
                        child: PriceText(
                          snap.subtotal,
                          tight: true,
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      _SummaryRow(
                        label: s.tr('shipping_quote_label'),
                        child: freeShip
                            ? Text(
                                s.tr('shipping_quote_free'),
                                textAlign: TextAlign.end,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                  color: LaniOcean.success,
                                ),
                              )
                            : Text(
                                s.tr('shipping_at_checkout'),
                                textAlign: TextAlign.end,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                                ),
                              ),
                      ),
                      if (snap.savings > 0) ...[
                        const SizedBox(height: 8),
                        _SummaryRow(
                          label: s.tr('you_save'),
                          child: PriceText(
                            snap.savings,
                            tight: true,
                            textAlign: TextAlign.end,
                            style: TextStyle(
                              color: LaniColors.discount,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      const LaniDivider(),
                      const SizedBox(height: 10),
                      _SummaryRow(
                        label: s.tr('total'),
                        child: PriceText(
                          snap.subtotal,
                          tight: true,
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 18,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      // Trust strip — secure pay + returns only (no free-ship badge).
                      Row(
                        children: [
                          Expanded(
                            child: _CartTrustTile(
                              icon: FLucideIcons.shieldCheck,
                              label: s.tr('checkout_secure_pay'),
                            ),
                          ),
                          Expanded(
                            child: _CartTrustTile(
                              icon: FLucideIcons.rotateCcw,
                              label: s.tr('feature_easy_returns'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Theme(
                        data: Theme.of(context).copyWith(
                          colorScheme: Theme.of(context).colorScheme.copyWith(
                                primary: LaniColors.primary,
                              ),
                        ),
                        child: LaniPrimaryButton(
                          icon: FLucideIcons.shoppingBag,
                          label: s.softMin(
                            'checkout_complete',
                            s.tr('checkout'),
                          ),
                          onPress: () async {
                            final ok = await requireAuth(
                              context,
                              ref,
                              reason: s.tr('auth_checkout'),
                            );
                            if (!ok) return;
                            if (!context.mounted) return;
                            // Navigate immediately — stock is re-checked on the
                            // payment step. Serial product fetches here felt like
                            // a long freeze on Checkout tap.
                            context.push('/checkout');
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: child),
      ],
    );
  }
}

class _CartTrustTile extends StatelessWidget {
  const _CartTrustTile({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: LaniSurfaces.compactM3(Theme.of(context).colorScheme),
            alignment: Alignment.center,
            child: Icon(icon, size: 18, color: LaniColors.primary),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _CartQty extends StatelessWidget {
  const _CartQty({
    required this.quantity,
    required this.onChanged,
    required this.quantityLabel,
    required this.cancelLabel,
    required this.okLabel,
    required this.removeTitle,
    required this.removeBody,
    required this.removeLabel,
    required this.removeAllLabel,
    this.maxQuantity = kMaxBuyQuantity,
  });

  final int quantity;
  final int maxQuantity;
  final ValueChanged<int> onChanged;
  final String quantityLabel;
  final String cancelLabel;
  final String okLabel;
  final String removeTitle;
  final String removeBody;
  final String removeLabel;
  final String removeAllLabel;

  Future<void> _confirmRemove(BuildContext context) async {
    final ok = await showLaniConfirmDialog(
      context,
      title: removeTitle,
      message: removeBody,
      confirmLabel: removeLabel,
      cancelLabel: cancelLabel,
      destructive: true,
    );
    if (ok == true && context.mounted) onChanged(0);
  }

  Future<void> _editQty(BuildContext context) async {
    final next = await showLaniQuantitySheet(
      context,
      title: quantityLabel,
      quantity: quantity,
      maxQuantity: maxQuantity,
      minQuantity: 0,
      cancelLabel: cancelLabel,
      okLabel: okLabel,
    );
    if (next == null) return;
    if (next == 0) {
      if (!context.mounted) return;
      await _confirmRemove(context);
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => onChanged(next));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Keep minus armed at qty 1 so remove can be confirmed (min=1).
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        BuyerQtyStepper(
          quantity: quantity,
          min: 1,
          max: maxQuantity,
          onChanged: onChanged,
          onMinusAtMin: () => _confirmRemove(context),
          onEdit: () => _editQty(context),
        ),
        const SizedBox(width: 8),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: removeAllLabel,
          onPressed: () {
            HapticFeedback.selectionClick();
            unawaited(_confirmRemove(context));
          },
          icon: Icon(
            FLucideIcons.trash2,
            size: 18,
            color: scheme.error,
            semanticLabel: removeAllLabel,
          ),
        ),
      ],
    );
  }
}
