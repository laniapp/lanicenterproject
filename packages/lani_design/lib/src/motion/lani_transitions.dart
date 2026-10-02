import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lani_design/src/motion/lani_back_swipe.dart';
import 'package:lani_design/src/motion/lani_motion.dart';
import 'package:lani_design/src/motion/lani_springs.dart';

/// Full-width horizontal page push/pop (slides left/right with RTL awareness).
///
/// Incoming page enters from the trailing edge; when covered, this page eases
/// toward the leading edge. Under reduced motion only a fade remains.
class LaniPageTransition extends StatelessWidget {
  const LaniPageTransition({
    super.key,
    required this.animation,
    required this.secondaryAnimation,
    required this.child,
  });

  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final curvedIn = CurvedAnimation(
      parent: animation,
      curve: LaniCurves.easeOutQuint,
      reverseCurve: LaniCurves.easeIn,
    );
    final curvedOut = CurvedAnimation(
      parent: secondaryAnimation,
      curve: LaniCurves.easeOutQuint,
      reverseCurve: LaniCurves.easeIn,
    );

    if (LaniMotion.reduced(context)) {
      return FadeTransition(opacity: curvedIn, child: child);
    }

    // LTR: push enters from the right (+1). RTL: enters from the left (−1).
    final dir = Directionality.of(context) == TextDirection.rtl ? -1.0 : 1.0;

    final incoming = Tween<Offset>(
      begin: Offset(dir, 0),
      end: Offset.zero,
    ).animate(curvedIn);

    final covered = Tween<Offset>(
      begin: Offset.zero,
      end: Offset(-dir * 0.28, 0),
    ).animate(curvedOut);

    // Paint canvas behind the slide so RTL/LTR tab+push never flash a black void.
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SlideTransition(
        position: covered,
        child: SlideTransition(position: incoming, child: child),
      ),
    );
  }
}

/// Shared push page for every Lani app's `go_router` config.
///
/// Wraps [child] in [LaniBackSwipe] so edge-drag pops like Telegram.
CustomTransitionPage<T> laniPushPage<T>({
  required LocalKey key,
  required Widget child,
  String? name,
  bool opaque = true,
  bool backSwipe = true,
}) {
  return CustomTransitionPage<T>(
    key: key,
    name: name,
    child: backSwipe ? LaniBackSwipe(child: child) : child,
    opaque: opaque,
    transitionDuration: LaniMotion.pageSlide,
    reverseTransitionDuration: LaniMotion.pageSlide,
    transitionsBuilder: (context, animation, secondaryAnimation, child) =>
        LaniPageTransition(
          animation: animation,
          secondaryAnimation: secondaryAnimation,
          child: child,
        ),
  );
}

/// Peer / tab destinations — same full horizontal slide as pushes.
///
/// Prefer [laniShellPage] for bottom-nav / rail bodies that already wrap with
/// [LaniTabSlideSwitch] or [LaniSlidingBranchStack] (avoids double animation).
CustomTransitionPage<T> laniFadePage<T>({
  required LocalKey key,
  required Widget child,
  String? name,
}) {
  return CustomTransitionPage<T>(
    key: key,
    name: name,
    child: child,
    transitionDuration: LaniMotion.pageSlide,
    reverseTransitionDuration: LaniMotion.pageSlide,
    transitionsBuilder: (context, animation, secondaryAnimation, child) =>
        LaniPageTransition(
          animation: animation,
          secondaryAnimation: secondaryAnimation,
          child: child,
        ),
  );
}

/// Shell tab / rail body — Navigator stays still; shell widgets own the slide.
NoTransitionPage<T> laniShellPage<T>({
  required LocalKey key,
  required Widget child,
  String? name,
}) {
  return NoTransitionPage<T>(key: key, name: name, child: child);
}

/// Material [PageRoute] transitions — used by [laniApplyMaterialChrome] so
/// leftover [MaterialPageRoute] pushes match go_router slides.
class LaniSlidePageTransitionsBuilder extends PageTransitionsBuilder {
  const LaniSlidePageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return LaniPageTransition(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      child: child,
    );
  }
}

