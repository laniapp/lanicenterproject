import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:lani_design/src/chrome/lani_form_sheet.dart';
import 'package:lani_design/src/chrome/lani_glass_confirm.dart';
import 'package:lani_design/src/chrome/lani_sheet.dart';
import 'package:lani_design/src/kit/lani_kit.dart';
import 'package:lani_design/src/motion/lani_motion.dart';
import 'package:lani_design/src/surfaces.dart';

/// Confirm / destructive choice — **the** app-wide confirm API.
Future<bool?> showLaniConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  required String cancelLabel,
  bool destructive = false,
  String? fieldLabel,
  TextEditingController? fieldController,
  int fieldMaxLines = 1,
}) {
  if (fieldController != null) {
    return showLaniFormSheetSave(
      context: context,
      title: Text(title),
      cancelLabel: cancelLabel,
      saveLabel: confirmLabel,
      body: (ctx, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (message.isNotEmpty)
            Text(
              message,
              style: TextStyle(
                color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          if (message.isNotEmpty) const SizedBox(height: 14),
          LaniTextField(
            label: fieldLabel,
            controller: fieldController,
            maxLines: fieldMaxLines,
          ),
        ],
      ),
    );
  }
  return showLaniGlassConfirm(
    context: context,
    title: title,
    message: message,
    confirmLabel: confirmLabel,
    cancelLabel: cancelLabel,
    destructive: destructive,
  );
}

/// Single-action acknowledgement sheet.
Future<void> showLaniMessageDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String actionLabel,
}) {
  return showLaniSheet<void>(
    context: context,
    framed: true,
    title: title,
    dragDismissible: true,
    barrierDismissible: true,
    mainAxisMaxRatio: 0.46,
    expandBody: false,
    builder: (ctx) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              message,
              style: TextStyle(
                fontSize: 15,
                height: 1.45,
                color: Theme.of(ctx).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            LaniPrimaryButton(
              label: actionLabel,
              onPress: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
      );
    },
  );
}

/// Soft LTR quantity chip (− · n · +) used in cart / variations.
class LaniQuantityStepper extends StatelessWidget {
  const LaniQuantityStepper({
    super.key,
    required this.quantity,
    required this.onChanged,
    this.min = 0,
    this.max = 9999,
    this.onEdit,
    this.onMinusAtMin,
    this.enabled = true,
  });

  final int quantity;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;
  final VoidCallback? onEdit;

  /// When minus is tapped at [min] (e.g. cart qty==1 → confirm remove).
  final VoidCallback? onMinusAtMin;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final atMin = quantity <= min;
    VoidCallback? minusTap;
    if (enabled) {
      if (atMin) {
        minusTap = onMinusAtMin;
      } else {
        minusTap = () => onChanged((quantity - 1).clamp(min, max));
      }
    }

    return Directionality(
      textDirection: TextDirection.ltr,
      child: DecoratedBox(
        decoration: LaniSurfaces.chipM3(Theme.of(context).colorScheme),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _QtyIconBtn(
                icon: FLucideIcons.minus,
                onTap: minusTap,
              ),
              LaniTapScale(
                onTap: enabled ? onEdit : null,
                child: SizedBox(
                  width: 40,
                  height: 32,
                  child: Center(
                    child: Text(
                      '$quantity',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
              _QtyIconBtn(
                icon: FLucideIcons.plus,
                onTap: !enabled || quantity >= max
                    ? null
                    : () => onChanged((quantity + 1).clamp(min, max)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QtyIconBtn extends StatelessWidget {
  const _QtyIconBtn({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LaniTapScale(
      onTap: onTap,
      child: SizedBox(
        width: 32,
        height: 32,
        child: Icon(
          icon,
          size: 16,
          color: onTap == null
              ? scheme.onSurfaceVariant
              : scheme.onSurface,
        ),
      ),
    );
  }
}

/// Edit quantity via the shared form sheet (kit primary / secondary buttons).
Future<int?> showLaniQuantitySheet(
  BuildContext context, {
  required String title,
  required int quantity,
  required int maxQuantity,
  required String cancelLabel,
  required String okLabel,
  int minQuantity = 0,
}) async {
  final ctrl = TextEditingController(
    text: quantity > 0 ? '$quantity' : '',
  );
  final raw = await showLaniFormSheetValue(
    context: context,
    title: Text(title),
    cancelLabel: cancelLabel,
    saveLabel: okLabel,
    value: () => ctrl.text.trim(),
    body: (ctx, _) => LaniTextField(
      controller: ctrl,
      keyboardType: TextInputType.number,
      hint: '$minQuantity – $maxQuantity',
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    ),
  );
  if (raw == null) return null;
  return (int.tryParse(raw) ?? quantity).clamp(minQuantity, maxQuantity);
}
