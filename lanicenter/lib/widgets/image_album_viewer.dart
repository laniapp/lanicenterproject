// File: lib/widgets/image_album_viewer.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/widgets/app_network_image.dart';
class AlbumImage {
  const AlbumImage({
    required this.url,
    this.title,
    this.subtitle,
  });

  final String url;
  final String? title;
  final String? subtitle;
}

/// Opens a modern fullscreen swipeable album (pinch-zoom, captions, page index).
Future<void> openImageAlbum(
  BuildContext context, {
  required List<AlbumImage> images,
  int initialIndex = 0,
}) {
  final items = images.where((e) => e.url.trim().isNotEmpty).toList();
  if (items.isEmpty) return Future.value();
  final start = initialIndex.clamp(0, items.length - 1);
  // rootNavigator: escape modal bottom sheets (avoids Hero/dependents crashes).
  return Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder<void>(
      opaque: true,
      barrierColor: LaniOcean.ink,
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, _, _) => ImageAlbumViewer(
        images: items,
        initialIndex: start,
      ),
      transitionsBuilder: (_, anim, _, child) {
        return FadeTransition(
          opacity: CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
          child: child,
        );
      },
    ),
  );
}

class ImageAlbumViewer extends StatefulWidget {
  const ImageAlbumViewer({
    super.key,
    required this.images,
    this.initialIndex = 0,
  });

  final List<AlbumImage> images;
  final int initialIndex;

  @override
  State<ImageAlbumViewer> createState() => _ImageAlbumViewerState();
}

class _ImageAlbumViewerState extends State<ImageAlbumViewer> {
  late final PageController _page =
      PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;
  bool _chromeVisible = true;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  void _toggleChrome() {
    HapticFeedback.selectionClick();
    setState(() => _chromeVisible = !_chromeVisible);
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.images[_index];
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: LaniOcean.darkCanvas,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, -0.2),
                  radius: 1.15,
                  colors: [
                    LaniOcean.darkSurface,
                    LaniOcean.darkCanvas,
                  ],
                ),
              ),
            ),
            PageView.builder(
              controller: _page,
              itemCount: widget.images.length,
              onPageChanged: (i) {
                if (!mounted) return;
                setState(() => _index = i);
              },
              itemBuilder: (_, i) {
                final img = widget.images[i];
                return GestureDetector(
                  onTap: _toggleChrome,
                  behavior: HitTestBehavior.opaque,
                  child: InteractiveViewer(
                    minScale: 1,
                    maxScale: 5,
                    child: Center(
                      child: AppNetworkImage(
                        url: img.url,
                        fit: BoxFit.contain,
                        width: double.infinity,
                        height: double.infinity,
                      ),
                    ),
                  ),
                );
              },
            ),
            AnimatedOpacity(
              opacity: _chromeVisible ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: IgnorePointer(
                ignoring: !_chromeVisible,
                child: Stack(
                  children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: Container(
                        padding: EdgeInsets.fromLTRB(8, top + 4, 8, 16),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              LaniOcean.ink.withValues(alpha: 0.8),
                              LaniOcean.ink.withValues(alpha: 0),
                            ],
                          ),
                        ),
                        child: Row(
                          children: [
                            LaniBarIcon(
                              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                              icon: FLucideIcons.x,
                              color: Theme.of(context).colorScheme.onPrimary,
                              onTap: () => Navigator.of(context).maybePop(),
                            ),
                            const Spacer(),
                            Directionality(
                              textDirection: TextDirection.ltr,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: LaniOcean.onPrimary.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(
                                    color: LaniOcean.onPrimary.withValues(alpha: 0.16),
                                  ),
                                ),
                                child: Text(
                                  '${_index + 1} / ${widget.images.length}',
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.onPrimary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: EdgeInsets.fromLTRB(20, 28, 20, bottom + 20),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [
                              LaniOcean.ink.withValues(alpha: 0.9),
                              LaniOcean.ink.withValues(alpha: 0),
                            ],
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (widget.images.length > 1)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 14),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: List.generate(
                                    widget.images.length.clamp(0, 24),
                                    (i) {
                                      final on = i == _index;
                                      return AnimatedContainer(
                                        duration: const Duration(
                                          milliseconds: 220,
                                        ),
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: 3,
                                        ),
                                        width: on ? 20 : 6,
                                        height: 6,
                                        decoration: BoxDecoration(
                                          color: on
                                              ? LaniColors.accent
                                              : LaniOcean.onPrimary
                                                  .withValues(alpha: 0.38),
                                          borderRadius:
                                              BorderRadius.circular(99),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                            if ((item.title ?? '').isNotEmpty)
                              Text(
                                item.title!,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.onPrimary,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 17,
                                  height: 1.25,
                                ),
                              ),
                            if ((item.subtitle ?? '').isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                item.subtitle!,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: LaniOcean.onPrimary
                                      .withValues(alpha: 0.72),
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
