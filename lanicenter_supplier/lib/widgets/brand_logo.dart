import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';
import 'package:lanicenter_supplier/core/constants/brand_assets.dart';

bool _isDark(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;

/// Supplier mark — green brand tile (never buyer Ocean PNGs).
class BrandMark extends StatelessWidget {
  const BrandMark({
    super.key,
    this.size = 32,
    this.radius = 8,
    this.asAppIcon = false,
  });

  final double size;
  final double radius;
  final bool asAppIcon;

  @override
  Widget build(BuildContext context) {
    final rx = asAppIcon ? size * 0.22 : radius;
    return LaniBrandMark(
      size: size,
      brand: LaniAppBrand.supplier,
      color: LaniSupplier.primary,
      radius: rx,
    );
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
            ? const Color(0xFF1A1A1A)
            : const Color(0xFFF2F2F2),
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

/// Full logo with name — supplier green chip + white type.
class BrandWordmark extends StatelessWidget {
  const BrandWordmark({super.key, this.height = 40, this.maxWidth = 220});

  final double height;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return LaniBrandWordmark(
      height: height,
      maxWidth: maxWidth,
      brand: LaniAppBrand.supplier,
      color: LaniSupplier.primary,
    );
  }
}
