import 'dart:async';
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
import 'package:lanicenter_admin/widgets/lani_native_glass.dart';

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
  const _TicketsFilter({
    this.q = '',
    this.status = '',
    this.source = '',
    this.page = 1,
  });

  final String q;
  final String status;
  final String source;
  final int page;

  @override
  bool operator ==(Object other) =>
      other is _TicketsFilter &&
      other.q == q &&
      other.status == status &&
      other.source == source &&
      other.page == page;

  @override
  int get hashCode => Object.hash(q, status, source, page);
}

List<String> _crumbLines(Object? raw) {
  if (raw is List) {
    return [
      for (final item in raw)
        if (_crumbText(item).isNotEmpty) _crumbText(item),
    ].take(8).toList();
  }
  if (raw is Map) {
    final text = _crumbText(raw);
    if (text.isNotEmpty) return [text];
  }
  if (raw is String && raw.trim().isNotEmpty) return [raw.trim()];
  return const [];
}

String _crumbText(Object? item) {
  if (item is Map) {
    final msg = item['message'] ?? item['msg'] ?? item['text'] ?? item['raw'];
    if (msg != null && '$msg'.trim().isNotEmpty) return '$msg'.trim();
    final route = item['route'] ?? item['screen'] ?? item['path'];
    if (route != null && '$route'.trim().isNotEmpty) return '$route'.trim();
  }
  return '$item'.trim();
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
        source: f.source.isEmpty ? null : f.source,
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
  String _ticketSource = '';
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
        source: _ticketSource,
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
      'otp.send' => _svc('svc_kind_otp_send', 'کۆد نێردرا', 'ھنارتنا کۆدی', 'إرسال الرمز', 'Code sent'),
      'otp.fail' => _svc('svc_kind_otp_fail', 'کۆد نەنێردرا', 'نەھنارتنا کۆدی', 'فشل الإرسال', 'Code failed'),
      'otp.abuse' => _svc('svc_kind_otp_abuse', 'سنووری ڕۆژانە', 'سنوورێ ڕۆژانە', 'حد اليوم', 'Daily limit'),
      'otp.verify_ok' => _svc('svc_kind_otp_verify_ok', 'کۆدەکە ڕاست بوو', 'کۆد ڕاست بوو', 'الرمز صحيح', 'Code matched'),
      'otp.verify_fail' => _svc('svc_kind_otp_verify_fail', 'کۆدەکە ھەڵە بوو', 'کۆد خەلەت بوو', 'الرمز خاطئ', 'Code was wrong'),
      'ai.unavailable' => _svc('svc_kind_ai_unavailable', 'یاریدەدەر بەردەست نییە', 'زیرەکی بەردەست نینە', 'الذكاء غير متاح', 'Assistant unavailable'),
      'client.incident' => _svc('svc_kind_client_incident', 'کێشەی ئەپ', 'کێشەیا ئەپی', 'مشكلة في التطبيق', 'App problem'),
      'client.repair' => _svc('svc_kind_client_repair', 'چاککردنەوەی ئەپ', 'چاککرنا ئەپی', 'إصلاح التطبيق', 'App repair'),
      'payment.webhook_fail' => _svc('svc_kind_payment_webhook_fail', 'پارەدانەکە سەرکەوتوو نەبوو', 'سەرنەکەفتنا پارەدانێ', 'فشل الدفع', 'Payment failed'),
      'kyc.upload_fail' => _svc('svc_kind_kyc_upload_fail', 'بەڵگەکە بار نەکرا', 'سەرنەکەفتنا بەڵگەیێ', 'فشل المستند', 'Document failed'),
      'push.fail' => _svc('svc_kind_push_fail', 'ئاگادارییەکە نەنێردرا', 'سەرنەکەفتنا ئاگاداریێ', 'فشل الإشعار', 'Notification failed'),
      _ => kind,
    };
  }

  String _channelLabel(String channel) {
    return switch (channel) {
      'whatsapp' => _svc('svc_channel_whatsapp', 'واتساپ', 'واتسئاپ', 'واتساب', 'WhatsApp'),
      'sms' => _svc('svc_channel_sms', 'کورتەنامە', 'نامەیا کورت', 'رسالة قصيرة', 'SMS'),
      'whatsapp-sms' => _svc('svc_channel_whatsapp_sms', 'واتساپ و کورتەنامە', 'واتسئاپ و نامەیا کورت', 'واتساب ثم رسالة', 'WhatsApp then SMS'),
      _ => channel,
    };
  }

  String _statusLabel(String status) {
    return switch (status) {
      'OPEN' => _svc('svc_status_open', 'کراوە', 'ڤەکری', 'مفتوح', 'Open'),
      'TRIAGED' => _svc('svc_status_triaged', 'لە پشکنیندایە', 'پشکنین', 'قيد المراجعة', 'In review'),
      'RESOLVED' => _svc('svc_status_resolved', 'چارەسەر کراوە', 'چارەسەرکری', 'تم الحل', 'Resolved'),
      'CLOSED' => _svc('svc_status_closed', 'داخراوە', 'گرتی', 'مغلق', 'Closed'),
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
      final res = await ref.read(platformApiProvider).patchOpsTicket(
            id: id,
            status: status,
          );
      if (!mounted) return;
      if (_inspectId == id) {
        final snap = Map<String, dynamic>.from(_inspectSnapshot ?? {});
        snap['id'] = id;
        snap['status'] = status;
        final ticket = res['ticket'];
        if (ticket is Map) {
          if (ticket['resolvedAt'] != null) {
            snap['resolvedAt'] = ticket['resolvedAt'];
          }
          if (ticket['assigneeId'] != null) {
            snap['assigneeId'] = ticket['assigneeId'];
          }
        }
        _inspectSnapshot = snap;
      }
      ref.invalidate(_ticketsProvider(_tf));
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Duration _motion(BuildContext context) =>
      LaniMotion.reduced(context) ? Duration.zero : LaniMotion.fast;

  String _sourceLabel(String source) {
    return switch (source) {
      'BUYER' => _svc(
          'svc_source_buyer',
          'کڕیار',
          'کڕیار',
          'المشتري',
          'Buyer',
        ),
      'SUPPLIER' => _svc(
          'svc_source_supplier',
          'فرۆشیار',
          'فرۆشیار',
          'البائع',
          'Seller',
        ),
      'SYSTEM' => _svc(
          'svc_source_system',
          'سیستەم',
          'سیستەم',
          'النظام',
          'System',
        ),
      'OPERATOR' => _svc(
          'svc_source_operator',
          'کارمەند',
          'کارمەند',
          'الموظف',
          'Operator',
        ),
      _ => source,
    };
  }

  Widget _choiceChip({
    required String label,
    required bool selected,
    required VoidCallback onSelect,
  }) {
    return LaniFilterChip(
      label: label,
      selected: selected,
      onSelected: (_) => onSelect(),
    );
  }

  void _showAllEvents() {
    setState(() {
      _kind = '';
      _appliedQ = '';
      _search.clear();
      _eventsPage = 1;
      _ticketsPage = 1;
    });
  }

  void _showAllTickets() {
    setState(() {
      _ticketStatus = '';
      _ticketSource = '';
      _appliedQ = '';
      _search.clear();
      _eventsPage = 1;
      _ticketsPage = 1;
    });
  }

  Widget _statusActions(String id, String current) {
    Widget button(String status, {bool filled = false}) {
      final same = current == status;
      return AdminPillButton(
        label: _statusLabel(status),
        filled: filled,
        onPress: _busy || same ? null : () => _setTicketStatus(id, status),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        button('TRIAGED'),
        button('RESOLVED', filled: true),
        button('CLOSED'),
      ],
    );
  }

  List<_InspectFact> _ticketFacts(Map<String, dynamic> ticket, DateFormat df) {
    final strings = ref.watch(stringsProvider);
    final facts = <_InspectFact>[];
    void add(String label, Object? raw, {bool numeric = false}) {
      if (raw == null) return;
      final value = '$raw'.trim();
      if (value.isEmpty || value == 'null') return;
      facts.add(_InspectFact(label, value, numeric: numeric));
    }

    add(strings.tr('svc_field_error'), ticket['errorKey']);
    add(strings.tr('phone'), ticket['phoneMask'], numeric: true);
    add(strings.tr('svc_field_platform'), ticket['platform']);
    add(strings.tr('svc_field_version'), ticket['appVersion'], numeric: true);
    add(strings.tr('svc_field_device'), ticket['deviceInfo']);
    add(strings.tr('buyer_field_id'), ticket['buyerId'], numeric: true);
    add(strings.tr('seller_id'), ticket['sellerId'], numeric: true);
    add(strings.tr('people_staff'), ticket['staffId'], numeric: true);
    final resolved = DateTime.tryParse('${ticket['resolvedAt'] ?? ''}');
    if (resolved != null) {
      add(
        strings.tr('svc_field_resolved'),
        df.format(resolved.toLocal()),
        numeric: true,
      );
    }
    return facts;
  }

  void _applySearch(String value) {
    unawaited(LaniNativeGlass.haptic());
    setState(() {
      _appliedQ = value.trim();
      _eventsPage = 1;
      _ticketsPage = 1;
    });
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
        search: LaniOpsGlassSearch(
          controller: _search,
          hint: strings.tr('services_search_hint'),
          localeCode: ref.watch(localeProvider).code,
          onSubmitted: _applySearch,
        ),
        actions: [
          AdminPillButton(
            label: strings.tr('search'),
            filled: true,
            onPress: () => _applySearch(_search.text),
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
                        _choiceChip(
                          label: _svc(
                            'svc_app_buyer',
                            'کڕیار',
                            'کڕیار',
                            'المشتري',
                            'Buyer',
                          ),
                          selected: _sendApp == 'buyer',
                          onSelect: () => setState(() => _sendApp = 'buyer'),
                        ),
                        _choiceChip(
                          label: _svc(
                            'svc_app_supplier',
                            'فرۆشیار',
                            'فرۆشیار',
                            'البائع',
                            'Seller',
                          ),
                          selected: _sendApp == 'supplier',
                          onSelect: () =>
                              setState(() => _sendApp = 'supplier'),
                        ),
                        _choiceChip(
                          label: _channelLabel('whatsapp'),
                          selected: _sendChannel == 'whatsapp',
                          onSelect: () =>
                              setState(() => _sendChannel = 'whatsapp'),
                        ),
                        _choiceChip(
                          label: _channelLabel('sms'),
                          selected: _sendChannel == 'sms',
                          onSelect: () => setState(() => _sendChannel = 'sms'),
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
                    final eventsFiltered =
                        _kind.isNotEmpty || _appliedQ.isNotEmpty;
                    final motion = _motion(context);
                    return Column(
                      children: [
                        AnimatedSize(
                          duration: motion,
                          reverseDuration: motion,
                          curve: LaniMotion.easeOut,
                          alignment: AlignmentDirectional.topStart,
                          child: Wrap(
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
                                _choiceChip(
                                  label: k.isEmpty
                                      ? strings.tr('all')
                                      : _kindLabel(k),
                                  selected: _kind == k,
                                  onSelect: () => setState(() {
                                    _kind = k;
                                    _eventsPage = 1;
                                  }),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (items.isEmpty)
                          Expanded(
                            child: LaniEmptyBody(
                              message: strings.tr(
                                eventsFiltered
                                    ? 'ops_events_empty_filtered'
                                    : 'ops_events_empty',
                              ),
                              lottie: LaniLottieAsset.document,
                              actionLabel: eventsFiltered
                                  ? strings.tr('ops_events_show_all')
                                  : null,
                              onAction:
                                  eventsFiltered ? _showAllEvents : null,
                            ),
                          )
                        else ...[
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
          : _svc('svc_fail', 'سەرنەکەوتوو', 'سەرنەکەفت', 'فشل', 'Failed'),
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
                    final ticketsFiltered = _ticketStatus.isNotEmpty ||
                        _ticketSource.isNotEmpty ||
                        _appliedQ.isNotEmpty;
                    final motion = _motion(context);
                    return Column(
                      children: [
                        AnimatedSize(
                          duration: motion,
                          reverseDuration: motion,
                          curve: LaniMotion.easeOut,
                          alignment: AlignmentDirectional.topStart,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                strings.tr('status'),
                                style: TextStyle(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 8),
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
                                    _choiceChip(
                                      label: s.isEmpty
                                          ? strings.tr('all')
                                          : _statusLabel(s),
                                      selected: _ticketStatus == s,
                                      onSelect: () => setState(() {
                                        _ticketStatus = s;
                                        _ticketsPage = 1;
                                      }),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                strings.tr('svc_field_source'),
                                style: TextStyle(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final s in [
                                    '',
                                    'BUYER',
                                    'SUPPLIER',
                                    'SYSTEM',
                                    'OPERATOR',
                                  ])
                                    _choiceChip(
                                      label: s.isEmpty
                                          ? strings.tr('all')
                                          : _sourceLabel(s),
                                      selected: _ticketSource == s,
                                      onSelect: () => setState(() {
                                        _ticketSource = s;
                                        _ticketsPage = 1;
                                      }),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Expanded(
                          child: AnimatedSwitcher(
                            duration: motion,
                            reverseDuration: motion,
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
                                    key: ValueKey(
                                      'empty-$_ticketStatus-$_ticketSource-$_appliedQ',
                                    ),
                                    message: strings.tr(
                                      ticketsFiltered
                                          ? 'ops_inbox_empty_filtered'
                                          : 'ops_inbox_empty',
                                    ),
                                    lottie: LaniLottieAsset.document,
                                    actionLabel: ticketsFiltered
                                        ? strings.tr('ops_inbox_show_all')
                                        : null,
                                    onAction: ticketsFiltered
                                        ? _showAllTickets
                                        : null,
                                  )
                                : ListView.separated(
                            key: ValueKey(
                              '$_ticketStatus-$_ticketSource-$_ticketsPage',
                            ),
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
                                selected: _inspectId == '${t['id']}',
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
                                          duration: motion,
                                          reverseDuration: motion,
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
                                                '${_sourceLabel('${t['source'] ?? ''}')} · ${t['category'] ?? ''} · ',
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
                                    _statusActions(
                                      '${t['id']}',
                                      '${t['status'] ?? ''}',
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
                    sourceLabel: _sourceLabel('${inspected['source'] ?? ''}'),
                    backLabel: strings.tr('back'),
                    reportLabel: strings.tr('svc_field_report'),
                    stepsLabel: strings.tr('svc_field_steps'),
                    beforeLabel: strings.tr('svc_field_before'),
                    facts: _ticketFacts(inspected, df),
                    crumbs: _crumbLines(inspected['breadcrumbs']),
                    actions: _statusActions(
                      '${inspected['id']}',
                      '${inspected['status'] ?? ''}',
                    ),
                    onClose: _closeTicket,
                  ),
          ),
        ],
      ),
    );
  }
}

class _InspectFact {
  const _InspectFact(this.label, this.value, {this.numeric = false});

  final String label;
  final String value;
  final bool numeric;
}

class _TicketInspector extends StatelessWidget {
  const _TicketInspector({
    required this.ticket,
    required this.createdLabel,
    required this.statusLabel,
    required this.sourceLabel,
    required this.backLabel,
    required this.reportLabel,
    required this.stepsLabel,
    required this.beforeLabel,
    required this.facts,
    required this.crumbs,
    required this.actions,
    required this.onClose,
  });

  final Map<String, dynamic> ticket;
  final String createdLabel;
  final String statusLabel;
  final String sourceLabel;
  final String backLabel;
  final String reportLabel;
  final String stepsLabel;
  final String beforeLabel;
  final List<_InspectFact> facts;
  final List<String> crumbs;
  final Widget actions;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final muted = context.theme.colors.mutedForeground;
    final motion = LaniMotion.reduced(context)
        ? Duration.zero
        : LaniMotion.fast;
    final steps = '${ticket['steps'] ?? ''}'.trim();
    final summary = '${ticket['summary'] ?? ''}'.trim();
    final original = '${ticket['originalText'] ?? ''}'.trim();
    final locale = '${ticket['originalLocale'] ?? ''}'.trim();
    final showReport = original.isNotEmpty && original != summary;
    final reportTitle = locale.isEmpty ? reportLabel : '$reportLabel · $locale';
    final labelStyle = TextStyle(
      color: muted,
      fontSize: 12,
      fontWeight: FontWeight.w700,
      height: 1.35,
    );
    final bodyStyle = const TextStyle(height: 1.45, fontSize: 15);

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
                        height: 1.3,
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
                padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 16),
                children: [
                  AnimatedSwitcher(
                    duration: motion,
                    reverseDuration: motion,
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
                              '$sourceLabel · ${ticket['category'] ?? ''} · ',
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
                  if (summary.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(summary, style: bodyStyle),
                  ],
                  if (showReport) ...[
                    const SizedBox(height: 16),
                    Text(reportTitle, style: labelStyle),
                    const SizedBox(height: 4),
                    Text(original, style: bodyStyle),
                  ],
                  if (steps.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(stepsLabel, style: labelStyle),
                    const SizedBox(height: 4),
                    Text(
                      steps,
                      style: TextStyle(
                        color: muted,
                        height: 1.45,
                        fontSize: 14,
                      ),
                    ),
                  ],
                  if (facts.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    for (final fact in facts) ...[
                      Text(fact.label, style: labelStyle),
                      const SizedBox(height: 2),
                      Text(
                        fact.value,
                        style: TextStyle(
                          height: 1.4,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          fontFeatures: fact.numeric
                              ? const [FontFeature.tabularFigures()]
                              : null,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ],
                  if (crumbs.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(beforeLabel, style: labelStyle),
                    const SizedBox(height: 4),
                    for (final line in crumbs)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          line,
                          style: TextStyle(
                            color: muted,
                            height: 1.4,
                            fontSize: 13,
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 20, 16),
              child: actions,
            ),
          ],
        ),
      ),
    );
  }
}
