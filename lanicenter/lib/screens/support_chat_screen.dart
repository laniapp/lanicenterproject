import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/auth_providers.dart';
import 'package:lanicenter/providers/core_providers.dart';
import 'package:lanicenter/services/support_cable_client.dart';
import 'package:lanicenter/services/support_chat_service.dart';
import 'package:url_launcher/url_launcher.dart';

/// Native in-app live support (Chatwoot via Lani BFF + ActionCable realtime).
class SupportChatScreen extends ConsumerStatefulWidget {
  const SupportChatScreen({super.key, this.orderId, this.source});

  final String? orderId;
  final String? source;

  @override
  ConsumerState<SupportChatScreen> createState() => _SupportChatScreenState();
}

class _SupportChatScreenState extends ConsumerState<SupportChatScreen> {
  final _composer = TextEditingController();
  final _scroll = ScrollController();
  SupportChatService? _svc;
  SupportChatSession? _session;
  SupportCableClient? _cable;
  final List<SupportChatMessage> _messages = [];
  Timer? _poll;
  Timer? _draftDebounce;
  Timer? _recover;
  Timer? _typingClear;
  String? _error;
  bool _loading = true;
  bool _sending = false;
  bool _linkHealthy = true;
  bool _cableLive = false;
  bool _agentTyping = false;
  String? _typingAgentName;
  String? _conversationStatus;
  int _pollFailStreak = 0;
  String _lastDraft = '';
  int? _csatPromptId;
  bool _csatSubmitted = false;
  String? _buyerId;
  String? _buyerPhone;
  String? _buyerName;

