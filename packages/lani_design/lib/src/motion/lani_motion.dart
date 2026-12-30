import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:lani_design/src/glass/lani_apple_glass.dart';
import 'package:lani_design/src/motion/lani_springs.dart';
import 'package:lani_design/src/surfaces.dart';
import 'package:lani_design/src/tokens.dart';

/// Shared motion tokens — soft, fast, action-focused.
abstract final class LaniMotion {
  /// Soft, interruptible chrome — slightly longer so UI never feels snappy.
  static const Duration instant = Duration(milliseconds: 120);
  static const Duration fast = Duration(milliseconds: 220);
  static const Duration normal = Duration(milliseconds: 340);
  static const Duration slow = Duration(milliseconds: 520);

  /// Hero / featured entrances — intentionally bigger than chrome taps.
  static const Duration dramatic = Duration(milliseconds: 640);
  static const Duration epic = Duration(milliseconds: 820);

  static const Curve easeOut = Curves.easeOutCubic;
  static const Curve easeInOut = Curves.easeInOutCubic;
  static const Curve emphasized = Curves.easeOutBack;

  /// Same curve as [LaniCurves.fluidEase]. Pair with 150–280ms durations.
  static const Curve fluidEase = LaniCurves.fluidEase;

  /// About 280ms, critically damped. See [LaniSprings.liquidSpring].
  static LaniSpringPreset get liquidSpring => LaniSprings.liquidSpring;

  /// About 160ms, critically damped. See [LaniSprings.snappySpring].
  static LaniSpringPreset get snappySpring => LaniSprings.snappySpring;

  /// About 260ms, critically damped. See [LaniSprings.sheetSpring].
  static LaniSpringPreset get sheetSpring => LaniSprings.sheetSpring;

  // ── Telegram-calibrated timings (softened for iOS 26 glass) ───────────────

  /// Fragment push/pop (`ActionBarLayout`).
  static const Duration page = Duration(milliseconds: 200);

  /// Full-width left/right page + tab slides.
  static const Duration pageSlide = Duration(milliseconds: 300);

  /// Modal sheet open (`BottomSheet.openDuration`), paired with easeOutQuint.
  static const Duration sheetOpen = Duration(milliseconds: 460);

  /// Modal sheet dismiss, paired with easeOut.
  static const Duration sheetDismiss = Duration(milliseconds: 300);

  /// Finger-down press scale (`ScaleStateListAnimator`).
  static const Duration press = Duration(milliseconds: 100);

  /// Press release — springy settle without blocking rapid taps.
  static const Duration pressRelease = Duration(milliseconds: 280);

  /// List insert / move / change.
  static const Duration listItem = Duration(milliseconds: 300);

  /// Upper bound of positional list stagger (SVGator-like cascade).
  static const Duration listStaggerMax = Duration(milliseconds: 160);

  static void lightHaptic() => HapticFeedback.selectionClick();
  static void mediumHaptic() => HapticFeedback.lightImpact();

  /// Whether the platform asked for reduced motion.
  ///
  /// Decorative motion should collapse to a plain fade when true; motion that
  /// communicates spatial relationships should shorten rather than disappear.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}

/// Soft press scale for tappable surfaces (cards, tiles, chips).
///
/// GPU-cheap: single [Transform.scale] driven by one controller — no opacity
/// layer, no ImplicitlyAnimatedWidget rebuilds. Child is cached across frames.
class LaniTapScale extends StatefulWidget {
  const LaniTapScale({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.enabled = true,
    this.scale = LaniGesture.pressScale,
    this.haptic = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool enabled;
  final double scale;
  final bool haptic;

  @override
  State<LaniTapScale> createState() => _LaniTapScaleState();
}

class _LaniTapScaleState extends State<LaniTapScale>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _springTo(double target) {
    if (!widget.enabled) return;
    if (LaniMotion.reduced(context)) {
      _c.value = target;
      return;
    }
    _c.animateWith(
      SpringSimulation(LaniSprings.bouncy, _c.value, target, _c.velocity),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _springTo(widget.scale),
      onTapUp: (_) => _springTo(1),
      onTapCancel: () => _springTo(1),
      onTap: !widget.enabled
          ? null
          : () {
              if (widget.haptic) LaniMotion.lightHaptic();
              widget.onTap?.call();
            },
      onLongPress: !widget.enabled
          ? null
          : () {
              if (widget.haptic) LaniMotion.mediumHaptic();
              widget.onLongPress?.call();
            },
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) => Transform.scale(
          scale: _c.value.clamp(0.88, 1.06),
          alignment: Alignment.center,
          filterQuality: FilterQuality.low,
          child: child,
        ),
        child: widget.child,
      ),
    );
  }
}

