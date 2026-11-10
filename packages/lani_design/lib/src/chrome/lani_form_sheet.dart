import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:lani_design/src/chrome/lani_sheet.dart';
import 'package:lani_design/src/kit/lani_kit.dart';
import 'package:lani_design/src/motion/lani_motion.dart';
import 'package:lani_design/src/telegram_feel/lani_tg_feel.dart';
typedef LaniFormSetLocal = void Function(VoidCallback fn);
typedef LaniFormBodyBuilder = Widget Function(
  BuildContext context,
  LaniFormSetLocal setLocal,
);
typedef LaniFormActionsBuilder = List<Widget> Function(
  BuildContext context,
  LaniFormSetLocal setLocal,
);

/// Back-compat aliases (supplier/admin call sites).
typedef AppFormSetLocal = LaniFormSetLocal;
typedef AppFormBodyBuilder = LaniFormBodyBuilder;
typedef AppFormActionsBuilder = LaniFormActionsBuilder;

String? _sheetTitleLabel(Widget title) {
  if (title is Text) {
    return title.data ?? title.textSpan?.toPlainText();
  }
  return null;
}

/// Keyboard-safe form sheet — hugs content by default (no half-screen void).
Future<T?> showLaniFormSheet<T>({
  required BuildContext context,
  required Widget title,
  required LaniFormBodyBuilder body,
  required LaniFormActionsBuilder actions,
  bool useRootNavigator = true,
  /// Cap only — sheet height follows content unless [forceFill] is true.
  double maxHeightFactor = 0.72,
  /// When true, body expands to [maxHeightFactor] (long multi-field forms).
  bool forceFill = false,
}) {
  final titleLabel = _sheetTitleLabel(title);
  return showLaniSheet<T>(
    context: context,
    useRootNavigator: useRootNavigator,
    framed: false,
    // Let Forui size to child; we cap with ConstrainedBox below.
    mainAxisMaxRatio: maxHeightFactor,
    expandBody: false,
    // Forui already lifts the sheet above the keyboard. A sheet drag on top
    // of that scroll dismisses the keyboard.
    draggable: false,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setLocal) {
          final mq = MediaQuery.of(ctx);
          final bottomInset = mq.viewInsets.bottom;
          final visibleH = mq.size.height - bottomInset - mq.viewPadding.top;
          final maxHeight =
              (mq.size.height * maxHeightFactor).clamp(160.0, visibleH - 8);

          final actionPad = EdgeInsets.fromLTRB(
            14,
            10,
            14,
            laniSheetBottomInset(ctx, breath: 8),
          );

          Widget actionRow() {
            final items = actions(ctx, setLocal);
            if (items.length == 1) return items.first;
            return Row(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(child: items[i]),
                ],
              ],
            );
          }

          final headerExtra = titleLabel == null
              ? <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsetsDirectional.only(start: 12),
                            child: DefaultTextStyle.merge(
                              style: Theme.of(ctx)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: Theme.of(ctx).colorScheme.onSurface,
                                  ),
                              child: title,
                            ),
                          ),
                        ),
                        LaniSpringTap(
                          onTap: () {
                            LaniMotion.lightHaptic();
                            Navigator.pop(ctx);
                          },
                          child: const Padding(
                            padding: EdgeInsets.all(8),
                            child: Icon(FLucideIcons.x),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const FDivider(),
                ]
              : const <Widget>[];

          // Forui already moves the sheet above the keyboard. Padding by the
          // inset again overflows the sheet and clips the buttons.
          const bodyPad = EdgeInsets.fromLTRB(14, 10, 14, 6);
          final actionsPad = actionPad;

          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: LaniSheetFrame(
              title: titleLabel,
              onClose: () {
                LaniMotion.lightHaptic();
                Navigator.pop(ctx);
              },
              padding: EdgeInsets.zero,
              expandBody: forceFill,
              child: forceFill
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ...headerExtra,
                        Expanded(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.manual,
                            child: body(ctx, setLocal),
                          ),
                        ),
                        Container(
                          padding: actionsPad,
                          color: Theme.of(ctx).colorScheme.surfaceContainerLowest,
                          child: actionRow(),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ...headerExtra,
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: (maxHeight - 120).clamp(80.0, maxHeight),
                          ),
                          child: SingleChildScrollView(
                            padding: bodyPad,
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.manual,
                            child: body(ctx, setLocal),
                          ),
                        ),
                        Container(
                          padding: actionsPad,
                          color: Theme.of(ctx).colorScheme.surfaceContainerLowest,
                          child: actionRow(),
                        ),
                      ],
                    ),
            ),
          );
        },
      );
    },
  );
}

