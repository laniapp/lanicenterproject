import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lani_design/lani_design.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/l10n/status_labels.dart';
import 'package:lanicenter_admin/models/platform_dashboard.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/widgets/admin_desk_table.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lanicenter_admin/widgets/async_body.dart';

class AuditFilter {
  const AuditFilter({this.action = '', this.page = 1});
  final String action;
  final int page;

  @override
  bool operator ==(Object other) =>
      other is AuditFilter && other.action == action && other.page == page;

  @override
  int get hashCode => Object.hash(action, page);
}

final auditLogsProvider = FutureProvider.autoDispose
    .family<List<AuditLogEntry>, AuditFilter>((ref, f) {
  return ref.watch(platformApiProvider).auditLogs(
        page: f.page,
        pageSize: 40,
        action: f.action.isEmpty ? null : f.action,
      );
});

class AuditLogsScreen extends ConsumerStatefulWidget {
  const AuditLogsScreen({super.key});

  @override
  ConsumerState<AuditLogsScreen> createState() => _AuditLogsScreenState();
}

class _AuditLogsScreenState extends ConsumerState<AuditLogsScreen> {
  final _action = TextEditingController();
  String _appliedAction = '';
  int _page = 1;
  bool _exporting = false;

  @override
  void dispose() {
    _action.dispose();
    super.dispose();
  }

  AuditFilter get _f => AuditFilter(action: _appliedAction, page: _page);

