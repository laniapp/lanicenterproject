import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/constants/api_constants.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/core/utils/network_image_headers.dart';
import 'package:lanicenter/core/utils/responsive.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/core_providers.dart';
import 'package:lanicenter/services/marketplace_api.dart';
import 'package:lanicenter/widgets/home/offline_panel.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';

final chromeProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final dio = ref.watch(apiClientProvider).dio;
  return MarketplaceApi(dio).chrome();
});

final monetizationProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final dio = ref.watch(apiClientProvider).dio;
  return MarketplaceApi(dio).monetization();
});

String _heroMediaUrl(String? path) {
  final p = (path ?? '').trim();
  if (p.isEmpty) return '';
  if (p.startsWith('http://') || p.startsWith('https://')) return p;
  final base = Uri.parse(ApiConstants.baseUrl);
  final origin =
      '${base.scheme}://${base.host}${base.hasPort ? ':${base.port}' : ''}';
  if (p.startsWith('/')) return '$origin$p';
  return '$origin/$p';
}

String _localizedBannerTitle(Map<String, dynamic> b, AppLang lang) {
  String pick(String key) => (b[key] ?? '').toString().trim();
  final ckb = pick('titleCkb');
  final ar = pick('titleAr');
  final en = pick('titleEn');
  final generic = pick('title');
  switch (lang) {
    case AppLang.ckb:
    case AppLang.bad:
    case AppLang.hac:
      return ckb.isNotEmpty
          ? ckb
          : (ar.isNotEmpty ? ar : (en.isNotEmpty ? en : generic));
    case AppLang.ar:
      return ar.isNotEmpty
          ? ar
          : (ckb.isNotEmpty ? ckb : (en.isNotEmpty ? en : generic));
    case AppLang.en:
    case AppLang.kmr:
      return en.isNotEmpty
          ? en
          : (ckb.isNotEmpty ? ckb : (ar.isNotEmpty ? ar : generic));
  }
}

/// Full-bleed promo carousel — Amazon / AliExpress style.
class HeroBanners extends ConsumerWidget {
  const HeroBanners({super.key, this.showDefaultPromo = true});

  /// When the catalog is empty, skip the branded placeholder so the page
  /// does not look stocked.
  final bool showDefaultPromo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(chromeProvider);
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    return async.when(
      loading: () => const _HeroPlaceholder(),
      error: (e, _) => ApiErrors.isUnreachable(e)
          ? HomeOfflinePanel(
              title: s.tr('offline_title'),
              body: s.tr('offline_body'),
              retryLabel: s.tr('retry'),
              onRetry: () => ref.invalidate(chromeProvider),
            )
          : _HeroRetry(
              message: ApiErrors.message(e, s.valueOrNull),
              onRetry: () => ref.invalidate(chromeProvider),
            ),
      data: (chrome) {
        final raw = chrome['heroBanners'];
        final banners = <Map<String, dynamic>>[];
        if (raw is List) {
          for (final e in raw) {
            if (e is! Map) continue;
            final b = Map<String, dynamic>.from(e);
            final image = _heroMediaUrl(
              b['imageUrl']?.toString() ??
                  b['image']?.toString() ??
                  b['mediaUrl']?.toString(),
            );
            final title = _localizedBannerTitle(b, lang);
            final productId = (b['productId'] ?? '').toString().trim();
            if (image.isEmpty && title.isEmpty && productId.isEmpty) continue;
            banners.add(b);
          }
        }
        // Empty / broken admin slots → branded default promo (never blank blue).
        if (banners.isEmpty) {
          return showDefaultPromo
              ? _DefaultHeroPromo(s: s)
              : const SizedBox.shrink();
        }
        return _HeroCarousel(banners: banners, lang: lang);
      },
    );
  }
}

class _DefaultHeroPromo extends StatelessWidget {
  const _DefaultHeroPromo({required this.s});

  final AsyncValue<AppStrings> s;

