import 'dart:async';
import 'package:lanicenter/core/io_compat.dart';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/app_router.dart';
import 'package:lanicenter/core/constants/api_constants.dart';
import 'package:lanicenter/core/network/api_client.dart';
import 'package:lanicenter/firebase_options.dart';
import 'package:lanicenter/services/device_compat.dart';
import 'package:lanicenter/services/local_push_service.dart';
import 'package:lanicenter/services/notification_prefs.dart';
import 'package:lanicenter/services/ntfy_push_service.dart';
import 'package:lanicenter/services/telemetry.dart';

/// Background isolate handler — must be a top-level function.
///
/// When FCM includes a `notification` payload, Android/iOS already show the
/// system tray while the app is backgrounded/killed. Only show a local
/// notification for **data-only** messages.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (message.notification != null) return;
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    await LocalPushService.instance.init();
    final kind = message.data['type']?.toString() ?? '';
    final title = message.data['title']?.toString() ?? 'Lani Center';
    final body = message.data['body']?.toString() ?? '';
    if (kind == 'campaign') {
      await LocalPushService.instance.showCampaign(
        title: title,
        body: body,
        route: message.data['route']?.toString() ?? '/',
      );
      return;
    }
    final orderId = message.data['orderId']?.toString() ?? '';
    if (orderId.isEmpty && body.isEmpty) return;
    await LocalPushService.instance.showOrderUpdate(
      orderId: orderId.isEmpty ? 'order' : orderId,
      title: title,
      body: body,
    );
  } catch (e) {
    if (kDebugMode) print('[Lani] FCM background handler: $e');
  }
}

/// Free FCM (killed-app tray) + ntfy SSE (while process alive).
///
/// FCM itself is free. On Android/iOS, reliable killed-app delivery requires
/// Firebase Cloud Messaging (minimal Firebase — messaging only).
class PushBootstrap {
  PushBootstrap._();
  static final PushBootstrap instance = PushBootstrap._();

  bool _ready = false;
  bool _firebaseOk = false;
  String? _token;
  ApiClient? _lastApi;
  bool _lastAuthenticated = false;
  String _lastLang = 'ckb';
  StreamSubscription<String>? _tokenRefreshSub;

  bool get isRemotePushActive =>
      (_firebaseOk && (_token?.isNotEmpty ?? false)) ||
      NtfyPushService.instance.isActive;

  bool get fcmReady => _firebaseOk && (_token?.isNotEmpty ?? false);

