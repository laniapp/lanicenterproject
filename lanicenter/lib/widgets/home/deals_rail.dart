import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/responsive.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/core_providers.dart';
import 'package:lanicenter/services/demo_catalog.dart';
import 'package:lanicenter/services/marketplace_api.dart';
import 'package:lanicenter/widgets/price_text.dart';
import 'package:lanicenter/widgets/app_network_image.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';

String _dealProductName(Map<String, dynamic> p, AppLang lang) {
  switch (lang) {
    case AppLang.ar:
      return '${p['nameAr'] ?? p['nameCkb'] ?? p['nameEn'] ?? ''}'.trim();
    case AppLang.ckb:
    case AppLang.bad:
    case AppLang.hac:
      return '${p['nameCkb'] ?? p['nameAr'] ?? p['nameEn'] ?? ''}'.trim();
    case AppLang.en:
    case AppLang.kmr:
      return '${p['nameEn'] ?? p['nameCkb'] ?? p['nameAr'] ?? ''}'.trim();
  }
}

final dealsProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final dio = ref.watch(apiClientProvider).dio;
  try {
    return await MarketplaceApi(dio).deals();
  } catch (_) {
    final page = await DemoCatalog.products();
    if (page == null) rethrow;
    return {
      'products': [
        for (final product in page.items)
          {
            'id': product.id,
            'name': product.name,
            'nameEn': product.nameEn,
            'nameCkb': product.nameCkb,
            'price': product.price,
            'image': product.image,
          },
      ],
    };
  }
});

class DealsRail extends ConsumerWidget {
  const DealsRail({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(dealsProvider);
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    final pad = Responsive.pagePadding(context);
    return async.when(
      loading: () => const RailSkeleton(height: 188),
      error: (_, _) => _RailRetry(
        message: s.tr('retry'),
        onRetry: () => ref.invalidate(dealsProvider),
      ),
      data: (data) {
        final products = List<Map<String, dynamic>>.from(
          (data['products'] as List? ?? const [])
              .map((e) => Map<String, dynamic>.from(e as Map)),
        );
        if (products.isEmpty) return const SizedBox.shrink();
        final n = products.length.clamp(0, 16);
        return LaniPopIn(
          duration: LaniMotion.dramatic,
          delay: const Duration(milliseconds: 80),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LaniFlashStripHeader(
                title: s.softMin(
                  'section_flash_deals',
                  s.tr('section_lani_deals'),
                ),
                trailing: LaniSpringTap(
                  onTap: () {
                    context.push('/deals');
                  },
                  child: Text(
                    s.softMin('see_more', s.tr('see_all')),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 188,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const LaniScrollPhysics(),
                  padding: EdgeInsets.symmetric(horizontal: pad),
                  itemCount: n,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, i) {
                    final p = products[i];
                    final pct = p['discountPercent'];
                    final id = '${p['id'] ?? ''}'.trim();
                    return LaniTapScale(
                        onTap: id.isEmpty
                            ? null
                            : () => context.push('/product/$id'),
                        child: Container(
                          width: 140,
                          padding: const EdgeInsets.all(12),
                          decoration: LaniSurfaces.cardM3(Theme.of(context).colorScheme),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: SizedBox(
                                  height: 72,
                                  width: double.infinity,
                                  child: AppNetworkImage(
                                    url: '${p['image'] ?? ''}',
                                    fit: BoxFit.cover,
                                    memCacheWidth: 280,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _dealProductName(p, lang),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                  height: 1.2,
                                  color:
                                      Theme.of(context).colorScheme.onSurface,
                                ),
                              ),
                              const Spacer(),
                              PriceText(
                                num.tryParse('${p['price'] ?? 0}') ?? 0,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                                tight: true,
                              ),
                              if (pct is num && pct > 0)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    '-$pct%',
                                    style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _RailRetry extends StatelessWidget {
  const _RailRetry({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        Responsive.pagePadding(context),
        8,
        Responsive.pagePadding(context),
        8,
      ),
      child: LaniSpringTap(
        onTap: onRetry,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(LaniSpace.radiusMd),
            boxShadow: LaniSurfaces.elevationSoft,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                FLucideIcons.refreshCw,
                size: 16,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                message,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
