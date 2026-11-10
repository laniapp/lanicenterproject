import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lanicenter_admin/core/optimistic.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/l10n/status_labels.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/services/platform_api.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';

class SecurityScreen extends ConsumerStatefulWidget {
  const SecurityScreen({super.key});

  @override
  ConsumerState<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends ConsumerState<SecurityScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final _urlCtrl = TextEditingController();
  final _scheduleUrlCtrl = TextEditingController();

  bool _busy = false;
  bool _scheduleEnabled = false;
  bool _persistedScheduleEnabled = false;
  String? _statusLine;
  SecurityScanDetail? _current;
  List<SecurityScanSummary> _history = [];
  String _sevFilter = 'all';

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  @override
  void dispose() {
    _tabs.dispose();
    _urlCtrl.dispose();
    _scheduleUrlCtrl.dispose();
    super.dispose();
  }

  PlatformApi get _api => ref.read(platformApiProvider);

  Future<void> _bootstrap() async {
    try {
      final targets = await _api.securityTargets();
      final schedule = await _api.securitySchedule();
      final history = await _api.securityHistory(pageSize: 40);
      if (!mounted) return;
      setState(() {
        if (_urlCtrl.text.isEmpty && (targets['storefrontUrl'] ?? '').isNotEmpty) {
          _urlCtrl.text = targets['storefrontUrl']!;
        }
        _scheduleEnabled = schedule.enabled;
        _persistedScheduleEnabled = schedule.enabled;
        _scheduleUrlCtrl.text = schedule.targetUrl.isNotEmpty
            ? schedule.targetUrl
            : (targets['storefrontUrl'] ?? '');
        _history = history;
      });
    } catch (e) {
      if (!mounted) return;
      ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _pollJob(String jobId) async {
    for (var i = 0; i < 120; i++) {
      await Future<void>.delayed(const Duration(seconds: 1));
      if (!mounted) return;
      final job = await _api.securityJobStatus(jobId);
      final phases = (job['phases'] as List?)?.map((e) => '$e').toList() ?? [];
      setState(() {
        _statusLine = phases.isNotEmpty
            ? phases.last
            : dropshipJobStatusLabel(
                ref.read(stringsProvider),
                '${job['status'] ?? 'running'}',
              );
      });
      final status = '${job['status'] ?? ''}';
      if (status == 'done' && job['scanId'] != null) {
        final scan = await _api.securityScan('${job['scanId']}');
        final history = await _api.securityHistory(pageSize: 40);
        if (!mounted) return;
        setState(() {
          _busy = false;
          _current = scan;
          _history = history;
          _statusLine = null;
          _tabs.index = 0;
        });
        return;
      }
      if (status == 'error') {
        throw StateError(
          '${job['error'] ?? ref.read(stringsProvider).tr('scan_failed')}',
        );
      }
    }
    throw StateError(ref.read(stringsProvider).tr('scan_timed_out'));
  }

  Future<void> _run(Future<String> Function() start) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _statusLine = ref.read(stringsProvider).tr('sec_scanning');
    });
    try {
      final jobId = await start();
      await _pollJob(jobId);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _statusLine = null;
      });
      ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _saveSchedule() async {
    final priorEnabled = _persistedScheduleEnabled;
    await runOptimistic(
      apply: () {},
      revert: () => setState(() => _scheduleEnabled = priorEnabled),
      sync: () async {
        await _api.saveSecuritySchedule(
          enabled: _scheduleEnabled,
          targetUrl: _scheduleUrlCtrl.text.trim(),
        );
        if (!mounted) return;
        setState(() => _persistedScheduleEnabled = _scheduleEnabled);
        ApiErrors.showMessage(
          context,
          ref.read(stringsProvider).tr('toast_saved'),
        );
      },
      onError: (e) {
        if (!mounted) return;
        ApiErrors.showSnack(context, ref, e);
      },
    );
  }

  Color _sevColor(String sev) {
    switch (sev) {
      case 'critical':
        return const Color(0xFFB91C1C);
      case 'high':
        return const Color(0xFFC2410C);
      case 'medium':
        return const Color(0xFFA16207);
      case 'low':
        // Avoid Ocean/indigo blue — keep severity hues distinct from brand.
        return const Color(0xFF64748B);
      default:
        return const Color(0xFF64748B);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final df = DateFormat.yMMMd().add_Hm();
    final findings = (_current?.findings ?? [])
        .where((f) => _sevFilter == 'all' || f.severity == _sevFilter)
        .toList();

    return AdminPage(
      title: strings.tr('security'),
      child: Column(
        children: [
          TabBar(
            controller: _tabs,
            tabs: [
              Tab(text: strings.tr('sec_tab_scanner')),
              Tab(text: strings.tr('sec_tab_history')),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                // ── Scanner tab ──────────────────────────────────────────────
                ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: [
                    _card(
                      title: strings.tr('sec_url_title'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(strings.tr('sec_url_lead'),
                              style: Theme.of(context).textTheme.bodyMedium),
                          const SizedBox(height: 12),
                          LaniTextField(
                            controller: _urlCtrl,
                            label: strings.tr('sec_url_title'),
                            hint: 'https://example.com',
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              LaniPrimaryButton(
                                expand: false,
                                label: strings.tr('sec_scan_url'),
                                onPress: _busy
                                    ? null
                                    : () => _run(
                                          () => _api.securityScanUrl(
                                            _urlCtrl.text.trim(),
                                          ),
                                        ),
                              ),
                              AdminPillButton(
                                label: strings.tr('sec_scan_self'),
                                onPress: _busy
                                    ? null
                                    : () => _run(() => _api.securityScanSelf()),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    LaniTgSection(
                      header: strings.tr('sec_schedule_title'),
                      children: [
                        LaniTgCell(
                          title: strings.tr('sec_schedule_enable'),
                          subtitle: strings.tr('sec_schedule_lead'),
                          trailing: LaniSwitch(
                            value: _scheduleEnabled,
                            onChange: _busy
                                ? null
                                : (v) => setState(() => _scheduleEnabled = v),
                          ),
                          showDivider: true,
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              LaniTextField(
                                controller: _scheduleUrlCtrl,
                                label: strings.tr('sec_schedule_url'),
                              ),
                              const SizedBox(height: 12),
                              Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: AdminPillButton(
                                  label: strings.tr('sec_schedule_save'),
                                  onPress: _busy ? null : _saveSchedule,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (_busy || _statusLine != null) ...[
                      LaniTgSection(
                        children: [
                          LaniTgCell(
                            title: _statusLine ?? strings.tr('sec_scanning'),
                            showDivider: false,
                            trailing: const SizedBox.shrink(),
                            leading: _busy
                                ? const SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: FCircularProgress(),
                                  )
                                : const Icon(FLucideIcons.info),
                          ),
                        ],
                      ),
                    ],
                    if (_current != null) ...[
                      const SizedBox(height: 16),
                      _card(
                        title: strings.tr('sec_results'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 36,
                                  backgroundColor: AppTheme.seed,
                                  child: Text(
                                    '${_current!.score}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 22,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Text(
                                    '${_current!.type} · ${_current!.target}\n'
                                    '${df.format(_current!.createdAt.toLocal())}',
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                AdminPillButton(
                                  label: strings.tr('sec_pdf'),
                                  onPress: _busy
                                      ? null
                                      : () async {
                                          try {
                                            final bytes = await _api
                                                .securityPdf(_current!.id);
                                            final f = File(
                                              '${Directory.systemTemp.path}/security-audit-${_current!.id}.pdf',
                                            );
                                            await f.writeAsBytes(bytes);
                                            // ignore: avoid_print
                                            await Process.run(
                                                'xdg-open', [f.path]);
                                          } catch (e) {
                                            if (!context.mounted) return;
                                            ApiErrors.showSnack(context, ref, e);
                                          }
                                        },
                                ),
                                AdminPillButton(
                                  label: strings.tr('sec_diff'),
                                  onPress: _busy
                                      ? null
                                      : () async {
                                          try {
                                            final diff = await _api
                                                .securityDiff(_current!.id);
                                            if (!context.mounted) return;
                                            final added =
                                                (diff['added'] as List? ?? [])
                                                    .length;
                                            final removed =
                                                (diff['removed'] as List? ?? [])
                                                    .length;
                                            final delta = diff['scoreDelta'];
                                            showLaniConfirmSheet(
                                              context: context,
                                              title: strings.tr('sec_diff'),
                                              message: strings.tr('sec_score_line', {
                                                'delta': '$delta',
                                                'added': '$added',
                                                'removed': '$removed',
                                              }),
                                              confirmLabel:
                                                  strings.tr('cancel'),
                                              cancelLabel:
                                                  strings.tr('cancel'),
                                            );
                                          } catch (e) {
                                            if (!context.mounted) return;
                                            ApiErrors.showSnack(context, ref, e);
                                          }
                                        },
                                ),
                                AdminPillButton(
                                  label: strings.tr('sec_delete'),
                                  onPress: _busy
                                      ? null
                                      : () async {
                                          final ok = await showLaniConfirmSheet(
                                            context: context,
                                            title: strings.tr('sec_delete'),
                                            message:
                                                strings.tr('sec_confirm_delete'),
                                            confirmLabel:
                                                strings.tr('sec_delete'),
                                            cancelLabel: strings.tr('cancel'),
                                            destructive: true,
                                          );
                                          if (ok != true) return;
                                          final previous = _current;
                                          await runOptimistic(
                                            apply: () =>
                                                setState(() => _current = null),
                                            revert: () =>
                                                setState(() => _current = previous),
                                            sync: () async {
                                              await _api.deleteSecurityScan(
                                                previous!.id,
                                              );
                                              final history = await _api
                                                  .securityHistory(pageSize: 40);
                                              if (mounted) {
                                                setState(() => _history = history);
                                              }
                                            },
                                            onError: (e) {
                                              if (!context.mounted) return;
                                              ApiErrors.showSnack(context, ref, e);
                                            },
                                          );
                                        },
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 6,
                              children: [
                                for (final sev in [
                                  'all',
                                  'critical',
                                  'high',
                                  'medium',
                                  'low',
                                  'info',
                                ])
                                  LaniFilterChip(
                                    label: sev == 'all'
                                        ? strings.tr('sec_sev_all')
                                        : sev,
                                    selected: _sevFilter == sev,
                                    onSelected: (_) {
                                      LaniMotion.lightHaptic();
                                      setState(() => _sevFilter = sev);
                                    },
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            if (findings.isEmpty)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                child: Text(strings.tr('empty')),
                              )
                            else
                              LaniTgSection(
                                margin: EdgeInsets.zero,
                                children: [
                                  for (var i = 0; i < findings.length; i++)
                                    LaniTgCell(
                                      title: findings[i].title,
                                      subtitle: [
                                        findings[i].category,
                                        findings[i].detail,
                                        if (findings[i]
                                            .remediation
                                            .isNotEmpty)
                                          findings[i].remediation,
                                      ]
                                          .where((e) => e.isNotEmpty)
                                          .join('\n'),
                                      showDivider: i < findings.length - 1,
                                      trailing: const SizedBox.shrink(),
                                      leading: Icon(
                                        FLucideIcons.shield,
                                        color: _sevColor(findings[i].severity),
                                      ),
                                    ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                // ── History tab ──────────────────────────────────────────────
                RefreshIndicator(
                  onRefresh: () async {
                    final history =
                        await _api.securityHistory(pageSize: 40);
                    if (mounted) setState(() => _history = history);
                  },
                  child: _history.isEmpty
                      ? ListView(
                          children: [
                            const SizedBox(height: 120),
                            Center(
                                child:
                                    Text(strings.tr('sec_history_empty'))),
                          ],
                        )
                      : ListView(
                          padding: const EdgeInsets.only(bottom: 24),
                          children: [
                            LaniTgSection(
                                children: [
                                  for (var i = 0; i < _history.length; i++)
                                  Builder(
                                    builder: (context) {
                                      final s = _history[i];
                                      return LaniTgCell(
                                        title: '${s.type} · ${s.target}',
                                        subtitle:
                                            '${df.format(s.createdAt.toLocal())} · '
                                            '${strings.tr('sec_score')}: ${s.score}',
                                        showDivider: i < _history.length - 1,
                                        trailing: LaniBarIcon(
                                          tooltip: strings.tr('sec_rescan'),
                                          icon: FLucideIcons.refreshCw,
                                          onTap: _busy
                                              ? null
                                              : () => _run(
                                                    () => _api
                                                        .securityRescan(s.id),
                                                  ),
                                        ),
                                        onTap: () async {
                                          try {
                                            final scan = await _api
                                                .securityScan(s.id);
                                            if (!mounted) return;
                                            setState(() {
                                              _current = scan;
                                              _tabs.index = 0;
                                            });
                                          } catch (e) {
                                            if (!context.mounted) return;
                                            ApiErrors.showSnack(context, ref, e);
                                          }
                                        },
                                      );
                                    },
                                  ),
                              ],
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _card({required String title, required Widget child}) {
    return LaniPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LaniPanelHeader(title: title),
          child,
        ],
      ),
    );
  }
}
