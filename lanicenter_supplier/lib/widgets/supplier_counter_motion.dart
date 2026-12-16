import 'package:flutter/material.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/features/counter/counter.dart';

Duration _motionSpan(BuildContext context) {
  if (LaniMotion.reduced(context)) return Duration.zero;
  return LaniMotion.fast;
}

/// Cross-fade between counter body panes (open day, till, close).
class SupplierMotionPane extends StatelessWidget {
  const SupplierMotionPane({
    super.key,
    required this.paneKey,
    required this.child,
  });

  final Object paneKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: _motionSpan(context),
      switchInCurve: LaniMotion.easeOut,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) {
        return Stack(
          alignment: AlignmentDirectional.topCenter,
          children: [
            ...previous,
            ?current,
          ],
        );
      },
      transitionBuilder: (child, animation) {
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.03),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        );
      },
      child: KeyedSubtree(
        key: ValueKey(paneKey),
        child: child,
      ),
    );
  }
}

int supplierPendingSyncCount(CounterState counter) {
  return counter.sales.where((sale) => sale.status == 'queued').length;
}

/// Offline / queued-sale pill. Visibility is paint only; sync is unchanged.
class SupplierCounterSyncPill extends StatelessWidget {
  const SupplierCounterSyncPill({
    super.key,
    required this.visible,
    required this.label,
    this.syncing = false,
    this.count,
  });

  final bool visible;
  final String label;
  final bool syncing;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final pending = count;
    final shownCount = pending != null && pending > 0 ? pending : null;
    return AnimatedSwitcher(
      duration: _motionSpan(context),
      switchInCurve: LaniMotion.easeOut,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) {
        return Stack(
          alignment: AlignmentDirectional.topCenter,
          children: [
            ...previous,
            ?current,
          ],
        );
      },
      transitionBuilder: (child, animation) {
        return FadeTransition(
          opacity: animation,
          child: SizeTransition(
            sizeFactor: animation,
            alignment: AlignmentDirectional.topStart,
            child: child,
          ),
        );
      },
      child: visible
          ? _PillBody(
              key: const ValueKey('sync-pill'),
              label: label,
              countLabel: shownCount,
              syncing: syncing,
            )
          : const SizedBox(
              key: ValueKey('sync-pill-hidden'),
              width: double.infinity,
            ),
    );
  }
}

class _PillBody extends StatelessWidget {
  const _PillBody({
    super.key,
    required this.label,
    required this.countLabel,
    required this.syncing,
  });

  final String label;
  final int? countLabel;
  final bool syncing;