/// Imperative [Navigator.push] with the same transition + back-swipe as
/// [laniPushPage] (barcode scanner, image editor, and other non-router flows).
Future<T?> laniNavigatorPush<T>(
  BuildContext context, {
  required Widget page,
  bool fullscreenDialog = false,
  bool rootNavigator = false,
}) {
  return Navigator.of(context, rootNavigator: rootNavigator).push<T>(
    PageRouteBuilder<T>(
      fullscreenDialog: fullscreenDialog,
      transitionDuration: LaniMotion.pageSlide,
      reverseTransitionDuration: LaniMotion.pageSlide,
      pageBuilder: (context, animation, secondaryAnimation) =>
          LaniBackSwipe(child: page),
      transitionsBuilder: (context, animation, secondaryAnimation, child) =>
          LaniPageTransition(
            animation: animation,
            secondaryAnimation: secondaryAnimation,
            child: child,
          ),
    ),
  );
}

/// Keeps every shell branch alive (like [IndexedStack]) while sliding the
/// active branch in from left/right when [currentIndex] changes.
class LaniSlidingBranchStack extends StatefulWidget {
  const LaniSlidingBranchStack({
    super.key,
    required this.currentIndex,
    required this.children,
  });

  final int currentIndex;
  final List<Widget> children;

  @override
  State<LaniSlidingBranchStack> createState() => _LaniSlidingBranchStackState();
}

class _LaniSlidingBranchStackState extends State<LaniSlidingBranchStack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  double _enterSign = 1;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: LaniMotion.pageSlide,
      value: 1,
    );
  }

  @override
  void didUpdateWidget(covariant LaniSlidingBranchStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex == widget.currentIndex) return;
    final rtl = Directionality.maybeOf(context) == TextDirection.rtl;
    final forward = widget.currentIndex > oldWidget.currentIndex;
    _enterSign = (forward ? 1.0 : -1.0) * (rtl ? -1.0 : 1.0);
    if (LaniMotion.reduced(context)) {
      _controller.value = 1;
    } else {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curved = CurvedAnimation(
      parent: _controller,
      curve: LaniCurves.easeOutQuint,
    );
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (var i = 0; i < widget.children.length; i++)
            Offstage(
              offstage: i != widget.currentIndex,
              child: TickerMode(
                enabled: i == widget.currentIndex,
                child: i == widget.currentIndex
                    ? SlideTransition(
                        position: Tween<Offset>(
                          begin: Offset(_enterSign, 0),
                          end: Offset.zero,
                        ).animate(curved),
                        child: widget.children[i],
                      )
                    : widget.children[i],
              ),
            ),
        ],
      ),
    );
  }
}

/// Wraps a shell [child] that is replaced on tab changes (non-indexed shells).
class LaniTabSlideSwitch extends StatefulWidget {
  const LaniTabSlideSwitch({
    super.key,
    required this.index,
    required this.child,
  });

  final int index;
  final Widget child;

  @override
  State<LaniTabSlideSwitch> createState() => _LaniTabSlideSwitchState();
}

class _LaniTabSlideSwitchState extends State<LaniTabSlideSwitch> {
  bool _forward = true;

  @override
  void didUpdateWidget(covariant LaniTabSlideSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _forward = widget.index >= oldWidget.index;
    }
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final enterFrom = (_forward ? 1.0 : -1.0) * (rtl ? -1.0 : 1.0);

    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: AnimatedSwitcher(
        duration: LaniMotion.pageSlide,
        switchInCurve: LaniCurves.easeOutQuint,
        switchOutCurve: LaniCurves.easeIn,
        layoutBuilder: (current, previous) => Stack(
          fit: StackFit.expand,
          children: [...previous, if (current != null) current],
        ),
        transitionBuilder: (child, animation) {
          if (LaniMotion.reduced(context)) {
            return FadeTransition(opacity: animation, child: child);
          }
          final keyVal = (child.key is ValueKey<int>)
              ? (child.key! as ValueKey<int>).value
              : widget.index;
          final incoming = keyVal == widget.index;
          final tween = Tween<Offset>(
            begin: Offset(incoming ? enterFrom : -enterFrom, 0),
            end: Offset.zero,
          );
          return ClipRect(
            child: SlideTransition(
              position: tween.animate(animation),
              child: child,
            ),
          );
        },
        child: KeyedSubtree(
          key: ValueKey<int>(widget.index),
          child: widget.child,
        ),
      ),
    );
  }
}
