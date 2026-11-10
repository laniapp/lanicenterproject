import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:lanicenter_admin/core/network/api_client.dart';
import 'package:lanicenter_admin/firebase_options.dart';
import 'package:lanicenter_admin/services/push_token_service.dart';

const adminPushChannelId = 'lani_admin_v1';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {}

/// FCM for the ops app. The system tray shows the note while the app is closed.
class PushBootstrap {
  PushBootstrap._();
  static final PushBootstrap instance = PushBootstrap._();

  bool _ready = false;
  bool _firebaseOk = false;
  String? _token;
  ApiClient? _api;
  String _lang = 'ckb';
  bool _authenticated = false;
  final _local = FlutterLocalNotificationsPlugin();

  Future<void> init() async {
    if (_ready || kIsWeb) return;
    _ready = true;
    try {
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      await _local.initialize(
        settings: const InitializationSettings(android: android),
      );
      await _local
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(
            const AndroidNotificationChannel(
              adminPushChannelId,
              'Lani ops',
              description: 'Orders, seller applications, and identity reviews',
              importance: Importance.high,
            ),
          );

      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      _token = await messaging.getToken();
      _firebaseOk = _token != null && _token!.isNotEmpty;
      messaging.onTokenRefresh.listen((next) {
        _token = next;
        if (_authenticated && _api != null && next.isNotEmpty) {
          unawaited(PushTokenService(_api!).registerToken(next, lang: _lang));
        }
      });
      await _flush();
    } catch (e) {
      _firebaseOk = false;
      if (kDebugMode) debugPrint('[admin-push] init failed: $e');
    }
  }

  Future<void> syncToken({
    required ApiClient api,
    required String lang,
  }) async {
    _api = api;
    _lang = lang;
    _authenticated = true;
    await _flush();
  }

  Future<void> _flush() async {
    final api = _api;
    final token = _token;
    if (!_firebaseOk || !_authenticated || api == null || token == null) return;
    await PushTokenService(api).registerToken(token, lang: _lang);
  }
}
