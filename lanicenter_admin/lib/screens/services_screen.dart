import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/widgets/admin_desk_table.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lanicenter_admin/widgets/async_body.dart';

class _EventsFilter {
  const _EventsFilter({this.q = '', this.kind = '', this.page = 1});

  final String q;
  final String kind;
  final int page;

  @override
  bool operator ==(Object other) =>
      other is _EventsFilter &&
      other.q == q &&
      other.kind == kind &&
      other.page == page;

  @override
  int get hashCode => Object.hash(q, kind, page);
}

class _TicketsFilter {
  const _TicketsFilter({this.q = '', this.status = '', this.page = 1});

  final String q;
  final String status;
  final int page;

  @override
  bool operator ==(Object other) =>
      other is _TicketsFilter &&
      other.q == q &&
      other.status == status &&
      other.page == page;

  @override
  int get hashCode => Object.hash(q, status, page);
}

final _eventsProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, _EventsFilter>((ref, f) {
  final phoneLike =
      f.q.startsWith('+') || RegExp(r'^\d{10,}$').hasMatch(f.q);
  return ref.watch(platformApiProvider).listServiceEvents(
        page: f.page,
        pageSize: 40,
        q: f.q.isEmpty || phoneLike ? null : f.q,
        kind: f.kind.isEmpty ? null : f.kind,
        phone: phoneLike ? f.q : null,
      );
});

final _ticketsProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, _TicketsFilter>((ref, f) {
  return ref.watch(platformApiProvider).listOpsTickets(
        page: f.page,
        pageSize: 40,
        q: f.q.isEmpty ? null : f.q,
        status: f.status.isEmpty ? null : f.status,
      );
});

class ServicesScreen extends ConsumerStatefulWidget {
  const ServicesScreen({super.key});

