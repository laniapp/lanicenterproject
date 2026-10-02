import 'package:flutter/widgets.dart';
import 'package:lottie/lottie.dart';

import 'package:lani_design/src/tokens.dart';

/// Bundled e-commerce Lottie assets (self-hosted under this package).
enum LaniLottieAsset {
  emptyCart('assets/lottie/empty_cart.json', tint: true),
  emptyOrders('assets/lottie/empty_orders.json', tint: false),
  emptyBox('assets/lottie/empty_box.json', tint: false),
  emptySearch('assets/lottie/empty_search.json', tint: true),
  emptyResults('assets/lottie/empty_results.json', tint: false),
  delivery('assets/lottie/delivery.json', tint: false),
  wishlist('assets/lottie/wishlist.json', tint: false),
  success('assets/lottie/success.json', tint: true),
  confetti('assets/lottie/confetti.json', tint: true),
  document('assets/lottie/document.json', tint: true);

  const LaniLottieAsset(this.relativePath, {required this.tint});

  final String relativePath;

  /// When true, apply Ocean primary as a monochrome tint (outline icons).
  final bool tint;

  /// Package-qualified path for [Lottie.asset] / [AssetImage].
  String get packagePath => 'packages/lani_design/$relativePath';
}

/// Looping Lottie from [LaniLottieAsset], sized for empty/success moments.
class LaniLottie extends StatelessWidget {
  const LaniLottie({
    super.key,
    required this.asset,
    this.size = 140,
    this.repeat = true,
  });

  final LaniLottieAsset asset;
  final double size;
  final bool repeat;

  @override
  Widget build(BuildContext context) {
    Widget child = Lottie.asset(
      asset.relativePath,
      package: 'lani_design',
      width: size,
      height: size,
      fit: BoxFit.contain,
      repeat: repeat,
      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
    );
    if (asset.tint) {
      child = ColorFiltered(
        colorFilter: ColorFilter.mode(
          LaniBrandTokens.primary,
          BlendMode.srcATop,
        ),
        child: child,
      );
    }
    return child;
  }
}