  @override
  void initState() {
    super.initState();
    _svc = SupportChatService(ref.read(apiClientProvider));
    _rememberBuyer();
    unawaited(_boot());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _draftDebounce?.cancel();
    _recover?.cancel();
    _typingClear?.cancel();
    _cable?.dispose();
    final session = _session;
    final svc = _svc;
    if (session != null && svc != null) {
      unawaited(svc.setTyping(session.authToken, false));
      unawaited(_clearDraft());
    }
    _composer.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _rememberBuyer() {
    final buyer = ref.read(authProvider).buyer;
    _buyerId = buyer?.id;
    _buyerPhone = buyer?.phone;
    _buyerName = buyer?.name;
  }

  String get _draftKey {
    final id = _buyerId?.trim() ?? '';
    if (id.isNotEmpty) return id;
    final phone = _buyerPhone?.trim() ?? '';
    if (phone.length >= 8) return phone;
    return 'guest-${_session?.contactId ?? 'x'}';
  }

  static bool _looksLikeRawError(String raw) {
    final t = raw.trim().toLowerCase();
    if (t.isEmpty) return true;
    if (RegExp(r'^[a-z][a-z0-9_]{2,60}$').hasMatch(t) && t.contains('_')) {
      return true;
    }
    if (t.contains('fetch failed') ||
        t.contains('dioexception') ||
        t.contains('socketexception') ||
        t.contains('xmlhttprequest') ||
        t.startsWith('error:') ||
        t.startsWith('exception:') ||
        RegExp(r'^https?://').hasMatch(t) ||
        RegExp(r'^\d{3}\s').hasMatch(t)) {
      return true;
    }
    return false;
  }

  Future<void> _boot() async {
    _recover?.cancel();
    _poll?.cancel();
    _cable?.dispose();
    _cable = null;
    setState(() {
      _loading = true;
      _error = null;
      _linkHealthy = true;
      _cableLive = false;
      _agentTyping = false;
      _pollFailStreak = 0;
      _session = null;
      _messages.clear();
      _csatPromptId = null;
      _csatSubmitted = false;
      _conversationStatus = null;
    });
    try {
      _rememberBuyer();
      final buyer = ref.read(authProvider).buyer;
      SupportChatSession? session;
      Object? lastError;
      for (var attempt = 0; attempt < 3; attempt++) {
        try {
          session = await _svc!.openSession(
            buyerId: buyer?.id,
            name: buyer?.name,
            phone: buyer?.phone,
            email: buyer?.email,
            orderId: widget.orderId,
            source: widget.source ?? 'lanicenter_app',
          );
          lastError = null;
          break;
        } catch (e) {
          lastError = e;
          if (attempt < 2) {
            await Future.delayed(Duration(milliseconds: 400 * (attempt + 1)));
          }
        }
      }
      if (session == null) throw lastError ?? StateError('support');
      _session = session;
      await _refreshMessages();
      _connectCable(session);
      _startPoll(fallbackOnly: false);
    } catch (e) {
      final strings = ref.read(stringsProvider);
      final friendly = strings.tr('support_live_chat_unavailable');
      _error =
          (friendly.isNotEmpty &&
              friendly != 'support_live_chat_unavailable' &&
              !_looksLikeRawError(friendly))
          ? friendly
          : strings.tr('support_chat_load_fail');
      if (_looksLikeRawError(_error!)) {
        _error = strings.tr('support_live_chat_unavailable');
      }
      _scheduleRecover();
    }
    if (mounted) setState(() => _loading = false);
  }

  void _connectCable(SupportChatSession session) {
    final token = session.pubsubToken?.trim() ?? '';
    if (token.isEmpty) {
      _startPoll(fallbackOnly: false);
      return;
    }
    final raw = (session.cableUrl ?? SupportChatService.defaultCableUrl())
        .trim();
    final uri = Uri.tryParse(raw);
    if (uri == null) {
      _startPoll(fallbackOnly: false);
      return;
    }
    _cable?.dispose();
    _cable = SupportCableClient(
      cableUrl: uri,
      pubsubToken: token,
      onConnectionChanged: (ok) {
        if (!mounted) return;
        setState(() {
          _cableLive = ok;
          if (ok) _linkHealthy = true;
        });
        _startPoll(fallbackOnly: ok);
      },
      onMessage: (json) {
        if (!mounted) return;
        final msg = SupportChatMessage.fromJson(json);
        if (!msg.hasVisual) return;
        _upsertMessage(msg);
        if (msg.isCsat && (_session?.csatEnabled ?? false) && !_csatSubmitted) {
          _csatPromptId = msg.id;
          unawaited(_showCsatSheet(msg.id));
        }
      },
      onTyping: ({required bool typing, String? agentName}) {
        if (!mounted) return;
        _typingClear?.cancel();
        setState(() {
          _agentTyping = typing;
          _typingAgentName = agentName;
        });
        if (typing) {
          _typingClear = Timer(const Duration(seconds: 8), () {
            if (mounted) setState(() => _agentTyping = false);
          });
        }
      },
      onStatus: (status) {
        if (!mounted) return;
        setState(() => _conversationStatus = status);
        if (status == 'resolved' &&
            (_session?.csatEnabled ?? false) &&
            !_csatSubmitted) {
          final csat = _messages.cast<SupportChatMessage?>().lastWhere(
            (m) => m?.isCsat == true,
            orElse: () => null,
          );
          if (csat != null) {
            _csatPromptId = csat.id;
            unawaited(_showCsatSheet(csat.id));
          }
        }
      },
    )..connect();
  }

  void _startPoll({required bool fallbackOnly}) {
    _poll?.cancel();
    final seconds = fallbackOnly && _cableLive ? 5 : 3;
    _poll = Timer.periodic(Duration(seconds: seconds), (_) {
      unawaited(_refreshMessages(silent: true));
    });
  }

  void _scheduleRecover() {
    _recover?.cancel();
    _recover = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      if (_session == null) unawaited(_boot());
    });
  }

  bool _isUnavailableError(Object e) {
    final t = e.toString().toLowerCase();
    return t.contains('support_unavailable') ||
        t.contains('503') ||
        t.contains('fetch failed') ||
        t.contains('connection');
  }

  void _upsertMessage(SupportChatMessage msg) {
    final idx = _messages.indexWhere((m) => m.id == msg.id && msg.id != 0);
    setState(() {
      if (idx >= 0) {
        _messages[idx] = msg;
      } else {
        _messages.add(msg);
        _messages.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      }
      _linkHealthy = true;
    });
    _scrollToEnd();
  }

  Future<void> _refreshMessages({bool silent = false}) async {
    final session = _session;
    final svc = _svc;
    if (session == null || svc == null) return;
    try {
      final list = await svc.listMessages(session.authToken);
      if (!mounted) return;
      final changed =
          list.length != _messages.length ||
          (list.isNotEmpty &&
              _messages.isNotEmpty &&
              list.last.id != _messages.last.id);
      setState(() {
        _messages
          ..clear()
          ..addAll(list);
        _error = null;
        _linkHealthy = true;
        _pollFailStreak = 0;
      });
      if (changed) _scrollToEnd();
      final csat = list.cast<SupportChatMessage?>().lastWhere(
        (m) => m?.isCsat == true,
        orElse: () => null,
      );
      if (csat != null &&
          session.csatEnabled &&
          !_csatSubmitted &&
          _csatPromptId != csat.id) {
        _csatPromptId = csat.id;
        unawaited(_showCsatSheet(csat.id));
      }
    } catch (e) {
      if (!mounted) return;
      _pollFailStreak++;
      final strings = ref.read(stringsProvider);
      final unavailable = _isUnavailableError(e);
      if (unavailable && _pollFailStreak >= 2 && !_cableLive) {
        setState(() => _linkHealthy = false);
        return;
      }
      setState(() {
        if (!_cableLive) _linkHealthy = false;
        if (!silent) {
          _error = strings.tr('support_chat_load_fail');
        }
      });
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent + 80,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  void _onComposerChanged(String text) {
    final session = _session;
    final svc = _svc;
    if (session == null || svc == null) return;
    unawaited(svc.setTyping(session.authToken, text.trim().isNotEmpty));
    _draftDebounce?.cancel();
    _draftDebounce = Timer(const Duration(milliseconds: 50), () {
      unawaited(_pushDraft(text));
    });
  }

  Future<void> _pushDraft(String text) async {
    if (text == _lastDraft) return;
    _lastDraft = text;
    await _svc?.postLiveDraft(
      key: _draftKey,
      text: text,
      buyerId: _buyerId,
      phone: _buyerPhone,
      displayName: _buyerName,
      contactId: _session?.contactId?.toString(),
    );
  }

  Future<void> _clearDraft() async {
    _lastDraft = '';
    await _svc?.postLiveDraft(
      key: _draftKey,
      text: '',
      buyerId: _buyerId,
      phone: _buyerPhone,
      displayName: _buyerName,
      contactId: _session?.contactId?.toString(),
    );
  }

  Future<void> _send() async {
    final text = _composer.text.trim();
    final session = _session;
    final svc = _svc;
    if (text.isEmpty || session == null || svc == null || _sending) return;
    setState(() => _sending = true);
    _composer.clear();
    await _clearDraft();
    await svc.setTyping(session.authToken, false);
    try {
      final msg = await svc.send(session.authToken, text);
      if (msg != null && mounted) _upsertMessage(msg);
      await _refreshMessages(silent: true);
    } catch (_) {
      if (mounted) {
        _composer.text = text;
        final s = ref.read(stringsProvider);
        showLaniErrorToast(context, s.tr('support_chat_send_fail'));
      }
    }
    if (mounted) setState(() => _sending = false);
  }

  Future<void> _pickAndSendImage() async {
    final session = _session;
    final svc = _svc;
    if (session == null || svc == null || _sending || !_linkHealthy) return;
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1920,
    );
    if (file == null) return;
    setState(() => _sending = true);
    try {
      final msg = await svc.sendAttachment(
        authToken: session.authToken,
        filePath: file.path,
        fileName: file.name,
        content: _composer.text.trim().isEmpty ? null : _composer.text.trim(),
      );
      _composer.clear();
      await _clearDraft();
      if (msg != null && mounted) _upsertMessage(msg);
      await _refreshMessages(silent: true);
    } catch (_) {
      if (mounted) {
        final s = ref.read(stringsProvider);
        showLaniErrorToast(context, s.tr('support_chat_send_fail'));
      }
    }
    if (mounted) setState(() => _sending = false);
  }

  Future<void> _showCsatSheet(int messageId) async {
    if (!mounted || _csatSubmitted) return;
    final s = ref.read(stringsProvider);
    var rating = 0;
    await showLaniSheet<void>(
      context: context,
      title: s.tr('support_csat_title'),
      expandBody: false,
      mainAxisMaxRatio: 0.45,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    s.tr('support_csat_body'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 1; i <= 5; i++)
                        LaniSpringTap(
                          onTap: () => setLocal(() => rating = i),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Icon(
                              FLucideIcons.star,
                              size: 36,
                              color: i <= rating
                                  ? LaniOcean.star
                                  : LaniOcean.slateLine,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  LaniPrimaryButton(
                    icon: FLucideIcons.star,
                    label: s.tr('support_csat_submit'),
                    onPress: rating < 1
                        ? null
                        : () async {
                            try {
                              await _svc?.submitCsat(
                                authToken: _session!.authToken,
                                messageId: messageId,
                                rating: rating,
                              );
                              if (mounted) {
                                setState(() => _csatSubmitted = true);
                              }
                              if (ctx.mounted) Navigator.of(ctx).maybePop();
                              if (mounted) {
                                showLaniToast(
                                  context,
                                  title: s.tr('support_csat_thanks'),
                                );
                              }
                            } catch (_) {
                              if (mounted) {
                                showLaniErrorToast(
                                  context,
                                  s.tr('support_chat_send_fail'),
                                );
                              }
                            }
                          },
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _copySupportId() async {
    final s = ref.read(stringsProvider);
    final id = _session?.contactId?.toString().trim() ?? '';
    if (id.isEmpty) {
      if (!mounted) return;
      showLaniErrorToast(context, s.tr('support_chat_send_fail'));
      return;
    }
    await Clipboard.setData(ClipboardData(text: id));
    if (!mounted) return;
    HapticFeedback.selectionClick();
    // Single Kurdish/localized toast — never Android “Shell pasted…” junk.
    showLaniToast(context, title: s.tr('support_id_copied'));
  }

  Future<void> _openHelp() async {
    final Uri uri = Uri.parse('https://support.lanicenter.com/help');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return;
    }
    var digits = '';
    try {
      digits = (dotenv.env['SUPPORT_WHATSAPP'] ?? '').replaceAll(
        RegExp(r'\D'),
        '',
      );
    } catch (_) {}
    final fallback = digits.isNotEmpty
        ? Uri.parse('https://wa.me/$digits')
        : Uri.parse('https://lanicenter.com');
    if (await canLaunchUrl(fallback)) {
      await launchUrl(fallback, mode: LaunchMode.externalApplication);
    }
  }

  String _presenceSubtitle(
    AsyncValue<AppStrings> s,
    SupportChatSession? session,
  ) {
    if (!_linkHealthy) return s.tr('support_connection_lost');
    if (_conversationStatus == 'resolved') return s.tr('support_resolved');
    if (session?.outOfOfficeMessage.trim().isNotEmpty == true) {
      // Localized one-liner — never dump Chatwoot's multilingual blob into the header.
      return s.tr('support_offline_status');
    }
    if (_cableLive) return s.tr('support_agent_online');
    return s.tr('support_reply_eta');
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final session = _session;
    return LaniPage(
      nested: true,
      childPad: false,
      title: Text(s.tr('support_live_chat')),
      onBack: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/profile');
        }
      },
      actions: [
        if (_session?.contactId != null)
          LaniBarIcon(
            tooltip: s.tr('support_copy_id'),
            icon: FLucideIcons.copy,
            onTap: () => unawaited(_copySupportId()),
          ),
        LaniBarIcon(
          tooltip: s.tr('support_chat_help'),
          icon: FLucideIcons.circleHelp,
          onTap: _openHelp,
        ),
      ],
      child: _loading
          ? Center(child: FCircularProgress())
          : _error != null && session == null
          ? _ErrorPane(
              message: _error!,
              retryLabel: s.tr('retry'),
              onRetry: _boot,
              secondaryLabel: s.tr('support_chat_help'),
              onSecondary: _openHelp,
            )
          : Column(
              children: [
                _HeaderBar(
                  title: () {
                    final raw = session?.welcomeTitle.trim() ?? '';
                    if (raw.isEmpty ||
                        raw.toLowerCase() == 'lani center support' ||
                        raw.toLowerCase() == 'chatwoot') {
                      return s.tr('support_header_fallback');
                    }
                    return raw;
                  }(),
                  subtitle: _presenceSubtitle(s, session),
                  online:
                      _linkHealthy &&
                      _conversationStatus != 'resolved' &&
                      (session?.outOfOfficeMessage.trim().isEmpty ?? true),
                ),
                if (!_linkHealthy && session != null)
                  Material(
                    color: LaniOcean.warningSoft,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: Row(
                        children: [
                          Icon(
                            FLucideIcons.wifiOff,
                            size: 18,
                            color: LaniOcean.warningDeep,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              s.tr('support_connection_lost'),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: LaniOcean.warningInk,
                              ),
                            ),
                          ),
                          LaniSpringTap(
                            onTap: () => unawaited(_boot()),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              child: Text(
                                s.tr('retry'),
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Expanded(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      // Page grey; header/composer stay white cards.
                      color: LaniColors.canvasOf(context),
                    ),
                    child: ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                      itemCount: _messages.isEmpty
                          ? 1
                          : _messages.length + (_agentTyping ? 1 : 0),
                      itemBuilder: (context, i) {
                        if (_messages.isEmpty) {
                          return _EmptyHint(
                            title: s.tr('support_header_fallback'),
                            body:
                                session?.outOfOfficeMessage.trim().isNotEmpty ==
                                    true
                                ? s.tr('support_offline_body')
                                : s.tr('support_welcome_body'),
                          );
                        }
                        if (_agentTyping && i == _messages.length) {
                          return _TypingIndicator(
                            label: s.tr('support_agent_typing', {
                              'name':
                                  _typingAgentName?.trim().isNotEmpty == true
                                  ? _typingAgentName!
                                  : s.tr('support_header_fallback'),
                            }),
                          );
                        }
                        return _Bubble(message: _messages[i]);
                      },
                    ),
                  ),
                ),
                _Composer(
                  controller: _composer,
                  sending: _sending,
                  enabled: _linkHealthy && _conversationStatus != 'resolved',
                  hint: s.tr('support_message_hint'),
                  onChanged: _onComposerChanged,
                  onSend: _send,
                  onAttach: _pickAndSendImage,
                ),
              ],
            ),
    );
  }
}

class _HeaderBar extends StatelessWidget {
  const _HeaderBar({
    required this.title,
    required this.subtitle,
    required this.online,
  });
  final String title;
  final String subtitle;
  final bool online;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 40,
            height: 40,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerLowest,
                shape: BoxShape.circle,
                boxShadow: LaniSurfaces.elevationSoft,
              ),
              child: Center(
                child: Icon(
                  FLucideIcons.headset,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: online ? LaniOcean.online : LaniOcean.warning,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.title, required this.body});
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              FLucideIcons.messagesSquare,
              size: 48,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: scheme.onSurface,
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              body,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                height: 1.4,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TypingIndicator extends StatelessWidget {
  const _TypingIndicator({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(14),
            boxShadow: LaniSurfaces.elevationSoft,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: LaniOcean.slate,
            ),
          ),
        ),
      ),
    );
  }
}