  @override
  ConsumerState<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends ConsumerState<ServicesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final _search = TextEditingController();
  final _phoneAction = TextEditingController();
  String _appliedQ = '';
  String _kind = '';
  String _ticketStatus = 'OPEN';
  int _eventsPage = 1;
  int _ticketsPage = 1;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    _search.dispose();
    _phoneAction.dispose();
    super.dispose();
  }

  _EventsFilter get _ef =>
      _EventsFilter(q: _appliedQ, kind: _kind, page: _eventsPage);

  _TicketsFilter get _tf => _TicketsFilter(
        q: _appliedQ,
        status: _ticketStatus,
        page: _ticketsPage,
      );

  Future<void> _resendOtp() async {
    final phone = _phoneAction.text.trim();
    if (phone.isEmpty || _busy) return;
    final strings = ref.read(stringsProvider);
    setState(() => _busy = true);
    try {
      await ref.read(platformApiProvider).resendServiceOtp(phone: phone);
      if (!mounted) return;
      ApiErrors.showMessage(context, strings.tr('otp_resend_ok'));
      ref.invalidate(_eventsProvider(_ef));
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetAbuse() async {
    final phone = _phoneAction.text.trim();
    if (phone.isEmpty || _busy) return;
    final strings = ref.read(stringsProvider);
    setState(() => _busy = true);
    try {
      await ref.read(platformApiProvider).resetServiceAbuse(
            keyType: 'phone',
            raw: phone,
          );
      if (!mounted) return;
      ApiErrors.showMessage(context, strings.tr('abuse_reset_ok'));
      ref.invalidate(_eventsProvider(_ef));
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setTicketStatus(String id, String status) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(platformApiProvider).patchOpsTicket(
            id: id,
            status: status,
          );
      ref.invalidate(_ticketsProvider(_tf));
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final df = DateFormat.yMMMd().add_Hm();
    final eventsAsync = ref.watch(_eventsProvider(_ef));
    final ticketsAsync = ref.watch(_ticketsProvider(_tf));

    return AdminPage(
      title: strings.tr('services'),
      onRefresh: () async {
        ref.invalidate(_eventsProvider(_ef));
        ref.invalidate(_ticketsProvider(_tf));
      },
      toolbar: AdminToolbar(
        search: LaniSearchField(
          controller: _search,
          hint: strings.tr('services_search_hint'),
          onChanged: (_) {},
          onSubmitted: (value) => setState(() {
            _appliedQ = value.trim();
            _eventsPage = 1;
            _ticketsPage = 1;
          }),
        ),
        actions: [
          AdminPillButton(
            label: strings.tr('search'),
            filled: true,
            onPress: () => setState(() {
              _appliedQ = _search.text.trim();
              _eventsPage = 1;
              _ticketsPage = 1;
            }),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LaniPanel(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  strings.tr('services_phone_actions'),
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, c) {
                    final narrow = c.maxWidth < 720;
                    final field = LaniTextField(
                      controller: _phoneAction,
                      hint: strings.tr('phone'),
                    );
                    final actions = Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        AdminPillButton(
                          label: strings.tr('resend_otp'),
                          filled: true,
                          onPress: _busy ? null : _resendOtp,
                        ),
                        AdminPillButton(
                          label: strings.tr('reset_abuse'),
                          onPress: _busy ? null : _resetAbuse,
                        ),
                      ],
                    );
                    if (narrow) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          field,
                          const SizedBox(height: 10),
                          actions,
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: field),
                        const SizedBox(width: 10),
                        actions,
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          TabBar(
            controller: _tabs,
            labelColor: LaniStaff.primary,
            unselectedLabelColor: Theme.of(context).colorScheme.onSurface,
            indicatorColor: LaniStaff.primary,
            tabs: [
              Tab(text: strings.tr('services_events')),
              Tab(text: strings.tr('ops_inbox')),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                AsyncBody(
                  async: eventsAsync,
                  onRetry: () => ref.invalidate(_eventsProvider(_ef)),
                  builder: (data) {
                    final items = (data['items'] as List? ?? [])
                        .whereType<Map>()
                        .map((e) => Map<String, dynamic>.from(e))
                        .toList();
                    final total = data['total'] as int? ?? items.length;
                    if (items.isEmpty) {
                      return LaniEmptyBody(
                        message: strings.tr('empty'),
                        lottie: LaniLottieAsset.document,
                      );
                    }
                    return Column(
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final k in [
                              '',
                              'otp.send',
                              'otp.fail',
                              'otp.abuse',
                              'otp.verify_fail',
                              'ai.unavailable',
                              'client.incident',
                              'payment.webhook_fail',
                            ])
                              AdminPillButton(
                                filled: _kind == k,
                                label: k.isEmpty ? strings.tr('all') : k,
                                onPress: () => setState(() {
                                  _kind = k;
                                  _eventsPage = 1;
                                }),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Expanded(
                          child: AdminDeskTable(
                            columns: [
                              AdminDeskColumn(strings.tr('server_time')),
                              AdminDeskColumn(strings.tr('kind')),
                              AdminDeskColumn(strings.tr('phone')),
                              AdminDeskColumn(strings.tr('channel')),
                              AdminDeskColumn(strings.tr('status')),
                            ],
                            rows: [
                              for (final row in items)
                                AdminDeskRowData(
                                  cells: [
                                    adminDeskText(
                                      df.format(
                                        (DateTime.tryParse(
                                                  '${row['createdAt'] ?? ''}',
                                                ) ??
                                                DateTime
                                                    .fromMillisecondsSinceEpoch(
                                                  0,
                                                ))
                                            .toLocal(),
                                      ),
                                      numeric: true,
                                    ),
                                    adminDeskText(
                                      '${row['kind'] ?? ''}',
                                      strong: true,
                                    ),
                                    adminDeskText(
                                      '${row['phoneMask'] ?? '—'}',
                                    ),
                                    adminDeskText(
                                      '${row['channel'] ?? '—'}',
                                    ),
                                    adminDeskText(
                                      row['success'] == true
                                          ? 'OK'
                                          : '${row['errorKey'] ?? 'fail'}',
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Text('$total'),
                            const Spacer(),
                            AdminPillButton(
                              label: strings.tr('prev_page'),
                              onPress: _eventsPage <= 1
                                  ? null
                                  : () => setState(() => _eventsPage--),
                            ),
                            const SizedBox(width: 8),
                            AdminPillButton(
                              label: strings.tr('next_page'),
                              onPress: _eventsPage * 40 >= total
                                  ? null
                                  : () => setState(() => _eventsPage++),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
                AsyncBody(
                  async: ticketsAsync,
                  onRetry: () => ref.invalidate(_ticketsProvider(_tf)),
                  builder: (data) {
                    final items = (data['items'] as List? ?? [])
                        .whereType<Map>()
                        .map((e) => Map<String, dynamic>.from(e))
                        .toList();
                    final total = data['total'] as int? ?? items.length;
                    if (items.isEmpty) {
                      return LaniEmptyBody(
                        message: strings.tr('ops_inbox_empty'),
                        lottie: LaniLottieAsset.document,
                      );
                    }
                    return Column(
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final s in [
                              '',
                              'OPEN',
                              'TRIAGED',
                              'RESOLVED',
                              'CLOSED',
                            ])
                              AdminPillButton(
                                filled: _ticketStatus == s,
                                label: s.isEmpty ? strings.tr('all') : s,
                                onPress: () => setState(() {
                                  _ticketStatus = s;
                                  _ticketsPage = 1;
                                }),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Expanded(
                          child: ListView.separated(
                            itemCount: items.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, i) {
                              final t = items[i];
                              final created = DateTime.tryParse(
                                    '${t['createdAt'] ?? ''}',
                                  ) ??
                                  DateTime.fromMillisecondsSinceEpoch(0);
                              return LaniPanel(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  14,
                                  16,
                                  14,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${t['title'] ?? ''}',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 15,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          '${t['status'] ?? ''}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: LaniStaff.primary,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '${t['source'] ?? ''} · ${t['category'] ?? ''} · ${df.format(created.toLocal())}',
                                      style: TextStyle(
                                        color: context
                                            .theme.colors.mutedForeground,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      '${t['summary'] ?? ''}',
                                      style: const TextStyle(height: 1.35),
                                    ),
                                    if ((t['steps'] as String?)
                                            ?.isNotEmpty ==
                                        true) ...[
                                      const SizedBox(height: 10),
                                      Text(
                                        '${t['steps']}',
                                        style: TextStyle(
                                          color: context
                                              .theme.colors.mutedForeground,
                                          height: 1.35,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 12),
                                    Wrap(
                                      spacing: 8,
                                      children: [
                                        AdminPillButton(
                                          label: 'TRIAGED',
                                          onPress: () => _setTicketStatus(
                                            '${t['id']}',
                                            'TRIAGED',
                                          ),
                                        ),
                                        AdminPillButton(
                                          label: 'RESOLVED',
                                          filled: true,
                                          onPress: () => _setTicketStatus(
                                            '${t['id']}',
                                            'RESOLVED',
                                          ),
                                        ),
                                        AdminPillButton(
                                          label: 'CLOSED',
                                          onPress: () => _setTicketStatus(
                                            '${t['id']}',
                                            'CLOSED',
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Text('$total'),
                            const Spacer(),
                            AdminPillButton(
                              label: strings.tr('prev_page'),
                              onPress: _ticketsPage <= 1
                                  ? null
                                  : () => setState(() => _ticketsPage--),
                            ),
                            const SizedBox(width: 8),
                            AdminPillButton(
                              label: strings.tr('next_page'),
                              onPress: _ticketsPage * 40 >= total
                                  ? null
                                  : () => setState(() => _ticketsPage++),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
