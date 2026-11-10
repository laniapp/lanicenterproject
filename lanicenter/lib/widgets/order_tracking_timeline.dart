// File: lib/widgets/order_tracking_timeline.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/widgets/lani_buyer_panel.dart';

class OrderTrackingTimeline extends StatelessWidget {
  const OrderTrackingTimeline({
    super.key,
    required this.tracking,
    required this.statusLabel,
    required this.s,
  });

  final Map<String, dynamic> tracking;
  final String Function(String status) statusLabel;
  final AsyncValue<AppStrings> s;

  /// Map backend statuses onto mockup steps: Paid → Preparing → Shipping.
  static int mockupStepIndex(String status) {
    switch (status.toUpperCase()) {
      case 'PENDING':
      case 'AWAITING_PAYMENT':
      case 'PAID':
        return 0;
      case 'PROCESSING':
      case 'CONFIRMED':
        return 1;
      case 'DISPATCHED':
      case 'SHIPPED':
      case 'OUT_FOR_DELIVERY':
        return 2;
      case 'DELIVERED':
        return 3;
      default:
        return 0;
    }
  }

  String _noteLabel(AppStrings strings, String? note) {
    if (note == null || note.trim().isEmpty) return '';
    final key = note.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '_');
    final mapped = switch (key) {
      'payment_confirmed' => strings.t('tracking_note_payment_confirmed'),
      _ => note,
    };
    return mapped;
  }

  @override
  Widget build(BuildContext context) {
    final pipeline = (tracking['pipeline'] is List)
        ? (tracking['pipeline'] as List).map((e) => '$e').toList()
        : const ['PENDING', 'PROCESSING', 'DISPATCHED', 'DELIVERED'];
    final current =
        '${tracking['currentStatus'] ?? tracking['status'] ?? ''}'.toUpperCase();
    final code = (tracking['trackingCode'] ?? tracking['code'])?.toString();
    final events = ((tracking['timeline'] ?? tracking['events']) is List)
        ? ((tracking['timeline'] ?? tracking['events']) as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : <Map<String, dynamic>>[];

    final currentIdx = pipeline.indexOf(current);
    final terminal = current == 'FAILED' || current == 'RETURNED';
    final step = mockupStepIndex(current);
    final delivered = current == 'DELIVERED';

    final paidDone = delivered || step > 0 || current == 'PAID';
    final prepDone = delivered || step > 1;
    final shipDone = delivered;
    final steps = [
      (s.tr('tracking_step_paid'), paidDone, step == 0 && !delivered),
      (s.tr('tracking_step_preparing'), prepDone, step == 1 && !delivered),
      (s.tr('tracking_step_shipping'), shipDone, step == 2 && !delivered),
    ];

    final progress = delivered
        ? 1.0
        : step <= 0
            ? (paidDone ? 0.15 : 0.0)
            : step == 1
                ? 0.5
                : 0.85;

    // Keep Paid → Preparing → Shipping in semantic order; Row + RTL places
    // Paid at start (right). Do NOT reverse the list (that mirrored LTR).
    final displaySteps = steps;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          s.tr('tracking_title'),
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        if (code != null && code.isNotEmpty) ...[
          const SizedBox(height: 8),
          LaniSpringTap(
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: code));
              if (!context.mounted) return;
              showLaniToast(context, title: s.tr('tracking_code_copied'));
            },
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                boxShadow: LaniSurfaces.elevationSoft,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    Icon(
                      FLucideIcons.truck,
                      size: 20,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.tr('tracking_code', {'code': code}),
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 18),
        if (terminal)
          _EventRow(
            done: true,
            active: true,
            failed: current == 'FAILED',
            title: statusLabel(current),
            subtitle: events.isNotEmpty ? _fmt(events.last['at']?.toString()) : null,
            note: events.isNotEmpty
                ? _noteLabel(s.valueOrNull!, events.last['note']?.toString())
                : null,
            isLast: true,
          )
        else ...[
          _HorizontalStepper(steps: displaySteps, progress: progress),
          const SizedBox(height: 18),
          ...List.generate(pipeline.length, (i) {
            final st = pipeline[i];
            final done = currentIdx >= 0 && i <= currentIdx;
            final active = i == currentIdx;
            final match = events
                    .where((e) => '${e['status']}'.toUpperCase() == st)
                    .isEmpty
                ? null
                : events.lastWhere((e) => '${e['status']}'.toUpperCase() == st);
            return _EventRow(
              done: done,
              active: active,
              failed: false,
              title: statusLabel(st),
              subtitle: match != null ? _fmt(match['at']?.toString()) : null,
              note: match != null
                  ? _noteLabel(s.valueOrNull!, match['note']?.toString())
                  : null,
              isLast: i == pipeline.length - 1,
            );
          }),
        ],
        if (events.length > 1) ...[
          const SizedBox(height: 8),
          Text(
            s.tr('tracking_history'),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 6),
          ...events.reversed.take(6).map((e) {
            final st = '${e['status'] ?? ''}';
            final note = _noteLabel(s.valueOrNull!, e['note']?.toString());
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '${_fmt(e['at']?.toString())} · ${statusLabel(st)}'
                '${note.isNotEmpty ? ' — $note' : ''}',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
            );
          }),
        ],
      ],
    );
  }

  String _fmt(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return iso;
    final d =
        '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    final t =
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    return '$d $t';
  }
}

