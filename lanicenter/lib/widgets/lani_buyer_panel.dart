// File: lib/widgets/lani_buyer_panel.dart
import 'package:flutter/material.dart';
import 'package:lanicenter/core/theme/app_theme.dart';

/// Buyer white panel — same API as kit [LaniPanel] but uses white [cardM3]
/// so nested chrome never paints grey `#F7F7F8` wells on canvas or sheets.
/// Remove once `area/design` lands white `groupedSectionM3`.
class LaniBuyerPanel extends StatelessWidget {
  const LaniBuyerPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.margin,
    this.selected = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final panel = DecoratedBox(
      decoration: LaniSurfaces.cardM3(scheme, selected: selected),
      child: Padding(padding: padding, child: child),
    );
    if (margin == null) return panel;
    return Padding(padding: margin!, child: panel);
  }
}
