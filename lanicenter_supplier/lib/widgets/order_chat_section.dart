import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/models/ops_extra.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/providers/live_alarm_provider.dart';
import 'package:lanicenter_supplier/widgets/async_body.dart';

final orderChatProvider =
    FutureProvider.autoDispose.family<List<OrderChatMessage>, String>((
  ref,
  orderId,
) {
  return ref.watch(sellerApiProvider).listOrderMessages(orderId);
});

/// Invalidate thread when SSE reports a new message on this order.
final orderChatLiveSyncProvider = Provider.autoDispose.family<void, String>((
  ref,
  orderId,
) {
  final sub = ref.watch(liveAlarmProvider).events.listen((ev) {
    if (ev.type != 'chat') return;
    final target = ev.orderId;
    if (target == null || target != orderId) return;
    ref.invalidate(orderChatProvider(orderId));
  });
  ref.onDispose(sub.cancel);
});

/// Telegram-style order thread for seller ↔ buyer messages.
class OrderChatSection extends ConsumerStatefulWidget {
  const OrderChatSection({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<OrderChatSection> createState() => _OrderChatSectionState();
}

class _OrderChatSectionState extends ConsumerState<OrderChatSection> {
  final _ctrl = TextEditingController();
  final _pending = <OrderChatMessage>[];
  var _sending = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _send(AppStrings strings) async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _sending) return;
    LaniMotion.lightHaptic();
    final optimistic = OrderChatMessage(
      id: 'pending-${DateTime.now().microsecondsSinceEpoch}',
      senderType: 'SELLER_STAFF',
      senderId: '',
      body: text,
      createdAt: DateTime.now(),
    );
    setState(() {
      _pending.add(optimistic);
      _sending = true;
    });
    _ctrl.clear();
    try {
      await ref.read(sellerApiProvider).postOrderMessage(widget.orderId, text);
      if (mounted) {
        setState(() => _pending.remove(optimistic));
      }
      ref.invalidate(orderChatProvider(widget.orderId));
    } catch (e) {
      if (mounted) {
        setState(() => _pending.remove(optimistic));
        ApiErrors.showSnack(context, ref, e);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  List<OrderChatMessage> _merged(List<OrderChatMessage> server) {
    if (_pending.isEmpty) return server;
    final ids = server.map((m) => m.id).toSet();
    final tail = _pending.where((m) => !ids.contains(m.id)).toList();
    return [...server, ...tail];
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(orderChatLiveSyncProvider(widget.orderId));
    final stringsAsync = ref.watch(stringsProvider);
    final strings =
        stringsAsync.valueOrNull ?? AppStrings(const {}, AppLang.ckb);
    final async = ref.watch(orderChatProvider(widget.orderId));

    return LaniPanel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LaniPanelHeader(title: strings.tr('chat')),
          const SizedBox(height: 8),
          AsyncBody(
            async: async,
            onRetry: () => ref.invalidate(orderChatProvider(widget.orderId)),
            builder: (messages) {
              final thread = _merged(messages);
              if (thread.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    strings.softMin(
                      'chat_empty',
                      strings.tr('empty'),
                    ),
                    style: TextStyle(color: LaniColors.textMuted),
                  ),
                );
              }
              return Column(
                children: [
                  for (final message in thread)
                    _Bubble(
                      key: ValueKey(message.id),
                      message: message,
                      strings: strings,
                      pending: message.id.startsWith('pending-'),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          _Composer(
            controller: _ctrl,
            sending: _sending,
            hint: strings.tr('type_message'),
            onChanged: (_) => setState(() {}),
            onSend: () => _send(strings),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    super.key,
    required this.message,
    required this.strings,
    this.pending = false,
  });

  final OrderChatMessage message;
  final AppStrings strings;
  final bool pending;

  @override
  Widget build(BuildContext context) {
    final mine = message.isStaff;
    return LaniPopIn(
      duration: LaniMotion.fast,
      beginScale: 0.92,
      offset: 0.02,
      child: Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: AnimatedOpacity(
          duration: LaniMotion.fast,
          opacity: pending ? 0.72 : 1,
          child: Container(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.78,
            ),
            margin: const EdgeInsets.symmetric(vertical: 5),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: mine ? LaniColors.primary : LaniColors.surface,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(16),
                topRight: const Radius.circular(16),
                bottomLeft: Radius.circular(mine ? 16 : 4),
                bottomRight: Radius.circular(mine ? 4 : 16),
              ),
              border: mine ? null : Border.all(color: LaniColors.border),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0A0F172A),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment:
                  mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                if (!mine)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      strings.tr('customer'),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: LaniColors.primary,
                      ),
                    ),
                  ),
                Text(
                  message.body,
                  style: TextStyle(
                    color: mine ? Colors.white : LaniColors.text,
                    fontSize: 14.5,
                    height: 1.35,
                  ),
                ),
              ],
            ),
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
    required this.hint,
    required this.onChanged,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool sending;
  final String hint;
  final ValueChanged<String> onChanged;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final canSend = !sending && controller.text.trim().isNotEmpty;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: LaniTextField(
            controller: controller,
            hint: hint,
            maxLines: 4,
            enabled: !sending,
            onChanged: onChanged,
          ),
        ),
        const SizedBox(width: 8),
        LaniSpringTap(
          enabled: canSend,
          onTap: canSend ? onSend : null,
          child: AnimatedContainer(
            duration: LaniMotion.fast,
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: canSend
                  ? LaniColors.primary
                  : LaniColors.primary.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(16),
            ),
            child: sending
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(
                    FLucideIcons.send,
                    color: Colors.white,
                    size: 20,
                  ),
          ),
        ),
      ],
    );
  }
}