  Future<void> _export() async {
    if (_exporting) return;
    final strings = ref.read(stringsProvider);
    setState(() => _exporting = true);
    try {
      final bytes = await ref.read(platformApiProvider).exportAuditLogs(
            action: _appliedAction.isEmpty ? null : _appliedAction,
          );
      final f = File(
        '${Directory.systemTemp.path}/platform-audit.csv',
      );
      await f.writeAsBytes(bytes);
      // ignore: avoid_print
      await Process.run('xdg-open', [f.path]);
      if (mounted) {
        ApiErrors.showMessage(
          context,
          strings.tr('export_done'),
        );
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(auditLogsProvider(_f));
    final df = DateFormat.yMMMd().add_Hm();

    return AdminPage(
      title: strings.tr('audit_logs'),
      onRefresh: () async => ref.invalidate(auditLogsProvider(_f)),
      actions: [
        AdminHeaderAction(
          icon: _exporting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: FCircularProgress(),
                )
              : const Icon(FLucideIcons.download),
          tooltip: strings.tr('export'),
          onPress: _exporting ? null : _export,
        ),
      ],
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: LaniTextField(
                  controller: _action,
                  label: strings.tr('action_filter'),
                ),
              ),
              const SizedBox(width: 8),
              AdminActionSlot(
                child: LaniOutlineButton(
                  expand: false,
                  label: strings.tr('search'),
                  onPress: () => setState(() {
                    _appliedAction = _action.text.trim();
                    _page = 1;
                  }),
                ),
              ),
              const SizedBox(width: 8),
              AdminActionSlot(
                child: LaniOutlineButton(
                  expand: false,
                  label: strings.tr('export'),
                  onPress: _exporting ? null : _export,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: AsyncBody(
              async: async,
              onRetry: () => ref.invalidate(auditLogsProvider(_f)),
              builder: (logs) {
                if (logs.isEmpty) {
                  return LaniEmptyBody(
                    message: strings.tr('empty'),
                    lottie: LaniLottieAsset.document,
                  );
                }
                return Column(
                  children: [
                    Expanded(
                      child: adminIsDesktop(context)
                          ? AdminDeskTable(
                              columns: [
                                AdminDeskColumn(strings.tr('audit_logs'), flex: 2),
                                AdminDeskColumn(strings.tr('email'), flex: 2),
                                AdminDeskColumn(strings.tr('orders'), flex: 2),
                                AdminDeskColumn(strings.tr('server_time')),
                              ],
                              rows: [
                                for (final row in logs)
                                  AdminDeskRowData(
                                    onTap: () {
                                      LaniMotion.lightHaptic();
                                      showLaniSheet<void>(
                                        context: context,
                                        title: auditActionLabel(strings, row.action),
                                        expandBody: false,
                                        mainAxisMaxRatio: 0.5,
                                        builder: (ctx) => Padding(
                                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                                          child: Text(
                                            [
                                              '${row.actorName ?? ''} ${row.actorEmail ?? ''}'.trim(),
                                              '${row.targetType}${row.targetId != null ? ' · ${row.targetId}' : ''}',
                                              if (row.ip != null)
                                                strings.tr('kyc_field_ip', {'ip': '${row.ip}'}),
                                              df.format(row.createdAt.toLocal()),
                                            ].where((e) => e.isNotEmpty).join('\n'),
                                          ),
                                        ),
                                      );
                                    },
                                    cells: [
                                      adminDeskText(
                                        auditActionLabel(strings, row.action),
                                        strong: true,
                                      ),
                                      adminDeskText(
                                        '${row.actorName ?? ''} ${row.actorEmail ?? ''}'.trim(),
                                      ),
                                      adminDeskText(
                                        '${row.targetType}${row.targetId != null ? ' · ${row.targetId}' : ''}',
                                      ),
                                      adminDeskText(
                                        df.format(row.createdAt.toLocal()),
                                        numeric: true,
                                      ),
                                    ],
                                  ),
                              ],
                            )
                          : ListView(
                        padding: const EdgeInsets.only(bottom: 8),
                        children: [
                          LaniTgSection(
                            margin: EdgeInsets.zero,
                            children: [
                              for (var i = 0; i < logs.length; i++)
                                LaniFadeRise(
                                  delay: Duration(
                                    milliseconds: 28 * i.clamp(0, 14),
                                  ),
                                  child: LaniTgCell(
                                    title: auditActionLabel(
                                      strings,
                                      logs[i].action,
                                    ),
                                    subtitle: [
                                      if (logs[i].actorName != null ||
                                          logs[i].actorEmail != null)
                                        '${logs[i].actorName ?? ''} ${logs[i].actorEmail ?? ''}'
                                            .trim(),
                                      '${logs[i].targetType}${logs[i].targetId != null ? ' · ${logs[i].targetId}' : ''}',
                                      if (logs[i].ip != null)
                                        strings.tr('kyc_field_ip', {
                                          'ip': '${logs[i].ip}',
                                        }),
                                      df.format(
                                        logs[i].createdAt.toLocal(),
                                      ),
                                    ]
                                        .where((e) => e.isNotEmpty)
                                        .join(' · '),
                                    leading: Icon(
                                      FLucideIcons.history,
                                      color: LaniStaff.primary,
                                      size: 22,
                                    ),
                                    showDivider: i < logs.length - 1,
                                    onTap: () {
                                      LaniMotion.lightHaptic();
                                      final row = logs[i];
                                      showLaniSheet<void>(
                                        context: context,
                                        title: auditActionLabel(
                                          strings,
                                          row.action,
                                        ),
                                        expandBody: false,
                                        mainAxisMaxRatio: 0.5,
                                        builder: (ctx) => Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                            16,
                                            8,
                                            16,
                                            24,
                                          ),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              Text(
                                                '${row.actorName ?? ''} ${row.actorEmail ?? ''}'
                                                    .trim(),
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                '${row.targetType}${row.targetId != null ? ' · ${row.targetId}' : ''}',
                                              ),
                                              if (row.ip != null) ...[
                                                const SizedBox(height: 6),
                                                Text(
                                                  strings.tr('kyc_field_ip', {
                                                    'ip': '${row.ip}',
                                                  }),
                                                ),
                                              ],
                                              const SizedBox(height: 6),
                                              Text(
                                                df.format(
                                                  row.createdAt.toLocal(),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AdminActionSlot(
                          child: LaniOutlineButton(
                            expand: false,
                            size: FButtonSizeVariant.sm,
                            label: strings.tr('prev_page'),
                            onPress: _page > 1
                                ? () => setState(() => _page -= 1)
                                : null,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Text('${strings.tr('page')} $_page'),
                        ),
                        AdminActionSlot(
                          child: LaniOutlineButton(
                            expand: false,
                            size: FButtonSizeVariant.sm,
                            label: strings.tr('next_page'),
                            onPress: logs.length >= 40
                                ? () => setState(() => _page += 1)
                                : null,
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