  @override
  Widget build(BuildContext context) {
    final shownCount = countLabel;
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 8),
      child: Align(
        alignment: AlignmentDirectional.center,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: LaniColors.primarySoft,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSwitcher(
                  duration: _motionSpan(context),
                  switchInCurve: LaniMotion.easeOut,
                  switchOutCurve: Curves.easeInCubic,
                  child: syncing
                      ? SizedBox(
                          key: const ValueKey('sync-spin'),
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: LaniColors.primary,
                          ),
                        )
                      : Icon(
                          key: const ValueKey('sync-cloud'),
                          FLucideIcons.cloudUpload,
                          size: 14,
                          color: LaniColors.primary,
                        ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    style: const TextStyle(
                      color: LaniColors.primary,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
                if (shownCount != null) ...[
                  const SizedBox(width: 8),
                  SupplierAnimatedQty(
                    qty: shownCount,
                    style: const TextStyle(
                      color: LaniColors.primary,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Fades a child in and out when [id] changes. The first paint stays still.
class SupplierMotionSwap extends StatefulWidget {
  const SupplierMotionSwap({
    super.key,
    required this.id,
    required this.child,
    this.slide = true,
    this.scale = false,
  });

  final Object id;
  final Widget child;
  final bool slide;
  final bool scale;

  @override
  State<SupplierMotionSwap> createState() => _SupplierMotionSwapState();
}

class _SupplierMotionSwapState extends State<SupplierMotionSwap> {
  var _armed = false;

  @override
  void didUpdateWidget(covariant SupplierMotionSwap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id) _armed = true;
  }

  @override
  Widget build(BuildContext context) {
    final duration = _armed ? _motionSpan(context) : Duration.zero;
    return AnimatedSwitcher(
      duration: duration,
      switchInCurve: LaniMotion.easeOut,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) {
        return Stack(
          alignment: AlignmentDirectional.topStart,
          children: [
            ...previous,
            ?current,
          ],
        );
      },
      transitionBuilder: (child, animation) {
        var current = child;
        if (widget.scale) {
          current = ScaleTransition(
            scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
            child: current,
          );
        }
        if (widget.slide) {
          current = SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.08),
              end: Offset.zero,
            ).animate(animation),
            child: current,
          );
        }
        return FadeTransition(opacity: animation, child: current);
      },
      child: KeyedSubtree(
        key: ValueKey(widget.id),
        child: widget.child,
      ),
    );
  }
}

/// Shows or hides [child] by fading and collapsing, instead of popping.
class SupplierMotionReveal extends StatelessWidget {
  const SupplierMotionReveal({
    super.key,
    required this.visible,
    required this.child,
  });

  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: _motionSpan(context),
      switchInCurve: LaniMotion.easeOut,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) {
        return Stack(
          alignment: AlignmentDirectional.topStart,
          children: [
            ...previous,
            ?current,
          ],
        );
      },
      transitionBuilder: (child, animation) {
        return FadeTransition(
          opacity: animation,
          child: SizeTransition(
            sizeFactor: animation,
            alignment: AlignmentDirectional.topStart,
            child: child,
          ),
        );
      },
      child: visible
          ? KeyedSubtree(key: const ValueKey('reveal-on'), child: child)
          : const SizedBox(
              key: ValueKey('reveal-off'),
              width: double.infinity,
            ),
    );
  }
}

/// Tabular money line. Later amounts ease in; the first paint does not.
class SupplierAnimatedMoneyText extends StatelessWidget {
  const SupplierAnimatedMoneyText({
    super.key,
    required this.text,
    required this.style,
    this.textAlign,
  });

  final String text;
  final TextStyle style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    return SupplierMotionSwap(
      id: text,
      child: Text(
        text,
        textAlign: textAlign,
        style: style.copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Quantity that scales when the count changes.
class SupplierAnimatedQty extends StatelessWidget {
  const SupplierAnimatedQty({
    super.key,
    required this.qty,
    this.style,
  });

  final int qty;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final base = (style ??
            const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 18,
            ))
        .copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    return SupplierMotionSwap(
      id: qty,
      slide: false,
      scale: true,
      child: Text('$qty', style: base),
    );
  }
}

/// Staggered dashboard tile. [value] cross-fades when the figure changes.
class SupplierDashboardStatTile extends StatelessWidget {
  const SupplierDashboardStatTile({
    super.key,
    required this.index,
    required this.child,
    this.value,
  });

  final int index;
  final Widget child;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final figure = value;
    final body = figure == null
        ? child
        : SupplierMotionSwap(id: figure, child: child);
    return LaniFadeRise(
      delay: Duration(milliseconds: 40 * index.clamp(0, 6)),
      duration: LaniMotion.fast,
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
        child: body,
      ),
    );
  }
}

/// Ticket rows fade and collapse in place. Children need stable keys.
class SupplierTicketList extends StatefulWidget {
  const SupplierTicketList({
    super.key,
    required this.children,
    required this.empty,
    this.padding = EdgeInsets.zero,
    this.gap = 8,
  });

  final List<Widget> children;
  final Widget empty;
  final EdgeInsetsGeometry padding;
  final double gap;

  @override
  State<SupplierTicketList> createState() => _SupplierTicketListState();
}

class _TicketRow {
  _TicketRow(this.id, this.child);

  final Key id;
  Widget child;
  bool show = true;
}