  @override
  Widget build(BuildContext context) {
    final title = s.softMin(
      'hero_default_title',
      s.tr('shop_now'),
    );
    final subtitle = s.softMin(
      'hero_default_subtitle',
      '',
    );
    return LaniPopIn(
      duration: LaniMotion.fast,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          Responsive.pagePadding(context),
          8,
          Responsive.pagePadding(context),
          10,
        ),
        child: LaniSpringTap(
          onTap: () => context.push('/categories'),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(LaniSpace.radiusMd),
            child: SizedBox(
              height: 118,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          LaniOcean.primaryDeep,
                          LaniOcean.primary,
                          LaniOcean.primaryMid,
                        ],
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    end: -30,
                    top: -20,
                    child: Container(
                      width: 140,
                      height: 140,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: LaniOcean.onPrimary.withValues(alpha: 0.08),
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    start: -40,
                    bottom: -50,
                    child: Container(
                      width: 180,
                      height: 180,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: LaniOcean.onPrimary.withValues(alpha: 0.06),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: DefaultTextStyle.of(context).style.copyWith(
                                color: Theme.of(context).colorScheme.onPrimary,
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                                height: 1.15,
                              ),
                        ),
                        if (subtitle.trim().isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DefaultTextStyle.of(context).style.copyWith(
                                  color: LaniOcean.onPrimary.withValues(alpha: 0.9),
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                  height: 1.2,
                                ),
                          ),
                        ],
                        const Spacer(),
                        _HeroCtaPill(
                          label: s.tr('shop_now'),
                          onTap: () => context.push('/categories'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroCarousel extends StatefulWidget {
  const _HeroCarousel({required this.banners, required this.lang});

  final List<Map<String, dynamic>> banners;
  final AppLang lang;

  @override
  State<_HeroCarousel> createState() => _HeroCarouselState();
}

class _HeroCarouselState extends State<_HeroCarousel>
    with WidgetsBindingObserver {
  static const _height = 118.0;
  late final PageController _controller;
  int _index = 0;
  Timer? _timer;
  bool _appPaused = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = PageController();
    _armTimer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appPaused = state != AppLifecycleState.resumed;
    if (_appPaused) {
      _timer?.cancel();
      _timer = null;
    } else {
      _armTimer();
    }
  }

  @override
  void didUpdateWidget(covariant _HeroCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.banners.length != widget.banners.length) {
      _index = 0;
      _armTimer();
    }
  }

  void _armTimer() {
    _timer?.cancel();
    if (_appPaused || widget.banners.length < 2) return;
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !_controller.hasClients || _appPaused) return;
      final next = (_index + 1) % widget.banners.length;
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final banners = widget.banners;
    final scheme = Theme.of(context).colorScheme;
    return LaniPopIn(
      duration: LaniMotion.fast,
      child: Padding(
      padding: EdgeInsets.fromLTRB(Responsive.pagePadding(context), 8, Responsive.pagePadding(context), 10),
      child: Column(
        children: [
          ClipRRect(
            // m3.material.io carousel — large (16) soft corners, no outline.
            borderRadius: BorderRadius.circular(LaniSpace.radiusMd),
            child: SizedBox(
            height: _height,
            width: double.infinity,
            child: PageView.builder(
              controller: _controller,
              itemCount: banners.length,
              onPageChanged: (i) {
                setState(() => _index = i);
                _armTimer();
              },
              itemBuilder: (context, i) {
                final b = banners[i];
                final imageUrl = _heroMediaUrl(
                  b['imageUrl']?.toString() ?? b['image']?.toString(),
                );
                final title = _localizedBannerTitle(b, widget.lang);
                final cta = (b['cta'] ?? b['ctaLabel'] ?? '').toString().trim();
                final productId = (b['productId'] ?? '').toString().trim();
                return AnimatedBuilder(
                  animation: _controller,
                  builder: (context, child) {
                    double scale = 1;
                    if (_controller.position.haveDimensions) {
                      final page = _controller.page ?? _index.toDouble();
                      scale = (1 - (page - i).abs() * 0.06).clamp(0.92, 1.0);
                    }
                    return Transform.scale(scale: scale, child: child);
                  },
                  child: _HeroSlide(
                    imageUrl: imageUrl,
                    title: title,
                    cta: cta,
                    productId: productId,
                  ),
                );
              },
            ),
          ),
          ),
          if (banners.length > 1) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < banners.length; i++)
                  AnimatedContainer(
                    duration: LaniMotion.fast,
                    curve: LaniMotion.easeOut,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _index ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == _index
                          ? scheme.primary
                          : scheme.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(99),
                      boxShadow: LaniSurfaces.elevationSoft,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    ),
    );
  }
}

class _HeroSlide extends ConsumerWidget {
  const _HeroSlide({
    required this.imageUrl,
    required this.title,
    required this.cta,
    required this.productId,
  });

  final String imageUrl;
  final String title;
  final String cta;
  final String productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final shopLabel =
        cta.isNotEmpty ? cta : s.tr('shop_now');
    final imageHeaders = networkImageHeadersFor(imageUrl);
    return LaniSpringTap(
      enabled: productId.isNotEmpty,
      onTap: () => context.push('/product/$productId'),
      child: ColoredBox(
        color: Theme.of(context).colorScheme.primary,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (imageUrl.isNotEmpty)
              CachedNetworkImage(
                imageUrl: imageUrl,
                httpHeaders: imageHeaders.isEmpty ? null : imageHeaders,
                fit: BoxFit.cover,
                memCacheWidth: 800,
                fadeInDuration: const Duration(milliseconds: 180),
                errorWidget: (_, _, _) => Container(
                  color: LaniColors.primary.withValues(alpha: 0.85),
                ),
              )
            else
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      LaniColors.primary,
                      LaniColors.primary.withValues(alpha: 0.75),
                    ],
                  ),
                ),
              ),
            // Soft edge scrim only — keep media dominant (no flat Ocean slab).
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: AlignmentDirectional.centerStart,
                  end: AlignmentDirectional.centerEnd,
                  colors: [
                    LaniOcean.ink.withValues(alpha: 0.45),
                    LaniOcean.ink.withValues(alpha: 0.12),
                    LaniOcean.ink.withValues(alpha: 0),
                  ],
                  stops: const [0, 0.4, 1],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (title.isNotEmpty)
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: DefaultTextStyle.of(context).style.copyWith(
                            color: Theme.of(context).colorScheme.onPrimary,
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            height: 1.15,
                            letterSpacing: -0.3,
                          ),
                    )
                  else if (imageUrl.isEmpty)
                    Text(
                      s.softMin('hero_default_title', s.tr('shop_now')),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: DefaultTextStyle.of(context).style.copyWith(
                            color: Theme.of(context).colorScheme.onPrimary,
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            height: 1.15,
                          ),
                    ),
                  const SizedBox(height: 8),
                  _HeroCtaPill(
                    label: shopLabel,
                    onTap: productId.isEmpty
                        ? null
                        : () => context.push('/product/$productId'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact promo CTA — kit form buttons are too tall for a 118 hero.
class _HeroCtaPill extends StatelessWidget {
  const _HeroCtaPill({required this.label, this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LaniSpringTap(
      enabled: onTap != null,
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.onPrimary.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(999),
        ),
        child: SizedBox(
          height: 34,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Center(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: scheme.primary,
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                  height: 1,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroPlaceholder extends StatelessWidget {
  const _HeroPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(Responsive.pagePadding(context), 8, Responsive.pagePadding(context), 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(LaniSpace.radiusMd),
        child: const SizedBox(
          height: 118,
          width: double.infinity,
          child: ShimmerBox(height: 118, radius: 0),
        ),
      ),
    );
  }
}

class _HeroRetry extends StatelessWidget {
  const _HeroRetry({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(Responsive.pagePadding(context), 8, Responsive.pagePadding(context), 10),
      child: SizedBox(
        height: 120,
        width: double.infinity,
        child: LaniSpringTap(
          onTap: onRetry,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(LaniSpace.radiusMd),
              boxShadow: LaniSurfaces.elevationSoft,
            ),
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    FLucideIcons.refreshCw,
                    size: 18,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    message,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

