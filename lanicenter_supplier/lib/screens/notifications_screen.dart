import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/models/ops_extra.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/providers/live_alarm_provider.dart';
import 'package:lanicenter_supplier/widgets/async_body.dart';
import 'package:lanicenter_supplier/widgets/seller_notification_ui.dart';
import 'package:lanicenter_supplier/widgets/seller_top_bar.dart';

final notificationsProvider =
    FutureProvider.autoDispose<NotificationsPage>((ref) {
  return ref.watch(sellerApiProvider).listNotifications();
});

final unreadCountProvider = FutureProvider.autoDispose<int>((ref) {
  return ref.watch(sellerApiProvider).unreadNotifications();
});

/// Keep inbox + badge in sync with website toasts / push via SSE.
final liveNotificationsSyncProvider = Provider<void>((ref) {
  final sub = ref.watch(liveAlarmProvider).events.listen((ev) {
    if (ev.type == 'notifications') {
      ref.invalidate(notificationsProvider);
      ref.invalidate(unreadCountProvider);
    }
  });
  ref.onDispose(sub.cancel);
});

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  Future<void> _clearAll(BuildContext context, WidgetRef ref) async {
    final strings = ref.read(stringsProvider);
    final ok = await showLaniConfirmSheet(
      context: context,
      title: strings.tr('notifications'),
      message: strings.tr('confirm_clear_notifications'),
      confirmLabel: strings.tr('notif_clear'),
      cancelLabel: strings.tr('cancel'),
      destructive: true,
    );
    if (ok != true) return;
    try {
      await ref.read(sellerApiProvider).clearNotifications();
      ref.invalidate(notificationsProvider);
      ref.invalidate(unreadCountProvider);
    } catch (e) {
      if (context.mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(liveNotificationsSyncProvider);
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(notificationsProvider);
    final appStrings =
        strings.valueOrNull ?? AppStrings(const {}, AppLang.ckb);

    return FScaffold(
      header: SellerTopBar(
        showBack: true,
        title: strings.tr('notif_center_title') == 'notif_center_title'
            ? strings.tr('notifications')
            : strings.tr('notif_center_title'),
        showNotifications: false,
        extraActions: [
          LaniSpringTap(
            onTap: () async {
              try {
                await ref.read(sellerApiProvider).markAllNotificationsRead();
                ref.invalidate(notificationsProvider);
                ref.invalidate(unreadCountProvider);
              } catch (e) {
                if (context.mounted) ApiErrors.showSnack(context, ref, e);
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text(
                strings.tr('mark_all_read'),
                style: const TextStyle(
                  color: LaniColors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          FHeaderAction(
            semanticsTooltip: strings.tr('notif_clear'),
            onPress: () => _clearAll(context, ref),
            icon: const Icon(FLucideIcons.trash2),
          ),
        ],
      ),
      childPad: false,
      child: RefreshIndicator(
        color: LaniColors.primary,
        onRefresh: () async {
          ref.invalidate(notificationsProvider);
          ref.invalidate(unreadCountProvider);
        },
        child: AsyncBody(
          async: async,
          onRetry: () => ref.invalidate(notificationsProvider),
          builder: (page) {
            if (page.items.isEmpty) {
              return EmptyState(
                messageKey: strings.tr('notif_empty') == 'notif_empty'
                    ? 'notifications_empty'
                    : 'notif_empty',
                icon: FLucideIcons.bell,
                lottie: LaniLottieAsset.document,
              );
            }
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: LaniTgListSurface(
                margin: EdgeInsets.zero,
                child: ListView.builder(
                  itemCount: page.items.length,
                  itemBuilder: (context, i) {
                    final n = page.items[i];
                    return LaniFadeRise(
                      key: ValueKey('notif-cell-${n.id}'),
                      delay: Duration(milliseconds: 28 * i.clamp(0, 14)),
                      child: sellerNotificationCell(
                        item: n,
                        strings: appStrings,
                        showDivider: i < page.items.length - 1,
                        onTap: () async {
                          LaniMotion.lightHaptic();
                          try {
                            await ref
                                .read(sellerApiProvider)
                                .markNotificationRead(n.id);
                            ref.invalidate(notificationsProvider);
                            ref.invalidate(unreadCountProvider);
                          } catch (e) {
                            if (context.mounted) {
                              ApiErrors.showSnack(context, ref, e);
                            }
                          }
                          final orderId = n.orderId;
                          if (orderId != null && context.mounted) {
                            context.push('/orders/$orderId');
                          }
                        },
                      ),
                    );
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
