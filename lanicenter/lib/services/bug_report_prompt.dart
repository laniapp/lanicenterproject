import 'package:flutter/widgets.dart';
import 'package:lanicenter/app_router.dart';
import 'package:lanicenter/widgets/bug_report_sheet.dart';

/// Offers the report sheet after a crash. Nothing is sent until the person taps Send.
class BugReportPrompt {
  BugReportPrompt._();

  static final List<String> screens = <String>[];
  static bool _visible = false;
  static DateTime? _lastOffer;
  static String? lastErrorKey;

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
    if (_noise(errorKey, detail)) return;
    final key = errorKey?.trim() ?? '';
    if (key.isNotEmpty) lastErrorKey = key;
    final now = DateTime.now();
    if (_visible) return;
    if (_lastOffer != null && now.difference(_lastOffer!) < const Duration(seconds: 6)) {
      return;
    }
    _lastOffer = now;
    _present(errorKey: errorKey, detail: detail);
  }

  static bool _noise(String? errorKey, String? detail) {
    final text = '${errorKey ?? ''} ${detail ?? ''}'.toLowerCase();
    return text.contains('test_bug') ||
        text.contains('no overlay widget found') ||
        text.contains('renderflex overflowed') ||
        text.contains('is not supported by all of its localization');
  }

  static int _tries = 0;

  static void _present({String? errorKey, String? detail}) {
    final ctx = rootNavigatorKey.currentState?.overlay?.context;
    if (ctx == null || !ctx.mounted) {
      if (_tries > 25) return;
      _tries += 1;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _present(errorKey: errorKey, detail: detail);
      });
      return;
    }
    _tries = 0;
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
