import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:lanicenter/core/constants/api_constants.dart';
import 'package:lanicenter/core/network/api_client.dart';
import 'package:lanicenter/services/local_push_service.dart';
import 'package:lanicenter/services/notification_prefs.dart';

/// Self-hosted ntfy subscriber (no Firebase).
/// Only alerts on *new* messages — never replays the topic cache on connect.
class NtfyPushService {
  NtfyPushService._();
  static final NtfyPushService instance = NtfyPushService._();

  bool _active = false;
  String? _topic;
  String? _sseUrl;
  int _backoffSec = 2;
  int _pumpGen = 0;
  final _seenIds = <String>{};
  static const _maxSeen = 80;
  static const _maxAgeSec = 45;

  bool get isActive => _active && (_topic?.isNotEmpty ?? false);
  String? get topic => _topic;

  Future<void> sync({
    required ApiClient api,
    required bool authenticated,
    required String lang,
  }) async {
    if (kIsWeb || !authenticated) {
      await stop();
      return;
    }
    final enabled = await NotificationPrefs().orderAlerts;
    if (!enabled) {
      await stop();
      return;
    }

    try {
      final res = await api.dio.get(ApiConstants.pushConfig);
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

      await api.dio.post(
        ApiConstants.pushToken,
        data: {
          'token': topic,
          'platform': 'ntfy',
          'lang': lang,
        },
      );

      if (_sseUrl == sseUrl && _active) return;
      await _listen(sseUrl, topic);
    } catch (e) {
      if (kDebugMode) {
        // ignore: avoid_print
        print('[Lani] ntfy sync failed: $e');
      }
    }
  }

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
        if (kDebugMode && gen == _pumpGen) {
          // ignore: avoid_print
          print('[Lani] ntfy sse reconnect: $e');
        }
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

      final title = map['title']?.toString() ?? 'Lani Center';
      var body = map['message']?.toString() ?? map['body']?.toString() ?? '';
      String orderId = '';
      String type = '';
      String route = '/';
      final extrasIdx = body.lastIndexOf('\n\n{');
      if (extrasIdx >= 0) {
        try {
          final extras = jsonDecode(body.substring(extrasIdx + 2));
          if (extras is Map) {
            orderId = extras['orderId']?.toString() ?? '';
            type = extras['type']?.toString() ?? '';
            route = extras['route']?.toString() ?? '/';
          }
        } catch (e) {
          debugPrint('[ntfy] extras json parse failed: $e');
        }
        body = body.substring(0, extrasIdx).trim();
      }
      if (type == 'campaign') {
        unawaited(
          LocalPushService.instance.showCampaign(
            title: title,
            body: body,
            route: route,
          ),
        );
        return;
      }
      if (body.isEmpty && orderId.isEmpty) return;
      unawaited(
        LocalPushService.instance.showOrderUpdate(
          orderId: orderId.isEmpty ? 'order' : orderId,
          title: title,
          body: body,
        ),
      );
    } catch (e) {
      debugPrint('[ntfy] message handle failed: $e');
    }
  }

  Future<void> stop({bool keepFlags = false}) async {
    _active = false;
    _pumpGen++;
    if (!keepFlags) {
      _topic = null;
      _sseUrl = null;
    }
  }

  Future<void> clearRegistration(ApiClient api) async {
    final topic = _topic;
    await stop();
    if (topic == null || topic.isEmpty) return;
    try {
      await api.dio.delete(ApiConstants.pushToken, data: {'token': topic});
    } catch (e) {
      debugPrint('[ntfy] clearRegistration failed: $e');
    }
  }
}
