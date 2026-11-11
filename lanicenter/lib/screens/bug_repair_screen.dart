import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/services/safe_repair.dart';
import 'package:lanicenter/widgets/app_restart.dart';
import 'package:lanicenter/widgets/brand_logo.dart';

enum _RepairStep { diagnosing, found, fixing, restart, failed }

/// Looks up the recorded error, asks, clears stale cache, then asks for a restart.
class BugRepairScreen extends ConsumerStatefulWidget {
  const BugRepairScreen({
    super.key,
    required this.errorKey,
    required this.trail,
  });

  final String errorKey;
  final List<String> trail;

  @override
  ConsumerState<BugRepairScreen> createState() => _BugRepairScreenState();
}

class _BugRepairScreenState extends ConsumerState<BugRepairScreen> {
  _RepairStep _step = _RepairStep.diagnosing;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    unawaited(_diagnose());
  }

  Future<void> _diagnose() async {
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    if (!mounted) return;
    setState(() => _step = _RepairStep.found);
  }

  String _screenPath() {
    for (var i = widget.trail.length - 1; i >= 0; i--) {
      final path = widget.trail[i].trim();
      if (path.startsWith('/')) return path;
    }
    return '/';
  }

  String _screenName(AsyncValue<AppStrings> s, String path) {
    final key = switch (path) {
      '/' => 'report_bug_screen_home',
      '/search' => 'report_bug_screen_search',
      '/cart' => 'report_bug_screen_cart',
      '/checkout' => 'report_bug_screen_checkout',
      _ => '',
    };
    if (key.isEmpty) return path;
    return s.tr(key);
  }

  String _cause(AsyncValue<AppStrings> s) {
    return switch (widget.errorKey) {
      'test_bug' => s.tr('report_bug_error_test'),
      'client.report' => s.tr('report_bug_error_none'),
      'flutter_error' || 'platform_error' || 'zone_error' =>
        s.tr('report_bug_error_crash'),
      _ => widget.errorKey,
    };
  }

  bool get _hasCrash =>
      widget.errorKey != 'client.report' && widget.errorKey.isNotEmpty;

  Future<void> _apply() async {
    if (_working) return;
    setState(() {
      _working = true;
      _step = _RepairStep.fixing;
    });
    final started = DateTime.now();
    final result = await SafeRepair.clearStaleLocalState();
    final elapsed = DateTime.now().difference(started);
    const least = Duration(milliseconds: 800);
    if (elapsed < least) {
      await Future<void>.delayed(least - elapsed);
    }
    if (!mounted) return;
    setState(() {
      _working = false;
      _step = result.ok ? _RepairStep.restart : _RepairStep.failed;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final ink = Theme.of(context).colorScheme.onSurface;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final path = _screenPath();
    final where = s.tr('report_bug_where', {'screen': _screenName(s, path)});
    final cause = s.tr('report_bug_cause', {'cause': _cause(s)});

    final Widget body = switch (_step) {
      _RepairStep.diagnosing => _Status(
          emoji: '🔍',
          title: s.tr('report_bug_diagnosing'),
          body: s.tr('report_bug_diagnosing_body'),
          busy: true,
        ),
      _RepairStep.fixing => _Status(
          emoji: '🔧',
          title: s.tr('report_bug_fixing'),
          body: where,
          busy: true,
        ),
      _RepairStep.found => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _LogoEmoji('📍'),
            const SizedBox(height: 12),
            Text(
              s.tr('report_bug_found'),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: ink,
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 12),
            LaniPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(where, style: TextStyle(color: ink, height: 1.35)),
                  const SizedBox(height: 8),
                  Text(cause, style: TextStyle(color: muted, height: 1.35)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _hasCrash ? s.tr('report_bug_ask_fix') : s.tr('report_bug_no_crash'),
              style: TextStyle(color: muted, height: 1.4),
            ),
            const SizedBox(height: 20),
            LaniPrimaryButton(
              label: s.tr('report_bug_fix'),
              onPress: _working ? null : _apply,
            ),
            const SizedBox(height: 8),
            LaniSecondaryButton(
              label: s.tr('report_bug_not_now'),
              onPress: () => Navigator.of(context).maybePop(),
            ),
          ],
        ),
      _RepairStep.restart => _Status(
          emoji: '✅',
          title: s.tr('report_bug_fixed_restart'),
          body: where,
          busy: false,
          action: LaniPrimaryButton(
            label: s.tr('report_bug_restart'),
            onPress: () => AppRestart.restart(context),
          ),
        ),
      _RepairStep.failed => _Status(
          emoji: '⚠️',
          title: s.tr('report_bug_repair_failed'),
          body: where,
          busy: false,
          action: LaniSecondaryButton(
            label: s.tr('report_bug_not_now'),
            onPress: () => Navigator.of(context).maybePop(),
          ),
        ),
    };

    return LaniPage(
      nested: true,
      title: Text(s.tr('report_bug_diagnosing')),
      child: AnimatedSwitcher(
        duration: LaniMotion.normal,
        switchInCurve: LaniMotion.easeOut,
        child: KeyedSubtree(
          key: ValueKey(_step),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 24),
            child: body,
          ),
        ),
      ),
    );
  }
}

class _LogoEmoji extends StatelessWidget {
  const _LogoEmoji(this.emoji);

  final String emoji;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const BrandMark(size: 48, asAppIcon: true),
        const SizedBox(width: 12),
        Text(emoji, style: const TextStyle(fontSize: 36, height: 1)),
      ],
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({
    required this.emoji,
    required this.title,
    required this.body,
    required this.busy,
    this.action,
  });

  final String emoji;
  final String title;
  final String body;
  final bool busy;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _LogoEmoji(emoji),
        const SizedBox(height: 16),
        if (busy) ...[
          const Align(
            alignment: AlignmentDirectional.centerStart,
            child: SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
          ),
          const SizedBox(height: 16),
        ],
        Text(
          title,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: ink,
                fontWeight: FontWeight.w700,
                height: 1.3,
              ),
        ),
        const SizedBox(height: 8),
        Text(body, style: TextStyle(color: muted, height: 1.4)),
        if (action != null) ...[
          const SizedBox(height: 24),
          action!,
        ],
      ],
    );
  }
}
