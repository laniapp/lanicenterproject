import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/core/utils/media_url.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/services/ai_assistant_service.dart';
import 'package:lanicenter/services/ai_chat_history.dart';
import 'package:lanicenter/services/telemetry.dart';
import 'package:lanicenter/widgets/app_network_image.dart';
import 'package:lanicenter/widgets/price_text.dart';
import 'package:lanicenter/widgets/profile/subscription_card.dart';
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

  Future<void> _send(String raw, {List<String>? focus}) async {
    final text = raw.trim();
    if (text.isEmpty || _sending) return;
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
        cancelToken: token,
      );
      if (!mounted || token.isCancelled) return;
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
      if (reply.openCheckout && mounted) {
        await ref.read(cartProvider.notifier).refresh(showLoading: false);
        if (!mounted) return;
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
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel || !mounted) return;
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
        _messages.add(
          _Bubble(
            role: 'assistant',
            text: isQuota
                ? s.tr(
                    errorKey == 'err_ai_plus_required'
                        ? 'ai_assistant_quota_plus'
                        : 'ai_assistant_quota',
                  )
                : isUnavailable && softReply.isNotEmpty
                    ? softReply
                    : isUnavailable
                        ? s.tr('ai_assistant_unavailable')
                        : ApiErrors.message(e, s.valueOrNull),
            suggestions: softSuggestions,
            actions: [
              ...softActions,
              if (isQuota && !_plusActive) AiChatAction(type: 'open_plus'),
              if (softActions.isEmpty) AiChatAction(type: 'open_support'),
            ],
          ),
        );
        _sending = false;
      });
      _scrollToEnd();
      unawaited(_persist());
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _messages.add(
          _Bubble(
            role: 'assistant',
            text: s.tr('ai_assistant_unavailable'),
            actions: [AiChatAction(type: 'open_support')],
          ),
        );
        _sending = false;
      });
      _scrollToEnd();
      unawaited(_persist());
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

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final pad = MediaQuery.paddingOf(context);

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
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
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: Text(
                  s.tr('ai_assistant_remaining', {
                    'remaining': '$_remaining',
                    'limit': '$_limit',
                  }),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
            ),
          LaniBarIcon(
            tooltip: s.tr('search_page_title'),
            icon: FLucideIcons.search,
            onTap: () => context.push('/search'),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: EdgeInsets.fromLTRB(16, 8, 16, 12 + pad.bottom),
              itemCount: _messages.length + (_sending ? 1 : 0),
              itemBuilder: (context, i) {
                if (_sending && i == _messages.length) {
                  return Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: LaniSurfaces.elevationSoft,
                      ),
                      child: Text(
                        s.tr('ai_assistant_thinking'),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  );
                }
                final m = _messages[i];
                final mine = m.role == 'user';
                return Align(
                  alignment: mine
                      ? AlignmentDirectional.centerEnd
                      : AlignmentDirectional.centerStart,
                  child: Container(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(context).width * 0.88,
                    ),
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    decoration: BoxDecoration(
                      color: mine
                          ? LaniOcean.primary
                          : LaniSurfaces.raisedOf(context),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: LaniSurfaces.elevationSoft,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          m.text,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: mine
                                    ? LaniOcean.onPrimary
                                    : Theme.of(context).colorScheme.onSurface,
                              ),
                        ),
                        if (!mine && m.cards.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          _AiCards(
                            cards: m.cards,
                            onBuy: (id) => unawaited(_send('buy it', focus: [id])),
                            onOpen: (id) => context.push('/product/$id'),
                            onCheckout: () => context.push('/checkout'),
                            onOrders: () => context.push('/orders'),
                          ),
                        ],
                        if (!mine &&
                            m.cards.isEmpty &&
                            (m.productIds.isNotEmpty ||
                                (m.searchQuery ?? '').trim().isNotEmpty)) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              LaniSelectChip(
                                label: m.productIds.isEmpty
                                    ? s.tr('ai_assistant_action_search')
                                    : s.tr('ai_assistant_show_products', {
                                        'count': '${m.productIds.length}',
                                      }),
                                selected: true,
                                compact: true,
                                onTap: () => _openProducts(
                                  m.productIds,
                                  m.searchQuery,
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (!mine && m.cards.isEmpty && m.actions.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: m.actions
                                .map(
                                  (a) => LaniSelectChip(
                                    label: _actionLabel(a, s),
                                    selected: true,
                                    compact: true,
                                    onTap: () => _runAction(a),
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                        if (!mine && m.suggestions.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: m.suggestions
                                .map(
                                  (chip) => LaniSelectChip(
                                    label: chip,
                                    selected: true,
                                    compact: true,
                                    enabled: !_sending,
                                    onTap: () => unawaited(_send(chip)),
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: LaniTextField(
                      controller: _composer,
                      hint: s.tr('ai_assistant_hint'),
                      maxLines: 4,
                      enabled: !_sending,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (v) => unawaited(_send(v)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  LaniPrimaryIconButton(
                    icon: FLucideIcons.send,
                    size: 48,
                    iconSize: 22,
                    borderRadius: LaniSpace.radiusMd,
                    busy: _sending,
                    onPress: _sending
                        ? null
                        : () => unawaited(_send(_composer.text)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
class _AiCards extends ConsumerWidget {
  const _AiCards({
    required this.cards,
    required this.onBuy,
    required this.onOpen,
    required this.onCheckout,
    required this.onOrders,
  });

  final List<AiShopCard> cards;
  final void Function(String id) onBuy;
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
              onBuy: () => onBuy(card.id),
              onOpen: () => onOpen(card.id),
            ),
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

class _ProductRow extends StatelessWidget {
  const _ProductRow({
    required this.card,
    required this.buyLabel,
    required this.onBuy,
    required this.onOpen,
  });

  final AiShopCard card;
  final String buyLabel;
  final VoidCallback onBuy;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LaniPanel(
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          GestureDetector(
            onTap: onOpen,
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
          const SizedBox(width: 8),
          SizedBox(
            width: 108,
            child: LaniPrimaryButton(
              label: buyLabel,
              expand: false,
              onPress: onBuy,
            ),
          ),
        ],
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
    return LaniPanel(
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

class _OrderRow extends StatelessWidget {
  const _OrderRow({required this.card, required this.onOpen});

  final AiShopCard card;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return LaniPanel(
      padding: const EdgeInsets.all(10),
      child: InkWell(
        onTap: onOpen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${card.day} · ${card.status}',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            if (card.items.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(card.items, maxLines: 2, overflow: TextOverflow.ellipsis),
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
