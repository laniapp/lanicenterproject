import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Chatwoot ActionCable client for contact [pubsubToken] (RoomChannel).
class SupportCableClient {
  SupportCableClient({
    required this.cableUrl,
    required this.pubsubToken,
    this.onMessage,
    this.onTyping,
    this.onStatus,
    this.onConnectionChanged,
  });

  final Uri cableUrl;
  final String pubsubToken;
  final void Function(Map<String, dynamic> messageJson)? onMessage;
  final void Function({required bool typing, String? agentName})? onTyping;
  final void Function(String status)? onStatus;
  final void Function(bool connected)? onConnectionChanged;

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Timer? _presence;
  Timer? _reconnect;
  bool _disposed = false;
  bool _connected = false;
  int _attempt = 0;
  late final String _identifier = jsonEncode({
    'channel': 'RoomChannel',
    'pubsub_token': pubsubToken,
  });

  bool get isConnected => _connected;

  void connect() {
    if (_disposed) return;
    _reconnect?.cancel();
    _closeSocket(notify: false);
    try {
      final ch = WebSocketChannel.connect(cableUrl);
      _channel = ch;
      _sub = ch.stream.listen(
        _onData,
        onError: (Object e, StackTrace st) {
          debugPrint('[support-cable] error: $e');
          _handleDisconnect();
        },
        onDone: _handleDisconnect,
        cancelOnError: true,
      );
    } catch (e) {
      debugPrint('[support-cable] connect failed: $e');
      _handleDisconnect();
    }
  }

  void dispose() {
    _disposed = true;
    _reconnect?.cancel();
    _presence?.cancel();
    _closeSocket(notify: true);
  }

  void _closeSocket({required bool notify}) {
    _presence?.cancel();
    _presence = null;
    _sub?.cancel();
    _sub = null;
    try {
      _channel?.sink.close();
    } catch (_) {}
    _channel = null;
    if (_connected) {
      _connected = false;
      if (notify) onConnectionChanged?.call(false);
    }
  }

  void _handleDisconnect() {
    if (_disposed) return;
    final was = _connected;
    _closeSocket(notify: false);
    if (was) onConnectionChanged?.call(false);
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_disposed) return;
    _reconnect?.cancel();
    final delay = Duration(
      milliseconds: (800 * (1 << _attempt.clamp(0, 5))).clamp(800, 20000),
    );
    _attempt++;
    _reconnect = Timer(delay, () {
      if (!_disposed) connect();
    });
  }

  void _onData(dynamic raw) {
    if (_disposed) return;
    Map<String, dynamic>? packet;
    try {
      if (raw is String) {
        packet = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      } else if (raw is List<int>) {
        packet = Map<String, dynamic>.from(
          jsonDecode(utf8.decode(raw)) as Map,
        );
      }
    } catch (e) {
      debugPrint('[support-cable] bad frame: $e');
      return;
    }
    if (packet == null) return;

    final type = packet['type']?.toString();
    if (type == 'welcome') {
      _subscribe();
      return;
    }
    if (type == 'ping' || type == 'disconnect' || type == 'reject_subscription') {
      if (type == 'reject_subscription') {
        debugPrint('[support-cable] subscription rejected');
        _handleDisconnect();
      }
      return;
    }
    if (type == 'confirm_subscription') {
      _attempt = 0;
      if (!_connected) {
        _connected = true;
        onConnectionChanged?.call(true);
      }
      _startPresence();
      return;
    }

    final message = packet['message'];
    if (message is! Map) return;
    final msg = Map<String, dynamic>.from(message);
    final event = msg['event']?.toString() ?? '';
    final data = msg.containsKey('data') ? msg['data'] : msg;
    _dispatch(event, data);
  }

  void _subscribe() {
    _send({
      'command': 'subscribe',
      'identifier': _identifier,
    });
  }

  void _startPresence() {
    _presence?.cancel();
    void ping() {
      _send({
        'command': 'message',
        'identifier': _identifier,
        'data': jsonEncode({'action': 'update_presence'}),
      });
    }

    ping();
    _presence = Timer.periodic(const Duration(seconds: 30), (_) => ping());
  }

  void _send(Map<String, dynamic> payload) {
    final ch = _channel;
    if (ch == null) return;
    try {
      ch.sink.add(jsonEncode(payload));
    } catch (e) {
      debugPrint('[support-cable] send failed: $e');
    }
  }

  void _dispatch(String event, dynamic data) {
    final normalized = event.replaceAll('_', '.');
    final effective = event.isNotEmpty ? event : normalized;
    switch (effective) {
      case 'message.created':
      case 'message_created':
      case 'message.updated':
      case 'message_updated':
        if (data is Map) {
          onMessage?.call(Map<String, dynamic>.from(data));
        }
        break;
      case 'conversation.typing_on':
      case 'conversation_typing_on':
        _handleTyping(data, true);
        break;
      case 'conversation.typing_off':
      case 'conversation_typing_off':
        _handleTyping(data, false);
        break;
      case 'conversation.status_changed':
      case 'conversation_status_changed':
        if (data is Map) {
          final status = data['status']?.toString();
          if (status != null && status.isNotEmpty) onStatus?.call(status);
        }
        break;
      default:
        break;
    }
  }

  void _handleTyping(dynamic data, bool on) {
    if (data is! Map) {
      onTyping?.call(typing: on);
      return;
    }
    final user = data['user'];
    String? name;
    var isAgent = true;
    if (user is Map) {
      name = user['available_name']?.toString() ?? user['name']?.toString();
      final t = user['type']?.toString().toLowerCase() ?? '';
      // Contact typing echoes are filtered server-side, but guard anyway.
      if (t == 'contact') isAgent = false;
    }
    if (!isAgent) return;
    onTyping?.call(typing: on, agentName: name);
  }
}
