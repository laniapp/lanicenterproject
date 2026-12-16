import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';
import 'package:lanicenter/services/voice_capture.dart';
import 'package:lanicenter/widgets/ai/live_voice_call.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/core/utils/order_labels.dart';
import 'package:lanicenter/core/utils/media_url.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/services/ai_assistant_service.dart';
import 'package:lanicenter/services/ai_chat_history.dart';
import 'package:lanicenter/services/telemetry.dart';
import 'package:lanicenter/widgets/app_network_image.dart';
import 'package:lanicenter/widgets/bug_report_sheet.dart';
import 'package:lanicenter/widgets/price_text.dart';
import 'package:lanicenter/widgets/profile/subscription_card.dart';
import 'package:lanicenter/widgets/lani_buyer_panel.dart';
class _Bubble {
  _Bubble({
    required this.role,
    required this.text,
    this.productIds = const [],
    this.suggestions = const [],
    this.actions = const [],
    this.cards = const [],
    this.searchQuery,
  });

  final String role;
  final String text;
  final List<String> productIds;
  final List<String> suggestions;
  final List<AiChatAction> actions;
  final List<AiShopCard> cards;
  final String? searchQuery;
}

/// AI shopping assistant — separate from classical product search.
class AiAssistantScreen extends ConsumerStatefulWidget {
  const AiAssistantScreen({super.key});

