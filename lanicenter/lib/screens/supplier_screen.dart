// File: lib/screens/supplier_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:lanicenter/core/constants/api_constants.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/core/utils/inquiry_guard.dart';
import 'package:lanicenter/core/utils/responsive.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/product.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/services/marketplace_api.dart';
import 'package:lanicenter/widgets/app_network_image.dart';
import 'package:lanicenter/widgets/auth_guard.dart';
import 'package:lanicenter/widgets/product_card.dart';
import 'package:lanicenter/widgets/seller_reviews_section.dart';
import 'package:lanicenter/widgets/state_views.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';
import 'package:lanicenter/widgets/variations_quantity_sheet.dart';

String storefrontMediaUrl(String? path) {
  final p = (path ?? '').trim();
  if (p.isEmpty) return '';
  if (p.startsWith('http://') || p.startsWith('https://')) return p;
  final base = Uri.parse(ApiConstants.baseUrl);
  final origin = '${base.scheme}://${base.host}${base.hasPort ? ':${base.port}' : ''}';
  return '$origin${p.startsWith('/') ? p : '/$p'}';
}

Product _miniProduct(Map<String, dynamic> raw, String sellerId) {
  final price = (raw['price'] is num)
      ? (raw['price'] as num).toDouble()
      : double.tryParse('${raw['price']}') ?? 0;
  final list = raw['listPrice'];
  final listPrice = list is num
      ? list.toDouble()
      : double.tryParse('$list');
  final image = storefrontMediaUrl(raw['image']?.toString());
  final stockTotal = raw['stockTotal'] is num
      ? (raw['stockTotal'] as num).toInt()
      : int.tryParse('${raw['stockTotal'] ?? raw['stock'] ?? ''}') ?? -1;
  final trackInventory = raw['trackInventory'] != false &&
      '${raw['fulfillmentMode'] ?? 'STOCK'}'.toUpperCase() != 'DROPSHIP';
  final explicitIn = raw['inStock'] == true || raw['isAvailable'] == true;
  final explicitOut = raw['inStock'] == false || raw['isAvailable'] == false;
  // Supplier mini payloads omit stock fields — treat as in-stock (API already
  // filters isAvailable: true).
  final hasStockSignal = raw.containsKey('inStock') ||
      raw.containsKey('isAvailable') ||
      stockTotal >= 0;
  final inStock = explicitOut
      ? false
      : (!trackInventory
          ? (explicitIn || !hasStockSignal || raw['isAvailable'] != false)
          : (explicitIn || stockTotal > 0 || !hasStockSignal));
  return Product.fromJson({
    'id': raw['id'],
    'sellerId': sellerId,
    'sku': raw['sku'] ?? '',
    'nameEn': raw['nameEn'] ?? '',
    'nameCkb': raw['nameCkb'] ?? raw['nameEn'] ?? '',
    'nameAr': raw['nameAr'],
    'category': '',
    'brand': '',
    'price': price,
    'compareAtPrice': listPrice,
    'discountPercent': 0,
    'wholesaleMoq': 1,
    'dividerMoq': 1,
    'priceUnit': 'IQD',
    'isAvailable': inStock,
    'inStock': inStock,
    'trackInventory': trackInventory,
    'stockTotal': stockTotal < 0 ? (inStock ? 1 : 0) : stockTotal,
    'image': image.isEmpty ? null : image,
    'images': image.isEmpty ? const [] : [image],
  });
}

final supplierDetailProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String>((ref, id) async {
  return MarketplaceApi(ref.read(apiClientProvider).dio).supplier(id);
});

class SupplierScreen extends ConsumerStatefulWidget {
  const SupplierScreen({super.key, required this.supplierId});

  final String supplierId;

  @override
  ConsumerState<SupplierScreen> createState() => _SupplierScreenState();
}

class _SupplierScreenState extends ConsumerState<SupplierScreen> {
  bool? _followingOverride;
  bool _followBusy = false;

  Future<void> _askAbout(AsyncValue<AppStrings> s) async {
    final messageCtrl = TextEditingController();
    final ok = await showLaniSheet<bool>(
      context: context,
      useSafeArea: true,
      framed: true,
      title: s.tr('send_inquiry'),
      mainAxisMaxRatio: 0.72,
      builder: (ctx) {
        String? error;
        return StatefulBuilder(
          builder: (ctx, setSheet) {
            final inset = MediaQuery.viewInsetsOf(ctx).bottom;
            return Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + inset),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    s.tr('inquiry_anonymous_hint'),
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.35),
                  ),
                  const SizedBox(height: 12),
                  LaniTextField(
                    controller: messageCtrl,
                    hint: s.tr('inquiry_message_hint'),
                    maxLines: 5,
                    onChanged: (_) {
                      if (error != null) setSheet(() => error = null);
                    },
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      error!,
                      style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 13),
                    ),
                  ],
                  const SizedBox(height: 12),
                  LaniPrimaryButton(
                    icon: FLucideIcons.send,
                    label: s.tr('send'),
                    onPress: () {
                      final msg = messageCtrl.text.trim();
                      if (msg.isEmpty) return;
                      if (inquiryMessageRestricted(msg)) {
                        setSheet(() => error = s.tr('err_inquiry_restricted'));
                        return;
                      }
                      Navigator.pop(ctx, true);
                    },
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    final message = messageCtrl.text.trim();
    messageCtrl.dispose();
    if (ok != true || message.isEmpty || !mounted) return;
    if (inquiryMessageRestricted(message)) {
      showLaniErrorToast(context, s.tr('err_inquiry_restricted'));
      return;
    }
    try {
      await MarketplaceApi(ref.read(apiClientProvider).dio).sendInquiry(
        sellerId: widget.supplierId,
        message: message,
      );
      if (!mounted) return;
      HapticFeedback.lightImpact();
      showLaniToast(context, title: s.tr('inquiry_sent'));
    } catch (e) {
      if (!mounted) return;
      showLaniErrorToast(context, ApiErrors.message(e, s.valueOrNull));
    }
  }

