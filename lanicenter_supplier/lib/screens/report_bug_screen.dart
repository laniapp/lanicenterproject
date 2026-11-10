import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_supplier/core/constants/api_constants.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/services/ops_ticket_service.dart';
import 'package:lanicenter_supplier/services/safe_repair.dart';
import 'package:lanicenter_supplier/widgets/seller_top_bar.dart';

class ReportBugScreen extends ConsumerStatefulWidget {
  const ReportBugScreen({super.key});

  @override
  ConsumerState<ReportBugScreen> createState() => _ReportBugScreenState();
}

class _ReportBugScreenState extends ConsumerState<ReportBugScreen> {
  final _message = TextEditingController();
  String _category = 'other';
  bool _sending = false;
  bool _repairing = false;

  static const _categories = [
    'otp',
    'crash',
    'ui',
    'payment',
    'other',
  ];

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _tryRepair() async {
    if (_repairing || _sending) return;
    final strings = ref.read(stringsProvider);
    setState(() => _repairing = true);
    try {
      final result = await SafeRepair.clearStaleLocalState();
      final locale = ref.read(localeProvider).code;
      await OpsTicketService(ref.read(apiClientProvider)).diagnose(
        errorKey: 'client.repair',
        locale: locale,
        category: _category,
        message: _message.text.trim(),
        repairTried: true,
        repairOk: result.ok,
        openTicket: !result.ok,
        appVersion: ApiConstants.appVersion,
      );
      if (!mounted) return;
      showLaniToast(
        context,
        title: result.ok
            ? strings.tr('report_bug_repair_ok')
            : strings.tr('report_bug_repair_failed'),
      );
    } catch (_) {
      if (!mounted) return;
      showLaniErrorToast(context, strings.tr('report_bug_send_failed'));
    } finally {
      if (mounted) setState(() => _repairing = false);
    }
  }

  Future<void> _submit() async {
    if (_sending) return;
    final strings = ref.read(stringsProvider);
    final text = _message.text.trim();
    if (text.isEmpty) {
      showLaniErrorToast(context, strings.tr('report_bug_need_message'));
      return;
    }
    setState(() => _sending = true);
    try {
      final locale = ref.read(localeProvider).code;
      final id = await OpsTicketService(ref.read(apiClientProvider)).submitBug(
        category: _category,
        message: text,
        locale: locale,
        appVersion: ApiConstants.appVersion,
      );
      if (!mounted) return;
      showLaniToast(
        context,
        title: id.isEmpty
            ? strings.tr('report_bug_sent')
            : strings.tr('report_bug_sent_id', {'id': id}),
      );
      context.pop();
    } catch (_) {
      if (!mounted) return;
      showLaniErrorToast(context, strings.tr('report_bug_send_failed'));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    return FScaffold(
      header: SellerTopBar(
        title: strings.tr('report_bug_title'),
        showBack: true,
        showNotifications: false,
      ),
      childPad: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Text(
            strings.tr('report_bug_intro'),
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
                  label: strings.tr('report_bug_cat_$c'),
                  selected: _category == c,
                  onSelected: (_) => setState(() => _category = c),
                ),
            ],
          ),
          const SizedBox(height: 16),
          LaniTextField(
            controller: _message,
            hint: strings.tr('report_bug_hint'),
            maxLines: 6,
          ),
          const SizedBox(height: 20),
          LaniPrimaryButton(
            label: _sending
                ? strings.tr('please_wait')
                : strings.tr('report_bug_send'),
            onPress: _sending ? null : _submit,
          ),
          const SizedBox(height: 12),
          LaniSecondaryButton(
            label: _repairing
                ? strings.tr('please_wait')
                : strings.tr('report_bug_try_repair'),
            onPress: (_repairing || _sending) ? null : _tryRepair,
          ),
        ],
      ),
    );
  }
}
