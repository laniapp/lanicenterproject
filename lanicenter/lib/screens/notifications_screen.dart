// File: lib/screens/notifications_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/order_labels.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/services/engagement_inbox.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';
import 'package:lanicenter/widgets/state_views.dart';

final engagementInboxProvider = FutureProvider<List<EngagementNote>>((ref) {
  return EngagementInbox.load();
});

/// Buyer notification inbox — shop notes, then recent order status.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final auth = ref.watch(authProvider);
    final ordersAsync = ref.watch(ordersProvider);
    final notes = ref.watch(engagementInboxProvider).valueOrNull ?? const <EngagementNote>[];

    return LaniPage(
      nested: true,
      childPad: false,
      title: Text(s.tr('notifications')),
      onBack: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/profile');
        }
      },
      child: !auth.isAuthenticated
          ? EmptyState(
              message: s.tr('auth_profile'),
              icon: FLucideIcons.bellOff,
              actionLabel: s.tr('sign_in_register'),
              onAction: () => context.push('/profile'),
            )
          : ordersAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  children: [
                    ShimmerBox(height: 72),
                    SizedBox(height: 10),
                    ShimmerBox(height: 72),
                    SizedBox(height: 10),
                    ShimmerBox(height: 72),
                    SizedBox(height: 10),
                    ShimmerBox(height: 72),
                  ],
                ),
              ),
              error: (_, _) => EmptyState(
                message: s.tr('offline_hint'),
                icon: FLucideIcons.bellOff,
                actionLabel: s.tr('retry'),
                onAction: () => ref.invalidate(ordersProvider),
              ),
              data: (orders) {
                if (orders.isEmpty && notes.isEmpty) {
                  return EmptyState(
                    message: s.softMin(
                      'notifications_empty',
                      'No notifications yet. Order updates will show up here.',
                    ),
                    icon: FLucideIcons.bell,
                  );
                }
                final orderCount = orders.length.clamp(0, 40);
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  itemCount: notes.length + orderCount,
                  itemBuilder: (context, i) {
                    if (i < notes.length) {
                      final note = notes[i];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: LaniTgSection(
                          margin: EdgeInsets.zero,
                          children: [
                            LaniTgCell(
                              title: note.title.isEmpty
                                  ? s.tr('notifications')
                                  : note.title,
                              subtitle: note.body,
                              leading: Icon(
                                FLucideIcons.bell,
                                color: Theme.of(context).colorScheme.primary,
                                size: 22,
                              ),
                              onTap: () => context.go(note.route),
                              showDivider: false,
                            ),
                          ],
                        ),
                      );
                    }
                    final o = orders[i - notes.length];
                    final id = '${o['id'] ?? ''}';
                    final status = '${o['status'] ?? ''}';
                    final total = o['total'];
                    final label =
                        OrderLabels.orderStatus(s.valueOrNull, status);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: LaniTgSection(
                        margin: EdgeInsets.zero,
                        children: [
                          LaniTgCell(
                            title: label,
                            subtitle: id.isEmpty
                                ? s.tr('orders_title')
                                : '#${id.length > 8 ? id.substring(0, 8) : id}'
                                    '${total != null ? ' · $total' : ''}',
                            leading: Icon(
                              FLucideIcons.bell,
                              color: Theme.of(context).colorScheme.primary,
                              size: 22,
                            ),
                            onTap: id.isEmpty
                                ? null
                                : () => context.push('/orders/$id'),
                            showDivider: false,
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}
