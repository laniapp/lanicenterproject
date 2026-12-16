import 'package:flutter/material.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/features/counter/counter.dart';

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
      duration: LaniMotion.fast,
      switchInCurve: LaniMotion.easeOut,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        final curved = CurvedAnimation(parent: animation, curve: LaniMotion.easeOut);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.03),
              end: Offset.zero,
            ).animate(curved),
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

/// Offline / queued-sale pill — appearance only; sync logic unchanged.
class SupplierCounterSyncPill extends StatefulWidget {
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
  State<SupplierCounterSyncPill> createState() => _SupplierCounterSyncPillState();
}

class _SupplierCounterSyncPillState extends State<SupplierCounterSyncPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _syncPulse();
  }

  @override
  void didUpdateWidget(covariant SupplierCounterSyncPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPulse();
  }

  void _syncPulse() {
    if (widget.syncing && widget.visible) {
      _pulse.repeat(reverse: true);
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final countLabel = widget.count != null && widget.count! > 0
        ? '${widget.count}'
        : null;
    return AnimatedSize(
      duration: LaniMotion.fast,
      curve: LaniMotion.easeOut,
      alignment: AlignmentDirectional.topCenter,
      child: AnimatedSwitcher(
        duration: LaniMotion.fast,
        switchInCurve: LaniMotion.easeOut,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SizeTransition(
            sizeFactor: animation,
            alignment: AlignmentDirectional.topCenter,
            child: child,
          ),
        ),
        child: widget.visible
            ? _PillBody(
                key: const ValueKey('sync-pill'),
                label: widget.label,
                countLabel: countLabel,
                syncing: widget.syncing,
                pulse: _pulse,
              )
            : const SizedBox(
                key: ValueKey('sync-pill-hidden'),
                width: double.infinity,
              ),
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
    required this.pulse,
  });

  final String label;
  final String? countLabel;
  final bool syncing;
  final Animation<double> pulse;

  @override
  Widget build(BuildContext context) {
    final bg = LaniColors.primarySoft;
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (syncing)
          FadeTransition(
            opacity: Tween(begin: 0.55, end: 1.0).animate(
              CurvedAnimation(parent: pulse, curve: Curves.easeInOut),
            ),
            child: SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: LaniColors.primary,
              ),
            ),
          )
        else
          Icon(
            FLucideIcons.cloudUpload,
            size: 14,
            color: LaniColors.primary,
          ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              color: LaniColors.primary,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ),
        if (countLabel != null) ...[
          const SizedBox(width: 8),
          Text(
            countLabel!,
            style: TextStyle(
              color: LaniColors.primary,
              fontWeight: FontWeight.w800,
              fontSize: 13,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Align(
        alignment: AlignmentDirectional.center,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 8),
            child: content,
          ),
        ),
      ),
    );
  }
}

/// Tabular money line with a soft cross-fade when the amount changes.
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
    return AnimatedSwitcher(
      duration: LaniMotion.fast,
      switchInCurve: LaniMotion.easeOut,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.12),
              end: Offset.zero,
            ).animate(CurvedAnimation(parent: animation, curve: LaniMotion.easeOut)),
            child: child,
          ),
        );
      },
      child: Text(
        text,
        key: ValueKey(text),
        textAlign: textAlign,
        style: style.copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Quantity on a ticket line — scales slightly when the count changes.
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
    final base = style ??
        const TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 18,
          fontFeatures: [FontFeature.tabularFigures()],
        );
    return AnimatedSwitcher(
      duration: LaniMotion.fast,
      switchInCurve: LaniMotion.easeOut,
      transitionBuilder: (child, animation) => ScaleTransition(
        scale: Tween<double>(begin: 0.88, end: 1).animate(
          CurvedAnimation(parent: animation, curve: LaniMotion.easeOut),
        ),
        child: FadeTransition(opacity: animation, child: child),
      ),
      child: Text(
        '$qty',
        key: ValueKey(qty),
        style: base,
      ),
    );
  }
}

/// Staggered dashboard stat tile entrance.
class SupplierDashboardStatTile extends StatelessWidget {
  const SupplierDashboardStatTile({
    super.key,
    required this.index,
    required this.child,
  });

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LaniFadeRise(
      delay: Duration(milliseconds: 40 * index.clamp(0, 6)),
      duration: LaniMotion.fast,
      child: child,
    );
  }
}