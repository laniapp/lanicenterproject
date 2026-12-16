import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 0 = the home header is open. 1 = the extra rows have collapsed.
final homeChromeCollapseProvider = StateProvider<double>((ref) => 0);

/// Shrinks [child] with the home scroll. Search stays outside this widget.
class CollapseWithHomeScroll extends ConsumerWidget {
  const CollapseWithHomeScroll({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(homeChromeCollapseProvider);
    final open = (1 - t).clamp(0.0, 1.0);
    if (open <= 0) return const SizedBox.shrink();
    // Clip only. An opacity layer on every scroll frame stutters the glass row.
    return ClipRect(
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: open,
        child: child,
      ),
    );
  }
}
