// File: lib/widgets/price_text.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/core/utils/formatters.dart';
import 'package:lanicenter/providers/prefs_providers.dart';

/// Price label that never overflows — scales down like Amazon/Noon mobile.
class PriceText extends ConsumerWidget {
  const PriceText(
    this.amount, {
    super.key,
    this.style,
    this.tight = false,
    this.textAlign,
    this.maxLines = 1,
    this.convert = true,
  });

  final num amount;
  final TextStyle? style;
  /// Use compact `1.25M IQD` when amount ≥ 1,000,000.
  final bool tight;
  final TextAlign? textAlign;
  final int maxLines;
  /// Historical orders stay IQD even if the catalog display currency changes.
  final bool convert;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(displayCurrencyProvider);
    final text = convert
        ? Money.display(amount, tight: tight)
        : Money.formatIqd(amount, tight: tight);
    final figures = (style ?? const TextStyle()).copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: textAlign == TextAlign.end || textAlign == TextAlign.right
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: Text(
        text,
        maxLines: maxLines,
        softWrap: false,
        overflow: TextOverflow.fade,
        textAlign: textAlign,
        style: figures,
      ),
    );
  }
}
