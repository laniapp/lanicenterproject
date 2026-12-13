import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/app_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/providers/core_providers.dart';
import 'package:lanicenter/screens/bug_repair_screen.dart';
import 'package:lanicenter/widgets/brand_logo.dart';
import 'package:lanicenter/services/bug_report_prompt.dart';
import 'package:lanicenter/services/ops_ticket_service.dart';

/// One-tap report. The note is optional. Fix it only clears stale local cache.
Future<void> showBugReportSheet(
  BuildContext context, {
  bool automatic = false,
  String? errorKey,
  String? detail,
}) {
  return showLaniSheet<void>(
    context: context,
    expandBody: false,
    mainAxisMaxRatio: 0.78,
    draggable: false,
    builder: (ctx) => BugReportForm(
      automatic: automatic,
      errorKey: errorKey,
      detail: detail,
      onFinished: () {
        if (ctx.mounted) Navigator.of(ctx).maybePop();
      },
    ),
  );
}

class BugReportForm extends ConsumerStatefulWidget {
  const BugReportForm({
    super.key,
    this.automatic = false,
    this.errorKey,
    this.detail,
    this.onFinished,
  });

  /// True only when the app opened this sheet after an error.
  final bool automatic;
  final String? errorKey;
  final String? detail;
  final VoidCallback? onFinished;

  @override
  ConsumerState<BugReportForm> createState() => _BugReportFormState();
}

class _BugReportFormState extends ConsumerState<BugReportForm> {
  final _note = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  String get _errorKey {
    final key = widget.errorKey?.trim() ?? '';
    return key.isEmpty ? 'client.report' : key;
  }

  String _scrub(String raw) {
    var text = raw.replaceAll(
      RegExp(
        r'(bearer|token|password|otp|secret)\s*[:=]\s*\S+',
        caseSensitive: false,
      ),
      '[redacted]',
    );
    text = text.replaceAll(RegExp(r'\b\d{8,}\b'), '[redacted]');
    if (text.length > 400) text = text.substring(0, 400);
    return text.trim();
  }

  List<String> _trail() {
    final out = BugReportPrompt.trail();
    final ctx = rootNavigatorKey.currentContext;
    if (ctx != null) {
      final path = GoRouter.of(ctx).state.uri.path;
      if (path.isNotEmpty && (out.isEmpty || out.last != path)) {
        return [...out, path];
      }
    }
    final detail = _scrub(widget.detail ?? '');
    if (detail.isEmpty) return out;
    return [...out, detail];
  }

  void _openRepair() {
    if (_busy) return;
    final key = _errorKey;
    final trail = List<String>.from(_trail());
    final nav = Navigator.of(context, rootNavigator: true);
    widget.onFinished?.call();
    nav.push<void>(
      PageRouteBuilder<void>(
        transitionDuration: LaniMotion.pageSlide,
        reverseTransitionDuration: LaniMotion.pageSlide,
        pageBuilder: (context, animation, secondary) {
          return LaniPageTransition(
            animation: animation,
            secondaryAnimation: secondary,
            child: BugRepairScreen(
              errorKey: key,
              trail: trail,
            ),
          );
        },
      ),
    );
  }

  Future<void> _send() async {
    if (_busy) return;
    setState(() => _busy = true);
    final s = ref.read(stringsProvider);
    try {
      final locale = ref.read(localeProvider).code;
      final note = _note.text.trim();
      await OpsTicketService(ref.read(apiClientProvider)).submitBug(
        category: _errorKey == 'client.report' ? 'ui' : 'crash',
        message: note,
        locale: locale,
        errorKey: _errorKey,
        breadcrumbs: _trail(),
      );
      if (!mounted) return;
      showLaniToast(context, title: s.tr('report_bug_sent'));
      widget.onFinished?.call();
    } on DioException catch (e) {
      if (!mounted) return;
      final needLogin = e.response?.statusCode == 401;
      showLaniErrorToast(
        context,
        needLogin ? s.tr('report_bug_need_login') : s.tr('report_bug_send_failed'),
      );
    } catch (_) {
      if (!mounted) return;
      showLaniErrorToast(context, s.tr('report_bug_send_failed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final ink = Theme.of(context).colorScheme.onSurface;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        20,
        8,
        20,
        laniSheetBottomInset(context),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Align(
            alignment: AlignmentDirectional.centerStart,
            child: BrandMark(size: 44, asAppIcon: true),
          ),
          const SizedBox(height: 12),
          Text(
            s.tr('report_bug_title'),
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: ink,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            s.tr(
              widget.automatic
                  ? 'report_bug_sheet_body'
                  : 'report_bug_manual_body',
            ),
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: muted,
                  height: 1.35,
                ),
          ),
          const SizedBox(height: 16),
          LaniTextField(
            controller: _note,
            hint: s.tr('report_bug_note_optional'),
            maxLines: 3,
          ),
          const SizedBox(height: 16),
          if (widget.automatic) ...[
            LaniPrimaryButton(
              label: _busy ? s.tr('please_wait') : s.tr('report_bug_fix'),
              onPress: _busy ? null : _openRepair,
            ),
            const SizedBox(height: 8),
            LaniSecondaryButton(
              label: _busy ? s.tr('please_wait') : s.tr('report_bug_send'),
              onPress: _busy ? null : _send,
            ),
          ] else ...[
            LaniPrimaryButton(
              label: _busy ? s.tr('please_wait') : s.tr('report_bug_fix'),
              onPress: _busy ? null : _openRepair,
            ),
            const SizedBox(height: 8),
            LaniSecondaryButton(
              label: _busy ? s.tr('please_wait') : s.tr('report_bug_send'),
              onPress: _busy ? null : _send,
            ),
          ],
          const SizedBox(height: 4),
          LaniSpringTap(
            onTap: _busy ? null : () => widget.onFinished?.call(),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                s.tr('report_bug_not_now'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: muted,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
