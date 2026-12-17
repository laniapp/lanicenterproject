import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';

/// Ease a register dialog or sheet. Sale math stays with the caller.
///
/// Matches the exchange-rate board: fade plus a small settle, on
/// [LaniMotion.fast] and [LaniMotion.easeOut] (220ms, easeOutCubic).
Future<T?> showPosEaseDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  bool sheet = false,
}) {
  final reduced = LaniMotion.reduced(context);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black54,
    transitionDuration: reduced ? const Duration(milliseconds: 1) : LaniMotion.fast,
    pageBuilder: (ctx, _, __) => builder(ctx),
    transitionBuilder: (ctx, animation, _, child) {
      return _PosRouteEase(
        animation: animation,
        sheet: sheet,
        child: child,
      );
    },
  );
}

class _PosRouteEase extends StatefulWidget {
  const _PosRouteEase({
    required this.animation,
    required this.sheet,
    required this.child,
  });

  final Animation<double> animation;
  final bool sheet;
  final Widget child;

  @override
  State<_PosRouteEase> createState() => _PosRouteEaseState();
}

class _PosRouteEaseState extends State<_PosRouteEase> {
  late final CurvedAnimation _curve = CurvedAnimation(
    parent: widget.animation,
    curve: LaniMotion.easeOut,
    reverseCurve: Curves.easeInCubic,
  );

  @override
  void dispose() {
    _curve.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motion = AnimatedBuilder(
      animation: _curve,
      builder: (context, child) {
        final t = _curve.value;
        if (widget.sheet) {
          return Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset(0, (1 - t) * 80),
              child: child,
            ),
          );
        }
        return Opacity(
          opacity: t,
          child: Transform.scale(
            scale: 0.96 + (0.04 * t),
            alignment: Alignment.center,
            child: child,
          ),
        );
      },
      child: widget.child,
    );
    return SafeArea(
      child: widget.sheet
          ? Align(alignment: Alignment.bottomCenter, child: motion)
          : motion,
    );
  }
}

/// One-shot fade and slight rise. [skip] shows [child] immediately.
class PosEaseIn extends StatefulWidget {
  const PosEaseIn({
    super.key,
    required this.child,
    this.skip = false,
    this.delay = Duration.zero,
    this.onSettled,
  });

  final Widget child;
  final bool skip;
  final Duration delay;
  final VoidCallback? onSettled;

  @override
  State<PosEaseIn> createState() => _PosEaseInState();
}

class _PosEaseInState extends State<PosEaseIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: LaniMotion.fast,
    value: widget.skip ? 1 : 0,
  );

  @override
  void initState() {
    super.initState();
    if (widget.skip) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _play());
  }

  Future<void> _play() async {
    if (!mounted) return;
    if (LaniMotion.reduced(context)) {
      _c.value = 1;
      widget.onSettled?.call();
      return;
    }
    if (widget.delay > Duration.zero) {
      await Future<void>.delayed(widget.delay);
      if (!mounted) return;
    }
    await _c.forward();
    if (!mounted) return;
    widget.onSettled?.call();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = LaniMotion.easeOut.transform(_c.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * 6),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// Fade a changing amount or quantity. The value itself is not computed here.
class PosCountSwap extends StatelessWidget {
  const PosCountSwap({
    super.key,
    required this.value,
    required this.child,
  });

  final Object value;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduced = LaniMotion.reduced(context);
    return AnimatedSwitcher(
      duration: reduced ? const Duration(milliseconds: 1) : LaniMotion.fast,
      switchInCurve: LaniMotion.easeOut,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) {
        return Stack(
          alignment: Alignment.center,
          children: [
            ...previous,
            if (current != null) current,
          ],
        );
      },
      transitionBuilder: (child, animation) {
        return FadeTransition(
          opacity: animation,
          child: child,
        );
      },
      child: KeyedSubtree(
        key: ValueKey<Object>(value),
        child: child,
      ),
    );
  }
}

