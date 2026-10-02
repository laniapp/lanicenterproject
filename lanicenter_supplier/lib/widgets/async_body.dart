import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';

class AsyncBody<T> extends ConsumerWidget {
  const AsyncBody({
    super.key,
    required this.async,
    required this.builder,
    this.onRetry,
    this.empty,
  });

  final AsyncValue<T> async;
  final Widget Function(T data) builder;
  final VoidCallback? onRetry;
  final Widget Function(BuildContext context)? empty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    return async.when(
      data: builder,
      loading: () => const SizedBox.expand(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: FCircularProgress(),
          ),
        ),
      ),
      error: (e, _) {
        if (ApiErrors.isForbidden(e)) {
          return LaniEmptyBody(
            message: strings.tr('no_access'),
            icon: FLucideIcons.lock,
          );
        }
        return LaniErrorBody(
          message: ApiErrors.message(e, strings.valueOrNull),
          retryLabel: strings.tr('retry'),
          onRetry: onRetry,
        );
      },
    );
  }
}

/// Shared empty-state helper for list screens.
class EmptyState extends ConsumerWidget {
  const EmptyState({
    super.key,
    this.messageKey = 'empty',
    this.icon = FLucideIcons.inbox,
    this.lottie,
    this.actionLabel,
    this.onAction,
  });

  final String messageKey;
  final IconData icon;
  final LaniLottieAsset? lottie;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 80),
        LaniEmptyBody(
          message: strings.tr(messageKey),
          icon: icon,
          lottie: lottie,
          actionLabel: actionLabel,
          onAction: onAction,
        ),
      ],
    );
  }
}
