import 'package:flutter/material.dart';
import 'package:lani_design/src/chrome/lani_sheet.dart';
import 'package:lani_design/src/glass/lani_impeller_glass_chrome.dart';
import 'package:lani_design/src/kit/lani_kit.dart';
import 'package:lani_design/src/motion/lani_motion.dart';
import 'package:lani_design/src/tokens.dart';

/// Confirm dialog — Impeller GlassDialog when chrome is on, else soft sheet.
///
/// Always uses framed sheet (grey pill) + [LaniDialogActions].
Future<bool?> showLaniGlassConfirm({
  required BuildContext context,
  required String title,
  required String message,
  required String confirmLabel,
  required String cancelLabel,
  bool destructive = false,
}) async {
  final impeller = await showLaniImpellerGlassConfirm(
    context: context,
    title: title,
    message: message,
    confirmLabel: confirmLabel,
    cancelLabel: cancelLabel,
    destructive: destructive,
  );
  if (impeller != null) return impeller;
  if (!context.mounted) return null;
  return showLaniSheet<bool>(
    context: context,
    framed: true,
    title: title,
    expandBody: false,
    mainAxisMaxRatio: 0.38,
    builder: (ctx) {
      final bottom = laniSheetBottomInset(ctx, breath: 8);
      return Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (message.isNotEmpty)
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: LaniOcean.muted,
                  height: 1.4,
                  fontSize: 15,
                ),
              ),
            const SizedBox(height: 20),
            LaniDialogActions(
              secondaryLabel: cancelLabel,
              primaryLabel: confirmLabel,
              destructive: destructive,
              onSecondary: () {
                LaniMotion.lightHaptic();
                Navigator.of(ctx).pop(false);
              },
              onPrimary: () {
                LaniMotion.mediumHaptic();
                Navigator.of(ctx).pop(true);
              },
            ),
          ],
        ),
      );
    },
  );
}