  Future<void> init() async {
    if (_ready || kIsWeb) return;
    _ready = true;

    try {
      // Huawei/Honor (and some OEM builds) ship without Google Play Services.
      // Skip FCM there and rely on ntfy instead of noisy Firebase failures.
      final hasGms = await DeviceCompat.hasGooglePlayServices();
      if (!hasGms) {
        _firebaseOk = false;
        if (kDebugMode) {
          print('[Lani] No Google Play Services — FCM skipped (ntfy only)');
        }
        return;
      }

      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
      // Create high-importance channel before any FCM display.
      await LocalPushService.instance.init();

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
        if (kDebugMode) print('[Lani] FCM permission denied');
      } else {
        await LocalPushService.instance.requestPermission();
        FirebaseMessaging.onMessage.listen(_onForeground);
        FirebaseMessaging.onMessageOpenedApp.listen(_openFromMessage);

        final initial = await messaging.getInitialMessage();
        if (initial != null) {
          Future<void>.delayed(const Duration(milliseconds: 700), () {
            _openFromMessage(initial);
          });
        }

        _token = await messaging.getToken();
        _firebaseOk = true;
        await _tokenRefreshSub?.cancel();
        _tokenRefreshSub = messaging.onTokenRefresh.listen((t) {
          _token = t;
          final api = _lastApi;
          if (api != null && _lastAuthenticated) {
            unawaited(
              syncToken(
                api: api,
                authenticated: true,
                lang: _lastLang,
              ),
            );
          }
        });
        // Shell sync often runs while getToken is still in flight. Retry now
        // so the Android token is stored and a closed app can still be reached.
        final api = _lastApi;
        if (api != null && _lastAuthenticated && (_token?.isNotEmpty ?? false)) {
          unawaited(
            syncToken(
              api: api,
              authenticated: true,
              lang: _lastLang,
            ),
          );
        }
        if (kDebugMode) {
          print(
            '[Lani] FCM ready (token ${(_token ?? '').isEmpty ? 'missing' : 'ok'})',
          );
        }
      }
    } catch (e) {
      _firebaseOk = false;
      if (kDebugMode) print('[Lani] FCM init failed: $e');
    }
  }

  bool _isForThisApp(RemoteMessage message) {
    final audience = message.data['audience']?.toString().toLowerCase() ?? '';
    final app = message.data['app']?.toString().toLowerCase() ?? '';
    if (audience.isNotEmpty && audience != 'buyer') return false;
    if (app.isNotEmpty && app != 'buyer') return false;
    return true;
  }

  void _onForeground(RemoteMessage message) {
    if (!_isForThisApp(message)) return;
    final title = message.notification?.title ??
        message.data['title']?.toString() ??
        'Lani Center';
    final body = message.notification?.body ?? message.data['body']?.toString() ?? '';
    if (message.data['type']?.toString() == 'campaign') {
      unawaited(
        LocalPushService.instance.showCampaign(
          title: title,
          body: body,
          route: message.data['route']?.toString() ?? '/',
        ),
      );
      return;
    }
    final orderId = message.data['orderId']?.toString() ?? '';
    if (orderId.isEmpty && body.isEmpty) return;
    unawaited(
      LocalPushService.instance.showOrderUpdate(
        orderId: orderId.isEmpty ? 'order' : orderId,
        title: title,
        body: body,
      ),
    );
  }

  void _openFromMessage(RemoteMessage message) {
    if (!_isForThisApp(message)) return;
    if (message.data['type']?.toString() == 'campaign') {
      final route = message.data['route']?.toString() ?? '/';
      final ctx = rootNavigatorKey.currentContext;
      if (ctx != null && route.startsWith('/')) {
        GoRouter.of(ctx).go(route);
      }
      return;
    }
    final orderId = message.data['orderId']?.toString() ?? '';
    if (orderId.isEmpty) return;
    final ctx = rootNavigatorKey.currentContext;
    if (ctx != null) {
      GoRouter.of(ctx).push('/orders/$orderId');
    } else {
      LocalPushService.instance.onOpenOrder?.call(orderId);
    }
  }

  Future<void> syncToken({
    required ApiClient api,
    required bool authenticated,
    required String lang,
  }) async {
    _lastApi = api;
    _lastAuthenticated = authenticated;
    _lastLang = lang;

    await NtfyPushService.instance.sync(
      api: api,
      authenticated: authenticated,
      lang: lang,
    );

    if (!_firebaseOk || !authenticated) return;
    final enabled = await NotificationPrefs().orderAlerts;
    final token = _token ?? await FirebaseMessaging.instance.getToken();
    _token = token;
    if (token == null || token.isEmpty) return;

    try {
      if (!enabled) {
        await api.dio.delete(ApiConstants.pushToken, data: {'token': token});
        return;
      }
      await api.dio.post(
        ApiConstants.pushToken,
        data: {
          'token': token,
          'platform': Platform.isIOS
              ? 'ios'
              : Platform.isAndroid
                  ? 'android'
                  : 'other',
          'lang': lang,
        },
      );
      if (kDebugMode) print('[Lani] FCM token registered with API');
    } catch (e) {
      if (kDebugMode) print('[Lani] FCM token sync failed: $e');
      unawaited(
        Telemetry.instance.logEvent('push_token_sync_fail', {
          'error': '$e',
        }),
      );
    }
  }

  Future<void> clearToken(ApiClient api) async {
    await NtfyPushService.instance.clearRegistration(api);
    final token = _token;
    _lastAuthenticated = false;
    if (token == null || token.isEmpty) return;
    try {
      await api.dio.delete(ApiConstants.pushToken, data: {'token': token});
    } catch (e) {
      if (kDebugMode) print('[Lani] FCM token clear failed: $e');
    }
  }
}