  @override
  ConsumerState<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends ConsumerState<AiAssistantScreen> {
  final _composer = TextEditingController();
  final _scroll = ScrollController();
  final List<_Bubble> _messages = [];
  CancelToken? _cancel;
  bool _sending = false;
  int? _remaining;
  int? _limit;
  bool _plusActive = false;

  final VoiceCapture _mic = VoiceCapture();
  bool _liveOpen = false;
  bool _voiceRecording = false;
  bool _voiceConverting = false;
  bool _voiceFinishing = false;
  String _voicePartial = '';
  int _voiceSeconds = 0;
  Timer? _voiceTimer;
  VideoPlayerController? _hevin;
  int? _speakingIndex;
  Completer<void>? _speakGate;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final saved = await AiChatHistory.load();
      if (!mounted) return;
      if (saved.isNotEmpty) {
        setState(() {
          _messages
            ..clear()
            ..addAll(saved.map(_bubbleFromMap));
        });
        _scrollToEnd();
        return;
      }
      final s = ref.read(stringsProvider);
      setState(() {
        _messages.add(
          _Bubble(
            role: 'assistant',
            text: s.tr('ai_assistant_welcome'),
            suggestions: [
              s.tr('ai_assistant_chip_find'),
              s.tr('ai_assistant_chip_cod'),
              s.tr('ai_assistant_chip_orders'),
            ],
          ),
        );
      });
      unawaited(_persist());
    });
  }

  _Bubble _bubbleFromMap(Map<String, dynamic> json) {
    final actions = (json['actions'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => AiChatAction.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final cards = (json['cards'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => AiShopCard.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final ids = (json['productIds'] as List? ?? const [])
        .map((e) => '$e')
        .where((e) => e.isNotEmpty)
        .toList();
    final suggestions = (json['suggestions'] as List? ?? const [])
        .map((e) => '$e'.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    return _Bubble(
      role: (json['role'] ?? 'assistant').toString(),
      text: (json['text'] ?? '').toString(),
      productIds: ids,
      suggestions: suggestions,
      actions: actions,
      cards: cards,
      searchQuery: json['searchQuery']?.toString(),
    );
  }

  Future<void> _newThread() async {
    await AiChatHistory.create();
    if (!mounted) return;
    setState(() => _messages.clear());
    final s = ref.read(stringsProvider);
    setState(() {
      _messages.add(
        _Bubble(
          role: 'assistant',
          text: s.tr('ai_assistant_welcome'),
          suggestions: [
            s.tr('ai_assistant_chip_find'),
            s.tr('ai_assistant_chip_cod'),
            s.tr('ai_assistant_chip_orders'),
          ],
        ),
      );
    });
    await _persist();
  }

  Future<void> _clearThread() async {
    setState(() => _messages.clear());
    await _persist();
  }

  Future<void> _pickThreads() async {
    final rows = await AiChatHistory.list();
    if (!mounted || rows.isEmpty) return;
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (context) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final row in rows)
                ListTile(
                  title: Text(row.title.isEmpty ? row.id : row.title, maxLines: 1),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      await AiChatHistory.delete(row.id);
                      if (context.mounted) Navigator.pop(context, 'deleted');
                    },
                  ),
                  onTap: () => Navigator.pop(context, row.id),
                ),
            ],
          ),
        );
      },
    );
    if (picked == null || picked == 'deleted' || !mounted) {
      if (picked == 'deleted') {
        final saved = await AiChatHistory.load();
        if (!mounted) return;
        setState(() {
          _messages
            ..clear()
            ..addAll(saved.map(_bubbleFromMap));
        });
      }
      return;
    }
    await AiChatHistory.activate(picked);
    final saved = await AiChatHistory.load();
    if (!mounted) return;
    setState(() {
      _messages
        ..clear()
        ..addAll(saved.map(_bubbleFromMap));
    });
  }

  Future<void> _startVoiceMessage() async {
    if (_sending || _voiceRecording || _voiceConverting || _liveOpen) return;
    final s = ref.read(stringsProvider);
    setState(() {
      _voiceRecording = true;
      _voiceConverting = false;
      _voicePartial = '';
      _voiceSeconds = 0;
    });
    _voiceTimer?.cancel();
    _voiceTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_voiceRecording) return;
      setState(() => _voiceSeconds += 1);
      if (_voiceSeconds >= 30) {
        unawaited(_finishVoiceMessage(send: true));
      }
    });
    try {
      final ok = await _mic.start();
      if (!mounted) return;
      if (!ok) {
        _voiceTimer?.cancel();
        setState(() => _voiceRecording = false);
        showLaniErrorToast(context, s.tr('ai_assistant_voice_unavailable'));
      }
    } catch (_) {
      if (!mounted) return;
      _voiceTimer?.cancel();
      setState(() => _voiceRecording = false);
      showLaniErrorToast(context, s.tr('ai_assistant_voice_unavailable'));
    }
  }

  Future<void> _finishVoiceMessage({required bool send}) async {
    if (_voiceFinishing) return;
    if (!_voiceRecording && !_voiceConverting) return;
    _voiceFinishing = true;
    _voiceTimer?.cancel();
    final s = ref.read(stringsProvider);
    setState(() {
      _voiceRecording = false;
      _voiceConverting = send;
    });
    final wav = await _mic.stop();
    if (!mounted) {
      _voiceFinishing = false;
      return;
    }
    if (!send || wav == null || wav.length < 16000) {
      setState(() {
        _voiceConverting = false;
        _voiceSeconds = 0;
      });
      if (send) {
        showLaniToast(context, title: s.tr('ai_assistant_voice_empty'));
      }
      _voiceFinishing = false;
      return;
    }
    String text = '';
    try {
      text = await AiAssistantService(ref.read(apiClientProvider)).transcribe(wav);
    } catch (_) {
      text = '';
    }
    if (!mounted) {
      _voiceFinishing = false;
      return;
    }
    setState(() => _voiceConverting = false);
    if (text.isEmpty) {
      showLaniToast(context, title: s.tr('ai_assistant_voice_empty'));
      _voiceFinishing = false;
      return;
    }
    _composer.text = text;
    _composer.selection = TextSelection.collapsed(offset: text.length);
    setState(() => _voiceSeconds = 0);
    _voiceFinishing = false;
    await _send(_hearSorani(text), spoken: true);
  }

  /// Giggy writes spoken Sorani in Arabic letters. A short hello should stay a hello.
  String _hearSorani(String raw) {
    final text = raw.trim();
    if (text.isEmpty || text.length > 28) return text;
    final hello = RegExp('سلام|سلا|صلات|صلاه|سڵاو').hasMatch(text);
    final how = RegExp('جوني|جونی|چوني|چۆن').hasMatch(text) &&
        RegExp('باش').hasMatch(text);
    if (!hello && !how) return text;
    return 'سڵاو، چۆنیت؟';
  }

  Future<void> _openLive() async {
    if (_liveOpen || _sending) return;
    final s = ref.read(stringsProvider);
    setState(() => _liveOpen = true);
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      pageBuilder: (ctx, _, _) {
        return LiveVoiceCall(
          listenLabel: s.tr('ai_live_listen'),
          thinkLabel: s.tr('ai_assistant_thinking'),
          speakLabel: s.tr('ai_live_speak'),
          endLabel: s.tr('ai_live_end'),
          interruptLabel: s.tr('ai_live_interrupt'),
          transcribe: (wav) =>
              AiAssistantService(ref.read(apiClientProvider)).transcribe(wav),
          onTurn: (text) => _send(_hearSorani(text), spoken: true),
          onInterrupt: _stopSpeaking,
        );
      },
    );
    if (mounted) setState(() => _liveOpen = false);
  }

  String _voiceClock(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '${latinDigits('$m')}:${latinDigits(s.toString().padLeft(2, '0'))}';
  }

  Future<void> _photo() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 900,
      imageQuality: 55,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    await _send('photo', imageBase64: base64Encode(bytes));
  }

  Future<void> _persist() {
    return AiChatHistory.save(
      _messages
          .map(
            (m) => {
              'role': m.role,
              'text': m.text,
              'productIds': m.productIds,
              'suggestions': m.suggestions,
              'searchQuery': m.searchQuery,
              'actions': m.actions.map((a) => a.toJson()).toList(),
              'cards': m.cards.map((c) => c.toJson()).toList(),
            },
          )
          .toList(),
    );
  }

  @override
  void dispose() {
    _cancel?.cancel('dispose');
    _voiceTimer?.cancel();
    unawaited(_mic.dispose());
    final hevin = _hevin;
    _hevin = null;
    unawaited(hevin?.dispose());
    _composer.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent + 80,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  List<AiChatTurn> _historyPayload() {
    return _messages
        .where((m) => m.role == 'user' || m.role == 'assistant')
        .where((m) => m.text.trim().isNotEmpty)
        .map((m) => AiChatTurn(role: m.role, content: m.text))
        .toList();
  }

  List<String> _focusIds() {
    for (var i = _messages.length - 1; i >= 0; i--) {
      final m = _messages[i];
      if (m.role != 'assistant') continue;
      final ids = <String>[
        for (final c in m.cards)
          if (c.type == 'product' && c.id.isNotEmpty) c.id,
        ...m.productIds,
      ];
      if (ids.isNotEmpty) return ids.take(3).toList();
    }
    return const [];
  }

  /// هەڤین reads one reply. The key stays on the server.
  Future<void> _speak(String text, int index) async {
    final spoken = text.trim();
    if (spoken.isEmpty || !mounted) return;
    if (Platform.isIOS) {
      final played = await _playPcm(spoken, index);
      if (played) return;
    }
    try {
      final bytes =
          await AiAssistantService(ref.read(apiClientProvider)).speak(spoken);
      if (!mounted) return;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/lani-hevin.mp3');
      await file.writeAsBytes(bytes, flush: true);
      await _hevin?.dispose();
      final player = VideoPlayerController.file(file);
      await player.initialize();
      await player.setVolume(1);
      try {
        await const MethodChannel('lanicenter/playback').invokeMethod<void>('playback');
      } catch (_) {}
      if (!mounted) {
        await player.dispose();
        return;
      }
      setState(() {
        _hevin = player;
        _speakingIndex = index;
      });
      final gate = Completer<void>();
      _speakGate = gate;
      player.addListener(() {
        final value = player.value;
        if (!mounted || _hevin != player) return;
        if (value.isInitialized &&
            !value.isPlaying &&
            value.duration > Duration.zero &&
            value.position >= value.duration) {
          setState(() {
            if (_speakingIndex == index) _speakingIndex = null;
          });
          if (!gate.isCompleted) gate.complete();
        }
      });
      await player.play();
      await gate.future.timeout(
        const Duration(seconds: 40),
        onTimeout: () {},
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        if (_speakingIndex == index) _speakingIndex = null;
      });
    }
  }

  Future<bool> _playPcm(String text, int index) async {
    const channel = MethodChannel('lanicenter/playback');
    final started = DateTime.now();
    var total = 0;
    var hold = -1;
    try {
      await channel.invokeMethod<void>('playback');
      if (!mounted) return false;
      setState(() => _speakingIndex = index);
      final gate = Completer<void>();
      _speakGate = gate;
      final stream =
          await AiAssistantService(ref.read(apiClientProvider)).speakPcm(text);
      await for (final chunk in stream) {
        if (!mounted || _speakGate != gate) return false;
        final incoming = <int>[if (hold >= 0) hold, ...chunk];
        final even = incoming.length - (incoming.length % 2);
        if (even >= 2) {
          await channel.invokeMethod<void>(
            'pcm',
            Uint8List.fromList(incoming.sublist(0, even)),
          );
          total += even;
        }
        hold = even < incoming.length ? incoming.last : -1;
      }
      final audioMs = (total / (24000 * 2) * 1000).round();
      final elapsed = DateTime.now().difference(started).inMilliseconds;
      final remain = audioMs - elapsed;
      if (remain > 40 && mounted && _speakGate == gate) {
        await Future<void>.delayed(Duration(milliseconds: remain));
      }
      if (!gate.isCompleted) gate.complete();
    } catch (_) {
      try {
        await channel.invokeMethod<void>('pcmStop');
      } catch (_) {}
      total = 0;
    }
    if (mounted) {
      setState(() {
        if (_speakingIndex == index) _speakingIndex = null;
      });
    }
    return total >= 1000;
  }

  Future<void> _stopSpeaking() async {
    final gate = _speakGate;
    _speakGate = null;
    try {
      await const MethodChannel('lanicenter/playback').invokeMethod<void>('pcmStop');
    } catch (_) {}
    try {
      await _hevin?.pause();
    } catch (_) {}
    if (gate != null && !gate.isCompleted) gate.complete();
    if (mounted) setState(() => _speakingIndex = null);
  }

  Future<String> _send(
    String raw, {
    List<String>? focus,
    Map<String, dynamic>? command,
    String? variantId,
    String? imageBase64,
    bool spoken = false,
  }) async {
    final text = raw.trim();
    if (text.isEmpty || _sending) return '';
    final s = ref.read(stringsProvider);
    final locale = ref.read(localeProvider);

    setState(() {
      _messages.add(_Bubble(role: 'user', text: text));
      _sending = true;
    });
    _composer.clear();
    _scrollToEnd();
    unawaited(_persist());

    _cancel?.cancel('superseded');
    final token = CancelToken();
    _cancel = token;

    try {
      final history = _historyPayload();
      // Exclude the message we just added from history (API gets it as `message`).
      final prior = history.length > 1
          ? history.sublist(0, history.length - 1)
          : <AiChatTurn>[];
      final reply = await AiAssistantService(ref.read(apiClientProvider)).chat(
        message: text,
        locale: locale.code,
        history: prior,
        focusProductIds: focus ?? _focusIds(),
        variantId: variantId,
        command: command,
        imageBase64: imageBase64,
        spoken: spoken,
        cancelToken: token,
      );
      if (!mounted || token.isCancelled) return '';
      setState(() {
        _remaining = reply.remaining;
        _limit = reply.limit;
        _plusActive = reply.plusActive;
        _messages.add(
          _Bubble(
            role: 'assistant',
            text: reply.reply.isNotEmpty
                ? reply.reply
                : s.tr('ai_assistant_empty'),
            productIds: reply.productIds,
            suggestions: reply.suggestions,
            actions: reply.actions,
            cards: reply.cards,
            searchQuery: reply.searchQuery,
          ),
        );
        _sending = false;
      });
      _scrollToEnd();
      unawaited(_persist());
      if (reply.reply.trim().isNotEmpty) {
        final speak = _speak(reply.reply, _messages.length - 1);
        if (spoken) {
          await speak;
        } else {
          unawaited(speak);
        }
      }
      if (reply.openPlus && mounted) {
        await showSubscriptionPlans(context, ref);
      }
      if (reply.openCheckout && mounted) {
        await ref.read(cartProvider.notifier).refresh(showLoading: false);
        if (!mounted) return reply.reply;
        context.push('/checkout');
      }
      unawaited(
        Telemetry.instance.logEvent('ai_chat', {
          'modelUsed': reply.modelUsed,
          'nProducts': reply.productIds.length,
          'tookMs': reply.tookMs,
          'remaining': reply.remaining,
          'plusActive': reply.plusActive,
        }),
      );
      return reply.reply;
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel || !mounted) return '';
      final data = e.response?.data;
      final errorKey = data is Map ? '${data['errorKey'] ?? ''}' : '';
      final isQuota =
          e.response?.statusCode == 429 ||
          errorKey == 'err_ai_quota' ||
          errorKey == 'err_ai_plus_required';
      final isUnavailable =
          e.response?.statusCode == 503 || errorKey == 'err_ai_unavailable';
      final softReply = data is Map
          ? '${data['reply'] ?? ''}'.trim()
          : '';
      final softActions = data is Map && data['actions'] is List
          ? (data['actions'] as List)
              .whereType<Map>()
              .map((x) => AiChatAction.fromJson(Map<String, dynamic>.from(x)))
              .toList()
          : const <AiChatAction>[];
      final softSuggestions = data is Map && data['suggestions'] is List
          ? (data['suggestions'] as List)
              .map((x) => '$x'.trim())
              .where((x) => x.isNotEmpty)
              .toList()
          : const <String>[];
      setState(() {
        if (data is Map && data['remaining'] != null) {
          _remaining = data['remaining'] is num
              ? (data['remaining'] as num).toInt()
              : int.tryParse('${data['remaining']}');
        }
        if (data is Map && data['limit'] != null) {
          _limit = data['limit'] is num
              ? (data['limit'] as num).toInt()
              : int.tryParse('${data['limit']}');
        }
        if (data is Map) {
          _plusActive = data['plusActive'] == true;
        }
        final missed = spoken ? 'نەمبیست، دووبارە بڵێ گیان.' : '';
        _messages.add(
          _Bubble(
            role: 'assistant',
            text: isQuota
                ? s.tr(
                    errorKey == 'err_ai_plus_required'
                        ? 'ai_assistant_quota_plus'
                        : 'ai_assistant_quota',
                  )
                : missed.isNotEmpty
                    ? missed
                    : isUnavailable && softReply.isNotEmpty
                    ? softReply
                    : isUnavailable
                        ? s.tr('ai_assistant_unavailable')
                        : ApiErrors.message(e, s.valueOrNull),
            suggestions: spoken ? const <String>[] : softSuggestions,
            actions: spoken
                ? const <AiChatAction>[]
                : [
                    ...softActions,
                    if (isQuota && !_plusActive) AiChatAction(type: 'open_plus'),
                    if (isUnavailable) AiChatAction(type: 'open_report_bug'),
                    if (softActions.isEmpty) AiChatAction(type: 'open_support'),
                  ],
          ),
        );
        _sending = false;
      });
      _scrollToEnd();
      unawaited(_persist());
      if (spoken && !isQuota) {
        await _speak('نەمبیست، دووبارە بڵێ گیان.', _messages.length - 1);
        return 'نەمبیست، دووبارە بڵێ گیان.';
      }
      return '';
    } catch (e) {
      if (!mounted) return '';
      const missed = 'نەمبیست، دووبارە بڵێ گیان.';
      setState(() {
        _messages.add(
          _Bubble(
            role: 'assistant',
            text: spoken ? missed : s.tr('ai_assistant_unavailable'),
            actions: spoken
                ? const <AiChatAction>[]
                : [
                    AiChatAction(type: 'open_report_bug'),
                    AiChatAction(type: 'open_support'),
                  ],
          ),
        );
        _sending = false;
      });
      _scrollToEnd();
      unawaited(_persist());
      if (spoken) {
        await _speak(missed, _messages.length - 1);
        return missed;
      }
      return '';
    }
  }

  void _runAction(AiChatAction action) {
    switch (action.type) {
      case 'open_search':
        final q = (action.query ?? '').trim();
        context.push(
          q.isEmpty ? '/search' : '/search?q=${Uri.encodeQueryComponent(q)}',
        );
        break;
      case 'open_product':
        final id = (action.productId ?? '').trim();
        if (id.isNotEmpty) context.push('/product/$id');
        break;
      case 'open_cart':
        context.go('/cart');
        break;
      case 'open_checkout':
        context.push('/checkout');
        break;
      case 'open_orders':
        context.push('/orders');
        break;
      case 'open_support':
        context.push(
          Uri(
            path: '/support/chat',
            queryParameters: {'source': 'ai_assistant'},
          ).toString(),
        );
        break;
      case 'open_report_bug':
        unawaited(
          showBugReportSheet(
            context,
            errorKey: 'err_ai_unavailable',
          ),
        );
        break;
      case 'open_wishlist':
        context.push('/favorites');
        break;
      case 'open_plus':
        unawaited(_buyPlus());
        break;
      default:
        break;
    }
  }

  Future<void> _buyPlus() async {
    await showSubscriptionPlans(context, ref);
  }

  void _openProducts(List<String> ids, String? searchQuery) {
    if (ids.isNotEmpty) {
      ref
          .read(filterProvider.notifier)
          .setAiResult(
            query: (searchQuery ?? '').trim().isEmpty
                ? 'AI picks'
                : searchQuery!.trim(),
            ids: ids,
            related: false,
          );
      context.push('/search');
      return;
    }
    final q = (searchQuery ?? '').trim();
    context.push(
      q.isEmpty ? '/search' : '/search?q=${Uri.encodeQueryComponent(q)}',
    );
  }

  String _actionLabel(AiChatAction a, AsyncValue<AppStrings> s) {
    switch (a.type) {
      case 'open_search':
        return s.tr('ai_assistant_action_search');
      case 'open_product':
        return s.tr('ai_assistant_action_product');
      case 'open_cart':
        return s.tr('ai_assistant_action_cart');
      case 'open_orders':
        return s.tr('ai_assistant_action_orders');
      case 'open_support':
        return s.tr('support_talk_human');
      case 'open_report_bug':
        return s.tr('report_bug_title');
      case 'open_wishlist':
        return s.tr('ai_assistant_action_wishlist');
      case 'open_plus':
        return s.tr('ai_assistant_action_plus');
      case 'open_checkout':
        return s.tr('checkout');
      default:
        return a.type;
    }
  }

  Widget _geminiChip({
    required String label,
    required VoidCallback onTap,
    bool enabled = true,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return LaniTapScale(
      enabled: enabled,
      onTap: enabled ? onTap : null,
      child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            color: LaniOcean.surface,
            boxShadow: LaniSurfaces.elevationSoft,
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: enabled
                      ? scheme.onSurface
                      : scheme.onSurface.withValues(alpha: 0.4),
                  height: 1.25,
                ),
          ),
        ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final scheme = Theme.of(context).colorScheme;
    final pad = MediaQuery.paddingOf(context);

    return Scaffold(
      backgroundColor: LaniColors.canvasOf(context),
      appBar: LaniCompactBar.of(
        context,
        title: s.tr('ai_assistant_title'),
        onBack: () {
          if (context.canPop()) {
            context.pop();
          } else {
            context.go('/');
          }
        },
        actions: [
          if (_remaining != null && _limit != null)
            Center(
              child: Padding(
                padding: const EdgeInsetsDirectional.only(end: 4),
                child: Text(
                  latinDigits('$_remaining/$_limit'),
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
              ),
            ),
          IconButton(
            tooltip: s.tr('report_bug_title'),
            onPressed: () => unawaited(showBugReportSheet(context)),
            icon: Icon(FLucideIcons.wrench, color: scheme.onSurface),
          ),
          PopupMenuButton<String>(
            tooltip: s.tr('ai_assistant_title'),
            icon: Icon(FLucideIcons.ellipsisVertical, color: scheme.onSurface),
            onSelected: (v) {
              switch (v) {
                case 'threads':
                  unawaited(_pickThreads());
                case 'new':
                  unawaited(_newThread());
                case 'clear':
                  unawaited(_clearThread());
                case 'report':
                  unawaited(showBugReportSheet(context));
                case 'search':
                  context.push('/search');
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'new',
                child: Text(s.tr('ai_assistant_new_chat')),
              ),
              PopupMenuItem(
                value: 'threads',
                child: Text(s.tr('ai_assistant_history')),
              ),
              PopupMenuItem(
                value: 'clear',
                child: Text(s.tr('ai_assistant_clear')),
              ),
              PopupMenuItem(
                value: 'report',
                child: Text(s.tr('report_bug_title')),
              ),
              PopupMenuItem(
                value: 'search',
                child: Text(s.tr('search_page_title')),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              itemCount: _messages.length + (_sending ? 1 : 0),
              itemBuilder: (context, i) {
                if (_sending && i == _messages.length) {
                  return Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: 4,
                      end: 48,
                      bottom: 16,
                    ),
                    child: Text(
                      s.tr('ai_assistant_thinking'),
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.45,
                          ),
                    ),
                  );
                }
                final m = _messages[i];
                final mine = m.role == 'user';
                if (mine) {
                  return Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Container(
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.sizeOf(context).width * 0.82,
                      ),
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: LaniOcean.primary,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Text(
                        m.text,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                              color: LaniOcean.onPrimary,
                              height: 1.4,
                            ),
                      ),
                    ),
                  );
                }
                return Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: 2,
                    end: 28,
                    bottom: 18,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        m.text,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                              color: scheme.onSurface,
                              height: 1.5,
                            ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          LaniTapScale(
                            onTap: () => unawaited(_speak(m.text, i)),
                            child: Icon(
                              _speakingIndex == i
                                  ? FLucideIcons.volume2
                                  : FLucideIcons.volume,
                              size: 16,
                              color: _speakingIndex == i
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 14),
                          LaniTapScale(
                            onTap: () => Clipboard.setData(
                              ClipboardData(text: m.text),
                            ),
                            child: Icon(
                              FLucideIcons.copy,
                              size: 16,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 14),
                          LaniTapScale(
                            onTap: () {
                              final lastUser = _messages.lastWhere(
                                (x) => x.role == 'user',
                                orElse: () =>
                                    _Bubble(role: 'user', text: ''),
                              );
                              if (lastUser.text.isNotEmpty) {
                                unawaited(_send(lastUser.text));
                              }
                            },
                            child: Icon(
                              FLucideIcons.refreshCw,
                              size: 16,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      if (m.cards.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _AiCards(
                          cards: m.cards,
                          onBuy: (id, {variantId, qty}) => unawaited(
                            _send(
                              'buy it',
                              focus: [id],
                              variantId: variantId,
                              command: {
                                'type': 'add_to_cart',
                                'productId': id,
                                if (variantId != null) 'variantId': variantId,
                                'qty': qty ?? 1,
                              },
                            ),
                          ),
                          onWish: (id) => unawaited(
                            _send(
                              'wishlist',
                              focus: [id],
                              command: {
                                'type': 'toggle_wishlist',
                                'productId': id,
                              },
                            ),
                          ),
                          onRemove: (id) => unawaited(
                            _send(
                              'remove it',
                              focus: [id],
                              command: {
                                'type': 'set_qty',
                                'productId': id,
                                'qty': 0,
                              },
                            ),
                          ),
                          onAddress: (id) => unawaited(
                            _send(
                              'address',
                              command: {
                                'type': 'pick_address',
                                'addressId': id,
                              },
                            ),
                          ),
                          onOpen: (id) => context.push('/product/$id'),
                          onCheckout: () => context.push('/checkout'),
                          onOrders: () => context.push('/orders'),
                        ),
                      ],
                      if (m.cards.isEmpty &&
                          (m.productIds.isNotEmpty ||
                              (m.searchQuery ?? '').trim().isNotEmpty)) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _geminiChip(
                              label: m.productIds.isEmpty
                                  ? s.tr('ai_assistant_action_search')
                                  : s.tr('ai_assistant_show_products', {
                                      'count': '${m.productIds.length}',
                                    }),
                              onTap: () => _openProducts(
                                m.productIds,
                                m.searchQuery,
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (m.cards.isEmpty && m.actions.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: m.actions
                              .map(
                                (a) => _geminiChip(
                                  label: _actionLabel(a, s),
                                  onTap: () => _runAction(a),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                      if (m.suggestions.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: m.suggestions
                              .map(
                                (chip) => _geminiChip(
                                  label: chip,
                                  enabled: !_sending,
                                  onTap: () => unawaited(_send(chip)),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(12, 4, 12, 10 + pad.bottom * 0.15),
              child: (_voiceRecording || _voiceConverting)
                  ? _VoiceMessageBar(
                      secondsLabel: _voiceClock(_voiceSeconds),
                      preview: _voicePartial.isNotEmpty
                          ? _voicePartial
                          : s.tr('ai_assistant_voice_listening'),
                      converting: _voiceConverting,
                      convertingLabel: s.tr('ai_assistant_voice_to_text'),
                      cancelLabel: s.tr('cancel'),
                      sendLabel: s.tr('ai_assistant_voice_send'),
                      onCancel: () =>
                          unawaited(_finishVoiceMessage(send: false)),
                      onSend: () =>
                          unawaited(_finishVoiceMessage(send: true)),
                    )
                  : Material(
                      // Recessed field grey on page canvas (not a white card).
                      color: LaniColors.fieldFill,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                      child: Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          6,
                          6,
                          6,
                          6,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: _sending
                                  ? null
                                  : () => unawaited(_photo()),
                              icon: Icon(
                                FLucideIcons.image,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            Expanded(
                              child: TextField(
                                controller: _composer,
                                enabled: !_sending,
                                maxLines: 4,
                                minLines: 1,
                                textInputAction: TextInputAction.send,
                                onSubmitted: (v) => unawaited(_send(v)),
                                style:
                                    Theme.of(context).textTheme.bodyLarge,
                                decoration: InputDecoration(
                                  hintText: s.tr('ai_assistant_hint'),
                                  border: InputBorder.none,
                                  filled: false,
                                  isDense: true,
                                  contentPadding:
                                      const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 10,
                                  ),
                                ),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: s.tr('ai_live'),
                              onPressed: _sending || _liveOpen
                                  ? null
                                  : () => unawaited(_openLive()),
                              icon: Icon(
                                FLucideIcons.audioLines,
                                color: scheme.primary,
                              ),
                            ),
                            GestureDetector(
                              onLongPressStart: _sending
                                  ? null
                                  : (_) => unawaited(_startVoiceMessage()),
                              onLongPressEnd: _sending
                                  ? null
                                  : (_) => unawaited(
                                        _finishVoiceMessage(send: true),
                                      ),
                              child: IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: s.tr('ai_assistant_voice_hint'),
                                onPressed: _sending
                                    ? null
                                    : () => unawaited(_startVoiceMessage()),
                                icon: Icon(
                                  FLucideIcons.mic,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            LaniPrimaryIconButton(
                              icon: FLucideIcons.arrowUp,
                              size: 40,
                              iconSize: 20,
                              borderRadius: 999,
                              busy: _sending,
                              onPress: _sending
                                  ? null
                                  : () =>
                                      unawaited(_send(_composer.text)),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Voice-message style capture bar — records on-device, converts to text.
class _VoiceMessageBar extends StatelessWidget {
  const _VoiceMessageBar({
    required this.secondsLabel,
    required this.preview,
    required this.converting,
    required this.convertingLabel,
    required this.cancelLabel,
    required this.sendLabel,
    required this.onCancel,
    required this.onSend,
  });

  final String secondsLabel;
  final String preview;
  final bool converting;
  final String convertingLabel;
  final String cancelLabel;
  final String sendLabel;
  final VoidCallback onCancel;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLowest,
      elevation: 0,
      shadowColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          color: scheme.surfaceContainerLowest,
          boxShadow: LaniSurfaces.elevationSoft,
        ),
        child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 8, 8),
        child: Row(
          children: [
            IconButton(
              tooltip: cancelLabel,
              onPressed: converting ? null : onCancel,
              icon: Icon(
                FLucideIcons.x,
                color: scheme.onSurfaceVariant,
              ),
            ),
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: converting ? scheme.onSurfaceVariant : LaniOcean.danger,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              secondsLabel,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                converting ? convertingLabel : preview,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurface,
                      height: 1.3,
                    ),
              ),
            ),
            const SizedBox(width: 6),
            LaniPrimaryIconButton(
              icon: converting ? FLucideIcons.loaderCircle : FLucideIcons.check,
              size: 40,
              iconSize: 20,
              borderRadius: 999,
              busy: converting,
              tooltip: sendLabel,
              onPress: converting ? null : onSend,
            ),
          ],
        ),
        ),
      ),
    );
  }
}

class _AiCards extends ConsumerWidget {
  const _AiCards({
    required this.cards,
    required this.onBuy,
    required this.onWish,
    required this.onRemove,
    required this.onAddress,
    required this.onOpen,
    required this.onCheckout,
    required this.onOrders,
  });

  final List<AiShopCard> cards;
  final void Function(String id, {String? variantId, int? qty}) onBuy;
  final void Function(String id) onWish;
  final void Function(String id) onRemove;
  final void Function(String id) onAddress;
  final void Function(String id) onOpen;
  final VoidCallback onCheckout;
  final VoidCallback onOrders;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    return Column(
      children: [
        for (final card in cards) ...[
          if (card.type == 'product')
            _ProductRow(
              card: card,
              buyLabel: s.tr('buy_now'),
              onBuy: (variantId, qty) => onBuy(card.id, variantId: variantId, qty: qty),
              onWish: () => onWish(card.id),
              onOpen: () => onOpen(card.id),
            ),
          if (card.type == 'compare')
            _CompareBlock(card: card, onOpen: onOpen),
          if (card.type == 'reviews')
            _NoteBlock(title: card.name, body: card.summary.isEmpty ? s.tr('ai_assistant_empty') : card.summary),
          if (card.type == 'address')
            _AddressBlock(card: card, onPick: () => onAddress(card.id)),
          if (card.type == 'track')
            _NoteBlock(
              title: OrderLabels.orderStatus(s.valueOrNull, card.status),
              body: card.steps
                  .map((e) => OrderLabels.orderStatus(s.valueOrNull, e.name))
                  .where((e) => e.isNotEmpty)
                  .join(' · '),
            ),
          if (card.type == 'plan')
            _NoteBlock(title: card.plan, body: ''),
          if (card.type == 'cart')
            _CartRow(
              card: card,
              checkoutLabel: s.tr('checkout'),
              onCheckout: onCheckout,
            ),
          if (card.type == 'order')
            _OrderRow(card: card, onOpen: onOrders),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _ProductRow extends StatefulWidget {
  const _ProductRow({
    required this.card,
    required this.buyLabel,
    required this.onBuy,
    required this.onWish,
    required this.onOpen,
  });

  final AiShopCard card;
  final String buyLabel;
  final void Function(String? variantId, int qty) onBuy;
  final VoidCallback onWish;
  final VoidCallback onOpen;

  @override
  State<_ProductRow> createState() => _ProductRowState();
}

class _ProductRowState extends State<_ProductRow> {
  int _qty = 1;
  String? _variantId;

  @override
  void initState() {
    super.initState();
    _variantId = widget.card.variants.isEmpty ? null : widget.card.variants.first.id;
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    final scheme = Theme.of(context).colorScheme;
    return LaniBuyerPanel(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: widget.onOpen,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 64,
                    height: 64,
                    child: AppNetworkImage(
                      url: resolveMediaUrl(card.image),
                      width: 64,
                      height: 64,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      card.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    PriceText(
                      card.price,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (card.variants.length > 1)
            Wrap(
              spacing: 6,
              children: [
                for (final variant in card.variants)
                  ChoiceChip(
                    label: Text(variant.name.isEmpty ? variant.id : variant.name),
                    selected: _variantId == variant.id,
                    onSelected: (_) => setState(() => _variantId = variant.id),
                  ),
              ],
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              IconButton(
                onPressed: _qty > 1 ? () => setState(() => _qty -= 1) : null,
                icon: const Icon(Icons.remove),
              ),
              Text('$_qty'),
              IconButton(
                onPressed: _qty < 9 ? () => setState(() => _qty += 1) : null,
                icon: const Icon(Icons.add),
              ),
              const Spacer(),
              IconButton(onPressed: widget.onWish, icon: const Icon(Icons.favorite_border)),
              SizedBox(
                width: 108,
                child: LaniPrimaryButton(
                  icon: FLucideIcons.shoppingBag,
                  label: widget.buyLabel,
                  expand: false,
                  onPress: () => widget.onBuy(_variantId, _qty),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CompareBlock extends StatelessWidget {
  const _CompareBlock({required this.card, required this.onOpen});

  final AiShopCard card;
  final void Function(String id) onOpen;

  @override
  Widget build(BuildContext context) {
    return LaniBuyerPanel(
      padding: const EdgeInsets.all(10),
      child: Column(
        children: [
          for (final row in card.rows)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(row.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: PriceText(row.price),
              onTap: () => onOpen(row.id),
            ),
        ],
      ),
    );
  }
}

class _NoteBlock extends StatelessWidget {
  const _NoteBlock({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return LaniBuyerPanel(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          if (body.isNotEmpty) Text(body),
        ],
      ),
    );
  }
}

class _AddressBlock extends StatelessWidget {
  const _AddressBlock({required this.card, required this.onPick});

  final AiShopCard card;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    return LaniBuyerPanel(
      padding: const EdgeInsets.all(10),
      selected: card.isDefault,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(card.label.isEmpty ? card.name : card.label),
        onTap: onPick,
      ),
    );
  }
}

class _CartRow extends StatelessWidget {
  const _CartRow({
    required this.card,
    required this.checkoutLabel,
    required this.onCheckout,
  });

  final AiShopCard card;
  final String checkoutLabel;
  final VoidCallback onCheckout;

  @override
  Widget build(BuildContext context) {
    return LaniBuyerPanel(
      padding: const EdgeInsets.all(10),
      selected: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final line in card.lines.take(4))
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${line.qty} × ${line.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  PriceText(line.price * line.qty),
                ],
              ),
            ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: PriceText(
                  card.total,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              SizedBox(
                width: 132,
                child: LaniPrimaryButton(
                  icon: FLucideIcons.wallet,
                  label: checkoutLabel,
                  expand: false,
                  onPress: onCheckout,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OrderRow extends ConsumerWidget {
  const _OrderRow({required this.card, required this.onOpen});

  final AiShopCard card;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider).code;
    final kurdish = lang == 'ckb' || lang == 'bad' || lang == 'hac';
    final items = _nativeItemLine(card.items, kurdish);
    return LaniBuyerPanel(
      padding: const EdgeInsets.all(10),
      child: LaniTapScale(
        onTap: onOpen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              OrderLabels.orderStatus(s.valueOrNull, card.status),
              style: Theme.of(context).textTheme.labelLarge,
            ),
            if (card.day.isNotEmpty)
              Text(
                card.day,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            if (items.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(items, maxLines: 2, overflow: TextOverflow.ellipsis),
            ],
            if (card.total > 0) ...[
              const SizedBox(height: 4),
              PriceText(card.total),
            ],
          ],
        ),
      ),
    );
  }
}

String _nativeItemLine(String raw, bool kurdish) {
  var text = raw.replaceAll(RegExp(r'LC-[0-9A-Fa-f]+'), '');
  text = text.replaceAll(RegExp(r'\s*[—–-]\s*'), ' ');
  if (kurdish) {
    text = text.replaceAllMapped(
      RegExp(r'(\d+)\s*x\b', caseSensitive: false),
      (m) => '${m[1]} دانە',
    );
  }
  return text.replaceAll(RegExp(r'\s+'), ' ').trim();
}