  Future<void> _toggleFollow(
    AsyncValue<AppStrings> s,
    bool currentlyFollowing,
  ) async {
    final ok = await requireAuth(context, ref, reason: s.tr('auth_follow'));
    if (!ok || !mounted) return;
    setState(() => _followBusy = true);
    try {
      final api = MarketplaceApi(ref.read(apiClientProvider).dio);
      if (currentlyFollowing) {
        await api.unsaveSupplier(widget.supplierId);
        setState(() => _followingOverride = false);
      } else {
        await api.saveSupplier(widget.supplierId);
        setState(() => _followingOverride = true);
      }
      HapticFeedback.lightImpact();
      ref.invalidate(supplierDetailProvider(widget.supplierId));
      ref.invalidate(followingSuppliersProvider);
      try {
        await ref.read(supplierDetailProvider(widget.supplierId).future);
      } catch (e) {
        debugPrint('[supplier] refresh after follow failed: $e');
      }      if (mounted) setState(() => _followingOverride = null);
    } catch (e) {
      if (!mounted) return;
      showLaniErrorToast(context, ApiErrors.message(e, s.valueOrNull));
    } finally {
      if (mounted) setState(() => _followBusy = false);
    }
  }

  Future<void> _addToCart(Product product) async {
    try {
      // Mini cards from supplier API lack variants — load full product first.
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
      HapticFeedback.lightImpact();
      final s = ref.read(stringsProvider);
      final lang = ref.read(localeProvider);
      showLaniToast(
        context,
        title: s.tr('added_to_cart', {'name': full.localizedName(lang)}),
      );
    } catch (e) {
      if (!mounted) return;
      final s = ref.read(stringsProvider);
      showLaniErrorToast(context, ApiErrors.message(e, s.valueOrNull));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    final async = ref.watch(supplierDetailProvider(widget.supplierId));
    final cols = Responsive.productColumns(context);

    return Scaffold(
      backgroundColor: LaniColors.canvasOf(context),
      appBar: async.hasError
          ? LaniCompactBar.of(
              context,
              title: s.tr('supplier_title'),
              onBack: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/');
                }
              },
            )
          : null,
      body: async.when(
        loading: () => CustomScrollView(
          slivers: [
            SliverAppBar(
              pinned: true,
              backgroundColor: LaniColors.canvasOf(context),
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
            ),
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  children: [
                    ShimmerBox(height: 140),
                    SizedBox(height: 12),
                    ShimmerBox(height: 56),
                    SizedBox(height: 12),
                    ShimmerBox(height: 200),
                  ],
                ),
              ),
            ),
          ],
        ),
        error: (e, _) => AppErrorView(
          message: ApiErrors.message(e, s.valueOrNull),
          retryLabel: s.tr('retry'),
          onRetry: () =>
              ref.invalidate(supplierDetailProvider(widget.supplierId)),
        ),
        data: (data) {
          final raw = Map<String, dynamic>.from(
            (data['supplier'] as Map?) ?? const {},
          );
          final name = switch (lang) {
            AppLang.en || AppLang.kmr =>
              '${raw['nameEn'] ?? raw['name'] ?? s.tr('supplier_title')}'.trim(),
            AppLang.ar =>
              '${raw['nameAr'] ?? raw['nameEn'] ?? raw['name'] ?? s.tr('supplier_title')}'.trim(),
            _ =>
              '${raw['nameCkb'] ?? raw['name'] ?? s.tr('supplier_title')}'.trim(),
          };
          final city = '${raw['city'] ?? ''}'.trim();
          final verified = raw['verified'] == true;
          final topRated = raw['topRated'] == true;
          final following = _followingOverride ?? (raw['following'] == true);
          final ratingAvg = raw['ratingAvg'] is num
              ? (raw['ratingAvg'] as num).toDouble()
              : double.tryParse('${raw['ratingAvg']}');
          final reviewCount = (raw['reviewCount'] is num)
              ? (raw['reviewCount'] as num).toInt()
              : int.tryParse('${raw['reviewCount']}') ?? 0;
          final logo = storefrontMediaUrl(
            (raw['logo'] ?? raw['image'])?.toString(),
          );
          final cover = storefrontMediaUrl(raw['cover']?.toString());
          final bio = switch (lang) {
            AppLang.ckb || AppLang.bad || AppLang.hac =>
              '${raw['bioCkb'] ?? raw['bioEn'] ?? ''}'.trim(),
            AppLang.ar => '${raw['bioAr'] ?? raw['bioEn'] ?? ''}'.trim(),
            _ => '${raw['bioEn'] ?? ''}'.trim(),
          };
          final products = ((data['products'] as List?) ?? const [])
              .whereType<Map>()
              .map((e) => _miniProduct(Map<String, dynamic>.from(e), widget.supplierId))
              .where((p) => p.id.isNotEmpty)
              .toList();

          return CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                backgroundColor: LaniColors.canvasOf(context),
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                scrolledUnderElevation: 0,
                expandedHeight: cover.isNotEmpty ? 160 : 0,
                title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                actions: [
                  LaniBarIcon(
                    tooltip: s.tr('share'),
                    icon: FLucideIcons.share2,
                    onTap: () async {
                      final host = ApiConstants.appWebHost.replaceAll(
                        RegExp(r'/$'),
                        '',
                      );
                      final url =
                          '$host/supplier?id=${Uri.encodeQueryComponent(widget.supplierId)}';
                      await SharePlus.instance.share(
                        ShareParams(text: '$name\n$url'),
                      );
                    },
                  ),
                ],
                flexibleSpace: cover.isNotEmpty
                    ? FlexibleSpaceBar(
                        background: AppNetworkImage(url: cover, fit: BoxFit.cover),
                      )
                    : null,
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: LaniStagger(
                    step: const Duration(milliseconds: 45),
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: SizedBox(
                              width: 72,
                              height: 72,
                              child: logo.isNotEmpty
                                  ? AppNetworkImage(url: logo, fit: BoxFit.cover)
                                  : Container(
                                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                      child: Icon(
                                        FLucideIcons.store,
                                        size: 36,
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
                                  name,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 18,
                                  ),
                                ),
                                if (city.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    city,
                                    style: TextStyle(
                                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    if (verified)
                                      _Chip(
                                        icon: FLucideIcons.badgeCheck,
                                        label: s.tr('supplier_verified'),
                                      ),
                                    if (topRated)
                                      _Chip(
                                        icon: FLucideIcons.award,
                                        label: s.tr('supplier_top_rated'),
                                      ),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          FLucideIcons.star,
                                          size: 16,
                                          color: LaniColors.accent,
                                        ),
                                        const SizedBox(width: 2),
                                        Text(
                                          ratingAvg == null
                                              ? '—'
                                              : ratingAvg.toStringAsFixed(1),
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          s.tr('reviews_count', {
                                            'count': '$reviewCount',
                                          }),
                                          style: TextStyle(
                                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      LaniDualActionBar(
                        embedded: true,
                        secondaryLabel: following
                            ? s.tr('following')
                            : s.tr('follow'),
                        primaryLabel: s.tr('send_inquiry'),
                        onSecondary: _followBusy
                            ? null
                            : () => _toggleFollow(s, following),
                        onPrimary: () => _askAbout(s),
                        enabled: !_followBusy,
                      ),
                      if ((raw['followerCount'] is num
                              ? (raw['followerCount'] as num).toInt()
                              : 0) >
                          0) ...[
                        const SizedBox(height: 8),
                        Text(
                          s.tr('followers_count', {
                            'count':
                                '${(raw['followerCount'] as num).toInt()}',
                          }),
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                      ],
                      if (bio.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          bio,
                          style: TextStyle(
                            height: 1.4,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ],
                      SellerReviewsSection(sellerId: widget.supplierId),
                      const SizedBox(height: 16),
                      Text(
                        s.tr('supplier_products'),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ),
              if (products.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                    child: EmptyState(
                      message: s.tr('supplier_products_empty'),
                      icon: FLucideIcons.store,
                      actionLabel: s.tr('shop_now'),
                      onAction: () => context.go('/'),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                  sliver: SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: 0.62,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, i) {
                        final p = products[i];
                        return LaniFadeRise(
                          delay: Duration(milliseconds: 35 * (i % 6)),
                          child: ProductCard(
                            product: p,
                            enableHero: false,
                            showOutOfStockBadge: false,
                            displayName: p.localizedName(lang),
                            onTap: () => context.push('/product/${p.id}'),
                            onAddToCart: () => _addToCart(p),
                          ),
                        );
                      },
                      childCount: products.length,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: LaniSurfaces.compactM3(Theme.of(context).colorScheme, selected: true),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: LaniColors.primary),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shared provider for following list screen + invalidate on follow toggle.
final followingSuppliersProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  if (!ref.watch(authProvider).isAuthenticated) return const [];
  return MarketplaceApi(ref.read(apiClientProvider).dio).listSavedSuppliers();
});
