import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:lani_design/src/glass/lani_glass.dart';
import 'package:lani_design/src/surfaces.dart';
import 'package:lani_design/src/tokens.dart';

final List<FToasterEntry> _activeLaniToasts = <FToasterEntry>[];

/// Glass chrome for default toasts (no BackdropFilter — overlays stay cheap).
FToastStyleDelta laniGlassToastStyle({
  Color? fill,
  Color? borderColor,
  Color? titleColor,
}) {
  return FToastStyleDelta.delta(
    constraints: const BoxConstraints(minWidth: 240, maxWidth: 400),
    padding: const EdgeInsetsGeometryDelta.value(
      EdgeInsets.fromLTRB(14, 12, 14, 12),
    ),
    iconSpacing: 12,
    titleSpacing: 2,
    decoration: DecorationDelta.value(
      ShapeDecoration(
        color: fill ?? LaniOcean.surface,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(LaniGlass.radiusMd),
          side: BorderSide.none,
        ),
        shadows: LaniSurfaces.elevationSoft,
      ),
    ),
    titleTextStyle: TextStyleDelta.delta(
      color: titleColor ?? LaniOcean.ink,
      fontWeight: FontWeight.w700,
      fontSize: 14.5,
      height: 1.4,
    ),
    iconStyle: IconThemeDataDelta.delta(
      color: titleColor ?? LaniOcean.primary,
      size: 18,
    ),
  );
}

/// Dismiss every toast currently tracked by [showLaniToast].
/// Call when entering a critical flow (e.g. checkout) so cart toasts
/// do not stick over the next screen.
void dismissAllLaniToasts() {
  final entries = List<FToasterEntry>.from(_activeLaniToasts);
  _activeLaniToasts.clear();
  for (final e in entries) {
    try {
      e.dismiss();
    } catch (_) {}
  }
}

/// Show a toast via the root [FToaster] (mounted by [LaniAppShell]).
/// Always top-center — never Material [SnackBar] (unfonted / black bar).
/// Falls back silently if toaster is missing (e.g. tests).
void showLaniToast(
  BuildContext context, {
  required String title,
  String? description,
  FToastVariant variant = FToastVariant.primary,
  FToastStyleDelta? style,
  Widget? icon,
  Duration duration = const Duration(seconds: 4),
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final t = title.trim();
  if (t.isEmpty) return;
  try {
    late final FToasterEntry entry;
    entry = showFToast(
      context: context,
      title: Text(
        t,
        textAlign: TextAlign.start,
        style: const TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
          height: 1.35,
        ),
      ),
      description: description == null || description.trim().isEmpty
          ? null
          : Text(
              description.trim(),
              textAlign: TextAlign.start,
              style: const TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: 13,
                height: 1.35,
              ),
            ),
      variant: variant,
      style: style ?? laniGlassToastStyle(),
      icon: icon,
      duration: duration,
      alignment: FToastAlignment.topCenter,
      onDismiss: () => _activeLaniToasts.remove(entry),
      suffixBuilder: onAction == null
          ? null
          : (ctx, e) {
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  e.dismiss();
                  onAction();
                },
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 8),
                  child: Text(
                    (actionLabel ?? 'OK').trim(),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              );
            },
    );
    _activeLaniToasts.add(entry);
  } catch (_) {
    // No FToaster ancestor — ignore in tests / early boot.
  }
}

/// Soft red card toast — readable, RTL-safe, matches Lani glass surfaces.
void showLaniErrorToast(BuildContext context, String message) {
  final m = message.trim();
  if (m.isEmpty) return;
  final danger = LaniOcean.danger;
  showLaniToast(
    context,
    title: m,
    variant: FToastVariant.destructive,
    duration: const Duration(seconds: 5),
    icon: Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: danger.withValues(alpha: 0.14),
        shape: BoxShape.circle,
      ),
      child: Icon(
        FLucideIcons.circleAlert,
        size: 16,
        color: danger,
      ),
    ),
    style: laniGlassToastStyle(
      fill: const Color(0xF2FFF5F5),
      borderColor: danger.withValues(alpha: 0.28),
      titleColor: danger,
    ),
  );
}
