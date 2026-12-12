// File: lib/widgets/home/recent_order_rail.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/core/utils/order_labels.dart';
import 'package:lanicenter/core/utils/responsive.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/widgets/price_text.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';

/// Track / previous-order strip — only when signed in + has orders.
class RecentOrderRail extends ConsumerWidget {
  const RecentOrderRail({super.key});

  static const _active = {
    'PENDING',
    'AWAITING_PAYMENT',
    'PROCESSING',
    'CONFIRMED',
    'SHIPPED',
    'DISPATCHED',
    'PAID',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    if (!auth.isAuthenticated) return const SizedBox.shrink();

    final orders = ref.watch(ordersProvider);
    final s = ref.watch(stringsProvider);
    final pad = Responsive.pagePadding(context);

    return orders.when(
      loading: () => RailSkeleton(
        padding: EdgeInsets.fromLTRB(pad, 12, pad, 4),
      ),
      error: (e, _) {
        if (ApiErrors.isUnreachable(e)) return const SizedBox.shrink();
        return Padding(
        padding: EdgeInsets.fromLTRB(pad, 12, pad, 4),
        child: LaniSpringTap(
          onTap: () => ref.invalidate(ordersProvider),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
              boxShadow: LaniSurfaces.elevationSoft,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    FLucideIcons.refreshCw,
                    size: 16,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    s.tr('retry'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      },
      data: (list) {
        if (list.isEmpty) return const SizedBox.shrink();
        Map<String, dynamic>? pick;
        for (final o in list) {
          final st = (o['status']?.toString() ?? '').toUpperCase();
          if (_active.contains(st)) {
            pick = o;
            break;
          }
        }
        pick ??= list.first;
        final id = pick['id']?.toString() ?? '';
        if (id.isEmpty) return const SizedBox.shrink();
        final status = (pick['status']?.toString() ?? '').toUpperCase();
        final total = (pick['total'] as num?)?.toDouble() ??
            (pick['grandTotal'] as num?)?.toDouble();
        final label = _statusLabel(s.valueOrNull, status);
        final isActive = _active.contains(status);

        return Padding(
          padding: EdgeInsets.fromLTRB(pad, 12, pad, 4),
          child: LaniSpringTap(
            onTap: () {
              HapticFeedback.selectionClick();
              context.push('/orders/$id');
            },
            child: DecoratedBox(
              decoration: LaniSurfaces.card(
                color: Theme.of(context).colorScheme.tertiaryContainer,
              ),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 12, 12),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: LaniSurfaces.elevationSoft,
                      ),
                      child: Icon(
                        isActive
                            ? FLucideIcons.truck
                            : FLucideIcons.receiptText,
                        color: Theme.of(context).colorScheme.onPrimary,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isActive
                                ? s.tr('section_track_order')
                                : s.tr('section_previous_order'),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (total != null) ...[
                      PriceText(
                        total,
                        tight: true,
                        convert: false,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                    LaniDirectionalIcons.chevronForward(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  String _statusLabel(AppStrings? s, String status) =>
      OrderLabels.orderStatus(s, status);
}
