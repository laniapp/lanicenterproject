import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/services/client_diagnosis.dart';
import 'package:lanicenter/services/ops_ticket_service.dart';
import 'package:lanicenter/widgets/brand_logo.dart';

enum _RepairStep { diagnosing, found, sending, sent, failed }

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
  String _ticketId = '';
  List<DiagnosisCheck> _checks = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_diagnose());
  }

  Future<void> _diagnose() async {
    final signedIn = ref.read(authProvider).isAuthenticated;
    try {
      _checks = await runClientDiagnosis(
        api: ref.read(apiClientProvider),
        signedIn: signedIn,
      );
    } catch (_) {
      _checks = const [
        DiagnosisCheck(id: 'shop', ok: false, detail: 'down'),
      ];
    }
    if (!mounted) return;
    try {
      await OpsTicketService(ref.read(apiClientProvider)).diagnose(
        errorKey: _sendKey(),
        locale: ref.read(localeProvider).code,
        category: _category(),
        message: _reportText(),
        breadcrumbs: widget.trail,
        openTicket: false,
      );
    } catch (_) {}
    if (!mounted) return;
    setState(() => _step = _RepairStep.found);
  }

  String _sendKey() {
    for (final check in _checks) {
      if (check.id == 'price' && !check.ok) return 'test.price_iqd';
    }
    for (final check in _checks) {
      if (check.id == 'crash' && !check.ok && check.detail.isNotEmpty) {
        return check.detail;
      }
    }
    final key = widget.errorKey.trim();
    return key.isEmpty ? 'client.report' : key;
  }

  String _category() {
    for (final check in _checks) {
      if (check.id == 'price' && !check.ok) return 'ui';
      if (check.id == 'crash' && !check.ok) return 'crash';
    }
    return 'ui';
  }

  int get _problemCount => _checks.where((check) => !check.ok).length;

  String _reportText() {
    return [
      'screen=${_screenPath()}',
      'errorKey=${_sendKey()}',
      for (final check in _checks)
        'check ${check.id} ${check.ok ? 'ok' : 'fail'} '
            'detail=${check.detail} expected=${check.expected} shown=${check.shown}',
      if (widget.trail.isNotEmpty) 'trail=${widget.trail.join(' > ')}',
    ].join('\n');
  }

  Future<void> _send() async {
    if (_working) return;
    setState(() {
      _working = true;
      _step = _RepairStep.sending;
    });
    try {
      final data = await OpsTicketService(ref.read(apiClientProvider)).diagnose(
        errorKey: _sendKey(),
        locale: ref.read(localeProvider).code,
        category: _category(),
        message: _reportText(),
        breadcrumbs: widget.trail,
        openTicket: true,
      );
      if (!mounted) return;
      setState(() {
        _working = false;
        _ticketId = '${data['ticketId'] ?? ''}'.trim();
        _step = _RepairStep.sent;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _step = _RepairStep.failed;
      });
    }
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
      '/ai' => 'report_bug_screen_ai',
      '/settings' => 'report_bug_screen_settings',
      '/profile' => 'report_bug_screen_profile',
      '/categories' => 'report_bug_screen_categories',
      '/deals' => 'report_bug_screen_deals',
      '/wishlist' || '/favorites' => 'report_bug_screen_wishlist',
      _ => '',
    };
    if (key.isEmpty) {
      if (path.startsWith('/product')) return s.tr('report_bug_screen_product');
      return path;
    }
    final name = s.tr(key);
    return name == key ? path : name;
  }

  String _headline(AsyncValue<AppStrings> s) {
    final count = _problemCount;
    if (count == 0) return s.tr('report_bug_checks_clean');
    return s.tr('report_bug_found_n', {'count': '$count'});
  }

  String _checkName(AsyncValue<AppStrings> s, DiagnosisCheck check) {
    return switch (check.id) {
      'shop' => s.tr('report_bug_check_shop'),
      'session' => s.tr('report_bug_check_session'),
      'crash' => s.tr('report_bug_check_crash'),
      'price' => s.tr('report_bug_check_price'),
      _ => check.id,
    };
  }

  String _checkValue(AsyncValue<AppStrings> s, DiagnosisCheck check) {
    return switch (check.id) {
      'shop' => s.tr(
          check.ok ? 'report_bug_check_shop_ok' : 'report_bug_check_shop_bad',
          {'detail': check.detail == 'down' ? '—' : check.detail},
        ),
      'session' => s.tr(
          check.detail == 'in'
              ? 'report_bug_check_session_in'
              : 'report_bug_check_session_out',
        ),
      'crash' => check.ok
          ? s.tr('report_bug_check_crash_ok')
          : switch (check.detail) {
              'flutter_error' || 'platform_error' || 'zone_error' =>
                s.tr('report_bug_error_crash'),
              _ => check.detail,
            },
      'price' => s.tr(
          check.ok ? 'report_bug_check_price_ok' : 'report_bug_check_price_bad',
          {'expected': check.expected, 'shown': check.shown},
        ),
      _ => check.detail,
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final ink = Theme.of(context).colorScheme.onSurface;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final path = _screenPath();
    final screenName = _screenName(s, path);
    final where = s.tr('report_bug_check_place');

    final Widget body = switch (_step) {
      _RepairStep.diagnosing => _Status(
          title: s.tr('report_bug_diagnosing'),
          body: s.tr('report_bug_diagnosing_body'),
          busy: true,
        ),
      _RepairStep.sending => _Status(
          title: s.tr('report_bug_send_lani'),
          body: screenName,
          busy: true,
        ),
      _RepairStep.found => SingleChildScrollView(
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Align(
              alignment: AlignmentDirectional.centerStart,
              child: BrandMark(size: 48, asAppIcon: true),
            ),
            const SizedBox(height: 12),
            Text(
              _headline(s),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: ink,
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 12),
            LaniPanel(
              child: Column(
                children: [
                  _CheckRow(
                    name: where,
                    value: screenName,
                    ok: true,
                    ink: ink,
                    muted: muted,
                  ),
                  for (final check in _checks)
                    _CheckRow(
                      name: _checkName(s, check),
                      value: _checkValue(s, check),
                      ok: check.ok,
                      ink: ink,
                      muted: muted,
                    ),
                ],
              ),
            ),
            if (_problemCount > 0) ...[
              const SizedBox(height: 16),
              Text(
                s.tr('report_bug_test_wait'),
                style: TextStyle(color: muted, height: 1.4),
              ),
            ],
            const SizedBox(height: 20),
            LaniPrimaryButton(
              label: s.tr('report_bug_send_lani'),
              onPress: _working ? null : _send,
            ),
            const SizedBox(height: 8),
            LaniSecondaryButton(
              label: s.tr('report_bug_not_now'),
              onPress: () => Navigator.of(context).maybePop(),
            ),
          ],
          ),
        ),
      _RepairStep.sent => _Status(
          title: _ticketId.isEmpty
              ? s.tr('report_bug_sent')
              : s.tr('report_bug_sent_id', {'id': _ticketId}),
          body: s.tr('report_bug_sent_approval'),
          busy: false,
          action: LaniSecondaryButton(
            label: s.tr('report_bug_not_now'),
            onPress: () => Navigator.of(context).maybePop(),
          ),
        ),
      _RepairStep.failed => _Status(
          title: s.tr('report_bug_repair_failed'),
          body: screenName,
          busy: false,
          action: LaniSecondaryButton(
            label: s.tr('report_bug_not_now'),
            onPress: () => Navigator.of(context).maybePop(),
          ),
        ),
    };

    return LaniPage(
      nested: true,
      title: Text(
        _step == _RepairStep.found
            ? _headline(s)
            : s.tr('report_bug_diagnosing'),
      ),
      onBack: () => Navigator.of(context).pop(),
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

class _Status extends StatelessWidget {
  const _Status({
    required this.title,
    required this.body,
    required this.busy,
    this.action,
  });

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
        const Align(
          alignment: AlignmentDirectional.centerStart,
          child: BrandMark(size: 48, asAppIcon: true),
        ),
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

class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.name,
    required this.value,
    required this.ok,
    required this.ink,
    required this.muted,
  });

  final String name;
  final String value;
  final bool ok;
  final Color ink;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(name, style: TextStyle(color: ink, height: 1.35)),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: ok ? muted : LaniColors.danger,
                height: 1.35,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
