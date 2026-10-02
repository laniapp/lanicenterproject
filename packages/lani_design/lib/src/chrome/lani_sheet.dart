import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:lani_design/src/kit/lani_kit.dart';
import 'package:lani_design/src/motion/lani_motion.dart';
import 'package:lani_design/src/motion/lani_springs.dart';
import 'package:lani_design/src/telegram_feel/lani_tg_feel.dart';
import 'package:lani_design/src/tokens.dart';

/// Modal sheet helper — prefer over [showModalBottomSheet].
///
/// When [framed] is true (default), wraps content in [LaniSheetFrame]
/// (Telegram-style grabber + rounded top). Pass [title] for a sheet header.
Future<T?> showLaniSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  FLayout side = FLayout.btt,
  double? mainAxisMaxRatio = 0.92,
  bool useSafeArea = true,
  bool barrierDismissible = true,
  bool useRootNavigator = true,
  bool framed = true,
  bool dragDismissible = true,
  /// When false with [framed], sheet hugs content instead of filling max ratio.
  bool expandBody = true,
  String? title,
}) {
  return showFSheet<T>(
    context: context,
    builder: (ctx) {
      final body = builder(ctx);
      // Forui sheets introduce a LookupBoundary — keep Material under it so
      // TextFields / Ink never throw “No Material widget found”.
      Widget framedBody = Material(
        type: MaterialType.transparency,
        child: body,
      );
      if (!framed) {
        framedBody = LaniPopIn(
          duration: LaniMotion.fast,
          offset: 0.02,
          beginScale: 1,
          child: framedBody,
        );
      } else {
        framedBody = LaniSheetFrame(
          title: title,
          onClose: () => Navigator.of(ctx).maybePop(),
          padding: EdgeInsets.zero,
          expandBody: expandBody,
          child: framedBody,
        );
      }
      if (!dragDismissible || LaniMotion.reduced(ctx)) return framedBody;
      return _LaniSheetDragDismiss(child: framedBody);
    },
    side: side,
    mainAxisMaxRatio: mainAxisMaxRatio,
    useSafeArea: useSafeArea,
    barrierDismissible: barrierDismissible,
    useRootNavigator: useRootNavigator,
  );
}

/// Bottom inset for sheet action rows — clears gesture / home indicator.
double laniSheetBottomInset(BuildContext context, {double breath = 8}) {
  final mq = MediaQuery.of(context);
  final raw = mq.viewPadding.bottom > mq.padding.bottom
      ? mq.viewPadding.bottom
      : mq.padding.bottom;
  return (raw < 1 ? 12.0 : raw) + breath;
}

/// Vertical drag-to-dismiss for bottom sheets (Telegram fling threshold).
class _LaniSheetDragDismiss extends StatefulWidget {
  const _LaniSheetDragDismiss({required this.child});
  final Widget child;

  @override
  State<_LaniSheetDragDismiss> createState() => _LaniSheetDragDismissState();
}

class _LaniSheetDragDismissState extends State<_LaniSheetDragDismiss> {
  late final ValueNotifier<double> _dy = ValueNotifier<double>(0);

  @override
  void dispose() {
    _dy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onVerticalDragUpdate: (d) {
        final next = (_dy.value + d.primaryDelta!).clamp(0.0, 480.0);
        if (next != _dy.value) _dy.value = next;
      },
      onVerticalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        final cm = MediaQuery.sizeOf(context).shortestSide > 0
            ? _dy.value / 38
            : 0;
        final commit = cm >= LaniGesture.sheetDismissCm ||
            v >= LaniGesture.flingVelocity;
        if (commit) {
          LaniMotion.lightHaptic();
          Navigator.of(context).maybePop();
          return;
        }
        _dy.value = 0;
      },
      // ValueListenableBuilder caches [child] — drag frames don't rebuild sheet.
      child: ValueListenableBuilder<double>(
        valueListenable: _dy,
        child: widget.child,
        builder: (context, dy, child) => Transform.translate(
          offset: Offset(0, dy),
          child: child,
        ),
      ),
    );
  }
}

/// Single-choice picker sheet — Telegram cell density.
Future<T?> showLaniOptionSheet<T>({
  required BuildContext context,
  required String title,
  required List<({T value, String label})> options,
  T? selected,
}) {
  return showLaniSheet<T>(
    context: context,
    title: title,
    // Hug content — short pickers must not leave a giant empty white slab.
    mainAxisMaxRatio: 0.55,
    expandBody: false,
    builder: (ctx) {
      final bottom = MediaQuery.paddingOf(ctx).bottom;
      return Padding(
        padding: EdgeInsets.fromLTRB(0, 2, 0, 12 + bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < options.length; i++)
              LaniTgCell(
                title: options[i].label,
                showDivider: i < options.length - 1,
                trailing: options[i].value == selected
                    ? Icon(
                        FLucideIcons.check,
                        color: FTheme.of(ctx).colors.primary,
                        size: 20,
                      )
                    : const SizedBox.shrink(),
                onTap: () {
                  LaniMotion.lightHaptic();
                  Navigator.of(ctx).pop(options[i].value);
                },
              ),
          ],
        ),
      );
    },
  );
}

/// Confirm / destructive choice sheet — prefer over [AlertDialog].
Future<bool?> showLaniConfirmSheet({
  required BuildContext context,
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  String cancelLabel = 'Cancel',
  bool destructive = false,
}) {
  return showLaniSheet<bool>(
    context: context,
    title: title,
    mainAxisMaxRatio: 0.36,
    expandBody: false,
    builder: (ctx) {
      final bottom = laniSheetBottomInset(ctx, breath: 8);
      return Padding(
        padding: EdgeInsets.fromLTRB(16, 4, 16, bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              message,
              style: const TextStyle(
                fontSize: 15,
                height: 1.4,
                color: LaniOcean.muted,
              ),
            ),
            const SizedBox(height: 18),
            LaniDialogActions(
              secondaryLabel: cancelLabel,
              primaryLabel: confirmLabel,
              destructive: destructive,
              onSecondary: () => Navigator.of(ctx).pop(false),
              onPrimary: () {
                LaniMotion.lightHaptic();
                Navigator.of(ctx).pop(true);
              },
            ),
          ],
        ),
      );
    },
  );
}