/// Cancel + primary save actions.
Future<bool?> showLaniFormSheetSave({
  required BuildContext context,
  required Widget title,
  required LaniFormBodyBuilder body,
  required String cancelLabel,
  required String saveLabel,
  double maxHeightFactor = 0.72,
  bool forceFill = false,
}) {
  return showLaniFormSheet<bool>(
    context: context,
    title: title,
    body: body,
    maxHeightFactor: maxHeightFactor,
    forceFill: forceFill,
    actions: (ctx, _) => [
      LaniDialogActions(
        secondaryLabel: cancelLabel,
        primaryLabel: saveLabel,
        onSecondary: () {
          LaniMotion.lightHaptic();
          Navigator.pop(ctx, false);
        },
        onPrimary: () {
          LaniMotion.mediumHaptic();
          Navigator.pop(ctx, true);
        },
      ),
    ],
  );
}

/// Cancel + save that returns a string value.
Future<String?> showLaniFormSheetValue({
  required BuildContext context,
  required Widget title,
  required LaniFormBodyBuilder body,
  required String cancelLabel,
  required String saveLabel,
  required String Function() value,
  double maxHeightFactor = 0.45,
  bool forceFill = false,
}) {
  return showLaniFormSheet<String>(
    context: context,
    title: title,
    body: body,
    maxHeightFactor: maxHeightFactor,
    forceFill: forceFill,
    actions: (ctx, _) => [
      LaniDialogActions(
        secondaryLabel: cancelLabel,
        primaryLabel: saveLabel,
        onSecondary: () => Navigator.pop(ctx),
        onPrimary: () => Navigator.pop(ctx, value()),
      ),
    ],
  );
}

/// Supplier/admin back-compat names.
Future<T?> showAppFormSheet<T>({
  required BuildContext context,
  required Widget title,
  required LaniFormBodyBuilder body,
  required LaniFormActionsBuilder actions,
  bool showDragHandle = false,
  bool useRootNavigator = true,
  double maxHeightFactor = 0.72,
  bool forceFill = false,
}) {
  return showLaniFormSheet<T>(
    context: context,
    title: title,
    body: body,
    actions: actions,
    useRootNavigator: useRootNavigator,
    maxHeightFactor: maxHeightFactor,
    forceFill: forceFill,
  );
}

Future<bool?> showAppFormSheetSave({
  required BuildContext context,
  required Widget title,
  required LaniFormBodyBuilder body,
  required String cancelLabel,
  required String saveLabel,
  double maxHeightFactor = 0.55,
  bool forceFill = false,
}) {
  return showLaniFormSheetSave(
    context: context,
    title: title,
    body: body,
    cancelLabel: cancelLabel,
    saveLabel: saveLabel,
    maxHeightFactor: maxHeightFactor,
    forceFill: forceFill,
  );
}

Future<String?> showAppFormSheetValue({
  required BuildContext context,
  required Widget title,
  required LaniFormBodyBuilder body,
  required String cancelLabel,
  required String saveLabel,
  required String Function() value,
}) {
  return showLaniFormSheetValue(
    context: context,
    title: title,
    body: body,
    cancelLabel: cancelLabel,
    saveLabel: saveLabel,
    value: value,
  );
}
