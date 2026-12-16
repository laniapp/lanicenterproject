import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/widgets/admin_desk_table.dart';
import 'package:lanicenter_admin/widgets/admin_ease_drawer.dart';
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
  String _sendApp = 'buyer';
  String _sendChannel = 'whatsapp';
  int _eventsPage = 1;
  int _ticketsPage = 1;
  bool _busy = false;
  String? _inspectId;
  Map<String, dynamic>? _inspectSnapshot;

  void _openTicket(Map<String, dynamic> ticket) {
    setState(() {
      _inspectId = '${ticket['id']}';
      _inspectSnapshot = ticket;
    });
  }

  void _closeTicket() {
    setState(() {
      _inspectId = null;
      _inspectSnapshot = null;
    });
  }

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: 2,
      vsync: this,
      animationDuration: LaniMotion.fast,
    );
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

  String _svc(String key, String ckb, String bad, String ar, String en) {
    final lang = ref.watch(localeProvider);
    final fallback = switch (lang) {
      AppLang.ckb => ckb,
      AppLang.bad => bad,
      AppLang.ar => ar,
      AppLang.en => en,
    };
    return ref.watch(stringsProvider).softMin(key, fallback);
  }

  String _kindLabel(String kind) {
    return switch (kind) {
      'otp.send' => _svc('svc_kind_otp_send', 'ناردنی کۆد', 'ھنارتنا کۆدی', 'إرسال الرمز', 'Code sent'),
      'otp.fail' => _svc('svc_kind_otp_fail', 'نەناردنی کۆد', 'نەھنارتنا کۆدی', 'فشل الإرسال', 'Code failed'),
      'otp.abuse' => _svc('svc_kind_otp_abuse', 'سنووری ڕۆژانە', 'سنوورێ ڕۆژانە', 'حد اليوم', 'Daily limit'),
      'otp.verify_ok' => _svc('svc_kind_otp_verify_ok', 'کۆدەکە ڕاست بوو', 'کۆد ڕاست بوو', 'الرمز صحيح', 'Code matched'),
      'otp.verify_fail' => _svc('svc_kind_otp_verify_fail', 'کۆدەکە ھەڵە بوو', 'کۆد خەلەت بوو', 'الرمز خاطئ', 'Code was wrong'),
      'ai.unavailable' => _svc('svc_kind_ai_unavailable', 'زیرەکی بەردەست نییە', 'زیرەکی بەردەست نینە', 'الذكاء غير متاح', 'Assistant unavailable'),
      'client.incident' => _svc('svc_kind_client_incident', 'کێشەی ئەپ', 'کێشەیا ئەپی', 'مشكلة في التطبيق', 'App problem'),
      'client.repair' => _svc('svc_kind_client_repair', 'چاککردنەوەی ئەپ', 'چاککرنا ئەپی', 'إصلاح التطبيق', 'App repair'),
      'payment.webhook_fail' => _svc('svc_kind_payment_webhook_fail', 'شکستی پارەدان', 'سەرنەکەفتنا پارەدانێ', 'فشل الدفع', 'Payment failed'),
      'kyc.upload_fail' => _svc('svc_kind_kyc_upload_fail', 'شکستی بەڵگە', 'سەرنەکەفتنا بەڵگەیێ', 'فشل المستند', 'Document failed'),
      'push.fail' => _svc('svc_kind_push_fail', 'شکستی ئاگاداری', 'سەرنەکەفتنا ئاگاداریێ', 'فشل الإشعار', 'Notification failed'),
      _ => kind,
    };
  }

  String _channelLabel(String channel) {
    return switch (channel) {
      'whatsapp' => _svc('svc_channel_whatsapp', 'واتسئاپ', 'واتسئاپ', 'واتساب', 'WhatsApp'),
      'sms' => _svc('svc_channel_sms', 'کورتەنامە', 'نامەیا کورت', 'رسالة قصيرة', 'SMS'),
      'whatsapp-sms' => _svc('svc_channel_whatsapp_sms', 'واتسئاپ و کورتەنامە', 'واتسئاپ و نامەیا کورت', 'واتساب ثم رسالة', 'WhatsApp then SMS'),
      _ => channel,
    };
  }

  String _statusLabel(String status) {
    return switch (status) {
      'OPEN' => _svc('svc_status_open', 'کراوە', 'ڤەکری', 'مفتوح', 'Open'),
      'TRIAGED' => _svc('svc_status_triaged', 'پێداچوونەوە', 'پشکنین', 'قيد المراجعة', 'In review'),
      'RESOLVED' => _svc('svc_status_resolved', 'چارەسەر کرا', 'چارەسەرکری', 'تم الحل', 'Resolved'),
      'CLOSED' => _svc('svc_status_closed', 'داخرا', 'گرتی', 'مغلق', 'Closed'),
      _ => status,
    };
  }

  Future<void> _resendOtp() async {
    final phone = _phoneAction.text.trim();
    final strings = ref.read(stringsProvider);
    if (phone.isEmpty) {
      if (mounted) {
        ApiErrors.showMessage(context, strings.tr('phone'));
      }
      return;
    }
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(platformApiProvider).resendServiceOtp(
            phone: phone,
            app: _sendApp,
            channel: _sendChannel,
          );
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
    final strings = ref.read(stringsProvider);
    if (phone.isEmpty) {
      if (mounted) ApiErrors.showMessage(context, strings.tr('phone'));
      return;
    }
    if (_busy) return;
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
    Map<String, dynamic>? inspected;
    if (_inspectId != null) {
      final raw = ticketsAsync.asData?.value['items'];
      if (raw is List) {
        for (final row in raw) {
          if (row is Map && '${row['id']}' == _inspectId) {
            inspected = Map<String, dynamic>.from(row);
            break;
          }
        }
      }
      inspected ??= _inspectSnapshot;
    }
    final screenW = MediaQuery.sizeOf(context).width;
    final inspectorWidth = screenW >= 960
        ? 400.0
        : math.min(440.0, math.max(280.0, screenW - 24));

    return PopScope(
      canPop: inspected == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _inspectId != null) _closeTicket();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          AdminPage(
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
                      label: strings.tr('phone'),
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _resendOtp(),
                      onChanged: (_) => setState(() {}),
                    );
                    final actions = Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        AdminPillButton(
                          label: _svc('svc_app_buyer', 'کڕیار', 'کڕیار', 'المشتري', 'Buyer'),
                          filled: _sendApp == 'buyer',
                          onPress: () => setState(() => _sendApp = 'buyer'),
                        ),
                        AdminPillButton(
                          label: _svc('svc_app_supplier', 'فرۆشیار', 'فرۆشیار', 'البائع', 'Seller'),
                          filled: _sendApp == 'supplier',
                          onPress: () => setState(() => _sendApp = 'supplier'),
                        ),
                        AdminPillButton(
                          label: _channelLabel('whatsapp'),
                          filled: _sendChannel == 'whatsapp',
                          onPress: () => setState(() => _sendChannel = 'whatsapp'),
                        ),
                        AdminPillButton(
                          label: _channelLabel('sms'),
                          filled: _sendChannel == 'sms',
                          onPress: () => setState(() => _sendChannel = 'sms'),
                        ),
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
            splashFactory: NoSplash.splashFactory,
            overlayColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.pressed)) {
                return LaniStaff.primarySoft.withValues(alpha: 0.35);
              }
              return null;
            }),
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
                                label: k.isEmpty ? strings.tr('all') : _kindLabel(k),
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
                                  onTap: () {
                                    final phone =
                                        '${row['phone'] ?? ''}'.trim();
                                    if (phone.isEmpty) return;
                                    setState(() => _phoneAction.text = phone);
                                  },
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
                                      _kindLabel('${row['kind'] ?? ''}'),
                                      strong: true,
                                    ),
                                    adminDeskText(
                                      '${row['phone'] ?? row['phoneMask'] ?? '—'}',
                                      numeric: true,
                                    ),
                                    adminDeskText(
                                      () {
                                        final channel = '${row['channel'] ?? ''}';
                                        return channel.isEmpty
                                            ? '—'
                                            : _channelLabel(channel);
                                      }(),
                                    ),
                                    adminDeskText(
                                      row['success'] == true
                                          ? _svc('svc_ok', 'سەرکەوتوو', 'سەرکەفت', 'تم', 'OK')
                                          : _svc('svc_fail', 'سەرنەکەوت', 'سەرنەکەفت', 'فشل', 'Failed'),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Text(
                              '$total',
                              style: const TextStyle(
                                fontFeatures: [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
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
                                label: s.isEmpty ? strings.tr('all') : _statusLabel(s),
                                onPress: () => setState(() {
                                  _ticketStatus = s;
                                  _ticketsPage = 1;
                                }),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Expanded(
                          child: AnimatedSwitcher(
                            duration: LaniMotion.fast,
                            switchInCurve: LaniMotion.easeOut,
                            switchOutCurve: LaniMotion.easeOut,
                            layoutBuilder: (current, previous) => Stack(
                              fit: StackFit.expand,
                              children: [
                                ...previous,
                                ?current,
                              ],
                            ),
                            child: items.isEmpty
                                ? LaniEmptyBody(
                                    key: ValueKey('empty-$_ticketStatus'),
                                    message: strings.tr('ops_inbox_empty'),
                                    lottie: LaniLottieAsset.document,
                                  )
                                : ListView.separated(
                            key: ValueKey('$_ticketStatus-$_ticketsPage'),
                            itemCount: items.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, i) {
                              final t = items[i];
                              final created = DateTime.tryParse(
                                    '${t['createdAt'] ?? ''}',
                                  ) ??
                                  DateTime.fromMillisecondsSinceEpoch(0);
                              final staggerMs = math.min(i * 40, 160);
                              final when = df.format(created.toLocal());
                              final metaStyle = TextStyle(
                                color: context.theme.colors.mutedForeground,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              );
                              return LaniFadeRise(
                                key: ValueKey('${t['id']}'),
                                delay: Duration(milliseconds: staggerMs),
                                duration: LaniMotion.fast,
                                offset: 0.014,
                                child: LaniPanel(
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
                                    LaniSpringTap(
                                      onTap: () => _openTicket(t),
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
                                        AnimatedSwitcher(
                                          duration: LaniMotion.fast,
                                          switchInCurve: LaniMotion.easeOut,
                                          switchOutCurve: LaniMotion.easeOut,
                                          child: Text(
                                            _statusLabel('${t['status'] ?? ''}'),
                                            key: ValueKey('${t['status']}'),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              color: LaniStaff.primary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text.rich(
                                      TextSpan(
                                        children: [
                                          TextSpan(
                                            text:
                                                '${t['source'] ?? ''} · ${t['category'] ?? ''} · ',
                                          ),
                                          TextSpan(
                                            text: when,
                                            style: const TextStyle(
                                              fontFeatures: [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      style: metaStyle,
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
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Wrap(
                                      spacing: 8,
                                      children: [
                                        AdminPillButton(
                                          label: _statusLabel('TRIAGED'),
                                          onPress: () => _setTicketStatus(
                                            '${t['id']}',
                                            'TRIAGED',
                                          ),
                                        ),
                                        AdminPillButton(
                                          label: _statusLabel('RESOLVED'),
                                          filled: true,
                                          onPress: () => _setTicketStatus(
                                            '${t['id']}',
                                            'RESOLVED',
                                          ),
                                        ),
                                        AdminPillButton(
                                          label: _statusLabel('CLOSED'),
                                          onPress: () => _setTicketStatus(
                                            '${t['id']}',
                                            'CLOSED',
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              );
                            },
                          ),
                            ),
                        ),
                        if (items.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Text(
                              '$total',
                              style: const TextStyle(
                                fontFeatures: [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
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
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
          ),
          AdminEaseDrawer(
            open: inspected != null,
            fromEnd: true,
            onClose: _closeTicket,
            panelWidth: inspectorWidth,
            child: inspected == null
                ? const SizedBox.shrink()
                : _TicketInspector(
                    ticket: inspected,
                    createdLabel: df.format(
                      ((DateTime.tryParse('${inspected['createdAt'] ?? ''}') ??
                              DateTime.fromMillisecondsSinceEpoch(0))
                          .toLocal()),
                    ),
                    statusLabel: _statusLabel('${inspected['status'] ?? ''}'),
                    backLabel: strings.tr('back'),
                    triagedLabel: _statusLabel('TRIAGED'),
                    resolvedLabel: _statusLabel('RESOLVED'),
                    closedLabel: _statusLabel('CLOSED'),
                    onClose: _closeTicket,
                    onStatus: _setTicketStatus,
                  ),
          ),
        ],
      ),
    );
  }
}

class _TicketInspector extends StatelessWidget {
  const _TicketInspector({
    required this.ticket,
    required this.createdLabel,
    required this.statusLabel,
    required this.backLabel,
    required this.triagedLabel,
    required this.resolvedLabel,
    required this.closedLabel,
    required this.onClose,
    required this.onStatus,
  });

  final Map<String, dynamic> ticket;
  final String createdLabel;
  final String statusLabel;
  final String backLabel;
  final String triagedLabel;
  final String resolvedLabel;
  final String closedLabel;
  final VoidCallback onClose;
  final Future<void> Function(String id, String status) onStatus;

  @override
  Widget build(BuildContext context) {
    final muted = context.theme.colors.mutedForeground;
    final steps = '${ticket['steps'] ?? ''}';
    return SafeArea(
      child: LaniFadeRise(
        key: ValueKey('${ticket['id']}'),
        duration: LaniMotion.fast,
        offset: 0.02,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${ticket['title'] ?? ''}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  LaniSpringTap(
                    onTap: onClose,
                    child: Semantics(
                      button: true,
                      label: backLabel,
                      child: const Padding(
                        padding: EdgeInsets.all(12),
                        child: Icon(
                          FLucideIcons.x,
                          size: 18,
                          color: LaniStaff.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 24),
                children: [
                  AnimatedSwitcher(
                    duration: LaniMotion.fast,
                    switchInCurve: LaniMotion.easeOut,
                    switchOutCurve: LaniMotion.easeOut,
                    child: Text(
                      statusLabel,
                      key: ValueKey(statusLabel),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: LaniStaff.primary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text:
                              '${ticket['source'] ?? ''} · ${ticket['category'] ?? ''} · ',
                        ),
                        TextSpan(
                          text: createdLabel,
                          style: const TextStyle(
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    style: TextStyle(
                      color: muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '${ticket['summary'] ?? ''}',
                    style: const TextStyle(height: 1.35),
                  ),
                  if (steps.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      steps,
                      style: TextStyle(color: muted, height: 1.35, fontSize: 13),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      AdminPillButton(
                        label: triagedLabel,
                        onPress: () => onStatus('${ticket['id']}', 'TRIAGED'),
                      ),
                      AdminPillButton(
                        label: resolvedLabel,
                        filled: true,
                        onPress: () => onStatus('${ticket['id']}', 'RESOLVED'),
                      ),
                      AdminPillButton(
                        label: closedLabel,
                        onPress: () => onStatus('${ticket['id']}', 'CLOSED'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