String _supportDisplayText(String raw, AsyncValue<AppStrings> s) {
  final t = raw.trim();
  if (t.isEmpty) return t;
  final lower = t.toLowerCase();
  if (lower.contains('welcome to lani')) return s.tr('support_welcome_body');
  if (lower.contains('give the team a way to reach you')) {
    return s.tr('support_reach_prompt');
  }
  if (lower.contains('get notified by email')) {
    return s.tr('support_email_notify');
  }
  if (lower.contains('we usually reply')) return s.tr('support_reply_eta');
  return t;
}

void _openSupportImage(BuildContext context, String url) {
  final src = url.trim();
  if (src.isEmpty) return;
  showDialog<void>(
    context: context,
    builder: (ctx) {
      final scheme = Theme.of(ctx).colorScheme;
      return Dialog(
        backgroundColor: scheme.surface,
        insetPadding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: IconButton(
                onPressed: () => Navigator.of(ctx).pop(),
                icon: Icon(FLucideIcons.x, color: scheme.onSurface),
              ),
            ),
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(12),
              ),
              child: CachedNetworkImage(
                imageUrl: src,
                width: double.infinity,
                height: 360,
                fit: BoxFit.contain,
                placeholder: (_, _) => ColoredBox(
                  color: scheme.surfaceContainerHighest,
                  child: const SizedBox(height: 360),
                ),
                errorWidget: (_, _, _) => ColoredBox(
                  color: scheme.surfaceContainerHighest,
                  child: SizedBox(
                    height: 360,
                    child: Icon(FLucideIcons.image, color: scheme.onSurface),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _SupportLineText extends StatelessWidget {
  const _SupportLineText({required this.text, required this.style});

  final String text;
  final TextStyle style;

  static final _rtl = RegExp(
    r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]',
  );

  @override
  Widget build(BuildContext context) {
    final lines = text.split(RegExp(r'\r?\n'));
    if (lines.length <= 1) {
      final rtl = _rtl.hasMatch(text);
      return Text(
        text,
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
        style: style,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final line in lines)
          if (line.trim().isNotEmpty)
            Text(
              line,
              textDirection: _rtl.hasMatch(line)
                  ? TextDirection.rtl
                  : TextDirection.ltr,
              textAlign: _rtl.hasMatch(line) ? TextAlign.right : TextAlign.left,
              style: style,
            ),
      ],
    );
  }
}

class _Bubble extends ConsumerWidget {
  const _Bubble({required this.message});
  final SupportChatMessage message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final mine = message.isFromBuyer;
    final body = _supportDisplayText(message.content, s);
    return LaniPopIn(
      duration: LaniMotion.fast,
      beginScale: 0.92,
      offset: 0.02,
      child: Align(
        alignment: mine
            ? AlignmentDirectional.centerEnd
            : AlignmentDirectional.centerStart,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.78,
          ),
          margin: const EdgeInsets.symmetric(vertical: 5),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: mine ? LaniColors.primary : LaniSurfaces.raisedOf(context),
            borderRadius: BorderRadiusDirectional.only(
              topStart: const Radius.circular(16),
              topEnd: const Radius.circular(16),
              bottomStart: Radius.circular(mine ? 16 : 4),
              bottomEnd: Radius.circular(mine ? 4 : 16),
            ),
            boxShadow: LaniSurfaces.elevationSoft,
          ),
          child: Column(
            crossAxisAlignment: mine
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              if (!mine && (message.senderName?.isNotEmpty ?? false))
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    message.senderName!,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
              for (final att in message.attachments) ...[
                if (att.isImage)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: LaniSpringTap(
                      onTap: () => _openSupportImage(
                        context,
                        att.dataUrl.isNotEmpty
                            ? att.dataUrl
                            : (att.thumbUrl ?? ''),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: CachedNetworkImage(
                          imageUrl: att.thumbUrl ?? att.dataUrl,
                          width: 180,
                          height: 140,
                          fit: BoxFit.cover,
                          placeholder: (_, _) => ColoredBox(
                            color: Theme.of(
                              context,
                            ).colorScheme.surfaceContainerLowest,
                            child: const SizedBox(width: 180, height: 140),
                          ),
                          errorWidget: (_, _, _) => ColoredBox(
                            color: Theme.of(
                              context,
                            ).colorScheme.surfaceContainerLowest,
                            child: SizedBox(
                              width: 180,
                              height: 140,
                              child: Icon(
                                FLucideIcons.image,
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: LaniSpringTap(
                      onTap: () async {
                        final u = Uri.tryParse(att.dataUrl);
                        if (u != null && await canLaunchUrl(u)) {
                          await launchUrl(
                            u,
                            mode: LaunchMode.externalApplication,
                          );
                        }
                      },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            FLucideIcons.paperclip,
                            size: 16,
                            color: mine
                                ? LaniOcean.onPrimary
                                : LaniColors.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            att.extension?.toUpperCase() ?? 'FILE',
                            style: TextStyle(
                              color: mine
                                  ? LaniOcean.onPrimary
                                  : LaniColors.primary,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
              if (body.trim().isNotEmpty)
                _SupportLineText(
                  text: body,
                  style: TextStyle(
                    color: mine
                        ? LaniOcean.onPrimary
                        : Theme.of(context).colorScheme.onSurface,
                    height: 1.35,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.sending,
    required this.enabled,
    required this.hint,
    required this.onChanged,
    required this.onSend,
    required this.onAttach,
  });

  final TextEditingController controller;
  final bool sending;
  final bool enabled;
  final String hint;
  final ValueChanged<String> onChanged;
  final VoidCallback onSend;
  final VoidCallback onAttach;

  @override
  Widget build(BuildContext context) {
    final canSend = enabled && !sending;
    // Page-grey dock; LaniTextField supplies recessed field grey.
    return DecoratedBox(
      decoration: BoxDecoration(
        color: LaniColors.canvasOf(context),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(8, 10, 12, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              LaniSpringTap(
                enabled: canSend,
                onTap: canSend ? onAttach : null,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                  child: Icon(
                    FLucideIcons.image,
                    color: canSend
                        ? Theme.of(context).colorScheme.onSurface
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              Expanded(
                child: LaniTextField(
                  controller: controller,
                  hint: hint,
                  maxLines: 4,
                  enabled: enabled,
                  onChanged: onChanged,
                ),
              ),
              const SizedBox(width: 8),
              LaniPrimaryIconButton(
                icon: FLucideIcons.send,
                size: 48,
                iconSize: 22,
                borderRadius: LaniSpace.radiusMd,
                busy: sending,
                onPress: canSend ? onSend : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorPane extends StatelessWidget {
  const _ErrorPane({
    required this.message,
    required this.retryLabel,
    required this.onRetry,
    this.secondaryLabel,
    this.onSecondary,
  });
  final String message;
  final String retryLabel;
  final VoidCallback onRetry;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    return LaniFadeRise(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(FLucideIcons.headset, size: 48, color: LaniColors.primary),
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 16),
              LaniPrimaryButton(
                icon: FLucideIcons.refreshCw,
                label: retryLabel,
                onPress: onRetry,
              ),
              if (secondaryLabel != null && onSecondary != null) ...[
                const SizedBox(height: 12),
                LaniOutlineButton(label: secondaryLabel!, onPress: onSecondary),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