/// Fade + slight rise when first shown (sheets, panels, empty states).
///
/// Soft by default — longer settle, tiny lift — so products / sections ease
/// in instead of popping.
class LaniFadeRise extends StatefulWidget {
  const LaniFadeRise({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = LaniMotion.slow,
    this.offset = 0.022,
  });

  final Widget child;
  final Duration delay;
  final Duration duration;
  final double offset;

  @override
  State<LaniFadeRise> createState() => _LaniFadeRiseState();
}

class _LaniFadeRiseState extends State<LaniFadeRise>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late final Animation<double> _opacity = CurvedAnimation(
    parent: _c,
    curve: LaniCurves.easeOutQuint,
  );
  late final Animation<Offset> _slide = Tween<Offset>(
    begin: Offset(0, widget.offset),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _c, curve: LaniCurves.easeOutQuint));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (LaniMotion.reduced(context)) {
        _c.value = 1;
        return;
      }
      if (widget.delay == Duration.zero) {
        _c.forward();
      } else {
        Future<void>.delayed(widget.delay, () {
          if (mounted) _c.forward();
        });
      }
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: RepaintBoundary(child: widget.child),
      ),
    );
  }
}

/// Stagger children with cascading fade-rise (lists / menu groups).
class LaniStagger extends StatelessWidget {
  const LaniStagger({
    super.key,
    required this.children,
    this.step = const Duration(milliseconds: 40),
    this.padding,
    this.crossAxisAlignment = CrossAxisAlignment.stretch,
  });

  final List<Widget> children;
  final Duration step;
  final EdgeInsetsGeometry? padding;
  final CrossAxisAlignment crossAxisAlignment;

  @override
  Widget build(BuildContext context) {
    final col = Column(
      crossAxisAlignment: crossAxisAlignment,
      children: [
        for (var i = 0; i < children.length; i++)
          LaniFadeRise(delay: step * i, child: children[i]),
      ],
    );
    if (padding == null) return col;
    return Padding(padding: padding!, child: col);
  }
}

/// Animated selection pill (OTP / filters).
class LaniSelectChip extends StatelessWidget {
  const LaniSelectChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.leading,
    this.enabled = true,
    this.expand = false,
    this.compact = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? leading;
  final bool enabled;
  final bool expand;

  /// Denser padding for horizontal filter rails (search / browse chips).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final onSelected = scheme.onSecondaryContainer;
    final onIdle = scheme.onSurface;
    final pad = compact
        ? const EdgeInsets.symmetric(horizontal: 14, vertical: 9)
        : const EdgeInsets.symmetric(horizontal: 14, vertical: 12);
    final fontSize = compact ? 13.5 : 15.0;
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      children: [
        if (leading != null) ...[
          IconTheme(
            data: IconThemeData(
              size: compact ? 16 : 18,
              color: selected ? onSelected : scheme.onSurfaceVariant,
            ),
            child: leading!,
          ),
          SizedBox(width: compact ? 8 : 10),
        ],
        // Avoid [Flexible] when width is unbounded (horizontal chip rails) —
        // it breaks Arabic/Kurdish shaping into isolated glyphs.
        Builder(
          builder: (context) {
            final rtl = Directionality.of(context) == TextDirection.rtl;
            final text = AnimatedDefaultTextStyle(
              duration: LaniMotion.fast,
              curve: LaniMotion.easeOut,
              style: DefaultTextStyle.of(context).style.copyWith(
                fontSize: fontSize,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected ? onSelected : onIdle,
                height: 1.3,
                letterSpacing: 0,
              ),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                // softWrap keeps Kurdish joining; chips size to content.
                softWrap: true,
                textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
              ),
            );
            if (!expand) return text;
            return Expanded(child: text);
          },
        ),
      ],
    );
    // Home market tabs use this chip. Skip glass when already inside a pane
    // (sheets / settings sections) so fresnel does not nest materials.
    if (LaniAppleGlass.paneAllowed(context)) {
      Widget glassChild = Padding(padding: pad, child: content);
      if (expand) {
        glassChild = SizedBox(width: double.infinity, child: glassChild);
      }
      return Semantics(
        button: true,
        selected: selected,
        enabled: enabled,
        label: label,
        child: LaniTapScale(
          enabled: enabled,
          onTap: onTap,
          child: LaniAppleGlassPane(
            borderRadius: LaniAppleGlass.capsule,
            tint: selected ? scheme.primary : null,
            interactive: enabled,
            child: glassChild,
          ),
        ),
      );
    }
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: label,
      child: LaniTapScale(
        enabled: enabled,
        onTap: onTap,
        child: AnimatedContainer(
          duration: LaniMotion.fast,
          curve: LaniMotion.easeOut,
          width: expand ? double.infinity : null,
          padding: pad,
          decoration: LaniSurfaces.chipM3(scheme, selected: selected),
          child: content,
        ),
      ),
    );
  }
}

