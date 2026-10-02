import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/core/utils/product_insights.dart';
import 'package:lanicenter/core/utils/responsive.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/product.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/widgets/home/deals_rail.dart' show dealsProvider;
import 'package:lanicenter/widgets/mockup_brand_header.dart';
import 'package:lanicenter/widgets/native_glass/native_glass_tab_bar.dart';
import 'package:lanicenter/widgets/product_card.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';
import 'package:lanicenter/widgets/state_views.dart';
import 'package:lanicenter/widgets/variations_quantity_sheet.dart';

class DealsScreen extends ConsumerStatefulWidget {
  const DealsScreen({super.key});

  @override
  ConsumerState<DealsScreen> createState() => _DealsScreenState();
}

class _DealsScreenState extends ConsumerState<DealsScreen> {
  Timer? _tick;
  late DateTime _endsAt;

  @override
  void initState() {
    super.initState();
    // Rolling end-of-day theater until campaign end times ship from API.
    final now = DateTime.now();
    _endsAt = DateTime(now.year, now.month, now.day).add(
      const Duration(days: 1),
    );
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final n = DateTime.now();
      if (!n.isBefore(_endsAt)) {
        _endsAt = DateTime(n.year, n.month, n.day).add(const Duration(days: 1));
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _addToCart(Product product) async {
    try {
      final full =
          await ref.read(catalogServiceProvider).fetchProduct(product.id);
      if (!mounted) return;
      if (full.variants.length > 1) {
        await showVariationsQuantitySheet(context, product: full);
        return;
      }
      await ref.read(cartProvider.notifier).add(
            full,
            variantId: full.findVariant()?.id,
          );
      if (!mounted) return;
      final s = ref.read(stringsProvider);
      showLaniToast(context, title: s.tr('added_to_cart_short'));
    } catch (e) {
      if (!mounted) return;
      final s = ref.read(stringsProvider);
      showLaniErrorToast(context, ApiErrors.message(e, s.valueOrNull));
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(dealsProvider);
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    final cols = Responsive.productColumns(context);
    final pad = Responsive.pagePadding(context);
    final cartCount = ref.watch(cartProvider).valueOrNull?.itemCount ?? 0;
    final remaining = _endsAt.difference(DateTime.now());
    final days = remaining.inDays.clamp(0, 99);
    final hours = remaining.inHours.remainder(24).clamp(0, 23);
    final mins = remaining.inMinutes.remainder(60).clamp(0, 59);
    final secs = remaining.inSeconds.remainder(60).clamp(0, 59);

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: SafeArea(
        top: false,
        bottom: false,
        child: async.when(
          loading: () => Padding(
            padding: EdgeInsets.all(pad),
            child: GridView.count(
              crossAxisCount: cols,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              children: const [
                ShimmerBox(height: 200),
                ShimmerBox(height: 200),
                ShimmerBox(height: 200),
                ShimmerBox(height: 200),
              ],
            ),
          ),
          error: (e, _) => AppErrorView(
            message: ApiErrors.message(e, s.valueOrNull),
            retryLabel: s.tr('retry'),
            onRetry: () => ref.invalidate(dealsProvider),
          ),
          data: (data) {
            final raw = (data['products'] as List? ?? const []);
            final items = <Product>[
              for (final e in raw)
                if (e is Map)
                  Product.fromJson({
                    ...Map<String, dynamic>.from(e),
                    if (e['compareAtPrice'] == null && e['listPrice'] != null)
                      'compareAtPrice': e['listPrice'],
                  }),
            ];
            if (items.isEmpty) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  MockupPageHeader(
                    title: s.tr('nav_deals'),
                    subtitle: s.tr('deals_subtitle'),
                    padding: EdgeInsets.fromLTRB(pad, 8, pad, 8),
                    trailing: LaniBarIcon(
                      tooltip: s.tr('search'),
                      icon: FLucideIcons.search,
                      onTap: () => context.push('/search'),
                    ),
                  ),
                  Expanded(
                    child: EmptyState(
                      message: s.tr('deals_empty'),
                      icon: FLucideIcons.tag,
                      lottie: LaniLottieAsset.emptyBox,
                      actionLabel: s.tr('shop_now'),
                      onAction: () => context.go('/'),
                    ),
                  ),
                ],
              );
            }
            return RefreshIndicator(
              color: Theme.of(context).colorScheme.primary,
              onRefresh: () async {
                ref.invalidate(dealsProvider);
                await ref.read(dealsProvider.future);
              },
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: LaniFadeRise(
                      child: MockupPageHeader(
                      title: s.tr('nav_deals'),
                      subtitle: s.tr('deals_subtitle'),
                      padding: EdgeInsets.fromLTRB(pad, 8, pad, 8),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          LaniBarIcon(
                            tooltip: s.tr('search'),
                            icon: FLucideIcons.search,
                            onTap: () => context.push('/search'),
                          ),
                          LaniBarIcon(
                            tooltip: s.tr('cart_title'),
                            onTap: () => context.go('/cart'),
                            child: LaniCountBadge(
                              count: cartCount,
                              child: Icon(
                                FLucideIcons.shoppingBag,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: LaniFadeRise(
                      delay: const Duration(milliseconds: 40),
                      child: Padding(
                      padding: EdgeInsets.fromLTRB(pad, 4, pad, 16),
                      child: _DealsCountdownBanner(
                        label: s.tr('deals_ends_in'),
                        days: days,
                        hours: hours,
                        minutes: mins,
                        seconds: secs,
                        dayLabel: s.tr('deals_days'),
                        hourLabel: s.tr('deals_hours'),
                        minLabel: s.tr('deals_minutes'),
                        secLabel: s.tr('deals_seconds'),
                      ),
                    ),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(pad, 0, pad, 28),
                    sliver: SliverGrid(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        childAspectRatio: 0.68,
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (_, i) {
                          final p = items[i];
                          return LaniFadeRise(
                            delay: Duration(milliseconds: 50 + i * 22),
                            child: ProductCard(
                            product: p,
                            displayName: p.localizedName(lang),
                            onTap: () {
                              trackProductClick(ref, p.id);
                              context.push('/product/${p.id}');
                            },
                            onAddToCart: () => _addToCart(p),
                            ),
                          );
                        },
                        childCount: items.length,
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        pad,
                        0,
                        pad,
                        NativeGlassTabBar.contentBottomPadding(context),
                      ),
                      child: LaniTapScale(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          context.go('/');
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          decoration: LaniSurfaces.panel(),
                          child: Row(
                            children: [
                              Icon(
                                FLucideIcons.tag,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  s.tr('view_all_deals'),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              LaniDirectionalIcons.chevronForward(
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DealsCountdownBanner extends StatelessWidget {
  const _DealsCountdownBanner({
    required this.label,
    required this.days,
    required this.hours,
    required this.minutes,
    required this.seconds,
    required this.dayLabel,
    required this.hourLabel,
    required this.minLabel,
    required this.secLabel,
  });

  final String label;
  final int days;
  final int hours;
  final int minutes;
  final int seconds;
  final String dayLabel;
  final String hourLabel;
  final String minLabel;
  final String secLabel;

  @override
  Widget build(BuildContext context) {
    String two(int n) => n.toString().padLeft(2, '0');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: LaniSurfaces.banner(color: LaniColors.primary),
      child: Stack(
        children: [
          PositionedDirectional(
            end: -4,
            top: -8,
            child: Text(
              '%',
              style: TextStyle(
                fontSize: 96,
                fontWeight: FontWeight.w900,
                color: LaniOcean.onPrimary.withValues(alpha: 0.12),
                height: 1,
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _Unit(value: two(days), label: dayLabel),
                  const SizedBox(width: 8),
                  _Unit(value: two(hours), label: hourLabel),
                  const SizedBox(width: 8),
                  _Unit(value: two(minutes), label: minLabel),
                  const SizedBox(width: 8),
                  _Unit(value: two(seconds), label: secLabel),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Unit extends StatelessWidget {
  const _Unit({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: LaniOcean.primaryDeep,
          borderRadius: BorderRadius.circular(12),
          boxShadow: LaniSurfaces.elevationSoft,
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onPrimary,
                fontWeight: FontWeight.w800,
                fontSize: 20,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: LaniOcean.onPrimary.withValues(alpha: 0.85),
                fontWeight: FontWeight.w500,
                fontSize: 10,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
