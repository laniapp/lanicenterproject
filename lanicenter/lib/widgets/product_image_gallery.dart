// File: lib/widgets/product_image_gallery.dart
import 'package:flutter/material.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/widgets/app_network_image.dart';
import 'package:lanicenter/widgets/product_video_player.dart';

class ProductImageGallery extends StatefulWidget {
  const ProductImageGallery({
    super.key,
    required this.images,
    required this.heroTag,
    this.videoUrl,
    this.height,
  });

  final List<String> images;
  final String heroTag;

  /// Optional product clip. Shown as the last gallery slide (after photos).
  final String? videoUrl;
  final double? height;

  @override
  State<ProductImageGallery> createState() => _ProductImageGalleryState();
}

class _ProductImageGalleryState extends State<ProductImageGallery> {
  int _page = 0;
  late final PageController _controller = PageController();

  @override
  void didUpdateWidget(covariant ProductImageGallery oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldFirst = oldWidget.images.isNotEmpty ? oldWidget.images.first : '';
    final newFirst = widget.images.isNotEmpty ? widget.images.first : '';
    if (oldFirst != newFirst ||
        oldWidget.images.length != widget.images.length ||
        oldWidget.videoUrl != widget.videoUrl) {
      _page = 0;
      if (_controller.hasClients) {
        _controller.jumpToPage(0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _openZoom(int index) {
    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: LaniOcean.ink.withValues(alpha: 0.87),
        pageBuilder: (_, _, _) =>
            _ZoomViewer(images: widget.images, initialIndex: index),
      ),
    );
  }

  void _openVideoFull(String url) {
    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: true,
        barrierColor: LaniOcean.ink,
        pageBuilder: (_, _, _) => Scaffold(
          backgroundColor: LaniOcean.ink,
          body: SafeArea(
            child: Stack(
              children: [
                Center(
                  child: ProductVideoPlayer(
                    url: url,
                    aspectRatio: 9 / 16,
                    borderRadius: 0,
                    autoplay: true,
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: LaniSpringTap(
                    onTap: () => Navigator.pop(context),
                    child: CircleAvatar(
                      backgroundColor: LaniOcean.ink.withValues(alpha: 0.54),
                      child: Icon(
                        FLucideIcons.x,
                        color: Theme.of(context).colorScheme.onPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rawImages = widget.images.where((u) => u.trim().isNotEmpty).toList();
    final images = rawImages.isEmpty ? [''] : rawImages;
    // Keep the video slide even if decode fails so PDP counter/smoke can still reach it.
    final hasVideo = (widget.videoUrl ?? '').trim().isNotEmpty;
    // Product photo first; demo/source video is the last slide so PDP opens on real media.
    final slideCount = images.length + (hasVideo ? 1 : 0);
    final videoIndex = hasVideo ? slideCount - 1 : -1;
    final h = widget.height ?? MediaQuery.sizeOf(context).width * 0.9;

    void goToPage(int i) {
      final target = i.clamp(0, slideCount - 1);
      setState(() => _page = target);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_controller.hasClients) return;
        _controller.animateToPage(
          target,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      });
    }

    Widget imageSlide(int imageIndex) {
      final url = images[imageIndex];
      return url.isEmpty
          ? ColoredBox(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: Center(
                child: Icon(
                  FLucideIcons.shoppingBag,
                  size: 48,
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                ),
              ),
            )
          : GestureDetector(
              onTap: () => _openZoom(imageIndex),
              child: AppNetworkImage(
                url: url,
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
              ),
            );
    }

    return SizedBox(
      height: h,
      child: Stack(
        children: [
          // Force LTR so swipe-left always advances toward the video slide (ckb/ar RTL-safe).
          Directionality(
            textDirection: TextDirection.ltr,
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                return notification.metrics.axis == Axis.horizontal;
              },
              child: PageView.builder(
                key: ValueKey('${widget.videoUrl ?? ''}|${images.join('|')}'),
                controller: _controller,
                itemCount: slideCount,
                physics: const PageScrollPhysics(
                  parent: ClampingScrollPhysics(),
                ),
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (_, i) {
                  if (hasVideo && i == videoIndex) {
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        if (images.first.isNotEmpty) imageSlide(0),
                        ProductVideoPlayer(
                          key: ValueKey('video-${widget.videoUrl}'),
                          url: widget.videoUrl!,
                          aspectRatio: 1,
                          borderRadius: 0,
                          autoplay: _page == videoIndex,
                          showFullscreenHint: true,
                          onTap: () => _openVideoFull(widget.videoUrl!),
                        ),
                      ],
                    );
                  }
                  final imageIndex = i;
                  final child = imageSlide(imageIndex);
                  if (imageIndex == 0) {
                    return LaniHero(tag: widget.heroTag, child: child);
                  }
                  return child;
                },
              ),
            ),
          ),
          // Keep chrome clear of PDP back / share / favorite (top row).
          if (hasVideo)
            Positioned.directional(
              textDirection: Directionality.of(context),
              start: 12,
              bottom: 44,
              child: Semantics(
                label: 'open product video',
                button: true,
                onTap: () => goToPage(videoIndex),
                child: LaniSpringTap(
                  onTap: () => goToPage(videoIndex),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: LaniOcean.ink.withValues(alpha: 0.54),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          FLucideIcons.play,
                          color: Theme.of(context).colorScheme.onPrimary,
                          size: 14,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Video',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (slideCount > 1)
            Positioned(
              bottom: 12,
              left: 0,
              right: 0,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Container(
                      margin: const EdgeInsetsDirectional.only(end: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: LaniOcean.ink.withValues(alpha: 0.54),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        '${_page + 1} / $slideCount',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                  ...List.generate(slideCount, (i) {
                    final on = i == _page;
                    final isVideo = hasVideo && i == videoIndex;
                    final label = isVideo
                        ? 'gallery video slide'
                        : 'gallery slide ${i + 1}';
                    return Semantics(
                      label: label,
                      button: true,
                      selected: on,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => goToPage(i),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 8,
                          ),
                          child: AnimatedContainer(
                            duration: LaniMotion.fast,
                            curve: LaniMotion.easeOut,
                            width: on ? 18 : (isVideo ? 10 : 7),
                            height: 7,
                            decoration: BoxDecoration(
                              color: on
                                  ? LaniColors.primary
                                  : LaniOcean.onPrimary.withValues(alpha: 0.7),
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ZoomViewer extends StatefulWidget {
  const _ZoomViewer({required this.images, required this.initialIndex});

  final List<String> images;
  final int initialIndex;

  @override
  State<_ZoomViewer> createState() => _ZoomViewerState();
}

class _ZoomViewerState extends State<_ZoomViewer> {
  late final PageController _ctrl = PageController(
    initialPage: widget.initialIndex,
  );
  late int _page = widget.initialIndex;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.images.length;
    return Scaffold(
      backgroundColor: const Color(0xFF0B1220),
      body: SafeArea(
        child: Stack(
          children: [
            PageView.builder(
              controller: _ctrl,
              itemCount: total,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (_, i) {
                final url = widget.images[i];
                if (url.isEmpty) {
                  return Center(
                    child: Icon(
                      FLucideIcons.shoppingBag,
                      size: 48,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  );
                }
                return InteractiveViewer(
                  minScale: 1,
                  maxScale: 4,
                  child: Center(
                    child: AppNetworkImage(url: url, fit: BoxFit.contain),
                  ),
                );
              },
            ),
            if (total > 1)
              Positioned(
                top: 14,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: LaniOcean.ink.withValues(alpha: 0.54),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      '${_page + 1} / $total',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onPrimary,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ),
            Positioned(
              top: 8,
              right: 8,
              child: LaniSpringTap(
                onTap: () => Navigator.pop(context),
                child: CircleAvatar(
                  backgroundColor: LaniOcean.ink.withValues(alpha: 0.54),
                  child: Icon(
                    FLucideIcons.x,
                    color: Theme.of(context).colorScheme.onPrimary,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