/// Soft swap for FAB / status widgets.
Widget laniSwitchChild({
  required Widget child,
  required Object? switchKey,
  Duration duration = LaniMotion.normal,
}) {
  return AnimatedSwitcher(
    duration: duration,
    switchInCurve: LaniCurves.easeOutQuint,
    switchOutCurve: Curves.easeInCubic,
    layoutBuilder: (current, previous) {
      return Stack(
        alignment: Alignment.topCenter,
        children: [...previous, if (current != null) current],
      );
    },
    transitionBuilder: (c, anim) {
      final curved = CurvedAnimation(
        parent: anim,
        curve: LaniCurves.easeOutQuint,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.03),
            end: Offset.zero,
          ).animate(curved),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1).animate(curved),
            child: c,
          ),
        ),
      );
    },
    child: KeyedSubtree(key: ValueKey(switchKey), child: child),
  );
}

/// Pop-in: fade + scale + slight rise — for featured cards / heroes.
class LaniPopIn extends StatefulWidget {
  const LaniPopIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = LaniMotion.dramatic,
    this.beginScale = 0.86,
    this.offset = 0.06,
  });

  final Widget child;
  final Duration delay;
  final Duration duration;
  final double beginScale;
  final double offset;

  @override
  State<LaniPopIn> createState() => _LaniPopInState();
}

class _LaniPopInState extends State<LaniPopIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _c,
    curve: LaniMotion.emphasized,
  );
  late final Animation<double> _opacity = CurvedAnimation(
    parent: _c,
    curve: LaniMotion.easeOut,
  );
  late final Animation<Offset> _slide = Tween<Offset>(
    begin: Offset(0, widget.offset),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _c, curve: LaniMotion.easeOut));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (LaniMotion.reduced(context)) {
        _c.value = 1;
        return;
      }
      if (widget.delay == Duration.zero) {
        _c.forward();
      } else {
        Future<void>.delayed(widget.delay, () {
          if (mounted) _c.forward();
        });
      }
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Fade + slide only when beginScale ≈ 1 (sheet chrome). Full scale pop-in
    // for featured cards keeps ScaleTransition.
    final body = RepaintBoundary(child: widget.child);
    final slid = SlideTransition(position: _slide, child: body);
    if ((widget.beginScale - 1).abs() < 0.002) {
      return FadeTransition(opacity: _opacity, child: slid);
    }
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: ScaleTransition(
          scale: Tween<double>(
            begin: widget.beginScale,
            end: 1,
          ).animate(_curve),
          child: body,
        ),
      ),
    );
  }
}

/// Horizontal stagger for featured / deals rails.
class LaniStaggerRow extends StatelessWidget {
  const LaniStaggerRow({
    super.key,
    required this.children,
    this.step = const Duration(milliseconds: 55),
    this.height,
    this.padding,
    this.physics = const BouncingScrollPhysics(),
  });

  final List<Widget> children;
  final Duration step;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final ScrollPhysics physics;

  @override
  Widget build(BuildContext context) {
    final list = ListView.separated(
      scrollDirection: Axis.horizontal,
      physics: physics,
      padding: padding ?? EdgeInsets.zero,
      itemCount: children.length,
      separatorBuilder: (_, _) => const SizedBox(width: 12),
      itemBuilder: (_, i) => LaniPopIn(delay: step * i, child: children[i]),
    );
    if (height == null) return list;
    return SizedBox(height: height, child: list);
  }
}

/// Soft Ocean pulse behind featured headers / promo strips.
class LaniOceanPulse extends StatefulWidget {
  const LaniOceanPulse({
    super.key,
    required this.child,
    this.borderRadius = 20,
  });

  final Widget child;
  final double borderRadius;

  @override
  State<LaniOceanPulse> createState() => _LaniOceanPulseState();
}

class _LaniOceanPulseState extends State<LaniOceanPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final brandSoft = LaniBrandTokens.primarySoft;
    final brandSoft2 = LaniBrandTokens.primarySoft2;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(_c.value);
        return DecoratedBox(
          decoration: LaniSurfaces.card().copyWith(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                brandSoft.withValues(alpha: 0.55 + t * 0.35),
                brandSoft2.withValues(alpha: 0.35 + t * 0.25),
                LaniOcean.surface,
              ],
            ),
          ),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}
