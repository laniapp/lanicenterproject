import 'package:flutter/material.dart';
import 'package:lanicenter_supplier/core/constants/payment_assets.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';

class _LogoFrame {
  const _LogoFrame({
    required this.width,
    required this.height,
    required this.background,
    required this.padding,
    required this.radius,
  });

  final double width;
  final double height;
  final Color background;
  final EdgeInsets padding;
  final double radius;
}

/// Provider logo for promote checkout tiles (matches buyer).
class PaymentProviderLogo extends StatelessWidget {
  const PaymentProviderLogo({
    super.key,
    required this.providerId,
    this.size = 56,
    this.fallbackIcon,
  });

  final String providerId;
  final double size;
  final IconData? fallbackIcon;

  _LogoFrame _frame(String id) {
    final scale = size / 56;
    final radius = 12 * scale;
    switch (id) {
      case 'QI':
        return _LogoFrame(
          width: 58 * scale,
          height: 30 * scale,
          background: Colors.black,
          padding:
              EdgeInsets.symmetric(horizontal: 6 * scale, vertical: 4 * scale),
          radius: radius,
        );
      case 'ASIAPAY':
        return _LogoFrame(
          width: 74 * scale,
          height: 34 * scale,
          background: Colors.white,
          padding:
              EdgeInsets.symmetric(horizontal: 4 * scale, vertical: 6 * scale),
          radius: radius,
        );
      case 'ZAIN':
        return _LogoFrame(
          width: 58 * scale,
          height: 34 * scale,
          background: Colors.white,
          padding:
              EdgeInsets.symmetric(horizontal: 4 * scale, vertical: 5 * scale),
          radius: radius,
        );
      case 'FASTPAY':
        return _LogoFrame(
          width: size,
          height: size,
          background: const Color(0xFFFFF5F7),
          padding: EdgeInsets.all(9 * scale),
          radius: radius,
        );
      case 'FIB':
        return _LogoFrame(
          width: size,
          height: size,
          background: const Color(0xFFF0FDFA),
          padding: EdgeInsets.all(7 * scale),
          radius: radius,
        );
      case 'WALLET':
        return _LogoFrame(
          width: size,
          height: size,
          background: LaniColors.primarySoft,
          padding: EdgeInsets.all(10 * scale),
          radius: radius,
        );
      default:
        return _LogoFrame(
          width: size,
          height: size,
          background: const Color(0xFFF8FAFC),
          padding: EdgeInsets.all(8 * scale),
          radius: radius,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = providerId.toUpperCase();
    final asset = PaymentAssets.logoFor(id);
    if (asset == null) {
      return _fallback(id);
    }

    final frame = _frame(id);
    return Container(
      width: frame.width,
      height: frame.height,
      decoration: BoxDecoration(
        color: frame.background,
        borderRadius: BorderRadius.circular(frame.radius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      padding: frame.padding,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(frame.radius * 0.65),
        clipBehavior: Clip.antiAlias,
        child: Image.asset(
          asset,
          fit: BoxFit.contain,
          alignment: Alignment.center,
          filterQuality: FilterQuality.high,
          isAntiAlias: true,
          errorBuilder: (_, e, st) => _fallback(id, compact: true),
        ),
      ),
    );
  }

  Widget _fallback(String id, {bool compact = false}) {
    final frame = _frame(id);
    return Container(
      width: frame.width,
      height: frame.height,
      decoration: BoxDecoration(
        color: frame.background,
        borderRadius: BorderRadius.circular(frame.radius),
      ),
      alignment: Alignment.center,
      child: Icon(
        fallbackIcon ??
            (id == 'WALLET' ? FLucideIcons.landmark : FLucideIcons.wallet),
        size: compact ? size * 0.5 : size * 0.52,
        color: id == 'WALLET' ? LaniColors.primary : LaniColors.primary,
      ),
    );
  }
}
