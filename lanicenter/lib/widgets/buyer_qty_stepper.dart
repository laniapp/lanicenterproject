import 'package:flutter/material.dart';
import 'package:lanicenter/core/theme/app_theme.dart';

/// Quantity stepper for cart and the add-to-cart sheet.
///
/// Same chip as the design pack, with a short slide on the number so +/-
/// does not pop.
class BuyerQtyStepper extends StatelessWidget {
  const BuyerQtyStepper({
    super.key,
    required this.quantity,
    required this.onChanged,
    this.min = 0,
    this.max = 9999,
    this.onEdit,
    this.onMinusAtMin,
    this.enabled = true,
  });

  final int quantity;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;
  final VoidCallback? onEdit;
  final VoidCallback? onMinusAtMin;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final atMin = quantity <= min;
    VoidCallback? minusTap;
    if (enabled) {
      if (atMin) {
        minusTap = onMinusAtMin;
      } else {
        minusTap = () => onChanged((quantity - 1).clamp(min, max));
      }
    }
    final scheme = Theme.of(context).colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final move = reduced
        ? Duration.zero
        : const Duration(milliseconds: 220);
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Directionality(
      textDirection: TextDirection.ltr,
      child: DecoratedBox(
        decoration: LaniSurfaces.chipM3(scheme).copyWith(
          border: Border.all(
            color: const Color(0xFFFFFFFF).withValues(alpha: dark ? 0.16 : 0.96),
            width: 1,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _QtyBtn(icon: FLucideIcons.minus, onTap: minusTap),
              LaniTapScale(
                scale: 0.97,
                onTap: enabled ? onEdit : null,
                child: SizedBox(
                  width: 40,
                  height: 44,
                  child: ClipRect(
                    child: AnimatedSwitcher(
                      duration: move,
                      reverseDuration: move,
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      layoutBuilder: (current, previous) => Stack(
                        alignment: Alignment.center,
                        children: [...previous, ?current],
                      ),
                      transitionBuilder: (child, animation) {
                        return FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(0, 0.4),
                              end: Offset.zero,
                            ).animate(animation),
                            child: child,
                          ),
                        );
                      },
                      child: Text(
                        '$quantity',
                        key: ValueKey<int>(quantity),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          color: scheme.onSurface,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              _QtyBtn(
                icon: FLucideIcons.plus,
                onTap: !enabled || quantity >= max
                    ? null
                    : () => onChanged((quantity + 1).clamp(min, max)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QtyBtn extends StatelessWidget {
  const _QtyBtn({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LaniTapScale(
      scale: 0.97,
      onTap: onTap,
      child: SizedBox(
        width: 44,
        height: 44,
        child: Icon(
          icon,
          size: 16,
          color: onTap == null ? scheme.onSurfaceVariant : scheme.onSurface,
        ),
      ),
    );
  }
}
