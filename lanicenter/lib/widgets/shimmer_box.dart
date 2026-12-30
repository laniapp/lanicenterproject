// File: lib/widgets/shimmer_box.dart
import 'package:flutter/material.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/responsive.dart';
import 'package:shimmer/shimmer.dart';

class ShimmerBox extends StatelessWidget {
  const ShimmerBox({
    super.key,
    this.height = 16,
    this.width,
    this.radius = AppTheme.radiusSm,
  });

  final double height;
  final double? width;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final base = scheme.brightness == Brightness.dark
        ? LaniOcean.darkShimmer
        : LaniOcean.shimmer;
    final reduced = LaniMotion.reduced(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = width ??
            (constraints.maxWidth.isFinite ? constraints.maxWidth : 120.0);
        final h = height.isFinite
            ? height
            : (constraints.maxHeight.isFinite ? constraints.maxHeight : 16.0);
        final block = SizedBox(
          height: h,
          width: w,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: base,
              borderRadius: BorderRadius.circular(radius),
            ),
          ),
        );
        if (reduced) return block;
        return Shimmer.fromColors(
          baseColor: base,
          highlightColor: scheme.surfaceContainerLowest,
          direction: Directionality.of(context) == TextDirection.rtl
              ? ShimmerDirection.rtl
              : ShimmerDirection.ltr,
          child: block,
        );
      },
    );
  }
}

/// Soft page placeholder — prefer over full-screen spinners.
class PageSkeleton extends StatelessWidget {
  const PageSkeleton({
    super.key,
    this.padding = const EdgeInsets.all(16),
    this.lines = 6,
  });

  final EdgeInsetsGeometry padding;
  final int lines;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: ListView(
        padding: padding,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          const ShimmerBox(height: 22, width: 160, radius: 10),
          const SizedBox(height: 16),
          const ShimmerBox(height: 120, radius: 16),
          const SizedBox(height: 16),
          for (var i = 0; i < lines; i++) ...[
            ShimmerBox(
              height: i.isEven ? 56 : 72,
              radius: 14,
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

/// Compact strip skeleton (home rails, cards).
class RailSkeleton extends StatelessWidget {
  const RailSkeleton({
    super.key,
    this.height = 72,
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 4),
  });

  final double height;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: ShimmerBox(height: height, radius: LaniSpace.radiusMd),
    );
  }
}

/// Tiny inline busy mark for load-more / button states (not a full-screen wipe).
class SoftBusyDot extends StatelessWidget {
  const SoftBusyDot({super.key, this.size = 22});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: FCircularProgress(size: .sm),
    );
  }
}

class ProductGridShimmer extends StatelessWidget {
  const ProductGridShimmer({super.key, required this.columns});

  final int columns;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      primary: false,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: columns * 3,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: Responsive.gridAspect(context),
      ),
      itemBuilder: (_, _) => const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ShimmerBox(
              height: double.infinity,
              radius: LaniSpace.radiusMd,
            ),
          ),
          SizedBox(height: 10),
          ShimmerBox(height: 14, width: 120),
          SizedBox(height: 6),
          ShimmerBox(height: 14, width: 80),
        ],
      ),
    );
  }
}