class _SupplierTicketListState extends State<SupplierTicketList> {
  final List<_TicketRow> _rows = [];

  @override
  void initState() {
    super.initState();
    _reconcile();
  }

  @override
  void didUpdateWidget(covariant SupplierTicketList oldWidget) {
    super.didUpdateWidget(oldWidget);
    _reconcile();
  }

  void _reconcile() {
    final next = <_TicketRow>[];
    final existing = <Key, _TicketRow>{for (final row in _rows) row.id: row};
    final used = <Key>{};
    for (final child in widget.children) {
      final key = child.key;
      if (key == null) continue;
      final row = existing[key];
      if (row == null) {
        next.add(_TicketRow(key, child));
      } else {
        row.child = child;
        row.show = true;
        next.add(row);
      }
      used.add(key);
    }
    for (final row in _rows) {
      if (used.contains(row.id)) continue;
      row.show = false;
      next.add(row);
    }
    _rows
      ..clear()
      ..addAll(next);
  }

  void _drop(Key id) {
    if (!mounted) return;
    setState(() {
      _rows.removeWhere((row) => row.id == id && !row.show);
    });
  }

  Widget _slot(_TicketRow row, double padTop) {
    return _TicketSlot(
      key: ValueKey(row.id),
      show: row.show,
      padTop: padTop,
      onExit: () => _drop(row.id),
      child: row.child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final showing = _rows.isNotEmpty;
    return AnimatedSwitcher(
      duration: _motionSpan(context),
      switchInCurve: LaniMotion.easeOut,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) {
        return Stack(
          fit: StackFit.expand,
          alignment: AlignmentDirectional.topCenter,
          children: [
            ...previous,
            ?current,
          ],
        );
      },
      transitionBuilder: (child, animation) {
        return FadeTransition(opacity: animation, child: child);
      },
      child: showing
          ? ListView(
              key: const ValueKey('ticket-lines'),
              padding: widget.padding,
              children: [
                for (var i = 0; i < _rows.length; i++)
                  _slot(_rows[i], i == 0 ? 0 : widget.gap),
              ],
            )
          : KeyedSubtree(
              key: const ValueKey('ticket-empty'),
              child: widget.empty,
            ),
    );
  }
}

class _TicketSlot extends StatefulWidget {
  const _TicketSlot({
    super.key,
    required this.show,
    required this.padTop,
    required this.onExit,
    required this.child,
  });

  final bool show;
  final double padTop;
  final VoidCallback onExit;
  final Widget child;

  @override
  State<_TicketSlot> createState() => _TicketSlotState();
}

class _TicketSlotState extends State<_TicketSlot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: LaniMotion.fast,
  );
  late final CurvedAnimation _curve = CurvedAnimation(
    parent: _controller,
    curve: LaniMotion.easeOut,
  );
  var _started = false;
  var _token = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (LaniMotion.reduced(context)) {
      _controller.duration = Duration.zero;
      _controller.value = widget.show ? 1 : 0;
      if (!widget.show) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onExit();
        });
      }
      return;
    }
    if (widget.show) _controller.forward();
  }

  @override
  void didUpdateWidget(covariant _TicketSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.show == widget.show) return;
    _play(widget.show);
  }

  void _play(bool show) {
    final token = ++_token;
    if (LaniMotion.reduced(context)) {
      _controller.value = show ? 1 : 0;
      if (!show) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && token == _token && !widget.show) widget.onExit();
        });
      }
      return;
    }
    if (show) {
      _controller.forward();
      return;
    }
    _controller.reverse().whenComplete(() {
      if (!mounted || token != _token || widget.show) return;
      widget.onExit();
    });
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _curve,
      child: SizeTransition(
        sizeFactor: _curve,
        alignment: AlignmentDirectional.topStart,
        child: Padding(
          padding: EdgeInsetsDirectional.only(top: widget.padTop),
          child: widget.child,
        ),
      ),
    );
  }
}
