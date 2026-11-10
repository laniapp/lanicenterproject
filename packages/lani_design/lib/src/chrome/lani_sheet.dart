import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:lani_design/src/kit/lani_kit.dart';
import 'package:lani_design/src/motion/lani_motion.dart';
import 'package:lani_design/src/motion/lani_springs.dart';
import 'package:lani_design/src/telegram_feel/lani_tg_feel.dart';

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
  /// When false, a vertical drag does not move the sheet. Forms need this so
  /// scrolling does not dismiss the keyboard.
  bool draggable = true,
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
    draggable: draggable,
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
    // deferToChild: do not steal RangeSlider / text-field gestures. A competing
    // vertical drag arena made the filter end-thumb only tappable once.
    // Grabber strip only — never the body. Competing vertical drag with
    // RangeSlider / text fields made the filter end-thumb die after one tap.
    return ValueListenableBuilder<double>(
      valueListenable: _dy,
      child: widget.child,
      builder: (context, dy, child) => Stack(
        alignment: Alignment.topCenter,
        children: [
          Transform.translate(
            offset: Offset(0, dy),
            child: child,
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 36,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragUpdate: (d) {
                final next = (_dy.value + d.primaryDelta!).clamp(0.0, 480.0);
                if (next != _dy.value) _dy.value = next;
              },
              onVerticalDragEnd: (d) {
                final v = d.primaryVelocity ?? 0;
                final cm = _dy.value / 38;
                final commit = cm >= LaniGesture.sheetDismissCm ||
                    v >= LaniGesture.flingVelocity;
                if (commit) {
                  LaniMotion.lightHaptic();
                  Navigator.of(context).maybePop();
                  return;
                }
                _dy.value = 0;
              },
            ),
          ),
        ],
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
              style: TextStyle(
                fontSize: 15,
                height: 1.4,
                color: Theme.of(ctx).colorScheme.onSurfaceVariant,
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