class _HorizontalStepper extends StatelessWidget {
  const _HorizontalStepper({required this.steps, required this.progress});

  final List<(String label, bool done, bool active)> steps;
  final double progress;

  @override
  Widget build(BuildContext context) {
    return LaniBuyerPanel(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 14),
      child: Column(
        children: [
          SizedBox(
            height: 28,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth;
                return Stack(
                  alignment: AlignmentDirectional.centerStart,
                  children: [
                    PositionedDirectional(
                      start: 14,
                      end: 14,
                      child: Container(
                        height: 3,
                        decoration: BoxDecoration(
                          color: LaniOcean.muted.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      start: 14,
                      child: Container(
                        width: ((w - 28) * progress).clamp(0.0, w - 28),
                        height: 3,
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primary,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (final step in steps)
                          _StepDot(done: step.$2, active: step.$3),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final step in steps)
                Expanded(
                  child: Text(
                    step.$1,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: step.$3 ? FontWeight.w800 : FontWeight.w600,
                      fontSize: 12,
                      color: step.$3
                          ? LaniColors.primary
                          : step.$2
                              ? LaniColors.text
                              : LaniColors.textMuted,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StepDot extends StatelessWidget {
  const _StepDot({required this.done, required this.active});

  final bool done;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done
            ? LaniColors.primary
            : active
                ? LaniColors.primary.withValues(alpha: 0.18)
                : Theme.of(context).colorScheme.surfaceContainerLowest,
        boxShadow: done || active ? null : LaniSurfaces.elevationSoft,
      ),
      child: done
          ? Icon(FLucideIcons.check, size: 14, color: LaniOcean.onPrimary)
          : active
              ? Center(
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                )
              : null,
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({
    required this.done,
    required this.active,
    required this.failed,
    required this.title,
    required this.isLast,
    this.subtitle,
    this.note,
  });

  final bool done;
  final bool active;
  final bool failed;
  final String title;
  final String? subtitle;
  final String? note;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final color = failed
        ? LaniColors.danger
        : active
            ? LaniColors.primary
            : done
                ? LaniColors.primary
                : LaniOcean.muted;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: done || active
                        ? color
                        : color.withValues(alpha: 0.18),
                    boxShadow: LaniSurfaces.elevationSoft,
                  ),
                  child: done
                      ? Icon(
                          failed ? FLucideIcons.x : FLucideIcons.check,
                          size: 12,
                          color: Theme.of(context).colorScheme.onPrimary,
                        )
                      : active
                          ? Container(
                              margin: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Theme.of(context).colorScheme.surfaceContainerLowest,
                              ),
                            )
                          : null,
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      color: done
                          ? LaniColors.primary.withValues(alpha: 0.35)
                          : LaniOcean.muted.withValues(alpha: 0.35),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: active ? FontWeight.w900 : FontWeight.w700,
                      color: failed ? LaniColors.danger : LaniColors.text,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      subtitle!,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ],
                  if (note != null && note!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      note!,
                      style: TextStyle(fontSize: 13, height: 1.35),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
