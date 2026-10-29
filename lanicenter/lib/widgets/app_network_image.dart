// File: lib/widgets/app_network_image.dart
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/network_image_headers.dart';
import 'package:shimmer/shimmer.dart';

/// Consistent product/store image — shimmer → soft fade-in, no hard pop.
class AppNetworkImage extends StatelessWidget {
  const AppNetworkImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.borderRadius,
    this.memCacheWidth,
  });

  final String? url;
  final BoxFit fit;
  final double? width;
  final double? height;
  final BorderRadius? borderRadius;
  final int? memCacheWidth;

  static const Duration _fadeIn = Duration(milliseconds: 520);
  static const Duration _fadeOut = Duration(milliseconds: 180);

  @override
  Widget build(BuildContext context) {
    final src = (url ?? '').trim();
    final headers = networkImageHeadersFor(src);
    final child = src.isEmpty
        ? _fallback(context)
        : CachedNetworkImage(
            imageUrl: src,
            httpHeaders: headers.isEmpty ? null : headers,
            fit: fit,
            width: width,
            height: height,
            memCacheWidth: memCacheWidth,
            fadeInDuration: _fadeIn,
            fadeOutDuration: _fadeOut,
            fadeInCurve: Curves.easeOutCubic,
            fadeOutCurve: Curves.easeOut,
            placeholder: (_, _) {
              final scheme = Theme.of(context).colorScheme;
              return Shimmer.fromColors(
                baseColor: scheme.surfaceContainerHighest,
                highlightColor: scheme.surfaceContainerLowest,
                child: Container(color: scheme.surfaceContainerHighest),
              );
            },
            errorWidget: (_, _, _) => _fallback(context),
          );

    if (borderRadius != null) {
      return ClipRRect(borderRadius: borderRadius!, child: child);
    }
    return child;
  }

  Widget _fallback(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: width,
      height: height,
      color: scheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(
        FLucideIcons.shoppingBag,
        color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
        size: 32,
      ),
    );
  }
}
