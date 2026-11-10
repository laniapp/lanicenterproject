import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:lanicenter_supplier/core/constants/api_constants.dart';
import 'package:lanicenter_supplier/core/debug/device_log.dart';
import 'package:lanicenter_supplier/core/network/token_storage.dart';

typedef LiveEventHandler = void Function(String type, Map<String, dynamic> data);
typedef NotificationTapHandler = void Function(String? orderId);

class LiveBusEvent {
  const LiveBusEvent(this.type, this.data);
  final String type;
  final Map<String, dynamic> data;

  String? get orderId {
    final payload = data['payload'];
    if (payload is Map) {
      final id = '${payload['orderId'] ?? payload['id'] ?? ''}'.trim();
      if (id.isNotEmpty) return id;
    }
    final top = '${data['orderId'] ?? ''}'.trim();
    return top.isEmpty ? null : top;
  }
}

/// Foreground live updates via SSE + local high-priority order alarms.
class LiveAlarmService {
  LiveAlarmService(this._tokens);

  final TokenStorage _tokens;
  /// App UI language: en | ckb | ar (default ckb for Kurdistan sellers).
  String langCode = 'ckb';
  final _plugin = FlutterLocalNotificationsPlugin();
  final _events = StreamController<LiveBusEvent>.broadcast();
  http.Client? _client;
  StreamSubscription<String>? _sub;
  Timer? _reconnect;
  var _reconnectAttempt = 0;
  bool _initialized = false;
  bool _wantRunning = false;
  LiveEventHandler? onEvent;
  NotificationTapHandler? onNotificationTap;
  Map<String, bool> _notifPrefs = const {
    'orders': true,
    'chat': true,
    'stock': true,
  };

  Stream<LiveBusEvent> get events => _events.stream;

  void applyNotifPrefs(Map<String, bool> prefs) {
    _notifPrefs = {
      'orders': prefs['orders'] != false,
      'chat': prefs['chat'] != false,
      'stock': prefs['stock'] != false,
    };
  }

  static const _channelId = 'lani_seller_alarm_v2';
  static const _channelName = 'Order alarms';
  static const _soundOrder = 'lani_order_alarm';
  static const _soundChat = 'lani_chat';

  Future<void> init() async {
    if (_initialized) return;
    const android = AndroidInitializationSettings('@drawable/ic_stat_lani');
    const ios = DarwinInitializationSettings();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: android,
        iOS: ios,
        macOS: ios,
      ),
      onDidReceiveNotificationResponse: (resp) {
        final payload = (resp.payload ?? '').trim();
        onNotificationTap?.call(payload.isEmpty ? null : payload);
      },
    );
    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.requestNotificationsPermission();
    await androidPlugin?.createNotificationChannel(
      AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: 'Loud alerts for new seller orders',
        importance: Importance.max,
        playSound: true,
        sound: const RawResourceAndroidNotificationSound(_soundOrder),
        enableVibration: true,
      ),
    );
    _initialized = true;

    // Cold start: user tapped a local alarm while the app was killed.
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true) {
      final payload = (launch!.notificationResponse?.payload ?? '').trim();
      if (payload.isNotEmpty) {
        Future<void>.delayed(const Duration(milliseconds: 700), () {
          onNotificationTap?.call(payload);
        });
      }
    }
  }

  /// Maps an alarm [kind] onto the seller's notification toggles. Unknown
  /// kinds fall back to the order channel so alerts are never silently lost.
  bool _notifAllowed(String kind) {
    switch (kind) {
      case 'chat':
        return _notifPrefs['chat'] != false;
      case 'stock':
        return _notifPrefs['stock'] != false;
      default:
        return _notifPrefs['orders'] != false;
    }
  }

  /// Used by FCM foreground handler (same channel / tap payload as SSE).
  Future<void> showRemoteAlarm({
    required String title,
    required String body,
    String orderId = '',
    String kind = 'order',
  }) async {
    if (!_notifAllowed(kind)) return;
    await _alarm(
      title: title,
      body: body,
      payload: orderId,
      sound: kind == 'chat' ? _soundChat : _soundOrder,
    );
  }

  Future<void> start() async {
    _wantRunning = true;
    await init();
    await _disconnect();
    final token = await _tokens.accessToken;
    if (token == null || token.isEmpty) return;
    final uri = Uri.parse(
      '${ApiConstants.baseUrl}${ApiConstants.live}?access_token=${Uri.encodeComponent(token)}',
    );
    _client = http.Client();
    try {
      final req = http.Request('GET', uri);
      req.headers['Accept'] = 'text/event-stream';
      final res = await _client!.send(req);
      if (res.statusCode != 200) {
        DeviceLog.error('SSE', 'Live stream HTTP ${res.statusCode}');
        // Auth dead — stop hammering DNS/API (was amplifying false "network" noise).
        if (res.statusCode == 401 || res.statusCode == 403) {
          _wantRunning = false;
          return;
        }
        _scheduleReconnect();
        return;
      }
      _reconnectAttempt = 0;
      final controller = StreamController<String>();
      res.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            controller.add,
            onError: (e) {
              controller.addError(e);
              _scheduleReconnect();
            },
            onDone: () {
              controller.close();
              _scheduleReconnect();
            },
          );
      var eventType = 'message';
      final dataBuf = StringBuffer();
      _sub = controller.stream.listen((line) {
        if (line.startsWith('event:')) {
          eventType = line.substring(6).trim();
          return;
        }
        if (line.startsWith('data:')) {
          dataBuf.writeln(line.substring(5).trim());
          return;
        }
        if (line.isEmpty && dataBuf.isNotEmpty) {
          final raw = dataBuf.toString().trim();
          dataBuf.clear();
          try {
            final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
            final ev = LiveBusEvent(eventType, map);
            if (!_events.isClosed) _events.add(ev);
            onEvent?.call(eventType, map);
            // Tray alerts come from FCM / ntfy only — do not local-alarm on
            // live SSE (would re-fire duplicates and confuse reconnects).
          } catch (e) {
            debugPrint('[live] parse $e');
          }
          eventType = 'message';
        }
      });
    } catch (e) {
      DeviceLog.error('SSE', 'Live stream connect failed: $e');
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (!_wantRunning) return;
    _reconnect?.cancel();
    _reconnectAttempt = (_reconnectAttempt + 1).clamp(1, 6);
    final seconds = (3 * (1 << (_reconnectAttempt - 1))).clamp(3, 60);
    _reconnect = Timer(Duration(seconds: seconds), () {
      if (_wantRunning) unawaited(start());
    });
  }

  Future<void> _alarm({
    required String title,
    required String body,
    String payload = '',
    String sound = _soundOrder,
  }) async {
    await _plugin.show(
      id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: 'Loud alerts for new seller orders',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.alarm,
          icon: 'ic_stat_lani',
          largeIcon: const DrawableResourceAndroidBitmap('ic_notification_large'),
          fullScreenIntent: true,
          playSound: true,
          sound: RawResourceAndroidNotificationSound(sound),
          enableVibration: true,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentSound: true,
          presentBadge: true,
          sound: '$sound.aiff',
        ),
      ),
      payload: payload,
    );
  }

  Future<void> _disconnect() async {
    await _sub?.cancel();
    _sub = null;
    _client?.close();
    _client = null;
  }

  Future<void> stop() async {
    _wantRunning = false;
    _reconnect?.cancel();
    _reconnect = null;
    await _disconnect();
  }
}