TextStyle posTabular(TextStyle? style) {
  return (style ?? const TextStyle()).copyWith(
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

/// Receipt lines ease in when their id appears and ease out when it leaves.
///
/// Quantity and price changes update the existing row. They do not reinsert it.
class PosReceiptMotionList<T> extends StatefulWidget {
  const PosReceiptMotionList({
    super.key,
    required this.items,
    required this.idOf,
    required this.itemBuilder,
    this.empty,
    this.padding,
  });

  final List<T> items;
  final String Function(T item) idOf;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final Widget? empty;
  final EdgeInsetsGeometry? padding;

  @override
  State<PosReceiptMotionList<T>> createState() => _PosReceiptMotionListState<T>();
}

class _Slot<T> {
  _Slot(this.id, this.item);

  final String id;
  T item;
  bool removing = false;
}

class _PosReceiptMotionListState<T> extends State<PosReceiptMotionList<T>> {
  late List<_Slot<T>> _slots;

  @override
  void initState() {
    super.initState();
    _slots = [
      for (final item in widget.items) _Slot<T>(widget.idOf(item), item),
    ];
  }

  @override
  void didUpdateWidget(covariant PosReceiptMotionList<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    _reconcile();
  }

  void _reconcile() {
    final nextIds = <String>{};
    final oldById = <String, _Slot<T>>{
      for (final slot in _slots) slot.id: slot,
    };
    final rebuilt = <_Slot<T>>[];

    for (final item in widget.items) {
      final id = widget.idOf(item);
      nextIds.add(id);
      final existing = oldById[id];
      if (existing != null) {
        existing.item = item;
        existing.removing = false;
        rebuilt.add(existing);
      } else {
        rebuilt.add(_Slot<T>(id, item));
      }
    }

    for (var i = 0; i < _slots.length; i++) {
      final slot = _slots[i];
      if (nextIds.contains(slot.id)) continue;
      slot.removing = true;
      var at = i;
      if (at > rebuilt.length) at = rebuilt.length;
      rebuilt.insert(at, slot);
    }

    _slots = rebuilt;
  }

  void _drop(String id) {
    if (!mounted) return;
    var drop = false;
    for (final slot in _slots) {
      if (slot.id == id && slot.removing) {
        drop = true;
        break;
      }
    }
    if (!drop) return;
    setState(() {
      _slots.removeWhere((slot) => slot.id == id && slot.removing);
    });
  }

  @override
  Widget build(BuildContext context) {
    final empty = widget.empty;
    return Stack(
      children: [
        if (widget.items.isEmpty && empty != null)
          Positioned.fill(
            child: PosEaseIn(child: empty),
          ),
        ListView.builder(
          padding: widget.padding,
          itemCount: _slots.length,
          findChildIndexCallback: (key) {
            if (key is! ValueKey<String>) return null;
            for (var i = 0; i < _slots.length; i++) {
              if (_slots[i].id == key.value) return i;
            }
            return null;
          },
          itemBuilder: (context, index) {
            final slot = _slots[index];
            return _PosReceiptRow(
              key: ValueKey<String>(slot.id),
              removing: slot.removing,
              onRemoved: () => _drop(slot.id),
              child: IgnorePointer(
                ignoring: slot.removing,
                child: widget.itemBuilder(context, slot.item),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _PosReceiptRow extends StatefulWidget {
  const _PosReceiptRow({
    super.key,
    required this.removing,
    required this.onRemoved,
    required this.child,
  });

  final bool removing;
  final VoidCallback onRemoved;
  final Widget child;

  @override
  State<_PosReceiptRow> createState() => _PosReceiptRowState();
}

class _PosReceiptRowState extends State<_PosReceiptRow> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: LaniMotion.fast,
  );
  late final CurvedAnimation _curve = CurvedAnimation(
    parent: _c,
    curve: LaniMotion.easeOut,
    reverseCurve: Curves.easeInCubic,
  );

  @override
  void initState() {
    super.initState();
    _c.addStatusListener(_onStatus);
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && widget.removing) {
      widget.onRemoved();
    }
  }

  void _dropAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.removing) return;
      widget.onRemoved();
    });
  }

  void _sync() {
    if (!mounted) return;
    if (LaniMotion.reduced(context)) {
      _c.value = widget.removing ? 0 : 1;
      if (widget.removing) _dropAfterFrame();
      return;
    }
    if (widget.removing) {
      if (_c.value == 0) {
        _dropAfterFrame();
        return;
      }
      _c.reverse();
      return;
    }
    if (_c.value < 1) _c.forward();
  }

  @override
  void didUpdateWidget(covariant _PosReceiptRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.removing == oldWidget.removing) return;
    _sync();
  }

  @override
  void dispose() {
    _c.removeStatusListener(_onStatus);
    _curve.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: AnimatedBuilder(
        animation: _curve,
        builder: (context, child) {
          final t = _curve.value.clamp(0.0, 1.0);
          return Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset(0, (1 - t) * 8),
              child: child,
            ),
          );
        },
        child: widget.child,
      ),
    );
  }
}
