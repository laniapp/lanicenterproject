import 'package:flutter/widgets.dart';
import 'package:lanicenter/app_router.dart';
import 'package:lanicenter/widgets/bug_report_sheet.dart';

/// Offers the report sheet after a crash. Nothing is sent until the person taps Send.
class BugReportPrompt {
  BugReportPrompt._();

  static final List<String> screens = <String>[];
  static bool _visible = false;
  static DateTime? _lastOffer;

  static void noteScreen(String path) {
    final clean = path.trim();
    if (clean.isEmpty) return;
    if (screens.isNotEmpty && screens.last == clean) return;
    screens.add(clean);
    if (screens.length > 6) screens.removeAt(0);
  }

  static List<String> trail() => List<String>.unmodifiable(screens);

  /// Crash path. A second crash within a few seconds does not stack another sheet.
  static void offer({String? errorKey, String? detail}) {
    final now = DateTime.now();
    if (_visible) return;
    if (_lastOffer != null && now.difference(_lastOffer!) < const Duration(seconds: 6)) {
      return;
    }
    _lastOffer = now;
    _present(errorKey: errorKey, detail: detail);
  }

  static void _present({String? errorKey, String? detail}) {
    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null || !ctx.mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_visible) return;
        final next = rootNavigatorKey.currentContext;
        if (next == null || !next.mounted) return;
        _open(next, errorKey: errorKey, detail: detail);
      });
      return;
    }
    _open(ctx, errorKey: errorKey, detail: detail);
  }

  static void _open(BuildContext context, {String? errorKey, String? detail}) {
    if (_visible) return;
    _visible = true;
    showBugReportSheet(
      context,
      automatic: true,
      errorKey: errorKey,
      detail: detail,
    ).whenComplete(() {
      _visible = false;
    });
  }
}
