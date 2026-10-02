import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:lanicenter_supplier/core/constants/api_constants.dart';
import 'package:lanicenter_supplier/core/network/api_client.dart';
import 'package:lanicenter_supplier/services/live_alarm_service.dart';
import 'package:lanicenter_supplier/services/push_token_service.dart';

/// Self-hosted ntfy subscriber for supplier (no Firebase required).
/// Only alerts on *new* messages — never replays the topic cache on connect.
class NtfyPushService {
  NtfyPushService._();
  static final NtfyPushService instance = NtfyPushService._();

  bool _active = false;
  String? _topic;
  String? _sseUrl;
  int _backoffSec = 2;
  int _pumpGen = 0;
  LiveAlarmService? _alarms;
  final _seenIds = <String>{};
  static const _maxSeen = 80;
  /// Ignore retained/cached messages older than this (connect replay guard).
  static const _maxAgeSec = 45;

  bool get isActive => _active && (_topic?.isNotEmpty ?? false);

  void bindAlarms(LiveAlarmService alarms) {
    _alarms = alarms;
  }

  Future<void> sync({
    required ApiClient api,
    required PushTokenService tokens,
    required bool authenticated,
  }) async {
    if (kIsWeb || !authenticated) {
      await stop();
      return;
    }
    try {
      final res = await api.dio.get(
        ApiConstants.authPushConfig,
        options: Options(
          sendTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 5),
        ),
      );
      final data = res.data;
      if (data is! Map) return;
      final ntfy = data['ntfy'];
      if (ntfy is! Map || ntfy['enabled'] != true) {
        await stop();
        return;
      }
      final topic = ntfy['topic']?.toString() ?? '';
      var sseUrl = ntfy['sseUrl']?.toString() ?? '';
      if (topic.isEmpty || sseUrl.isEmpty) {
        await stop();
        return;
      }
      sseUrl = _withSinceLatest(sseUrl);

      await tokens.registerToken(topic, platform: 'ntfy');

      if (_sseUrl == sseUrl && _active) return;
      await _listen(sseUrl, topic);
    } catch (e) {
      if (kDebugMode) debugPrint('[ntfy] sync failed: $e');
    }
  }

  /// ntfy default SSE replays cache; `since=latest` = only messages after subscribe.
  static String _withSinceLatest(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return url;
    final q = Map<String, String>.from(uri.queryParameters);
    q['since'] = 'latest';
    return uri.replace(queryParameters: q).toString();
  }

  Future<void> _listen(String sseUrl, String topic) async {
    await stop(keepFlags: true);
    _topic = topic;
    _sseUrl = sseUrl;
    _active = true;
    _backoffSec = 2;
    final gen = ++_pumpGen;
    unawaited(_pump(gen));
  }

  Future<void> _pump(int gen) async {
    while (_active && _sseUrl != null && gen == _pumpGen) {
      HttpClient? client;
      try {
        client = HttpClient();
        client.connectionTimeout = const Duration(seconds: 20);
        final req = await client.getUrl(Uri.parse(_sseUrl!));
        req.headers.set(HttpHeaders.acceptHeader, 'text/event-stream');
        final res = await req.close();
        if (res.statusCode != 200) {
          throw HttpException('ntfy sse ${res.statusCode}');
        }
        _backoffSec = 2;
        final lines = res.transform(utf8.decoder).transform(const LineSplitter());
        await for (final line in lines) {
          if (!_active || gen != _pumpGen) break;
          if (!line.startsWith('data:')) continue;
          final raw = line.substring(5).trim();
          if (raw.isEmpty || raw == 'null') continue;
          _handlePayload(raw);
        }
      } catch (e) {
        if (kDebugMode && gen == _pumpGen) debugPrint('[ntfy] reconnect: $e');
      } finally {
        client?.close(force: true);
      }
      if (!_active || gen != _pumpGen) break;
      await Future<void>.delayed(Duration(seconds: _backoffSec));
      _backoffSec = (_backoffSec * 2).clamp(2, 60);
    }
  }

  void _handlePayload(String raw) {
    try {
      final map = jsonDecode(raw);
      if (map is! Map) return;

      final event = map['event']?.toString() ?? '';
      // open / keepalive / poll — never alarm
      if (event == 'open' ||
          event == 'keepalive' ||
          event == 'poll_request' ||
          event == 'subscription') {
        return;
      }
      if (event.isNotEmpty && event != 'message') return;

      final id = map['id']?.toString() ?? '';
      if (id.isNotEmpty) {
        if (_seenIds.contains(id)) return;
        _seenIds.add(id);
        while (_seenIds.length > _maxSeen) {
          _seenIds.remove(_seenIds.first);
        }
      }

      final timeSec = int.tryParse('${map['time'] ?? ''}');
      if (timeSec != null && timeSec > 0) {
        final age = DateTime.now().millisecondsSinceEpoch ~/ 1000 - timeSec;
        if (age > _maxAgeSec) return;
      }

      final title = map['title']?.toString() ?? '';
      var body = map['message']?.toString() ?? '';
      if (title.isEmpty && body.isEmpty) return;

      String orderId = '';
      final extrasIdx = body.lastIndexOf('\n\n{');
      if (extrasIdx >= 0) {
        try {
          final extras = jsonDecode(body.substring(extrasIdx + 2));
          if (extras is Map) {
            orderId =
                extras['orderId']?.toString() ?? extras['id']?.toString() ?? '';
          }
        } catch (_) {}
        body = body.substring(0, extrasIdx).trim();
      }
      final alarms = _alarms;
      if (alarms == null) return;
      unawaited(
        alarms.showRemoteAlarm(
          title: title.isEmpty ? 'Lani' : title,
          body: body,
          orderId: orderId,
        ),
      );
    } catch (_) {}
  }

  Future<void> stop({bool keepFlags = false}) async {
    _active = false;
    _pumpGen++;
    if (!keepFlags) {
      _topic = null;
      _sseUrl = null;
    }
  }

  Future<void> clearRegistration(PushTokenService tokens) async {
    final topic = _topic;
    await stop();
    if (topic != null && topic.isNotEmpty) {
      await tokens.unregisterToken(topic);
    }
  }
}
