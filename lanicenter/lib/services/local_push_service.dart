import 'package:lanicenter/core/io_compat.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/app_router.dart';
import 'package:lanicenter/services/engagement_inbox.dart';

/// Local OS notifications — custom sound from res/raw/lani_order.ogg
class LocalPushService {
  LocalPushService._();
  static final LocalPushService instance = LocalPushService._();

  /// New channel id so Android picks up custom sound (channels are immutable).
  static const channelId = 'lani_orders_v2';
  static String _channelName = 'Order updates';
  static String _channelDescription = 'Order status changes';
  static const _soundName = 'lani_order';

  /// Call after strings load so Android channel metadata matches locale.
  static void configureChannel({
    required String name,
    required String description,
  }) {
    _channelName = name;
    _channelDescription = description;
  }

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  void Function(String orderId)? onOpenOrder;

  Future<void> init() async {
    if (_ready || kIsWeb) return;

    const android = AndroidInitializationSettings('@drawable/ic_stat_lani');
    const darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: android,
        iOS: darwin,
        macOS: darwin,
      ),
      onDidReceiveNotificationResponse: _onResponse,
    );

    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(
      AndroidNotificationChannel(
        channelId,
        _channelName,
        description: _channelDescription,
        importance: Importance.high,
        playSound: true,
        sound: const RawResourceAndroidNotificationSound(_soundName),
        enableVibration: true,
      ),
    );

    final launch = await _plugin.getNotificationAppLaunchDetails();
    final payload = launch?.notificationResponse?.payload;
    if (launch?.didNotificationLaunchApp == true &&
        payload != null &&
        payload.isNotEmpty) {
      Future<void>.delayed(const Duration(milliseconds: 600), () {
        _openOrder(payload);
      });
    }

    _ready = true;
  }

  void _onResponse(NotificationResponse response) {
    final id = response.payload;
    if (id == null || id.isEmpty) return;
    _openOrder(id);
  }

  void _openOrder(String orderId) {
    if (orderId.startsWith('go:')) {
      final route = orderId.substring(3);
      final ctx = rootNavigatorKey.currentContext;
      if (ctx != null && route.startsWith('/')) {
        GoRouter.of(ctx).go(route);
      }
      return;
    }
    onOpenOrder?.call(orderId);
    final ctx = rootNavigatorKey.currentContext;
    if (ctx != null) {
      GoRouter.of(ctx).push('/orders/$orderId');
    }
  }

  Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    await init();

    if (Platform.isAndroid) {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final ok = await android?.requestNotificationsPermission();
      return ok ?? true;
    }

    if (Platform.isIOS || Platform.isMacOS) {
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      final ok = await ios?.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      if (ok != null) return ok;
      final mac = _plugin.resolvePlatformSpecificImplementation<
          MacOSFlutterLocalNotificationsPlugin>();
      return await mac?.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          false;
    }
    return true;
  }

  Future<void> showOrderUpdate({
    required String orderId,
    required String title,
    required String body,
  }) async {
    if (kIsWeb) return;
    await init();
    final id = orderId.hashCode & 0x7fffffff;
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.status,
          icon: 'ic_stat_lani',
          largeIcon: const DrawableResourceAndroidBitmap('ic_notification_large'),
          playSound: true,
          sound: const RawResourceAndroidNotificationSound(_soundName),
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
          sound: 'lani_order.aiff',
        ),
      ),
      payload: orderId,
    );
  }

  Future<void> showCampaign({
    required String title,
    required String body,
    required String route,
  }) async {
    if (kIsWeb) return;
    await init();
    final dest = route.startsWith('/') ? route : '/';
    await EngagementInbox.add(title: title, body: body, route: dest);
    final id = (title + body).hashCode & 0x7fffffff;
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.recommendation,
          icon: 'ic_stat_lani',
          largeIcon: const DrawableResourceAndroidBitmap('ic_notification_large'),
          playSound: true,
          sound: const RawResourceAndroidNotificationSound(_soundName),
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
          sound: 'lani_order.aiff',
        ),
      ),
      payload: 'go:$dest',
    );
  }
}
