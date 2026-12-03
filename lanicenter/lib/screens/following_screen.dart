// File: lib/screens/following_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/screens/supplier_screen.dart';
import 'package:lanicenter/widgets/app_network_image.dart';
import 'package:lanicenter/widgets/auth_guard.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';
import 'package:lanicenter/widgets/state_views.dart';

class FollowingScreen extends ConsumerWidget {
  const FollowingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final auth = ref.watch(authProvider);
    final colors = context.theme.colors;

    Widget page({required Widget child}) => LaniPage(
          nested: true,
          childPad: false,
          title: Text(s.tr('following_title')),
          onBack: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/profile');
            }
          },
          child: child,
        );

    if (!auth.isAuthenticated) {
      return page(
        child: EmptyState(
          message: s.tr('auth_follow'),
          icon: FLucideIcons.store,
          lottie: LaniLottieAsset.emptyBox,
          actionLabel: s.tr('sign_in'),
          onAction: () async {
            await requireAuth(context, ref, reason: s.tr('auth_follow'));
            if (context.mounted) ref.invalidate(followingSuppliersProvider);
          },
        ),
      );
    }

    final async = ref.watch(followingSuppliersProvider);

    return page(
      child: async.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            children: [
              ShimmerBox(height: 72),
              SizedBox(height: 12),
              ShimmerBox(height: 72),
            ],
          ),
        ),
        error: (e, _) => AppErrorView(
          message: ApiErrors.message(e, s.valueOrNull),
          retryLabel: s.tr('retry'),
          onRetry: () => ref.invalidate(followingSuppliersProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return EmptyState(
              message: s.tr('following_empty'),
              icon: FLucideIcons.userPlus,
              lottie: LaniLottieAsset.emptyResults,
              actionLabel: s.tr('browse_products'),
              onAction: () => context.go('/'),
            );
          }
          return RefreshIndicator(
            color: colors.primary,
            onRefresh: () async {
              ref.invalidate(followingSuppliersProvider);
              await ref.read(followingSuppliersProvider.future);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: LaniScrollPhysics(),
              ),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                LaniFadeRise(
                  child: LaniTgSection(
                    children: [
                      for (var i = 0; i < items.length; i++)
                        Builder(
                          builder: (context) {
                            final row = items[i];
                            final id = '${row['id'] ?? ''}';
                            final name = '${row['name'] ?? ''}';
                            final city = '${row['city'] ?? ''}'.trim();
                            final logo = storefrontMediaUrl(
                              (row['logo'] ?? row['image'])?.toString(),
                            );
                            final avg = row['ratingAvg'] is num
                                ? (row['ratingAvg'] as num).toDouble()
                                : double.tryParse('${row['ratingAvg']}');
                            final subtitle = [
                              if (city.isNotEmpty) city,
                              if (avg != null) avg.toStringAsFixed(1),
                            ].join(' · ');
                            return LaniFadeRise(
                              delay: Duration(
                                milliseconds: 28 * i.clamp(0, 14),
                              ),
                              child: LaniTgCell(
                              title: name,
                              subtitle: subtitle.isEmpty ? null : subtitle,
                              leading: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: SizedBox(
                                  width: 44,
                                  height: 44,
                                  child: logo.isNotEmpty
                                      ? AppNetworkImage(
                                          url: logo,
                                          fit: BoxFit.cover,
                                        )
                                      : ColoredBox(
                                          color: colors.secondary,
                                          child: Icon(
                                            FLucideIcons.store,
                                            color: colors.mutedForeground,
                                          ),
                                        ),
                                ),
                              ),
                              onTap: id.isEmpty
                                  ? null
                                  : () => context.push('/supplier/$id'),
                              showDivider: i < items.length - 1,
                            ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
