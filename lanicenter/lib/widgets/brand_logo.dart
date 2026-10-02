// File: lib/widgets/brand_logo.dart
import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';
import 'package:lanicenter/core/constants/brand_assets.dart';

bool _isDark(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;

/// Exact v1 Customer mark — ocean blue tile, or app-tile when [asAppIcon].
class BrandMark extends StatelessWidget {
  const BrandMark({
    super.key,
    this.size = 32,
    this.radius = 8,
    this.asAppIcon = false,
  });

  final double size;
  final double radius;

  /// Use the polished ink squircle (splash / intro / lock gate).
  final bool asAppIcon;

  @override
  Widget build(BuildContext context) {
    final dark = _isDark(context);
    final String asset;
    if (asAppIcon) {
      asset = BrandAssets.appIcon;
    } else if (size <= 40) {
      asset = dark ? BrandAssets.markSmOnDark : BrandAssets.markSm;
    } else {
      asset = dark ? BrandAssets.markOnDark : BrandAssets.mark;
    }
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final px = (size * dpr).round();
    final image = Image.asset(
      asset,
      width: size,
      height: size,
      cacheWidth: px,
      cacheHeight: px,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) =>
          Icon(FLucideIcons.house, size: size * 0.7),
    );
    // Only clip the ink squircle; transparent marks must not be cropped.
    if (asAppIcon) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.22),
        child: SizedBox(width: size, height: size, child: image),
      );
    }
    return SizedBox(width: size, height: size, child: image);
  }
}

/// Default guest profile picture — LM on light, DM on dark.
class GuestAvatar extends StatelessWidget {
  const GuestAvatar({super.key, this.size = 56});

  final double size;

  @override
  Widget build(BuildContext context) {
    final asset = _isDark(context)
        ? BrandAssets.guestAvatarDm
        : BrandAssets.guestAvatarLm;
    return ClipOval(
      child: Container(
        width: size,
        height: size,
        color: _isDark(context)
            ? LaniOcean.darkSurface
            : LaniOcean.canvas,
        padding: EdgeInsets.all(size * 0.12),
        child: Image.asset(
          asset,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
          isAntiAlias: true,
          errorBuilder: (_, _, _) =>
              Icon(FLucideIcons.user, size: size * 0.55),
        ),
      ),
    );
  }
}

/// Full logo with name — blue chip + white type (canonical watermark).
class BrandWordmark extends StatelessWidget {
  const BrandWordmark({super.key, this.height = 40, this.maxWidth = 220});

  final double height;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return LaniBrandWordmark(
      height: height,
      maxWidth: maxWidth,
      brand: LaniAppBrand.buyer,
      color: LaniOcean.primary,
      label: 'Lani Center',
    );
  }
}

/// Header lockup = the same blue-chip [BrandWordmark] watermark everywhere.
class LaniBrandLockup extends StatelessWidget {
  const LaniBrandLockup({
    super.key,
    this.markSize = 28,
    this.wordmarkHeight = 32,
    this.gap = 8,
  });

  /// Unused — kept for call-site compatibility.
  final double markSize;
  final double wordmarkHeight;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return BrandWordmark(height: wordmarkHeight, maxWidth: 200);
  }
}

/// @deprecated Use [LaniBrandLockup] / [BrandWordmark].
typedef MockupBrandLockup = LaniBrandLockup;
