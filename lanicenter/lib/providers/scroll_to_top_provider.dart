import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Home “scroll to top” — owned by [ShellScreen] so the button paints
/// in the same Stack as the glass dock (never under/clipped by it).
@immutable
class ScrollToTopChrome {
  const ScrollToTopChrome({required this.visible, required this.onPressed});

  final bool visible;
  final VoidCallback onPressed;
}

final scrollToTopChromeProvider =
    StateProvider<ScrollToTopChrome?>((ref) => null);
