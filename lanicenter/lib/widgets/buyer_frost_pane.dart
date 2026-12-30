import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:lanicenter/core/theme/app_theme.dart';

/// Light frost for buyer chrome.
///
/// Blur, a 1px white specular rim, and the pack's soft shadow. The fill stays
/// white so it stays lighter than the canvas. Older phones get the same pane
/// with the blur omitted when the platform asks for reduced motion.
class BuyerFrostPane extends StatelessWidget {
  const BuyerFrostPane({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(999)),
    this.blur = true,
    this.padding,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final bool blur;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fill = dark
        ? LaniOcean.darkSurface.withValues(alpha: 0.88)
        : const Color(0xE6FFFFFF);
    final rim = Colors.white.withValues(alpha: dark ? 0.16 : 0.96);
    final reduced = LaniMotion.reduced(context);
    Widget body = DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: borderRadius,
        border: Border.all(color: rim, width: 1),
        boxShadow: LaniSurfaces.elevationSoft,
      ),
      child: padding == null ? child : Padding(padding: padding!, child: child),
    );
    if (blur && !reduced) {
      body = BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: body,
      );
    }
    return ClipRRect(borderRadius: borderRadius, child: body);
  }
}

/// Fade and a short rise when a value changes, with the reverse on the way out.
class BuyerSwap extends StatelessWidget {
  const BuyerSwap({
    super.key,
    required this.swapKey,
    required this.child,
    this.alignment = AlignmentDirectional.centerStart,
  });

  final Object swapKey;
  final Widget child;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final reduced = LaniMotion.reduced(context);
    final duration = reduced
        ? Duration.zero
        : const Duration(milliseconds: 220);
    return ClipRect(
      child: AnimatedSwitcher(
        duration: duration,
        reverseDuration: duration,
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        layoutBuilder: (current, previous) => Stack(
          alignment: alignment,
          children: [...previous, ?current],
        ),
        transitionBuilder: (child, animation) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.28),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
        child: KeyedSubtree(key: ValueKey<Object>(swapKey), child: child),
      ),
    );
  }
}
