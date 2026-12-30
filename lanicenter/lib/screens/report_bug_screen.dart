import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/providers/core_providers.dart';
import 'package:lanicenter/services/ops_ticket_service.dart';
import 'package:lanicenter/services/safe_repair.dart';

class ReportBugScreen extends ConsumerStatefulWidget {
  const ReportBugScreen({
    super.key,
    this.initialCategory,
    this.initialErrorKey,
    this.initialMessage,
  });

  final String? initialCategory;
  final String? initialErrorKey;
  final String? initialMessage;

  @override
  ConsumerState<ReportBugScreen> createState() => _ReportBugScreenState();
}

class _ReportBugScreenState extends ConsumerState<ReportBugScreen> {
  late final TextEditingController _message;
  late String _category;
  bool _sending = false;
  bool _repairing = false;

  static const _categories = [
    'otp',
    'crash',
    'ui',
    'payment',
    'ai',
    'other',
  ];

  @override
  void initState() {
    super.initState();
    _category = widget.initialCategory ?? 'other';
    if (!_categories.contains(_category)) _category = 'other';
    _message = TextEditingController(text: widget.initialMessage ?? '');
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _tryRepair() async {
    if (_repairing || _sending) return;
    final s = ref.read(stringsProvider);
    setState(() => _repairing = true);
    try {
      final result = await SafeRepair.clearStaleLocalState();
      final locale = ref.read(localeProvider).code;
      final svc = OpsTicketService(ref.read(apiClientProvider));
      await svc.diagnose(
        errorKey: widget.initialErrorKey ?? 'client.repair',
        locale: locale,
        category: _category,
        message: _message.text.trim(),
        repairTried: true,
        repairOk: result.ok,
        openTicket: !result.ok,
      );
      if (!mounted) return;
      showLaniToast(
        context,
        title: result.ok
            ? s.tr('report_bug_repair_ok')
            : s.tr('report_bug_repair_failed'),
      );
    } catch (_) {
      if (!mounted) return;
      showLaniErrorToast(context, s.tr('report_bug_send_failed'));
    } finally {
      if (mounted) setState(() => _repairing = false);
    }
  }

  Future<void> _submit() async {
    if (_sending) return;
    final s = ref.read(stringsProvider);
    final text = _message.text.trim();
    if (text.isEmpty && (widget.initialErrorKey ?? '').isEmpty) {
      showLaniErrorToast(context, s.tr('report_bug_need_message'));
      return;
    }
    setState(() => _sending = true);
    try {
      final locale = ref.read(localeProvider).code;
      final id = await OpsTicketService(ref.read(apiClientProvider)).submitBug(
        category: _category,
        message: text,
        locale: locale,
        errorKey: widget.initialErrorKey,
      );
      if (!mounted) return;
      showLaniToast(
        context,
        title: id.isEmpty
            ? s.tr('report_bug_sent')
            : s.tr('report_bug_sent_id', {'id': id}),
      );
      context.pop();
    } catch (_) {
      if (!mounted) return;
      showLaniErrorToast(context, s.tr('report_bug_send_failed'));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    return LaniPage(
      nested: true,
      title: Text(s.tr('report_bug_title')),
      onBack: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/settings');
        }
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(
            s.tr('report_bug_intro'),
            style: TextStyle(
              color: context.theme.colors.mutedForeground,
              height: 1.4,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in _categories)
                LaniFilterChip(
                  label: s.tr('report_bug_cat_$c'),
                  selected: _category == c,
                  onSelected: (_) => setState(() => _category = c),
                ),
            ],
          ),
          const SizedBox(height: 16),
          LaniTextField(
            controller: _message,
            hint: s.tr('report_bug_hint'),
            maxLines: 6,
          ),
          const SizedBox(height: 20),
          LaniPrimaryButton(
            label: _sending
                ? s.tr('please_wait')
                : s.tr('report_bug_send'),
            onPress: _sending ? null : _submit,
          ),
          const SizedBox(height: 12),
          LaniSecondaryButton(
            label: _repairing
                ? s.tr('please_wait')
                : s.tr('report_bug_try_repair'),
            onPress: (_repairing || _sending) ? null : _tryRepair,
          ),
        ],
      ),
    );
  }
}
