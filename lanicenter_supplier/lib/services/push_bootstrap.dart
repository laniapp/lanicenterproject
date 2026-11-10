import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_supplier/app_router.dart';
import 'package:lanicenter_supplier/firebase_options.dart';
import 'package:lanicenter_supplier/services/device_compat.dart';
import 'package:lanicenter_supplier/services/live_alarm_service.dart';
import 'package:lanicenter_supplier/services/ntfy_push_service.dart';
import 'package:lanicenter_supplier/services/push_token_service.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {}

/// FCM + ntfy for seller staff.
class PushBootstrap {
  PushBootstrap._();
  static final PushBootstrap instance = PushBootstrap._();

  bool _ready = false;
  bool _firebaseOk = false;
  String? _token;
  LiveAlarmService? _alarms;
  PushTokenService? _tokens;

  bool get isRemotePushActive =>
      (_firebaseOk && (_token?.isNotEmpty ?? false)) ||
      NtfyPushService.instance.isActive;

  Future<void> init({
    LiveAlarmService? alarms,
    PushTokenService? tokens,
  }) async {
    if (_ready || kIsWeb) return;
    _ready = true;
    _alarms = alarms;
    _tokens = tokens;
    if (alarms != null) NtfyPushService.instance.bindAlarms(alarms);

    try {
      final hasGms = await DeviceCompat.hasGooglePlayServices();
      if (!hasGms) {
        _firebaseOk = false;
        if (kDebugMode) {
          debugPrint('[push] No Google Play Services — FCM skipped (ntfy only)');
        }
        return;
      }

      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      final messaging = FirebaseMessaging.instance;
      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        if (kDebugMode) debugPrint('[push] FCM permission denied');
      } else {
        FirebaseMessaging.onMessage.listen((message) {
          if (!_isForThisApp(message)) return;
          final alarms = _alarms;
          if (alarms == null) return;
          final data = message.data;
          final event = '${data['event'] ?? data['type'] ?? ''}'.toLowerCase();
          final hasOrderKey =
              data.containsKey('orderId') || data.containsKey('id');
          if (event.contains('order') ||
              event.contains('chat') ||
              hasOrderKey) {
            final orderId = '${data['orderId'] ?? data['id'] ?? ''}'.trim();
            unawaited(alarms.showRemoteAlarm(
              title: message.notification?.title ?? 'New order',
              body: message.notification?.body ?? 'Open Orders to review.',
              orderId: orderId,
              kind: event.contains('chat') ? 'chat' : 'order',
            ));
          }
        });
        FirebaseMessaging.onMessageOpenedApp.listen(_openFromMessage);

        final initial = await messaging.getInitialMessage();
        if (initial != null) {
          Future<void>.delayed(const Duration(milliseconds: 700), () {
            _openFromMessage(initial);
          });
        }

        _token = await messaging.getToken();
        _firebaseOk = true;
        messaging.onTokenRefresh.listen((t) {
          _token = t;
          final service = _tokens;
          if (service != null && t.isNotEmpty) {
            unawaited(service.registerToken(t));
          }
        });
        // Register even if the first sync ran before getToken finished.
        final ready = _tokens;
        final current = _token;
        if (ready != null && current != null && current.isNotEmpty) {
          unawaited(ready.registerToken(current));
        }
        if (kDebugMode) {
          debugPrint(
            '[push] FCM ready (token ${(_token ?? '').isEmpty ? 'missing' : 'ok'})',
          );
        }
      }
    } catch (e) {
      _firebaseOk = false;
      if (kDebugMode) debugPrint('[push] FCM init failed: $e');
    }
  }

  void bindServices({
    required LiveAlarmService alarms,
    required PushTokenService tokens,
  }) {
    _alarms = alarms;
    _tokens = tokens;
    NtfyPushService.instance.bindAlarms(alarms);
  }

  Future<void> syncToken(PushTokenService tokens) async {
    _tokens = tokens;
    await NtfyPushService.instance.sync(
      api: tokens.apiClient,
      tokens: tokens,
      authenticated: true,
    );
    if (!_firebaseOk) return;
    final token = _token;
    if (token == null || token.isEmpty) return;
    await tokens.registerToken(token);
  }

  Future<void> clearToken(PushTokenService tokens) async {
    unawaited(NtfyPushService.instance.clearRegistration(tokens));
    unawaited(tokens.unregisterToken(_token));
  }

  bool _isForThisApp(RemoteMessage message) {
    final audience = message.data['audience']?.toString().toLowerCase() ?? '';
    final app = message.data['app']?.toString().toLowerCase() ?? '';
    if (audience.isNotEmpty && audience != 'seller') return false;
    if (app.isNotEmpty && app != 'seller') return false;
    return true;
  }

  void _openFromMessage(RemoteMessage message) {
    if (!_isForThisApp(message)) return;
    final orderId = _orderIdFrom(message);
    if (orderId == null) return;
    _openOrder(orderId);
  }

  String? _orderIdFrom(RemoteMessage message) {
    final data = message.data;
    final id = '${data['orderId'] ?? data['id'] ?? ''}'.trim();
    return id.isEmpty ? null : id;
  }

  void _openOrder(String orderId) {
    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null) {
      _alarms?.onNotificationTap?.call(orderId);
      return;
    }
    GoRouter.of(ctx).push('/orders/$orderId');
  }
}
