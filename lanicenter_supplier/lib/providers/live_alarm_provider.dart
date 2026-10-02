import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_supplier/app_router.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/services/live_alarm_service.dart';
import 'package:lanicenter_supplier/services/push_bootstrap.dart';
import 'package:lanicenter_supplier/services/push_token_service.dart';

final pushTokenProvider = Provider<PushTokenService>((ref) {
  return PushTokenService(ref.watch(apiClientProvider));
});

final liveAlarmProvider = Provider<LiveAlarmService>((ref) {
  final service = LiveAlarmService(ref.watch(tokenStorageProvider));
  service.onNotificationTap = (orderId) {
    final id = (orderId ?? '').trim();
    if (id.isEmpty) return;
    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null) return;
    GoRouter.of(ctx).push('/orders/$id');
  };
  ref.onDispose(() {
    service.stop();
  });
  return service;
});

/// Watch from [SupplierApp] so SSE + FCM start/stop with auth.
final liveAlarmBootstrapProvider = Provider<void>((ref) {
  final service = ref.watch(liveAlarmProvider);
  final tokens = ref.watch(pushTokenProvider);
  service.langCode = ref.watch(localeProvider).code;

  PushBootstrap.instance.bindServices(alarms: service, tokens: tokens);

  ref.listen<AuthState>(authProvider, (prev, next) {
    if (next.status == AuthStatus.authenticated) {
      final prefs = next.user?.notifPrefs;
      if (prefs != null) service.applyNotifPrefs(prefs);
      service.start();
      Future.microtask(() => PushBootstrap.instance.syncToken(tokens));
    } else if (next.status == AuthStatus.unauthenticated) {
      service.stop();
      Future.microtask(() => PushBootstrap.instance.clearToken(tokens));
    }
  });

  ref.listen(localeProvider, (_, next) {
    service.langCode = next.code;
  });

  final auth = ref.read(authProvider);
  if (auth.status == AuthStatus.authenticated) {
    final prefs = auth.user?.notifPrefs;
    if (prefs != null) service.applyNotifPrefs(prefs);
    Future.microtask(service.start);
    Future.microtask(() => PushBootstrap.instance.syncToken(tokens));
  }
});
