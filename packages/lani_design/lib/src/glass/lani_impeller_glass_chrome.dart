import 'package:flutter/cupertino.dart';
import 'package:lani_design/src/glass/lani_impeller_glass_gate.dart';
import 'package:lani_design/src/surfaces.dart';
import 'package:lani_design/src/tokens.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as lg;

/// Primary CTA — solid Ocean capsule with a soft top sheen.
///
/// Impeller [GlassButton] over a blue fill paints a magenta rim on Honor
/// (even with chromaticAberration: 0). Dock / sheets keep Impeller glass;
/// primary CTAs stay high-contrast brand fill without that fringe.
class LaniGlassPrimaryButton extends StatelessWidget {
  const LaniGlassPrimaryButton({
    super.key,
    required this.label,
    this.onPress,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPress;
  final bool expand;

  static const double _height = 52;
  static const double _radius = 26;

  @override
  Widget build(BuildContext context) {
    final enabled = onPress != null;
    final fill = enabled
        ? LaniBrandTokens.primary
        : const Color(0xFF8E8E93);
    final fillDeep = enabled
        ? LaniBrandTokens.primaryDeep
        : const Color(0xFF6C6C70);
    final labelColor =
        enabled ? const Color(0xFFFFFFFF) : const Color(0xE6FFFFFF);

    final button = SizedBox(
      height: _height,
      width: expand ? double.infinity : 160,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(_radius),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.lerp(fill, const Color(0xFFFFFFFF), 0.12)!,
              fill,
              fillDeep,
            ],
            stops: const [0.0, 0.55, 1.0],
          ),
          boxShadow: enabled ? LaniSurfaces.elevationSoft : null,
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? onPress : null,
          child: Center(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: labelColor,
                fontWeight: FontWeight.w700,
                fontSize: 16,
                letterSpacing: 0.1,
              ),
            ),
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: button,
    );
  }
}

/// Confirm via Impeller [GlassDialog] — no Android Kyant Activity.
Future<bool?> showLaniImpellerGlassConfirm({
  required BuildContext context,
  required String title,
  required String message,
  required String confirmLabel,
  required String cancelLabel,
  bool destructive = false,
}) async {
  if (!LaniImpellerGlassGate.useGlassChrome) return null;
  return lg.GlassDialog.show<bool>(
    context: context,
    title: title,
    message: message.isEmpty ? null : message,
    quality: lg.GlassQuality.premium,
    actions: [
      lg.GlassDialogAction(
        label: cancelLabel,
        onPressed: () => Navigator.of(context).pop(false),
      ),
      lg.GlassDialogAction(
        label: confirmLabel,
        isPrimary: !destructive,
        isDestructive: destructive,
        onPressed: () => Navigator.of(context).pop(true),
      ),
    ],
  );
}
